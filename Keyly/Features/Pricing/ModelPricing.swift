import Foundation

/// Approximate price of a model call.
///
/// Why. The user picks a model from ten names that mean nothing to them, with no hint of how
/// "gpt-4o" differs from "gpt-4o-mini" in cost — and the difference is more than tenfold. A
/// caption under the name turns a list of slugs into a meaningful choice.
///
/// HONEST NUMBERS. This is an ESTIMATE, not a tariff. The provider sets prices, they change,
/// and the app doesn't fetch them. Therefore:
/// - the price is shown with "≈" and the caption explicitly calls it approximate;
/// - models whose price can't be stated confidently get `nil` — and NO caption at all.
///   A made-up number is worse than nothing here: people make money decisions based on it.
///
/// The numbers come from the providers' public price lists (OpenAI, Anthropic, Google), copied by
/// hand. There's no automatic check: when adding a model, either bring the number from the price
/// list — with its address next to it — or leave `nil`.
enum ModelPricing {

    /// What a job is billed by — and so what the caption under a model says. The same model can
    /// stand in two pickers (a Gemini model recognises speech and processes text), so the unit is
    /// chosen by the picker, not looked up by the model.
    enum Unit {
        /// Text jobs: one reference call (`referenceInputTokens` in, `referenceOutputTokens` out) —
        /// a page of text in and a page out, so every screen captions it "per page of text"
        /// (`pricing.perCall`). The add-key sheet and the pickers once named the SAME number "per
        /// page" and "per call", and people trusted neither.
        case perCall
        /// Speech recognition: one minute of audio.
        case perMinute

        func price(for model: String) -> String? {
            switch self {
            case .perCall: return ModelPricing.perCall(for: model)
            case .perMinute: return ModelPricing.perMinute(for: model)
            }
        }
    }

    /// Reference request size for the text figure: about a page of text in and the same out —
    /// what fixing one page costs. Real calls are shorter or longer — hence the "≈".
    static let referenceInputTokens = 500.0
    static let referenceOutputTokens = 500.0

    /// Price per million tokens: (input, output).
    private static let perMillion: [String: (input: Double, output: Double)] = [
        // OpenAI: https://developers.openai.com/api/docs/pricing (redirect target of
        // platform.openai.com/docs/pricing), tab Standard, 13.12.2026; gpt-5.5 — the row for
        // prompts under 272K tokens, every edit here is far below that.
        "gpt-6-luna":    (0.10,  0.50),
        "gpt-6.1-terra": (1.00,  5.00),
        "gpt-5.5":       (5.00, 30.00),
        // Anthropic: https://platform.claude.com/docs/en/about-claude/pricing.
        // Haiku 5.5 is the rate for prompts up to 100k tokens — every edit here is far below that.
        "claude-haiku-5-5":  (0.10,  0.50),
        "claude-sonnet-5-5": (2.00, 10.00),
        "claude-opus-5-5":   (4.00, 20.00),
        // Gemini text prices live in `geminiPerMillion` (one entry serves both units).
    ]

    /// Transcription price per minute of audio, as the provider bills it.
    /// OpenAI: https://developers.openai.com/api/docs/pricing, "Speech and transcription",
    /// 13.12.2026: `gpt-transcribe` $0.0045 per minute of audio (its model page
    /// https://developers.openai.com/api/docs/models/gpt-transcribe says the same).
    /// `gpt-realtime-whisper` — the live-typing model (`RecognitionModelPlan.streamingOpenAI`): the
    /// same table, row "Live transcription", and its model page
    /// https://developers.openai.com/api/docs/models/gpt-realtime-whisper ("Realtime audio duration,
    /// per minute"). Its price used to be shown nowhere while the screen
    /// showed the price of a file model that never went into the stream.
    private static let perAudioMinute: [String: Double] = [
        "gpt-transcribe":         0.0045,
        "gpt-realtime-whisper":   0.017,
    ]

    // MARK: - Gemini
    //
    // Gemini has no per-minute rate: it recognises speech with a general model billed by TOKENS —
    // audio in, the prompt in, the transcript out. So the minute is computed (`geminiMinute`).
    //
    // Prices: https://ai.google.dev/gemini-api/docs/pricing (opens as aistudio.google.com/docs/pricing),
    // tab Standard, column "Paid Tier, per 1M tokens in USD". Output price there
    // is "including thinking tokens". Default thinking: https://ai.google.dev/gemini-api/docs/thinking,
    // table "Default Thinking". Keyly's requests don't switch thinking off
    // (`GeminiClient`: no `generationConfig`), so a model that thinks by default bills an unknown
    // number of thinking tokens at the output price — its price is NOT stated (`nil`).
    //
    // | model in the Keyly list   | audio / text in / out, $ per 1M | default thinking | price            |
    // |---------------------------|---------------------------------|------------------|------------------|
    // | gemini-2.5-flash-lite     | 0.30 / 0.10 / 0.40              | Off              | stated (below)   |
    // | gemini-3-flash-preview    | 1.00 / 0.50 / 3.00              | On (high)        | nil — thinking   |
    // | gemini-3.5-flash-lite     | 0.30 / 0.30 / 2.50              | On (minimal)     | nil — thinking*  |
    // | gemini-3.8-flash          | 0.75 / 0.75 / 3.75 (1.50 / 7.50 from 2027) | On (medium) | nil — thinking |
    // | gemini-flash-latest       | —                               | —                | nil — target unpublished |
    // | gemini-flash-lite-latest  | —                               | —                | nil — target unpublished |
    //
    // * "minimal" is documented as "near-off thinking for most queries" — near, not zero.
    // The `-latest` aliases are "hot-swapped with every new release"
    // (https://ai.google.dev/gemini-api/docs/models#latest); which model stands behind them today
    // Google doesn't publish, so neither its price nor its thinking is known.
    // To state a thinking model's price honestly: measure `usageMetadata.thoughtsTokenCount` on a
    // real dictation, or switch thinking off in the request — then add the row here.

    /// Gemini models whose recognition and text price CAN be stated: (audio input, text input,
    /// output) per million tokens. Only models that don't think by default (see the table above).
    private static let geminiPerMillion: [String: (audio: Double, text: Double, output: Double)] = [
        "gemini-2.5-flash-lite": (0.30, 0.10, 0.40),
    ]

    /// Audio tokens in one minute: "32 tokens per second of audio (1 minute = 1,920 tokens)" —
    /// https://ai.google.dev/gemini-api/docs/audio#technical-details.
    static let geminiAudioTokensPerMinute = 1_920.0

    /// Transcript tokens per minute of speech — an ASSUMPTION. Google's own estimate for its
    /// transcription model is "175 text tokens per minute for output" (pricing page, footnote of
    /// gemini-3.5-transcribe); Russian takes about twice the tokens per word of English, and Keyly
    /// dictation is Russian first — so twice that. Overstates an English minute, on purpose.
    static let geminiTranscriptTokensPerMinute = 175.0 * 2

    /// Price of one minute of recognition with a Gemini model, in dollars, or `nil`.
    ///
    /// minute = audio tokens × audio price + prompt tokens × text price + transcript tokens ×
    /// output price. The prompt is the one Keyly really sends (`TranscriptionPrompt`), counted as
    /// one token per character — an upper bound (a token is a character or more); it is a few
    /// percent of the total. A dictation shorter than a minute still sends the whole prompt, so a
    /// short one costs a little more per minute than this.
    static func geminiMinute(for model: String) -> Double? {
        guard let p = geminiPerMillion[model] else { return nil }
        // "Auto" — the default language; the other prompts differ by a few characters.
        let promptTokens = Double(TranscriptionPrompt.text(forModel: model, language: nil).count)
        return (geminiAudioTokensPerMinute * p.audio
                + promptTokens * p.text
                + geminiTranscriptTokensPerMinute * p.output) / 1_000_000
    }

    // MARK: - Add-key sheet

    /// What a provider's DEFAULT models cost — the price line of the "Add API key" sheet, where the
    /// person hasn't picked a model yet. Each part is `nil` where the price can't be stated, and
    /// the sheet then shows no number (Gemini's default is a `-latest` alias, see above).
    struct DefaultsPrice: Equatable {
        /// Text job (typos, a custom module), per reference call.
        let perCall: String?
        /// Speech recognition, per minute of audio; `nil` too for a provider that can't recognise.
        let perMinute: String?

        var isKnown: Bool { perCall != nil || perMinute != nil }
    }

    static func defaultsPrice(textModel: String, recognitionModel: String?) -> DefaultsPrice {
        DefaultsPrice(perCall: perCall(for: textModel),
                      perMinute: recognitionModel.flatMap { perMinute(for: $0) })
    }

    // MARK: - Captions

    /// Ready AMOUNT per call, or `nil`. The UI layer supplies the catalog key — this type is in
    /// the test package, where `.loc` isn't available (same approach as `BareKeyWarning`).
    static func perCall(for model: String) -> String? {
        let gemini = geminiPerMillion[model].map { (input: $0.text, output: $0.output) }
        guard let p = perMillion[model] ?? gemini else { return nil }
        let usd = p.input / 1_000_000 * referenceInputTokens
                + p.output / 1_000_000 * referenceOutputTokens
        return format(usd)
    }

    /// Ready amount per minute of audio, or `nil`.
    static func perMinute(for model: String) -> String? {
        guard let usd = perAudioMinute[model] ?? geminiMinute(for: model) else { return nil }
        return format(usd)
    }

    /// Dollars with SIGNIFICANT precision: for cheap models two decimals give "$0.00", i.e.
    /// "free" — exactly the mistake the caption exists to prevent.
    /// Under ten cents — two significant digits: $0.0003, $0.0045, $0.017. A fixed number of
    /// decimals showed gpt-realtime-whisper's $0.017 as "$0.02" (+18%) and gpt-transcribe's $0.0045
    /// as "$0.004". From ten cents up — cents ("$0.10", not "$0.1").
    static func format(_ usd: Double) -> String {
        if usd >= 0.1 { return String(format: "$%.2f", usd) }
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.usesSignificantDigits = true
        f.maximumSignificantDigits = 2
        f.minimumSignificantDigits = 1
        return "$" + (f.string(from: NSNumber(value: usd)) ?? "0")
    }
}
