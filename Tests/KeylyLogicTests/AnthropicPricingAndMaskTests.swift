import Testing
@testable import KeylyLogic

/// Prices of the Claude models in the picker and the log mask for Anthropic keys.
struct AnthropicPricingAndMaskTests {

    /// Reference call: 500 tokens in + 500 out (`ModelPricing.reference*`).
    /// Rates — https://platform.claude.com/docs/en/about-claude/pricing, checked December 2026.
    @Test("Цена вызова трёх моделей Claude по официальному прайсу")
    func claudePerCall() {
        // Haiku 5.5: $0.10 / $0.50 per 1M → 0.00005 + 0.00025 = $0.0003.
        #expect(ModelPricing.perCall(for: "claude-haiku-5-5") == "$0.0003")
        // Sonnet 5.5: $2 / $10 per 1M → 0.001 + 0.005 = $0.006.
        #expect(ModelPricing.perCall(for: "claude-sonnet-5-5") == "$0.006")
        // Opus 5.5: $4 / $20 per 1M → 0.002 + 0.01 = $0.012 (two significant digits).
        #expect(ModelPricing.perCall(for: "claude-opus-5-5") == "$0.012")
    }

    @Test("Незнакомая модель Claude — без цены, а не с выдуманной")
    func unknownClaudeHasNoPrice() {
        #expect(ModelPricing.perCall(for: "claude-haiku-4-5") == nil)
    }

    /// The key travels in the `x-api-key` header and may show up in an error text or a request dump.
    @Test("Ключ Anthropic вырезается из журнала — и голый, и в заголовке")
    func anthropicKeyIsMasked() {
        let key = "sk-ant-api03-AbCdEf0123456789_xyz-AbCdEf0123456789"
        let bare = LogSanitizer.sanitize("invalid key \(key) rejected")
        #expect(!bare.contains(key), "голый ключ остался: \(bare)")
        let header = LogSanitizer.sanitize("x-api-key: \(key)")
        #expect(!header.contains(key), "ключ в заголовке остался: \(header)")
        #expect(!header.contains("AbCdEf0123456789"))
    }
}
