import ApplicationServices

/// Thin typed reads of Accessibility attributes — shared by the small probes that sit next to
/// `CaretProbe` (focus text, AX tree wake-up). `CaretProbe` keeps its own private copies: moving
/// them here would touch the primitive every text feature depends on for no change in behavior.
enum AXRead {

    /// Short timeout for every element we create: an app whose AX bridge hangs (Chrome/Electron
    /// renderer under load) must not freeze Keyly's main actor.
    static let messagingTimeout: Float = 0.16

    static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        value(element, attribute) as? String
    }

    static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let raw = value(element, attribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(raw, to: AXUIElement.self)
    }

    static func range(_ element: AXUIElement, _ attribute: String) -> CFRange? {
        guard let raw = value(element, attribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        let axValue = unsafeDowncast(raw, to: AXValue.self)
        guard AXValueGetType(axValue) == .cfRange else { return nil }
        var range = CFRange()
        return AXValueGetValue(axValue, .cfRange, &range) ? range : nil
    }

    /// The string for a range, without copying the whole value: a long document's `AXValue` is the
    /// entire text, and we need a few dozen characters before the caret.
    static func string(_ element: AXUIElement, forRange range: CFRange) -> String? {
        var r = range
        guard let rangeValue = AXValueCreate(.cfRange, &r) else { return nil }
        var raw: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element, kAXStringForRangeParameterizedAttribute as CFString, rangeValue, &raw) == .success
        else { return nil }
        return raw as? String
    }

    /// Where the user's keystrokes go: the element and the process that owns it.
    struct KeyboardFocus {
        let element: AXUIElement
        /// The process that owns the element. Not always the frontmost app: Spotlight (`com.apple.campo` on
        /// macOS 26), Raycast, Alfred and the emoji panel take the keyboard without becoming
        /// frontmost.
        let pid: pid_t?
    }

    /// System-wide focus first — it follows the keyboard into Spotlight-like panels, — then the
    /// frontmost app's own focus (Electron sometimes answers only there).
    static func keyboardFocus(frontmostPID: pid_t?) -> KeyboardFocus? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, messagingTimeout)
        if let focused = element(system, kAXFocusedUIElementAttribute as String) {
            var pid: pid_t = 0
            return KeyboardFocus(element: focused,
                                 pid: AXUIElementGetPid(focused, &pid) == .success ? pid : frontmostPID)
        }
        guard let frontmostPID else { return nil }
        let app = AXUIElementCreateApplication(frontmostPID)
        AXUIElementSetMessagingTimeout(app, messagingTimeout)
        guard let focused = element(app, kAXFocusedUIElementAttribute as String) else { return nil }
        return KeyboardFocus(element: focused, pid: frontmostPID)
    }
}
