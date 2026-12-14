import Foundation

/// Key value types, kept apart from `APIKeyStore`.
///
/// They used to live inside the store file, which drags in SwiftUI, `UserDefaults` and the main
/// actor — so the test package could not see `APIProvider` at all, and the rules that decide where
/// a key may go (recognition, processing) could only be checked by hand. Here they are plain
/// Foundation values, linked into the test package by path.
enum APIProvider: String, Codable, CaseIterable {
    case openai
    case gemini
    case anthropic

    var title: String {
        switch self {
        case .openai:    return "OpenAI"
        case .gemini:    return "Gemini"
        case .anthropic: return "Anthropic"
        }
    }

    /// Default model for a NEW key.
    ///
    /// It used to be `gpt-4o-mini`. In real use, only one of five typo fixes was correct — the model
    /// either found no errors at all or fixed one of two. Switching the model manually gave a
    /// correct result, so the prompt wasn't the problem. The default must give a working product
    /// out of the box, not the impression that "typo fixing doesn't work"; the price difference on
    /// texts of this size is fractions of a cent per call.
    var defaultModel: String {
        switch self {
        case .openai:
            return "gpt-6-luna"
        case .gemini:
            // A `-latest` alias, not a pinned version: a pinned model once returned 404
            // "gemini-2.5-flash is no longer available to new users" — the default model failed
            // on a fresh key. The alias points to whatever the provider currently serves.
            return "gemini-flash-latest"
        case .anthropic:
            // The cheapest and fastest of the three: typo fixing and transcript polishing are
            // short edits where a bigger model buys nothing but seconds and money.
            return "claude-haiku-5-5"
        }
    }

    /// Whether the provider can turn speech into text. Anthropic has no speech recognition, so its
    /// key is never allowed into the voice RECOGNITION selection (it still works for processing).
    /// One property instead of a check in every place that reads the voice key: seven such places
    /// existed, and a rule enforced in two of them would lose dictations in the other five.
    var canTranscribe: Bool {
        switch self {
        case .openai, .gemini: return true
        case .anthropic:       return false
        }
    }

    /// Providers that may stand in the recognition row.
    static var transcribing: [APIProvider] { allCases.filter(\.canTranscribe) }

    /// Whether "Type while speaking" works with this provider's key: the live session is OpenAI's
    /// realtime API (`RealtimeTranscriptionClient`), and the voice screen dims the method without
    /// an OpenAI key (`VoiceEngineSection`, `voice.mode.cloudLive.needsOpenAI`).
    var canTypeWhileSpeaking: Bool { self == .openai }

    /// What a key can be used for — the list in the "Add API key" sheet. A newcomer picked a
    /// provider blind and learned that Claude doesn't recognise speech only after saving its key
    /// — the sheet now says it for every provider before the key is pasted.
    enum Ability: CaseIterable {
        case typoCorrection, customModules, voiceProcessing, recognition, typeWhileSpeaking
    }

    /// Text jobs go through one route for all three (`LLMCompletion`); speech only where the
    /// provider has it.
    func can(_ ability: Ability) -> Bool {
        switch ability {
        case .typoCorrection, .customModules, .voiceProcessing: return true
        case .recognition:       return canTranscribe
        case .typeWhileSpeaking: return canTypeWhileSpeaking
        }
    }

    /// How a key is paid for, said BEFORE it is pasted — a catalog key (this file is in the test
    /// package, where the catalog is not available). The check can only report "no money" after
    /// the fact; for Anthropic the likeliest dead end is that the API is billed apart from a
    /// Claude plan.
    /// OpenAI: "New API accounts use prepaid billing… The minimum purchase is $5" —
    /// https://help.openai.com/en/articles/8264644, checked December 2026.
    /// Gemini: the pricing page's "Free" tier — "Free input & output tokens", "Content used to
    /// improve our products"; every Flash model of the Keyly list is "Free of charge" there —
    /// https://ai.google.dev/gemini-api/docs/pricing, checked December 2026.
    /// Anthropic: "Claude API and playground usage is billed through prepaid usage credits" —
    /// https://support.claude.com/en/articles/8977456, checked December 2026; the plan credits line is
    /// `keys.add.anthropicBilling`.
    var paymentLocKey: String {
        switch self {
        case .openai:    return "keys.add.payOpenAI"
        case .gemini:    return "keys.add.payGemini"
        case .anthropic: return "keys.add.anthropicBilling"
        }
    }

    /// The shape of a key in the "add key" field: a truncated or foreign key is visible at once.
    var keyPlaceholder: String {
        switch self {
        case .openai:    return "sk-..."
        case .gemini:    return "AIza..."
        case .anthropic: return "sk-ant-..."
        }
    }

    /// Where the provider issues keys.
    ///
    /// Anthropic: the old console.anthropic.com/settings/keys redirects here (checked December 2026).
    var keysURL: URL {
        switch self {
        case .openai:    return URL(string: "https://platform.openai.com/api-keys")!
        case .gemini:    return URL(string: "https://aistudio.google.com/apikey")!
        case .anthropic: return URL(string: "https://platform.claude.com/settings/keys")!
        }
    }

    /// Catalog key of the "where to get a key" link. A key, not text: this file is in the test
    /// package, where the string catalog is not available.
    var whereToGetKeyLocKey: String {
        switch self {
        case .openai:    return "keys.add.whereOpenAI"
        case .gemini:    return "keys.add.whereGemini"
        case .anthropic: return "keys.add.whereAnthropic"
        }
    }

    /// The provider as the format checker knows it (`APIKeyFormat` keeps its own enum so it can be
    /// tested without this file).
    var formatKind: APIKeyFormat.Kind {
        switch self {
        case .openai:    return .openai
        case .gemini:    return .gemini
        case .anthropic: return .anthropic
        }
    }
}

struct APIKeyEntry: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var value: String
    var provider: APIProvider
    var isBuiltin: Bool
    var model: String?
}

struct APIKeySelection: Codable, Equatable {
    var provider: APIProvider
    var keyId: UUID
    var model: String?
}

/// The voice PROCESSING ("Tidy up" / "Rewrite") key choice, stored apart from recognition.
///
/// One voice selection used to carry both the recognition key and the processing model, so a
/// Claude key could never process dictation (it can't recognise speech). Now processing has its
/// own choice with two shapes:
/// - `inheritsKey == true` — "same as recognition": the key follows the recognition key; `model`
///   is processing's own model, remembered together with the `provider` it was picked for (when
///   the recognition key moves to another provider, that model no longer applies);
/// - `inheritsKey == false` — its own key (`provider` + `keyId`) and model.
/// No stored value at all means "same as recognition" with the recognition selection's model —
/// exactly what everyone had before the split, so nothing is migrated or written.
struct TextPolishSelection: Codable, Equatable {
    var inheritsKey: Bool
    var provider: APIProvider
    var keyId: UUID
    var model: String?

    static func own(_ selection: APIKeySelection) -> TextPolishSelection {
        TextPolishSelection(inheritsKey: false, provider: selection.provider,
                            keyId: selection.keyId, model: selection.model)
    }

    static func inherited(model: String, pickedFor provider: APIProvider) -> TextPolishSelection {
        TextPolishSelection(inheritsKey: true, provider: provider,
                            keyId: APIKeySelectionRules.noKeyId, model: model)
    }
}

enum APIKeyContext: Codable, Equatable {
    case errorFix
    /// Voice RECOGNITION key (and, for Gemini, the recognition model).
    case voiceToText
    /// Voice transcript PROCESSING ("Tidy up" / "Rewrite") — its own key and model.
    case textPolish
    case customModule(UUID)

    private enum CodingKeys: String, CodingKey { case type, id }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .errorFix:
            try container.encode("errorFix", forKey: .type)
        case .voiceToText:
            try container.encode("voiceToText", forKey: .type)
        case .textPolish:
            try container.encode("textPolish", forKey: .type)
        case .customModule(let id):
            try container.encode("customModule", forKey: .type)
            try container.encode(id, forKey: .id)
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "errorFix": self = .errorFix
        case "voiceToText": self = .voiceToText
        case "textPolish": self = .textPolish
        case "customModule":
            let id = try container.decode(UUID.self, forKey: .id)
            self = .customModule(id)
        default:
            self = .errorFix
        }
    }
}

enum APIKeyError: Error, Equatable {
    case missingKey
    /// The stored value is unmistakably ANOTHER provider's key (its documented prefix). Carries that
    /// provider's name.
    case otherProvider(name: String)
}

extension APIProvider {
    /// Refuses before anything leaves the machine: a Claude key saved under OpenAI (pasted there
    /// before 3.1, when there was no Anthropic section) must not be sent to api.openai.com — the
    /// request would hand a secret to a third party and come back as a bare "rejected" anyway.
    func ensureKeyBelongs(_ key: String) throws {
        if case .otherProvider(let name) = APIKeyFormat.check(key, provider: formatKind) {
            throw APIKeyError.otherProvider(name: name)
        }
    }
}
