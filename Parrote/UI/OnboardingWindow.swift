import AppKit
import SwiftUI

/// Manages the onboarding window that appears on first launch.
@MainActor
final class OnboardingWindowController {
    private var window: NSWindow?

    func show(appState: AppState, orchestrator: Orchestrator) {
        guard window == nil else {
            window?.makeKeyAndOrderFront(nil)
            return
        }

        let onboardingView = OnboardingView(onComplete: { [weak self] in
            appState.hasCompletedOnboarding = true
            UserDefaults.standard.set(0, forKey: "onboardingStep")
            self?.close()
        })
        .environmentObject(appState)
        .environmentObject(orchestrator)
        .environmentObject(orchestrator.permissionsManager)

        let hostingView = NSHostingView(rootView: onboardingView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 500),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentView = hostingView
        window.title = "Welcome to Parrote"
        window.center()
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.setContentSize(NSSize(width: 700, height: 500))
        window.minSize = NSSize(width: 700, height: 500)
        window.maxSize = NSSize(width: 700, height: 500)

        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window?.close()
        window = nil
    }
}
