import SwiftUI
import Carbon.HIToolbox

/// A view that captures a single keypress for hotkey configuration.
/// Supports both modifier keys (Caps Lock, Fn, Control, etc.) and regular keys.
struct HotkeyRecorderView: View {
    @Binding var keyCode: Int
    @Binding var isModifierKey: Bool

    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        VStack(spacing: 16) {
            // Current key display
            VStack(spacing: 6) {
                Text(isRecording ? "Press any key..." : displayName(for: keyCode, isModifier: isModifierKey))
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .foregroundStyle(isRecording ? .secondary : .primary)
                    .frame(minWidth: 200, minHeight: 60)
                    .padding(.horizontal, 24)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(isRecording
                                ? AnyShapeStyle(Color.accentColor.opacity(0.1))
                                : AnyShapeStyle(.quaternary.opacity(0.5)))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(isRecording ? Color.accentColor : .clear, lineWidth: 2)
                            )
                    )
                    .animation(.easeInOut(duration: 0.2), value: isRecording)

                if keyCode != 0 && !isRecording {
                    Text(keyCode == kVK_CapsLock
                         ? "This key will be toggled to start/stop recording"
                         : "This key will be held to record dictation")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            Button(isRecording ? "Cancel" : "Record New Key") {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            }
            .buttonStyle(.bordered)
        }
    }

    private func startRecording() {
        isRecording = true

        // Monitor both key events and modifier changes
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            if event.type == .flagsChanged {
                // Detect which modifier was pressed
                let flags = event.modifierFlags
                var detected = false

                if flags.contains(.capsLock) {
                    self.keyCode = kVK_CapsLock
                    self.isModifierKey = true
                    detected = true
                } else if event.keyCode == UInt16(kVK_RightControl) || (flags.contains(.control) && !detected) {
                    self.keyCode = Int(event.keyCode)
                    self.isModifierKey = true
                    detected = true
                } else if event.keyCode == UInt16(kVK_RightOption) || event.keyCode == UInt16(kVK_Option) {
                    self.keyCode = Int(event.keyCode)
                    self.isModifierKey = true
                    detected = true
                } else if event.keyCode == UInt16(kVK_RightCommand) || event.keyCode == UInt16(kVK_Command) {
                    self.keyCode = Int(event.keyCode)
                    self.isModifierKey = true
                    detected = true
                } else if event.keyCode == UInt16(kVK_Shift) || event.keyCode == UInt16(kVK_RightShift) {
                    self.keyCode = Int(event.keyCode)
                    self.isModifierKey = true
                    detected = true
                } else if event.keyCode == 0x3F { // Fn/Globe
                    self.keyCode = 0x3F
                    self.isModifierKey = true
                    detected = true
                }

                if detected {
                    self.stopRecording()
                    return nil // consume the event
                }
            } else if event.type == .keyDown {
                // Regular key
                self.keyCode = Int(event.keyCode)
                self.isModifierKey = false
                self.stopRecording()
                return nil
            }
            return event
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    /// Human-readable name for a keycode.
    static func displayName(for keyCode: Int, isModifier: Bool) -> String {
        if isModifier {
            switch keyCode {
            case kVK_CapsLock: return "Caps Lock"
            case kVK_Control, kVK_RightControl: return keyCode == kVK_RightControl ? "Right Control" : "Left Control"
            case kVK_Option: return "Left Option"
            case kVK_RightOption: return "Right Option"
            case kVK_Command: return "Left Command"
            case kVK_RightCommand: return "Right Command"
            case kVK_Shift: return "Left Shift"
            case kVK_RightShift: return "Right Shift"
            case 0x3F: return "Fn (Globe)"
            default: return "Modifier \(keyCode)"
            }
        }

        // Regular keys
        switch keyCode {
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        case kVK_Space: return "Space"
        case kVK_Escape: return "Escape"
        case kVK_Tab: return "Tab"
        case kVK_Return: return "Return"
        case kVK_Delete: return "Delete"
        default:
            // Try to get character from keycode
            if let char = characterForKeyCode(keyCode) {
                return char.uppercased()
            }
            return "Key \(keyCode)"
        }
    }

    func displayName(for keyCode: Int, isModifier: Bool) -> String {
        Self.displayName(for: keyCode, isModifier: isModifier)
    }
}

/// Convert a keycode to its character representation.
private func characterForKeyCode(_ keyCode: Int) -> String? {
    let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    guard let layoutData = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
    let data = unsafeBitCast(layoutData, to: CFData.self) as Data
    return data.withUnsafeBytes { rawBuffer -> String? in
        guard let ptr = rawBuffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
        var deadKeyState: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var length: Int = 0
        let error = UCKeyTranslate(
            ptr,
            UInt16(keyCode),
            UInt16(kUCKeyActionDisplay),
            0, // no modifiers
            UInt32(LMGetKbdType()),
            UInt32(kUCKeyTranslateNoDeadKeysBit),
            &deadKeyState,
            chars.count,
            &length,
            &chars
        )
        guard error == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: chars, count: length)
    }
}
