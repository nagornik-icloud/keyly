import SwiftUI

/// Dictation try-out on the "Voice" screen.
///
/// A separate view from `ModuleTryOutSection` because the interaction is fundamentally different:
/// there the user TYPES text and clicks "Check", here they SPEAK, and the action has a start
/// and an end. The "TRY IT" header and result styling stay shared — otherwise the same
/// meaning would look two different ways on neighboring screens.
struct VoiceTryOutSection: View {

    /// Whether the try-out is ready. A reason is mandatory: a silent disabled state is not allowed.
    let isReady: Bool
    var notReadyReason: String = ""
    /// Whether the processing key exists: without it the try-out makes no processing request, and
    /// the cost line must not promise one.
    var polishHasKey: Bool = false
    /// Frozen try-out state for the QA catalog: "Tidying up…" and a raw result with its reason
    /// exist only while a spoken phrase is processed, and no capture speaks. The button does nothing.
    var fixtureState: VoicePreview.State? = nil
    /// The local model isn't downloaded: the try-out's own button turns into "Download model" and
    /// starts the download. The grey "Record a phrase" with "the Download button is in the block
    /// above" sent a newcomer scrolling back up; a press that started the
    /// download under the title "Record a phrase" would promise a recording that doesn't happen.
    /// One button, its title says what it does — no third kind of button on the screen.
    var onDownloadModel: (() -> Void)? = nil

    @StateObject private var preview = VoicePreview()
    /// Fits the longest title of all steps in both languages ("Record a phrase" and its Russian twin).
    private static let buttonTextWidth: CGFloat = 112
    private var state: VoicePreview.State { fixtureState ?? preview.state }
    @AppStorage(SettingsKeys.voiceRecognitionMode) private var modeRaw: String = VoiceRecognitionMode.default.rawValue
    @AppStorage(SettingsKeys.textPolishLevel) private var polishLevelRaw: String = TextPolishLevel.default.rawValue

    private var isLiveMode: Bool {
        (VoiceRecognitionMode(rawValue: modeRaw) ?? .default).isLive
    }

    /// Cost note — per mode AND per processing. Since the try-out processes text like dictation,
    /// "the check stays offline" became false for the local model with processing on: the text
    /// goes to the processing key's provider. And in the cloud the processing is a second request.
    private var costHint: String {
        let local = VoiceRecognitionMode(rawValue: modeRaw) == .onDevice
        // "Processing on, no processing key" is said BEFORE the recording: otherwise the person
        // learns it only from the raw result — after a recording that, in the cloud, is paid.
        // Once a raw result carries its own reason, the cost line is the plain one: the same cause
        // stood grey above the result and yellow inside it.
        let wantsPolish = (TextPolishLevel(rawValue: polishLevelRaw) ?? .default).requiresLLM
            && (polishHasKey || resultNote == nil)
        switch (local, wantsPolish, polishHasKey) {
        case (true, false, _):      return "module.tryOut.voice.hint.local".loc
        case (true, true, true):    return "module.tryOut.voice.hint.localPolish".loc
        case (true, true, false):   return "module.tryOut.voice.hint.localNoPolishKey".loc
        case (false, false, _):     return "module.tryOut.voice.hint.cloud".loc
        case (false, true, true):   return "module.tryOut.voice.hint.cloudPolish".loc
        case (false, true, false):  return "module.tryOut.voice.hint.cloudNoPolishKey".loc
        }
    }

    var body: some View {
        // What the try-out does and costs comes ABOVE the button, the answer right UNDER it.
        // The lines used to stand between the button and the result: the eye went button → two or
        // three lines of fine print → the text it was waiting for, and the cost was read only after
        // the paid recording.
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(text: "module.tryOut".loc)
            explanation
            HStack(spacing: Theme.Space.m) {
                // One width for every step: the title goes "Record a phrase" → "Stop" → "Recognising…"
                // → "Tidying up…", and a button that shrank to "Stop" was no longer under the cursor
                // for the second click.
                Button { press() } label: {
                    Text(buttonTitle).frame(minWidth: Self.buttonTextWidth)
                }
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .disabled(!downloadsModel && (!isReady || state == .transcribing || state == .polishing))
                    .accessibilityIdentifier("keyly.voice.tryOut")
                if state == .recording {
                    // A sign that the microphone was really acquired. Without it "pressed and silence"
                    // is indistinguishable from "the button didn't work".
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Theme.Colors.danger)
                            .frame(width: 7, height: 7)
                        Text("module.tryOut.voice.recording.hint".loc)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.fgMuted)
                    }
                }
                Spacer(minLength: 0)
            }
            resultBlock
        }
    }

    /// The lines above the button: why it can't run yet, or what it shows and what it costs — one
    /// paragraph, not a stack of separate lines; in "Type while speaking" also what it can't check.
    @ViewBuilder
    private var explanation: some View {
        if !isReady, !notReadyReason.isEmpty {
            caption(notReadyReason)
        } else {
            // Cost note — PER MODE. An unconditional "costs nothing" was true only on the
            // on-device model: in cloud modes the try-out sends the recording to the provider
            // and costs as much as a normal dictation. Exactly the person who installed Keyly to
            // save money would press it again and again while tuning the microphone.
            caption("module.tryOut.voice.hint".loc + " " + costHint)
        }
        // A tool must announce its OWN inapplicability. The try-out records and transcribes
        // in one go — through the system microphone and the FILE model — while live typing
        // streams with its own model from the selected microphone. The line names what the check
        // goes through, so a "works in the try-out, not in real use" (or the reverse) has a
        // visible reason.
        if isLiveMode {
            caption("module.tryOut.voice.liveNote".loc(TranscriptionModelCatalog.selectedOpenAI))
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typography.caption)
            .foregroundStyle(Theme.Colors.fgMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The reason a shown result is raw, if there is one.
    private var resultNote: String? {
        if case .done(_, let note) = state { return note }
        return nil
    }

    /// The button downloads the model now (see `onDownloadModel`). Never mid-recording: a ready
    /// try-out has no download to offer.
    private var downloadsModel: Bool { !isReady && onDownloadModel != nil }

    private func press() {
        guard fixtureState == nil else { return }
        if downloadsModel {
            onDownloadModel?()
        } else {
            preview.toggle()
        }
    }

    private var buttonTitle: String {
        if downloadsModel { return "voice.model.downloadModel".loc }
        switch state {
        case .recording:    return "module.tryOut.voice.recording".loc
        case .transcribing: return "module.tryOut.voice.transcribing".loc
        case .polishing:    return "module.tryOut.voice.polishing".loc
        default:            return "module.tryOut.voice.idle".loc
        }
    }

    @ViewBuilder
    private var resultBlock: some View {
        switch state {
        case .done(let text, let note):
            resultText(text, tint: Theme.Colors.fg, note: note)
        case .failed(let message):
            // A failure uses the same block as success: it is also an ANSWER of the try-out, and
            // hiding it in a toast would force the user to catch the message with their eyes.
            resultText(message, tint: Theme.Colors.warning)
        default:
            EmptyView()
        }
    }

    /// The reason the text is raw sits INSIDE the result block, under the text: it describes
    /// this very text, and a line outside the block would read as a note about the whole section.
    private func resultText(_ text: String, tint: Color, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(text)
                .font(Theme.Typography.body)
                .foregroundStyle(tint)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if let note {
                Text(note)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .fill(Theme.Colors.surfaceHover)
        )
    }
}
