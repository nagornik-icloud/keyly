import Foundation

/// The built-in "US ↔ Russian (Mac)" table and conversion by it.
///
/// The live feature converts by the chosen pair (`KeyboardLayoutService.conversion()`); this
/// table is its fallback and the reference the conversion rules are tested against.
enum LayoutMapper {
    static let layout1: [Character] = Array("`1234567890-=qwertyuiop[]\\asdfghjkl;'zxcvbnm,./~!@#$%^&*()_+QWERTYUIOP{}|ASDFGHJKL:\"ZXCVBNM<>?")
    static let layout2: [Character] = Array("]1234567890-=йцукенгшщзхъёфывапролджэячсмитьбю/[!\"№%:,.;()_+ЙЦУКЕНГШЩЗХЪЁФЫВАПРОЛДЖЭЯЧСМИТЬБЮ?")

    /// The layout the text was TYPED in.
    enum Layout {
        case en   // Latin (layout1)
        case ru   // Cyrillic (layout2)
    }

    /// Detects the layout from THE TEXT ITSELF: Cyrillic letters = typed in RU, Latin = in EN.
    ///
    /// Why not from the current system layout (the first implementation did exactly that): the
    /// user notices the mistake, switches the layout themselves FIRST, and only then presses the
    /// hotkey. By then the "current" layout is already the opposite of the one the text was
    /// typed in, and the direction flips: the word stays wrong, and the manual switch gets
    /// undone. The text, on the other hand, never lies about where it came from.
    ///
    /// `nil` — the text has no letters (only punctuation) or an equal count: direction unknown.
    static func detectLayout(of text: String) -> Layout? {
        LayoutConversion.builtIn.detectLayout(of: text)
    }

    /// Converts text KNOWING the source layout — the preferred path.
    ///
    /// Direction matters for correctness: without it we can't know what the user meant. A
    /// character like `"` exists in BOTH tables, and per-character guessing (`convert(_:)`
    /// below) always resolves it one way — so pressing the hotkey again doesn't undo the result
    /// but mangles it further. The directed pass uses EXACTLY ONE dictionary, so conversion is
    /// exactly reversible.
    static func convert(_ str: String, from layout: Layout) -> String {
        LayoutConversion.builtIn.convert(str, from: layout)
    }

    /// Converts by GUESSING the layout per character. Fallback for when the current layout
    /// couldn't be determined (TIS unavailable).
    ///
    /// ⚠️ Ambiguous: characters present in both tables are always treated as Latin, so for
    /// eight of them (`` ` ~ @ $ % ^ & * ``) converting again does NOT return the original.
    /// Prefer `convert(_:from:)`.
    static func convert(_ str: String) -> String {
        LayoutConversion.builtIn.convert(str)
    }
}
