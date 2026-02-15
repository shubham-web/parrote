import SwiftUI
import AVFoundation

/// Onboarding Step 2: Live waveform mic test.
struct MicTestStepView: View {
    let onContinue: () -> Void
    let onBack: () -> Void

    @State private var audioLevels: [Float] = []
    @State private var audioEngine: AVAudioEngine?

    private var currentMicName: String {
        AVCaptureDevice.default(for: .audio)?.localizedName ?? "built-in mic"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                stopListening()
                onBack()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Back")
                }
                .font(.system(size: 13))
            }
            .buttonStyle(.plain)
            .padding(.leading, 40)
            .padding(.top, 20)

            Spacer().frame(height: 24)

            Text("Speak to test your\nmicrophone")
                .font(.system(size: 28, weight: .bold))
                .padding(.horizontal, 40)

            Text("Your \(currentMicName) will ensure optimal transcription.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 40)
                .padding(.top, 8)

            Spacer()

            // Large waveform
            HStack {
                Spacer()
                WaveformView(levels: audioLevels, barCount: 30, maxHeight: 60, minHeight: 4)
                    .frame(width: 300, height: 60)
                Spacer()
            }

            Spacer()

            Text("Do you see the bars moving while you speak?")
                .font(.system(size: 14, weight: .medium))
                .padding(.horizontal, 40)

            Spacer().frame(height: 20)

            // Action buttons
            HStack(spacing: 16) {
                Button("No, change microphone") {
                    // Open System Settings → Sound
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)

                Button("Yes, continue") {
                    stopListening()
                    onContinue()
                }
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
            .padding(.horizontal, 40)
            .padding(.bottom, 32)
        }
        .onAppear { startListening() }
        .onDisappear { stopListening() }
    }

    private func startListening() {
        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            let rms = calculateRMS(buffer: buffer)
            DispatchQueue.main.async {
                audioLevels.append(rms)
                if audioLevels.count > 30 {
                    audioLevels.removeFirst(audioLevels.count - 30)
                }
            }
        }

        engine.prepare()
        try? engine.start()
        self.audioEngine = engine
    }

    private func stopListening() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
    }
}

private func calculateRMS(buffer: AVAudioPCMBuffer) -> Float {
    guard let channelData = buffer.floatChannelData else { return 0 }
    let frames = Int(buffer.frameLength)
    let data = channelData[0]

    var sum: Float = 0
    for i in 0..<frames {
        sum += data[i] * data[i]
    }

    let rms = sqrt(sum / Float(max(frames, 1)))
    return min(rms * 5, 1.0)
}
