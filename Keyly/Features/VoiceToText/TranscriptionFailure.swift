import Foundation

/// What a failed transcription request means for the next attempt.
enum TranscriptionFailure: Equatable {
    /// Network or server trouble — worth repeating, and other keys may work.
    case transient
    /// This key is refused (invalid, no access) — skip to the next key, don't repeat.
    case keySpecific
    /// The request itself is wrong (format, size, model) — every key would fail the same
    /// way, so stop instead of sending the audio around.
    case badRequest

    static func classify(_ error: Error) -> TranscriptionFailure {
        if error is URLError { return .transient }
        // A key saved under the wrong provider never left the machine; the next key of the
        // selected provider may be a real one.
        if error is APIKeyError { return .keySpecific }
        switch (error as NSError).code {
        case 401, 403: return .keySpecific
        case 400, 404, 413, 422: return .badRequest
        default: return .transient          // 408, 429, 5xx, malformed responses
        }
    }
}

/// What to TELL the person about a failed recognition. Pure, so the one reading shared by the
/// dictation toasts, the live fallback and the voice try-out is pinned by a test; the wording
/// lives in `TranscriptionService.userMessage`.
enum TranscriptionFailureReason: Equatable {
    /// The key belongs to another provider (its documented prefix).
    case otherProvider(String)
    /// Our own refusal (`VoiceToText` domain) — it already carries the localized reason. Its code -1
    /// used to read as "unexpected response from the service".
    case ownMessage(String)
    /// The account is out of money. Comes as HTTP 429 like a rate limit, but waiting won't help.
    case quota
    case offline, timeout, network
    case badRequest, key, model, tooLarge, rateLimit, server, badResponse, noText, generic

    static func of(_ error: Error) -> TranscriptionFailureReason {
        if case APIKeyError.otherProvider(let name)? = error as? APIKeyError { return .otherProvider(name) }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost: return .offline
            case .timedOut: return .timeout
            default: return .network
            }
        }
        let ns = error as NSError
        if ns.domain == "VoiceToText" { return .ownMessage(ns.localizedDescription) }
        // The provider's body: {"error":{"code":"insufficient_quota",...}} (OpenAI).
        if (ns.userInfo[NSLocalizedDescriptionKey] as? String)?.contains("insufficient_quota") == true {
            return .quota
        }
        switch ns.code {
        case 400: return .badRequest
        case 401, 403: return .key
        case 404: return .model
        case 413: return .tooLarge
        case 429: return .rateLimit
        case 500...599: return .server
        case -1: return .badResponse
        case -2, 2: return .noText
        default: return .generic
        }
    }
}
