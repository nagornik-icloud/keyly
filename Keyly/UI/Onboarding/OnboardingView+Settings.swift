import SwiftUI
import UniformTypeIdentifiers

extension OnboardingView {

    /// Anchor that "Advanced" scrolls to when expanded.
    static let advancedAnchor = "settings.advanced.anchor"

    var settingsContent: some View {
        ScrollView {
            ScrollViewReader { proxy in
            // 24pt between cards, as on the module screens: at 12 the first card sat twice as close
            // to the header as anywhere else, and the page shifted when switching sections.
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                // Unified screen header. Trailing is empty — Settings has no screen-level action;
                // that is a conscious cost: consistency matters more than density.
                KeylyScreenHeader(icon: "gearshape",
                                  title: "settings.title".loc,
                                  subtitle: "settings.subtitle".loc)
                    .keylyCard()

                // Permissions (Accessibility/microphone) are NOT duplicated here: a missing one is a
                // "Readiness" row on Overview, with its action. Settings = system behaviour; the API
                // keys have their own section on the left.
                settingsSectionGeneral
                // Out of "Advanced": undo, palette and cheatsheet are everyday keys,
                // and the Overview rows that lead here used to expand "Advanced" themselves —
                // the screen admitting they were in the wrong place. Right under "General" the
                // card is on the first screen at 1040×860, so the rows need no scroll to find it.
                settingsSectionGlobalHotKeys
                settingsKeysLinkRow
                settingsSectionAdvanced
                    .id(Self.advancedAnchor)
                settingsSectionAbout
                menuBarHideAlert
            }
            // One column of cards + width cap: side-by-side gave cards of different
            // heights and a "black hole" next to the shorter one.
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            // "Advanced" expanded — scroll to it. Without this the section expanded
            // BEYOND the window edge: at 1040×860 the user saw two fields of three and
            // was sure there were two. There is no scroll bar and no edge fade (rejected
            // as visual noise), so there is no hint of continuation at all, and content
            // must come to the user by itself.
            .onChange(of: advancedExpanded) { _, expanded in
                guard expanded else { return }
                withAnimation(KeylyMotion.standard) {
                    proxy.scrollTo(Self.advancedAnchor, anchor: .top)
                }
            }
            // Snapshot capture expands the section via the INITIAL `@State` value, not a click —
            // so the `onChange` above does not fire. Frame `screen-07b` showed the section exactly
            // where it would be WITHOUT scrolling: the first of three global combos cut off by the
            // bottom edge, the other two missing entirely. Users never see that state, yet the
            // frame was judged "screen broken" — i.e. the frame was judged as the product.
            //
            // General lesson: a QA flag that sets an END state while bypassing the transition that
            // normally accompanies it captures something that does not exist in the app.
            #if DEBUG
            .onAppear {
                guard ProcessInfo.processInfo.environment["KEYLY_QA_ADVANCED"] == "1" else { return }
                // Delayed: `onAppear` arrives before the ScrollView knows its content height,
                // and the scroll silently does nothing.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    proxy.scrollTo(Self.advancedAnchor, anchor: .bottom)
                }
            }
            #endif
            }
        }
        // The app has no scroll bars; the edge fade shows that the screen continues, and only
        // while it does (`ContentEdgeFade`).
        //
        // "Expanded it and didn't see the section continues" is also solved at the cause:
        // expanding scrolls the content to the expanded block by itself.
        .scrollIndicators(.hidden)
        .contentEdgeFade()
        .onAppear { syncLaunchAtLogin() }
    }

    /// "All hotkeys" — the full picture of assignments with a "where configured" jump.
    ///
    /// NOT included in the screen layout: the block was removed from Settings because
    /// the same table is on Overview. That became true once the Overview cheatsheet got the
    /// "Global" section it was missing.
    ///
    /// The type is kept on purpose: it carries the `openHotKeySource` jump and the
    /// `HotKeyInventory.duplicates` check, and the inventory is the only place that counts
    /// assignment completeness. Deleting it would throw away the contract along with the view.
    var settingsSectionAllHotKeys: some View {
        let entries = HotKeyInventory.build()
        return AllHotKeysView(entries: entries,
                              duplicates: HotKeyInventory.duplicates(in: entries),
                              onOpen: { source in openHotKeySource(source) })
            .frame(maxWidth: .infinity, alignment: .leading)
            .keylyCard()
    }

    /// "Where configured" jump. This is why the inventory carries the source: a "⌥⌘L taken" row
    /// with no path to the setting forces walking through screens by hand — exactly what the
    /// "All hotkeys" screen should spare the user.
    private func openHotKeySource(_ source: HotKeyInventory.Source) {
        switch source {
        case .module(.layoutSwitch): selection = .module(.layoutSwitch)
        case .module(.errorFix):     selection = .module(.errorFix)
        case .module(.voiceToText):  selection = .module(.voiceToText)
        case .app:                   selection = .module(.appLauncher)
        case .customModule(let id):  selection = .custom(id)
        case .snippet:               selection = .snippets
        // The three global combos have their own card on this screen, right under "General".
        case .undo, .snippetPalette, .cheatsheet: selection = .settings
        }
    }

    /// "Advanced" — rare and dangerous actions. Collapsed on EVERY screen opening: it holds
    /// stats reset, hotkey reset and an import that replaces everything. A remembered
    /// "expanded" state would one day expose them to an accidental click.
    ///
    /// The stats reset moved here from "General": an irreversible action stood among
    /// everyday switches, one click from "Dock icon".
    ///
    /// The one setting here is "Text field in Chrome, Slack, Figma": it is a trade most people
    /// never need to make, so it is not among the everyday switches either.
    var settingsSectionAdvanced: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            // Same custom header as on the "Voice" screen: the whole header width is clickable.
            // There was a button here before, but its hit area shrank to the content —
            // you had to hit a narrow strip of text.
            keylyDisclosureHeader(title: "settings.advanced".loc, isExpanded: $advancedExpanded)

            if advancedExpanded {
                // First: the one setting here (the rest are one-off actions), and the place a
                // person comes to when Chrome or Figma feels slow.
                WebAppFieldsSwitchRow(isOn: Binding(
                    get: { wakeAccessibilityTree },
                    set: { AXTreeWakeSetting.isEnabled = $0 }
                ))
                Divider().overlay(Theme.Colors.border)
                settingsSectionBackup
                Divider().overlay(Theme.Colors.border)
                hotkeyResetRow
                Divider().overlay(Theme.Colors.border)
                statsResetRow
                Divider().overlay(Theme.Colors.border)
                showWizardRow
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .keylyCard()
    }

    /// Combos that belong to no module: undo, palette, cheatsheet — a card of their own.
    ///
    /// The Overview "Global" rows and `openHotKeySource` lead here. The cheatsheet was added to the
    /// two promised ones: its combo (⌥⌘/) was named nowhere in the app, so there was no way to
    /// even learn the feature exists.
    var settingsSectionGlobalHotKeys: some View {
        settingsCard(title: "settings.globalHotkeys".loc) {
            globalHotKeyRow(title: "menu.undo".loc,
                            fieldID: HotKeyFieldID.undo,
                            kind: .undo, settingsKey: SettingsKeys.undoHotKey,
                            data: $customHotKeyUndoData)
                .settingsRowSeparator(isLast: false)
            globalHotKeyRow(title: "cheatsheet.palette".loc,
                            fieldID: HotKeyFieldID.snippetPalette,
                            kind: .snippetPalette, settingsKey: SettingsKeys.snippetPaletteHotKey,
                            data: $customHotKeyPaletteData)
                .settingsRowSeparator(isLast: false)
            globalHotKeyRow(title: "settings.globalHotkeys.cheatsheet".loc,
                            fieldID: HotKeyFieldID.cheatsheet,
                            kind: .cheatsheet, settingsKey: SettingsKeys.cheatsheetHotKey,
                            data: $customHotKeyCheatsheetData)
                .settingsRowSeparator(isLast: true)
        }
    }

    private func globalHotKeyRow(title: String,
                                 fieldID: String,
                                 kind: HotKeyConflictOwner.Global,
                                 settingsKey: String,
                                 data: Binding<Data?>) -> some View {
        // The caption and "Restore default" read the SAME table the first launch seeds from:
        // a hand-typed "⌥⌘Z" next to it would drift the day a default changes.
        let defaultCombo = HotKeyManager.defaultCombo(for: settingsKey)
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Theme.Colors.fg)
                // The default is named OUT LOUD: "Remove" clears the combo, and the knowledge of
                // "what was here" used to be lost with it.
                if let defaultCombo {
                    Text("settings.globalHotkeys.default".loc(defaultCombo.description))
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.fgDim)
                }
            }
            Spacer(minLength: Theme.Space.m)
            KeylyHotKeyField(keyCombo: hotKeyBinding(
                fieldID: fieldID,
                get: { decodeCombo(data.wrappedValue) },
                ignoringGlobal: kind,
                assign: { combo in
                    data.wrappedValue = combo.flatMap { try? JSONEncoder().encode($0) }
                    NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
                }
            ),
               conflict: hotKeyConflictBanner(fieldID),
               fieldID: fieldID,
               onClear: {
                   data.wrappedValue = nil
                   NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
               },
               defaultCombo: defaultCombo,
               // The field sits at the right edge of the row — pin it there so the bare-key warning
               // does not drag it left (measured: it was 200pt on the launcher).
               fieldEdge: .trailing)
        }
    }

    /// Reset hotkeys to defaults. Irreversible for configured combos — hence the
    /// confirmation, where Enter cancels.
    private var hotkeyResetRow: some View {
        HStack {
            Text("settings.resetHotkeys".loc)
                .foregroundStyle(Theme.Colors.fg)
            Spacer(minLength: Theme.Space.m)
            Button("common.reset".loc) { showHotkeyResetConfirm = true }
                .buttonStyle(KeylySecondaryButtonStyle())
        }
        .confirmationDialog("settings.resetHotkeys.title".loc,
                            isPresented: $showHotkeyResetConfirm, titleVisibility: .visible) {
            Button("common.cancel".loc, role: .cancel) { }
            Button("common.reset".loc, role: .destructive) {
                // The reset asks the same holders every assignment asks: a default that a
                // snippet, app or custom module took in the meantime is not written twice.
                let plan = HotKeyManager.shared.resetHotKeysToDefaults(
                    outsideOwner: { listHolder(for: $0) })
                guard !plan.skipped.isEmpty else { return }
                // After the dialog is gone: a modal alert started from inside its button
                // would stack on a sheet that is still closing.
                DispatchQueue.main.async { Self.showSkippedHotkeyReset(plan.skipped) }
            }
        } message: {
            Text("settings.resetHotkeys.body".loc)
        }
    }

    /// Says which defaults did NOT come back and who holds each. Without it the reset looks
    /// complete, and the person learns about the missing key only when it does nothing.
    private static func showSkippedHotkeyReset(_ skipped: [HotKeyResetPlan.Skipped]) {
        let lines = skipped.map { item -> String in
            let holder = item.owner.message
            let state = item.left.map { "settings.resetHotkeys.skipped.kept".loc($0.description) }
                ?? "settings.resetHotkeys.skipped.cleared".loc
            return "\(resetFieldTitleKey(item.key).loc) — \(item.combo.description)\n\(holder) \(state)"
        }
        let alert = NSAlert()
        alert.messageText = "settings.resetHotkeys.skipped.title".loc
        alert.informativeText = (lines + ["settings.resetHotkeys.skipped.footer".loc])
            .joined(separator: "\n\n")
        alert.runModal()
    }

    /// Name of a reset field, by its storage key — the six of `HotKeyManager.defaultHotKeys`.
    private static func resetFieldTitleKey(_ settingsKey: String) -> String {
        switch settingsKey {
        case SettingsKeys.layoutHotKey:         return "module.layoutSwitch.title"
        case SettingsKeys.errorFixHotKey:       return "module.errorFix.title"
        case SettingsKeys.voiceHotKey:          return "module.voiceToText.title"
        case SettingsKeys.undoHotKey:           return "menu.undo"
        case SettingsKeys.snippetPaletteHotKey: return "cheatsheet.palette"
        case SettingsKeys.cheatsheetHotKey:     return "settings.globalHotkeys.cheatsheet"
        default:                                return settingsKey
        }
    }

    /// Re-show onboarding: the wizard runs ONCE, and someone who closed it by accident
    /// would never again see the feature explanations or the "What else it can do" step.
    ///
    /// The "completed" flag is NOT reset here: a replay closed with the cross would otherwise come
    /// back by itself at the next launch, as if the first run had never been finished.
    private var showWizardRow: some View {
        HStack {
            Text("settings.showWizard".loc)
                .foregroundStyle(Theme.Colors.fg)
            Spacer(minLength: Theme.Space.m)
            Button("settings.showWizard.action".loc) {
                NotificationCenter.default.post(name: .showWizardAgain, object: nil)
            }
            .buttonStyle(KeylySecondaryButtonStyle())
        }
    }

    /// Settings export and import — a plain group inside "Advanced", NOT a `settingsCard`.
    ///
    /// It used to be a card: a box inside the "Advanced" card, with its text 16pt right of every
    /// other row of that card. The neighboring groups ("Global shortcuts") are a section label
    /// plus rows, separated by hairlines — this one follows them.
    var settingsSectionBackup: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionLabel(text: "backup.title".loc)
            Text("backup.hint".loc)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.fgMuted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Theme.Space.s) {
                Button("backup.export".loc) { exportSettings() }
                    .buttonStyle(KeylySecondaryButtonStyle())
                Button("backup.import".loc) { importSettings() }
                    .buttonStyle(KeylySecondaryButtonStyle())
                // Log export lives here too: it is also "a file going out", and a separate
                // section for one button would be noise.
                Button("backup.exportLog".loc) { exportLog() }
                    .buttonStyle(KeylySecondaryButtonStyle())
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Last 24 hours of log to a file — for bug reports. An empty result is reported too:
    /// people read silence as "the button doesn't work".
    private func exportLog() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = LogExport.suggestedFileName(now: Date())
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let lines = try LogExport.write(to: url)
            let done = NSAlert()
            done.messageText = "backup.log.done".loc
            done.informativeText = "backup.log.done.body".loc(lines)
            done.runModal()
        } catch {
            let alert = NSAlert()
            alert.messageText = "backup.log.failed".loc
            alert.informativeText = "backup.log.failed.body".loc
            alert.runModal()
        }
    }

    private func exportSettings() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "keyly-settings.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try SettingsBackupService.write(SettingsBackupService.makeBundle(), to: url)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        switch SettingsBackupService.read(from: url) {
        case .failure(let outcome):
            let alert = NSAlert()
            alert.messageText = "backup.import.refused".loc
            alert.informativeText = Self.refusalText(outcome)
            alert.runModal()

        case .success(let bundle):
            // Import is IRREVERSIBLE and replaces everything — confirmation is mandatory,
            // with "Cancel" first, i.e. the default.
            let alert = NSAlert()
            alert.messageText = "backup.import.confirm".loc
            alert.informativeText = "backup.import.confirm.body".loc(
                bundle.snippets.count, bundle.customModules.count, bundle.appLaunchShortcuts.count)
            alert.addButton(withTitle: "common.cancel".loc)
            alert.addButton(withTitle: "backup.import.replace".loc)
            guard alert.runModal() == .alertSecondButtonReturn else { return }

            if SettingsBackupService.apply(bundle) == .backupFailed {
                let failed = NSAlert()
                failed.messageText = "backup.import.refused".loc
                failed.informativeText = Self.refusalText(.backupFailed)
                failed.runModal()
                return
            }
            reloadImportedLists()

            // Show the way back RIGHT AWAY: the backup is made automatically, but the user does
            // not know about it, and a minute later won't remember what exactly was replaced.
            let done = NSAlert()
            done.messageText = "backup.import.done".loc
            done.informativeText = "backup.import.done.body".loc
            done.addButton(withTitle: "common.ok".loc)
            done.addButton(withTitle: "backup.revert".loc)
            if done.runModal() == .alertSecondButtonReturn {
                SettingsBackupService.revertToAutoBackup()
                reloadImportedLists()
            }
        }
    }

    /// The window's copies of what an import or a revert replaced in the stores. The launcher list
    /// used to be missing here: the window kept the old list, and the next reorder or added app
    /// wrote it back over the imported one.
    private func reloadImportedLists() {
        snippets = SnippetStore.load()
        customModules = CustomModuleStore.load()
        reloadAppLaunchShortcutsFromDefaults()
    }

    private static func refusalText(_ outcome: SettingsBackupService.ImportOutcome) -> String {
        switch outcome {
        case .unreadable:
            return "backup.import.unreadable".loc
        case .refused(.schemaTooNew(let fileSchema, let supported)):
            return "backup.import.tooNew".loc(fileSchema, supported)
        case .refused(.schemaUnknown):
            return "backup.import.unreadable".loc
        case .backupFailed:
            return "backup.import.backupFailed".loc
        case .replaced:
            return ""
        }
    }

    var settingsSectionGeneral: some View {
        settingsCard(title: "settings.general".loc) {
            // Switches right-aligned in one vertical line (label left, Toggle right), not right
            // after the text — otherwise the right edge wanders with the label length.
            launchAtLoginRow
            settingsSwitchRow("settings.general.menuBarIcon".loc, isOn: Binding(
                get: { showMenuBarIcon },
                set: { newValue in
                    // Self-lockout: with no menu bar icon AND no Dock icon there is nothing to
                    // open the window with — the app runs, but can only be reached via Launchpad,
                    // which nobody thinks of at that moment.
                    if !newValue, !showDockIcon {
                        menuBarHideWarning = true
                        return
                    }
                    showMenuBarIcon = newValue
                    NotificationCenter.default.post(name: .uiVisibilityChanged, object: nil)
                }
            ))
            settingsSwitchRow("settings.general.dockIcon".loc, isOn: Binding(
                get: { showDockIcon },
                set: { showDockIcon = $0; NotificationCenter.default.post(name: .uiVisibilityChanged, object: nil) }
            ))
            languageRow
                .settingsRowSeparator(isLast: true)
        }
    }

    /// "Launch at login": the switch shows what macOS says (`LaunchAtLogin`), not what was pressed.
    /// Waiting for the person's approval in System Settings, it stays off with the line under it.
    private var launchAtLoginRow: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack {
                Text("settings.general.launchAtLogin".loc)
                    .foregroundStyle(Theme.Colors.fg)
                Spacer(minLength: Theme.Space.m)
                Toggle("", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        let state = LaunchAtLogin.set(newValue)
                        launchAtLogin = state.switchIsOn
                        launchAtLoginNeedsApproval = state == .needsApproval
                    }
                ))
                .labelsHidden()
                .toggleStyle(KeylyToggleStyle())
                .accessibilityLabel("settings.general.launchAtLogin".loc)
                .accessibilityIdentifier("keyly.settings.launchAtLogin")
            }
            if launchAtLoginNeedsApproval {
                LaunchAtLoginApprovalNote(buttonID: "keyly.settings.launchAtLogin.open")
            }
        }
        .settingsRowSeparator(isLast: false)
    }

    /// The stored "on" without a login item behind it (switched off in System Settings, or still
    /// waiting for approval) — the switch says the truth, and a waiting approval gets its line.
    func syncLaunchAtLogin() {
        let state = LaunchAtLogin.current
        guard launchAtLogin, !state.switchIsOn else { return }
        launchAtLogin = false
        launchAtLoginNeedsApproval = state == .needsApproval
    }

    /// Self-lockout warning. Not a ban: the user may hide both icons, but must know the cost
    /// and see the way back.
    var menuBarHideAlert: some View {
        EmptyView()
            .alert("settings.hideBoth.title".loc, isPresented: $menuBarHideWarning) {
                Button("common.cancel".loc, role: .cancel) { }
                Button("settings.hideBoth.showDock".loc) {
                    showDockIcon = true
                    showMenuBarIcon = false
                    NotificationCenter.default.post(name: .uiVisibilityChanged, object: nil)
                }
                Button("settings.hideBoth.confirm".loc, role: .destructive) {
                    showMenuBarIcon = false
                    NotificationCenter.default.post(name: .uiVisibilityChanged, object: nil)
                }
            } message: {
                Text("settings.hideBoth.body".loc)
            }
    }

    private var statsResetRow: some View {
        HStack {
            Text("stats.reset".loc)
                .foregroundStyle(Theme.Colors.fg)
            Spacer(minLength: Theme.Space.m)
            // The same button as "Reset hotkeys" next to it — the row moved into "Advanced".
            Button("stats.reset.action".loc) { showStatsResetConfirm = true }
                .buttonStyle(KeylySecondaryButtonStyle())
        }
        // Irreversible — hence the confirmation, even inside the collapsed "Advanced".
        .confirmationDialog("stats.reset.confirm.title".loc,
                            isPresented: $showStatsResetConfirm, titleVisibility: .visible) {
            // Button order sets the default: "Cancel" first and with role .cancel — Enter
            // cancels rather than deletes. Other alerts in the app currently do the
            // opposite; that is tracked separately.
            Button("common.cancel".loc, role: .cancel) { }
            Button("common.reset".loc, role: .destructive) { UsageStatsStore.shared.reset() }
        } message: {
            Text("stats.reset.confirm.body".loc)
        }
    }

    /// UI language picker. The change applies IMMEDIATELY, no restart: a utility lives for
    /// weeks, and "restart the app" in its settings is a poor answer.
    ///
    /// The shared dropdown (`KeylyMenuPicker`) — the native `Picker` came out light and broke the
    /// dark look, and the home-made shorter button that replaced it was a fourth dropdown look.
    /// "System default" is a localizable string; language names are in their own language
    /// (a native name, not the English one): people scan the list for a familiar word.
    private var languageRow: some View {
        HStack {
            Text("settings.general.language".loc)
                .foregroundStyle(Theme.Colors.fg)
            Spacer(minLength: Theme.Space.m)
            KeylyMenuPicker(
                field: "settings.general.language".loc,
                selection: Binding(get: { languageManager.language }, set: { languageManager.set($0) }),
                options: AppLanguage.allCases.map { language in
                    (value: language, title: language == .system ? "language.system".loc : language.nativeName)
                })
        }
    }

    /// Switch row. `isLast` removes the separator from the last row — otherwise the line
    /// hangs over empty space.
    ///
    /// Separators were added because "General" was the only list in the app with no row
    /// separation at all, while on "Overview" exactly the same rows use hairlines.
    /// The styling rule lives in `KeylyRow`.
    private func settingsSwitchRow(_ title: String, isOn: Binding<Bool>,
                                   isLast: Bool = false) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(Theme.Colors.fg)
            Spacer(minLength: Theme.Space.m)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(KeylyToggleStyle())
                .accessibilityLabel(title)
        }
        .settingsRowSeparator(isLast: isLast)
    }

    /// The API keys live in their own section ("AI keys" on the left); this row
    /// is the way there for whoever still looks for them in Settings, where they used to be.
    var settingsKeysLinkRow: some View {
        Button { selection = .keys } label: {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: "key")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .frame(width: 20)
                Text("settings.keysLink".loc)
                    .foregroundStyle(Theme.Colors.fg)
                Text("settings.keysLink.hint".loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgDim)
                    .lineLimit(1)
                Spacer(minLength: Theme.Space.m)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.Colors.fgDim)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("settings.keysLink".loc)
        .accessibilityHint("settings.keysLink.hint".loc)
        .accessibilityIdentifier("keyly.settings.keysLink")
        .frame(maxWidth: .infinity, alignment: .leading)
        .keylyCard()
    }

    var settingsSectionAbout: some View {
        SettingsAboutFooter()
    }

    func settingsCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            // Same SectionLabel as on other screens: this one screen used to host
            // THREE label systems — SF Pro bold card headers, mono UPPERCASE dim and
            // mono mixed-case provider names.
            SectionLabel(text: title)
            content()
        }
        // Switches, not default macOS checkboxes: without this the Toggle in "General" rendered
        // as a square checkbox and broke from the toggle style of the rest of the app.
        .toggleStyle(KeylyToggleStyle())
        .frame(maxWidth: .infinity, alignment: .leading)
        .keylyCard()
    }

    func appVersionString() -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return "v\(version) (\(build))"
    }

}

/// "About" — a quiet footer, not a card: Keyly, the tagline, the version, and "Check for updates".
///
/// The check is ONE request, only on a click (`UpdateCheckRequest`); the answer stays on the line
/// next to the button with the step it leads to. A button in the app rather than "updates only
/// on the website", so the button itself has to tell whether a newer version exists.
struct SettingsAboutFooter: View {
    enum Phase: Equatable {
        case idle
        case checking
        case answered(UpdateCheck.Outcome)
    }

    /// A parameter only so the QA catalog can show every answer without the network.
    @State var phase: Phase = .idle

    private static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Keyly")
                        .font(Theme.Typography.bodyEmphasis)
                        .foregroundStyle(Theme.Colors.fgMuted)
                    Text("about.tagline".loc)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.fgDim)
                }
                Spacer(minLength: Theme.Space.m)
                Text("settings.about.version".loc(Self.currentVersion))
                    .font(Theme.Typography.mono(11))
                    .foregroundStyle(Theme.Colors.fgDim)
                    .accessibilityIdentifier("keyly.settings.about.version")
            }
            HStack(spacing: Theme.Space.s) {
                Button(phase == .checking ? "settings.about.checking".loc : "settings.about.checkUpdates".loc,
                       action: check)
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .disabled(phase == .checking)
                    .accessibilityIdentifier("keyly.settings.about.checkUpdates")
                answer
                Spacer(minLength: 0)
            }
        }
        // Same horizontal axis as card content (`keylyCard` puts `Space.l` inside):
        // the version line used to sit on a THIRD axis — left of the content and
        // right of the border — and on the right overflowed the card by 29 px.
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.s)
    }

    @ViewBuilder private var answer: some View {
        if case .answered(let outcome) = phase {
            switch outcome {
            case .upToDate:
                answerText("settings.about.upToDate".loc)
            case .newer(let version, let page):
                answerText("settings.about.newer".loc(version))
                Button("settings.about.download".loc) { NSWorkspace.shared.open(page) }
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .accessibilityIdentifier("keyly.settings.about.download")
            case .failed:
                answerText("settings.about.failed".loc)
                Button("settings.about.openReleases".loc) { NSWorkspace.shared.open(UpdateCheck.releasesURL) }
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .accessibilityIdentifier("keyly.settings.about.openReleases")
            }
        }
    }

    private func answerText(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typography.caption)
            .foregroundStyle(Theme.Colors.fgMuted)
            .accessibilityIdentifier("keyly.settings.about.answer")
    }

    private func check() {
        phase = .checking
        Task {
            phase = .answered(await UpdateCheckRequest.latest(currentVersion: Self.currentVersion))
        }
    }
}
