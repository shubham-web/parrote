import SwiftUI
import Carbon.HIToolbox

/// Onboarding Step 2: Choose your trigger key.
struct HotkeyStepView: View {
    let onContinue: () -> Void
    let onBack: () -> Void

    @AppStorage("hotkeyKeyCode") private var keyCode: Int = kVK_RightOption
    @AppStorage("hotkeyIsModifier") private var isModifierKey: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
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
            .padding(.leading, 40)
            .padding(.top, 20)

            Spacer().frame(height: 24)

            Text("Choose your trigger key")
                .font(.system(size: 28, weight: .bold))
                .padding(.horizontal, 40)

            Text(keyCode == kVK_CapsLock
                 ? "Press Caps Lock to start recording, press again to stop."
                 : "Hold this key to record, release to stop. Pick a key you don't use often.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 40)
                .padding(.top, 8)

            Spacer()

            HStack {
                Spacer()
                HotkeyRecorderView(keyCode: $keyCode, isModifierKey: $isModifierKey)
                Spacer()
            }

            Spacer()

            // Suggestions
            VStack(alignment: .leading, spacing: 8) {
                Text("Popular choices:")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    suggestionChip("Right Option", keyCode: kVK_RightOption, isModifier: true)
                    suggestionChip("Caps Lock", keyCode: kVK_CapsLock, isModifier: true)
                    suggestionChip("Right Control", keyCode: kVK_RightControl, isModifier: true)
                    suggestionChip("Fn (Globe)", keyCode: 0x3F, isModifier: true)
                }
            }
            .padding(.horizontal, 40)

            Spacer().frame(height: 24)

            HStack {
                Spacer()
                Button("Continue") {
                    onContinue()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(keyCode == 0)
                Spacer()
            }
            .padding(.bottom, 32)
        }
    }

    private func suggestionChip(_ name: String, keyCode: Int, isModifier: Bool) -> some View {
        Button {
            self.keyCode = keyCode
            self.isModifierKey = isModifier
        } label: {
            Text(name)
                .font(.system(size: 12))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(self.keyCode == keyCode
                    ? AnyShapeStyle(Color.accentColor.opacity(0.15))
                    : AnyShapeStyle(.quaternary.opacity(0.5))))
                .overlay(
                    Capsule()
                        .stroke(self.keyCode == keyCode ? Color.accentColor : .clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
