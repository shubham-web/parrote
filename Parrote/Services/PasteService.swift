import AppKit
import CoreGraphics

/// Saves clipboard, pastes text via simulated Cmd+V, then restores the clipboard.
final class PasteService {

    /// Paste the given text into whatever app has focus.
    /// - Parameters:
    ///   - text: The text to paste.
    ///   - copyOnly: If true, sets clipboard but skips Cmd+V simulation and clipboard restore.
    func paste(text: String, copyOnly: Bool = false) async throws {
        let pasteboard = NSPasteboard.general

        if copyOnly {
            // Just set clipboard, don't simulate paste or restore
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            return
        }

        // 1. Save current clipboard contents (all types)
        let savedItems = savePasteboard(pasteboard)

        // 2. Set our text
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        // 3. Simulate Cmd+V
        try simulatePaste()

        // 4. Wait for the paste to be processed by the target app
        try await Task.sleep(nanoseconds: 200_000_000) // 200ms

        // 5. Restore original clipboard
        restorePasteboard(pasteboard, items: savedItems)
    }

    // MARK: - Private

    private func simulatePaste() throws {
        // Keycode 0x09 = V key
        let keyCode: CGKeyCode = 0x09

        guard let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false)
        else {
            throw ParroteError.pasteFailed("Failed to create CGEvent")
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cgAnnotatedSessionEventTap)
        keyUp.post(tap: .cgAnnotatedSessionEventTap)
    }

    private struct SavedPasteboardItem {
        let types: [NSPasteboard.PasteboardType]
        let dataByType: [NSPasteboard.PasteboardType: Data]
    }

    private func savePasteboard(_ pasteboard: NSPasteboard) -> [SavedPasteboardItem] {
        guard let items = pasteboard.pasteboardItems else { return [] }

        return items.map { item in
            var dataByType: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dataByType[type] = data
                }
            }
            return SavedPasteboardItem(types: item.types, dataByType: dataByType)
        }
    }

    private func restorePasteboard(_ pasteboard: NSPasteboard, items: [SavedPasteboardItem]) {
        pasteboard.clearContents()

        guard !items.isEmpty else { return }

        let pasteboardItems = items.map { saved -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for type in saved.types {
                if let data = saved.dataByType[type] {
                    item.setData(data, forType: type)
                }
            }
            return item
        }

        pasteboard.writeObjects(pasteboardItems)
    }
}
