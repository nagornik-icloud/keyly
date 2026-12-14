import Foundation

/// Turns an LLM request error (URLError / NSError with an API response body / APIKeyError)
/// into a short human-readable toast message.
///
/// Why: any failure of the text modules used to go silently into a log line and `return nil` —
/// the user saw nothing and took it as "the request went out and never came back".
/// Now the reason (no key, nonexistent model, no network, quota exhausted) is shown in an
/// explicit toast.
///
/// The reason itself is decided by `LLMFailure.classify` — the same one that decides where a
/// click on the toast leads (`FixRoute`).
enum LLMErrorPresenter {

    static func message(for failure: LLMFailure, provider: APIProvider, model: String) -> String {
        switch failure {
        case .missingKey:              return "llm.error.missingKey".loc(provider.title)
        case .otherProvider(let name): return "keys.format.otherProvider".loc(name)
        case .emptyAnswer:             return "llm.error.emptyAnswer".loc(model)
        case .truncated:               return "llm.error.truncated".loc(model)
        case .refused:                 return "llm.error.refused".loc(model)
        case .offline:                 return "llm.error.offline".loc
        case .timeout:                 return "llm.error.timeout".loc(provider.title)
        case .network:                 return "llm.error.network".loc(provider.title)
        case .noCredit:                return "llm.error.noCredit".loc(provider.title)
        case .billing:                 return "llm.error.billing".loc(provider.title)
        case .spendLimit:              return "llm.error.spendLimit".loc(provider.title)
        case .tierCap:                 return "llm.error.tierCap".loc(provider.title)
        case .badModel:                return "llm.error.badModel".loc(model)
        case .badKey:                  return "llm.error.badKey".loc(provider.title)
        case .providerQuota:           return "llm.error.providerQuota".loc(provider.title)
        case .badParams:               return "llm.error.badParams".loc(model)
        case .noModelAccess:           return "llm.error.http403".loc(provider.title, model)
        case .rateLimited:             return "llm.error.http429".loc(provider.title)
        case .outage:                  return "llm.error.http5xx".loc(provider.title)
        case .modelUnavailable:        return "llm.error.http404".loc(model)
        case .generic:                 return "llm.error.generic".loc(provider.title)
        }
    }
}
