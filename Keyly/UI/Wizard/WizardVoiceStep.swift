import SwiftUI

/// Step 2 "Voice": where speech is recognised. Three cards — "Local model", "Insert all at once",
/// "Type while speaking" (the names of the voice screen) — and under them what the chosen
/// one still needs: the local model is downloaded right here with its progress (the former
/// conditional "Model" step), the cloud needs a recognition key — "Add key" or "Later".
///
/// A local pick sends nothing to the cloud, and a cloud pick doesn't need the local model — so the
/// local card never offers a key as the way
/// out, and a cloud card never offers the model.
struct WizardVoiceStep: View {
    /// The method shown as chosen — a cloud card picked without a key counts (see `WizardView`).
    let mode: VoiceRecognitionMode
    /// What the chosen method still lacks (`WizardFlow.voiceMethodBlocker`).
    let blocker: WizardTryOutBlocker?
    /// The recognition key in use, for the "ready" line: name and provider.
    let recognitionKey: (name: String, provider: APIProvider)?
    let context: WizardNoticeContext
    let onChoose: (VoiceRecognitionMode) -> Void

    /// The local card's promise depends on it: "offline" is false once processing goes to the cloud.
    @AppStorage(SettingsKeys.textPolishLevel) private var polishLevelRaw: String = TextPolishLevel.default.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: 6) {
                Text("wizard.voice.title".loc)
                    .font(Theme.Typography.title(20))
                    .foregroundStyle(Theme.Colors.fg)
                Text("wizard.voice.subtitle".loc)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Cards of one row height: the row takes its tallest card's height, each fills it.
            HStack(alignment: .top, spacing: Theme.Space.s) {
                card(.onDevice, title: "voice.mode.onDevice".loc, hint: localHint)
                card(.cloudBatch, title: "voice.mode.cloudBatch".loc, hint: "wizard.voice.cloudBatch.hint".loc)
                card(.cloudLive, title: "voice.mode.cloudLive".loc, hint: "wizard.voice.cloudLive.hint".loc)
            }
            .fixedSize(horizontal: false, vertical: true)
            detail
        }
    }

    private var localHint: String {
        let polish = TextPolishLevel(rawValue: polishLevelRaw) ?? .default
        return polish.requiresLLM ? "wizard.voice.local.hint.withPolish".loc : "wizard.voice.local.hint".loc
    }

    /// What the chosen method needs, on the full width under the cards.
    @ViewBuilder
    private var detail: some View {
        if mode == .onDevice {
            // The ready step body: "Download now" / progress + "Stop" / "Retry", and under it what
            // "Later" means — the guide can move on while the download runs.
            WizardModelStep(fixture: context.modelFixture)
        } else if let blocker {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                WizardBlockerNotice(blocker: blocker, context: context)
                    .padding(Theme.Space.m)
                    .background(cardShape(selected: false))
                Text("wizard.voice.keyLater".loc)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if let recognitionKey {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.Colors.success)
                    .frame(width: 20)
                Text("wizard.voice.keyReady".loc(recognitionKey.name, recognitionKey.provider.title))
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fg)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(Theme.Space.m)
            .background(cardShape(selected: false))
        }
    }

    /// One choice of three: the selected card is lighter with a stronger edge and a filled circle —
    /// the same marks as the voice screen's options.
    private func card(_ value: VoiceRecognitionMode, title: String, hint: String) -> some View {
        let isOn = value == mode
        return Button { onChoose(value) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: Theme.Space.s) {
                    marker(isOn: isOn)
                    Text(title)
                        .font(Theme.Typography.bodyEmphasis)
                        .foregroundStyle(Theme.Colors.fg)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(hint)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Theme.Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(cardShape(selected: isOn))
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .buttonStyle(.keylyPlain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("keyly.wizard.voice.\(value.rawValue)")
    }

    private func cardShape(selected: Bool) -> some View {
        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            .fill(selected ? Theme.Colors.surfaceHover : Theme.Colors.surface)
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .stroke(selected ? Theme.Colors.borderStrong : Theme.Colors.border, lineWidth: 1))
    }

    private func marker(isOn: Bool) -> some View {
        ZStack {
            Circle()
                .stroke(isOn ? Theme.Colors.accent : Theme.Colors.borderStrong, lineWidth: 1)
                .frame(width: 14, height: 14)
            if isOn {
                Circle()
                    .fill(Theme.Colors.accent)
                    .frame(width: 7, height: 7)
            }
        }
    }
}
