import SwiftUI
import Carbon.HIToolbox

/// The menu bar popover content — status, recent history, quick settings.
struct MenuBarView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var orchestrator: Orchestrator

    @Environment(\.openWindow) private var openWindow
    @State private var recentHistory: [DictationRecord] = []

    @AppStorage("hotkeyKeyCode") private var hotkeyKeyCode: Int = kVK_RightOption
    @AppStorage("hotkeyIsModifier") private var hotkeyIsModifier: Bool = true
    @AppStorage("selectedMicrophoneUID") private var selectedMicrophoneUID: String = ""
    @AppStorage("selectedLanguage") private var selectedLanguage: String = "en"
    @AppStorage("defaultModeID") private var selectedModeId: String = "auto"

    @State private var inputDevices: [AudioInputDevice] = []
    @State private var defaultMicName: String = "System Default"
    @State private var copiedRecordId: UUID?

    /// Dismiss the menu bar popover (needed because .menuBarExtraStyle(.window) doesn't auto-close).
    private func dismissPopover() {
        // The MenuBarExtra .window style hosts content in a special NSPanel.
        // Match broadly — the private class name varies across macOS versions.
        let knownWindowIDs = Set(["onboarding", "history", "settings"])
        for window in NSApp.windows {
            let name = type(of: window).description()
            // Skip our own app windows; close the MenuBarExtra panel.
            if window is NSPanel,
               !knownWindowIDs.contains(window.identifier?.rawValue ?? ""),
               name.contains("StatusBar") || name.contains("MenuBar") || name.contains("Popover") || window.isKeyWindow {
                window.close()
                return
            }
        }
    }

    private var keyName: String {
        HotkeyRecorderView.displayName(for: hotkeyKeyCode, isModifier: hotkeyIsModifier)
    }

    private var micDisplayName: String {
        if selectedMicrophoneUID.isEmpty {
            return defaultMicName
        }
        return inputDevices.first(where: { $0.uid == selectedMicrophoneUID })?.name ?? "Unknown"
    }

    private var languageCode: String {
        selectedLanguage.prefix(2).uppercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Status section
            statusSection
            Divider()

            Button("Open Parrote Home") {
                dismissPopover()
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "settings")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .keyboardShortcut(",", modifiers: .command)
            .onHover { inside in
                if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
            }

            Divider()

            // Mode picker
            modeSection
            Divider()

            // Recent history
            historySection
            Divider()

            // Actions
            actionsSection
        }
        .frame(width: 300)
        .onAppear {
            recentHistory = Array(HistoryService.shared.loadAll().prefix(10))
            inputDevices = AudioService.listInputDevices()
            defaultMicName = AudioService.defaultInputDeviceName()
        }
        .onReceive(NotificationCenter.default.publisher(for: HistoryService.didChangeNotification)) { _ in
            recentHistory = Array(HistoryService.shared.loadAll().prefix(10))
        }
    }

    // MARK: - Status

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(hotkeyKeyCode == kVK_CapsLock
                     ? "Trigger: **\(keyName)** (press to toggle)"
                     : "Trigger: **\(keyName)** (hold to record)")
                    .font(.system(size: 12))
                Spacer()
                Text(languageCode)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 3))
            }

            HStack {
                Circle()
                    .fill(appState.isWhisperModelLoaded ? .green : .orange)
                    .frame(width: 8, height: 8)
                Text(appState.isWhisperModelLoaded ? "Whisper ready" : "Loading Whisper model...")
                    .font(.system(size: 12))
            }

            if !appState.isWhisperModelLoaded && appState.whisperLoadingProgress > 0 {
                ProgressView(value: appState.whisperLoadingProgress)
                    .progressViewStyle(.linear)
            }

            HStack {
                Circle()
                    .fill(appState.isOllamaConnected ? .green : .red)
                    .frame(width: 8, height: 8)
                Text(appState.isOllamaConnected ? "Ollama connected" : "Ollama not connected")
                    .font(.system(size: 12))
            }
        }
        .padding(12)
    }

    // MARK: - Mode

    private var isAutoMode: Bool {
        selectedModeId.isEmpty || selectedModeId == "auto"
    }

    private var modeDisplayName: String {
        if isAutoMode { return "Auto" }
        return ModeService.shared.allModes.first(where: { $0.id.uuidString == selectedModeId })?.name ?? "Auto"
    }

    private var modeSection: some View {
        HStack {
            Text("Mode")
                .font(.system(size: 12))
            Spacer()
            Menu {
                Button {
                    selectedModeId = "auto"
                    UserDefaults.standard.set("auto", forKey: "defaultModeID")
                    appState.currentModeName = "Auto"
                } label: {
                    if isAutoMode {
                        Label("Auto", systemImage: "checkmark")
                    } else {
                        Text("Auto")
                    }
                }

                Divider()

                ForEach(ModeService.shared.allModes) { mode in
                    Button {
                        selectedModeId = mode.id.uuidString
                        UserDefaults.standard.set(mode.id.uuidString, forKey: "defaultModeID")
                        appState.currentModeName = mode.name
                    } label: {
                        if !isAutoMode && selectedModeId == mode.id.uuidString {
                            Label(mode.name, systemImage: "checkmark")
                        } else {
                            Text(mode.name)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(modeDisplayName)
                        .font(.system(size: 12))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8))
                        .foregroundStyle(.tertiary)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .onHover { inside in
                if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    // MARK: - History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            if recentHistory.isEmpty {
                Text("No recent dictations")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(12)
            } else {
                Text("Recent (Click to Copy)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 4)

                ForEach(recentHistory) { record in
                    let fullText = record.processedText ?? record.rawTranscription ?? "Transcription failed"
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(fullText, forType: .string)
                        copiedRecordId = record.id
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            if copiedRecordId == record.id {
                                copiedRecordId = nil
                            }
                        }
                    } label: {
                        HStack {
                            if copiedRecordId == record.id {
                                Label("Copied!", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.green)
                            } else {
                                Text(truncated(fullText))
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(relativeTime(record.date))
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .help(fullText)
                    .buttonStyle(.plain)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .onHover { inside in
                        if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
                    }
                }
                .padding(.bottom, 4)
            }
        }
    }

    private func truncated(_ text: String, wordLimit: Int = 6) -> String {
        let words = text.split(separator: " ", maxSplits: wordLimit, omittingEmptySubsequences: true)
        if words.count > wordLimit {
            return words.prefix(wordLimit).joined(separator: " ") + "..."
        }
        return text
    }

    private func relativeTime(_ date: Date) -> String {
        let interval = Date().timeIntervalSince(date)
        if interval < 60 { return "Just now" }
        if interval < 3600 { return "\(Int(interval / 60))m ago" }
        if interval < 86400 { return "\(Int(interval / 3600))h ago" }
        if interval < 172800 { return "Yesterday" }
        return "\(Int(interval / 86400))d ago"
    }

    // MARK: - Actions

    private var actionsSection: some View {
        VStack(spacing: 0) {
            microphoneMenu

            Divider()

            Button("View All History...") {
                dismissPopover()
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "history")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onHover { inside in
                if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
            }

            Button("Re-run Setup...") {
                dismissPopover()
                appState.hasCompletedOnboarding = false
                UserDefaults.standard.set(0, forKey: "onboardingStep")
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "onboarding")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onHover { inside in
                if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
            }

            Divider()

            Button("Quit Parrote") {
                dismissPopover()
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .keyboardShortcut("q", modifiers: .command)
            .onHover { inside in
                if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
            }
        }
    }

    // MARK: - Microphone Picker

    private var microphoneMenu: some View {
        Menu {
            Button {
                selectedMicrophoneUID = ""
            } label: {
                if selectedMicrophoneUID.isEmpty {
                    Label("Auto Detect (\(defaultMicName))", systemImage: "checkmark")
                } else {
                    Text("Auto Detect (\(defaultMicName))")
                }
            }

            Divider()

            ForEach(inputDevices) { device in
                Button {
                    selectedMicrophoneUID = device.uid
                } label: {
                    if selectedMicrophoneUID == device.uid {
                        Label(device.name, systemImage: "checkmark")
                    } else {
                        Text(device.name)
                    }
                }
            }
        } label: {
            HStack {
                Image(systemName: "mic.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Text(micDisplayName)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .menuStyle(.borderlessButton)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .onHover { inside in
            if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
    }
}
