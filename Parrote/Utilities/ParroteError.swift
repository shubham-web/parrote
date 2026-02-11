import Foundation

enum ParroteError: LocalizedError {
    case audioFormatError
    case audioConverterError
    case recordingTooShort
    case transcriptionFailed(String)
    case ollamaNotReachable
    case ollamaModelNotFound(String)
    case ollamaTimeout
    case ollamaBadResponse(String)
    case pasteFailed(String)

    var errorDescription: String? {
        switch self {
        case .audioFormatError:
            return "Failed to create audio format for recording."
        case .audioConverterError:
            return "Failed to create audio converter."
        case .recordingTooShort:
            return "Recording was too short (< 0.5s)."
        case .transcriptionFailed(let detail):
            return "Transcription failed: \(detail)"
        case .ollamaNotReachable:
            return "Cannot reach Ollama. Is it running?"
        case .ollamaModelNotFound(let model):
            return "Model '\(model)' not found. Run: ollama pull \(model)"
        case .ollamaTimeout:
            return "Ollama request timed out."
        case .ollamaBadResponse(let detail):
            return "Unexpected Ollama response: \(detail)"
        case .pasteFailed(let detail):
            return "Paste failed: \(detail)"
        }
    }
}
