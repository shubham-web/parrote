import SwiftUI
import Carbon.HIToolbox

/// Onboarding final step: Tell the user where to find the app.
struct CompletionStepView: View {
    let onClose: () -> Void

    @AppStorage("hotkeyKeyCode") private var hotkeyKeyCode: Int = kVK_RightOption
    @AppStorage("hotkeyIsModifier") private var hotkeyIsModifier: Bool = true

    private var keyName: String {
        HotkeyRecorderView.displayName(for: hotkeyKeyCode, isModifier: hotkeyIsModifier)
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)

            Text("You're all set!")
                .font(.system(size: 28, weight: .bold))
                .padding(.top, 16)

            Text("Parrote lives in your **menu bar**.")
                .font(.system(size: 16))
                .foregroundStyle(.secondary)
                .padding(.top, 8)

            // Menu bar hint
            HStack(spacing: 8) {
                Image(systemName: "waveform.circle")
                    .font(.system(size: 20))
                Text("Look for this icon at the top of your screen")
                    .font(.system(size: 14))
            }
            .padding(12)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            .padding(.top, 20)

            // Quick tips
            VStack(alignment: .leading, spacing: 8) {
                Label {
                    Text(hotkeyKeyCode == kVK_CapsLock
                         ? "Press **\(keyName)** to start dictating, press again to stop"
                         : "Hold **\(keyName)** to dictate, release to stop")
                        .font(.system(size: 13))
                } icon: {
                    Image(systemName: "keyboard")
                        .frame(width: 20)
                }

                Label {
                    Text("Click the menu bar icon for history & settings")
                        .font(.system(size: 13))
                } icon: {
                    Image(systemName: "gearshape")
                        .frame(width: 20)
                }
            }
            .padding(.top, 20)

            Spacer()

            Button("Close") {
                onClose()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.bottom, 32)
        }
    }
}
