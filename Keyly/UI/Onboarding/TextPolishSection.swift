import SwiftUI

/// Step 2 of the "Voice" screen — what happens to the recognised text.
///
/// Replaces the pair of toggles "Split into paragraphs" and "More accurate but slower", whose
/// labels did not match the prompts: the first promised "doesn't touch words and punctuation"
/// but actually fixed spelling and brand names; the second promised brand names but invoked a
/// prompt that never mentioned them and rewrote the text entirely. Three levels = three
/// prompts, nothing to lie about.
///
/// One strip of three segments and ONE description — of the selected level — instead of three
/// options each with its own paragraph. The processing
/// key is step 3: the screen keeps both key rows together.
struct TextPolishSection: View {

    @AppStorage(SettingsKeys.textPolishLevel) private var levelRaw: String = TextPolishLevel.default.rawValue

    /// Whether processing has a key. Without it the levels that call the model don't work, and by
    /// the screen rule they say so instead of silently doing nothing.
    var hasKey: Bool = true

    /// Why the upper levels need a key. The text differs by mode: on the on-device model the user
    /// may well be surprised — recognition runs offline after all — so they must be told that it is
    /// the PROCESSING that goes to the cloud, not the recording.
    var needsKeyReason: String = "polish.needsKey".loc

    /// The ONE line on where processing goes (it used to be said three times — under the local
    /// method, under the levels and in their reason). Shown only on levels that call the model and
    /// only with a key: on "As spoken", or with no key to send it, it would describe work that does
    /// not happen.
    var footnote: String?

    private var level: TextPolishLevel { TextPolishLevel(rawValue: levelRaw) ?? .default }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            KeylySegmented(
                selection: Binding(get: { level }, set: { levelRaw = $0.rawValue }),
                options: [
                    (.verbatim, "polish.verbatim".loc),
                    (.tidy, "polish.tidy".loc),
                    (.rewrite, "polish.rewrite".loc),
                ],
                unavailable: hasKey ? [:] : [.tidy: needsKeyReason, .rewrite: needsKeyReason],
                identifierPrefix: "keyly.voice.polish")
            Text(description)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.fgMuted)
                .fixedSize(horizontal: false, vertical: true)
            if level.requiresLLM, hasKey, let footnote {
                Text(footnote)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var description: String {
        switch level {
        case .verbatim: return "polish.verbatim.hint".loc
        case .tidy:     return "polish.tidy.hint".loc
        case .rewrite:  return "polish.rewrite.hint".loc
        }
    }
}
