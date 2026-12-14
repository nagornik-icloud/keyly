import Foundation

/// Why a key was rejected. One failure contract for all three consumers: previously ANY
/// error collapsed into `.failure` and was drawn as "Key rejected" — no network, exhausted
/// quota, provider outage and a wrong model were indistinguishable, and people went to
/// replace a working key.
///
/// The wording (`short` / `full`) lives with the keys screen: this file is in the test package,
/// where the string catalog is not available.
enum KeyFailure: Equatable {
    case rejected      // 401 — the key really is rejected
    case quota         // 429 or exhausted quota
    case provider      // 5xx — provider-side failure
    case offline       // no network
    case badModel      // key works, but the selected model is unavailable
    /// 403 — the provider knows the key but gives it no access (to this model, or to the API as a
    /// whole). It used to read "rejected", and people went to replace a working key.
    case noModelAccess
    /// The API account has no money (Anthropic: 400 "credit balance is too low"). Its own reason:
    /// "rejected" would send the user to replace a perfectly valid key.
    case noCredit
    /// Anthropic 402 `billing_error` — the payment details, not the key.
    case billing
    /// A spend limit the user set in the Anthropic console is reached — not the key.
    case spendLimit
    /// The monthly spend cap of the API tier (set by Anthropic) is reached — not "too many requests".
    case tierCap
    case unknown(String)
    /// Rejected by FORMAT, before any network call. Carries the catalog key and the substitution.
    case badFormat(String, String)
}

enum ValidationState: Equatable {
    case unknown
    case checking
    case success
    case failure(KeyFailure)

    /// Compatibility for places that only care about the fact of failure.
    static let failureGeneric = ValidationState.failure(.unknown(""))
    var isFailure: Bool { if case .failure = self { return true }; return false }
}

/// Maps an error to a reason. One place for the whole app — otherwise three consumers
/// write three different texts for the same HTTP code.
func classifyKeyFailure(_ error: Error) -> KeyFailure {
    let ns = error as NSError
    if ns.domain == NSURLErrorDomain {
        switch ns.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost,
             NSURLErrorCannotConnectToHost, NSURLErrorTimedOut:
            return .offline
        default: break
        }
    }
    // Money problems come as a plain 400, a 402 or even a 429 — only the body tells them apart from
    // a malformed request or "too many requests", so they are checked before the status codes.
    if ns.domain.hasPrefix("Anthropic") {
        switch AnthropicClient.billingProblem(error.localizedDescription) {
        case .noCredit?:   return .noCredit
        case .billing?:    return .billing
        case .spendLimit?: return .spendLimit
        case .tierCap?:    return .tierCap
        case nil:          break
        }
    }
    // Status code FIRST: it is unambiguous, while the provider may change the body any day.
    // Classification used to rely on body text only, and any unfamiliar error format
    // became a bare "error" with no hint of what to do.
    if ns.domain.hasSuffix("Validate") {
        switch ns.code {
        case 401:      return .rejected
        case 403:      return .noModelAccess
        case 429:      return .quota
        case 404:      return .badModel
        case 500...599: return .provider
        default:       break
        }
    }
    let text = error.localizedDescription.lowercased()
    if text.contains("401") || text.contains("unauthorized") || text.contains("invalid_api_key") {
        return .rejected
    }
    if text.contains("429") || text.contains("quota") || text.contains("rate limit") {
        return .quota
    }
    if text.contains("500") || text.contains("502") || text.contains("503") || text.contains("overloaded") {
        return .provider
    }
    if text.contains("model") && (text.contains("not found") || text.contains("does not exist") || text.contains("404")) {
        return .badModel
    }
    return .unknown(error.localizedDescription)
}

/// What "Check" asks the provider and how the answers add up to one verdict.
///
/// The check used to send one request to the provider's DEFAULT model — the key entry's own model
/// is always empty. So "ok" said nothing about the model a module actually uses, and after the
/// advice "pick another model" the check asked about the same default model again.
enum KeyCheck {

    /// One place a key is used: which feature, which key, which model.
    struct Use: Equatable {
        let context: APIKeyContext
        let keyId: UUID
        let model: String
    }

    /// Whether this use is checked with a chat request. OpenAI recognition goes through the
    /// transcription catalog, not the chat model stored in the voice selection; that model reaches
    /// a request only through processing ("same as recognition"), which is a use of its own.
    static func isChecked(_ use: Use, provider: APIProvider) -> Bool {
        !(use.context == .voiceToText && provider == .openai)
    }

    /// Models to try with a key: every model the features use it with, each once, in feature order.
    /// A key nobody uses is checked with the provider's default model — the one it gets when assigned.
    static func models(for keyId: UUID, provider: APIProvider, uses: [Use]) -> [String] {
        var out: [String] = []
        for use in uses where use.keyId == keyId && isChecked(use, provider: provider) {
            let model = use.model.trimmingCharacters(in: .whitespacesAndNewlines)
            if !model.isEmpty, !out.contains(model) { out.append(model) }
        }
        return out.isEmpty ? [provider.defaultModel] : out
    }

    /// One model's answer. `failure == nil` — the model answered.
    struct Answer: Equatable {
        let model: String
        let failure: KeyFailure?
    }

    struct Verdict: Equatable {
        let state: ValidationState
        /// Models this key can't use — named on the screens of the features that picked them.
        let badModels: [String]
    }

    /// The key's verdict from its models' answers.
    ///
    /// - a failure about the key or the account (rejected, money, outage, no network) wins: it
    ///   breaks every model at once, and "wrong model" would send the user to the wrong fix;
    /// - otherwise "wrong model" when at least one model is unavailable, with the list of them;
    /// - otherwise ok.
    static func verdict(_ answers: [Answer]) -> Verdict {
        if let keyLevel = answers.lazy.compactMap(\.failure).first(where: { $0 != .badModel }) {
            return Verdict(state: .failure(keyLevel), badModels: [])
        }
        let bad = answers.filter { $0.failure == .badModel }.map(\.model)
        return Verdict(state: bad.isEmpty ? .success : .failure(.badModel), badModels: bad)
    }

    /// The features whose model this key can't use — where the "wrong model" is fixed.
    static func affected(uses: [Use], keyId: UUID, provider: APIProvider, badModels: [String]) -> [Use] {
        uses.filter { use in
            use.keyId == keyId && isChecked(use, provider: provider)
                && badModels.contains(use.model.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}
