import Foundation
import AppKit

/// Checks for updates from GitHub Releases and auto-downloads the latest version.
@MainActor
final class UpdateService: ObservableObject {
    static let shared = UpdateService()

    @Published var isChecking = false
    @Published var isDownloading = false
    @Published var downloadProgress: Double = 0
    @Published var latestVersion: String?
    @Published var updateAvailable = false
    @Published var error: String?

    private let repoOwner = "shubham-web"
    private let repoName = "parrote-dictation-app"

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    /// Check GitHub for the latest release.
    func checkForUpdate() async {
        isChecking = true
        error = nil
        defer { isChecking = false }

        let urlString = "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest"
        guard let url = URL(string: urlString) else { return }

        do {
            var request = URLRequest(url: url)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.timeoutInterval = 15

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                error = "Could not reach GitHub"
                return
            }

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String else {
                error = "Unexpected response format"
                return
            }

            // Strip "v" prefix from tag (e.g. "v1.2.0" -> "1.2.0")
            let remoteVersion = tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName
            latestVersion = remoteVersion

            if isNewerVersion(remoteVersion, than: currentVersion) {
                updateAvailable = true
            } else {
                updateAvailable = false
            }
        } catch {
            self.error = "Network error: \(error.localizedDescription)"
        }
    }

    /// Download the latest release zip and replace the current app.
    func downloadAndInstall() async {
        isDownloading = true
        downloadProgress = 0
        error = nil
        defer { isDownloading = false }

        let urlString = "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest"
        guard let url = URL(string: urlString) else { return }

        do {
            // Fetch release info to find the .zip asset
            var request = URLRequest(url: url)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, _) = try await URLSession.shared.data(for: request)

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let assets = json["assets"] as? [[String: Any]] else {
                error = "Could not parse release info"
                return
            }

            // Find the .zip asset (e.g., Parrote.zip)
            guard let zipAsset = assets.first(where: {
                ($0["name"] as? String)?.hasSuffix(".zip") == true
            }),
                  let downloadURLString = zipAsset["browser_download_url"] as? String,
                  let downloadURL = URL(string: downloadURLString) else {
                error = "No .zip asset found in release"
                return
            }

            // Download the zip
            downloadProgress = 0.1
            let (zipFileURL, _) = try await URLSession.shared.download(from: downloadURL)
            downloadProgress = 0.6

            // Unzip to temp directory
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("ParroteUpdate-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

            // Run ditto on a background thread to avoid blocking the main actor.
            let zipPath = zipFileURL.path
            let tempPath = tempDir.path
            let exitCode: Int32 = try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let proc = Process()
                    proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                    proc.arguments = ["-xk", zipPath, tempPath]
                    do {
                        try proc.run()
                        proc.waitUntilExit()
                        continuation.resume(returning: proc.terminationStatus)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }

            guard exitCode == 0 else {
                error = "Failed to unzip update"
                return
            }
            downloadProgress = 0.8

            // Find the .app bundle in the unzipped contents
            let contents = try FileManager.default.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil)
            guard let newAppURL = contents.first(where: { $0.pathExtension == "app" }) else {
                error = "No .app found in zip"
                return
            }

            // Replace current app
            let currentAppURL = Bundle.main.bundleURL

            // Move current app to trash
            var trashedURL: NSURL?
            try FileManager.default.trashItem(at: currentAppURL, resultingItemURL: &trashedURL)

            // Copy new app to the same location
            try FileManager.default.copyItem(at: newAppURL, to: currentAppURL)
            downloadProgress = 1.0

            // Clean up temp files
            try? FileManager.default.removeItem(at: tempDir)
            try? FileManager.default.removeItem(at: zipFileURL)

            // Relaunch the app
            let relaunchProcess = Process()
            relaunchProcess.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            relaunchProcess.arguments = ["-n", currentAppURL.path]
            try relaunchProcess.run()

            // Quit current instance
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                NSApp.terminate(nil)
            }
        } catch {
            self.error = "Update failed: \(error.localizedDescription)"
        }
    }

    /// Compare semantic versions. Returns true if `remote` is newer than `current`.
    private func isNewerVersion(_ remote: String, than current: String) -> Bool {
        let remoteParts = remote.split(separator: ".").compactMap { Int($0) }
        let currentParts = current.split(separator: ".").compactMap { Int($0) }

        for i in 0..<max(remoteParts.count, currentParts.count) {
            let r = i < remoteParts.count ? remoteParts[i] : 0
            let c = i < currentParts.count ? currentParts[i] : 0
            if r > c { return true }
            if r < c { return false }
        }
        return false
    }
}
