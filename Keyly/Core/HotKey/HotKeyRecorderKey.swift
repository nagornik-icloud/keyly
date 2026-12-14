import AppKit
import Carbon.HIToolbox

/// What a key press means while a hotkey field is recording.
///
/// Why one decision for both paths. The recorder listens through its own event tap at the HID
/// level, AHEAD of the window, and swallows what it records — so the field's `keyDown` with its
/// "Esc" branch never ran: every key, Esc and Backspace included, went through the tap and was
/// recorded as a bare shortcut. "Changed my mind, Esc" assigned ⎋ and broke Esc in every app while
/// Keyly ran — the very key Keyly itself uses to cancel dictation. Where the tap could not be
/// installed, `keyDown` did run, and there Esc ERASED the shortcut instead of cancelling. Now both
/// paths ask this function, so they cannot disagree again.
///
/// Only BARE keys get a meaning: ⌥⌘⌫ or ⇧⎋ are deliberate combinations and are assigned as such
/// (⌥⌘⎋ is then refused as a system shortcut by `SystemHotKeys`, like everywhere else).
enum HotKeyRecorderKey {

    enum Verdict: Equatable {
        /// Stop recording and keep the previous shortcut (Esc in the recorder is cancel,
        /// not an assignment of Esc).
        case cancel
        /// Remove the shortcut — the keyboard twin of "Remove hotkey" in the field menu.
        case clear
        /// Assign the pressed combination.
        case assign(KeyCombo)
    }

    static func verdict(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Verdict {
        // Fn, Caps Lock and the numeric-pad flag are not part of a shortcut: Fn+⌫ on a laptop is
        // how Forward Delete is typed, and it must still mean "clear".
        let mods = modifiers.intersection([.command, .option, .control, .shift])
        if mods.isEmpty {
            switch Int(keyCode) {
            case kVK_Escape:                    return .cancel
            case kVK_Delete, kVK_ForwardDelete: return .clear
            default:                            break
            }
        }
        return .assign(KeyCombo(keyCode: keyCode, modifiers: mods))
    }
}
