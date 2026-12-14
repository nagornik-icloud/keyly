#if DEBUG
import SwiftUI

/// One QA catalog entry: file name (=id) + render width + the content itself.
/// The catalog is the EXECUTABLE part of the visual inventory (`docs/qa/visual-inventory.md`):
/// every entry deterministically becomes a PNG for visual checks.
struct QACatalogEntry {
    let id: String
    let title: String
    var width: CGFloat = 560
    var padding: CGFloat = Theme.Space.xl
    let content: AnyView
    /// A frame of a FIXED window: the exporter fails the run if the content needs more height.
    var fit: QAFitCheck? = nil
}

/// The height a fixed window gives, and the same content with its height left free — what the
/// exporter measures (`QASnapshotExporter`).
struct QAFitCheck {
    let windowHeight: CGFloat
    let natural: AnyView
}

/// Full list of screens/states that must be captured.
/// Pilot: the hero component (API key row) in all states + transient overlays
/// (recording indicator, toasts). Grows as other screens get covered.
@MainActor
enum QACatalog {
    static var entries: [QACatalogEntry] {
        apiKeyRows + keyLists + voiceIndicators + toasts + resultPanels + badges + wizardSteps + palette
            + disclosureHeaders + bareKeyNotices + launcherRowJump
            + cheatsheets + addKeySheets + voiceModeStates
            + snippetParts + customModuleStart + webAppFieldsSwitch
            + firstStepsCards + readinessRows + veils + settingsAbout
    }

    /// The main window's content column: the 1040pt window − the 240pt sidebar − 2×24pt margins = 752.
    /// Read from the product's own numbers: the typed-in 772 and 740 outlived the 220pt sidebar
    /// they were computed from, and every frame "at the screen's width" came out 20pt too wide.
    static let column: CGFloat = AppDelegate.defaultWindowSize.width - OnboardingView.sidebarWidth - 2 * Theme.Space.xl
    /// The inside of a card in that column (`keylyCard` pads `Space.l` on each side) = 720.
    static let cardInner: CGFloat = column - 2 * Theme.Space.l

    /// A shortcut as the product seeds it on a first launch (`HotKeyManager.defaultHotKeys`), in
    /// keycap glyphs — not typed in, so a frame shows the combo a newcomer really has.
    static func defaultCombo(_ settingsKey: String) -> String? {
        HotKeyManager.defaultHotKeys.first { $0.key == settingsKey }?.combo.description
    }

    /// The window itself, only to name things the way the screens do (`useName`, `placeName`) —
    /// a typed copy of those names would drift from the screen.
    static var screen: OnboardingView { OnboardingView(model: OnboardingViewModel()) }

    // MARK: - Settings → Advanced: "Text field in Chrome, Slack, Figma"

    /// The switch is the first row of "Advanced", which is collapsed on every opening, so the live
    /// Settings frame never shows it. Both positions, at the row's width on the Settings screen,
    /// under the expanded section header — the same view the screen uses.
    private static var webAppFieldsSwitch: [QACatalogEntry] {
        [(id: "settings-webfields-1-on", isOn: true),
         (id: "settings-webfields-2-off", isOn: false)].map { spec in
            QACatalogEntry(id: spec.id, title: spec.id, width: column, content: AnyView(
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Color.clear.frame(height: 0)
                        .keylyDisclosureHeader(title: "settings.advanced".loc, isExpanded: .constant(true))
                    WebAppFieldsSwitchRow(isOn: .constant(spec.isOn))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .keylyCard()
            ))
        }
    }

    // MARK: - "Recognition method" block: automatic switch and the local option without a model

    /// States the live screen frames never reach: a switch is made by the observer, which is
    /// silent in service runs, and "local selected, no model" depends on what lies on this Mac.
    /// So the block is rendered with frozen inputs (`VoiceRecognitionSection.Fixture`) — the
    /// same view as on the screen, not a copy — at the width of step 1 inside the voice card.
    private static var voiceModeStates: [QACatalogEntry] {
        let date = Date(timeIntervalSince1970: 1_765_000_000)
        // Without any recognition key the first cloud row carries "Add key" under its reason, as on
        // the screen (`OnboardingView.voiceRecognitionBlock` passes it exactly then).
        func entry(_ id: String, provider: APIProvider, hasKey: Bool,
                   _ fixture: VoiceRecognitionSection.Fixture) -> QACatalogEntry {
            QACatalogEntry(id: id, title: id, width: cardInner, content: AnyView(
                VoiceRecognitionSection(provider: provider, hasKey: hasKey,
                                        keyAction: hasKey ? nil : KeylyOptionAction(title: "keys.picker.add".loc) {}, fixture: fixture)
            ))
        }
        return [
            // Live typing was chosen, the recognition key became Gemini → moved to "insert all at once".
            entry("voice-mode-1-switched", provider: .gemini, hasKey: true,
                  .init(mode: .cloudBatch,
                        note: VoiceModeSwitchNote(kind: .switched, from: .cloudLive, to: .cloudBatch,
                                                  reason: .liveNeedsOpenAI, date: date))),
            // "Local model" selected, no model (e.g. after "Stop"), a recognition key exists: "Download" on the
            // right, the note says the first dictation downloads it — no cloud way out: a local pick stays local.
            entry("voice-mode-2-local-nomodel", provider: .openai, hasKey: true, .init(mode: .onDevice)),
            // The OpenAI key is back → the chosen live typing is restored (a quiet line, not a warning).
            entry("voice-mode-3-restored", provider: .openai, hasKey: true,
                  .init(mode: .cloudLive,
                        note: VoiceModeSwitchNote(kind: .restored, from: .cloudBatch, to: .cloudLive,
                                                  reason: nil, date: date))),
            // Cloud selected, no key and no model: nothing is switched, the selected row stays bright and
            // the rows' reasons name both ways out.
            entry("voice-mode-4-stuck", provider: .openai, hasKey: false, .init(mode: .cloudBatch)),
            // A newcomer: "Local model" by default, no model and no key. The cloud rows are grey, and
            // the first one says what it needs and offers "Add key" right there — no reference to the
            // recognition key block, which is dimmed in this mode.
            entry("voice-mode-10-newcomer-nokey", provider: .openai, hasKey: false, .init(mode: .onDevice)),
            // A recognising key exists but none is chosen (the chosen one was deleted) in "Local model":
            // the key block is dimmed, so the cloud row offers to take that key right under its reason.
            QACatalogEntry(id: "voice-mode-11-key-not-chosen", title: "voice-mode-11-key-not-chosen", width: cardInner,
                           content: AnyView(VoiceRecognitionSection(
                               provider: .openai, hasKey: false,
                               noKeyReason: "voice.mode.keyNotSelected".loc,
                               keyAction: KeylyOptionAction(title: "voice.mode.useKey".loc("Personal")) {},
                               fixture: .init(mode: .onDevice)))),
            // "Type while speaking" picked: the card the default demo frames never select.
            entry("voice-mode-15-live", provider: .openai, hasKey: true, .init(mode: .cloudLive)),
        ] + localModelStates + modelStripStates + voiceTryOutStates + overviewModelRows
    }

    /// The model strip under the cards once there IS something to manage (`VoiceScreenRules.showsModelStrip`):
    /// a ready model — size, "Show in Finder", "Delete" — and, with a cloud method, the files on disk
    /// or a download still running, which must stay deletable and stoppable (a cloud method doesn't
    /// need the local model, so it can be removed from there too).
    private static var modelStripStates: [QACatalogEntry] {
        let cases: [(String, VoiceRecognitionSection.Fixture)] = [
            ("voice-mode-12-local-ready", .init(mode: .onDevice, modelState: .ready, modelOnDisk: true)),
            ("voice-mode-13-cloud-model-on-disk", .init(mode: .cloudBatch, modelState: .notLoaded, modelOnDisk: true)),
            ("voice-mode-14-cloud-downloading", .init(mode: .cloudBatch, modelState: .downloading(progress: 0.42))),
        ]
        return cases.map { id, fixture in
            QACatalogEntry(id: id, title: id, width: cardInner, content: AnyView(
                VoiceRecognitionSection(provider: .openai, hasKey: true, fixture: fixture)
            ))
        }
    }

    /// The Overview "First steps" card of a newcomer whose local model is missing: the voice row
    /// downloads the model itself and shows how far it got. The live Overview frame shows only
    /// the first state; a download must not be started for a frame, so the inputs are frozen. Width —
    /// the Overview card (`column`).
    private static var overviewModelRows: [QACatalogEntry] {
        let cases: [(String, LocalModelState)] = [
            ("overview-model-1-notdownloaded", .notLoaded),
            ("overview-model-2-downloading", .downloading(progress: 0.42)),
            ("overview-model-3-offline", .failed(.offline)),
        ]
        return cases.map { id, state in
            QACatalogEntry(id: id, title: id, width: column, content: AnyView(
                FirstStepsCard(input: FirstStepsInput(layoutTried: true, voiceIsLocal: true,
                                                      localModelReady: false, hasRecognitionKey: false,
                                                      hasAnyAIKey: false),
                               layoutShortcut: defaultCombo(SettingsKeys.layoutHotKey), localModelFixture: state,
                               snapshot: true)
            ))
        }
    }

    /// The local model row in the states a press or a pick leads to (a missing model is said and
    /// downloaded). None of them happens on a Mac with the model on disk, and a real
    /// download must not be started for a frame — so the inputs are frozen.
    private static var localModelStates: [QACatalogEntry] {
        let cases: [(String, LocalModelState)] = [
            // Picked or pressed: progress in the row, "Stop" on the right.
            ("voice-mode-5-local-downloading", .downloading(progress: 0.42)),
            // Full disk: the numbers in the row and the note — not a bare "Retry".
            ("voice-mode-6-local-nospace", .failed(.noSpace(requiredBytes: 1_000_000_000,
                                                            availableBytes: 312_000_000))),
            // The app quit mid-download: after the restart the row says it didn't finish.
            ("voice-mode-7-local-interrupted", .failed(.interrupted)),
            // The connection dropped during the download.
            ("voice-mode-8-local-failed", .failed(.download(.network))),
            // Picked with no network: nothing started, the row says why.
            ("voice-mode-9-local-offline", .failed(.offline)),
        ]
        return cases.map { id, state in
            QACatalogEntry(id: id, title: id, width: cardInner, content: AnyView(
                VoiceRecognitionSection(provider: .openai, hasKey: true,
                                        fixture: .init(mode: .onDevice, modelState: state))
            ))
        }
    }

    /// The voice try-out while processing and with a raw result plus its reason — states that
    /// exist only while a spoken phrase is processed. Reasons come FROM THE PRODUCT's catalog.
    private static var voiceTryOutStates: [QACatalogEntry] {
        let spoken = DemoContent.isRussian ? "ну короче я проверяю как работает диктовка"
                                           : "so um I'm just checking how dictation works"
        // "No key" is shown WITHOUT a processing key, so the cost line above it doesn't promise a request.
        let cases: [(String, Bool, VoicePreview.State)] = [
            ("voice-tryout-1-polishing", true, .polishing),
            ("voice-tryout-2-raw-nokey", false, .done(spoken, note: "module.tryOut.voice.polish.noKey".loc)),
            ("voice-tryout-3-raw-answered", true, .done(spoken, note: "module.tryOut.voice.polish.answered".loc)),
        ]
        // A newcomer: "Local model" by default, nothing downloaded, no keys. The reason is the one
        // `voiceTryOutReason` gives for that state — the model, not a key — and the try-out's own
        // button is "Download model", not a grey "Record a phrase".
        let newcomer = QACatalogEntry(id: "voice-tryout-0-nomodel", title: "voice-tryout-0-nomodel", width: cardInner,
                                      content: AnyView(VoiceTryOutSection(
                                          isReady: false, notReadyReason: "module.tryOut.voice.needsModel".loc,
                                          fixtureState: .idle, onDownloadModel: {})))
        // Pressed: the download runs, the button is "Record a phrase" again, unavailable until it ends.
        let downloading = QACatalogEntry(id: "voice-tryout-0b-downloading", title: "voice-tryout-0b-downloading",
                                         width: cardInner, content: AnyView(VoiceTryOutSection(
                                             isReady: false, notReadyReason: "voice.mode.onDevice.downloading".loc,
                                             fixtureState: .idle)))
        return [newcomer, downloading] + cases.map { id, polishHasKey, state in
            QACatalogEntry(id: id, title: id, width: cardInner, content: AnyView(
                VoiceTryOutSection(isReady: true, polishHasKey: polishHasKey, fixtureState: state)
            ))
        }
    }

    // MARK: - "Add API key" sheet — one frame per provider

    /// The sheet is modal and never lands in a screen capture. Each provider changes it: the key
    /// placeholder, the "where to get a key" line and, for Anthropic, the billing note. The last
    /// frame is the sheet opened from the RECOGNITION picker: its segments offer only providers
    /// that recognise speech (no Anthropic).
    private static var addKeySheets: [QACatalogEntry] {
        let cases: [(String, APIProvider, [APIProvider])] = [
            ("addkey-1-openai", .openai, APIProvider.allCases),
            ("addkey-2-gemini", .gemini, APIProvider.allCases),
            ("addkey-3-anthropic", .anthropic, APIProvider.allCases),
            ("addkey-4-recognition-only", .openai, APIProvider.transcribing),
        ]
        // A fake Claude-shaped value (not a key) pasted under OpenAI: the warning and the disabled Save.
        let foreign = "sk-ant-" + String(repeating: "x", count: 60)
        return cases.map { id, provider, providers in
            QACatalogEntry(id: id, title: id, width: 460, padding: 0, content: AnyView(
                APIKeyAddSheetView(provider: .constant(provider), name: .constant(""),
                                   value: .constant(""), providers: providers, snapshot: true)
            ))
        } + [
            QACatalogEntry(id: "addkey-5-foreign-key", title: "addkey-5-foreign-key", width: 460, padding: 0,
                           content: AnyView(
                APIKeyAddSheetView(provider: .constant(.openai), name: .constant("Work"),
                                   value: .constant(foreign), providers: APIProvider.allCases, snapshot: true)
            ))
        ]
    }

    // MARK: - Launcher row: the hotkey field must not jump

    /// The same row WITHOUT and WITH the message.
    ///
    /// A class of defect a single frame can never catch: the problem isn't how a state looks,
    /// but that something MOVES between two states that shouldn't. Judged by diffing two
    /// frames, not by looking at one.
    private static var launcherRowJump: [QACatalogEntry] {
        [(false, "quiet"), (true, "notice")].map { withNotice, suffix in
            QACatalogEntry(
                id: "launcher-row-\(suffix)",
                title: "Строка лаунчера — \(withNotice ? "с предупреждением" : "спокойная")",
                width: 620,
                content: AnyView(LauncherRowJumpProbe(withNotice: withNotice))
            )
        } + launcherAddBar
    }

    /// How things get into the launcher list — the same view the screen uses. The screen frame
    /// (`screen-05`) needs a live window; this one does not. The bar is as wide as in the module
    /// card (`cardInner`), framed by the card's own padding and color.
    private static var launcherAddBar: [QACatalogEntry] {
        [(id: "launcher-add-1-empty", draft: ""),
         (id: "launcher-add-2-link", draft: "https://music.yandex.ru/album/1")].map { spec in
            QACatalogEntry(id: spec.id, title: spec.id, width: column, padding: 0,
                           content: AnyView(
                LauncherAddBarView(linkDraft: .constant(spec.draft),
                                   canAddLink: !spec.draft.isEmpty,
                                   onAddApp: {}, onAddLink: {}, snapshot: true)
                    .padding(Theme.Space.l)
                    .background(Theme.Colors.surface)
            ))
        }
    }

    // `snippet-footer-*` entries were REMOVED. They drew a hand-made copy of the old snippet
    // footer — the "TRIGGERS / HOTKEY" captions, F5 in the field and a warning about "]" —
    // while the editor was rebuilt: the single-key message now sits under the whole row, so the
    // neighbour can't shrink by construction, and the real parts are captured by `snippet-*`.

    // MARK: - Hotkey cheatsheet

    /// The cheatsheet popup in all states.
    ///
    /// It used to be captured by NOTHING: neither a product frame (it's an overlay, not a screen)
    /// nor the gallery. So the surface people invoke more often than any screen had never been
    /// checked at all.
    ///
    /// The states differ in MEANING, not in row count: empty (nothing assigned), typical, and
    /// HOSTILE — long user names and wide combos, where the 92pt column and `lineLimit(1)` show
    /// their real cost.
    private static var cheatsheets: [QACatalogEntry] {
        // Combos come from REAL `KeyCombo`s and built-in titles from the catalog, and the rows go
        // through the product's own grouping (`CheatsheetRows.sections`), not typed in as strings.
        //
        // A hand-typed fixture freezes and starts lying: this used to say "Grave" — a word users
        // found meaningless ("it's just a tilde"). The product dropped it long ago
        // (`KeyCombo.lowInkKeyNames` gives "~"), yet the cheatsheet frame still showed it and passed
        // acceptance — while the comment next to it claimed the fixture was "as in the product".
        let cmdOpt: NSEvent.ModifierFlags = [.command, .option]
        func entry(_ title: String, _ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags = [],
                   _ source: HotKeyInventory.Source) -> HotKeyInventory.Entry {
            .init(fieldID: title, combo: KeyCombo(keyCode: keyCode, modifiers: modifiers),
                  title: title, source: source, isActive: true)
        }
        let typical = [
            entry("module.layoutSwitch.title".loc, 50, [], .module(.layoutSwitch)),
            entry("module.errorFix.title".loc, 99, [], .module(.errorFix)),
            entry("module.voiceToText.title".loc, 96, [], .module(.voiceToText)),
            entry("menu.undo".loc, 6, cmdOpt, .undo),
            entry("cheatsheet.palette".loc, 1, cmdOpt, .snippetPalette),
            entry("settings.globalHotkeys.cheatsheet".loc, 44, cmdOpt, .cheatsheet),
            entry("Перевод на русский", 21, cmdOpt, .customModule(id: UUID())),
            // In the flat list "Claude" on F4 could be an app or a custom module; the group says it.
            entry("Claude", 118, [], .app(id: UUID())),
            entry("Telegram", 98, [], .app(id: UUID())),
            entry("Новый сниппет", 20, [.shift], .snippet(id: UUID())),
        ]
        let hostile = [
            entry("Переписать письмо для клиента вежливым тоном", 111, [.control, .option, .shift, .command],
                  .customModule(id: UUID())),
            entry("settings.globalHotkeys.cheatsheet".loc, 44, cmdOpt, .cheatsheet),
            entry("Запуск приложения с очень длинным именем.app", 122, [], .app(id: UUID())),
            entry("module.voiceToText.title".loc, 96, [], .module(.voiceToText)),
        ]
        return [
            QACatalogEntry(id: "cheatsheet-1-typical", title: "Шпаргалка — типичная",
                           width: 460, padding: Theme.Space.l,
                           content: AnyView(CheatsheetView(sections: CheatsheetRows.sections(from: typical),
                                                           snapshot: true))),
            QACatalogEntry(id: "cheatsheet-2-hostile", title: "Шпаргалка — длинные имена",
                           width: 460, padding: Theme.Space.l,
                           content: AnyView(CheatsheetView(sections: CheatsheetRows.sections(from: hostile),
                                                           snapshot: true))),
            QACatalogEntry(id: "cheatsheet-3-empty", title: "Шпаргалка — пусто",
                           width: 460, padding: Theme.Space.l,
                           content: AnyView(CheatsheetView(sections: [], snapshot: true))),
        ]
    }

    // MARK: - Bare key warning

    /// A TRANSIENT state: lives from assignment until leaving the screen.
    ///
    /// This entry exists because of it. A first fix removed the warning entirely — the complaint
    /// was about the REPEATED yellow line, but the fact itself got removed, and users stopped
    /// learning that "]" no longer types anywhere. The defect survived until a later gate because
    /// no static frame captured this state: it wasn't in the catalog.
    ///
    /// Three texts are three DIFFERENT rules, not three examples: a regular printable character,
    /// a system key with a macOS action name, and a key that prints nothing (F-row). All three
    /// used to get "will stop typing" — which is untrue for F3.
    private static var bareKeyNotices: [QACatalogEntry] {
        // The substitution is REQUIRED: the product passes either a macOS action name or a key
        // name here (`reason.actionKey?.loc ?? combo.description`). The first frame of this entry
        // printed a raw "%@" — the catalog called `.loc` without an argument and diverged from the
        // real call. A transient state is useful precisely because such divergences show only in
        // the frame.
        //
        // The fourth entry is NOT for completeness: F3 used to be the example of the generic branch,
        // but now it names Mission Control — and the frame must show exactly that, otherwise the
        // gallery illustrates behavior that no longer exists. The generic-branch example is one that
        // really has no macOS action.
        let cases: [(String, String)] = [
            ("character", "hotkey.bare.character".loc("]")),
            ("system", "hotkey.bare.system".loc("key.action.volume".loc)),
            ("mission-control", "hotkey.bare.system".loc("key.action.missionControl".loc)),
            ("action", "hotkey.bare.action".loc("⎋")),
        ]
        return cases.map { suffix, message in
            QACatalogEntry(
                id: "bare-key-notice-\(suffix)",
                title: "Голая клавиша — \(suffix)",
                width: 420,
                content: AnyView(BareKeyNoticeView(message: message))
            )
        }
    }

    // MARK: - Disclosure section headers

    /// Buttons in ALL states, including NESTED dimming.
    ///
    /// A disabled button is dimmed to 0.4; an "inapplicable setting" block is dimmed by the same.
    /// A button inside such a block gets 0.4 × 0.4 = 0.16 — exactly the live case ("Download"
    /// inside the local model block when the mode is cloud). This can't be judged by numbers,
    /// it needs a frame — otherwise a style fix repairs one case and breaks the neighbour.
    /// The wave at DIFFERENT input levels — from silence to shouting.
    ///
    /// Key requirement: on background noise the wave must be a FLAT LINE, and move only on
    /// voice. A single "recording" frame can't check this at all: the fixture is always captured
    /// at one level, and the difference between silence and speech never gets into it. So the
    /// levels are captured side by side in one frame.
    private static var waveLevels: [QACatalogEntry] {
        let levels: [(String, Float)] = [
            ("тишина / шум комнаты", 0),
            ("тихая речь", 0.27),
            ("обычная речь", 0.6),
            ("громко", 1.0),
        ]
        return [QACatalogEntry(id: "wave-levels", title: "wave-levels", width: 460, content: AnyView(
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                ForEach(levels, id: \.0) { name, level in
                    HStack(spacing: Theme.Space.l) {
                        Text(name)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.fgMuted)
                            .frame(width: 150, alignment: .leading)
                        VoiceWave(mode: .live(level))
                    }
                }
            }
        ))]
    }

    private static var buttonStates: [QACatalogEntry] {
        func row(_ id: String, _ content: AnyView) -> QACatalogEntry {
            QACatalogEntry(id: id, title: id, width: 520, content: content)
        }
        return [
            row("button-1-enabled", AnyView(
                HStack(spacing: Theme.Space.m) {
                    Button("Далее") {}.buttonStyle(KeylyPrimaryButtonStyle())
                    Button("Назад") {}.buttonStyle(KeylySecondaryButtonStyle())
                }
            )),
            row("button-2-disabled", AnyView(
                HStack(spacing: Theme.Space.m) {
                    Button("Далее") {}.buttonStyle(KeylyPrimaryButtonStyle()).disabled(true)
                    Button("Проверить") {}.buttonStyle(KeylySecondaryButtonStyle()).disabled(true)
                }
            )),
            row("button-3-disabled-in-inapplicable", AnyView(
                HStack(spacing: Theme.Space.m) {
                    Text("Модель не скачана")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.fgMuted)
                    Spacer(minLength: Theme.Space.m)
                    Button("Скачать") {}.buttonStyle(KeylySecondaryButtonStyle())
                }
                .keylyInapplicable(when: true, reason: "Управление моделью — только в локальном режиме")
            )),
        ]
    }

    /// The "Advanced" and "Microphone, pill, language" headers live BELOW the window fold and
    /// never get into screen frames — yet they were the ones reported (only the chevron was
    /// clickable, and it sat right against the text). Since the surface isn't visible in screen
    /// frames, it must be in the component catalog: otherwise a fix ships blind.
    private static var disclosureHeaders: [QACatalogEntry] {
        // Titles from the catalog, as on the screens: a hand-typed copy drifted from the product
        // ("PLATE" here while the screen said "INDICATOR"). The expanded state is the header only:
        // the component is the row, the content below it belongs to each screen.
        [(id: "disclosure-1-collapsed", title: "settings.advanced".loc, expanded: false),
         (id: "disclosure-2-expanded",  title: "settings.advanced".loc, expanded: true),
         (id: "disclosure-3-voice",     title: "voice.advanced".loc, expanded: false)]
            .map { spec in
                QACatalogEntry(id: spec.id, title: spec.id, width: 560, content: AnyView(
                    // Card-colored backing: the FULL row width is clickable, and the frame must show that
                    // the target is the row, not the icon.
                    Color.clear
                        .frame(height: 0)
                        .keylyDisclosureHeader(title: spec.title,
                                               isExpanded: .constant(spec.expanded))
                        .background(Theme.Colors.surface)
                ))
            } + howItWorksStates + sharedControlStates + buttonStates + waveLevels
    }

    /// "How it works" under the same header as the other collapsible blocks, both states, with a
    /// sibling header above it: the point of the frame is that the two open the same way (chevron
    /// column, caption edge, row height). Tips are the real Layout ones from the catalog.
    private static var howItWorksStates: [QACatalogEntry] {
        let tips = ["layout.tip.press".loc, "layout.tip.scope".loc, "layout.tip.field".loc]
        return [(id: "how-it-works-1-first-visit", expanded: true),
                (id: "how-it-works-2-later", expanded: false)].map { spec in
            QACatalogEntry(id: spec.id, title: spec.id, width: 640, content: AnyView(
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    Color.clear.frame(height: 0)
                        .keylyDisclosureHeader(title: "voice.advanced".loc, isExpanded: .constant(false))
                    Divider().overlay(Theme.Colors.border)
                    HowItWorksBlock(tips: tips, expanded: spec.expanded)
                }
                .keylyCard()
            ))
        }
    }

    /// Shared controls whose look is decided in one place: the off/on toggle (round ends with no
    /// flat "ears") and the taken-shortcut banner in a card-wide and in a narrow column.
    private static var sharedControlStates: [QACatalogEntry] {
        let voice = KeylyHotKeyField.Conflict(message: "hotkey.conflict.voice".loc, onReassign: {}, onDismiss: {})
        let system = KeylyHotKeyField.Conflict(message: "hotkey.conflict.system".loc, onReassign: nil,
                                               onDismiss: {})
        return [
            QACatalogEntry(id: "toggle-off-on", title: "toggle-off-on", width: 320, content: AnyView(
                HStack(spacing: Theme.Space.xl) {
                    Toggle("", isOn: .constant(false))
                    Toggle("", isOn: .constant(true))
                }
                .toggleStyle(KeylyToggleStyle())
            )),
            QACatalogEntry(id: "hotkey-conflict-1-wide", title: "hotkey-conflict-1-wide", width: cardInner, content: AnyView(
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    HotKeyConflictBannerView(conflict: voice)
                    HotKeyConflictBannerView(conflict: system)
                }
            )),
            QACatalogEntry(id: "hotkey-conflict-2-narrow", title: "hotkey-conflict-2-narrow", width: 340, content: AnyView(
                HotKeyConflictBannerView(conflict: voice)
            )),
        ]
    }

    // MARK: - API key row (hero) — all states on edge-case fixtures

    private static let sampleKey = "sk-proj-AbCdEf0123456789AbCdEf0123456789AbCdEf01xyz"

    private static func keyRow(
        _ id: String,
        name: String,
        value: String,
        validation: ValidationState,
        selected: Bool,
        provider: APIProvider = .openai
    ) -> QACatalogEntry {
        // At the row's width in the "AI keys" card (`cardInner`). At the default 560 the row was
        // squeezed in a way the screen never is.
        QACatalogEntry(
            id: id,
            title: id,
            width: cardInner,
            content: AnyView(
                APIKeyRowView(
                    name: .constant(name),
                    keyValue: .constant(value),
                    validation: validation,
                    snapshot: true,
                    // A key in use says where; a key used nowhere names the screens to pick it on, as the
                    // screen does (`apiKeyRow`). A row with neither — "not used" and no way out — is a
                    // state the screen no longer has for a saved key.
                    usedIn: selected ? [screen.useName(.errorFix), screen.useName(.voice(.both))] : [],
                    pickPlaces: selected ? [] : APIKeyUsage.pickPlaces(canRecognise: provider.canTranscribe)
                        .map(screen.placeName)
                )
            )
        )
    }

    private static var apiKeyRows: [QACatalogEntry] {
        [
            keyRow("apikey-01-selected-ok",        name: "my openai",  value: sampleKey, validation: .success,  selected: true),
            keyRow("apikey-02-unselected-unknown", name: "work key",   value: sampleKey, validation: .unknown,  selected: false),
            keyRow("apikey-03-checking",           name: "personal",   value: sampleKey, validation: .checking, selected: false),
            keyRow("apikey-04-failure",            name: "old key",    value: sampleKey, validation: .failure(.rejected),  selected: false),
            keyRow("apikey-05-longname",           name: "Мой основной рабочий ключ для исправления опечаток и диктовки голосом", value: sampleKey, validation: .success, selected: true),
            keyRow("apikey-06-empty-value",        name: "новый ключ", value: "",        validation: .unknown,  selected: false),
            keyRow("apikey-07-gemini-selected-ok", name: "gemini main", value: sampleKey, validation: .success, selected: true,
                   provider: .gemini),
            // 403: the provider knows the key but gives it no access — no longer "rejected".
            keyRow("apikey-08-no-access",          name: "team key",   value: sampleKey, validation: .failure(.noModelAccess), selected: false),
            // A Claude key used nowhere: it can't recognise speech, so it is offered to voice PROCESSING.
            keyRow("apikey-09-claude-unused",      name: "Claude",     value: sampleKey, validation: .success, selected: false,
                   provider: .anthropic),
        ]
    }

    // MARK: - "AI keys": the list card in every state of the Keychain read

    /// The "AI keys" card itself (`APIKeysListCard` — the one the screen draws), at the column's width:
    /// keys in use and used nowhere, the read still running, the list unreadable, no keys at all. The
    /// live frame (`screen-10-keys`) can't show the last three: a capture run never reads the
    /// Keychain, so its list is always "could not be read" or the demo keys.
    private static var keyLists: [QACatalogEntry] {
        let keys = DemoContent.apiKeys
        guard let personal = keys.first(where: { $0.provider == .openai }),
              let work = keys.first(where: { $0.provider == .gemini }),
              let claude = keys.first(where: { $0.provider == .anthropic }) else { return [] }
        let commandID = UUID()
        func card(_ id: String, keys: [APIKeyEntry], loading: Bool = false, unknown: Bool = false,
                  bindings: APIKeyUsage.Bindings) -> QACatalogEntry {
            QACatalogEntry(id: id, title: id, width: column, content: AnyView(
                APIKeysListCard(
                    keys: keys, keysLoading: loading, keysUnknown: unknown,
                    row: { key in
                        // Names through the screen's own wording; the custom command gets the demo name.
                        let uses = APIKeyUsage.uses(of: key.id, in: bindings).map { use -> String in
                            if case .customModule = use { return DemoContent.isRussian ? "Перевод на английский" : "Translate to English" }
                            return screen.useName(use)
                        }
                        APIKeyRowView(name: .constant(key.name), keyValue: .constant(key.value),
                                      validation: .success, keyId: key.id, snapshot: true,
                                      usedIn: uses,
                                      pickPlaces: uses.isEmpty ? screen.pickPlaces(for: key).map(screen.placeName) : [])
                    },
                    pickPlaces: { screen.pickPlaces(for: $0).map(screen.placeName) },
                    onOpenPickPlace: { _, _ in },
                    snapshot: true)
            ))
        }
        let demoBindings = APIKeyUsage.Bindings(errorFix: personal.id, recognition: personal.id,
                                                processingOwn: nil, customModules: [])
        let none = APIKeyUsage.Bindings(errorFix: UUID(), recognition: UUID(), processingOwn: nil, customModules: [])
        return [
            // The demo setup: "Personal" in typos and voice; "Work" and "Claude" used nowhere — each
            // names the screens it can be picked on (Claude: voice processing, never recognition).
            card("keys-list-1-in-use", keys: keys, bindings: demoBindings),
            // Voice split across two keys, a custom command on its own key: the line names the halves.
            card("keys-list-2-split", keys: keys,
                 bindings: .init(errorFix: work.id, recognition: personal.id, processingOwn: claude.id,
                                 customModules: [(module: commandID, key: work.id)])),
            // The Keychain read is running (a password prompt may hold it): not "no keys".
            card("keys-list-3-loading", keys: [], loading: true, bindings: none),
            // The read failed (Keychain refused, data unreadable): the list is unknown, nothing is reset.
            card("keys-list-4-unreadable", keys: [], unknown: true, bindings: none),
            // Read, and there are none.
            card("keys-list-5-empty", keys: [], bindings: none),
            // Right after "Save" on this screen the card says where the new key can be picked. The card
            // decides that by itself from a change of its list, which a still render can't make, so the
            // line is shown alone — the same view the card puts above the list.
            QACatalogEntry(id: "keys-added-line", title: "keys-added-line", width: cardInner, content: AnyView(
                APIKeyLinksLine(prefix: "keys.added".loc(work.name),
                                names: screen.pickPlaces(for: work).map(screen.placeName),
                                snapshot: true, identifier: "keyly.keys.added.pick")
            )),
        ]
    }

    // MARK: - Recording indicator (transient overlay)

    private static func indicator(_ id: String, _ state: RealtimeVoiceSession.State,
                                  phase: VoiceOverlayPhase = .recording) -> QACatalogEntry {
        let overlay = VoiceOverlayState()
        overlay.phase = phase
        return QACatalogEntry(
            id: id,
            title: id,
            width: 440,
            content: AnyView(
                RealtimeIndicatorView(
                    session: .previewMock(level: 0.6, state: state),
                    elapsedProvider: { 7 },
                    showTimer: true,
                    state: overlay
                )
            )
        )
    }

    private static var voiceIndicators: [QACatalogEntry] {
        let batch = VoiceOverlayState()
        let batchProcessing = VoiceOverlayState()
        batchProcessing.phase = .processing
        let batchCopied = VoiceOverlayState()
        batchCopied.phase = .copied
        return [
            indicator("voice-01-connecting", .connecting),
            indicator("voice-02-recording",  .recording),
            indicator("voice-03-finalizing", .finalizing),
            // The streaming "processing" phase after stop renders exactly as voice-03 since both say
            // "Processing…" with the same up arrow — a second identical frame proved nothing.
            QACatalogEntry(
                id: "voice-05-batch-recording", title: "voice-05-batch-recording", width: 440,
                content: AnyView(VoiceRecordingView(elapsedProvider: { 7 }, onCancel: {},
                                                    state: batch))
            ),
            QACatalogEntry(
                id: "voice-06-batch-processing", title: "voice-06-batch-processing", width: 440,
                content: AnyView(VoiceRecordingView(elapsedProvider: { 7 }, onCancel: {},
                                                    state: batchProcessing))
            ),
            // Final beat after paste when "copy to clipboard" is on.
            QACatalogEntry(
                id: "voice-07-batch-copied", title: "voice-07-batch-copied", width: 440,
                content: AnyView(VoiceRecordingView(elapsedProvider: { 7 }, onCancel: {},
                                                    state: batchCopied))
            ),
        ] + pillOverBackdrops
    }

    /// The pill over REAL backdrops — same discipline as the badge.
    ///
    /// A blind spot: all pill frames were captured on synthetic #070707, where a black shadow is
    /// physically invisible and the #141414 fill almost merges with the background. Yet the pill
    /// LIVES over other apps' windows — a white document, a dark editor, a colored window — and
    /// nobody had seen how it reads on a white page. A plate's contrast can't be judged from a
    /// frame on its own background.
    /// Canvas height for a capsule over a backdrop: the capsule (46–56pt) plus its shadow down to
    /// nothing. At 120pt the frame cut the shadow at its bottom edge, and whether the live shadow
    /// is clipped could not be judged from these frames.
    private static let backdropCanvasHeight: CGFloat = 200

    private static var pillOverBackdrops: [QACatalogEntry] {
        // The terminal too: dictation into Terminal is a real case, and over black the edgeless
        // capsule is held by its fill alone.
        let backdrops: [(String, Color)] = [
            ("on-white",    Color.white),
            ("on-editor",   Color(hex: 0x1E1E1E)),
            ("on-color",    Color(hex: 0x2D4A7C)),
            ("on-terminal", Color.black),
        ]
        return backdrops.flatMap { suffix, backdrop -> [QACatalogEntry] in
            let recording = VoiceOverlayState()
            let processing = VoiceOverlayState()
            processing.phase = .processing
            let copied = VoiceOverlayState()
            copied.phase = .copied
            return [("recording", recording), ("processing", processing), ("copied", copied)].map { phase, state in
                QACatalogEntry(
                    id: "pill-\(suffix)-\(phase)", title: "pill-\(suffix)-\(phase)",
                    width: 480, padding: 0,
                    content: AnyView(
                        ZStack {
                            backdrop
                            VoiceRecordingView(elapsedProvider: { 7 }, onCancel: {}, state: state)
                        }
                        .frame(height: Self.backdropCanvasHeight)
                    )
                )
            }
        }
    }

    // MARK: - Toasts (above any apps)

    private static func toast(_ id: String, _ kind: BadgeView.Kind, _ message: String) -> QACatalogEntry {
        QACatalogEntry(id: id, title: id, width: 480,
                       content: AnyView(ToastShell(kind: kind, message: message, snapshot: true)))
    }

    private static var toasts: [QACatalogEntry] {
        [
            // An error is yellow, like the badge's refusals: red belongs to the recording dot only.
            toast("toast-01-error", .warning, "llm.error.badModel".loc("gpt-transcribe")),
            // "Working on it" is the gray pulsing dot (still in a frame).
            toast("toast-02-info", .progress, "voice.retry.otherKey".loc("OpenAI")),
            // The text features' missing-key refusal (a toast, not a modal window): what users see
            // when the typo fix or a custom module has no key. Its click opens the key sheet.
            toast("toast-07-missing-key", .warning, "toast.missingKey".loc("module.errorFix.title".loc)),
            // Past three lines the capsule turns into a card (`ToastPlateShape`): a custom module's
            // name in front of a long reason gets there.
            toast("toast-08-four-lines", .warning,
                  "«Переписать письмо для клиента вежливым и спокойным тоном без канцелярита и лишних слов»: "
                    + "llm.error.badModel".loc("claude-sonnet-4-5-20250929")),
            // Live typing failed and the whole text was inserted at once — once per session, so a
            // broken stream is not silent.
            toast("toast-09-live-fell-back", .warning, "toast.voice.liveFellBack".loc),
        ] + localModelToasts + toastsOverBackdrops
    }

    /// The toast over what it really lies on: over a black terminal or a dark editor the #141414
    /// fill and the black shadow nearly vanish — a frame on the app's own background can't show
    /// how much of the contour is left. The card-shaped toast (past three lines) is here too.
    private static var toastsOverBackdrops: [QACatalogEntry] {
        let long = "«Переписать письмо для клиента вежливым и спокойным тоном без канцелярита и лишних слов»: "
            + "llm.error.badModel".loc("claude-sonnet-4-5-20250929")
        let cases: [(String, Color, String, CGFloat)] = [
            ("toast-on-white", .white, "toast.voice.liveFellBack".loc, Self.backdropCanvasHeight),
            ("toast-on-editor", Color(hex: 0x1E1E1E), "toast.voice.liveFellBack".loc, Self.backdropCanvasHeight),
            ("toast-on-terminal", .black, "toast.voice.liveFellBack".loc, Self.backdropCanvasHeight),
            ("toast-card-on-editor", Color(hex: 0x1E1E1E), long, Self.backdropCanvasHeight + 60),
        ]
        return cases.map { id, backdrop, message, height in
            QACatalogEntry(id: id, title: id, width: 480, padding: 0, content: AnyView(
                ZStack {
                    backdrop
                    ToastShell(kind: .warning, message: message, snapshot: true)
                }
                .frame(height: height)
            ))
        }
    }

    /// The local model toasts: the press that starts the download, its end, its failure, a full
    /// disk. Texts and carriers come FROM THE PRODUCT (`LocalModelWording`), not retyped here.
    private static var localModelToasts: [QACatalogEntry] {
        /// A press notice that is a toast — the carrier and the status the product picks.
        func entry(_ id: String, _ outcome: LocalModelPress.Outcome) -> QACatalogEntry? {
            switch LocalModelWording.notice(for: outcome) {
            case .infoToast(let line):  return toast(id, .progress, line.text)
            case .errorToast(let line): return toast(id, .warning, line.text)
            case .badge, .none:         return nil
            }
        }
        return [
            entry("toast-03-model-downloading", .startDownload),
            toast("toast-04-model-ready", .info, LocalModelWording.readyToast.text),
            toast("toast-05-model-failed", .warning, LocalModelWording.toast(for: .download(.network)).text),
            entry("toast-06-model-nospace", .noSpace(requiredBytes: 1_000_000_000, availableBytes: 312_000_000)),
        ].compactMap { $0 }
    }

    // MARK: - Result panel of a custom module ("Show")

    /// The answer of a custom module set to "Show": a panel at the caret with Insert / Copy / Close.
    /// It had no frame at all, though it is the main floating surface the "Show" output brings.
    private static var resultPanels: [QACatalogEntry] {
        let short = "Thank you for the quick reply — Thursday at 3 pm works for me."
        let long = (1...14).map { "Абзац \($0): длинный ответ модели, который не помещается в панель целиком и прокручивается внутри неё." }
            .joined(separator: "\n\n")
        // The panel carries its own shadow margin (`keylyOverlayPlate`), so the frame adds none.
        func panel(_ id: String, _ title: String, _ text: String) -> QACatalogEntry {
            QACatalogEntry(id: id, title: id, width: ResultPanelView.width + 2 * Theme.Elevation.shadowMargin,
                           padding: 0,
                           content: AnyView(ResultPanelView(title: title, text: text, snapshot: true)))
        }
        return [
            panel("result-panel-short", "Перевод на английский", short),
            // Past `maxTextHeight` the text scrolls; in a frame it is clipped at the same height.
            panel("result-panel-long", "Пересказ", long),
            // A long module name is cut with an ellipsis, not wrapped over the buttons.
            panel("result-panel-long-title", "Переписать письмо для клиента вежливым и спокойным тоном без канцелярита", short),
        ]
    }

    // MARK: - Caret badges

    private static var badges: [QACatalogEntry] {
        // The texts are REAL, the same the product shows (contract: ≤40 characters, one line).
        // Texts come FROM THE PRODUCT (`BadgeText`), not retyped here as strings: a copy would
        // silently drift from the screen, and the frame being judged would not be what users see.
        // The look comes WITH the message (`BadgeMessage`) — the same table the product uses, so a
        // frame can't show a line in a look the product never gives it.
        let states: [(String, BadgeMessage)] = [
            // These four were typed in and had drifted (a "Fixing…" and a "no input field — text is on
            // the clipboard" the product says neither); now they come from `BadgeText` too.
            ("badge-info",        BadgeText.noErrorsFound),
            ("badge-progress",    BadgeText.fixing),
            ("badge-short",       BadgeText.cancelled),
            // Recording refusals. They used to be missing from the catalog — the states where users
            // most often get stuck were never captured.
            ("badge-mic-denied",  BadgeText.micDenied),
            ("badge-mic-unavail", BadgeText.micUnavailable),
            ("badge-rec-failed",  BadgeText.recordFailed),
            ("badge-nothing",     BadgeText.nothingHeard),
            // The model answered instead of editing; the guard returned the user's text.
            // Required in the catalog: users see this state exactly when the product saved their
            // text, and it must tell them nothing was lost.
            ("badge-answered",    BadgeText.polishAnswered),
            // Esc during the processing after live typing: the typed text stays.
            ("badge-polish-cancelled", BadgeText.polishCancelled),
            // The strict field check of layout switch and typo fix: outside a field and
            // in a terminal. These are what users see when the hotkey "does nothing".
            ("badge-no-field",    BadgeText.noTextField),
            // An app that shows the system no field (Electron, web views): said from Keyly's side,
            // because the user may be typing in a field right now.
            ("badge-field-unseen", BadgeText.fieldUnseen),
            ("badge-fix-terminal", BadgeText.errorFixInTerminal),
            ("badge-menu-open",   BadgeText.menuOpen),
            // The typo fix's answer came back after the focus had left the field (and a snippet
            // with no field to expand into): nothing was pasted, the text waits in the clipboard.
            ("badge-no-field-buffered", BadgeText.noFieldBuffered),
        ] + localModelBadges
        let plain = states.map { id, message in
            QACatalogEntry(
                id: id, title: id, width: 400, padding: 0,
                content: AnyView(BadgeView(message, snapshot: true))
            )
        }
        // The badge NEVER sits over the app's own background — it is over another window. Judging
        // its weight, shadow and contrast from a frame on #0E0E10 is not a check but a missing
        // artifact. Three real backdrops: a white document, a dark editor, a colored window.
        let backdrops: [(String, Color)] = [
            ("on-white",  Color.white),
            ("on-editor", Color(hex: 0x1E1E1E)),
            ("on-color",  Color(hex: 0x2D4A7C)),
        ]
        let overBackdrops = backdrops.map { suffix, backdrop in
            QACatalogEntry(
                id: "badge-\(suffix)", title: "badge-\(suffix)", width: 400, padding: 0,
                content: AnyView(
                    ZStack {
                        backdrop
                        BadgeView(BadgeText.noFieldBuffered, snapshot: true)
                    }
                    .frame(height: Self.backdropCanvasHeight)
                )
            )
        }
        return plain + overBackdrops
    }

    /// The hotkey's short answers while the local model can't record — the same
    /// choice of line the product makes (`LocalModelWording.notice`).
    private static var localModelBadges: [(String, BadgeMessage)] {
        let outcomes: [(String, LocalModelPress.Outcome)] = [
            ("badge-model-downloading", .downloading(progress: 0.42)),
            ("badge-model-retry", .retryLater(seconds: 45)),
            ("badge-model-offline", .offline),
            ("badge-model-not-started", .failedOnDisk),
        ]
        return outcomes.compactMap { id, outcome in
            BadgeText.localModel(outcome).map { (id, $0) }
        }
    }


    // `stats-*` entries were REMOVED. They drew their own layout — big numbers with
    // "layouts" / "snippets" labels — while the product keeps stats in one quiet line, and those
    // labels are marked in `OnboardingView+Overview` as MISLEADING and replaced. The frame showed
    // a rollback the product doesn't have.
    //
    // Class: a catalog entry outlived the component it captured. Such a frame is not just
    // useless — it poisons every later check, because it gets judged as if it were the product.
    // Stats are captured by the live frame `screen-01-overview`.

    // MARK: - Wizard steps

    private static var wizardSteps: [QACatalogEntry] {
        // The wizard is the FIRST thing a new user sees, so its steps must be in the frames — every
        // state of `WizardStepPreview`, read from `allCases`: a state added there gets a frame here, or
        // the build fails on `wizardID`'s exhaustive switch. Four steps: the old
        // hello is the top of step 1, the old model step is part of step 2, the old try-out step is
        // part of step 3, whose try-out table has a state per blocker.
        WizardStepPreview.allCases.map { preview in
            let id = wizardID(preview)
            return QACatalogEntry(id: id, title: id, width: WizardView.windowSize.width, padding: 0,
                                  content: AnyView(WizardStepPreview.view(preview)),
                                  // The window is 600pt for the four steps; the heights are estimated,
                                  // not measured — the capture is what says whether a step fits.
                                  fit: QAFitCheck(windowHeight: WizardView.windowSize.height,
                                                  natural: AnyView(WizardStepPreview.naturalView(preview))))
        }
    }

    /// Frame ids of the guide's states. The first nine kept their names from before the four steps,
    /// so frames of the same state stay comparable across runs.
    private static func wizardID(_ preview: WizardStepPreview) -> String {
        switch preview {
        case .accessDenied:            return "wizard-1-access-empty"
        // The reason line "Next is locked" appears only after a press on the locked "Next".
        case .accessLockedNext:        return "wizard-1-access-blocked"
        case .accessGranted:           return "wizard-1-access-granted"
        // Granted but not applied until a restart: the card says so and holds "Restart".
        case .accessNeedsRestart:      return "wizard-1-access-restart"
        // "Download now / Later" — the newcomer hears about the model before the first press.
        case .voiceLocalNotDownloaded: return "wizard-2-voice-model"
        case .voiceLocalDownloading:   return "wizard-2-voice-model-downloading"
        // The cloud picked, no key yet: add one here or "Later" — no model is offered.
        case .voiceCloudNoKey:         return "wizard-2-voice-cloud-nokey"
        case .keys:                    return "wizard-3-keys"
        case .keysNoAccess:            return "wizard-3-keys-no-access"
        case .keysNeedsRestart:        return "wizard-3-keys-restart"
        case .keysInputMonitoring:     return "wizard-3-keys-input-monitoring"
        case .accessInputMonitoring:   return "wizard-1-access-input-monitoring"
        // Typos without a key and the model put off: two rows with a line — the tallest step.
        case .keysNoKeyModelPutOff:    return "wizard-3-keys-nokey-model-later"
        case .keysModelDownloading:    return "wizard-3-keys-model-downloading"
        case .keysCloudNoKey:          return "wizard-3-keys-cloud-nokey"
        case .keysNoMicrophone:        return "wizard-3-keys-no-mic"
        // What works, what is left, launch at login, "What else" links.
        case .summary:                 return "wizard-4-summary"
        case .summaryAllDone:          return "wizard-4-summary-all-done"
        // The guide run again from Settings with undo cleared: its link has no shortcut.
        case .summaryUndoUnassigned:   return "wizard-4-summary-undo-unassigned"
        }
    }


    // MARK: - Snippet palette

    private static var palette: [QACatalogEntry] {
        let sample = [
            Snippet(name: "Почта", content: "user@example.com", triggers: ["@@", "почта"]),
            Snippet(name: "", content: "С уважением,\nМария", triggers: ["подпись"]),
            // With a shortcut: abbreviations are tags, the shortcut a keycap.
            Snippet(name: "Адрес офиса", content: "Москва, ул. Ленина, 1, офис 42, 3-й этаж, вход со двора",
                    hotKey: KeyCombo(keyCode: 0, modifiers: [.control, .option, .command]), triggers: ["адр"]),
            Snippet(name: "Реквизиты", content: "ИНН 1234567890 · КПП 987654321 · р/с 40702810…", triggers: []),
        ]
        // Hostile fixtures: empty query (what's visible at once), a narrowing query, a miss, and no
        // snippets at all — four states where the palette looks different.
        let cases: [(String, [Snippet], String)] = [
            ("palette-1-all", sample, ""),
            ("palette-2-query", sample, "адр"),
            ("palette-3-nothing", sample, "телефон"),
            ("palette-4-empty", [], ""),
        ]
        return cases.map { id, list, query in
            QACatalogEntry(id: id, title: id, width: 800, padding: Theme.Space.l,
                           content: AnyView(
                               SnippetPaletteView(snippets: list, onPick: { _ in }, onCancel: {},
                                                  snapshot: true, snapshotQuery: query)
                                   // Size is the same as the live palette window (see the controller):
                                   // a frame of a different width judges a layout that doesn't exist.
                                   .frame(width: 760, height: 400)
                           ))
        }
    }

    // MARK: - Snippet editor parts and the snippet list

    /// Pieces of the snippets screen a component frame CAN show (the screen itself is a live
    /// window frame, `screen-06-snippets`): the firing moment folded and open under "Details",
    /// the abbreviation/shortcut line at the snippet list's width, and the import row.
    private static var snippetParts: [QACatalogEntry] {
        let modeBinding = Binding.constant(Snippet.TriggerMode.afterSeparator)
        let immediateBinding = Binding.constant(Snippet.TriggerMode.immediate)
        // The text column of a snippet list row is ~160pt; 300 is the palette preview.
        let calls: [(String, [String], String?)] = [
            ("@@mail", ["@@mail"], nil),
            ("адр + сочетание", ["адр"], "⌃⌥⌘A"),
            ("три сокращения", ["@@", "почта", "mail"], nil),
            ("длинные + сочетание", ["workaddress", "homeaddress"], "⌃⌥⇧⌘F12"),
            ("только сочетание", [], "F5"),
        ]
        return [
            QACatalogEntry(id: "snippet-mode-1-folded", title: "Сниппет — «Подробно» свёрнуто",
                           width: 540, padding: Theme.Space.l,
                           content: AnyView(SnippetTriggerModeSection(mode: modeBinding))),
            QACatalogEntry(id: "snippet-mode-2-open", title: "Сниппет — «Подробно» раскрыто",
                           width: 540, padding: Theme.Space.l,
                           content: AnyView(SnippetTriggerModeSection(mode: modeBinding, initiallyExpanded: true))),
            QACatalogEntry(id: "snippet-mode-3-immediate-folded", title: "Сниппет «Сразу» — свёрнуто, режим назван",
                           width: 540, padding: Theme.Space.l,
                           content: AnyView(SnippetTriggerModeSection(mode: immediateBinding))),
            QACatalogEntry(id: "snippet-calls", title: "Сокращения и сочетание — ширина строки списка",
                           width: 220, padding: Theme.Space.l,
                           content: AnyView(VStack(alignment: .leading, spacing: Theme.Space.m) {
                               ForEach(calls, id: \.0) { _, triggers, shortcut in
                                   SnippetCallLine(triggers: triggers, shortcut: shortcut)
                                       .frame(width: 160)
                               }
                           })),
            QACatalogEntry(id: "snippets-import-row", title: "Перенос замен текста macOS — строка под списком",
                           width: 260, padding: 0,
                           content: AnyView(TextReplacementImportRow(count: 18, action: {}))),
        ]
    }

    // MARK: - Custom module: where to start

    /// A new custom command opens with ready commands and "From scratch"; the same card is
    /// the empty "Custom commands" screen — at the column's width, it carries its own card.
    private static var customModuleStart: [QACatalogEntry] {
        [QACatalogEntry(id: "custom-templates", title: "Своя команда — с чего начать",
                        width: column, padding: Theme.Space.l,
                        content: AnyView(CustomModuleTemplatePicker(onPick: { _ in }, onScratch: {})))]
    }

    // MARK: - Overview: "First steps"

    /// The "First steps" card in the states a newcomer goes through — the same view the
    /// Overview draws, with frozen inputs. The live Overview frames show only what the demo sets
    /// give; the voice step's wording depends on the chosen method, so each method gets its frame.
    /// "Everything done" has no card at all: that is the live `screen-01-overview`.
    private static var firstStepsCards: [QACatalogEntry] {
        let layout = defaultCombo(SettingsKeys.layoutHotKey)
        func card(_ id: String, _ input: FirstStepsInput, shortcut: String?, claudeOnly: Bool = false,
                  model: LocalModelState? = nil) -> QACatalogEntry {
            QACatalogEntry(id: id, title: id, width: column, content: AnyView(
                FirstStepsCard(input: input, layoutShortcut: shortcut, onlyNonTranscribingKeys: claudeOnly,
                               localModelFixture: model, snapshot: true)
            ))
        }
        return [
            // Right after the guide closed with "Later": nothing done, "Local model" by default — the
            // voice step downloads the model, never asks for a key (0 / 3).
            card("first-steps-1-newcomer-local",
                 .init(layoutTried: false, voiceIsLocal: true, localModelReady: false, hasRecognitionKey: false,
                       hasAnyAIKey: false), shortcut: layout, model: .notLoaded),
            // The cloud picked, no key: the voice step asks for a recognition key and never for the model.
            card("first-steps-2-cloud-nokey",
                 .init(layoutTried: false, voiceIsLocal: false, localModelReady: false, hasRecognitionKey: false,
                       hasAnyAIKey: false), shortcut: layout),
            // The cloud with only a Claude key: there IS a key — it just can't recognise speech; the AI
            // key step is done.
            card("first-steps-3-cloud-claude-only",
                 .init(layoutTried: true, voiceIsLocal: false, localModelReady: false, hasRecognitionKey: false,
                       hasAnyAIKey: true), shortcut: layout, claudeOnly: true),
            // No layout shortcut: the step can't be tried, its hint says where the shortcut is set.
            card("first-steps-4-layout-no-shortcut",
                 .init(layoutTried: false, voiceIsLocal: true, localModelReady: true, hasRecognitionKey: false,
                       hasAnyAIKey: true), shortcut: nil),
            // Voice switched off on purpose: no voice step at all (2 steps, not 3).
            card("first-steps-5-voice-off",
                 .init(layoutTried: false, voiceIsLocal: true, localModelReady: false, hasRecognitionKey: false,
                       hasAnyAIKey: false, voiceEnabled: false), shortcut: layout),
            // One step left: the done ones stay as ticks with a caption — the card also says what works.
            card("first-steps-6-one-left",
                 .init(layoutTried: true, voiceIsLocal: true, localModelReady: true, hasRecognitionKey: false,
                       hasAnyAIKey: false), shortcut: layout),
        ]
    }

    // MARK: - Readiness and the permission shade after an update

    /// "Key presses are not arriving" in all three wordings. The after-update one needs a launch
    /// that follows an update AND a missing grant — neither happens in a capture run (`DemoContent`
    /// records the running version as the last launched one), so it is shown with the flag frozen.
    private static var readinessRows: [QACatalogEntry] {
        [(id: "readiness-deadtap-1-plain", afterUpdate: false, stripped: false),
         (id: "readiness-deadtap-2-after-update", afterUpdate: true, stripped: false),
         (id: "readiness-deadtap-3-input-monitoring", afterUpdate: false, stripped: true)].map { spec in
            QACatalogEntry(id: spec.id, title: spec.id, width: column, content: AnyView(
                TapDeadReadinessRow(afterUpdate: spec.afterUpdate, keysStripped: spec.stripped,
                                    onOpen: {}, onRestart: {})
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .keylyCard()
            ))
        }
    }

    /// The shade over the window while Accessibility is missing. No live frame can show it: the live
    /// capture refuses to run without Accessibility, precisely because the shade would cover every
    /// screen. The window's size, so the card sits where it does on the real window.
    private static var veils: [QACatalogEntry] {
        let size = AppDelegate.defaultWindowSize
        return [(id: "veil-1-plain", afterUpdate: false),
                (id: "veil-2-after-update", afterUpdate: true)].map { spec in
            QACatalogEntry(id: spec.id, title: spec.id, width: size.width, padding: 0, content: AnyView(
                AccessibilityVeilView(afterUpdate: spec.afterUpdate, onAllow: {})
                    .frame(width: size.width, height: size.height)
            ))
        }
    }

    // MARK: - Settings → "About": the update check and its answers

    /// "Check for updates" is one request, only on a click; a capture run makes no
    /// requests, so every answer is shown with the phase frozen. In the settings column, as the
    /// footer sits there (not a card).
    private static var settingsAbout: [QACatalogEntry] {
        let cases: [(String, SettingsAboutFooter.Phase)] = [
            ("settings-about-1-idle", .idle),
            ("settings-about-2-checking", .checking),
            ("settings-about-3-up-to-date", .answered(.upToDate)),
            // A later release: its version and "Download" (opens that release's page).
            ("settings-about-4-newer", .answered(.newer(version: "3.2.0", page: UpdateCheck.releasesURL))),
            // No answer: said so, with the releases page as the way out.
            ("settings-about-5-failed", .answered(.failed)),
        ]
        return cases.map { id, phase in
            QACatalogEntry(id: id, title: id, width: column, content: AnyView(SettingsAboutFooter(phase: phase)))
        }
    }

}
#endif
