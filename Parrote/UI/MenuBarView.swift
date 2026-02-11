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

    @State private var inputDevices: [AudioInputDevice] = []
    @State private var defaultMicName: String = "System Default"

    private var keyName: String {
        HotkeyRecorderView.displayName(for: hotkeyKeyCode, isModifier: hotkeyIsModifier)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Status section
            statusSection
            Divider()

            Button("Open Parrote Home") {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "settings")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .keyboardShortcut(",", modifiers: .command)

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
            Text(hotkeyKeyCode == kVK_CapsLock
                 ? "Trigger: **\(keyName)** (press to toggle)"
                 : "Trigger: **\(keyName)** (hold to record)")
                .font(.system(size: 12))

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
                    } label: {
                        Text(truncated(fullText))
                            .font(.system(size: 12))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .help(fullText)
                    .buttonStyle(.plain)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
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

    // MARK: - Actions

    private var actionsSection: some View {
        VStack(spacing: 0) {
            microphoneMenu

            Divider()

            Button("View All History...") {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "history")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)

            Button("Re-run Setup...") {
                appState.hasCompletedOnboarding = false
                UserDefaults.standard.set(0, forKey: "onboardingStep")
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "onboarding")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()

            Button("Quit Parrote") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .keyboardShortcut("q", modifiers: .command)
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
                Text("Select Microphone")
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
    }
}

