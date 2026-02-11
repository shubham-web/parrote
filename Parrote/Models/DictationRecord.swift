import Foundation

struct DictationRecord: Identifiable, Codable {
    let id: UUID
    let date: Date
    let audioFileName: String
    let duration: TimeInterval
    var rawTranscription: String?
    var processedText: String?
    var status: DictationStatus

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        audioFileName: String,
        duration: TimeInterval,
        rawTranscription: String? = nil,
        processedText: String? = nil,
        status: DictationStatus = .recording
    ) {
        self.id = id
        self.date = date
        self.audioFileName = audioFileName
        self.duration = duration
        self.rawTranscription = rawTranscription
        self.processedText = processedText
        self.status = status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        audioFileName = try container.decode(String.self, forKey: .audioFileName)
        duration = try container.decode(TimeInterval.self, forKey: .duration)
        rawTranscription = try container.decodeIfPresent(String.self, forKey: .rawTranscription)
        processedText = try container.decodeIfPresent(String.self, forKey: .processedText)
        status = try container.decode(DictationStatus.self, forKey: .status)

        // Handle date encoded as either Double (timeIntervalSinceReferenceDate) or ISO 8601 string
        if let timeInterval = try? container.decode(Double.self, forKey: .date) {
            date = Date(timeIntervalSinceReferenceDate: timeInterval)
        } else if let dateString = try? container.decode(String.self, forKey: .date) {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let parsed = formatter.date(from: dateString) {
                date = parsed
            } else {
                // Try without fractional seconds
                formatter.formatOptions = [.withInternetDateTime]
                date = formatter.date(from: dateString) ?? Date()
            }
        } else {
            date = Date()
        }
    }
}

enum DictationStatus: Codable, Equatable {
    case recording
    case transcribing
    case processing
    case completed
    case failedTranscription(error: String)
    case failedProcessing(error: String)

    var isFailure: Bool {
        switch self {
        case .failedTranscription, .failedProcessing: return true
        default: return false
        }
    }

    var displayLabel: String {
        switch self {
        case .recording: return "Recording"
        case .transcribing: return "Transcribing"
        case .processing: return "Processing"
        case .completed: return "Completed"
        case .failedTranscription: return "Transcription Failed"
        case .failedProcessing: return "Processing Failed"
        }
    }
}
