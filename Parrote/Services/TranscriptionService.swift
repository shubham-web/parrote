import Foundation
import WhisperKit

/// Wraps WhisperKit for on-device speech-to-text using the large-v3-turbo model.
@MainActor
final class TranscriptionService: ObservableObject {
    private var whisperKit: WhisperKit?
    @Published var isModelLoaded = false
    @Published var loadingProgress: Double = 0

    private let modelVariant = "openai_whisper-large-v3_turbo"

    /// Load the Whisper model asynchronously. Called at app startup.
    /// First launch downloads ~1.5GB; subsequent launches load from cache.
    func loadModel() async {
        do {
            // Step 1: Download model with progress tracking
            print("[TranscriptionService] Downloading model: \(modelVariant)...")
            let modelFolder = try await WhisperKit.download(
                variant: modelVariant,
                progressCallback: { [weak self] progress in
                    Task { @MainActor in
                        // Download is roughly 0–90% of the total; loading/prewarm is the last 10%
                        self?.loadingProgress = progress.fractionCompleted * 0.9
                    }
                }
            )
            print("[TranscriptionService] Model downloaded to: \(modelFolder.path)")

            // Step 2: Initialize WhisperKit with the downloaded model
            let config = WhisperKitConfig(
                model: modelVariant,
                modelFolder: modelFolder.path,
                prewarm: true,
                download: false
            )
            let kit = try await WhisperKit(config)
            self.whisperKit = kit
            self.isModelLoaded = true
            self.loadingProgress = 1.0
            print("[TranscriptionService] Model loaded and ready")
        } catch {
            print("[TranscriptionService] Failed to load model: \(error)")
            self.isModelLoaded = false
        }
    }

    /// Transcribe a WAV audio file to text.
    /// - Parameters:
    ///   - audioURL: Path to the audio file.
    ///   - language: Language code (e.g. "en", "es"). Pass "auto" or nil for auto-detection.
    func transcribe(audioURL: URL, language: String? = nil) async throws -> String {
        guard let whisperKit else {
            throw ParroteError.transcriptionFailed("WhisperKit model not loaded")
        }

        let resolvedLanguage: String? = (language == nil || language == "auto") ? nil : language

        let options = DecodingOptions(
            task: .transcribe,
            language: resolvedLanguage
        )

        let results: [TranscriptionResult] = try await whisperKit.transcribe(
            audioPath: audioURL.path,
            decodeOptions: options
        )

        guard let result = results.first, !result.text.isEmpty else {
            throw ParroteError.transcriptionFailed("Empty transcription result")
        }

        return result.text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
    }
}
