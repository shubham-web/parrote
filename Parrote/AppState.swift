import SwiftUI

enum DictationPhase: Equatable {
    case idle
    case recording
    case processing
    case pasting
    case error(String)
}

enum PasteMode: String, CaseIterable, Identifiable {
    case autoPaste
    case copyOnly

    var id: String { rawValue }

    var displayLabel: String {
        switch self {
        case .autoPaste: return "Auto-Paste"
        case .copyOnly: return "Copy Only"
        }
    }
}

@MainActor
class AppState: ObservableObject {
    @Published var phase: DictationPhase = .idle
    @Published var audioLevels: [Float] = []
    @Published var isWhisperModelLoaded = false
    @Published var isOllamaConnected = false
    @Published var whisperLoadingProgress: Double = 0
    @Published var statusMessage: String?
    @Published var lastResultText: String?
    @Published var selectedLanguage: String = "en"
    @Published var currentModeName: String = "Auto"
    @Published var pasteMode: PasteMode = .autoPaste

    /// Whether onboarding has been completed
    @AppStorage("hasCompletedOnboarding") var hasCompletedOnboarding = false
}
