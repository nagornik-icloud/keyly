import Foundation

/// What live dictation has put into the field where it started, and what it could not.
///
/// The case: the person dictates into a field, then goes to another screen and leaves that field.
/// Before, words kept being typed into whatever had focus, and on stop
/// the post-processing sent backspaces into the NEW focus — someone else's text got eaten.
///
/// The rule: once the cursor leaves the start field, nothing more is typed and that dictation never
/// edits a field again (no backspaces, no replacement). Speech after that point is kept here, and on
/// stop the WHOLE dictation goes to the clipboard. What already got into the start field stays there.
struct LiveTypingLedger {

    /// Text typed into the start field. Backspace counts are taken from here, so it must hold exactly
    /// what is in the field — nothing that was not typed.
    private(set) var typed = ""
    /// Speech that came after the cursor left the start field.
    private(set) var untyped = ""
    private(set) var focusLeft = false

    enum Step: Equatable {
        /// Type this piece into the field.
        case type(String)
        /// Nothing to type (empty piece, or the cursor is already gone).
        case skip
        /// The cursor has just left the start field — the one moment to tell the user.
        case focusJustLeft
    }

    /// Whisper models start their output with a space (a tokenizer artifact): it is dropped from the
    /// very first piece of the dictation, otherwise the text would open with a space.
    mutating func accept(_ delta: String, stillInStartField: Bool) -> Step {
        var piece = delta
        if fullText.isEmpty {
            piece = String(piece.drop(while: { $0.isWhitespace }))
        }
        guard !piece.isEmpty else { return .skip }
        if focusLeft {
            untyped += piece
            return .skip
        }
        guard stillInStartField else {
            focusLeft = true
            untyped += piece
            return .focusJustLeft
        }
        typed += piece
        return .type(piece)
    }

    /// The whole dictation, in the order it was spoken.
    var fullText: String { typed + untyped }

    /// Whether the start field may still be edited (backspaces, replacement with processed text).
    var mayEditField: Bool { !focusLeft }
}
