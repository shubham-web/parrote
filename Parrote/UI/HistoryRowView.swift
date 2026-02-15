import SwiftUI
import AppKit

/// Single dictation entry in the history list.
struct HistoryRowView: View {
    let record: DictationRecord
    let orchestrator: Orchestrator
    let onUpdate: () -> Void

    @State private var isRetrying = false
    @State private var showDeleteConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Header: timestamp + status
            HStack {
                Text(record.date, style: .relative)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                Text("·")
                    .foregroundStyle(.secondary)

                Text(formattedDuration)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                Spacer()

                textTypeBadge
                statusBadge
            }

            // Text preview
            Text(displayText)
                .font(.system(size: 13))
                .lineLimit(3)
                .textSelection(.enabled)

            // Actions
            HStack(spacing: 12) {
                Button {
                    let text = record.processedText ?? record.rawTranscription ?? ""
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }

                Button {
                    downloadAudio()
                } label: {
                    Label("Download Audio", systemImage: "arrow.down.circle")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }

                if record.status.isFailure {
                    Button {
                        retryRecord()
                    } label: {
                        Label(isRetrying ? "Retrying..." : "Retry", systemImage: "arrow.clockwise")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
                    .disabled(isRetrying)
                }

                Spacer()

                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .onHover { inside in if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
                .confirmationDialog(
                    "Delete this dictation?",
                    isPresented: $showDeleteConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Delete", role: .destructive) {
                        HistoryService.shared.deleteRecord(id: record.id)
                        onUpdate()
                    }
                    Button("Cancel", role: .cancel) {}
                }
            }
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var displayText: String {
        if let processed = record.processedText {
            return processed
        } else if let raw = record.rawTranscription {
            return raw
        } else {
            return "Transcription failed"
        }
    }

    private var formattedDuration: String {
        let seconds = Int(record.duration)
        if seconds < 60 {
            return "\(seconds)s"
        } else {
            return "\(seconds / 60)m \(seconds % 60)s"
        }
    }

    @ViewBuilder
    private var textTypeBadge: some View {
        if record.status == .completed {
            let isProcessed = record.processedText != nil && record.processedText != record.rawTranscription
            Text(isProcessed ? "Processed" : "Raw")
                .font(.system(size: 9, weight: .medium))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(isProcessed ? Color.blue.opacity(0.15) : Color.secondary.opacity(0.15))
                )
                .foregroundStyle(isProcessed ? .blue : .secondary)
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch record.status {
        case .completed:
            Label("Completed", systemImage: "checkmark.circle.fill")
                .font(.system(size: 10))
                .foregroundStyle(.green)
        case .failedTranscription:
            Label("Transcription Failed", systemImage: "exclamationmark.circle.fill")
                .font(.system(size: 10))
                .foregroundStyle(.red)
        case .failedProcessing:
            Label("Processing Failed", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
                .foregroundStyle(.orange)
        default:
            Text(record.status.displayLabel)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private func downloadAudio() {
        let audioURL = HistoryService.shared.audioURL(for: record)
        guard FileManager.default.fileExists(atPath: audioURL.path) else { return }

        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(record.id.uuidString.prefix(8)).wav"
        panel.allowedContentTypes = [.wav]
        panel.begin { response in
            guard response == .OK, let destURL = panel.url else { return }
            try? FileManager.default.copyItem(at: audioURL, to: destURL)
        }
    }

    private func retryRecord() {
        isRetrying = true
        Task {
            await orchestrator.retry(record: record)
            isRetrying = false
            onUpdate()
        }
    }
}
