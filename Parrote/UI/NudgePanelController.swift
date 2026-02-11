import AppKit
import SwiftUI

/// Manages the lifecycle of the NudgePanel — creating, showing, hiding with animations.
@MainActor
final class NudgePanelController {
    private var panel: NudgePanel?
    private let appState: AppState
    private let orchestrator: Orchestrator

    init(appState: AppState, orchestrator: Orchestrator) {
        self.appState = appState
        self.orchestrator = orchestrator
    }

    func show() {
        if panel == nil {
            let panel = NudgePanel()
            let hostingView = NSHostingView(
                rootView: NudgeView()
                    .environmentObject(appState)
                    .environmentObject(orchestrator)
            )
            hostingView.frame = panel.contentView!.bounds
            hostingView.autoresizingMask = [.width, .height]
            panel.contentView?.addSubview(hostingView)
            self.panel = panel
        }

        guard let panel else { return }
        panel.positionAboveDock()
        panel.alphaValue = 0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
    }

    func dismiss() {
        guard let panel else { return }

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            panel.orderOut(nil)
            self?.panel = nil
        })
    }
}
