import AppKit
import AVFoundation

/// Checks and requests Accessibility and Microphone permissions.
@MainActor
final class PermissionsManager: ObservableObject {
    @Published var isAccessibilityGranted = false
    @Published var isMicrophoneGranted = false

    private var accessibilityTimer: Timer?

    var allPermissionsGranted: Bool {
        isAccessibilityGranted && isMicrophoneGranted
    }

    init() {
        checkAccessibility()
        checkMicrophone()
        // Auto-poll if accessibility not yet granted, so we detect it
        // regardless of which view is showing
        if !isAccessibilityGranted {
            startAccessibilityPolling()
        }
    }

    // MARK: - Accessibility

    func checkAccessibility() {
        let granted = AXIsProcessTrusted()
        print("[PermissionsManager] AXIsProcessTrusted() = \(granted)")
        isAccessibilityGranted = granted
    }

    /// Prompt the user to grant Accessibility permission.
    /// Opens System Settings and starts polling until granted.
    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
        startAccessibilityPolling()
    }

    func startAccessibilityPolling() {
        stopAccessibilityPolling()
        accessibilityTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let granted = AXIsProcessTrusted()
                print("[PermissionsManager] Polling: AXIsProcessTrusted() = \(granted)")
                self.isAccessibilityGranted = granted
                if granted {
                    self.stopAccessibilityPolling()
                    // Bring the app back to front after user toggled it in System Settings
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
        }
    }

    func stopAccessibilityPolling() {
        accessibilityTimer?.invalidate()
        accessibilityTimer = nil
    }

    // MARK: - Microphone

    func checkMicrophone() {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            isMicrophoneGranted = true
        case .notDetermined, .denied, .restricted:
            isMicrophoneGranted = false
        @unknown default:
            isMicrophoneGranted = false
        }
    }

    func requestMicrophone() {
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
            Task { @MainActor [weak self] in
                self?.isMicrophoneGranted = granted
            }
        }
    }
}
