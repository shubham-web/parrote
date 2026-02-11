import SwiftUI

/// Stepper container for the onboarding flow:
/// Set up → Choose Key → Test Mic → Experience it
struct OnboardingView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var orchestrator: Orchestrator
    @EnvironmentObject var permissionsManager: PermissionsManager

    @Environment(\.dismissWindow) private var dismissWindow
    let onComplete: () -> Void

    @AppStorage("onboardingStep") private var currentStep = 0

    private let steps = ["Set up", "Choose Key", "Test Mic", "Experience it", "Done"]

    var body: some View {
        VStack(spacing: 0) {
            // Breadcrumb stepper
            breadcrumb
                .padding(.top, 16)

            Divider()
                .padding(.top, 12)

            // Step content
            Group {
                switch currentStep {
                case 0:
                    SetupStepView(onContinue: {
                        // Start hotkey listener now that accessibility is granted
                        orchestrator.hotkeyService.start()
                        currentStep = 1
                    })
                        .environmentObject(permissionsManager)
                case 1:
                    HotkeyStepView(onContinue: {
                        // Restart hotkey listener with the new key config
                        orchestrator.hotkeyService.restart()
                        currentStep = 2
                    }, onBack: { currentStep = 0 })
                case 2:
                    MicTestStepView(onContinue: { currentStep = 3 }, onBack: { currentStep = 1 })
                case 3:
                    DictateStepView(onComplete: {
                        onComplete()
                        currentStep = 4
                    }, onBack: { currentStep = 2 })
                        .environmentObject(orchestrator)
                        .environmentObject(appState)
                case 4:
                    CompletionStepView(onClose: {
                        dismissWindow(id: "onboarding")
                    })
                default:
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 700, height: 500)
        .onAppear {
            // After relaunch from permission grant, auto-advance if permissions are now granted
            if currentStep == 0 && permissionsManager.allPermissionsGranted {
                orchestrator.hotkeyService.start()
                currentStep = 1
            }
        }
    }

    private var breadcrumb: some View {
        HStack(spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                if index > 0 {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                Text(step)
                    .font(.system(size: 13, weight: index == currentStep ? .semibold : .regular))
                    .foregroundStyle(index == currentStep ? .primary : .secondary)
            }
        }
    }
}
