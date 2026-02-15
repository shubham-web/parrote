import SwiftUI
import Carbon.HIToolbox

/// Onboarding Step 4: Try-it-out demo with a sample phrase.
struct DictateStepView: View {
    @EnvironmentObject var orchestrator: Orchestrator
    @EnvironmentObject var appState: AppState
    let onComplete: () -> Void
    let onBack: () -> Void

    @AppStorage("hotkeyKeyCode") private var hotkeyKeyCode: Int = kVK_RightOption
    @AppStorage("hotkeyIsModifier") private var hotkeyIsModifier: Bool = true

    @State private var showDemo = false
    @State private var demoResult: String?
    @State private var ollamaWarning: String?

    private let samplePhrase = "The quick brown fox jumps over the lazy dog."

    private var keyName: String {
        HotkeyRecorderView.displayName(for: hotkeyKeyCode, isModifier: hotkeyIsModifier)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Back button
            HStack {
                Button {
                    onBack()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                    .font(.system(size: 13))
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(.leading, 40)
            .padding(.top, 20)

            Spacer()

            if !showDemo {
                // Initial state: "Now, Dictate"
                VStack(spacing: 16) {
                    Text("Now, **Dictate**")
                        .font(.system(size: 36, weight: .regular))

                    Text("You will be asked to read some brief samples.")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)

                    if let warning = ollamaWarning {
                        VStack(spacing: 8) {
                            Text(warning)
                                .font(.system(size: 12))
                                .foregroundStyle(.orange)
                                .multilineTextAlignment(.center)

                            HStack(spacing: 12) {
                                Button("Retry") {
                                    checkOllama()
                                }
                                .buttonStyle(.bordered)

                                Button("Skip for now") {
                                    ollamaWarning = nil
                                    showDemo = true
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 8)
                    }

                    Button("Continue") {
                        Task {
                            await checkOllamaAsync()
                            if ollamaWarning == nil {
                                showDemo = true
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.top, 8)
                }
            } else {
                // Demo state
                VStack(spacing: 20) {
                    // Model download/loading progress
                    if !appState.isWhisperModelLoaded {
                        VStack(spacing: 12) {
                            ProgressView(value: appState.whisperLoadingProgress) {
                                Text(appState.whisperLoadingProgress < 0.9
                                     ? "Downloading Whisper model..."
                                     : "Loading model...")
                                    .font(.system(size: 13, weight: .medium))
                            }
                            .frame(width: 250)

                            Text("\(Int(appState.whisperLoadingProgress * 100))%")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)

                            Text("First launch requires a ~1.5 GB download.\nThis only happens once.")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                                .multilineTextAlignment(.center)
                        }
                    } else {
                        Text("Try saying this:")
                            .font(.system(size: 16, weight: .medium))

                        Text("\"\(samplePhrase)\"")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(.secondary)
                            .italic()
                            .padding(.horizontal, 40)
                            .multilineTextAlignment(.center)

                        Text(hotkeyKeyCode == kVK_CapsLock
                             ? "Press **\(keyName)** to start, speak, then press again to stop."
                             : "Hold the **\(keyName)** key, speak, then release.")
                            .font(.system(size: 13))
                            .foregroundStyle(.tertiary)

                        if appState.phase == .recording {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(.red)
                                    .frame(width: 10, height: 10)
                                Text("Recording...")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.red)
                            }
                        } else if appState.phase == .processing || appState.phase == .pasting {
                            ProgressView("Processing...")
                        }

                        if let result = demoResult {
                            VStack(spacing: 8) {
                                Text("Result:")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.secondary)

                                Text(result)
                                    .font(.system(size: 16))
                                    .padding()
                                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                            }

                            Button("Start using Parrote") {
                                onComplete()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .padding(.top, 12)
                        } else if appState.phase == .idle {
                            Button("Skip this step") {
                                onComplete()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)
                        }
                    }
                }
            }

            Spacer()
        }
        .onAppear {
            // Ensure the hotkey listener is running with the latest config
            orchestrator.hotkeyService.restart()
            // Clear any previous result
            appState.lastResultText = nil
            print("[DictateStep] Hotkey service restarted. keyCode=\(hotkeyKeyCode) isModifier=\(hotkeyIsModifier)")
        }
        .onChange(of: appState.lastResultText) { _, newValue in
            if let text = newValue, showDemo {
                demoResult = text
            }
        }
    }

    private func checkOllama() {
        Task {
            await checkOllamaAsync()
        }
    }

    @MainActor
    private func checkOllamaAsync() async {
        do {
            try await orchestrator.textProcessingService.healthCheck()
            ollamaWarning = nil
        } catch let error as ParroteError {
            ollamaWarning = error.errorDescription
        } catch {
            ollamaWarning = "Ollama is not running. Run `ollama serve` and `ollama pull gemma3:12b` in Terminal."
        }
    }
}
