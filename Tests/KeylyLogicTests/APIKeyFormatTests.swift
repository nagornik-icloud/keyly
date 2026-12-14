import Testing
@testable import KeylyLogic

/// Key format check before any network call.
///
/// Motivated by a real run: pasting `sk-test` showed just
/// "Error" in the key row, with no hint of what was wrong or where to go.
struct APIKeyFormatTests {

    @Test("Обрезанный ключ OpenAI ловится по длине, а не по ответу сети")
    func shortOpenAIKey() {
        #expect(APIKeyFormat.check("sk-test", provider: .openai) == .tooShort)
    }

    @Test("Настоящий по виду ключ проходит")
    func plausibleKeysPass() {
        #expect(APIKeyFormat.check("sk-proj-" + String(repeating: "a", count: 40), provider: .openai) == .ok)
        #expect(APIKeyFormat.check("AIza" + String(repeating: "b", count: 35), provider: .gemini) == .ok)
    }

    @Test("Ключ чужого провайдера опознаётся по префиксу")
    func wrongProviderDetected() {
        #expect(APIKeyFormat.check("AIza" + String(repeating: "b", count: 35), provider: .openai)
                == .wrongPrefix(expected: "sk-"))
        #expect(APIKeyFormat.check("sk-" + String(repeating: "a", count: 40), provider: .gemini)
                == .wrongPrefix(expected: "AIza"))
    }

    @Test("Пустой ключ и пробелы — отдельный вердикт")
    func emptyDetected() {
        #expect(APIKeyFormat.check("", provider: .openai) == .empty)
        #expect(APIKeyFormat.check("   \n", provider: .gemini) == .empty)
    }

    @Test("Пробелы по краям не мешают настоящему ключу")
    func trimsWhitespace() {
        let key = "  sk-" + String(repeating: "a", count: 40) + "\n"
        #expect(APIKeyFormat.check(key, provider: .openai) == .ok)
    }

    @Test("Сетевую проверку отменяют только безнадёжные случаи")
    func onlyHopelessCasesBlockNetwork() {
        // A key with an unfamiliar prefix may still work: providers introduce new
        // formats. Declaring it invalid before the network call would deny the user the check.
        #expect(!APIKeyFormat.blocksNetworkCheck(.wrongPrefix(expected: "AIza")))
        #expect(!APIKeyFormat.blocksNetworkCheck(.ok))
        #expect(APIKeyFormat.blocksNetworkCheck(.empty))
        #expect(APIKeyFormat.blocksNetworkCheck(.tooShort))
    }

    @Test("У каждого отказа есть человеческое объяснение")
    func everyFailureExplains() {
        for verdict: APIKeyFormat.Verdict in [.empty, .wrongPrefix(expected: "sk-"), .tooShort] {
            #expect(APIKeyFormat.messageKey(for: verdict) != nil, "\(verdict) без объяснения")
        }
        #expect(APIKeyFormat.messageKey(for: .ok) == nil)
    }

    // MARK: - Anthropic

    private static let anthropicKey = "sk-ant-api03-" + String(repeating: "a", count: 90)

    @Test("Настоящий по виду ключ Anthropic проходит")
    func plausibleAnthropicKeyPasses() {
        #expect(APIKeyFormat.check(Self.anthropicKey, provider: .anthropic) == .ok)
    }

    @Test("Обрезанный ключ Anthropic ловится по длине")
    func shortAnthropicKey() {
        #expect(APIKeyFormat.check("sk-ant-api03-abc", provider: .anthropic) == .tooShort)
    }

    @Test("Ключ OpenAI в разделе Anthropic — подсказка про префикс sk-ant-")
    func openAIKeyUnderAnthropic() {
        #expect(APIKeyFormat.check("sk-proj-" + String(repeating: "a", count: 40), provider: .anthropic)
                == .wrongPrefix(expected: "sk-ant-"))
    }

    /// OpenAI's own rule is "starts with sk-", and an Anthropic key passes it — without this verdict
    /// it would go to api.openai.com and come back as a bare "rejected".
    @Test("Ключ Anthropic в разделе OpenAI или Gemini опознаётся как чужой и не уходит в сеть")
    func anthropicKeyUnderOtherProviders() {
        for provider: APIKeyFormat.Kind in [.openai, .gemini] {
            let verdict = APIKeyFormat.check(Self.anthropicKey, provider: provider)
            #expect(verdict == .otherProvider(name: "Anthropic"), "\(provider): \(verdict)")
            #expect(APIKeyFormat.blocksNetworkCheck(verdict))
            #expect(APIKeyFormat.messageKey(for: verdict)?.key == "keys.format.otherProvider")
            #expect(APIKeyFormat.messageKey(for: verdict)?.argument == "Anthropic")
        }
    }

    @Test("Каждый провайдер приложения проверяется своим правилом формата")
    func everyProviderHasItsOwnFormat() {
        // A ternary `== .openai ? .openai : .gemini` once checked every non-OpenAI key against
        // Gemini's "AIza" rule. The mapping is a switch now; this pins it.
        #expect(APIProvider.openai.formatKind == .openai)
        #expect(APIProvider.gemini.formatKind == .gemini)
        #expect(APIProvider.anthropic.formatKind == .anthropic)
        #expect(Set(APIProvider.allCases.map(\.formatKind)) == Set(APIKeyFormat.Kind.allCases))
    }

    @Test("Ключ Claude, сохранённый под OpenAI или Gemini, не уходит чужому провайдеру")
    func claudeKeyNeverLeavesForAnotherProvider() {
        let claude = "sk-ant-api03-" + String(repeating: "x", count: 80)
        for provider in [APIProvider.openai, .gemini] {
            #expect(throws: APIKeyError.otherProvider(name: "Anthropic")) {
                try provider.ensureKeyBelongs(claude)
            }
        }
        // Its own section, and ordinary keys of the other providers, pass untouched.
        #expect(throws: Never.self) { try APIProvider.anthropic.ensureKeyBelongs(claude) }
        #expect(throws: Never.self) { try APIProvider.openai.ensureKeyBelongs("sk-proj-" + String(repeating: "a", count: 40)) }
        #expect(throws: Never.self) { try APIProvider.gemini.ensureKeyBelongs("AIza" + String(repeating: "b", count: 35)) }
        // A mere prefix hint (not another provider's documented prefix) is not a reason to refuse.
        #expect(throws: Never.self) { try APIProvider.openai.ensureKeyBelongs("new-format-" + String(repeating: "c", count: 30)) }
    }
}
