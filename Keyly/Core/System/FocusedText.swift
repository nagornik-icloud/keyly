import ApplicationServices

/// Reads the text right before the caret in the keyboard focus — the input for the typed-text
/// echo (`TypedEcho`). Only reads: no keys, no clipboard.
@MainActor
enum FocusedText {

    /// Up to `maxLength` characters before the caret in `focus`, or `nil` when AX does not expose
    /// the field's text (Electron without a tree, custom-drawn views). `nil` is "unknown", never "no".
    static func beforeCaret(in focus: AXUIElement, maxLength: Int = 64) -> String? {
        AXUIElementSetMessagingTimeout(focus, AXRead.messagingTimeout)
        guard let selection = AXRead.range(focus, kAXSelectedTextRangeAttribute as String),
              selection.location >= 0 else { return nil }
        // The caret is the START of the selection: an address bar shows its suggestion selected
        // after what was typed ("goo|gle.com"), and what matters is the part before it.
        let caret = selection.location
        let start = max(0, caret - maxLength)
        let wanted = CFRange(location: start, length: caret - start)
        guard wanted.length > 0 else { return "" }
        if let piece = AXRead.string(focus, forRange: wanted) { return piece }
        // Fallback for fields without the parameterized attribute: the whole value, cut locally.
        // Ranges are UTF-16 offsets — cut through NSString, not Swift characters.
        guard let value = AXRead.string(focus, kAXValueAttribute as String) else { return nil }
        let ns = value as NSString
        guard caret <= ns.length else { return nil }
        return ns.substring(with: NSRange(location: start, length: caret - start))
    }
}
