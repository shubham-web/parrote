import SwiftUI

enum DictationPhase {
    case idle
    case recording
    case processing
    case pasting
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

    /// Whether onboarding has been completed
    @AppStorage("hasCompletedOnboarding") var hasCompletedOnboarding = false
}
