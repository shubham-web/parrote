import Carbon
import CoreGraphics
import Foundation

/// Listens for global key press/release events via CGEventTap.
/// Requires Accessibility permission.
final class HotkeyService {
    var onKeyDown: (() -> Void)?
    var onKeyUp: (() -> Void)?

    fileprivate var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isKeyDown = false

    /// The keycode to listen for.
    var targetKeyCode: Int {
        UserDefaults.standard.integer(forKey: "hotkeyKeyCode")
    }

    /// Whether the target key is a modifier key (flagsChanged) vs a regular key (keyDown/keyUp).
    var isModifierKey: Bool {
        UserDefaults.standard.bool(forKey: "hotkeyIsModifier")
    }

    init() {
        // Default to Right Option if nothing is set
        if UserDefaults.standard.object(forKey: "hotkeyKeyCode") == nil {
            UserDefaults.standard.set(kVK_RightOption, forKey: "hotkeyKeyCode")
            UserDefaults.standard.set(true, forKey: "hotkeyIsModifier")
        }
    }

    func start() {
        guard eventTap == nil else { return }

        // Listen to both flagsChanged (modifiers) and keyDown/keyUp (regular keys)
        let eventMask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: eventMask,
            callback: hotkeyCallback,
            userInfo: userInfo
        ) else {
            print("[HotkeyService] Failed to create event tap. Is Accessibility permission granted?")
            return
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        print("[HotkeyService] Event tap started. Listening for keyCode=\(targetKeyCode) isModifier=\(isModifierKey)")
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
        }
        eventTap = nil
        runLoopSource = nil
        isKeyDown = false
    }

    /// Restart the event tap (call after hotkey config changes).
    func restart() {
        stop()
        start()
    }

    // MARK: - Internal callback handling

    fileprivate func handleEvent(type: CGEventType, event: CGEvent) {
        let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let target = targetKeyCode
        let isMod = isModifierKey

        if isMod {
            // For modifier keys, we use flagsChanged events
            guard type == .flagsChanged else { return }

            if target == kVK_CapsLock {
                // Caps Lock is a toggle key on macOS — it doesn't send separate
                // press/release events. Each flagsChanged with keyCode == kVK_CapsLock
                // represents one physical press. We toggle recording on each event.
                guard keyCode == kVK_CapsLock else { return }
                if !isKeyDown {
                    print("[HotkeyService] Caps Lock pressed → recording START")
                    isKeyDown = true
                    onKeyDown?()
                } else {
                    print("[HotkeyService] Caps Lock pressed → recording STOP")
                    isKeyDown = false
                    onKeyUp?()
                }
            } else {
                // Normal modifier keys: detect hold via flag state
                let pressed = isModifierPressed(keyCode: target, flags: event.flags, eventKeyCode: keyCode)

                if pressed && !isKeyDown {
                    print("[HotkeyService] Key DOWN detected (modifier keyCode=\(keyCode) target=\(target))")
                    isKeyDown = true
                    onKeyDown?()
                } else if !pressed && isKeyDown {
                    print("[HotkeyService] Key UP detected (modifier keyCode=\(keyCode) target=\(target))")
                    isKeyDown = false
                    onKeyUp?()
                }
            }
        } else {
            // For regular keys, we use keyDown/keyUp
            guard keyCode == target else { return }

            if type == .keyDown && !isKeyDown {
                print("[HotkeyService] Key DOWN detected (regular keyCode=\(keyCode))")
                isKeyDown = true
                onKeyDown?()
            } else if type == .keyUp && isKeyDown {
                print("[HotkeyService] Key UP detected (regular keyCode=\(keyCode))")
                isKeyDown = false
                onKeyUp?()
            }
        }
    }

    /// Check if a specific modifier key is pressed based on flags and event keycode.
    private func isModifierPressed(keyCode: Int, flags: CGEventFlags, eventKeyCode: Int) -> Bool {
        switch keyCode {
        case kVK_CapsLock:
            return flags.contains(.maskAlphaShift)
        case kVK_Shift, kVK_RightShift:
            return eventKeyCode == keyCode && flags.contains(.maskShift)
        case kVK_Control, kVK_RightControl:
            return eventKeyCode == keyCode && flags.contains(.maskControl)
        case kVK_Option, kVK_RightOption:
            return eventKeyCode == keyCode && flags.contains(.maskAlternate)
        case kVK_Command, kVK_RightCommand:
            return eventKeyCode == keyCode && flags.contains(.maskCommand)
        case 0x3F: // Fn/Globe
            return flags.contains(.maskSecondaryFn)
        default:
            return false
        }
    }
}

// C-compatible callback
private func hotkeyCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let service = Unmanaged<HotkeyService>.fromOpaque(userInfo).takeUnretainedValue()

    switch type {
    case .flagsChanged, .keyDown, .keyUp:
        service.handleEvent(type: type, event: event)
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        if let tap = service.eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    default:
        break
    }

    return Unmanaged.passUnretained(event)
}
