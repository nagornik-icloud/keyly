import Foundation

/// "Did the user's typing land in this field?" — a PURE comparison, no AppKit.
///
/// The AX role answers "is this element a text field" and fails exactly where Keyly needs it most:
/// Electron and web views answer nothing, terminals expose read-only text areas. The echo asks a
/// different question that AX can answer even there whenever it exposes text at all: the characters
/// the event tap just saw the user type are literally sitting right before the caret. That proves
/// both that this is a field AND that it is the field the user typed into — which is what the
/// layout switch needs, since it rewrites exactly the last typed word.
///
/// Only a positive signal. A mismatch is NOT proof of "not a field": autocorrect may have changed
/// the word, an editor may have auto-closed a bracket. A mismatch means "no evidence".
enum TypedEcho {

    /// How many trailing characters are compared. Enough to be specific, short enough that an
    /// autocorrected character far back does not break the match.
    static let comparedLength = 6

    enum Verdict: Equatable {
        /// The last typed characters are right before the caret.
        case confirmed
        /// Nothing to compare (AX gave no text, or nothing was typed) or no match.
        case noEvidence
    }

    static func judge(textBeforeCaret: String?, typed: String) -> Verdict {
        guard let before = textBeforeCaret else { return .noEvidence }
        // Whitespace at the very end is ignored on both sides: the user may press the hotkey right
        // after a space, and some fields trim a trailing space from their value.
        let typedTail = trimTrailingSpaces(typed)
        let fieldTail = trimTrailingSpaces(before)
        guard !typedTail.isEmpty else { return .noEvidence }
        let probe = String(typedTail.suffix(comparedLength))
        return fieldTail.hasSuffix(probe) ? .confirmed : .noEvidence
    }

    private static func trimTrailingSpaces(_ text: String) -> String {
        var result = Substring(text)
        while let last = result.last, last == " " || last == "\u{00A0}" { result = result.dropLast() }
        return String(result)
    }
}
