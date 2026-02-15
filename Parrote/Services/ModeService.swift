import Foundation

/// Manages dictation modes: built-in presets, custom user modes, and per-app mode mappings.
@MainActor
final class ModeService {
    static let shared = ModeService()

    private let fileManager = FileManager.default

    private var appSupportDir: URL {
        let dir = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Parrote", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var customModesURL: URL {
        appSupportDir.appendingPathComponent("custom_modes.json")
    }

    private var appMappingsURL: URL {
        appSupportDir.appendingPathComponent("app_mode_mappings.json")
    }

    // MARK: - In-memory cache

    private var _customModes: [DictationMode]?
    private var _appMappings: [String: UUID]?  // bundleIdentifier -> mode ID

    // MARK: - Public API

    /// All available modes: built-ins + custom.
    var allModes: [DictationMode] {
        DictationMode.allBuiltins + customModes
    }

    var customModes: [DictationMode] {
        if let cached = _customModes { return cached }
        let loaded = loadCustomModes()
        _customModes = loaded
        return loaded
    }

    var appMappings: [String: UUID] {
        if let cached = _appMappings { return cached }
        var loaded = loadAppMappings()
        // Seed default mappings on first launch
        if loaded.isEmpty && !UserDefaults.standard.bool(forKey: "hasSeededAppMappings") {
            loaded = Self.defaultAppMappings
            _appMappings = loaded
            saveAppMappings(loaded)
            UserDefaults.standard.set(true, forKey: "hasSeededAppMappings")
        } else {
            _appMappings = loaded
        }
        return loaded
    }

    /// Default app-to-mode mappings shipped with Parrote.
    static let defaultAppMappings: [String: UUID] = [
        // IDEs / Code Editors → Prompt mode
        "com.microsoft.VSCode": DictationMode.prompt.id,
        "com.microsoft.VSCodeInsiders": DictationMode.prompt.id,
        "dev.zed.Zed": DictationMode.prompt.id,
        "com.sublimetext.4": DictationMode.prompt.id,
        "com.jetbrains.intellij": DictationMode.prompt.id,
        "com.googlecode.iterm2": DictationMode.prompt.id,
        // Terminals → Prompt mode
        "dev.warp.Warp-Stable": DictationMode.prompt.id,
        "com.apple.Terminal": DictationMode.prompt.id,
        // Email → Email mode
        "com.apple.mail": DictationMode.email.id,
        // Chat / Messaging → Message mode
        "com.tinyspeck.slackmacgap": DictationMode.message.id,
        "ru.keepcoder.Telegram": DictationMode.message.id,
        "com.hnc.Discord": DictationMode.message.id,
        "com.microsoft.teams2": DictationMode.message.id,
        "net.whatsapp.WhatsApp": DictationMode.message.id,
    ]

    /// Whether the user has manually selected a specific mode (not "Auto").
    var isAutoMode: Bool {
        let raw = UserDefaults.standard.string(forKey: "defaultModeID") ?? ""
        return raw.isEmpty || raw == "auto"
    }

    /// The manually selected mode, or nil if in Auto mode.
    var manualMode: DictationMode? {
        guard !isAutoMode else { return nil }
        let defaultID = UserDefaults.standard.string(forKey: "defaultModeID")
            .flatMap { UUID(uuidString: $0) }
        if let id = defaultID, let mode = allModes.first(where: { $0.id == id }) {
            return mode
        }
        return nil
    }

    /// Resolve which mode to use for a given frontmost app.
    /// Priority: manual override > app mapping > Normal fallback.
    func resolveMode(forBundleId bundleId: String?) -> DictationMode {
        // If user has manually selected a mode, always use it
        if let manual = manualMode {
            return manual
        }
        // Auto mode: check app mapping
        if let bundleId, let modeID = appMappings[bundleId],
           let mode = allModes.first(where: { $0.id == modeID }) {
            return mode
        }
        return .normal
    }

    /// Detect if transcription starts with a voice prefix like "email:", "slack:", etc.
    /// Returns the matching mode name and the text with the prefix stripped.
    func detectVoicePrefix(in text: String) -> (modeName: String, strippedText: String)? {
        let prefixes: [(prefix: String, modeName: String)] = [
            ("normal:", "Normal"),
            ("email:", "Email"),
            ("message:", "Message"),
            ("slack:", "Message"),  // alias
            ("prompt:", "Instructions / Prompt"),
            ("instructions:", "Instructions / Prompt"),  // alias
        ]

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        for entry in prefixes {
            if trimmed.lowercased().hasPrefix(entry.prefix) {
                let stripped = String(trimmed.dropFirst(entry.prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return (entry.modeName, stripped)
            }
        }

        // Also check custom modes by name
        for mode in customModes {
            let prefix = mode.name.lowercased() + ":"
            if trimmed.lowercased().hasPrefix(prefix) {
                let stripped = String(trimmed.dropFirst(prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return (mode.name, stripped)
            }
        }

        return nil
    }

    /// Find a mode by name (case-insensitive).
    func mode(named name: String) -> DictationMode? {
        allModes.first { $0.name.lowercased() == name.lowercased() }
    }

    // MARK: - Custom Mode CRUD

    func addCustomMode(_ mode: DictationMode) {
        var modes = customModes
        modes.append(mode)
        _customModes = modes
        saveCustomModes(modes)
    }

    func updateCustomMode(_ mode: DictationMode) {
        var modes = customModes
        guard let index = modes.firstIndex(where: { $0.id == mode.id }) else { return }
        modes[index] = mode
        _customModes = modes
        saveCustomModes(modes)
    }

    func removeCustomMode(id: UUID) {
        var modes = customModes
        modes.removeAll { $0.id == id }
        _customModes = modes
        saveCustomModes(modes)

        // Also remove any app mappings referencing this mode
        var mappings = appMappings
        mappings = mappings.filter { $0.value != id }
        _appMappings = mappings
        saveAppMappings(mappings)
    }

    // MARK: - App Mapping CRUD

    func setAppMapping(bundleId: String, modeID: UUID) {
        var mappings = appMappings
        mappings[bundleId] = modeID
        _appMappings = mappings
        saveAppMappings(mappings)
    }

    func removeAppMapping(bundleId: String) {
        var mappings = appMappings
        mappings.removeValue(forKey: bundleId)
        _appMappings = mappings
        saveAppMappings(mappings)
    }

    // MARK: - Persistence

    private func loadCustomModes() -> [DictationMode] {
        guard let data = try? Data(contentsOf: customModesURL) else { return [] }
        return (try? JSONDecoder().decode([DictationMode].self, from: data)) ?? []
    }

    private func saveCustomModes(_ modes: [DictationMode]) {
        guard let data = try? JSONEncoder().encode(modes) else { return }
        try? data.write(to: customModesURL, options: .atomic)
    }

    private func loadAppMappings() -> [String: UUID] {
        guard let data = try? Data(contentsOf: appMappingsURL) else { return [:] }
        return (try? JSONDecoder().decode([String: UUID].self, from: data)) ?? [:]
    }

    private func saveAppMappings(_ mappings: [String: UUID]) {
        guard let data = try? JSONEncoder().encode(mappings) else { return }
        try? data.write(to: appMappingsURL, options: .atomic)
    }
}
