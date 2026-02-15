import SwiftUI

/// Observes AppState to provide a reactive menu bar icon.
struct MenuBarIconView: View {
    @ObservedObject var appState: AppState

    private var iconName: String {
        switch appState.phase {
        case .recording: return "record.circle.fill"
        case .processing: return "ellipsis.circle"
        case .pasting: return "doc.on.clipboard"
        case .error: return "exclamationmark.circle"
        case .idle: return "waveform.circle"
        }
    }

    var body: some View {
        Image(systemName: iconName)
    }
}

@main
struct ParroteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        // Capture openWindow for AppDelegate immediately during scene setup (runs at launch).
        let _ = { appDelegate.openWindow = openWindow }()

        MenuBarExtra {
            MenuBarView()
                .environmentObject(appDelegate.orchestrator)
                .environmentObject(appDelegate.orchestrator.appState)
        } label: {
            MenuBarIconView(appState: appDelegate.orchestrator.appState)
        }
        .menuBarExtraStyle(.window)

        Window("Welcome to Parrote", id: "onboarding") {
            OnboardingView(onComplete: {
                appDelegate.orchestrator.appState.hasCompletedOnboarding = true
                UserDefaults.standard.set(0, forKey: "onboardingStep")
            })
            .environmentObject(appDelegate.orchestrator.appState)
            .environmentObject(appDelegate.orchestrator)
            .environmentObject(appDelegate.orchestrator.permissionsManager)
            .onAppear { appDelegate.windowTracker.windowOpened() }
            .onDisappear { appDelegate.windowTracker.windowClosed() }
        }
        .windowResizability(.contentSize)

        Window("Dictation History", id: "history") {
            HistoryView()
                .environmentObject(appDelegate.orchestrator)
                .onAppear { appDelegate.windowTracker.windowOpened() }
                .onDisappear { appDelegate.windowTracker.windowClosed() }
        }
        .defaultSize(width: 550, height: 450)

        Window("Parrote Settings", id: "settings") {
            SettingsView()
                .environmentObject(appDelegate.orchestrator.appState)
                .environmentObject(appDelegate.orchestrator)
                .onAppear { appDelegate.windowTracker.windowOpened() }
                .onDisappear { appDelegate.windowTracker.windowClosed() }
        }
        .defaultSize(width: 680, height: 520)
        .windowResizability(.contentSize)
    }
}

/// Tracks open window count to toggle dock icon visibility without race conditions.
@MainActor
final class WindowTracker {
    private var openCount = 0

    func windowOpened() {
        let wasZero = openCount == 0
        openCount += 1
        if wasZero {
            NSApp.setActivationPolicy(.regular)
        }
    }

    func windowClosed() {
        openCount = max(openCount - 1, 0)
        if openCount == 0 {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let orchestrator = Orchestrator()
    let windowTracker = WindowTracker()
    var openWindow: OpenWindowAction?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Prevent macOS from automatically terminating this menu bar app
        ProcessInfo.processInfo.disableAutomaticTermination("Parrote is a menu bar app")
        orchestrator.setup()

        // Check permissions after a brief delay so SwiftUI has time to assign openWindow.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.checkPermissionsAndShowOnboarding()
        }
    }

    private func checkPermissionsAndShowOnboarding() {
        let pm = orchestrator.permissionsManager
        let needsOnboarding = !orchestrator.appState.hasCompletedOnboarding
            || !pm.isAccessibilityGranted
            || !pm.isMicrophoneGranted

        guard needsOnboarding else { return }

        // Reset onboarding step so user sees the permissions page
        if orchestrator.appState.hasCompletedOnboarding {
            UserDefaults.standard.set(0, forKey: "onboardingStep")
        }
        NSApp.activate(ignoringOtherApps: true)
        openWindow?(id: "onboarding")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func showOnboarding() {
        openWindow?(id: "onboarding")
    }
}
