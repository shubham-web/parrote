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

    // Transcription
    @AppStorage("selectedLanguage") private var selectedLanguage: String = "en"

    // Output
    @AppStorage("pasteMode") private var pasteMode: String = "autoPaste"

    // History / General
    @AppStorage("historyRetentionDays") private var historyRetentionDays: Int = 0
    @AppStorage("launchAtLogin") private var launchAtLogin: Bool = false

    @State private var selectedPage: SettingsPage = .home
    @State private var connectionTestResult: ConnectionTestResult?
    @State private var stats = DictationStats()
    @State private var historyRecords: [DictationRecord] = []
    @State private var historySearchText = ""
    @State private var showClearHistoryConfirmation = false

    // Modes
    @State private var modes: [DictationMode] = []
    @State private var editingMode: DictationMode?
    @State private var isAddingMode = false
    @State private var newModeName = ""
    @State private var newModeIcon = "text.bubble"
    @State private var newModePrompt = ""

    // App-to-Mode Mapping
    @State private var appMappings: [String: UUID] = [:]
    @State private var isAddingMapping = false
    @State private var newMappingApp = ""
    @State private var newMappingModeId: UUID?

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
        case modes
        case history
        case general

        var id: String { rawValue }

        var label: String {
            switch self {
            case .home: "Home"
            case .hotkey: "Hotkey"
            case .llm: "LLM"
            case .modes: "Modes"
            case .history: "History"
            case .general: "General"
            }
        }

        var icon: String {
            switch self {
            case .home: "house.fill"
            case .hotkey: "keyboard"
            case .llm: "brain"
            case .modes: "text.bubble"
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
            reloadModes()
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
                    .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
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
                        case .modes: modesContent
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

            // Version + Update
            UpdateCheckView()
        }
    }

    // MARK: - App Update Check
    struct UpdateCheckView: View {
        @StateObject private var updateService = UpdateService.shared
        @Environment(\.openWindow) private var openWindow

        var body: some View {
            VStack(spacing: 8) {
                if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
                    Text("Version \(version) (\(build))")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }

                if updateService.isDownloading {
                    ProgressView(value: updateService.downloadProgress)
                        .progressViewStyle(.linear)
                        .frame(maxWidth: 200)
                    Text("Downloading update...")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else if updateService.updateAvailable, let latest = updateService.latestVersion {
                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.circle.fill")
                                .foregroundStyle(.blue)
                            Text("v\(latest) available")
                                .font(.system(size: 12, weight: .medium))
                            Button("Update Now") {
                                Task { await updateService.downloadAndInstall() }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        HStack(spacing: 4) {
                            Text("After updating, you'll need to re-grant permissions.")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Button("Re-run Setup") {
                                UserDefaults.standard.set(0, forKey: "onboardingStep")
                                UserDefaults.standard.set(false, forKey: "hasCompletedOnboarding")
                                openWindow(id: "onboarding")
                            }
                            .font(.system(size: 10))
                            .buttonStyle(.plain)
                    .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
                            .foregroundStyle(.blue)
                        }
                    }
                } else if updateService.isChecking {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Checking for updates...")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Button("Check for Updates") {
                        Task { await updateService.checkForUpdate() }
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
                    .font(.system(size: 11))
                    .foregroundStyle(.blue)
                }

                if let error = updateService.error {
                    Text(error)
                        .font(.system(size: 10))
                        .foregroundStyle(.red)
                }
            }
            .frame(maxWidth: .infinity)
            .onAppear {
                Task { await updateService.checkForUpdate() }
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

    private static let languageOptions: [(String, String)] = [
        ("Auto-detect", "auto"),
        ("English", "en"),
        ("Spanish", "es"),
        ("French", "fr"),
        ("German", "de"),
        ("Italian", "it"),
        ("Portuguese", "pt"),
        ("Japanese", "ja"),
        ("Chinese", "zh"),
        ("Korean", "ko"),
        ("Hindi", "hi"),
        ("Arabic", "ar"),
        ("Russian", "ru"),
        ("Dutch", "nl"),
        ("Polish", "pl"),
        ("Turkish", "tr"),
    ]

    private var llmContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsSection("Transcription") {
                Picker("Language", selection: $selectedLanguage) {
                    ForEach(Self.languageOptions, id: \.1) { name, code in
                        Text(name).tag(code)
                    }
                }
            }

            settingsSection("Output") {
                Picker("After dictation", selection: $pasteMode) {
                    Text("Auto-Paste").tag("autoPaste")
                    Text("Copy to Clipboard").tag("copyOnly")
                }
            }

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
                    .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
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
                    showClearHistoryConfirmation = true
                }
                .confirmationDialog(
                    "Are you sure?",
                    isPresented: $showClearHistoryConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Clear All History", role: .destructive) {
                        HistoryService.shared.clearAll()
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This cannot be undone.")
                }
            }
        }
    }

    // MARK: - Modes

    private static let modeIconOptions = [
        "text.bubble", "doc.text", "envelope", "note.text",
        "list.bullet", "brain", "terminal", "globe",
        "pencil", "book", "graduationcap", "briefcase",
    ]

    @State private var showModesInfo = false

    private var modesContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsSection("Dictation Modes") {
                HStack {
                    Text("Modes change how Ollama processes your speech into text.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        showModesInfo = true
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.system(size: 14))
                            .foregroundStyle(.blue)
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
                    .popover(isPresented: $showModesInfo, arrowEdge: .trailing) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("How Dictation Modes Work")
                                .font(.system(size: 14, weight: .bold))

                            VStack(alignment: .leading, spacing: 8) {
                                modeInfoRow(icon: "sparkles", title: "Auto Mode (Default)",
                                    detail: "When set to \"Auto\" in the menu bar, Parrote detects the frontmost app and picks the right mode automatically. VS Code → Instructions/Prompt, Mail → Email, Slack → Message, etc.")

                                modeInfoRow(icon: "hand.tap", title: "Manual Override",
                                    detail: "Select a specific mode from the menu bar to always use that mode, regardless of which app is active. Switch back to \"Auto\" to re-enable app detection.")

                                modeInfoRow(icon: "mic.badge.plus", title: "Voice Prefix Override",
                                    detail: "Start your dictation with a mode name and colon to override for that one dictation. Example: say \"email: Hey John...\" to force Email mode.")

                                modeInfoRow(icon: "text.bubble", title: "Available Prefixes",
                                    detail: "normal: • email: • message: • slack: • prompt: • instructions: — or any custom mode name you create.")

                                modeInfoRow(icon: "gearshape.2", title: "App Mappings",
                                    detail: "Configure which mode each app uses below. Parrote ships with defaults for VS Code, Terminal, Warp, Mail, Slack, Discord, Teams, WhatsApp, and Telegram.")
                            }
                        }
                        .padding(16)
                        .frame(width: 340)
                    }
                }
                ForEach(modes) { mode in
                    HStack {
                        Image(systemName: mode.icon)
                            .frame(width: 24)
                        Text(mode.name)
                            .font(.system(size: 13))
                        if mode.isBuiltin {
                            Text("Built-in")
                                .font(.system(size: 10))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.quaternary, in: Capsule())
                        }
                        Spacer()
                        if !mode.isBuiltin {
                            Button {
                                editingMode = mode
                                newModeName = mode.name
                                newModeIcon = mode.icon
                                newModePrompt = mode.systemPrompt
                                isAddingMode = true
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 11))
                            }
                            .buttonStyle(.plain)
                    .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }

                            Button(role: .destructive) {
                                ModeService.shared.removeCustomMode(id: mode.id)
                                reloadModes()
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                            }
                            .buttonStyle(.plain)
                    .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
                        }
                    }
                }

                Button("Add Custom Mode") {
                    editingMode = nil
                    newModeName = ""
                    newModeIcon = "text.bubble"
                    newModePrompt = ""
                    isAddingMode = true
                }
            }

            if isAddingMode {
                settingsSection(editingMode == nil ? "New Mode" : "Edit Mode") {
                    LabeledContent("Name") {
                        TextField("Mode name", text: $newModeName)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 200)
                    }

                    LabeledContent("Icon") {
                        HStack(spacing: 4) {
                            ForEach(Self.modeIconOptions, id: \.self) { icon in
                                Button {
                                    newModeIcon = icon
                                } label: {
                                    Image(systemName: icon)
                                        .frame(width: 28, height: 28)
                                        .background(
                                            RoundedRectangle(cornerRadius: 4)
                                                .fill(newModeIcon == icon ? Color.accentColor.opacity(0.2) : Color.clear)
                                        )
                                }
                                .buttonStyle(.plain)
                    .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
                            }
                        }
                    }

                    Text("System Prompt")
                        .font(.system(size: 12, weight: .medium))
                    TextEditor(text: $newModePrompt)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(height: 100)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.secondary.opacity(0.3))
                        )

                    HStack {
                        Button("Cancel") {
                            isAddingMode = false
                            editingMode = nil
                        }
                        Button(editingMode == nil ? "Add" : "Save") {
                            saveMode()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(newModeName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }

            settingsSection("App-to-Mode Mapping") {
                if appMappings.isEmpty && !isAddingMapping {
                    Text("No app mappings configured. Add one to auto-select a mode for specific apps.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                ForEach(Array(appMappings.keys.sorted()), id: \.self) { bundleId in
                    if let modeId = appMappings[bundleId],
                       let mode = modes.first(where: { $0.id == modeId }) {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(appName(for: bundleId))
                                    .font(.system(size: 12, weight: .medium))
                                Text(bundleId)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            Image(systemName: mode.icon)
                            Text(mode.name)
                                .font(.system(size: 12))
                            Button(role: .destructive) {
                                ModeService.shared.removeAppMapping(bundleId: bundleId)
                                reloadModes()
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                            }
                            .buttonStyle(.plain)
                    .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
                        }
                    }
                }

                if isAddingMapping {
                    HStack {
                        TextField("App name or bundle ID", text: $newMappingApp)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 200)

                        Picker("Mode", selection: $newMappingModeId) {
                            Text("Select...").tag(nil as UUID?)
                            ForEach(modes) { mode in
                                Text(mode.name).tag(mode.id as UUID?)
                            }
                        }
                        .frame(maxWidth: 150)

                        Button("Add") {
                            if let modeId = newMappingModeId, !newMappingApp.isEmpty {
                                ModeService.shared.setAppMapping(bundleId: newMappingApp, modeID: modeId)
                                isAddingMapping = false
                                newMappingApp = ""
                                newMappingModeId = nil
                                reloadModes()
                            }
                        }
                        .disabled(newMappingApp.isEmpty || newMappingModeId == nil)

                        Button("Cancel") {
                            isAddingMapping = false
                        }
                    }
                } else {
                    Button("Add Mapping") {
                        isAddingMapping = true
                    }
                }
            }
        }
    }

    private func modeInfoRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(.blue)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    /// Try to resolve a human-readable app name from a bundle identifier.
    private func appName(for bundleId: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId),
           let bundle = Bundle(url: url),
           let name = bundle.infoDictionary?["CFBundleName"] as? String ?? bundle.infoDictionary?["CFBundleDisplayName"] as? String {
            return name
        }
        // Fallback: extract last component from bundle ID
        return bundleId.components(separatedBy: ".").last ?? bundleId
    }

    private func reloadModes() {
        modes = ModeService.shared.allModes
        appMappings = ModeService.shared.appMappings
    }

    private func saveMode() {
        let name = newModeName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }

        if let existing = editingMode {
            var updated = existing
            updated.name = name
            updated.icon = newModeIcon
            updated.systemPrompt = newModePrompt
            ModeService.shared.updateCustomMode(updated)
        } else {
            let mode = DictationMode(
                id: UUID(),
                name: name,
                systemPrompt: newModePrompt,
                icon: newModeIcon,
                isBuiltin: false
            )
            ModeService.shared.addCustomMode(mode)
        }
        isAddingMode = false
        editingMode = nil
        reloadModes()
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
