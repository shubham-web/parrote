import SwiftUI
import ServiceManagement
import Carbon.HIToolbox

/// Modern settings window with sidebar navigation.
struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var orchestrator: Orchestrator

    // Hotkey
    @AppStorage("hotkeyKeyCode") private var hotkeyKeyCode: Int = kVK_RightOption
    @AppStorage("hotkeyIsModifier") private var hotkeyIsModifier: Bool = true

    // Ollama
    @AppStorage("ollamaURL") private var ollamaURL: String = "http://localhost:11434"
    @AppStorage("ollamaModel") private var ollamaModel: String = "gemma3:12b"
    @AppStorage("systemPrompt") private var systemPrompt: String = TextProcessingService.defaultSystemPrompt
    @AppStorage("skipTextProcessing") private var skipTextProcessing: Bool = false

    // History / General
    @AppStorage("historyRetentionDays") private var historyRetentionDays: Int = 0
    @AppStorage("launchAtLogin") private var launchAtLogin: Bool = false

    @State private var selectedPage: SettingsPage = .home
    @State private var connectionTestResult: ConnectionTestResult?
    @State private var stats = DictationStats()
    @State private var historyRecords: [DictationRecord] = []
    @State private var historySearchText = ""

    enum ConnectionTestResult {
        case success
        case failure(String)
    }

    struct DictationStats {
        var totalDictations: Int = 0
        var totalSpeakingSeconds: TimeInterval = 0
        var totalWords: Int = 0
        var completedCount: Int = 0
    }

    enum SettingsPage: String, CaseIterable, Identifiable {
        case home
        case hotkey
        case llm
        case history
        case general

        var id: String { rawValue }

        var label: String {
            switch self {
            case .home: "Home"
            case .hotkey: "Hotkey"
            case .llm: "LLM"
            case .history: "History"
            case .general: "General"
            }
        }

        var icon: String {
            switch self {
            case .home: "house.fill"
            case .hotkey: "keyboard"
            case .llm: "brain"
            case .history: "clock"
            case .general: "gearshape"
            }
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            content
        }
        .frame(width: 680, height: 520)
        .onAppear {
            loadStats()
            historyRecords = HistoryService.shared.loadAll()
        }
        .onReceive(NotificationCenter.default.publisher(for: HistoryService.didChangeNotification)) { _ in
            loadStats()
            historyRecords = HistoryService.shared.loadAll()
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(SettingsPage.allCases) { page in
                Button {
                    selectedPage = page
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: page.icon)
                            .frame(width: 20)
                            .foregroundStyle(selectedPage == page ? .white : .secondary)
                        Text(page.label)
                            .foregroundStyle(selectedPage == page ? .white : .primary)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(selectedPage == page ? Color.accentColor : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(12)
        .frame(width: 180)
    }

    // MARK: - Content

    private var content: some View {
        Group {
            if selectedPage == .history {
                historyContent
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        switch selectedPage {
                        case .home: homeContent
                        case .hotkey: hotkeyContent
                        case .llm: llmContent
                        case .general: generalContent
                        case .history: EmptyView()
                        }
                    }
                    .padding(24)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Home

    private var homeContent: some View {
        VStack(spacing: 24) {
            // Logo + branding
            VStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)

                Text("Parrote")
                    .font(.system(size: 26, weight: .bold, design: .rounded))

                Text("Speak naturally, type perfectly")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)

            // Stats grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                statCard(
                    icon: "waveform.path",
                    value: "\(stats.totalDictations)",
                    label: "Dictations",
                    color: .blue
                )
                statCard(
                    icon: "mic.fill",
                    value: formatDuration(stats.totalSpeakingSeconds),
                    label: "Speaking Time",
                    color: .red
                )
                statCard(
                    icon: "text.word.spacing",
                    value: formatNumber(stats.totalWords),
                    label: "Words Processed",
                    color: .purple
                )
                statCard(
                    icon: "clock.arrow.circlepath",
                    value: formatTimeSaved(stats.totalWords),
                    label: "Est. Time Saved",
                    color: .green
                )
            }

            // Services status
            settingsSection("Services") {
                HStack {
                    Circle()
                        .fill(appState.isWhisperModelLoaded ? .green : .orange)
                        .frame(width: 8, height: 8)
                    Text(appState.isWhisperModelLoaded ? "Whisper model ready" : "Loading Whisper model...")
                        .font(.system(size: 13))
                    Spacer()
                }
                HStack {
                    Circle()
                        .fill(appState.isOllamaConnected ? .green : .red)
                        .frame(width: 8, height: 8)
                    Text(appState.isOllamaConnected ? "Ollama connected" : "Ollama not connected")
                        .font(.system(size: 13))
                    Spacer()
                }
            }
        }
    }

    private func statCard(icon: String, value: String, label: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(.background)
                .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.15))
        )
    }

    // MARK: - Stats Helpers

    private func loadStats() {
        let records = HistoryService.shared.loadAll()
        stats.totalDictations = records.count
        stats.totalSpeakingSeconds = records.reduce(0) { $0 + $1.duration }
        stats.totalWords = records.reduce(0) { total, record in
            let text = record.processedText ?? record.rawTranscription ?? ""
            return total + text.split(separator: " ").count
        }
        stats.completedCount = records.filter { $0.status == .completed }.count
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        if seconds < 60 {
            return "\(Int(seconds))s"
        } else if seconds < 3600 {
            return String(format: "%.1fm", seconds / 60)
        } else {
            return String(format: "%.1fh", seconds / 3600)
        }
    }

    private func formatNumber(_ n: Int) -> String {
        if n >= 1000 {
            return String(format: "%.1fk", Double(n) / 1000)
        }
        return "\(n)"
    }

    private func formatTimeSaved(_ words: Int) -> String {
        // Typing ~40 WPM vs speaking ~150 WPM
        let minutesSaved = Double(words) * (1.0 / 40.0 - 1.0 / 150.0)
        if minutesSaved < 1 {
            return "\(max(0, Int(minutesSaved * 60)))s"
        } else if minutesSaved < 60 {
            return String(format: "%.0fm", minutesSaved)
        } else {
            return String(format: "%.1fh", minutesSaved / 60)
        }
    }

    // MARK: - Hotkey

    private var hotkeyContent: some View {
        settingsSection("Trigger Key") {
            HotkeyRecorderView(keyCode: $hotkeyKeyCode, isModifierKey: $hotkeyIsModifier)
                .padding(.vertical, 8)
                .onChange(of: hotkeyKeyCode) { _, _ in
                    if let appDelegate = NSApp.delegate as? AppDelegate {
                        appDelegate.orchestrator.hotkeyService.restart()
                    }
                }

            if hotkeyKeyCode == 0x3F {
                Text("On modern Macs, go to System Settings → Keyboard → \"Press Globe key to\" → \"Do Nothing\" for the Fn key to work as a hotkey.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - LLM

    private var llmContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsSection("Ollama Configuration") {
                LabeledContent("Ollama URL") {
                    TextField("", text: $ollamaURL)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 300)
                }

                LabeledContent("Model ID") {
                    TextField("", text: $ollamaModel)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 300)
                }

                HStack {
                    Button("Test Connection") {
                        Task {
                            let service = TextProcessingService()
                            do {
                                try await service.healthCheck()
                                connectionTestResult = .success
                            } catch {
                                connectionTestResult = .failure(error.localizedDescription)
                            }
                        }
                    }

                    if let result = connectionTestResult {
                        switch result {
                        case .success:
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text("Connected").foregroundStyle(.green)
                        case .failure(let msg):
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.red)
                            Text(msg).foregroundStyle(.red).lineLimit(2)
                        }
                    }
                }

                Toggle("Skip text processing (paste raw Whisper output)", isOn: $skipTextProcessing)
            }

            settingsSection("System Prompt") {
                TextEditor(text: $systemPrompt)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.3))
                    )

                Button("Reset to Default") {
                    systemPrompt = TextProcessingService.defaultSystemPrompt
                }
            }
        }
    }

    // MARK: - History

    private var filteredHistoryRecords: [DictationRecord] {
        if historySearchText.isEmpty { return historyRecords }
        return historyRecords.filter { record in
            let text = record.processedText ?? record.rawTranscription ?? ""
            return text.localizedCaseInsensitiveContains(historySearchText)
        }
    }

    private var historyContent: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search dictations...", text: $historySearchText)
                    .textFieldStyle(.plain)
                if !historySearchText.isEmpty {
                    Button {
                        historySearchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(.quaternary.opacity(0.5))

            Divider()

            if filteredHistoryRecords.isEmpty {
                ContentUnavailableView(
                    historySearchText.isEmpty ? "No Dictations Yet" : "No Results",
                    systemImage: historySearchText.isEmpty ? "waveform" : "magnifyingglass",
                    description: Text(historySearchText.isEmpty
                        ? "Your dictation history will appear here."
                        : "No dictations match \"\(historySearchText)\".")
                )
            } else {
                List {
                    ForEach(filteredHistoryRecords) { record in
                        HistoryRowView(record: record, orchestrator: orchestrator) {
                            historyRecords = HistoryService.shared.loadAll()
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    // MARK: - General

    private var generalContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsSection("Startup") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        do {
                            if newValue {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            print("[Settings] Failed to update login item: \(error)")
                        }
                    }
            }

            settingsSection("History Storage") {
                Picker("Keep history for", selection: $historyRetentionDays) {
                    Text("1 Week").tag(7)
                    Text("1 Month").tag(30)
                    Text("3 Months").tag(90)
                    Text("6 Months").tag(180)
                    Text("1 Year").tag(365)
                    Text("Forever").tag(0)
                }

                let path = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                    .appendingPathComponent("Parrote").path
                LabeledContent("Audio storage") {
                    Text(path)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            settingsSection("Danger Zone") {
                Button("Clear All History", role: .destructive) {
                    HistoryService.shared.clearAll()
                }
            }
        }
    }

    // MARK: - Section Helper

    @ViewBuilder
    private func settingsSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(.background)
                    .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.secondary.opacity(0.15))
            )
        }
    }
}
