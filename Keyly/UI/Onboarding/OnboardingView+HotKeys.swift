import SwiftUI
import AppKit

extension OnboardingView {
    var customHotKey: KeyCombo? {
        guard let data = customHotKeyData,
              let combo = try? JSONDecoder().decode(KeyCombo.self, from: data) else { return nil }
        return combo
    }

    var customHotKeyErrorFix: KeyCombo? {
        guard let data = customHotKeyErrorFixData,
              let combo = try? JSONDecoder().decode(KeyCombo.self, from: data) else { return nil }
        return combo
    }

    var customHotKeyVoice: KeyCombo? {
        guard let data = customHotKeyVoiceData,
              let combo = try? JSONDecoder().decode(KeyCombo.self, from: data) else { return nil }
        return combo
    }

    /// Shared background for the hotkey recorder field (each module used to have its own border color).
    var hotkeyRecorderBackground: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
            .fill(Theme.Colors.surfaceHover)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                    .stroke(Theme.Colors.border, lineWidth: 1)
            )
    }

    /// HORIZONTAL hotkey row.
    ///
    /// The hotkey stopped being a third column to the right of key and model and became its own
    /// full-width row. Why this shape:
    /// - the "Layout" screen has neither key nor model — the row stands alone there, while
    ///   the column left 570–620pt of dead space on the right;
    /// - there is room for the conflict banner (up to 360pt) by construction: it lays out under
    ///   the row and moves nothing;
    /// - the order matches: the combo is how the module is launched, and it comes FIRST, as on
    ///   "Layout". Previously the order differed between screens.
    /// - Parameter settingsKey: where a built-in combo is stored — gives the field its
    ///   out-of-the-box value for "Restore default". `nil` for combos without one (custom modules).
    func hotkeyRow(label: String, fieldID: String, settingsKey: String? = nil,
                   keyCombo: Binding<KeyCombo?>) -> some View {
        // The bare-key warning lives INSIDE the field (KeylyHotKeyField): attached to the
        // wrapper, it reached only three screens out of six.
        KeylyHotKeyField(keyCombo: keyCombo,
                         conflict: hotKeyConflictBanner(fieldID),
                         fieldID: fieldID,
                         onClear: { keyCombo.wrappedValue = nil },
                         defaultCombo: settingsKey.flatMap(HotKeyManager.defaultCombo(for:)),
                         rowLabel: label)
    }

    var hotKeySection: some View {
        hotkeyRow(label: "hotkey.label".loc, fieldID: HotKeyFieldID.layout,
                  settingsKey: SettingsKeys.layoutHotKey, keyCombo: hotKeyBinding(
            fieldID: HotKeyFieldID.layout,
            get: { customHotKey },
            module: .layoutSwitch,
            assign: { combo in
                customHotKeyData = combo.flatMap { try? JSONEncoder().encode($0) }
                NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
            }
        ))
    }

    var errorFixHotKeySection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            errorFixKeyRow
            Divider().overlay(Theme.Colors.border)
            // Its OWN ladder, not the voice one. A key shared with voice caused two problems
            // at once: the typo module never read it, and switching on this screen silently
            // changed voice behavior.
            ErrorFixLevelSection(hasKey: APIKeyStore.shared.entry(for: APIKeyStore.shared.currentSelection(for: .errorFix)) != nil)
        }
    }

    private var errorFixKeyRow: some View {
        // Combo FIRST, key and model below. Ordered by frequency: the hotkey is pressed
        // daily, the key is chosen once. It also matches "Layout", which has no key at
        // all — previously the hotkey sat in different places on different screens.
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            hotkeyRow(label: "hotkey.label".loc, fieldID: HotKeyFieldID.errorFix,
                      settingsKey: SettingsKeys.errorFixHotKey, keyCombo: hotKeyBinding(
                fieldID: HotKeyFieldID.errorFix,
                get: { customHotKeyErrorFix },
                module: .errorFix,
                assign: { combo in
                    customHotKeyErrorFixData = combo.flatMap { try? JSONEncoder().encode($0) }
                    NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
                }
            ))
            apiKeyPicker(context: .errorFix, title: "keys.picker.title".loc)
        }
    }

    func tips(for module: ModuleKind) -> [String] {
        switch module {
        case .layoutSwitch:
            return [
                "layout.tip.press".loc,
                "layout.tip.scope".loc,
                "layout.tip.field".loc
            ]
        case .errorFix:
            // Text updated: the hotkey NO longer selects the whole field unconditionally —
            // it respects the selection. The old wording described behavior that is gone,
            // and instructions that contradict reality are worse than none.
            // The undo line names the REAL shortcut: "with the undo hotkey" told
            // a worried user that a way back exists, but not which keys it is.
            return [
                "errorfix.tip.scope".loc,
                "errorfix.tip.network".loc,
                assignedUndoKey.map { "errorfix.tip.undo".loc($0) } ?? "undo.hint.unassigned".loc
            ]
        case .voiceToText:
            // Exactly THREE lines. A fourth ("audio in a temporary file") answered a
            // question the user is not asking at that moment and crowded out the main
            // thing — what to do by hand.
            // The insert line follows the method: "stays on the clipboard" is false for live
            // typing, which types into the field and leaves the clipboard alone.
            let live = VoiceRecognitionMode.resolved(stored: voiceRecognitionModeRaw).isLive
            return [
                "voice.tip.press".loc,
                (live ? "voice.tip.insert.live" : "voice.tip.insert").loc,
                "voice.tip.local".loc
            ]
        case .appLauncher:
            return [
                "launcher.tip.add".loc,
                "launcher.tip.fkeys".loc,
                "launcher.tip.path".loc
            ]
        }
    }

    func conflictOwner(for combo: KeyCombo, ignoringAppID: UUID?, module: ModuleKind?, ignoringCustomModuleId: UUID? = nil, ignoringSnippetId: UUID? = nil, ignoringGlobal: HotKeyConflictOwner.Global? = nil) -> HotKeyConflictOwner? {
        func same(_ lhs: KeyCombo?, _ rhs: KeyCombo?) -> Bool {
            guard let l = lhs, let r = rhs else { return false }
            return l == r
        }

        // System combos are rejected FIRST: grabbing ⌘Q or ⌘Tab breaks working with the
        // system as a whole, and the user won't connect it to Keyly — it breaks everywhere.
        if SystemHotKeys.isReserved(combo) {
            return .system
        }

        if module != .layoutSwitch && same(combo, customHotKey) {
            return .module(.layoutSwitch)
        }
        if module != .errorFix && same(combo, customHotKeyErrorFix) {
            return .module(.errorFix)
        }
        if module != .voiceToText && same(combo, customHotKeyVoice) {
            return .module(.voiceToText)
        }

        // The three global combos are full-fledged holders: they used to be missing here,
        // and anyone could take ⌥⌘S away from the palette without a word.
        let globals: [(HotKeyConflictOwner.Global, KeyCombo?)] = [
            (.undo, decodeCombo(customHotKeyUndoData)),
            (.snippetPalette, decodeCombo(customHotKeyPaletteData)),
            (.cheatsheet, decodeCombo(customHotKeyCheatsheetData)),
        ]
        for (kind, assigned) in globals {
            if ignoringGlobal == kind { continue }
            if same(combo, assigned) { return .global(kind) }
        }

        return listHolder(for: combo,
                          ignoringAppID: ignoringAppID,
                          ignoringCustomModuleId: ignoringCustomModuleId,
                          ignoringSnippetId: ignoringSnippetId)
    }

    /// Holders from the user's LISTS — launcher apps, custom modules, snippets.
    ///
    /// A separate step because "Reset hotkeys" needs exactly this part: it rewrites the built-in
    /// and global combos all together, so only these lists can already hold a default.
    func listHolder(for combo: KeyCombo,
                    ignoringAppID: UUID? = nil,
                    ignoringCustomModuleId: UUID? = nil,
                    ignoringSnippetId: UUID? = nil) -> HotKeyConflictOwner? {
        for app in appLaunchShortcuts {
            if let ignore = ignoringAppID, ignore == app.id { continue }
            if app.keyCombo == combo {
                return .app(id: app.id, name: app.displayName)
            }
        }

        for mod in customModules {
            if let ignore = ignoringCustomModuleId, ignore == mod.id { continue }
            if mod.hotKey == combo {
                return .customModule(id: mod.id, name: mod.name)
            }
        }

        for snippet in snippets {
            if let ignore = ignoringSnippetId, ignore == snippet.id { continue }
            if snippet.hotKey == combo {
                return .snippet(id: snippet.id, title: snippet.displayTitle.loc)
            }
        }

        return nil
    }

    // MARK: - Assignment conflict

    /// Builds the hotkey field binding: checks for a conflict BEFORE writing and, if the combo
    /// is taken, writes nothing and raises an inline conflict UNDER THIS field.
    ///
    /// Each of the six assignment places used to repeat this check by hand and show an alert
    /// its own way. Identical code in six copies diverges: some places checked the conflict
    /// only for a non-empty combo, others always.
    func hotKeyBinding(fieldID: String,
                       get: @escaping () -> KeyCombo?,
                       ignoringAppID: UUID? = nil,
                       module: ModuleKind? = nil,
                       ignoringCustomModuleId: UUID? = nil,
                       ignoringSnippetId: UUID? = nil,
                       ignoringGlobal: HotKeyConflictOwner.Global? = nil,
                       assign: @escaping (KeyCombo?) -> Void) -> Binding<KeyCombo?> {
        Binding(
            get: get,
            set: { combo in
                if let combo,
                   let owner = conflictOwner(for: combo,
                                            ignoringAppID: ignoringAppID,
                                            module: module,
                                            ignoringCustomModuleId: ignoringCustomModuleId,
                                            ignoringSnippetId: ignoringSnippetId,
                                            ignoringGlobal: ignoringGlobal) {
                    hotKeyConflict = HotKeyConflict(fieldID: fieldID, owner: owner) {
                        releaseHotKeyOwner(owner)
                        assign(combo)
                        hotKeyConflict = nil
                    }
                    return
                }
                hotKeyConflict = nil
                assign(combo)
            }
        )
    }

    /// What to show under a given field. There is only ever one conflict: the user assigns
    /// one combo at a time, and a second banner would mean the first was forgotten.
    func hotKeyConflictBanner(_ fieldID: String) -> KeylyHotKeyField.Conflict? {
        guard let conflict = hotKeyConflict, conflict.fieldID == fieldID else { return nil }
        return KeylyHotKeyField.Conflict(
            message: conflict.owner.message,
            onReassign: conflict.owner.isReleasable ? conflict.apply : nil,
            onDismiss: { hotKeyConflict = nil }
        )
    }

    /// Removes the combo from its previous holder. Without this "Reassign" would create a
    /// second instance of the same combo, and whichever registered first would fire.
    func releaseHotKeyOwner(_ owner: HotKeyConflictOwner) {
        switch owner {
        case .system:
            break
        case .module(.layoutSwitch):
            customHotKeyData = nil
            NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
        case .module(.errorFix):
            customHotKeyErrorFixData = nil
            NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
        case .module(.voiceToText):
            customHotKeyVoiceData = nil
            NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
        case .app(let id, _):
            guard let index = appLaunchShortcuts.firstIndex(where: { $0.id == id }) else { return }
            appLaunchShortcuts[index].keyCombo = nil
            persistAppLaunchShortcuts()
        case .customModule(let id, _):
            guard let index = customModules.firstIndex(where: { $0.id == id }) else { return }
            customModules[index].hotKey = nil
            persistCustomModules()
        case .snippet(let id, _):
            guard let index = snippets.firstIndex(where: { $0.id == id }) else { return }
            snippets[index].hotKey = nil
            persistSnippets()
        case .global(let kind):
            switch kind {
            case .undo:           customHotKeyUndoData = nil
            case .snippetPalette: customHotKeyPaletteData = nil
            case .cheatsheet:     customHotKeyCheatsheetData = nil
            }
            NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
        }
    }

    /// Decodes a saved combo. One home for all three global fields: three copies of
    /// `flatMap { try? JSONDecoder()... }` would diverge on the first format change.
    func decodeCombo(_ data: Data?) -> KeyCombo? {
        data.flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) }
    }

    /// The undo shortcut as it is actually assigned right now; `nil` when it was cleared.
    var assignedUndoKey: String? {
        decodeCombo(customHotKeyUndoData)?.description
    }
}
