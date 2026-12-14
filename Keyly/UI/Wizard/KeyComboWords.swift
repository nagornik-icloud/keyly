import AppKit

extension KeyCombo {

    /// The combination with every modifier named by a word next to its glyph:
    /// "Option ⌥ + Command ⌘ + L".
    ///
    /// For the first mention in the welcome guide: a newcomer does not
    /// read "⌥⌘L" — which key is "⌥"? The glyph stays next to the word because that is what is
    /// printed on the key itself. The words are the same in every language: Apple keyboards,
    /// Russian ones included, are labelled "option", "command", "control", "shift".
    ///
    /// The key itself comes from `description`, so a letter, an F-key or a media key reads the
    /// same way as in every keycap of the app.
    ///
    /// Inside a sentence the line may break only AFTER a "+": a name never parts from its glyph,
    /// and no line starts with "+ Z" (seen in the English "Undo" card of the guide).
    var spelledOut: String {
        let nbsp = "\u{00A0}"
        // macOS order, as in `description`: Control, Option, Shift, Command.
        let names: [(NSEvent.ModifierFlags, String)] = [
            (.control, "Control" + nbsp + "⌃"),
            (.option, "Option" + nbsp + "⌥"),
            (.shift, "Shift" + nbsp + "⇧"),
            (.command, "Command" + nbsp + "⌘"),
        ]
        let key = KeyCombo(keyCode: keyCode, modifiers: [], isSystemKey: isSystemKey).description
        return (names.filter { modifiers.contains($0.0) }.map(\.1) + [key])
            .joined(separator: nbsp + "+ ")
    }
}
