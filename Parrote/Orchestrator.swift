import Foundation
import SwiftUI
import Combine

/// Coordinates the full dictation pipeline:
/// record → save audio → transcribe → process → paste
@MainActor
final class Orchestrator: ObservableObject {
    let appState = AppState()
    let hotkeyService = HotkeyService()
    let audioService = AudioService()
    let transcriptionService = TranscriptionService()
    let textProcessingService = TextProcessingService()
    let pasteService = PasteService()
    let historyService = HistoryService.shared
    let permissionsManager = PermissionsManager()
    let modeService = ModeService.shared

    private var nudgePanelController: NudgePanelController?
    private var currentRecordID: UUID?
    private var pipelineTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    /// Bundle ID of the frontmost app when recording started.
    private var capturedBundleId: String?

    private let minimumRecordingDuration: TimeInterval = 0.5

    @AppStorage("selectedLanguage") private var selectedLanguage: String = "en"
    @AppStorage("pasteMode") private var pasteModeRaw: String = PasteMode.autoPaste.rawValue

    private var pasteMode: PasteMode {
        PasteMode(rawValue: pasteModeRaw) ?? .autoPaste
    }

    private lazy var startSound: NSSound? = {
        guard let url = Bundle.main.url(forResource: "start", withExtension: "wav") else { return nil }
        return NSSound(contentsOf: url, byReference: true)
    }()

    private lazy var completeSound: NSSound? = {
        guard let url = Bundle.main.url(forResource: "complete", withExtension: "wav") else { return nil }
        return NSSound(contentsOf: url, byReference: true)
    }()

    func setup() {
        nudgePanelController = NudgePanelController(appState: appState, orchestrator: self)

        // Wire audio levels to app state
        audioService.setLevelsHandler { [weak self] levels in
            self?.appState.audioLevels = levels
        }

        // Wire hotkey events
        // Capture frontmost app synchronously in the callback (runs on main run loop)
        // before async dispatch, so we get the correct app even on the first dictation
        // after switching apps.
        hotkeyService.onKeyDown = { [weak self] in
            let bundleId = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            Task { @MainActor in
                self?.onKeyDown(frontmostBundleId: bundleId)
            }
        }
        hotkeyService.onKeyUp = { [weak self] in
            Task { @MainActor in
                self?.onKeyUp()
            }
        }

        // Start hotkey listener (requires Accessibility)
        if permissionsManager.isAccessibilityGranted {
            hotkeyService.start()
        }

        // Wire transcription service progress to app state
        transcriptionService.$loadingProgress
            .receive(on: RunLoop.main)
            .assign(to: &appState.$whisperLoadingProgress)
        transcriptionService.$isModelLoaded
            .receive(on: RunLoop.main)
            .assign(to: &appState.$isWhisperModelLoaded)

        // Load Whisper model
        Task {
            await transcriptionService.loadModel()
        }

        // Check Ollama connectivity
        Task {
            do {
                try await textProcessingService.healthCheck()
                appState.isOllamaConnected = true
            } catch {
                appState.isOllamaConnected = false
            }
        }
    }

    /// Call after permissions are granted (e.g., after onboarding).
    func startHotkeyListener() {
        hotkeyService.start()
    }

    // MARK: - Pipeline

    private func onKeyDown(frontmostBundleId: String?) {
        // Guard: only start if idle
        guard appState.phase == .idle else { return }

        // If Whisper model isn't loaded yet, show a brief warning nudge
        guard appState.isWhisperModelLoaded else {
            appState.phase = .error("Model loading — please wait")
            nudgePanelController?.show()
            Task {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                appState.phase = .idle
                nudgePanelController?.dismiss()
            }
            return
        }

        // Use the pre-captured bundle ID (captured synchronously in the hotkey callback)
        capturedBundleId = frontmostBundleId

        // Resolve the expected mode early so the nudge can display it
        let earlyMode = modeService.resolveMode(forBundleId: frontmostBundleId)
        appState.currentModeName = earlyMode.name

        appState.phase = .recording
        startSound?.play()
        nudgePanelController?.show()

        do {
            let selectedUID = UserDefaults.standard.string(forKey: "selectedMicrophoneUID")
            try audioService.startRecording(deviceUID: selectedUID)
        } catch {
            print("[Orchestrator] Failed to start recording: \(error)")
            appState.phase = .idle
            nudgePanelController?.dismiss()
        }
    }

    private func onKeyUp() {
        guard appState.phase == .recording else { return }

        guard let audioURL = audioService.stopRecording() else {
            appState.phase = .idle
            nudgePanelController?.dismiss()
            return
        }

        // Check minimum duration
        if let duration = audioService.recordingDuration(), duration < minimumRecordingDuration {
            // Too short — show error feedback
            try? FileManager.default.removeItem(at: audioURL)
            appState.phase = .error("Recording too short")
            Task {
                try? await Task.sleep(nanoseconds: 1_500_000_000) // 1.5s
                appState.phase = .idle
                nudgePanelController?.dismiss()
            }
            return
        }

        // Get duration before moving the file
        let duration: TimeInterval
        if let d = durationOf(audioURL: audioURL) {
            duration = d
        } else {
            duration = 0
        }

        // Move audio to permanent storage immediately
        pipelineTask = Task {
            await runPipeline(tempAudioURL: audioURL, duration: duration)
        }
    }

    // MARK: - Cancel / Confirm (from NudgeView buttons)

    /// Cancel an in-progress recording — discard audio and reset.
    func cancelRecording() {
        guard appState.phase == .recording else { return }
        _ = audioService.stopRecording()
        appState.phase = .idle
        nudgePanelController?.dismiss()
    }

    /// Confirm the recording — equivalent to releasing the hotkey.
    func confirmRecording() {
        onKeyUp()
    }

    /// Cancel processing — abort the transcription/LLM pipeline.
    func cancelProcessing() {
        guard appState.phase == .processing else { return }
        pipelineTask?.cancel()
        pipelineTask = nil
        appState.phase = .idle
        appState.statusMessage = nil
        nudgePanelController?.dismiss()
    }

    private func runPipeline(tempAudioURL: URL, duration: TimeInterval) async {
        appState.phase = .processing

        // Move audio to permanent storage
        let audioFileName: String
        do {
            audioFileName = try historyService.moveAudioToPermanentStorage(tempURL: tempAudioURL)
        } catch {
            print("[Orchestrator] Failed to save audio: \(error)")
            appState.phase = .error("Failed to save audio")
            showErrorAndDismiss()
            return
        }

        // Create initial record
        var record = DictationRecord(
            audioFileName: audioFileName,
            duration: duration,
            status: .transcribing
        )
        historyService.save(record: record)

        // Transcribe
        let permanentAudioURL = historyService.audioURL(for: record)
        let rawText: String
        do {
            let language = selectedLanguage
            rawText = try await transcriptionService.transcribe(audioURL: permanentAudioURL, language: language)
            record.rawTranscription = rawText
            record.status = .processing
            historyService.save(record: record)
        } catch {
            record.status = .failedTranscription(error: error.localizedDescription)
            historyService.save(record: record)
            appState.phase = .error("Transcription failed")
            showErrorAndDismiss()
            return
        }

        // Resolve dictation mode:
        // 1. Voice prefix in transcription always wins
        // 2. Otherwise use whatever mode the user selected in the nudge picker
        //    (which was pre-set from app mapping / manual override in onKeyDown)
        var textToProcess = rawText
        let resolvedMode: DictationMode

        if let prefixResult = modeService.detectVoicePrefix(in: rawText),
           let mode = modeService.mode(named: prefixResult.modeName) {
            resolvedMode = mode
            textToProcess = prefixResult.strippedText
            appState.currentModeName = resolvedMode.name
        } else if let userPickedMode = modeService.mode(named: appState.currentModeName) {
            resolvedMode = userPickedMode
        } else {
            resolvedMode = .normal
        }

        // Process text
        let processedText: String
        do {
            processedText = try await textProcessingService.process(
                rawText: textToProcess,
                systemPrompt: resolvedMode.systemPrompt
            )
            record.processedText = processedText
        } catch {
            // Fallback: paste raw transcription
            record.status = .failedProcessing(error: error.localizedDescription)
            record.processedText = nil
            historyService.save(record: record)
            appState.statusMessage = "Processing failed — pasting raw text"

            // Paste raw text as fallback
            appState.lastResultText = textToProcess
            appState.phase = .pasting
            let isCopyOnly = pasteMode == .copyOnly
            do {
                try await pasteService.paste(text: textToProcess, copyOnly: isCopyOnly)
            } catch {
                print("[Orchestrator] Paste failed: \(error)")
            }
            showDoneAndDismiss()
            return
        }

        // Paste processed text
        appState.lastResultText = processedText
        appState.phase = .pasting
        let isCopyOnly = pasteMode == .copyOnly
        do {
            try await pasteService.paste(text: processedText, copyOnly: isCopyOnly)
        } catch {
            print("[Orchestrator] Paste failed: \(error)")
        }

        record.status = .completed
        historyService.save(record: record)

        showDoneAndDismiss()
    }

    /// Retry a failed dictation record from history.
    func retry(record: DictationRecord) async {
        var updated = record

        switch record.status {
        case .failedTranscription:
            let audioURL = historyService.audioURL(for: record)
            do {
                let rawText = try await transcriptionService.transcribe(audioURL: audioURL)
                updated.rawTranscription = rawText
                updated.status = .processing
                historyService.save(record: updated)

                let processedText = try await textProcessingService.process(rawText: rawText)
                updated.processedText = processedText
                updated.status = .completed
                historyService.save(record: updated)
            } catch {
                updated.status = .failedTranscription(error: error.localizedDescription)
                historyService.save(record: updated)
            }

        case .failedProcessing:
            guard let rawText = record.rawTranscription else { return }
            do {
                let processedText = try await textProcessingService.process(rawText: rawText)
                updated.processedText = processedText
                updated.status = .completed
                historyService.save(record: updated)
            } catch {
                updated.status = .failedProcessing(error: error.localizedDescription)
                historyService.save(record: updated)
            }

        default:
            break
        }
    }

    // MARK: - UI Helpers

    private func showErrorAndDismiss() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000) // 1.5s
            appState.phase = .idle
            appState.statusMessage = nil
            nudgePanelController?.dismiss()
        }
    }

    private func showDoneAndDismiss() {
        Task { @MainActor in
            completeSound?.play()
            appState.phase = .pasting // shows "Done" checkmark
            try? await Task.sleep(nanoseconds: 1_500_000_000) // 1.5s
            appState.phase = .idle
            appState.statusMessage = nil
            nudgePanelController?.dismiss()
        }
    }

    private func durationOf(audioURL: URL) -> TimeInterval? {
        guard let file = try? AVFoundation.AVAudioFile(forReading: audioURL) else { return nil }
        return Double(file.length) / file.processingFormat.sampleRate
    }
}

import AVFoundation
