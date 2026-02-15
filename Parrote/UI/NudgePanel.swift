import AppKit

/// A floating, non-activating panel that appears during dictation.
/// Does not steal focus from the app the user is typing in.
final class NudgePanel: NSPanel {

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 44),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: true
        )

        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
    }

    // Allow becoming key so interactive controls (Menu, Button) work,
    // while .nonactivatingPanel keeps us from stealing app activation.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Position the panel centered horizontally, just above the dock on the screen containing the mouse cursor.
    func positionAboveDock() {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
        guard let screen else { return }
        let visibleFrame = screen.visibleFrame
        let panelSize = frame.size

        let x = visibleFrame.midX - panelSize.width / 2
        let y = visibleFrame.origin.y + 8

        setFrameOrigin(NSPoint(x: x, y: y))
    }
}
