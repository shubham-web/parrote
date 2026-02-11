import SwiftUI

/// The content displayed inside the nudge panel — adapts to the current dictation phase.
struct NudgeView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var orchestrator: Orchestrator

    var body: some View {
        HStack(spacing: 10) {
            // Cancel button — visible during recording and processing
            if appState.phase == .recording || appState.phase == .processing {
                Button {
                    if appState.phase == .recording {
                        orchestrator.cancelRecording()
                    } else {
                        orchestrator.cancelProcessing()
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            phaseIcon
            phaseContent

            // Confirm button — visible during recording only
            if appState.phase == .recording {
                Button {
                    orchestrator.confirmRecording()
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.green)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: Capsule())
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: appState.phase == .recording)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: appState.phase == .processing)
    }

    @ViewBuilder
    private var phaseIcon: some View {
        switch appState.phase {
        case .idle:
            EmptyView()
        case .recording:
            Circle()
                .fill(.red)
                .frame(width: 10, height: 10)
                .transition(.scale.combined(with: .opacity))
        case .processing:
            ProgressView()
                .controlSize(.small)
                .transition(.scale.combined(with: .opacity))
        case .pasting:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .transition(.scale.combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch appState.phase {
        case .idle:
            EmptyView()
        case .recording:
            WaveformView(levels: appState.audioLevels)
                .frame(width: 120, height: 24)
        case .processing:
            Text("Thinking...")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
        case .pasting:
            Text("Done")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}

// Allow DictationPhase to drive animations
extension DictationPhase: Equatable {}
