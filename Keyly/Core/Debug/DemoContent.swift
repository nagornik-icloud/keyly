#if DEBUG
import AppKit
import Carbon.HIToolbox

/// Neutral demo data for public screenshots (README, release notes).
///
/// Switched on by `KEYLY_DEMO=1` together with a capture variable (`KEYLY_LIVESHOT=…`).
/// Live frames used to show the developer's own module names and usage numbers, and every
/// capture run read from — and twice wrote into — the user's real settings. Demo content fixes
/// both: it is written ONLY into the Debug build's own domain (`app.keyly.Keyly.debug`), and
/// demo API keys exist only in memory.
@MainActor
enum DemoContent {

    /// Never true in the build that owns real data: the release id is refused outright, so a
    /// stray `KEYLY_DEMO` can't overwrite anything the user configured.
    /// Also requires a capture run: a full launch with demo keys and faked permissions would
    /// register hotkeys and could send real selected text to a provider.
    nonisolated static var isActive: Bool {
        let env = ProcessInfo.processInfo.environment
        let capturing = !(env["KEYLY_LIVESHOT"] ?? "").isEmpty || env["KEYLY_QA_SNAPSHOT"] == "1"
        return env["KEYLY_DEMO"] == "1" && capturing && !AppIdentity.isReleaseIdentity
    }

    private static let openAIKeyID = UUID(uuidString: "D0D0D0D0-0000-4000-8000-000000000001")!
    private static let geminiKeyID = UUID(uuidString: "D0D0D0D0-0000-4000-8000-000000000002")!
    private static let anthropicKeyID = UUID(uuidString: "D0D0D0D0-0000-4000-8000-000000000003")!

    /// The screen being captured. Some frames need their own setup on top of the demo set — states
    /// the default set never shows (`seedShot`, `seedVoiceKeyShot`, `seedCommandsShot`):
    /// - `voice-ondevice` — "Local model": the recognition row dimmed as "not needed";
    /// - `voice-claude-polish` — processing on the Claude key, recognition on OpenAI (route note);
    /// - `voice-anthropic-only` — only a Claude key: recognition asks for an OpenAI/Gemini key;
    /// - `voice-cloud-nokey`, `keys-unreadable` — no keys at all (`shotsWithoutKeys`).
    private static var shot: String { ProcessInfo.processInfo.environment["KEYLY_LIVESHOT"] ?? "" }

    /// Frames about having no key. A capture run never reads the Keychain, so an empty list there is
    /// "could not be read" to the key screen, and "no key" to the features.
    private static let shotsWithoutKeys: Set<String> = ["voice-cloud-nokey", "keys-unreadable"]

    /// Newcomer frames (a shot whose key contains `newcomer`): a clean install right after the
    /// wizard was closed with "Later" — see `seedNewcomer`. The regular demo always stores a
    /// recognition method and keys, so the frames never showed what a newcomer sees: Overview and
    /// the try-out said "a key is needed" where the model was missing.
    static var isNewcomer: Bool { shot.contains("newcomer") }

    /// Placeholder values: capture runs make no network calls, and these are obviously not
    /// real keys if they ever show up on screen.
    ///
    /// One exception, explicit and Debug-only: `KEYLY_VITRINA_GEMINI_KEY` puts a real Gemini key
    /// behind the demo "Work" entry, so the showcase typo frame can show the product's REAL answer
    /// to a demo sentence (`VitrinaFieldShots`). The value lives only in this process's memory —
    /// nothing writes it to the keychain or defaults, and no frame shows a key.
    static var apiKeys: [APIKeyEntry] {
        let gemini = ProcessInfo.processInfo.environment["KEYLY_VITRINA_GEMINI_KEY"] ?? ""
        let claude = APIKeyEntry(id: anthropicKeyID, name: "Claude", value: "demo-key-anthropic-0000",
                                 provider: .anthropic, isBuiltin: false, model: nil)
        if shot == "voice-anthropic-only" { return [claude] }
        if isNewcomer || shotsWithoutKeys.contains(shot) { return [] }
        return [
            APIKeyEntry(id: openAIKeyID, name: shot == "voice-longkey" ? longKeyName : "Personal",
                        value: "demo-key-openai-0000",
                        provider: .openai, isBuiltin: false, model: nil),
            APIKeyEntry(id: geminiKeyID, name: "Work",
                        value: gemini.isEmpty ? "demo-key-gemini-0000" : gemini,
                        provider: .gemini, isBuiltin: false, model: nil),
            claude,
        ]
    }

    /// The key name of `voice-longkey` — as long as people really name keys.
    private static var longKeyName: String {
        isRussian ? "Мой основной рабочий ключ для исправления опечаток и диктовки голосом"
                  : "My main work key for typo correction and voice dictation"
    }

    /// True when a real key was handed in for the showcase typo frame (see `apiKeys`).
    static var hasVitrinaGeminiKey: Bool {
        !(ProcessInfo.processInfo.environment["KEYLY_VITRINA_GEMINI_KEY"] ?? "").isEmpty
    }

    /// Typo fixing through the demo "Work" (Gemini) entry — for the showcase frame only.
    static var geminiErrorFixSelection: APIKeySelection {
        APIKeySelection(provider: .gemini, keyId: geminiKeyID, model: APIProvider.gemini.defaultModel)
    }

    /// Overwrites the Debug domain with the demo set on every run, so frames are reproducible.
    static func seedIfActive(defaults: UserDefaults = .standard) {
        guard isActive else { return }
        if isNewcomer { seedNewcomer(defaults: defaults); return }
        let combo = { (key: Int, mods: NSEvent.ModifierFlags) in
            KeyCombo(keyCode: UInt16(key), modifiers: mods)
        }

        seedDefaultShortcuts(defaults: defaults)

        // Russian frames get Russian demo names: a Russian UI listing "Translate to English" and
        // "Make it polite" reads as an unfinished translation, not as the product.
        let ru = isRussian
        _ = CustomModuleStore.save([
            CustomAIModule(name: ru ? "Перевод на английский" : "Translate to English",
                           prompt: ru ? "Переведи текст на естественный, живой английский. Сохрани форматирование."
                                      : "Translate the text into natural, fluent English. Keep the formatting.",
                           hotKey: combo(kVK_ANSI_E, [.control, .option]),
                           textSource: .selected, output: .insert),
            CustomAIModule(name: ru ? "Сделать вежливо" : "Make it polite",
                           prompt: ru ? "Перепиши сообщение так, чтобы оно звучало дружелюбно и профессионально."
                                      : "Rewrite the message so it sounds friendly and professional.",
                           hotKey: combo(kVK_ANSI_P, [.control, .option]),
                           textSource: .selected, output: .insert),
            CustomAIModule(name: ru ? "Выжимка" : "Summarize",
                           prompt: ru ? "Сократи текст до трёх коротких пунктов."
                                      : "Summarize the text in three short bullet points.",
                           hotKey: combo(kVK_ANSI_M, [.control, .option]),
                           textSource: .selected, output: .panel),
        ])

        _ = SnippetStore.save([
            Snippet(name: ru ? "Почта" : "Email", content: "hello@example.com", triggers: ["@@mail"]),
            Snippet(name: ru ? "Приветствие" : "Greeting",
                    content: ru ? "Здравствуйте! Спасибо, что написали, — отвечу сегодня."
                                : "Hi! Thanks for reaching out — I'll get back to you today.",
                    triggers: ["@@hi"]),
            Snippet(name: ru ? "Адрес" : "Address",
                    content: ru ? "Невский проспект, 28, Санкт-Петербург" : "221B Baker Street, London",
                    hotKey: combo(kVK_ANSI_A, [.control, .option, .command])),
            Snippet(name: ru ? "Подпись" : "Signature",
                    content: ru ? "С уважением,\nАлексей" : "Best regards,\nAlex", triggers: [";sig"],
                    triggerMode: .immediate),
        ])

        AppLauncherStore.shared.replace(all: [
            AppLaunchShortcut(appPath: "/Applications/Safari.app",
                              keyCombo: combo(kVK_ANSI_S, [.control, .option])),
            AppLaunchShortcut(appPath: "/System/Applications/Notes.app",
                              keyCombo: combo(kVK_ANSI_N, [.control, .option])),
            AppLaunchShortcut(appPath: "/System/Applications/Utilities/Terminal.app",
                              keyCombo: combo(kVK_ANSI_T, [.control, .option])),
        ])

        // Showcase frame for "one bare key, even a Mac system key": the F-row keys
        // macOS doesn't let you remap, with no modifiers — F3 (Mission Control) → typo fix,
        // F4 (Spotlight) → Claude, F5 (dictation) → voice. These are habits from real use.
        // Codes are the built-in keyboard's media variants; `KeyCombo` names them F3/F4/F5.
        if ProcessInfo.processInfo.environment["KEYLY_DEMO_FKEYS"] == "1" {
            defaults.set(try? JSONEncoder().encode(combo(160, [])), forKey: SettingsKeys.errorFixHotKey)
            defaults.set(try? JSONEncoder().encode(combo(176, [])), forKey: SettingsKeys.voiceHotKey)
            AppLauncherStore.shared.replace(all: [
                AppLaunchShortcut(appPath: "/Applications/Claude.app", keyCombo: combo(177, [])),
                AppLaunchShortcut(appPath: "/Applications/Safari.app",
                                  keyCombo: combo(kVK_ANSI_S, [.control, .option])),
                AppLaunchShortcut(appPath: "/System/Applications/Notes.app",
                                  keyCombo: combo(kVK_ANSI_N, [.control, .option])),
            ])
        }

        let selection = APIKeySelection(provider: .openai, keyId: openAIKeyID,
                                        model: APIProvider.openai.defaultModel)
        let encoded = try? JSONEncoder().encode(selection)
        defaults.set(encoded, forKey: "apiKeys.selected.errorFix")
        defaults.set(encoded, forKey: "apiKeys.selected.voiceToText")
        defaults.removeObject(forKey: "apiKeys.selected.customModules")
        // Default: voice processing follows recognition ("same as recognition") — no stored value.
        defaults.removeObject(forKey: "apiKeys.selected.textPolish")
        let checked = Date().addingTimeInterval(-2 * 86_400).timeIntervalSince1970
        defaults.set([openAIKeyID.uuidString: checked, geminiKeyID.uuidString: checked,
                      anthropicKeyID.uuidString: checked],
                     forKey: "apiKeys.lastCheck")

        defaults.set(stats(), forKey: "usageStats")
        defaults.set("cloudBatch", forKey: SettingsKeys.voiceRecognitionMode)
        defaults.set("tidy", forKey: SettingsKeys.textPolishLevel)
        resetShotOverrides(defaults: defaults)
        seedVoiceKeyShot(defaults: defaults)
        seedCommandsShot(defaults: defaults)
        seedShot(defaults: defaults)
        defaults.set(true, forKey: SettingsKeys.wizardCompleted)
        defaults.set(true, forKey: SettingsKeys.starterContentSeeded)
        rememberCurrentVersion(defaults: defaults)
    }

    /// What a frame may change and the demo set itself doesn't write. The Debug domain outlives the
    /// run, so without this a frame inherits the previous frame's state: after `layout-off` every
    /// later screen would show the layout card switched off.
    private static func resetShotOverrides(defaults: UserDefaults) {
        for key in [SettingsKeys.layoutEnabled, SettingsKeys.errorFixEnabled, SettingsKeys.voiceEnabled,
                    SettingsKeys.appLauncherEnabled, SettingsKeys.firstStepsHidden, SettingsKeys.layoutTried,
                    SettingsKeys.voiceChosenRecognitionMode,
                    SettingsKeys.voiceModeSwitchNote] {
            defaults.removeObject(forKey: key)
        }
    }

    /// Settings of single frames, on top of the demo set.
    private static func seedShot(defaults: UserDefaults) {
        switch shot {
        // One card of "Layout & typos" off: its settings dim, the other card stays as it was.
        case "layout-off":
            defaults.set(false, forKey: SettingsKeys.layoutEnabled)
        // "Type while speaking" — streams through OpenAI only; the demo recognition key is OpenAI.
        case "voice-live":
            defaults.set(VoiceRecognitionMode.cloudLive.rawValue, forKey: SettingsKeys.voiceRecognitionMode)
        // "Local model" and "As spoken": both key rows of step 3 dimmed, each with its own reason.
        case "voice-ondevice-verbatim":
            defaults.set(VoiceRecognitionMode.onDevice.rawValue, forKey: SettingsKeys.voiceRecognitionMode)
            defaults.set(TextPolishLevel.verbatim.rawValue, forKey: SettingsKeys.textPolishLevel)
        default:
            break
        }
    }

    /// The command list of the "Custom commands" frames: none (the empty start with ready commands)
    /// or more than the search threshold (the search field shows from nine on). Two without a
    /// shortcut and one switched off, so the long list also carries the row's dot and dimmed state.
    private static func seedCommandsShot(defaults: UserDefaults) {
        switch shot {
        case "commands-empty":
            _ = CustomModuleStore.save([])
        case "commands-many":
            let ru = isRussian
            let names = ru
                ? ["Перевод на английский", "Сделать вежливо", "Выжимка", "Перевод на русский", "Короче",
                   "Исправить тон письма", "Объяснить простыми словами", "Ответ клиенту", "Список задач",
                   "Заголовок к тексту", "Проверить факты"]
                : ["Translate to English", "Make it polite", "Summarize", "Translate to Russian", "Shorter",
                   "Fix the email tone", "Explain simply", "Reply to a client", "To-do list",
                   "Headline for the text", "Check the facts"]
            let letters = [kVK_ANSI_E, kVK_ANSI_P, kVK_ANSI_M, kVK_ANSI_R, kVK_ANSI_K, kVK_ANSI_W, kVK_ANSI_X,
                           kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_H, kVK_ANSI_F]
            let modules = names.enumerated().map { index, name in
                CustomAIModule(name: name,
                               prompt: ru ? "Обработай выделенный текст: \(name.lowercased())."
                                          : "Process the selected text: \(name.lowercased()).",
                               // The 5th and the 9th have no shortcut yet: the row says so and carries the dot.
                               hotKey: index == 4 || index == 8
                                   ? nil : KeyCombo(keyCode: UInt16(letters[index]), modifiers: [.control, .option]),
                               textSource: .selected, output: .insert,
                               isEnabled: index != 6)
            }
            _ = CustomModuleStore.save(modules)
        default:
            break
        }
    }

    /// A clean install right after the wizard was closed with "Later". The whole Debug domain is
    /// wiped (`isActive` refuses the release id), then only what a real first launch writes by
    /// itself comes back: the default shortcuts (`HotKeyManager.seedDefaultHotKeysIfNeeded`), the
    /// starter examples through the product's own `StarterContent`, the wizard mark and the seen
    /// version. No recognition method, no keys, no stats: the method falls to its default "Local
    /// model", and the model must be absent — `QAScreens` refuses the frame otherwise, and
    /// `qa-capture.sh` points `KEYLY_MODEL_DIR` at a folder that doesn't exist.
    private static func seedNewcomer(defaults: UserDefaults) {
        if let domain = Bundle.main.bundleIdentifier { defaults.removePersistentDomain(forName: domain) }
        seedDefaultShortcuts(defaults: defaults)
        // The launcher list has no starter example; replaced explicitly in case the shared store
        // already read the old demo list.
        AppLauncherStore.shared.replace(all: [])
        StarterContent.seedIfNeeded(defaults: defaults)
        // The newcomer who picked the cloud in the guide and put the key off.
        if shot == "overview-newcomer-cloud" {
            defaults.set(VoiceRecognitionMode.cloudBatch.rawValue, forKey: SettingsKeys.voiceRecognitionMode)
        }
        defaults.set(true, forKey: SettingsKeys.wizardCompleted)
        rememberCurrentVersion(defaults: defaults)
        // Seen an older version → "What's new" is up once, as on the first window after an update.
        if shot == "overview-newcomer-after-update" {
            defaults.set(WhatsNew.versionToRemember(currentVersion: "v0.9 (1)"), forKey: SettingsKeys.seenVersion)
        }
    }

    /// The shortcuts a first launch seeds (`HotKeyManager.seedDefaultHotKeysIfNeeded`).
    private static func seedDefaultShortcuts(defaults: UserDefaults) {
        for (key, value) in HotKeyManager.defaultHotKeys {
            defaults.set(try? JSONEncoder().encode(value), forKey: key)
        }
        defaults.set(true, forKey: SettingsKeys.hotkeyDefaultsSeeded)
    }

    /// The running version counts as seen, so no "What's new" covers the frame — and as the last
    /// launched one, so no frame reads as "right after an update" because the Debug domain kept an
    /// older version. The after-update wording is the catalog's (`veil-2`, `readiness-deadtap-2`).
    private static func rememberCurrentVersion(defaults: UserDefaults) {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        let version = "v\(short) (\(info?["CFBundleVersion"] as? String ?? ""))"
        defaults.set(WhatsNew.versionToRemember(currentVersion: version), forKey: SettingsKeys.seenVersion)
        defaults.set(short, forKey: SettingsKeys.lastLaunchedVersion)
    }

    /// Key setup of the three voice frames listed at `shot`. Runs after the default selections,
    /// so it only overrides what the frame is about.
    private static func seedVoiceKeyShot(defaults: UserDefaults) {
        let claudeSelection = APIKeySelection(provider: .anthropic, keyId: anthropicKeyID,
                                              model: APIProvider.anthropic.defaultModel)
        let ownClaudePolish = try? JSONEncoder().encode(TextPolishSelection.own(claudeSelection))
        switch shot {
        case "voice-ondevice":
            defaults.set(VoiceRecognitionMode.onDevice.rawValue, forKey: SettingsKeys.voiceRecognitionMode)
        case "voice-claude-polish":
            defaults.set(ownClaudePolish, forKey: "apiKeys.selected.textPolish")
        case "voice-anthropic-only":
            defaults.set(try? JSONEncoder().encode(claudeSelection), forKey: "apiKeys.selected.errorFix")
            defaults.removeObject(forKey: "apiKeys.selected.voiceToText")
            defaults.set(ownClaudePolish, forKey: "apiKeys.selected.textPolish")
        default:
            break
        }
    }

    /// The demo set follows the capture language (`KEYLY_QA_LANG=ru`), not the system one:
    /// frames for the Russian page must not depend on the machine they were shot on.
    nonisolated static var isRussian: Bool {
        ProcessInfo.processInfo.environment["KEYLY_QA_LANG"] == "ru"
    }

    /// A believable week of use, so the dashboard isn't a row of zeros.
    private static func stats() -> Data? {
        var stats = UsageStats()
        let perDay: [(UsageMetric, Int)] = [(.errorsFixed, 9), (.dictatedWords, 640),
                                           (.layoutSwitches, 23), (.snippetsInserted, 6)]
        for day in 0..<7 {
            let date = Date().addingTimeInterval(-Double(day) * 86_400)
            for (metric, base) in perDay {
                stats.add(metric, count: base + (day * 7) % 5, on: date)
            }
        }
        return try? JSONEncoder().encode(stats)
    }
}
#endif
