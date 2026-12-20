import SwiftUI

/// Overview "by tasks" — only what works and what is left to set up: header, stats, "First steps" while something is left, "Readiness" only for breakages, a
/// compact list of features with where each one stands, and "More" — undo, palette, cheatsheet.
/// The big table of every module with switches is gone: switches live on the screens themselves.
extension OnboardingView {
    /// Anchor of the "More" section, the bottom of the screen: snapshot capture and the "more below"
    /// hint scroll to it.
    static let overviewBottomAnchor = "overview.bottom"
    /// The content's own coordinate space: the "More" section reports its top in it, the same space
    /// the scroll's visible rect is measured in.
    static let overviewContentSpace = "overview.content"

    var overviewContent: some View {
        OverviewSettingsReader { firstStepsHidden, layoutTriedFlag in
            overviewScroll(firstStepsHidden: firstStepsHidden, layoutTriedFlag: layoutTriedFlag)
        }
    }

    private func overviewScroll(firstStepsHidden: Binding<Bool>, layoutTriedFlag: Bool) -> some View {
        let steps = firstStepsInput(layoutTriedFlag: layoutTriedFlag)
        // A tool run (demo, capture) never reads the Keychain, so its list is "unknown" by design —
        // the card must still show there. A real run with the Keychain unread or unreadable must not:
        // its "Add key" would offer a key that can't be saved until the list is known.
        let showsFirstSteps = FirstSteps.showsCard(steps, hidden: firstStepsHidden.wrappedValue,
                                                   keysUnknown: apiKeyStore.keysUnknown && !AppRunMode.isToolRun)
        let retiresFirstSteps = FirstSteps.retiresCard(steps, hidden: firstStepsHidden.wrappedValue,
                                                       keysKnown: !apiKeyStore.keysUnknown)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    // The chip says "all set" only when nothing is open at all — neither a breakage
                    // nor a first step: "all set" above "1 / 3" would contradict the card under it.
                    dashboardHeader(allSet: readinessItems.isEmpty && !showsFirstSteps)
                    // Stats go RIGHT under the header.
                    statsBlock
                    if showsFirstSteps {
                        firstStepsCard(steps, hidden: firstStepsHidden)
                            .transition(Self.readinessCollapse)
                    }
                    // Readiness ABOVE the changelog. The two blocks collide exactly in the update
                    // scenario: "What's new" is shown once per version, and system permissions most
                    // often drop after the .app is replaced — so the person whose shortcuts went
                    // silent would read the changelog first.
                    if !readinessItems.isEmpty {
                        setupChecklist
                            .transition(Self.readinessCollapse)
                    }
                    whatsNewCard
                    featuresCard
                }
                .coordinateSpace(.named(Self.overviewContentSpace))
                // Rows and cards leave by collapsing, not by a jump. The permission state is polled
                // once a second, so the change arrives without `withAnimation`: an ungranted row
                // vanished in one frame and everything below leapt up under the eyes of someone
                // just back from System Settings. A step turning done, or the model finishing, the same.
                .animation(KeylyMotion.emphasis, value: readinessItems)
                .animation(KeylyMotion.emphasis, value: FirstSteps.remaining(steps))
                .animation(KeylyMotion.emphasis, value: showsFirstSteps)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                // Bottom only: the top margin is the window's one `contentMargins`, the same for all
                // screens — a top inset here made the page jump when switching sections.
                .padding(.bottom, Theme.Space.xs)
                // All done for the first time — the card retires for good (`FirstSteps.retiresCard`).
                // On appearing too: the last step may have been done on another screen.
                .onChange(of: retiresFirstSteps, initial: true) { _, retires in
                    if retires { firstStepsHidden.wrappedValue = true }
                }
                // Capturing the bottom of the screen: only `qa-capture.sh` sets the variable.
                .onAppear {
                    guard ProcessInfo.processInfo.environment["KEYLY_QA_SCROLL"] == "bottom" else { return }
                    // Delayed: `onAppear` arrives BEFORE the ScrollView knows its content height,
                    // and an immediate scroll silently did nothing.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        proxy.scrollTo(Self.overviewBottomAnchor, anchor: .bottom)
                    }
                }
            }
            // No scroll bar: the edge fade tells that the screen
            // continues below the edge — and only while it does.
            .scrollIndicators(.hidden)
            .contentEdgeFade()
            // The fade says "something is below", not WHAT. Undo, palette and cheatsheet have no
            // other door on this screen, so when "More" is below the edge it is named.
            .modifier(OverviewMoreBelowHint {
                withAnimation(KeylyMotion.emphasis) {
                    proxy.scrollTo(Self.overviewBottomAnchor, anchor: .bottom)
                }
            })
        }
    }

    // MARK: - State

    private var needsAccessibility: Bool { !hasAccessibilityAccess || qaAllPermissionsMissing }

    /// The microphone matters only while dictation is on. Someone who switched voice off, or whose
    /// Mac has no microphone, must not carry a permanent warning about it.
    private var needsMic: Bool {
        qaAllPermissionsMissing || qaFlag("KEYLY_QA_NO_MIC")
            || (!hasMicrophoneAccess && isModuleEnabled(.voiceToText))
    }

    /// Captures the "NOTHING granted" state. On the developer machine all permissions are
    /// granted, and the card with every permission row never appeared in any capture.
    private var qaAllPermissionsMissing: Bool { qaFlag("KEYLY_QA_NO_PERMISSIONS") }

    /// Capture-only states (`qa-capture.sh`): on the developer machine they never happen by
    /// themselves, and a row no frame shows ships unseen. Always `false` outside DEBUG.
    private func qaFlag(_ name: String) -> Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment[name] == "1"
        #else
        return false
        #endif
    }

    /// Keys that EXIST and return errors. A missing key is not a breakage — it is a first step; but
    /// for someone whose setup has worked for months, what breaks is exactly the configured part.
    private var brokenKeys: [APIKeyEntry] {
        // Only REAL key failures. Being offline is not the key's fault.
        apiKeyStore.keys.filter {
            if case .failure(let why) = validationStatus[$0.id] ?? .unknown {
                return why != .offline
            }
            return false
        }
    }

    /// Dead event tap: permission granted, but keystrokes do not arrive. Checked ACTUALLY (the tap
    /// itself and the mask the system granted it), which is why there is no separate "Input
    /// Monitoring" row: the dead-tap row names that list when it is the cause.
    private var tapIsDead: Bool { tapAlarm || qaFlag("KEYLY_QA_DEAD_TAP") }

    /// What "Readiness" shows: ONLY breakages — something that worked, or must work, and doesn't.
    /// What is simply not set up yet (no key, no model) is a first step, not a breakage.
    private var readinessItems: [ReadinessItem] {
        var items: [ReadinessItem] = []
        if needsAccessibility { items.append(.accessibility) }
        if needsMic { items.append(.microphone) }
        items += brokenKeys.map { .brokenKey($0.id) }
        if tapIsDead { items.append(.deadTap) }
        return items
    }

    /// How a row — and a card — leaves: it folds up and fades, so what is below slides up instead of
    /// jumping (same recipe as the "How it works" section).
    static let readinessCollapse: AnyTransition = .opacity.combined(with: .move(edge: .top))

    private func firstStepsInput(layoutTriedFlag: Bool) -> FirstStepsInput {
        FirstStepsInput(
            layoutTried: FirstSteps.layoutTried(flag: layoutTriedFlag,
                                                layoutSwitches: statsStore.value(.layoutSwitches, period: .allTime)),
            voiceIsLocal: !voiceUsesCloud,
            // Files on disk, not "loaded in memory": memory is empty after every launch.
            localModelReady: localModelUsable,
            hasRecognitionKey: moduleHasKey(.voiceToText),
            hasAnyAIKey: apiKeyStore.hasAnyKey,
            voiceEnabled: isModuleEnabled(.voiceToText),
            micMissing: needsMic)
    }

    // MARK: - Header

    func dashboardHeader(allSet: Bool) -> some View {
        HStack(spacing: Theme.Space.m) {
            // One accent, and only for action, not decoration: a quiet surface with a hairline.
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.Colors.surfaceHover)
                .frame(width: 40, height: 40)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                        .stroke(Theme.Colors.borderStrong, lineWidth: 1)
                )
                .overlay(
                    Image(systemName: "command")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Theme.Colors.fg)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text("Keyly")
                    .font(Theme.Typography.display(20))
                    .foregroundStyle(Theme.Colors.fg)
                Text("overview.tagline".loc)
                    .font(Theme.Typography.mono(11))
                    .foregroundStyle(Theme.Colors.fgDim)
            }
            Spacer()
            statusPill(allSet: allSet)
        }
        .keylyCard()
    }

    private func statusPill(allSet ok: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
            Text(ok ? "overview.ready".loc : "overview.needsSetup".loc)
                .font(Theme.Typography.mono(10, .semibold))
        }
        // A quiet chip of the same shape in both states; the STATE is carried by the glyph color,
        // not the fill — otherwise "all set" would be louder than the product name.
        .foregroundStyle(ok ? Theme.Colors.success : Theme.Colors.warning)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        // `.circular` + `strokeBorder`, as the switch track (`KeylyToggleStyle`): the default capsule's
        // outline grows flat "ears" at both round ends on this macOS.
        .background(
            Capsule(style: .circular)
                .fill(Theme.Colors.surfaceHover)
                .overlay(Capsule(style: .circular).strokeBorder(Theme.Colors.border, lineWidth: 1))
        )
    }

    // MARK: - First steps

    private func firstStepsCard(_ steps: FirstStepsInput, hidden: Binding<Bool>) -> some View {
        FirstStepsCard(
            input: steps,
            layoutShortcut: customHotKey?.description,
            onlyNonTranscribingKeys: apiKeyStore.hasOnlyNonTranscribingKeys,
            // The layout screen has the try-out field: the word can be typed right there.
            onTryLayout: { selection = .module(.layoutSwitch) },
            onAddRecognitionKey: { openAddKeySheet(provider: .openai, context: .voiceToText) },
            // No context: the store's own rule puts the first key into typo correction.
            onAddAIKey: { openAddKeySheet(provider: .openai, context: nil) },
            onHide: { withAnimation(KeylyMotion.emphasis) { hidden.wrappedValue = true } })
    }

    // MARK: - Readiness

    /// "What's new" after an update. Shown ONCE per version and dismissed with a click:
    /// a card that comes back after every launch is an ad you cannot get rid of.
    @ViewBuilder
    var whatsNewCard: some View {
        if showWhatsNew {
            // On the grid of the cards around it: the rows' 14pt inset, the icon in their 20pt icon
            // column, so the title and the text under it start where every row title does.
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Colors.accent)
                        .frame(width: 20)
                    Text("whatsNew.title".loc(appVersionString()))
                        .font(Theme.Typography.bodyEmphasis)
                        .foregroundStyle(Theme.Colors.fg)
                    Spacer(minLength: Theme.Space.m)
                    Button {
                        dismissWhatsNew()
                    } label: {
                        Image(systemName: "xmark")
                            .iconHitArea("whatsNew.dismiss".loc)
                    }
                    .buttonStyle(.keylyBorderless)
                    .foregroundStyle(Theme.Colors.fgDim)
                }
                Text("whatsNew.body".loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 20 + Theme.Space.m)
            }
            .padding(.horizontal, 14)
            .keylyCard()
        }
    }

    func dismissWhatsNew() {
        seenVersion = WhatsNew.versionToRemember(currentVersion: appVersionString())
        showWhatsNew = false
    }

    var setupChecklist: some View {
        let items = readinessItems
        return VStack(alignment: .leading, spacing: 0) {
            sectionHead("overview.checklist".loc, "")
            // Each item is its own row and leaves on its own once fixed.
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                readinessRow(item, showsSeparator: index < items.count - 1)
                    .transition(Self.readinessCollapse)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .keylyCard()
    }

    @ViewBuilder
    private func readinessRow(_ item: ReadinessItem, showsSeparator: Bool) -> some View {
        switch item {
        case .accessibility:
            ReadinessRowView(icon: "lock.shield", title: "overview.check.ax".loc,
                             hint: "overview.check.ax.hint".loc,
                             action: "common.open".loc, showsSeparator: showsSeparator) {
                AccessibilityPermission.openAccessibilitySettings()
                _ = AccessibilityPermission.ensurePermission(prompt: true)
            }
        case .microphone:
            // Not asked yet — the system dialog; refused — the Microphone pane of System Settings
            // (`ensurePermission` decides). Only on a press: launch asks for nothing.
            ReadinessRowView(icon: "mic", title: "overview.check.mic".loc,
                             hint: "overview.check.mic.hint".loc,
                             action: (MicrophonePermission.canAsk ? "common.allow" : "common.open").loc,
                             showsSeparator: showsSeparator) {
                MicrophonePermission.ensurePermission(prompt: true) { granted in
                    hasMicrophoneAccess = granted
                }
            }
        case .brokenKey(let id):
            // A BROKEN key is configured and relied on — silence about it leaves the person
            // guessing why a function stopped answering. It is fixed in the keys section.
            if let key = apiKeyStore.keys.first(where: { $0.id == id }) {
                ReadinessRowView(icon: "key.slash", title: "overview.check.brokenKey".loc(key.name),
                                 hint: "overview.check.brokenKey.hint".loc,
                                 action: "common.open".loc, showsSeparator: showsSeparator) {
                    selection = .keys
                }
            }
        case .deadTap:
            // What the row says and does — `TapDeadReadinessRow`. Always the last item, so it needs
            // no separator under it.
            TapDeadReadinessRow(keysStripped: tapKeysStripped)
        }
    }

    // MARK: - Features

    /// One row per section on the left, each saying where it stands: "working" with its shortcut, or
    /// "set up: <reason>" — the same reason the section's own header names. A click opens the section.
    private var featuresCard: some View {
        let features = overviewFeatures
        return VStack(alignment: .leading, spacing: Theme.Space.xl) {
            VStack(alignment: .leading, spacing: 0) {
                sectionHead("overview.section.features".loc, "")
                ForEach(Array(features.enumerated()), id: \.element.id) { index, feature in
                    featureRow(feature, isLast: index == features.count - 1)
                }
            }
            moreSection
                .id(Self.overviewBottomAnchor)
                .background(GeometryReader { geo in
                    Color.clear.preference(key: OverviewMoreTopKey.self,
                                           value: geo.frame(in: .named(Self.overviewContentSpace)).minY)
                })
        }
        .keylyCard()
    }

    /// Each row's verdict is `FeatureRowStatus`: it also hears "Readiness" — no Accessibility, dead
    /// key presses, no microphone, a broken key — so a row never says "working" under a card that
    /// says otherwise.
    private var overviewFeatures: [OverviewFeature] {
        let shared = FeatureRowStatus.sharedBreakage(noAccess: needsAccessibility, keysNotArriving: tapIsDead)
        let micMissing = needsMic
        let moduleIds = customModules.map(\.id)
        // The functions behind "functions that use it are silent" of each broken-key row.
        let broken = FeatureRowStatus.keyBreakage(
            uses: brokenKeys.flatMap { apiKeyStore.uses(of: $0.id, customModuleIds: moduleIds) },
            voiceInCloud: voiceUsesCloud, processingUsesAI: TextPolisher.level.requiresLLM,
            enabledCommands: Set(customModules.filter(\.isEnabled).map(\.id)))
        func status(_ parts: [FeatureRowStatus.Part], isEmpty: Bool = false) -> FeatureRowStatus {
            FeatureRowStatus.resolve(parts, isEmpty: isEmpty, shared: shared, microphoneMissing: micMissing)
        }
        return [
            // Each row is named as its section on the left — the same catalog key.
            OverviewFeature(id: "layoutTypos", title: "sidebar.layoutTypos".loc, icon: "keyboard",
                            count: nil, target: .module(.layoutSwitch),
                            state: status([builtInPart(.layoutSwitch),
                                           builtInPart(.errorFix, keyBroken: broken.errorFix)])),
            OverviewFeature(id: "voice", title: ModuleKind.voiceToText.title, icon: ModuleKind.voiceToText.icon,
                            count: nil, target: .module(.voiceToText),
                            state: status([builtInPart(.voiceToText, keyBroken: broken.voice)])),
            OverviewFeature(id: "commands", title: "sidebar.commands".loc, icon: "sparkles",
                            count: customModules.count, target: .commands,
                            state: status([commandsPart(keyBroken: broken.commands)],
                                          isEmpty: customModules.isEmpty)),
            OverviewFeature(id: "snippets", title: "sidebar.snippets".loc, icon: "text.badge.plus",
                            count: snippets.count, target: .snippets,
                            state: status([FeatureRowStatus.Part(name: "sidebar.snippets".loc,
                                                                 isEnabled: snippets.contains(where: \.isEnabled))],
                                          isEmpty: snippets.isEmpty)),
            OverviewFeature(id: "appLauncher", title: ModuleKind.appLauncher.title, icon: ModuleKind.appLauncher.icon,
                            count: appLaunchShortcuts.count, target: .module(.appLauncher),
                            state: status([builtInPart(.appLauncher)])),
        ]
    }

    /// A built-in module as a part of its row; the reason is the module screen's header pill — one
    /// reason, one wording.
    private func builtInPart(_ module: ModuleKind, keyBroken: Bool = false) -> FeatureRowStatus.Part {
        FeatureRowStatus.Part(name: partName(of: module), isEnabled: isModuleEnabled(module),
                              reason: moduleWarningText(module), shortcut: shortcut(of: module),
                              usesMicrophone: module == .voiceToText, keyBroken: keyBroken)
    }

    /// How "Layout & typos" names the half that doesn't work while the other one does.
    private func partName(of module: ModuleKind) -> String {
        switch module {
        case .layoutSwitch: return "overview.feature.part.layout".loc
        case .errorFix:     return "overview.feature.part.typos".loc
        // A row of one part never names it.
        case .voiceToText, .appLauncher: return module.title
        }
    }

    private func shortcut(of module: ModuleKind) -> String? {
        switch module {
        case .layoutSwitch: return customHotKey?.description
        case .errorFix:     return customHotKeyErrorFix?.description
        case .voiceToText:  return customHotKeyVoice?.description
        // Each app has its own shortcut — there is no one to show.
        case .appLauncher:  return nil
        }
    }

    /// All commands as one part. The same reason as the sidebar dot of a command (`ModuleAttention`):
    /// a command is a model request, so a missing key comes first, then a missing shortcut.
    private func commandsPart(keyBroken: Bool) -> FeatureRowStatus.Part {
        let on = customModules.filter(\.isEnabled)
        let hasKey: (CustomAIModule) -> Bool = {
            apiKeyStore.entry(for: apiKeyStore.currentSelection(for: .customModule($0.id))) != nil
        }
        let reason: String?
        if !on.allSatisfy(hasKey) {
            reason = "module.needs.key".loc
        } else if on.contains(where: { $0.hotKey == nil }) {
            reason = "module.needs.hotkey".loc
        } else {
            reason = nil
        }
        return FeatureRowStatus.Part(name: "sidebar.commands".loc, isEnabled: !on.isEmpty, reason: reason,
                                     keyBroken: keyBroken)
    }

    private func featureRow(_ feature: OverviewFeature, isLast: Bool) -> some View {
        Button { selection = feature.target } label: {
            KeylyRow(trailingWidth: ReadinessRowView.trailingWidth, showsSeparator: !isLast) {
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: feature.icon)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.fgMuted)
                        .frame(width: 20)
                    Text(feature.title)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.fg)
                    // The same number as the sidebar's counter next to the section.
                    if let count = feature.count, count > 0 {
                        Text("\(count)")
                            .font(Theme.Typography.mono(10))
                            .foregroundStyle(Theme.Colors.fgDim)
                    }
                }
            } trailing: {
                HStack(spacing: Theme.Space.s) {
                    featureStatus(feature.state)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.Colors.fgDim)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier("keyly.overview.feature.\(feature.id)")
    }

    @ViewBuilder
    private func featureStatus(_ state: FeatureRowStatus) -> some View {
        switch state {
        case .works(let shortcuts):
            Text("overview.feature.works".loc)
                .font(Theme.Typography.mono(10))
                .foregroundStyle(Theme.Colors.fgDim)
            ForEach(shortcuts, id: \.self) { HotkeyChip(text: $0) }
        case .partly(let shortcuts, let part, let blocker):
            // The working half keeps its shortcut, in the title's order; only the other half is a
            // warning. No "working" word: the row as a whole is not.
            ForEach(shortcuts, id: \.self) { HotkeyChip(text: $0) }
            featureWarning("overview.feature.partReason".loc(part, blockerText(blocker)))
        case .setup(let blocker):
            // A refused key is nothing to set up — it is set and does not work, as "Readiness" says.
            featureWarning((blocker == .keyBroken ? "overview.feature.broken" : "overview.feature.setup")
                .loc(blockerText(blocker)))
        case .broken(let breakage):
            featureWarning("overview.feature.broken".loc(breakage == .noAccess
                ? "overview.feature.reason.noAccess".loc
                : "overview.feature.reason.keysNotArriving".loc))
        case .off:
            Text("overview.feature.off".loc)
                .font(Theme.Typography.mono(10))
                .foregroundStyle(Theme.Colors.fgDim)
        case .none:
            Text("overview.feature.none".loc)
                .font(Theme.Typography.mono(10))
                .foregroundStyle(Theme.Colors.fgDim)
        }
    }

    private func blockerText(_ blocker: FeatureRowStatus.Blocker) -> String {
        switch blocker {
        case .noMicrophone:        return "overview.feature.reason.mic".loc
        case .keyBroken:           return "overview.feature.reason.keyBroken".loc
        case .setting(let reason): return reason
        }
    }

    private func featureWarning(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typography.mono(10))
            .foregroundStyle(Theme.Colors.warning)
            .lineLimit(1)
    }

    // MARK: - More

    /// Undo, snippet palette and cheatsheet — three shortcuts that belong to no section. Without
    /// them NOT A SINGLE word on this screen led to these shortcuts. The rows LEAD to Settings, where
    /// they have their own card right under "General".
    private var moreSection: some View {
        let rows: [(id: String, title: String, icon: String, combo: KeyCombo?)] = [
            ("undo", "menu.undo", "arrow.uturn.backward", decodeCombo(customHotKeyUndoData)),
            ("palette", "cheatsheet.palette", "square.grid.2x2", decodeCombo(customHotKeyPaletteData)),
            ("cheatsheet", "settings.globalHotkeys.cheatsheet", "questionmark.circle",
             decodeCombo(customHotKeyCheatsheetData)),
        ]
        // The same shared breakage the Functions rows hear: without Accessibility or with key presses
        // not arriving these shortcuts are silent too, so their rows say so instead of showing a chip.
        let broken = FeatureRowStatus.sharedBreakage(noAccess: needsAccessibility, keysNotArriving: tapIsDead)
            .map { "overview.feature.broken".loc($0 == .noAccess
                ? "overview.feature.reason.noAccess".loc
                : "overview.feature.reason.keysNotArriving".loc) }
        return VStack(alignment: .leading, spacing: 0) {
            sectionHead("overview.section.more".loc,
                        "overview.count.withShortcut".loc(rows.filter { $0.combo != nil }.count, rows.count))
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                cheatRow(.settings, row.title.loc, row.icon, row.combo?.description,
                         warning: row.combo == nil ? nil : broken, isLast: index == rows.count - 1)
                    .accessibilityIdentifier("keyly.overview.more.\(row.id)")
            }
        }
    }

    /// Section label + counter on the right, on the rows' 14pt inset: without it the counter stuck
    /// out past the trailing column of the rows, and the right edge read as a staircase.
    private func sectionHead(_ title: String, _ counter: String) -> some View {
        HStack {
            SectionLabel(text: title)
            Spacer(minLength: Theme.Space.m)
            Text(counter)
                .font(Theme.Typography.mono(10))
                .foregroundStyle(Theme.Colors.fgDim)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, Theme.Space.s)
    }

    private func cheatRow(_ item: NavItem, _ title: String, _ icon: String, _ hotkey: String?,
                          warning: String? = nil, isLast: Bool) -> some View {
        Button { selection = item } label: {
            KeylyRow(trailingWidth: ReadinessRowView.trailingWidth, showsSeparator: !isLast) {
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: icon)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.fgMuted)
                        .frame(width: 20)
                    Text(title)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.fg)
                }
            } trailing: {
                HStack(spacing: Theme.Space.s) {
                    if let warning {
                        featureWarning(warning)
                    } else if let hotkey {
                        HotkeyChip(text: hotkey)
                    } else {
                        Text("overview.chip.unset".loc)
                            .font(Theme.Typography.mono(10))
                            .foregroundStyle(Theme.Colors.fgDim)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.Colors.fgDim)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }

    // MARK: - Stats

    /// A QUIET row of four numbers, no tiles and no period switch: the block stays high on the
    /// screen but stops being its loudest element. Captions name EVENTS, not items.
    var statsBlock: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.l) {
            // Captions are pluralized by number (Russian has three forms).
            ForEach(UsageMetric.allCases, id: \.self) { metric in
                statItem(metric)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.xs)
    }

    /// Number and caption on ONE line, small mono.
    private func statItem(_ metric: UsageMetric) -> some View {
        let value = statsStore.value(metric, period: .allTime)
        let label = metric.label(for: value, language: languageManager.effective)
        return HStack(spacing: 5) {
            Text(formatted(value))
                .font(Theme.Typography.mono(11, .semibold))
                .foregroundStyle(Theme.Colors.fgMuted)
            Text(label)
                .font(Theme.Typography.mono(10))
                .foregroundStyle(Theme.Colors.fgDim)
        }
        .fixedSize()
    }

    /// Thousands are separated by a thin space: "3 480" reads at a glance, "3480" does not.
    private func formatted(_ value: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "\u{2009}"
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

// MARK: - Types

/// A "Readiness" item — a breakage, one row each.
private enum ReadinessItem: Hashable {
    case accessibility, microphone, brokenKey(UUID), deadTap
}

/// A row of the features list.
private struct OverviewFeature {
    let id: String
    let title: String
    let icon: String
    let count: Int?
    let target: NavItem
    let state: FeatureRowStatus
}

/// Two settings the Overview reacts to live. An extension of the window can't hold `@AppStorage`,
/// and a value read straight from UserDefaults would not redraw the screen when "Hide" is pressed
/// or the first layout switch lands.
private struct OverviewSettingsReader<Content: View>: View {
    @AppStorage(SettingsKeys.firstStepsHidden) private var firstStepsHidden = false
    @AppStorage(SettingsKeys.layoutTried) private var layoutTried = false
    @ViewBuilder let content: (_ firstStepsHidden: Binding<Bool>, _ layoutTried: Bool) -> Content

    var body: some View {
        content($firstStepsHidden, layoutTried)
    }
}

/// The top of the "More" section in the content's coordinate space.
private struct OverviewMoreTopKey: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

/// A caption over the bottom edge while the "More" section is below it — "below: undo,
/// palette, cheatsheet", a click scrolls there. Gone as soon as the section's title is on screen,
/// so on a short Overview it never appears.
private struct OverviewMoreBelowHint: ViewModifier {
    let onTap: () -> Void
    @State private var moreTop: CGFloat?
    @State private var visibleBottom: CGFloat = .infinity

    /// The section's title row must be visible, not just its top pixel.
    private var isBelow: Bool {
        guard let moreTop else { return false }
        return moreTop + 28 > visibleBottom
    }

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(OverviewMoreTopKey.self) { moreTop = $0 }
            // The visible rect is in the content's coordinates — the same ones the section reports in.
            .onScrollGeometryChange(for: CGFloat.self) { $0.visibleRect.maxY } action: { _, bottom in
                visibleBottom = bottom
            }
            .overlay(alignment: .bottom) {
                if isBelow {
                    Button(action: onTap) {
                        HStack(spacing: 6) {
                            Text("overview.moreBelow".loc)
                                .font(Theme.Typography.caption)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(Theme.Colors.fgMuted)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .circular)
                                .fill(Theme.Colors.surfaceHover)
                                .overlay(Capsule(style: .circular).strokeBorder(Theme.Colors.border, lineWidth: 1))
                        )
                        .contentShape(Capsule(style: .circular))
                    }
                    .buttonStyle(PressableButtonStyle())
                    .padding(.bottom, Theme.Space.s)
                    .accessibilityIdentifier("keyly.overview.moreBelow")
                    .transition(.opacity)
                }
            }
            .animation(KeylyMotion.standard, value: isBelow)
    }
}

// MARK: - First steps card

/// The "First steps" card: what already works and what is left —
/// until everything is done or hidden. Done steps stay as a tick with a caption: the card answers
/// "what already works" too. A view of its own, so the QA catalog draws the card the screen shows.
///
/// Voice by method only — a local pick stays local, a cloud pick doesn't need the model: local — the ready model row with
/// "Download model" and its progress, never a key; cloud — a recognition key, never the model.
struct FirstStepsCard: View {
    let input: FirstStepsInput
    /// The layout shortcut as keycap glyphs; `nil` — not set.
    var layoutShortcut: String?
    /// Cloud voice with only Anthropic keys: there IS a key, it just can't recognise speech.
    var onlyNonTranscribingKeys = false
    /// QA: the local model row in a frozen state.
    var localModelFixture: LocalModelState? = nil
    var onTryLayout: () -> Void = {}
    var onAddRecognitionKey: () -> Void = {}
    var onAddAIKey: () -> Void = {}
    var onHide: () -> Void = {}
    /// QA capture: "Hide" drawn as text (`ImageRenderer` draws a `.borderless` button as a yellow box).
    var snapshot = false

    var body: some View {
        let steps = FirstSteps.steps(input)
        let done = steps.filter { FirstSteps.isDone($0, input) }.count
        VStack(alignment: .leading, spacing: 0) {
            header(done: done, total: steps.count)
            ForEach(Array(steps.enumerated()), id: \.element) { index, step in
                row(step, showsSeparator: index < steps.count - 1)
                    .accessibilityIdentifier("keyly.overview.firstSteps.\(step)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .keylyCard()
    }

    private func header(done: Int, total: Int) -> some View {
        HStack(spacing: Theme.Space.m) {
            SectionLabel(text: "overview.firstSteps.title".loc)
            Spacer(minLength: Theme.Space.m)
            Text("\(done) / \(total)")
                .font(Theme.Typography.mono(10))
                .foregroundStyle(Theme.Colors.fgDim)
            if snapshot {
                Text("overview.firstSteps.hide".loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
            } else {
                Button("overview.firstSteps.hide".loc, action: onHide)
                    .buttonStyle(.keylyBorderless)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    // What hiding costs and where the same things live afterwards.
                    .help("overview.firstSteps.hide.help".loc)
                    .accessibilityIdentifier("keyly.overview.firstSteps.hide")
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, Theme.Space.s)
    }

    @ViewBuilder
    private func row(_ step: FirstStep, showsSeparator: Bool) -> some View {
        if FirstSteps.isDone(step, input) {
            OverviewTwoLineRow(icon: "checkmark.circle.fill", iconTint: Theme.Colors.success,
                               title: title(of: step), hint: doneHint(of: step),
                               showsSeparator: showsSeparator) {
                Text("overview.firstSteps.done".loc)
                    .font(Theme.Typography.mono(10))
                    .foregroundStyle(Theme.Colors.fgDim)
            }
            .accessibilityElement(children: .combine)
        } else {
            // A group, so the step's identifier names the row and its button stays reachable.
            todoRow(step, showsSeparator: showsSeparator)
                .accessibilityElement(children: .contain)
        }
    }

    @ViewBuilder
    private func todoRow(_ step: FirstStep, showsSeparator: Bool) -> some View {
        switch step {
        case .layout:
            ReadinessRowView(icon: "keyboard", title: title(of: step), hint: layoutHint,
                             action: "overview.firstSteps.layout.try".loc,
                             iconTint: Theme.Colors.fgMuted, showsSeparator: showsSeparator,
                             perform: onTryLayout)
        case .voice where input.voiceIsLocal:
            ReadinessLocalModelRow(fixture: localModelFixture, title: title(of: step),
                                   iconTint: Theme.Colors.fgMuted, showsSeparator: showsSeparator)
        case .voice:
            ReadinessRowView(icon: "mic", title: title(of: step),
                             hint: (onlyNonTranscribingKeys ? "overview.check.voiceMode.hint.transcribingKey"
                                                            : "overview.check.voiceMode.hint").loc,
                             action: "overview.firstSteps.voice.addKey".loc,
                             iconTint: Theme.Colors.fgMuted, showsSeparator: showsSeparator,
                             perform: onAddRecognitionKey)
        case .aiKey:
            ReadinessRowView(icon: "key", title: title(of: step),
                             hint: "overview.firstSteps.aiKey.todo".loc,
                             action: "keys.picker.add".loc,
                             iconTint: Theme.Colors.fgMuted, showsSeparator: showsSeparator,
                             perform: onAddAIKey)
        }
    }

    private func title(of step: FirstStep) -> String {
        switch step {
        case .layout: return "module.layoutSwitch.title".loc
        case .voice:  return "module.voiceToText.title".loc
        case .aiKey:  return "overview.firstSteps.aiKey".loc
        }
    }

    private func doneHint(of step: FirstStep) -> String {
        switch step {
        case .layout: return "overview.firstSteps.layout.doneHint".loc
        case .voice:
            if input.micMissing { return "overview.firstSteps.voice.doneNoMic".loc }
            return (input.voiceIsLocal ? "overview.firstSteps.voice.doneLocal"
                                       : "overview.firstSteps.voice.doneCloud").loc
        case .aiKey:  return "overview.firstSteps.aiKey.doneHint".loc
        }
    }

    /// The wizard's own example word ("ghbdtn" → "привет", the reverse in English) with the real
    /// shortcut; with no shortcut the step can't be tried, and the hint says where it is set.
    private var layoutHint: String {
        guard let layoutShortcut else { return "overview.firstSteps.layout.noShortcut".loc }
        return "overview.firstSteps.layout.todo".loc("wizard.hello.layout.before".loc, layoutShortcut,
                                                     "wizard.hello.layout.after".loc)
    }
}
