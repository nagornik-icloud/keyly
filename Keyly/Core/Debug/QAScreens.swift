#if DEBUG
import Foundation

/// Registry of capturable screens — the ONE home for the "env key → app screen" mapping.
///
/// This list used to live in a private `switch` inside the exporter, and adding a screen
/// required edits in two places: the code and the shell script. A mismatch between them
/// would mean "the screen silently isn't captured", i.e. a blind spot in acceptance — exactly
/// the class this whole capture setup exists to prevent.
///
/// `scripts/qa-capture.sh` reads `keys` from the binary (`KEYLY_LIVESHOT=--list`) instead of
/// keeping its own copy: the copy had 24 keys while this list had 8, so neither side could be
/// trusted to say what gets captured.
///
/// The list must match `docs/qa/visual-inventory.md`: a frame without an inventory entry and
/// an entry without a frame are equally a defect.
@MainActor
enum QAScreens {

    /// Keys in the order `scripts/qa-capture.sh` runs them. Every key must resolve to something
    /// other than `.unknownKey` — `--list` refuses to print the list otherwise.
    static let keys = [
        "overview", "overview-bottom", "overview-dead-tap", "overview-no-permissions", "overview-no-mic",
        "overview-newcomer", "overview-newcomer-cloud", "overview-newcomer-after-update",
        "layout", "layout-off", "errorfix", "errorfix-recording", "errorfix-conflict", "errorfix-newcomer",
        "voice", "voice-verbatim", "voice-bottom", "voice-advanced", "voice-live", "voice-ondevice",
        "voice-ondevice-verbatim", "voice-claude-polish", "voice-anthropic-only", "voice-cloud-nokey", "voice-longkey",
        "voice-newcomer", "voice-newcomer-bottom",
        "commands", "commands-empty", "commands-many", "custom",
        "applauncher", "snippets",
        "keys", "keys-unreadable",
        "settings", "settings-advanced",
    ]

    /// Three DIFFERENT outcomes instead of `nil` for everything. With them merged, the harness
    /// printed "unknown screen" where the key was right but there was no data — and people went
    /// looking for a typo instead of creating a custom module.
    enum Resolution {
        case ok(id: String, nav: NavItem)
        case noData(why: String)
        case unknownKey
    }

    static func resolve(_ key: String) -> Resolution {
        switch key {
        case "overview":    return .ok(id: "screen-01-overview", nav: .overview)
        // Bottom of the dashboard: the "More" section (undo, palette, cheatsheet) is the last block.
        case "overview-bottom": return .ok(id: "screen-01b-overview-bottom", nav: .overview)
        // "Readiness" with the dead-tap row ("Key presses are not arriving"): its steps and the
        // Restart button. A dead tap never happens on a working developer machine.
        case "overview-dead-tap":
            return .ok(id: "screen-01c-overview-dead-tap", nav: .overview)
        // Every permission row at once — how "Readiness" looks right after installation (the
        // shade over it is not drawn here: capture needs Accessibility granted; the shade itself is
        // the catalog's `veil-*`).
        case "overview-no-permissions":
            return .ok(id: "screen-01d-overview-no-permissions", nav: .overview)
        // Only the microphone missing: the window stays open, the microphone is a Readiness row.
        case "overview-no-mic":
            return .ok(id: "screen-01e-overview-no-mic", nav: .overview)
        // A clean install right after the wizard closed with "Later" (`DemoContent.seedNewcomer`):
        // no method stored, no keys, no model. "First steps" must offer to download the model —
        // not "a key is needed".
        case "overview-newcomer":
            return newcomer(.ok(id: "screen-01n-overview-newcomer", nav: .overview))
        // The same newcomer who picked the cloud: the voice step asks for a recognition key and
        // never mentions the model: a cloud pick doesn't need the local model.
        case "overview-newcomer-cloud":
            return newcomer(.ok(id: "screen-01o-overview-newcomer-cloud", nav: .overview))
        // The tallest real Overview: an update replaced the .app, macOS dropped the permissions,
        // "What's new" is up once and the first steps are still open. "More" (undo, palette,
        // cheatsheet) goes below the edge and the caption over the edge names it — no shorter
        // Overview ever shows that caption. Also the only frame of the "What's new" card.
        case "overview-newcomer-after-update":
            return newcomer(.ok(id: "screen-01p-overview-newcomer-after-update", nav: .overview))
        // "Layout & typos" from the top: both cards on, the layout card under the header.
        case "layout":      return .ok(id: "screen-02-layout", nav: .module(.layoutSwitch))
        // The layout card switched off on its own: its settings dim with the reason, the switch in
        // its title stays live, the typo card next to it is untouched.
        case "layout-off":  return .ok(id: "screen-02b-layout-off", nav: .module(.layoutSwitch))
        // Opened for the typo card: the screen scrolls to it (13 + 6 places lead here).
        case "errorfix":    return .ok(id: "screen-03-errorfix", nav: .module(.errorFix))
        // Two states of the hotkey FIELD on the same screen. Both come only from user actions and
        // so never got into any frame: recording — from clicking the field, conflict — from
        // pressing an already taken combo.
        case "errorfix-recording": return .ok(id: "screen-03b-errorfix-recording", nav: .module(.errorFix))
        case "errorfix-conflict":  return .ok(id: "screen-03c-errorfix-conflict", nav: .module(.errorFix))
        // The typo card of a newcomer: no key at all, the try-out says a key is needed.
        case "errorfix-newcomer":
            return newcomer(.ok(id: "screen-03n-errorfix-newcomer", nav: .module(.errorFix)))
        case "voice":       return .ok(id: "screen-04-voice", nav: .module(.voiceToText))
        // The voice screen is a matrix of three axes (method × processing level × keys), yet it
        // was captured in exactly one cell: the one set on the author's machine. Because of that
        // two NEW branches of a change went unseen — in "As spoken" the key block with the price
        // stayed live although it affected nothing. The cells are `VoiceScreenRules`'s table;
        // the model's own states (downloading, ready, failed) are the catalog's `voice-mode-*`.
        //
        // The level is overridden by a launch ARGUMENT (`-text.polishLevel verbatim`), not
        // `defaults write`: while a working copy of Keyly is running it holds the domain, and the
        // harness doesn't see a terminal write — all frames come out byte-identical.
        case "voice-verbatim": return .ok(id: "screen-04b-voice-verbatim", nav: .module(.voiceToText))
        // Bottom of the screen: the try-out and the collapsed "Microphone, pill, language".
        case "voice-bottom": return .ok(id: "screen-04c-voice-bottom", nav: .module(.voiceToText))
        // Expanded "Microphone, pill, language": input selection and the level meter. The
        // collapsed section never showed them, so verdicts about them were made blind.
        case "voice-advanced": return .ok(id: "screen-04d-voice-advanced", nav: .module(.voiceToText))
        // "Type while speaking" picked: the only method whose recognition key menu offers OpenAI only.
        case "voice-live": return .ok(id: "screen-04h-voice-live", nav: .module(.voiceToText))
        // Step 3 «Keys» in the cells the default demo set never reaches. Key setups —
        // `DemoContent.seedVoiceKeyShot`; run with `KEYLY_QA_SCROLL=keys` so both rows land in one frame.
        case "voice-ondevice":          return .ok(id: "screen-04e-voice-ondevice", nav: .module(.voiceToText))
        // "Local model" and "As spoken": BOTH key rows dimmed, each with its own reason.
        case "voice-ondevice-verbatim": return .ok(id: "screen-04i-voice-ondevice-verbatim", nav: .module(.voiceToText))
        case "voice-claude-polish":     return .ok(id: "screen-04f-voice-claude-polish", nav: .module(.voiceToText))
        case "voice-anthropic-only":    return .ok(id: "screen-04g-voice-anthropic-only", nav: .module(.voiceToText))
        // A cloud method with no key at all: nothing is switched, both key rows offer to add one.
        case "voice-cloud-nokey":       return .ok(id: "screen-04j-voice-cloud-nokey", nav: .module(.voiceToText))
        // The processing row says "Same as recognition" with the key's name under it; a long name
        // must end in "…" before the chevron, not run into it.
        case "voice-longkey":           return .ok(id: "screen-04k-voice-longkey", nav: .module(.voiceToText))
        // The same newcomer on "Voice": the "Local model" card with the model strip and "Download";
        // the bottom frame (`KEYLY_QA_SCROLL=bottom`) holds the try-out and its reason.
        case "voice-newcomer":
            return newcomer(.ok(id: "screen-04n-voice-newcomer", nav: .module(.voiceToText)))
        case "voice-newcomer-bottom":
            return newcomer(.ok(id: "screen-04o-voice-newcomer-bottom", nav: .module(.voiceToText)))
        // "Custom commands": the list, the empty start (ready commands under the header) and a
        // list long enough for its search. Commands — `DemoContent.seedCommandsShot`.
        case "commands":       return .ok(id: "screen-09-commands", nav: .commands)
        case "commands-empty": return .ok(id: "screen-09b-commands-empty", nav: .commands)
        case "commands-many":
            guard CustomModuleStore.load().count > OnboardingView.commandsSearchThreshold else {
                return .noData(why: "своих команд не больше \(OnboardingView.commandsSearchThreshold) — "
                               + "поиск на экране не появится, кадр показал бы обычный список")
            }
            return .ok(id: "screen-09c-commands-many", nav: .commands)
        case "applauncher": return .ok(id: "screen-05-applauncher", nav: .module(.appLauncher))
        case "snippets":    return .ok(id: "screen-06-snippets", nav: .snippets)
        // "AI keys": a key used in two places and keys used nowhere, with the screens to pick them on.
        case "keys":        return .ok(id: "screen-10-keys", nav: .keys)
        // The list could not be read. A capture run never reads the Keychain, so with no demo keys
        // this IS the state the screen is in — not a newcomer's "no keys" (that one is the
        // catalog's `keys-list-5-empty`).
        case "keys-unreadable": return .ok(id: "screen-10b-keys-unreadable", nav: .keys)
        case "settings":    return .ok(id: "screen-07-settings", nav: .settings)
        // The same screen with "Advanced" EXPANDED: the collapsed section hid the global hotkey
        // fields, backup, reset and wizard replay from capture; "About" sits right under it.
        case "settings-advanced": return .ok(id: "screen-07b-settings-advanced", nav: .settings)
        case "custom":
            // The custom command screen exists only if there is at least one command.
            // Silently skipping is not allowed: that would be an uncovered surface nobody learns about.
            guard let first = CustomModuleStore.load().first else {
                return .noData(why: "в хранилище нет ни одной своей команды")
            }
            return .ok(id: "screen-08-custom", nav: .custom(first.id))
        default:
            return .unknownKey
        }
    }

    /// A newcomer frame is honest only without the model: with the set on this Mac's disk it would
    /// show a configured user under a newcomer's name — so it is refused loudly, not shot.
    private static func newcomer(_ resolution: Resolution) -> Resolution {
        guard DemoContent.isActive, DemoContent.isNewcomer else {
            return .noData(why: "кадр новичка снимается только с KEYLY_DEMO=1 — иначе на экране чужие настройки")
        }
        guard !LocalTranscriber.isDownloadedOnDisk else {
            return .noData(why: "локальная модель лежит в \(LocalTranscriber.modelDirectory.path) — "
                           + "для кадра новичка KEYLY_MODEL_DIR указывает на несуществующую папку")
        }
        return resolution
    }
}
#endif
