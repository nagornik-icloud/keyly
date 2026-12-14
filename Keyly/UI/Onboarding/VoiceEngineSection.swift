import SwiftUI

/// Step 1 of the "Voice" screen — where speech is recognised.
///
/// One choice of three instead of the old pair "engine segment + live typing toggle". Those two
/// controls described one axis but looked independent: picking "Local" while leaving live
/// typing on, the user got the cloud — and could not tell, because both controls showed
/// exactly what they had set.
///
/// Three cards in a row under two captions — "on this Mac" first (where the model is
/// downloaded), then "in the cloud". The local model's own matters — progress, "Stop"/"Retry", the
/// ready model's size, Finder and delete, why the download failed — sit in one full-width strip
/// under the cards: a card a third of the window wide has no room for a progress bar.
///
/// Screen rules:
/// - a cloud card that CANNOT WORK in the current configuration is shown with a reason and
///   disabled;
/// - when the SELECTED method stops working, `VoiceModeReconciler` moves to a working one, and the
///   card it moved to says why — never silently. It used to stay selected as a grey circle, and the
///   next hotkey press ended in a refusal;
/// - "Local model" without the model is a normal, selectable card: picking it starts the download,
///   and it is never left for the cloud by itself — that would send speech out without consent
///   (local was chosen, so speech stays local).
struct VoiceRecognitionSection: View {

    @AppStorage(SettingsKeys.voiceRecognitionMode) private var modeRaw: String = VoiceRecognitionMode.default.rawValue
    @StateObject private var local = LocalTranscriber.shared
    /// The last automatic switch of the method — explained in the card it switched to.
    @StateObject private var reconciler = VoiceModeReconciler.shared

    /// Provider of the selected recognition key — live typing availability depends on it. Not the
    /// recognition model: live typing streams with its own (`RecognitionModelPlan`).
    let provider: APIProvider?
    let hasKey: Bool
    /// Why the cloud cards are unavailable without a recognition key. It differs when the user
    /// has only Claude keys: they HAVE a key, it just can't recognise speech.
    var noKeyReason: String = "voice.mode.needsTranscribingKey".loc
    /// The one-click way out shown under that reason: "Add key" when no key can recognise speech,
    /// "Use «name»" when one can but none is chosen (the chosen one was deleted). `nil` — no way
    /// out to offer.
    ///
    /// The reason used to say "it's added in the Recognition key and model block" — and in the
    /// default "Local model" that block is dimmed as "not needed" and adds nothing: the cloud
    /// couldn't be picked without a key, and the key couldn't be added before the cloud was
    /// picked.
    var keyAction: KeylyOptionAction? = nil

    /// Frozen inputs for the QA catalog: it shows states this Mac is not in (a switch that has
    /// happened, a model that isn't there) without touching the settings or the model folder.
    /// With a fixture the block is a picture: choosing does nothing.
    struct Fixture {
        var mode: VoiceRecognitionMode
        var modelState: LocalTranscriber.State = .notLoaded
        var modelOnDisk = false
        var note: VoiceModeSwitchNote? = nil
    }
    var fixture: Fixture? = nil

    private var mode: VoiceRecognitionMode {
        fixture?.mode ?? VoiceRecognitionMode(rawValue: modeRaw) ?? .default
    }
    private var modelState: LocalTranscriber.State { fixture?.modelState ?? local.state }
    private var modelOnDisk: Bool { fixture?.modelOnDisk ?? LocalTranscriber.isDownloadedOnDisk }
    private var switchNote: VoiceModeSwitchNote? { fixture.map(\.note) ?? reconciler.note }

    /// A choice by hand — the person's own, not a switch: the reconciler remembers it as the method
    /// to come back to and drops the switch note.
    private func choose(_ value: VoiceRecognitionMode) {
        guard fixture == nil else { return }
        VoiceModeReconciler.shared.userChose(value)
        // Picking "Local model" without the model IS the request to download it: a second click on
        // "Download" would only make the person repeat what they just said. With the files on disk
        // this does nothing.
        if value == .onDevice { local.startDownload(.person) }
    }

    private func downloadModel() {
        guard fixture == nil else { return }
        local.startDownload(.person)
    }

    private func stopDownload() {
        guard fixture == nil else { return }
        local.cancelDownload()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            // A Grid, not nested stacks: the "in the cloud" caption spans two cards while all three
            // cards stay one width, and a grid row is as tall as its tallest card — the three bottoms
            // line up whatever the text in each.
            Grid(alignment: .topLeading, horizontalSpacing: Theme.Space.s, verticalSpacing: Theme.Space.s) {
                GridRow {
                    VoiceGroupLabel(text: "voice.mode.group.local".loc)
                    VoiceGroupLabel(text: "voice.mode.group.cloud".loc)
                        .gridCellColumns(2)
                }
                GridRow {
                    card(localOption, rowLink: rowLinkTitle)
                    ForEach(cloudOptions) { card($0, rowLink: rowLinkTitle) }
                }
            }
            if VoiceScreenRules.showsModelStrip(mode: mode, state: modelState, filesOnDisk: modelOnDisk) {
                modelStrip
            }
        }
        // A switch made while this block is on screen is already told by its line — the toast
        // is only for switches the person didn't see.
        .onAppear { if fixture == nil { VoiceModeReconciler.shared.voiceScreenAppeared() } }
        .onDisappear { if fixture == nil { VoiceModeReconciler.shared.voiceScreenDisappeared() } }
    }

    // MARK: - Cards

    /// The local card. Its caption is about RECOGNITION only — the step is "where to recognise". That
    /// processing still goes to the cloud is said once, under the processing levels (it used to
    /// be said here, under the levels and in their reason — three times on one screen).
    private var localOption: KeylyOption<VoiceRecognitionMode> {
        KeylyOption(value: .onDevice,
                    title: "voice.mode.onDevice".loc,
                    subtitle: "voice.mode.onDevice.hint".loc,
                    note: switchNote(for: .onDevice),
                    noteIsQuiet: true)
    }

    private var cloudOptions: [KeylyOption<VoiceRecognitionMode>] {
        [
            // One "Add key", under the first cloud card: the live card says it needs OpenAI, and a
            // second identical link next to it would read as two different steps.
            KeylyOption(value: .cloudBatch,
                        title: "voice.mode.cloudBatch".loc,
                        subtitle: "voice.mode.cloudBatch.hint".loc,
                        disabledReason: hasKey ? nil : noKeyReason,
                        note: switchNote(for: .cloudBatch),
                        noteIsQuiet: true,
                        reasonAction: keyAction),
            KeylyOption(value: .cloudLive,
                        title: "voice.mode.cloudLive".loc,
                        subtitle: "voice.mode.cloudLive.hint".loc,
                        disabledReason: liveDisabledReason,
                        note: switchNote(for: .cloudLive),
                        noteIsQuiet: true),
        ]
    }

    /// The switch note belongs to the card it switched to. A card that can't be used shows its own
    /// reason instead (`disabledReason` wins): "back to live typing, it works again" must not sit
    /// above "only works with an OpenAI key" once the key is gone.
    // The switch note is news, not a task: dictation already works by the new method, so it is
    // quiet (yellow only for what needs doing now).
    private func switchNote(for value: VoiceRecognitionMode) -> String? {
        guard let switchNote, switchNote.to == value else { return nil }
        return switchNote.rowMessage
    }

    /// Why live typing is unavailable. Without a key it names the one provider that types live,
    /// rather than repeating the reason of the card next to it word for word: two identical lines
    /// side by side read as one line printed twice.
    private var liveDisabledReason: String? {
        if !hasKey || provider != .openai { return "voice.mode.cloudLive.needsOpenAI".loc }
        return nil
    }

    /// The way-out link stands under the reason only on a card that can't be picked.
    private func showsLink(_ option: KeylyOption<VoiceRecognitionMode>) -> Bool {
        option.disabledReason != nil && option.reasonAction != nil
    }

    /// The link a card of the row shows, if any — every card keeps a line of its height at the foot.
    private var rowLinkTitle: String? {
        ([localOption] + cloudOptions).first(where: showsLink)?.reasonAction?.title
    }

    /// One method as a card: the `KeylyOptionGroup` grammar (marker, fill and edge of the selected
    /// option, the reason under the text, the way out as a link) laid out so three stand in a row.
    ///
    /// `rowLink` — the title of the link some card of the row shows. A card without one keeps an
    /// empty line of that height under its reason: the reasons sit at the foot of the button part,
    /// and without the line a reason stood a link's height lower than the reason beside it, level
    /// with the neighbour's "Add key".
    private func card(_ option: KeylyOption<VoiceRecognitionMode>, rowLink: String?) -> some View {
        let isOn = option.value == mode
        let disabled = option.disabledReason != nil
        // Only an UNselected card dims: the selected one answers "what is on" even when it can't
        // work right now — a selected-but-grey card read as "nothing is chosen".
        let dimmed = disabled && !isOn
        let reason = option.disabledReason ?? option.note
        // Yellow only on the SELECTED card, and only for what blocks it (one yellow per
        // block). Elsewhere it is information, and yellow there drew the eye from what is on.
        let quiet = !isOn || (option.disabledReason == nil && option.noteIsQuiet)
        let hasLink = showsLink(option)
        let footLine = hasLink || rowLink != nil
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                guard !disabled else { return }
                choose(option.value)
            } label: {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    HStack(alignment: .top, spacing: Theme.Space.s) {
                        marker(isOn: isOn, dimmed: dimmed)
                            .padding(.top, 2)
                        Text(option.title)
                            .font(Theme.Typography.bodyEmphasis)
                            .foregroundStyle(dimmed ? Theme.Colors.fgDim : Theme.Colors.fg)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(option.subtitle)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.fgMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    // The reason sits at the card's FOOT, level across the row: the three cards are one
                    // height, and a reason glued under a short caption floated at a different height
                    // in each card.
                    Spacer(minLength: 0)
                    if let reason {
                        Text(reason)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(quiet ? Theme.Colors.fgMuted : Theme.Colors.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, Theme.Space.m)
                .padding(.top, Theme.Space.m)
                .padding(.bottom, footLine ? Theme.Space.xs : Theme.Space.m)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.keylyPlain)
            // Not `.disabled(disabled)`: on macOS it greys the WHOLE label, so the selected card
            // looked switched off. The action's guard already blocks picking it.
            .disabled(dimmed)
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .accessibilityIdentifier("keyly.voice.mode.\(option.value.rawValue)")
            // The link is OUTSIDE the card button: inside, it would inherit the dimmed card's
            // `.disabled` exactly when it is the only thing that makes the card available. `.plain`,
            // not `.borderless`: the QA catalog's ImageRenderer draws it instead of a placeholder.
            if hasLink, let action = option.reasonAction {
                Button(action.title, action: action.perform)
                    .buttonStyle(.keylyPlain)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.accent)
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.bottom, Theme.Space.m)
                    .accessibilityIdentifier("keyly.voice.mode.\(option.value.rawValue).action")
            } else if let rowLink {
                Text(rowLink)
                    .font(Theme.Typography.caption)
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.bottom, Theme.Space.m)
                    .hidden()
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(isOn ? Theme.Colors.surfaceHover : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                        .stroke(isOn ? Theme.Colors.borderStrong : Theme.Colors.border, lineWidth: 1)
                )
        )
    }

    /// The selection circle — the same as in `KeylyOptionGroup`, so a card reads as an option.
    private func marker(isOn: Bool, dimmed: Bool) -> some View {
        ZStack {
            Circle()
                .stroke(dimmed ? Theme.Colors.border
                               : (isOn ? Theme.Colors.accent : Theme.Colors.borderStrong),
                        lineWidth: 1)
                .frame(width: 14, height: 14)
            if isOn {
                Circle()
                    .fill(Theme.Colors.accent)
                    .frame(width: 7, height: 7)
            }
        }
    }

    // MARK: - Local model strip

    @State private var showDeleteConfirm = false

    /// Download starts on a request: "Download", picking the card, "Retry", or a dictation press
    /// — it never blocks the hotkey: the press answers at once and only
    /// starts it (`LocalTranscriber.startDownload`) — it once waited for it and hung voice for
    /// minutes with nothing on screen.
    ///
    /// "Download", "Stop" and "Retry" are ONE place — the strip's top right, on the first line's
    /// baseline. It used to sit centred on the row and jumped 7pt with a reason of one line or two;
    /// before that "Retry" lived lower, and "downloading → failed" moved the button 78pt
    /// under the pointer that had just pressed "Stop".
    private var modelStrip: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            modelStatus
            if let action = modelAction {
                Button(action.title, action: action.perform)
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .accessibilityIdentifier(action.id)
            }
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            // `surfaceHover`, not `surface`: the strip sits INSIDE a card filled with exactly the
            // same `surface`, and it would have no edge.
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.Colors.surfaceHover)
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .stroke(Theme.Colors.border, lineWidth: 1))
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyly.voice.model")
        .confirmationDialog("voice.model.delete.title".loc,
                            isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            // "Cancel" first — Enter cancels instead of wiping almost a gigabyte.
            Button("common.cancel".loc, role: .cancel) { }
            Button("common.delete".loc, role: .destructive) {
                try? FileManager.default.removeItem(at: LocalTranscriber.modelDirectory)
                LocalTranscriber.shared.forgetDownloadedModel()
                Log.info(.voice, "Файлы локальной модели удалены человеком")
            }
        } message: {
            Text("voice.model.delete.body".loc)
        }
    }

    /// The strip's one button, by state. `nil` for a ready model: it has Finder and delete inline.
    private var modelAction: (title: String, id: String, perform: () -> Void)? {
        switch modelState {
        case .notLoaded where modelOnDisk, .ready:
            return nil
        case .notLoaded:
            return ("voice.model.download".loc, "keyly.voice.model.download", { downloadModel() })
        // Half a gigabyte starts by itself now (a press, picking the card) — on a phone connection
        // there must be a way to stop it.
        case .downloading:
            return ("voice.model.stop".loc, "keyly.voice.model.stop", { stopDownload() })
        case .failed:
            return ("voice.model.retry".loc, "keyly.voice.model.retry", { downloadModel() })
        }
    }

    @ViewBuilder
    private var modelStatus: some View {
        switch modelState {
        // Files are on disk, the model is not loaded into memory yet — for the user that is
        // "ready": loading happens by itself on the first dictation. Without this branch the app
        // offered to download what was already downloaded after every launch.
        case .notLoaded where modelOnDisk, .ready:
            readyRow
        case .notLoaded:
            // Shown only while "Local model" is selected (`VoiceScreenRules.showsModelStrip`), so
            // this is the one thing the selected method needs now — the block's one yellow line. It
            // also says that the first dictation starts the download, so half a gigabyte starting
            // on a press is not a surprise.
            Text("voice.mode.onDevice.needsModel.selected".loc)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.warning)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .downloading(let progress):
            // A progress bar, not just "downloading": half a gigabyte is downloaded, and without
            // the remainder the wait is indistinguishable from a hang.
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("voice.model.downloading".loc)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.fgMuted)
                    Spacer(minLength: Theme.Space.m)
                    Text("\(Int(progress * 100)) %")
                        .font(Theme.Typography.mono(11))
                        .foregroundStyle(Theme.Colors.fgDim)
                        .monospacedDigit()
                }
                KeylyProgressBar(value: progress)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .failed(let failure):
            // The technical error text is NOT shown — only what tells the person what to do:
            // "the download needs X free, Y is free" instead of a bare "couldn't download".
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Colors.warning)
                Text(LocalModelWording.status(for: failure).text)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// "Model ready" plus HOW MUCH space it takes — measured on disk. A constant in the caption
    /// has already drifted from reality twice, and the user can check it in ten seconds in Finder.
    ///
    /// With a cloud method on, the files are not used: "on disk", and what they are for — someone who
    /// moved to the cloud is the one who wants the half gigabyte back, so the row stays live.
    private var readyText: String {
        let size = LocalTranscriber.downloadedBytes().map { DiskSpace.format($0, locale: LanguageManager.shared.locale) }
        if mode != .onDevice {
            return size.map { "voice.model.onDisk.size".loc($0) } ?? "voice.model.onDisk".loc
        }
        return size.map { "voice.model.ready.size".loc($0) } ?? "voice.model.ready".loc
    }

    /// Ready model: checkmark, size, Finder and delete. One look for two states — "loaded in
    /// memory" and "on disk": for the user they are the same. Unused (a cloud method), the mark is
    /// quiet: nothing is wrong, the files just wait.
    private var readyRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: mode == .onDevice ? "checkmark.circle.fill" : "internaldrive")
                .font(.system(size: 11))
                .foregroundStyle(mode == .onDevice ? Theme.Colors.success : Theme.Colors.fgDim)
            Text(readyText)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.fgMuted)
            Spacer(minLength: 0)
            // Two actions, set apart by a gap and a dot: 6pt apart they read as one line of text,
            // with "Delete" glued to the frequent "Show in Finder".
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                // Path to the model files: without it the user can neither verify what was
                // downloaded nor clean up half a gigabyte if they decide to drop it.
                Button("voice.model.revealInFinder".loc) {
                    NSWorkspace.shared.activateFileViewerSelecting([LocalTranscriber.modelFolderForFinder])
                }
                .buttonStyle(.keylyPlain)
                .foregroundStyle(Theme.Colors.accent)
                .help(LocalTranscriber.modelFolderForFinder.path)
                .accessibilityIdentifier("keyly.voice.model.reveal")
                Text("·")
                    .foregroundStyle(Theme.Colors.fgDim)
                    .accessibilityHidden(true)
                // Delete lives HERE, not in Settings: it is part of managing the local engine,
                // and nobody would look for it in another section.
                Button("voice.model.delete".loc) { showDeleteConfirm = true }
                    .buttonStyle(.keylyPlain)
                    .foregroundStyle(Theme.Colors.fgDim)
                    .accessibilityIdentifier("keyly.voice.model.delete")
            }
            .font(Theme.Typography.caption)
        }
    }
}

/// A caption INSIDE a step — quieter than the step's own name. The same `SectionLabel` on both
/// levels made equal headers in a row and did not show that "on this Mac" sits inside "where to
/// recognise", or a key row inside "keys". Quieter on every axis: smaller, regular weight, the
/// dim colour.
struct VoiceGroupLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(Theme.Typography.mono(10, .regular))
            .tracking(0.8)
            .foregroundStyle(Theme.Colors.fgDim)
    }
}

/// "Mono" progress bar. The system `ProgressView` brings its own accent and height, and
/// also does not render in QA snapshots — a deterministic frame matters more than one line of code.
struct KeylyProgressBar: View {
    /// 0…1.
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                // `borderStrong`, not `surfaceHover`: the bar sits in an inset filled with exactly
                // `surfaceHover`, and the track vanished (1.00:1) — a white stub with no scale.
                Capsule().fill(Theme.Colors.borderStrong)
                Capsule().fill(Theme.Colors.accent)
                    .frame(width: max(2, geo.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: 4)
        .animation(.easeOut(duration: 0.2), value: value)
    }
}
