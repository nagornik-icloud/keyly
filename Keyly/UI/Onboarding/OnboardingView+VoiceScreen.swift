import SwiftUI
import AppKit

/// The "Voice" screen: everything the module card shows under its header — the hotkey, three
/// numbered steps (where to recognise, processing, keys), the try-out and the rare settings — and
/// the readiness the try-out and the rest of the window read.
///
/// Its own file so the screen can be rebuilt without touching the other module screens
/// (`OnboardingView+Modules` only calls `voiceHotKeySection`). Step 1 is `VoiceRecognitionSection`,
/// step 2 `TextPolishSection`, the two key rows of step 3 live in `OnboardingView+VoiceKeyRows`.
extension OnboardingView {
    func voiceToggle(_ title: String, _ desc: String?, _ binding: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            // Label on the left, switch pinned to the right edge (Spacer) — one toggle column as
            // in Settings/Custom; the built-in Toggle label pushed the switch to the end of the text (jagged).
            HStack {
                Text(title)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fg)
                Spacer(minLength: Theme.Space.m)
                Toggle("", isOn: binding)
                    .toggleStyle(KeylyToggleStyle())
                    .labelsHidden()
                    .accessibilityLabel(title)
            }
            if let desc {
                Text(desc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The screen in THREE NUMBERED STEPS, top to bottom: 1 where to
    /// recognise · 2 processing · 3 keys; the try-out under them, the rare settings collapsed last.
    /// The order is the order of dependence: the method decides which key rows apply, the level
    /// decides whether the processing row does — a dependent setting never comes before what it
    /// depends on (the key used to be on top, chosen dutifully and then not used by the method
    /// picked one row below).
    var voiceHotKeySection: some View {
        // Read through `@AppStorage`, not straight from UserDefaults: the rows below that depend on
        // the method (microphone, clipboard, language, keys) must redraw when it is changed.
        let mode = VoiceRecognitionMode.resolved(stored: voiceRecognitionModeRaw)
        let routeNote = processingRouteNote(mode: mode)
        // The window doesn't watch the processing level; the reader redraws steps 2 and 3 on a click
        // on a level (the processing row dims on "As spoken", the cloud line comes and goes).
        return VoicePolishLevelReader { level in
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                // Combo FIRST — as on all other module screens. While it sat after the
                // recognition blocks, its position also FLOATED with the mode — even though the
                // hotkey does not depend on the mode at all.
                hotkeyRow(label: "hotkey.label".loc, fieldID: HotKeyFieldID.voice,
                          settingsKey: SettingsKeys.voiceHotKey, keyCombo: hotKeyBinding(
                    fieldID: HotKeyFieldID.voice,
                    get: { customHotKeyVoice },
                    module: .voiceToText,
                    assign: { combo in
                        customHotKeyVoiceData = combo.flatMap { try? JSONEncoder().encode($0) }
                        NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
                    }
                ))
                Divider().overlay(Theme.Colors.border)

                voiceStep(1, "voice.step.where".loc) {
                    voiceRecognitionBlock
                }
                Divider().overlay(Theme.Colors.border)

                voiceStep(2, "voice.step.processing".loc) {
                    // hasKey is passed EXPLICITLY. Without it the default `true` kicked in, and the
                    // upper levels looked available without a key — while at runtime `TextPolisher`
                    // quietly logged "level requires a key, none present" and returned raw text.
                    TextPolishSection(
                        // The PROCESSING key decides whether the upper levels work — it may differ
                        // from the recognition key (a Claude key processes, but can't recognise).
                        hasKey: processingHasKey,
                        needsKeyReason: mode == .onDevice ? "polish.needsKey.local".loc
                                                          : "polish.needsKey".loc,
                        // The cloud line used to reach ONLY users without a key: it served as the
                        // reason a level was unavailable and disappeared once a key was added — so
                        // exactly the people whose text really goes to the cloud were told nothing
                        // ("are any requests made to OpenAI? why is that not written anywhere?").
                        footnote: polishFootnote(for: mode, hasRouteNote: routeNote != nil))
                }
                Divider().overlay(Theme.Colors.border)

                // Both key rows TOGETHER, in one step: the recognition row used to hang under the
                // methods and the processing row inside "Text processing", and the screen offered
                // "key and model" twice in two places. Two rows, not one: processing has a key and
                // model of its own — one shared row would put a Claude processing key
                // out of reach. Each row stays in place and dims with its reason when the method or
                // the level doesn't use it (`VoiceScreenRules`).
                voiceStep(3, "voice.step.keys".loc) {
                    VStack(alignment: .leading, spacing: Theme.Space.l) {
                        recognitionKeyRow(mode: mode)
                        processingKeyRow(mode: mode, level: level)
                    }
                    // Where processing goes when it isn't the recognition provider — under the row
                    // that sets it, and only while processing runs.
                    if level.requiresLLM, let routeNote {
                        Text(routeNote)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.fgMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                // A key problem is fixed HERE, and the capture's "keys" frame scrolls here too.
                .id(Self.voiceKeysAnchor)
                Divider().overlay(Theme.Colors.border)

                // The try-out comes BEFORE the collapsed rare settings, not after. Initially
                // it landed at the end of the card — below the window fold, under a section
                // people open once in a lifetime. The try-out is needed right after setup,
                // otherwise exactly the person it exists for (just set up, wants to confirm) won't find it.
                VoiceTryOutSection(isReady: voiceTryOutReady, notReadyReason: voiceTryOutReason,
                                   polishHasKey: processingHasKey,
                                   onDownloadModel: voiceTryOutDownloadsModel
                                       ? { _ = LocalTranscriber.shared.startDownload(.person) } : nil)
                Divider().overlay(Theme.Colors.border)

                voiceAdvancedSection(mode: mode)
            }
        }
    }

    /// One numbered step: the number in a circle and the step's name, then its content. Read by
    /// VoiceOver as one heading ("1, Where to recognise"), not as a lone digit and a caption.
    private func voiceStep<Content: View>(_ number: Int, _ title: String,
                                          @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.s) {
                KeylyStepNumber(number: number)
                SectionLabel(text: title)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("keyly.voice.step\(number)")
            content()
        }
    }

    /// Rare settings, collapsed: microphone, indicator, language, what happens after dictation. The
    /// screen grew with every change and started cutting off mid-word in the default window: the app
    /// has no scroll bars, and a clipped caption reads as a broken screen, not as "scroll down".
    /// What stays on top is what people touch — method, processing, keys, hotkey; these are set once.
    private func voiceAdvancedSection(mode: VoiceRecognitionMode) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            // NOT `DisclosureGroup`: only its ~10pt system triangle is clickable, not the
            // whole row with the caption. People click the words "Microphone, overlay,
            // language" and get nothing; and the triangle sits right against the text. Same
            // custom disclosure header as in "Settings → Advanced" — one pattern for the
            // app, not two.
            keylyDisclosureHeader(title: "voice.advanced".loc, isExpanded: $showVoiceAdvanced,
                                  summary: voiceAdvancedSummary(mode: mode))
                .accessibilityIdentifier("keyly.voice.advanced")

            if showVoiceAdvanced {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    VoiceInputDeviceSection(isSelectable: mode == .cloudLive)
                    Divider().overlay(Theme.Colors.border)
                    voiceIndicatorBlock
                    Divider().overlay(Theme.Colors.border)
                    // Live typing types the text into the field — nothing is pasted, so there is no
                    // clipboard result to keep; the clipboard gets the dictation only when the cursor
                    // leaves the field, and then regardless of this switch.
                    voiceAfterDictationBlock
                        .keylyInapplicable(when: mode == .cloudLive,
                                           reason: "voice.keepInClipboard.notLive".loc)
                    Divider().overlay(Theme.Colors.border)
                    // Dictation language does NOT apply to the on-device model: Parakeet
                    // detects the language itself and has no language parameter at all.
                    voiceLanguageBlock
                        .keylyInapplicable(when: mode == .onDevice,
                                           reason: "voice.language.localAuto".loc)
                }
                .padding(.top, Theme.Space.m)
            }
        }
    }

    /// What the collapsed section holds now, in the words its own controls use: the microphone that
    /// records, where the indicator stands, the dictation language. The language is left out for
    /// the local model — it detects the language itself and ignores the setting.
    private func voiceAdvancedSummary(mode: VoiceRecognitionMode) -> String {
        // Only live typing records from a chosen input; the other methods take the system one.
        let chosen = mode == .cloudLive
            ? UserDefaults.standard.string(forKey: SettingsKeys.voiceInputDeviceUID).flatMap { $0.isEmpty ? nil : $0 }
            : nil
        let microphone = chosen.map { AudioInputDevices.device(uid: $0)?.name ?? "voice.input.missing".loc }
            ?? AudioInputDevices.systemDefaultName()
            ?? "voice.input.system".loc
        let indicator = (VoiceIndicatorPlacement(rawValue: voiceIndicatorPlacement) ?? .default).titleKey.loc
        let language: String? = mode == .onDevice ? nil : {
            switch VoiceLanguage(rawValue: voiceLanguage) ?? .default {
            case .auto: return "voice.language.auto".loc
            case .ru:   return "voice.language.ru".loc
            case .en:   return "voice.language.en".loc
            }
        }()
        return [microphone, indicator, language].compactMap { $0 }.joined(separator: " · ")
    }

    /// What to say under the processing block. Each mode has its own line, but "a separate
    /// AI request using the selected key" is in every one: processing costs money in all three,
    /// and that is exactly what users could not find out anywhere. `TextPolishSection` shows it
    /// only on levels that make a request — on "As spoken" it would describe work that does not happen.
    private func polishFootnote(for mode: VoiceRecognitionMode, hasRouteNote: Bool) -> String? {
        switch mode {
        // On-device is the only mode where going to the cloud contradicts expectations,
        // so here the line says so directly.
        case .onDevice:   return "polish.cloudAlways".loc
        // "While speaking" additionally warns that already-shown text will be rewritten.
        case .cloudLive:  return hasRouteNote ? "polish.afterStop.rewriteOnly".loc : "polish.afterStop".loc
        // The route note ("processing goes to X, separately from the recognition") already says
        // it is a separate request — two lines saying it twice read as two different charges.
        case .cloudBatch: return hasRouteNote ? nil : "polish.extraRequest".loc
        }
    }

    /// The recognition method is aware of the selected key: whether live typing is available
    /// depends on provider and model. This dependency used to be invisible — a saved
    /// `whisper-1` silently switched the app into another mode.
    private var voiceRecognitionBlock: some View {
        let store = APIKeyStore.shared
        let selection = store.currentSelection(for: .voiceToText)
        return VoiceRecognitionSection(
            // No recognition model is passed: the stored one is the FILE model, and live typing
            // streams with its own (`RecognitionModelPlan`). This comment used to call the stored
            // model "the one dictation streams with" — and on that belief a stored `whisper-1`
            // disabled live typing it never took part in.
            provider: selection.provider,
            hasKey: store.entry(for: selection) != nil,
            noKeyReason: recognitionKeyReason(noKeys: "voice.mode.needsTranscribingKey".loc),
            // The sheet opens on OpenAI and offers only providers that recognise speech; the saved
            // key becomes the recognition key by itself (`APIKeySelectionRules.targetsForNewKey`),
            // so the cloud rows become available right after "Save".
            keyAction: recognitionKeyAction(store: store, hasSelectedKey: store.entry(for: selection) != nil)
        )
    }

    /// The way out under the cloud options when they can't be picked. The recognition key block
    /// is dimmed in "Local model", so a reason that points there is a dead end — the way out sits
    /// under the reason itself: add a key, or take the recognising key that already exists but
    /// isn't chosen (the chosen one was deleted).
    private func recognitionKeyAction(store: APIKeyStore, hasSelectedKey: Bool) -> KeylyOptionAction? {
        // Keys still being read: "Add key" would be offered to someone whose key is about to load.
        if hasSelectedKey || store.keysLoading { return nil }
        guard let key = store.keys.first(where: { $0.provider.canTranscribe }) else {
            return KeylyOptionAction(title: "keys.picker.add".loc) {
                openAddKeySheet(provider: .openai, context: .voiceToText)
            }
        }
        return KeylyOptionAction(title: "voice.mode.useKey".loc(key.name)) {
            store.select(context: .voiceToText,
                         selection: APIKeySelection(provider: key.provider, keyId: key.id, model: nil))
        }
    }

    private var voiceIndicatorBlock: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionLabel(text: "voice.indicator".loc)
            KeylyOptionGroup(
                selection: Binding(
                    get: { VoiceIndicatorPlacement(rawValue: voiceIndicatorPlacement) ?? .default },
                    set: { voiceIndicatorPlacement = $0.rawValue }
                ),
                options: [
                    KeylyOption(value: .topCenter,
                                title: VoiceIndicatorPlacement.topCenter.titleKey.loc,
                                subtitle: "voice.indicator.topCenter.hint".loc),
                    KeylyOption(value: .bottomCenter,
                                title: VoiceIndicatorPlacement.bottomCenter.titleKey.loc,
                                subtitle: "voice.indicator.bottomCenter.hint".loc),
                    KeylyOption(value: .topTrailing,
                                title: VoiceIndicatorPlacement.topTrailing.titleKey.loc,
                                subtitle: "voice.indicator.topTrailing.hint".loc),
                ]
            )
            voiceToggle("voice.indicator.timer".loc, nil, $voiceIndicatorShowTimer)
        }
    }

    /// What happens to the text once it is pasted — its own group, not a plate setting.
    private var voiceAfterDictationBlock: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionLabel(text: "voice.afterDictation".loc)
            voiceToggle("voice.keepInClipboard".loc, "voice.keepInClipboard.hint".loc, $voiceKeepInClipboard)
        }
    }

    private var voiceLanguageBlock: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionLabel(text: "voice.language".loc)
            KeylySegmented(
                selection: Binding(
                    get: { VoiceLanguage(rawValue: voiceLanguage) ?? .default },
                    set: { voiceLanguage = $0.rawValue }
                ),
                options: [
                    (.auto, "voice.language.auto".loc),
                    (.ru, "voice.language.ru".loc),
                    (.en, "voice.language.en".loc),
                ]
            )
        }
    }

    // MARK: - Readiness

    /// On-device mode is selected but the model is missing. Voice needs no key in this mode, so
    /// the key check in `moduleWarningText` does not cover it — a separate branch is required.
    var voiceNeedsLocalModel: Bool {
        let mode = VoiceRecognitionMode.resolved(stored: UserDefaults.standard.string(forKey: SettingsKeys.voiceRecognitionMode))
        return mode == .onDevice && !localModelUsable
    }

    /// `LocalTranscriber.isUsable`, read through the window's own copy of the state so the window
    /// redraws when the model arrives or goes (`localModelState`).
    var localModelUsable: Bool {
        localModelState.isReady || localModelOnDisk
    }

    /// The try-out's button downloads the model instead of standing grey with "download it in the
    /// block above": the same request as "Download" and as a dictation press. Only while
    /// nothing is on disk and nothing runs; during a download and after a failure the button is the
    /// usual one and the reason says what is going on.
    var voiceTryOutDownloadsModel: Bool {
        guard !voiceUsesCloud, case .notLoaded = localModelState else { return false }
        return !localModelOnDisk
    }

    /// The try-out needs exactly what real dictation needs: the model in on-device mode, a key
    /// in cloud modes. A button on a non-ready module would deceive twice: it would make a
    /// doomed attempt and blame the failure on the microphone.
    var voiceTryOutReady: Bool {
        voiceNeedsLocalModel ? false : (voiceUsesCloud ? moduleHasKey(.voiceToText) : true)
    }

    /// The reason depends on the model STATE, not one text for all cases. A single "download
    /// the model — button above" was shown during download too (there is no button then, only
    /// a progress bar) and after a failure (the button is called "Retry") — so the try-out
    /// advised pressing something that wasn't there. One level up the same class is already
    /// handled by branching on state (`localDisabledReason`); here it was forgotten.
    var voiceTryOutReason: String {
        guard voiceUsesCloud == false else {
            return recognitionKeyReason(noKeys: "module.tryOut.needsKey".loc)
        }
        if localModelOnDisk { return "" }
        switch localModelState {
        case .ready:       return ""
        // Says what the button next to it does now ("Download model") and what it costs.
        case .notLoaded:   return "module.tryOut.voice.needsModel".loc
        case .downloading: return "voice.mode.onDevice.downloading".loc
        // The same cause and way out as the note under "Local model" — "Retry" alone does nothing
        // on a full disk.
        case .failed(let failure): return LocalModelWording.note(for: failure).text
        }
    }

    var voiceUsesCloud: Bool {
        VoiceRecognitionMode.resolved(stored: UserDefaults.standard.string(forKey: SettingsKeys.voiceRecognitionMode)) != .onDevice
    }

    // MARK: - Capture

    /// `KEYLY_QA_SCROLL=keys` scrolls the voice screen to the key rows (`voiceKeysAnchor`), so both
    /// fit one frame. `nil` — not a voice capture target; the module screen handles the rest.
    static func voiceQAScrollTarget(_ scroll: String) -> (id: String, anchor: UnitPoint)? {
        scroll == "keys" ? (id: voiceKeysAnchor, anchor: .top) : nil
    }
}

/// Hands the processing level to the content and redraws it when the level changes. The voice
/// screen is built by the window, which doesn't watch that setting: without this the processing key
/// row stayed lit after a click on "As spoken" until something else redrew the window.
struct VoicePolishLevelReader<Content: View>: View {
    @AppStorage(SettingsKeys.textPolishLevel) private var raw: String = TextPolishLevel.default.rawValue
    @ViewBuilder let content: (TextPolishLevel) -> Content

    var body: some View {
        content(TextPolishLevel(rawValue: raw) ?? .default)
    }
}
