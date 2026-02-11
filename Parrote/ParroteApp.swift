import SwiftUI

@main
struct ParroteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra("Parrote", systemImage: "waveform.circle") {
            MenuBarView()
                .environmentObject(appDelegate.orchestrator)
                .environmentObject(appDelegate.orchestrator.appState)
                .task {
                    // Give the AppDelegate a way to open windows via SwiftUI
                    appDelegate.openWindow = openWindow
                    if !appDelegate.orchestrator.appState.hasCompletedOnboarding {
                        openWindow(id: "onboarding")
                    }
                }
        }

        Window("Welcome to Parrote", id: "onboarding") {
            OnboardingView(onComplete: {
                appDelegate.orchestrator.appState.hasCompletedOnboarding = true
                UserDefaults.standard.set(0, forKey: "onboardingStep")
            })
            .environmentObject(appDelegate.orchestrator.appState)
            .environmentObject(appDelegate.orchestrator)
            .environmentObject(appDelegate.orchestrator.permissionsManager)
            .onAppear { NSApp.setActivationPolicy(.regular) }
            .onDisappear { NSApp.setActivationPolicy(.accessory) }
        }
        .windowResizability(.contentSize)

        Window("Dictation History", id: "history") {
            HistoryView()
                .environmentObject(appDelegate.orchestrator)
                .onAppear { NSApp.setActivationPolicy(.regular) }
                .onDisappear { NSApp.setActivationPolicy(.accessory) }
        }
        .defaultSize(width: 550, height: 450)

        Window("Parrote Settings", id: "settings") {
            SettingsView()
                .environmentObject(appDelegate.orchestrator.appState)
                .environmentObject(appDelegate.orchestrator)
                .onAppear { NSApp.setActivationPolicy(.regular) }
                .onDisappear { NSApp.setActivationPolicy(.accessory) }
        }
        .defaultSize(width: 680, height: 520)
        .windowResizability(.contentSize)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let orchestrator = Orchestrator()
    var openWindow: OpenWindowAction?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Prevent macOS from automatically terminating this menu bar app
        ProcessInfo.processInfo.disableAutomaticTermination("Parrote is a menu bar app")
        orchestrator.setup()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func showOnboarding() {
        openWindow?(id: "onboarding")
    }
}
