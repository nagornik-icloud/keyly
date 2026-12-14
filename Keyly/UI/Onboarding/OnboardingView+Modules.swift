import SwiftUI
import AppKit

extension OnboardingView {
    /// A function's screen. Layout and typos share one ("Layout & typos"):
    /// both `NavItem`s lead there, each to its own card — the many places that open "Typo
    /// correction" did not have to change.
    @ViewBuilder
    func moduleDetail(_ module: ModuleKind) -> some View {
        switch module {
        case .layoutSwitch, .errorFix: layoutTyposScreen(focus: module)
        case .voiceToText, .appLauncher: singleModuleScreen(module)
        }
    }

    private func singleModuleScreen(_ module: ModuleKind) -> some View {
        // A disabled module DIMS entirely and becomes non-clickable, except for the
        // master toggle in the header — otherwise it could never be turned back on. Settings
        // of a disabled module used to stay active and clickable although the hotkey was
        // already unregistered: the user fiddled with controls that affected nothing.
        let enabled = isModuleEnabled(module)
        return ScrollView {
            ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                moduleHeader(module)
                    .id(Self.moduleTopAnchor)
                Group {
                    if module == .voiceToText {
                        // The try-out lives INSIDE `voiceHotKeySection` — right after the text processing
                        // block. Via `extra` it would land at the very bottom of the card, below the fold.
                        moduleCardLayout(module, hotkeySection: voiceHotKeySection)
                    } else {
                        moduleCardLayout(module, hotkeySection: appLaunchersSection)
                    }
                }
                .opacity(enabled ? 1 : 0.4)
                .disabled(!enabled)
                .overlay(alignment: .top) {
                    if !enabled {
                        // A reason caption is mandatory: a silent disabled state is not allowed.
                        Text("module.disabled.hint".loc)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.fgMuted)
                            .padding(.top, Theme.Space.s)
                    }
                }
                // Bottom anchor — same trick as on the dashboard. The voice screen is taller than
                // the window, and everything below the fold (try-out, collapsed "Microphone, overlay,
                // language", tips) made it into NO capture: the first attempt added a `voice-bottom`
                // frame, but it silently returned the same top — an unscrolled frame is
                // indistinguishable from a scrolled one and gives a false check.
                .id(Self.moduleBottomAnchor)
            }
            .onAppear {
                let scroll = ProcessInfo.processInfo.environment["KEYLY_QA_SCROLL"]
                // A screen's own capture targets (the voice key rows) come from that screen's file.
                let target = scroll.flatMap { Self.voiceQAScrollTarget($0) }
                    ?? (scroll == "bottom" ? (id: Self.moduleBottomAnchor, anchor: UnitPoint.bottom) : nil)
                // Delayed: `onAppear` arrives BEFORE the ScrollView knows its content height,
                // and the scroll silently does nothing.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    if let target {
                        proxy.scrollTo(target.id, anchor: target.anchor)
                    } else if module == .voiceToText {
                        // Opened by a toast or a key link: the place it asked for, not the top.
                        takeVoiceScroll(proxy)
                    }
                }
            }
            // Already open: the selection didn't change. Next turn — the screen may have just been
            // swapped in from the app launcher, which shares this scroll view.
            .onChange(of: voiceScrollSerial) { _, _ in
                guard module == .voiceToText || selection == .module(.voiceToText) else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { takeVoiceScroll(proxy) }
            }
            }
        }
        // The edge fade belongs to the scroll view (see `ContentEdgeFade`).
        .contentEdgeFade()
    }

    private func takeVoiceScroll(_ proxy: ScrollViewProxy) {
        guard let anchor = voiceScrollTarget else { return }
        voiceScrollTarget = nil
        withAnimation(KeylyMotion.emphasis) { proxy.scrollTo(anchor, anchor: .top) }
    }

    /// Top of a one-function screen (its header): a model toast scrolls "Voice" back up here.
    static let moduleTopAnchor = "module.top"

    /// Bottom anchor of the module card — snapshot capture uses it to reach the end of the screen.
    static let moduleBottomAnchor = "module.bottom"

    /// Top of the "Layout & typos" screen: layout's card sits right under the header, so "show
    /// layout" means the screen from the top, header included.
    private static let layoutTyposTopAnchor = "layoutTypos.top"

    /// "Layout & typos": one header without a switch, then a card per function, each with its own
    /// switch, shortcut, try-out and "How it works".
    ///
    /// `focus` is the card the screen was opened for: it scrolls there on opening, when the other
    /// card's `NavItem` is chosen with the screen already open, and on a repeated request from a
    /// toast (`layoutTyposScrollRequest`) — the selection does not change then, nothing else would.
    private func layoutTyposScreen(focus: ModuleKind) -> some View {
        ScrollView {
            ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                KeylyScreenHeader(icon: ModuleKind.layoutSwitch.icon,
                                  title: "sidebar.layoutTypos".loc,
                                  subtitle: "layoutTypos.subtitle".loc)
                    .keylyCard()
                    .id(Self.layoutTyposTopAnchor)

                featureCard(.layoutSwitch, hotkeySection: hotKeySection) {
                    ModuleTryOutSection(kind: .layout, isReady: true)
                    Divider().overlay(Theme.Colors.border)
                    LayoutPairSection()
                }
                .id(ModuleKind.layoutSwitch)

                featureCard(.errorFix, hotkeySection: errorFixHotKeySection) {
                    Divider().overlay(Theme.Colors.border)
                    ModuleTryOutSection(kind: .errorFix,
                                        isReady: moduleHasKey(.errorFix),
                                        notReadyReason: "module.tryOut.needsKey".loc)
                }
                .id(ModuleKind.errorFix)
            }
            .onAppear {
                let scroll = ProcessInfo.processInfo.environment["KEYLY_QA_SCROLL"]
                // Delayed: `onAppear` arrives BEFORE the ScrollView knows its content height,
                // and the scroll silently does nothing.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    if scroll == "bottom" {
                        // Capture's "end of the screen": the typo card is the last one.
                        proxy.scrollTo(ModuleKind.errorFix, anchor: .bottom)
                    } else if focus != .layoutSwitch {
                        scrollLayoutTypos(proxy, to: focus)
                    }
                }
            }
            .onChange(of: focus) { _, card in scrollLayoutTypos(proxy, to: card) }
            .onChange(of: layoutTyposScrollRequest) { _, _ in scrollLayoutTypos(proxy, to: focus) }
            }
        }
        .contentEdgeFade()
    }

    private func scrollLayoutTypos(_ proxy: ScrollViewProxy, to card: ModuleKind) {
        withAnimation(KeylyMotion.emphasis) {
            if card == .layoutSwitch {
                proxy.scrollTo(Self.layoutTyposTopAnchor, anchor: .top)
            } else {
                proxy.scrollTo(card, anchor: .top)
            }
        }
    }

    /// A function's card on a shared screen: the switch in the card's own title line, so each
    /// function turns off alone (`module.layout.enabled` / `module.errorFix.enabled`).
    ///
    /// Off, the card's settings dim and stop taking clicks, and a line says why; the title
    /// line stays live — otherwise the function could never be turned back on.
    private func featureCard(_ module: ModuleKind, hotkeySection: some View,
                             @ViewBuilder extra: () -> some View) -> some View {
        let enabled = isModuleEnabled(module)
        return VStack(alignment: .leading, spacing: Theme.Space.l) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(module.title)
                        .font(Theme.Typography.title(15))
                        .foregroundStyle(Theme.Colors.fg)
                    Text(module.subtitle)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.fgMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    // Said plainly: it switches only on the shortcut and never on its own — the same
                    // promise as the README.
                    if module == .layoutSwitch {
                        Text("layout.onlyOnShortcut".loc)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.fgMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 3)
                    }
                    if !enabled {
                        // A reason caption is mandatory: a silent disabled state is not allowed.
                        Text("module.disabled.hint".loc)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.fgMuted)
                            .padding(.top, 3)
                    }
                }
                Spacer(minLength: Theme.Space.m)
                moduleSwitch(module)
            }

            VStack(alignment: .leading, spacing: Theme.Space.l) {
                hotkeySection
                extra()
                Divider().overlay(Theme.Colors.border)
                // Memory by the function's own key: what was folded on its old screen stays folded.
                KeylyHowItWorks(screen: NavItem.module(module).axKey, tips: tips(for: module))
            }
            .opacity(enabled ? 1 : 0.4)
            .disabled(!enabled)
        }
        .keylyCard()
    }

    @ViewBuilder
    func customModuleDetail(id: UUID) -> some View {
        if let binding = bindingForModule(id: id) {
            ScrollView {
                customModuleCard(module: binding)
            }
            .contentEdgeFade()
            // A screen per command: the start choice, the name focus and the editors begin anew.
            .id(id)
        } else {
            Text("module.notFound".loc)
                .foregroundStyle(.secondary)
        }
    }

    /// Module screen header — the same `KeylyScreenHeader` as Settings and Snippets.
    ///
    /// There used to be a SEPARATE copy of the same layout here, and it had already drifted:
    /// the icon lost the border the shared one has. One concept with two implementations
    /// always diverges — the only question is who notices first.
    func moduleHeader(_ module: ModuleKind) -> some View {
        KeylyScreenHeader(icon: module.icon, title: module.title, subtitle: module.subtitle) {
            moduleSwitch(module)
        }
        .keylyCard()
    }

    /// The function's switch and, under it, the warning pill — in a screen header or a card title.
    private func moduleSwitch(_ module: ModuleKind) -> some View {
        VStack(alignment: .trailing, spacing: 5) {
            Toggle("", isOn: moduleEnabledBinding(module))
                .toggleStyle(KeylyToggleStyle())
                .labelsHidden()
                // A bare switch says nothing until pressed — and pressing it unregisters the
                // module's shortcut. Same wording as the custom-module header switch.
                .help(isModuleEnabled(module)
                      ? "modules.custom.toggleOn".loc
                      : "modules.custom.toggleOff".loc)
                // Test identifier comes from the module TYPE, not from its label.
                .accessibilityIdentifier("keyly.module.\(module.axKey).enabled")
                .accessibilityLabel(module.title)
            // Pill ONLY when there is a problem (hotkey/key needed). On/off is already shown by the
            // switch; duplicating "active/off" with a pill is noise and tautology.
            if let warning = moduleWarningText(module) {
                Text(warning)
                    .font(Theme.Typography.mono(9, .semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.Colors.warning.opacity(0.15)))
                    .foregroundStyle(Theme.Colors.warning)
                    .fixedSize()
            }
        }
    }

    /// Whether the module needs a key RIGHT NOW — based on the selected mode, not the module type.
    ///
    /// This used to be an unconditional `module == .errorFix || module == .voiceToText`, and in
    /// on-device mode the app contradicted itself: the "Voice" screen dimmed the picker saying
    /// "the local model does not need a key", while the sidebar at the same moment showed a
    /// "needs setup" dot. The user added a key, the dot went out — and voice stayed silent for
    /// another reason (model not downloaded).
    func moduleNeedsKey(_ module: ModuleKind) -> Bool {
        switch module {
        case .errorFix:
            return true
        case .voiceToText:
            let mode = VoiceRecognitionMode.resolved(stored: UserDefaults.standard.string(forKey: SettingsKeys.voiceRecognitionMode))
            return mode.needsAPIKey
        default:
            return false
        }
    }

    func moduleHasKey(_ module: ModuleKind) -> Bool {
        let context: APIKeyContext = module == .voiceToText ? .voiceToText : .errorFix
        return apiKeyStore.entry(for: apiKeyStore.currentSelection(for: context)) != nil
    }

    /// Warning pill in the header — only when the module is ON but won't work
    /// (no hotkey / no key for an AI module). No pill for on/off — the switch says that.
    /// The Overview's feature rows read the same reason, so the two never word it differently.
    func moduleWarningText(_ module: ModuleKind) -> String? {
        guard isModuleEnabled(module) else { return nil }
        if !moduleHasHotkey(module) { return "module.needs.hotkey".loc }
        // On-device mode without a downloaded model is the same "on but won't work"
        // as a missing key, and it used to be the only case without a pill. "Overview"
        // honestly said "Voice can't start", the user clicked "Open" — and landed on a
        // screen with a silent header and a toggle that looked on.
        if module == .voiceToText, voiceNeedsLocalModel { return "module.needs.model".loc }
        if moduleNeedsKey(module) && !moduleHasKey(module) {
            // Only Claude keys: there IS a key, it just can't recognise speech.
            if module == .voiceToText, apiKeyStore.hasOnlyNonTranscribingKeys {
                return "module.needs.transcribingKey".loc
            }
            return "module.needs.key".loc
        }
        // Voice itself works, but the chosen "Tidy up" level has no processing key — every
        // dictation would end with a "key needed" toast. Said here, before the first dictation.
        if module == .voiceToText, TextPolisher.level.requiresLLM, !processingHasKey {
            return "module.needs.polishKey".loc
        }
        return nil
    }

    /// Card skeleton of a screen with one function (voice, app launcher; the two cards of "Layout &
    /// typos" are `featureCard`). Blocks specific to ONE module do not go here: a layout pair added
    /// here once surfaced on the voice, typo and app launcher screens where it does not belong.
    ///
    /// "How it works" is the shared block (`KeylyHowItWorks`): the product's one expandable header,
    /// open on the first visit to this module's screen and folded after.
    func moduleCardLayout(_ module: ModuleKind, hotkeySection: some View,
                          @ViewBuilder extra: () -> some View = { EmptyView() }) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            hotkeySection
            extra()
            Divider().overlay(Theme.Colors.border)
            KeylyHowItWorks(screen: NavItem.module(module).axKey, tips: tips(for: module))
        }
        .keylyCard()
    }

    /// Whether the module has a hotkey set (for appLauncher — at least one).
    func moduleHasHotkey(_ module: ModuleKind) -> Bool {
        switch module {
        case .layoutSwitch: return customHotKeyData != nil
        case .errorFix: return customHotKeyErrorFixData != nil
        case .voiceToText: return customHotKeyVoiceData != nil
        case .appLauncher: return !appLaunchShortcuts.isEmpty
        }
    }

    func isModuleEnabled(_ module: ModuleKind) -> Bool {
        switch module {
        case .layoutSwitch: return layoutModuleEnabled
        case .errorFix:     return errorFixModuleEnabled
        case .voiceToText:  return voiceModuleEnabled
        case .appLauncher:  return appLauncherModuleEnabled
        }
    }

    /// Master switch binding: writes the flag (@AppStorage → reactive UI) and asks
    /// HotKeyManager to re-register hotkeys.
    func moduleEnabledBinding(_ module: ModuleKind) -> Binding<Bool> {
        let base: Binding<Bool>
        switch module {
        case .layoutSwitch: base = $layoutModuleEnabled
        case .errorFix:     base = $errorFixModuleEnabled
        case .voiceToText:  base = $voiceModuleEnabled
        case .appLauncher:  base = $appLauncherModuleEnabled
        }
        return Binding(
            get: { base.wrappedValue },
            set: { newValue in
                base.wrappedValue = newValue
                NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
            }
        )
    }

    /// "Active" = enabled by the master switch AND has a hotkey.
    func isModuleActive(_ module: ModuleKind) -> Bool {
        isModuleEnabled(module) && moduleHasHotkey(module)
    }

    /// Sidebar dot state. The rule lives in the pure `ModuleAttention` and is covered by
    /// tests: two different states used to merge into one dot with one caption.
    func moduleAttention(_ module: ModuleKind) -> ModuleAttention {
        ModuleAttention.resolve(isEnabled: isModuleEnabled(module),
                                hasBlocker: moduleWarningText(module) != nil)
    }

    func reportSizeIfNeeded(_ size: CGSize) {
        guard size != lastReportedSize else { return }
        lastReportedSize = size
        onSizeChange?(size)
    }
}

/// RU↔EN layout pair. The pair is stored EXPLICITLY because the old "next in cycle"
/// switching with three or more installed layouts sent the system to a foreign source:
/// the text was converted, but the layout ended up wrong.
private struct LayoutPairSection: View {
    /// Read only to redraw on a change. The pair lives in `KeyboardLayoutService`, outside SwiftUI,
    /// and the shared picker draws its value from the binding: without this a choice would not show
    /// until the next redraw, nor would the swap when one side takes the other side's layout.
    @AppStorage(KeyboardLayoutService.pairKey) private var storedPair: Data?

    var body: some View {
        let _ = storedPair
        let layouts = KeyboardLayoutService.availableLayouts()
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionLabel(text: "layout.pair".loc)
            if layouts.count < 2 {
                // One layout — nothing to switch, and a picker would only confuse.
                Text("layout.pair.needTwo".loc)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fgMuted)
            } else {
                row(title: "layout.pair.latin".loc, layouts: layouts, isLatinSide: true)
                row(title: "layout.pair.cyrillic".loc, layouts: layouts, isLatinSide: false)
            }
        }
    }

    /// The shared dropdown (`KeylyMenuPicker`), not the system `Picker`: that one is a light control
    /// with up-down arrows in a dark window, and it was one of four dropdown looks.
    private func row(title: String, layouts: [(id: String, name: String)], isLatinSide: Bool) -> some View {
        HStack {
            Text(title)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.Colors.fg)
            Spacer(minLength: Theme.Space.m)
            KeylyMenuPicker(field: title, selection: Binding(
                get: {
                    let pair = KeyboardLayoutService.pair
                    return (isLatinSide ? pair?.enSourceID : pair?.ruSourceID) ?? ""
                },
                set: { newID in
                    guard let current = KeyboardLayoutService.pair else { return }
                    // Picked the same layout as the other side → SWAP THE SIDES instead of silently
                    // ignoring: the user clearly wants this layout here, and a pair of two identical
                    // sides is impossible (there would be nothing to switch to).
                    let updated: KeyboardLayoutPair? = isLatinSide
                        ? (newID == current.ruSourceID
                            ? KeyboardLayoutPair(enSourceID: newID, ruSourceID: current.enSourceID)
                            : KeyboardLayoutPair(enSourceID: newID, ruSourceID: current.ruSourceID))
                        : (newID == current.enSourceID
                            ? KeyboardLayoutPair(enSourceID: current.ruSourceID, ruSourceID: newID)
                            : KeyboardLayoutPair(enSourceID: current.enSourceID, ruSourceID: newID))
                    if let updated { KeyboardLayoutService.pair = updated }
                }
            ), options: layouts.map { (value: $0.id, title: $0.name) })
        }
    }
}
