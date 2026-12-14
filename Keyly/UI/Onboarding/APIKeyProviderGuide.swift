import SwiftUI

/// The part of the "Add API key" sheet that helps someone who has never made a key: what this
/// provider's key can do, roughly what it costs and how it is paid, and three steps to get one.
///
/// Why. The sheet used to be three provider tabs and one grey address line. A newcomer picked a
/// provider blind: that Claude doesn't recognise speech, that "Type while speaking" needs OpenAI,
/// that Gemini has a free tier and OpenAI wants money up front — all of it surfaced only after the
/// key was saved and half the features stayed silent.
///
/// Prices come from `ModelPricing` (each number there carries its price-list address and date) for
/// the provider's DEFAULT models; where the price can't be stated, no number is shown.
///
/// `snapshot=true` draws the link as plain text (`ImageRenderer` doesn't capture a live `Link`).
struct APIKeyProviderGuide: View {
    let provider: APIProvider
    var snapshot: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            abilities
            howToGet
        }
    }

    // MARK: - What the key can do

    private var abilities: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(text: "keys.add.abilities".loc(provider.title))
            // Text jobs on the left, speech on the right: the column a provider lacks is the one
            // that reads as crossed out, so "no speech" is seen at a glance, not read.
            Grid(alignment: .leading, horizontalSpacing: Theme.Space.l, verticalSpacing: 6) {
                GridRow {
                    abilityRow(.typoCorrection)
                    abilityRow(.recognition)
                }
                GridRow {
                    abilityRow(.customModules)
                    abilityRow(.typeWhileSpeaking)
                }
                GridRow {
                    abilityRow(.voiceProcessing)
                    Color.clear.frame(height: 1)
                }
            }
            if let price = priceLine {
                caption(price)
            }
            caption(provider.paymentLocKey.loc)
        }
    }

    private func abilityRow(_ ability: APIProvider.Ability) -> some View {
        let can = provider.can(ability)
        return HStack(spacing: 6) {
            Image(systemName: can ? "checkmark" : "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(can ? Theme.Colors.success : Theme.Colors.fgDim)
                .frame(width: 12)
            Text(Self.titleKey(ability).loc)
                .font(Theme.Typography.body)
                .foregroundStyle(can ? Theme.Colors.fg : Theme.Colors.fgDim)
                .lineLimit(1)
                .fixedSize()
        }
        // One element for VoiceOver: "Speech recognition, no" — the glyph alone says nothing aloud.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.titleKey(ability).loc)
        .accessibilityValue((can ? "keys.add.ability.yes" : "keys.add.ability.no").loc)
    }

    static func titleKey(_ ability: APIProvider.Ability) -> String {
        switch ability {
        case .typoCorrection:    return "module.errorFix.title"
        case .customModules:     return "keys.add.ability.customModules"
        case .voiceProcessing:   return "keys.consumer.voicePolish"
        case .recognition:       return "keys.add.ability.recognition"
        case .typeWhileSpeaking: return "keys.add.ability.live"
        }
    }

    /// "Default model: ≈ $0.001 per page of text · ≈ $0.003 per minute of speech", or nil when
    /// neither price is known (Gemini's default is an alias whose model Google doesn't publish).
    private var priceLine: String? {
        let price = ModelPricing.defaultsPrice(textModel: provider.defaultModel,
                                               recognitionModel: Self.defaultRecognitionModel(provider))
        // Each part is kept whole (non-breaking spaces): the line may wrap only at "·", not leave
        // "≈ $0.003 per" on one line and "minute of speech" on the next.
        // The text price in the same words as under every model picker ("per page of text"): the
        // sheet said "per page" and the screens said "per call" for the same number.
        let parts = [price.perCall.map { "pricing.perCall".loc($0) },
                     price.perMinute.map { "keys.add.price.voice".loc($0) }]
            .compactMap { $0?.replacingOccurrences(of: " ", with: "\u{00A0}") }
        guard !parts.isEmpty else { return nil }
        return "keys.add.price.defaults".loc(parts.joined(separator: " · "))
    }

    /// The model that recognises speech with a NEW key of this provider: OpenAI has its own
    /// transcription model, Gemini recognises with the key's general model, Claude doesn't.
    static func defaultRecognitionModel(_ provider: APIProvider) -> String? {
        switch provider {
        case .openai:    return TranscriptionModelCatalog.openAIDefaultID
        case .gemini:    return provider.defaultModel
        case .anthropic: return nil
        }
    }

    // MARK: - How to get a key

    private var howToGet: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(text: "keys.add.howTo".loc)
            VStack(alignment: .leading, spacing: 6) {
                step(1) {
                    // Drawn AS A LINK — the accent, an outward arrow, the hand pointer. Grey like the
                    // captions around it, the one way out for someone without a key read as a note.
                    if snapshot {
                        linkLabel
                    } else {
                        Link(destination: provider.keysURL) { linkLabel }
                            .buttonStyle(.keylyPlain)
                            .pointerStyle(.link)
                    }
                }
                step(2) { stepText("keys.add.step2".loc) }
                step(3) { stepText("keys.add.step3".loc) }
            }
        }
    }

    private func step<Content: View>(_ number: Int, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Text(verbatim: "\(number)")
                .font(Theme.Typography.mono(11, .semibold))
                .foregroundStyle(Theme.Colors.fgDim)
                .frame(width: 12, alignment: .leading)
            content()
        }
    }

    private func stepText(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typography.body)
            .foregroundStyle(Theme.Colors.fg)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Underlined: among the steps' body text the accent alone is as light as the text around it,
    /// and only the arrow said "link". The arrow is part of the same text, joined by a
    /// non-breaking space, so a wrapped line carries it with its last word, never alone.
    private var linkLabel: some View {
        (Text(provider.whereToGetKeyLocKey.loc).underline(true, color: Theme.Colors.fgDim)
         + Text(verbatim: "\u{00A0}")
         + Text(Image(systemName: "arrow.up.right")).font(.system(size: 8, weight: .semibold)))
            .font(Theme.Typography.body)
            .foregroundStyle(Theme.Colors.accent)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    // Grey, not yellow: something to know, not something to do now — yellow made a note the
    // brightest spot of the sheet, louder than the fields and Save.
    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typography.caption)
            .foregroundStyle(Theme.Colors.fgMuted)
            .fixedSize(horizontal: false, vertical: true)
    }
}
