import SwiftUI

/// Onboarding Step 1: Permission cards for Accessibility and Microphone.
struct SetupStepView: View {
    @EnvironmentObject var permissionsManager: PermissionsManager
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Back button placeholder (first step, no back)
            Spacer().frame(height: 20)

            Text("Set up Parrote on your\ncomputer")
                .font(.system(size: 28, weight: .bold))
                .padding(.horizontal, 40)

            Spacer().frame(height: 32)

            // Permission cards
            VStack(spacing: 16) {
                permissionCard(
                    title: "Allow Parrote to paste text into any textbox",
                    description: "This lets Parrote put your spoken words in the right textbox.",
                    isGranted: permissionsManager.isAccessibilityGranted,
                    action: { permissionsManager.requestAccessibility() }
                )

                permissionCard(
                    title: "Allow Parrote to use your microphone",
                    description: "Parrote needs your microphone to hear your dictation.",
                    isGranted: permissionsManager.isMicrophoneGranted,
                    action: { permissionsManager.requestMicrophone() }
                )
            }
            .padding(.horizontal, 40)

            Spacer()

            // Continue button
            HStack {
                Spacer()
                Button("Continue") {
                    onContinue()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!permissionsManager.allPermissionsGranted)
                Spacer()
            }
            .padding(.bottom, 32)
        }
        .onAppear {
            // Re-check both permissions (handles app relaunch after mic grant)
            permissionsManager.checkAccessibility()
            permissionsManager.checkMicrophone()
            // Ensure polling is running if accessibility not yet granted
            if !permissionsManager.isAccessibilityGranted {
                permissionsManager.startAccessibilityPolling()
            }
        }
    }

    private func permissionCard(
        title: String,
        description: String,
        isGranted: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))

                Text(description)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if isGranted {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.system(size: 20))
            } else {
                Button("Allow") {
                    action()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}
