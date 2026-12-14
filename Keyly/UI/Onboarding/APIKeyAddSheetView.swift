import SwiftUI

/// The "Add API key" sheet. Single source of truth for the real sheet (`addKeySheet` delegates
/// here) and the QA catalog: the sheet is modal and never appears in a screen capture, so without
/// a catalog frame the provider segments and the per-provider hints were never seen by a check.
///
/// `snapshot=true` is a static render for `ImageRenderer` (it doesn't capture live text fields
/// or links): fields and the link are drawn as `Text` with the same look.
struct APIKeyAddSheetView: View {
    static let width: CGFloat = 460

    @Binding var provider: APIProvider
    @Binding var name: String
    @Binding var value: String
    /// Which providers the sheet offers. Opened from the RECOGNITION picker it offers only those
    /// that can recognise speech: switching to Anthropic there and saving would leave the
    /// recognition row "not selected" with no word why.
    var providers: [APIProvider] = APIProvider.allCases
    var snapshot: Bool = false
    var onCancel: () -> Void = {}
    var onSave: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Text("keys.add.title".loc)
                .font(Theme.Typography.title(16))
                .foregroundStyle(Theme.Colors.fg)
            // Segments instead of a native Picker: a dropdown for choosing one of a few is an extra
            // click and foreign typography on a screen built from our own components.
            if providers.count > 1 {
                KeylySegmented(selection: $provider,
                               options: providers.map { ($0, $0.title) })
            }
            // Opened from the recognition row, the sheet drops Claude — without a word that read as
            // "Claude isn't supported at all", while it is on every other screen.
            if !providers.contains(.anthropic) {
                Text("keys.add.recognitionOnly".loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // What the key can do, what it costs, how it is paid and how to get one — BEFORE the
            // fields: someone without a key reads the steps first, then pastes. It used to be one
            // grey address line, and the provider was picked blind.
            APIKeyProviderGuide(provider: provider, snapshot: snapshot)
            field(placeholder: "keys.add.name".loc, text: $name, secure: false)
            // prompt with Text(verbatim:), NOT a string literal: SwiftUI treats a literal as a
            // LocalizedStringKey and pulls it into the catalog, where it lands as an untranslated
            // key and fails the localization test. The provider key format is the same in all
            // languages and is not translatable at all.
            field(placeholder: provider.keyPlaceholder, text: $value, secure: true)
            // Said at once and blocks saving: a Claude key under OpenAI used to be saved, assigned to
            // typos and recognition, and sent to api.openai.com on the first use.
            if let problem = Self.foreignKeyProblem(value, provider: provider) {
                Text(problem)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Theme.Space.s) {
                Spacer()
                Button("common.cancel".loc, action: onCancel)
                    .buttonStyle(KeylySecondaryButtonStyle())
                Button("common.save".loc, action: onSave)
                    .buttonStyle(KeylyPrimaryButtonStyle())
                    .disabled(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || Self.foreignKeyProblem(value, provider: provider) != nil)
            }
        }
        .padding(Theme.Space.xl)
        // A FIXED width: the guide's notes are paragraphs, and with only a minimum the sheet took
        // a long note's one-line width. The QA frames use the same number.
        .frame(width: Self.width)
        .background(Theme.Colors.bg)
        .onAppear {
            // A sheet limited to some providers must not open on one it doesn't offer.
            if !providers.contains(provider), let first = providers.first { provider = first }
        }
    }

    /// Why this value can't be saved under `provider`: it is unmistakably another provider's key.
    /// Only that case — a mere prefix mismatch stays a hint after the check, providers do change formats.
    static func foreignKeyProblem(_ value: String, provider: APIProvider) -> String? {
        guard case .otherProvider(let name) = APIKeyFormat.check(value, provider: provider.formatKind) else { return nil }
        return "keys.format.otherProvider".loc(name)
    }

    @ViewBuilder
    private func field(placeholder: String, text: Binding<String>, secure: Bool) -> some View {
        if snapshot {
            let shown = text.wrappedValue.isEmpty
                ? placeholder
                : (secure ? String(repeating: "•", count: min(text.wrappedValue.count, 24)) : text.wrappedValue)
            Text(verbatim: shown)
                .font(Theme.Typography.body)
                .foregroundStyle(text.wrappedValue.isEmpty ? Theme.Colors.fgMuted : Theme.Colors.fg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .keylyFieldBox()
        } else if secure {
            SecureField(keylyPlaceholder: placeholder, text: text)
                .textFieldStyle(KeylyTextFieldStyle())
        } else {
            TextField(keylyPlaceholder: placeholder, text: text)
                .textFieldStyle(KeylyTextFieldStyle())
        }
    }
}
