import Foundation

/// What went wrong with a text request — the reason, without the wording.
///
/// One classification for two answers: what the toast says (`LLMErrorPresenter`) and where a
/// click on it leads (`FixRoute`). Two separate readings of the same error would drift apart,
/// and the toast would say "pick another model" while its click opened something else.
enum LLMFailure: Equatable {
    case missingKey
    /// The stored value is another provider's key; carries that provider's name.
    case otherProvider(String)
    case emptyAnswer
    case truncated
    case refused
    case offline
    case timeout
    case network
    case noCredit
    case billing
    case spendLimit
    case tierCap
    /// The provider says the model does not exist (`model_not_found`, `not_found_error`).
    case badModel
    case badKey
    case providerQuota
    case badParams
    /// The key has no access to the model (403, `permission_error`).
    case noModelAccess
    case rateLimited
    case outage
    /// A bare 404 without a recognisable error code.
    case modelUnavailable
    case generic

    static func classify(_ error: Error, provider: APIProvider) -> LLMFailure {
        if let apiKeyError = error as? APIKeyError {
            switch apiKeyError {
            case .missingKey:              return .missingKey
            case .otherProvider(let name): return .otherProvider(name)
            }
        }

        if error is OpenAIError {
            return .emptyAnswer
        }

        // Anthropic answered, but the text can't be used. The user's text is untouched in every case.
        if let anthropic = error as? AnthropicError {
            switch anthropic {
            case .truncated:                          return .truncated
            case .refused:                            return .refused
            case .empty, .malformed, .unexpectedStop: return .emptyAnswer
            }
        }

        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost: return .offline
            case .timedOut:                                       return .timeout
            default:                                              return .network
            }
        }

        let ns = error as NSError
        let body = (ns.userInfo[NSLocalizedDescriptionKey] as? String) ?? ns.localizedDescription

        // Money problems (no credit, billing, the organization's spend cap) are said directly:
        // otherwise it is a bare "error" — or "too many requests" for a 429 spend cap — on a key
        // that was just created and looks perfectly fine.
        switch provider == .anthropic ? AnthropicClient.billingProblem(body) : nil {
        case .noCredit?:   return .noCredit
        case .billing?:    return .billing
        case .spendLimit?: return .spendLimit
        case .tierCap?:    return .tierCap
        case nil:          break
        }

        // The response body usually contains {"error":{"code":...,"message":...}} (OpenAI/Gemini)
        // or {"type":"error","error":{"type":...,"message":...}} (Anthropic).
        if let code = apiErrorCode(from: body) {
            switch code {
            case "model_not_found", "not_found_error":      return .badModel
            case "invalid_api_key", "authentication_error": return .badKey
            case "insufficient_quota":                      return .providerQuota
            case "unsupported_parameter", "unsupported_value": return .badParams
            case "permission_error":                        return .noModelAccess
            case "rate_limit_error":                        return .rateLimited
            case "overloaded_error", "api_error":           return .outage
            default:                                        break
            }
        }

        switch ns.code {
        case 401:       return .badKey
        case 403:       return .noModelAccess
        case 404:       return .modelUnavailable
        case 429:       return .rateLimited
        case 500...599: return .outage
        default:        return .generic
        }
    }

    /// Extracts `error.code` (or `error.type`) from the API response JSON body.
    private static func apiErrorCode(from body: String) -> String? {
        guard let data = body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = json["error"] as? [String: Any] else { return nil }
        if let code = error["code"] as? String { return code }
        if let type = error["type"] as? String { return type }
        return nil
    }
}
