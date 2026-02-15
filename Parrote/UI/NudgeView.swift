import SwiftUI

/// The content displayed inside the nudge panel — adapts to the current dictation phase.
struct NudgeView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var orchestrator: Orchestrator

    @AppStorage("pasteMode") private var pasteMode: String = PasteMode.autoPaste.rawValue

    var body: some View {
        HStack(spacing: 8) {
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
                        .font(.system(size: 16))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
                }
            }

            phaseIcon
            phaseContent

            // Confirm button — visible during recording only
            if appState.phase == .recording {
                Button {
                    orchestrator.confirmRecording()
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.green)
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: appState.phase)
    }

    @ViewBuilder
    private var phaseIcon: some View {
        switch appState.phase {
        case .idle:
            EmptyView()
        case .recording:
            Circle()
                .fill(.red)
                .frame(width: 8, height: 8)
                .padding(.trailing, 6)
                .transition(.scale.combined(with: .opacity))
        case .processing:
            ProgressView()
                .controlSize(.mini)
                .transition(.scale.combined(with: .opacity))
        case .pasting:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.green)
                .transition(.scale.combined(with: .opacity))
        case .error:
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.orange)
                .transition(.scale.combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch appState.phase {
        case .idle:
            EmptyView()
        case .recording:
            HStack(spacing: 10) {
                WaveformView(levels: appState.audioLevels)
                    .frame(width: 80, height: 16)

                // Subtle separator between waveform and mode picker
                RoundedRectangle(cornerRadius: 0.5)
                    .fill(.white.opacity(0.15))
                    .frame(width: 1, height: 14)

                modePickerBadge
            }
        case .processing:
            Text("Processing...")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        case .pasting:
            Text(pasteMode == PasteMode.copyOnly.rawValue ? "Copied to clipboard" : "Pasted")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        case .error(let message):
            Text(message)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.orange)
        }
    }

    /// Inline mode picker — shown during recording so the user can switch mode for this dictation.
    private var modePickerBadge: some View {
        let name = appState.currentModeName
        let currentMode = ModeService.shared.allModes.first(where: { $0.name == name })
        let displayName = shortenModeName(name)

        return Menu {
            ForEach(ModeService.shared.allModes) { mode in
                Button {
                    appState.currentModeName = mode.name
                } label: {
                    if mode.name == name {
                        Label(mode.name, systemImage: "checkmark")
                    } else {
                        Label(mode.name, systemImage: mode.icon)
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                if let icon = currentMode?.icon {
                    Image(systemName: icon)
                        .font(.system(size: 8))
                }
                Text(displayName)
                    .font(.system(size: 10, weight: .medium))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 7))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .foregroundStyle(.secondary)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .menuIndicator(.hidden)
        .onHover { inside in
            if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
    }

    /// Shorten long mode names for the compact nudge badge.
    private func shortenModeName(_ name: String) -> String {
        if name == "Instructions / Prompt" { return "Prompt" }
        return name
    }
}
