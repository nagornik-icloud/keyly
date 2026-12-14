import Foundation

/// What text processing ended with. A PURE value: no store, network or UI.
///
/// Dictation needs only the resulting text (the reason goes to a toast), but the voice try-out
/// must SHOW the reason in its own result block: the person is looking at the settings screen,
/// not at the menu bar. With `apply` alone the try-out could either repeat the toast (two messages
/// about one event) or stay silent about why the text came back raw — so the outcome itself is
/// the shared answer, and each caller decides how to tell it.
enum TextPolishOutcome: Equatable {
    /// The model processed the text.
    case polished(String)
    /// No request was made: the level is "As spoken" or there is nothing but whitespace.
    case notRequested
    /// The level needs a processing key, and there is none.
    case needsKey
    /// The request failed: network, provider, rejected key.
    case failed
    /// The model returned nothing. Dictation stays silent about it (as it always did), the
    /// try-out reports it as a failure: either way the person's own text is kept.
    case emptyAnswer
    /// The model answered the text instead of editing it, and `TextPolishGuard` blocked that.
    case answered

    /// Why the text came back unprocessed although processing WAS asked for.
    enum Shortfall: Equatable {
        case noKey
        case failed
        case answered
    }

    /// The text to insert or show: the processed one, otherwise the ORIGINAL — losing the
    /// processing is better than losing seconds of speech the user has already paid for.
    func text(original: String) -> String {
        if case .polished(let processed) = self { return processed }
        return original
    }

    /// `nil` when there is nothing to explain: processed, or processing wasn't asked for.
    var shortfall: Shortfall? {
        switch self {
        case .polished, .notRequested: return nil
        case .needsKey:                return .noKey
        case .failed, .emptyAnswer:    return .failed
        case .answered:                return .answered
        }
    }
}
