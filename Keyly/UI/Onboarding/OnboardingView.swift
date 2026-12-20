import SwiftUI
import AppKit
import Combine

enum ModuleKind: Hashable, CaseIterable {
    /// Stable key for accessibility identifiers — derived from the type, not the label.
    var axKey: String {
        switch self {
        case .layoutSwitch: return "layout"
        case .errorFix:     return "errorFix"
        case .voiceToText:  return "voice"
        case .appLauncher:  return "appLauncher"
        }
    }

    case layoutSwitch
    case errorFix
    case voiceToText
    case appLauncher

    /// Short names are not about looks: in the 220pt sidebar "Keyboard layout switching" did
    /// not fit and was truncated with an ellipsis — the only one of four, so it read not as a
    /// long name but as breakage on the very first row.
    /// "Typo fixing", not "error fixing": the module fixes typos and punctuation, not errors
    /// in general, and the label must not promise more than the prompt does.
    var title: String {
        switch self {
        case .layoutSwitch: return "module.layoutSwitch.title".loc
        case .errorFix: return "module.errorFix.title".loc
        case .voiceToText: return "module.voiceToText.title".loc
        case .appLauncher: return "module.appLauncher.title".loc
        }
    }

    var subtitle: String {
        switch self {
        case .layoutSwitch: return "module.layoutSwitch.subtitle".loc
        case .errorFix: return "module.errorFix.subtitle".loc
        case .voiceToText: return "module.voiceToText.subtitle".loc
        case .appLauncher: return "module.appLauncher.subtitle".loc
        }
    }

    var icon: String {
        switch self {
        case .layoutSwitch: return "keyboard"
        case .errorFix: return "wand.and.stars"
        case .voiceToText: return "mic.fill"
        case .appLauncher: return "app.badge"
        }
    }

    /// One accent for the whole app — lime. No per-module rainbow.
    var accent: Color { Theme.Colors.accent }
}

final class OnboardingViewModel: ObservableObject {
    @Published var selectedModule: ModuleKind?
    /// Bumped on every request to open a module screen. `selectedModule` alone fires `onChange`
    /// only when the value CHANGES: after a toast led to "Voice" and the person walked off to
    /// Snippets, a second toast set the same `.voiceToText` — and the window stayed on Snippets.
    @Published var moduleRequest = 0
    @Published var openSettings: Bool
    /// A feature refused for lack of a key, and its toast was clicked: open that feature's screen
    /// with the "Add API key" sheet on it. Consumed (set back to nil) by the view.
    @Published var addKeyFor: APIKeyContext?
    /// An error toast was clicked: open the screen where this feature's key and model are chosen.
    /// Consumed (set back to nil) by the view.
    @Published var openFeature: APIKeyContext?
    /// A card of the guide's "What else" step was clicked: open that section. Consumed by the view.
    @Published var openItem: NavItem?
    /// DEBUG QA screenshots: explicit start screen without env (see ScreenSnapshotExporter).
    var initialSelection: NavItem? = nil

    init(selectedModule: ModuleKind? = nil, openSettings: Bool = false) {
        self.selectedModule = selectedModule
        self.openSettings = openSettings
    }
}

enum NavItem: Hashable {
    case overview
    case module(ModuleKind)
    case settings
    case custom(UUID)
    case snippets
    /// The list of custom modules ("Custom commands").
    case commands
    /// The AI keys section.
    case keys

    /// Stable key for accessibility identifiers.
    ///
    /// Derived from the TYPE, not the on-screen label: the label is copy, it changes,
    /// and UI automation looking up a control by a Russian word would break on a text edit.
    /// The driver (`scripts/ax-driver`) addresses controls by exactly these keys.
    var axKey: String {
        switch self {
        case .overview:          return "overview"
        case .module(let kind):  return "module.\(kind.axKey)"
        case .settings:          return "settings"
        case .snippets:          return "snippets"
        case .custom(let id):    return "custom.\(id.uuidString)"
        case .commands:          return "commands"
        case .keys:              return "keys"
        }
    }

    /// The sidebar row lit while this screen is open. Two screens have no row of their own: typos
    /// live on the "Layout & typos" screen, a custom command opens from "Custom commands" — without
    /// this nothing in the sidebar would say where the person is.
    var sidebarItem: NavItem {
        switch self {
        case .module(.errorFix): return .module(.layoutSwitch)
        case .custom:            return .commands
        default:                 return self
        }
    }
}

struct OnboardingView: View {
    @AppStorage(SettingsKeys.launchAtLogin) var launchAtLogin: Bool = false
    @AppStorage(SettingsKeys.layoutHotKey) var customHotKeyData: Data?
    @AppStorage(SettingsKeys.errorFixHotKey) var customHotKeyErrorFixData: Data?
    @AppStorage(SettingsKeys.voiceHotKey) var customHotKeyVoiceData: Data?
    // Three GLOBAL combos: undo, snippet palette, cheatsheet. They are registered from
    // the first launch (HotKeyManager seeds ⌥⌘Z / ⌥⌘S / ⌥⌘/), but there were NO fields
    // for them — the only ways to change them were "Reset hotkeys" or a file import. Meanwhile
    // `openHotKeySource` already promised that "undo and palette are configured right here" and
    // expanded "Advanced", where nothing appeared.
    @AppStorage(SettingsKeys.undoHotKey) var customHotKeyUndoData: Data?
    @AppStorage(SettingsKeys.snippetPaletteHotKey) var customHotKeyPaletteData: Data?
    @AppStorage(SettingsKeys.cheatsheetHotKey) var customHotKeyCheatsheetData: Data?
    @AppStorage(SettingsKeys.showMenuBarIcon) var showMenuBarIcon: Bool = true
    @AppStorage(SettingsKeys.showDockIcon) var showDockIcon: Bool = true
    @AppStorage(SettingsKeys.voiceIndicatorPlacement) var voiceIndicatorPlacement: String = VoiceIndicatorPlacement.default.rawValue
    @AppStorage(SettingsKeys.voiceLanguage) var voiceLanguage: String = VoiceLanguage.default.rawValue
    @AppStorage(SettingsKeys.voiceIndicatorShowTimer) var voiceIndicatorShowTimer: Bool = true
    @AppStorage(SettingsKeys.voiceKeepInClipboard) var voiceKeepInClipboard: Bool = true
    /// The recognition method — observed so the voice rows that depend on it redraw on a change.
    @AppStorage(SettingsKeys.voiceRecognitionMode) var voiceRecognitionModeRaw: String = VoiceRecognitionMode.default.rawValue
    @AppStorage(SettingsKeys.layoutEnabled) var layoutModuleEnabled: Bool = true
    @AppStorage(SettingsKeys.errorFixEnabled) var errorFixModuleEnabled: Bool = true
    @AppStorage(SettingsKeys.voiceEnabled) var voiceModuleEnabled: Bool = true
    @AppStorage(SettingsKeys.appLauncherEnabled) var appLauncherModuleEnabled: Bool = true
    /// Observed for redraw only; written through `AXTreeWakeSetting`, which tells `AXTreeWaker`.
    @AppStorage(SettingsKeys.wakeAccessibilityTree) var wakeAccessibilityTree: Bool = true

    @ObservedObject var model: OnboardingViewModel
    var onClose: () -> Void = {}
    var onSizeChange: ((CGSize) -> Void)? = nil

    @State var selection: NavItem = .overview
    @State var hasAccessibilityAccess: Bool = AccessibilityPermission.isTrusted
    @State var hasMicrophoneAccess: Bool = MicrophonePermission.isAuthorized
    /// The key tap's alarm and its cause, mirrored from `HotKeyManager` on its notification:
    /// the manager is not observable, and read directly the Readiness row appeared only when
    /// something else happened to redraw the window.
    @State var tapAlarm: Bool = HotKeyManager.shared.tapIsUnhealthy
    @State var tapKeysStripped: Bool = HotKeyManager.shared.keysStrippedBySystem
    @StateObject var apiKeyStore = APIKeyStore.shared
    /// Observe the language: a change must redraw the screen IMMEDIATELY, without restarting the app.
    @StateObject var languageManager = LanguageManager.shared
    @StateObject var statsStore = UsageStatsStore.shared
    @State var customModules: [CustomAIModule] = CustomModuleStore.load()
    @State var showAddKeySheet = false
    /// Key rotation: id of the key being replaced + new value.
    @State var rotatingKeyId: UUID?
    @State var rotatedValue: String = ""
    @State var newKeyProvider: APIProvider = .openai
    /// The picker the "add key" sheet was opened from (`nil` — the keys screen).
    @State var newKeyContext: APIKeyContext?
    @State var lastReportedSize: CGSize = .zero
    @State var appLaunchShortcuts: [AppLaunchShortcut] = []
    /// Stats reset confirmation — an irreversible action next to everyday ones.
    @State var showStatsResetConfirm = false
    @State var snippets: [Snippet] = []
    @State var expandedSnippetId: UUID?
    /// The card being dragged: the original is dimmed while dragging.
    @State var draggingSnippetId: UUID?
    /// Why the last entered trigger was rejected. Empty — accepted.
    @State var triggerRejection: String?
    /// The launch target row being dragged.
    @State var draggingShortcutId: UUID?
    /// Draft of the "Paste a link" field on the launcher screen.
    @State var launcherLinkDraft: String = ""
    /// Snippet search string.
    @State var snippetQuery: String = ""
    /// App pause — the window must show it.
    @State var isPaused: Bool = AppPause.isPaused
    /// The local model's state without the percent (`LocalModelState.withoutProgress`). The window
    /// did not watch the model at all: after a download the Overview card, the module header and
    /// the try-out went on saying "not downloaded" until something else redrew them. Everything in
    /// the window that depends on the model reads THIS, so a change of state redraws it.
    @State var localModelState: LocalModelState = LocalTranscriber.shared.state.withoutProgress
    /// The window's copy of "the model files are on disk": read through state so the window
    /// redraws when they go — a delete may leave `localModelState` unchanged.
    @State var localModelOnDisk: Bool = LocalTranscriber.isDownloadedOnDisk
    /// Show the self-lockout warning.
    @State var menuBarHideWarning = false
    /// The custom command row being dragged on the "Custom commands" screen.
    @State var draggingModuleId: UUID?
    /// The version whose "What's new" the user has already seen.
    @AppStorage(SettingsKeys.seenVersion) var seenVersion: String = ""
    @State var showWhatsNew = false
    /// Per-session screen state: the selected item and the search query survive leaving to
    /// another screen and coming back. NOT kept between launches — someone coming back
    /// tomorrow expects a clean screen, not yesterday's filter.
    @State var sessionState = ScreenSessionState()
    /// Search on the "Custom commands" screen (shown from nine commands on).
    @State var commandsQuery = ""
    /// Bumped by a request to open "Layout & typos" at a card: when the screen already shows that
    /// card's `NavItem`, the selection does not change, and nothing else would scroll back to it.
    @State var layoutTyposScrollRequest = 0
    /// Where the "Voice" screen scrolls once: the keys step after a key error or a missing-key toast,
    /// the top (step 1, the model) after a model toast — also when "Voice" is already open and
    /// scrolled, where the selection does not change. Taken and cleared by the screen.
    @State var voiceScrollTarget: String?
    /// Bumped with every request, so a repeated one to the same place still moves the screen.
    @State var voiceScrollSerial = 0
    /// "Launch at login" was switched on, but macOS waits for the person to allow it in System
    /// Settings → Login Items: the switch stays off and a line under it says where to allow it.
    @State var launchAtLoginNeedsApproval = false
    /// A command just created from "Custom commands": its name field takes the focus once its
    /// screen is up, so typing names it at once instead of leaving "New command".
    @State var pendingCommandNameFocus: UUID?
    @FocusState var focusedCommandName: UUID?
    /// Commands started with "From scratch" on the empty list: their screen opens on the
    /// settings, not on the same choice of a start a second time.
    @State var commandsStartedFromScratch: Set<UUID> = []
    /// "Advanced" is COLLAPSED on every screen opening — @State, not @AppStorage: a remembered
    /// "expanded" state would expose dangerous actions to an accidental click. Except during capture.
    ///
    /// A collapsed section meant its contents made it into NO capture: the three global hotkey
    /// fields, backup, reset and wizard replay were a blind spot.
    /// Only capture (`qa-capture.sh`) sets `KEYLY_QA_ADVANCED=1`; this state does not leak into
    /// the app: a normal launch reads an env variable that is absent and gets false.
    @State var advancedExpanded = {
        #if DEBUG
        return ProcessInfo.processInfo.environment["KEYLY_QA_ADVANCED"] == "1"
        #else
        return false
        #endif
    }()
    @State var showHotkeyResetConfirm = false
    @State var snippetBeforeEdit: [UUID: Snippet] = [:]
    @State var unsavedSnippetIds: Set<UUID> = []
    /// Hotkey assignment conflict. Not an alert: a modal took the user away from the field,
    /// showed "taken" and left them to sort it out — the previous holder had to be hunted
    /// down by hand among six assignment places. Now the message sits UNDER the field where
    /// the user just pressed keys, and offers to take the combo over.
    ///
    /// `KEYLY_QA_CONFLICT=1` creates it right when the screen opens — otherwise the state
    /// made it into NO capture: a conflict arises only from a real key press, which
    /// capture does not perform, so changes to the conflict banner could not be seen at all.
    @State var hotKeyConflict: HotKeyConflict? = {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["KEYLY_QA_CONFLICT"] == "1" else { return nil }
        return HotKeyConflict(fieldID: HotKeyFieldID.errorFix,
                              owner: .module(.voiceToText),
                              apply: {})
        #else
        return nil
        #endif
    }()
    @State var validationStatus: [UUID: ValidationState] = [:]
    /// Models each key can't use, from its last check — the module screens that picked one say so.
    @State var keyBadModels: [UUID: [String]] = [:]
    /// The "Microphone, overlay, language" section is collapsed. Capture also needs the expanded
    /// view: its contents made it into NO capture, and issues with a dead microphone picker
    /// could not be verified three times in a row — in the end the source had to be patched by
    /// hand just to see the screen.
    @State var showVoiceAdvanced: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.environment["KEYLY_QA_VOICE_ADVANCED"] == "1"
        #else
        return false
        #endif
    }()

    /// Close cross in the TOP-LEFT corner, in the sidebar's empty top strip.
    ///
    /// The window has no traffic-light buttons, so without the cross it could only be closed
    /// with Esc or ⌘W — someone not knowing the shortcut had no way at all. The button performs
    /// the same action as the keys.
    ///
    /// Why the left corner. Top-right, the cross floated over content with no place of its own:
    /// it covered the corner of every screen's header card (14×15pt) and stood 7.5pt from the
    /// snippet editor's "⋯" — aiming for the menu closed the window. Top-left is where a Mac
    /// window keeps its close button, and the strip there (`sidebar`'s 28pt inset + 4pt padding
    /// above the first row) was reserved for window buttons and held nothing — so no screen
    /// moves. The click target keeps the product minimum of 26pt.
    ///
    /// The circle's center is where macOS centers its own close button, the same distance from the
    /// top and from the left (`WindowCloseButton.systemCenterFromEdge`). Centered on the sidebar
    /// icon column instead, it stood 15pt from the left and 6pt from the top — off the corner.
    private var closeButton: some View {
        // Look and corner are shared with the guide's window (`WindowCloseButton`).
        WindowCloseButton {
            NotificationCenter.default.post(name: .closeOnboardingWindow, object: nil)
        }
        .padding(.leading, WindowCloseButton.cornerPadding)
        .padding(.top, WindowCloseButton.cornerPadding)
        // TOP OF THE WINDOW, not the safe area. A `.fullSizeContentView` window draws to the
        // very edge, but SwiftUI layout by default insets from the title bar strip —
        // the cross would sit ~28pt lower, on top of the first sidebar row. Insets match only
        // when measured from the same edge.
        .ignoresSafeArea(edges: .top)
    }

    let accentColor = Theme.Colors.accent
    let dangerColor = Theme.Colors.danger

    var body: some View {
        NavigationSplitView {
            sidebar
                .frame(minWidth: Self.sidebarWidth, idealWidth: Self.sidebarWidth, maxWidth: 260)
                .navigationSplitViewColumnWidth(min: Self.sidebarWidth, ideal: Self.sidebarWidth, max: 260)
        } detail: {
            ZStack {
                Theme.Colors.bg
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    pauseBanner
                    // The scroll goes TO THE VERY EDGE of the window, and the padding lives INSIDE it.
                    //
                    // Two earlier attempts missed the edge. The first put the gradient on the outer
                    // container — above the clipping line, where there was nothing to clip. The second
                    // moved it onto the scroll view, but the scroll view itself sat inside the 24pt
                    // padding: a solid black strip remained on top, and the gradient started BELOW it
                    // and overlapped the content. The goal was explicit: remove the strip and move the
                    // gradient to the very edge.
                    //
                    // `contentMargins` gives exactly that: content is inset by 24pt at rest, but when
                    // scrolled it slides UNDER the edge — where the gradient fades it out.
                    detailContent
                        .contentMargins(.vertical, Theme.Space.xl, for: .scrollContent)
                        .padding(.horizontal, Theme.Space.xl)
                }
                // The app has no scroll bars: on the right they were noise on every
                // screen.
                //
                // The edge fade CAME BACK on explicit request — but differently from
                // before: back then it was "a foreign black bar covering content",
                // now it is a soft gradient only where content actually continues.
                // The recipe lives in `ContentEdgeFade`; each screen's scroll view carries it,
                // so the band never lies over a row pinned outside the scroll.
                .scrollIndicators(.hidden)
            }
            .animation(KeylyMotion.emphasis, value: selection)
        }
        .navigationSplitViewStyle(.balanced)
        .preferredColorScheme(.dark)
        .tint(Theme.Colors.accent)
        .onReceive(NotificationCenter.default.publisher(for: AppPause.changed)) { _ in
            isPaused = AppPause.isPaused
        }
        // Only a change of state, not every percent: rows that show the percent watch the model
        // themselves (`ReadinessLocalModelRow`, the model row on the voice screen).
        .onReceive(LocalTranscriber.shared.$state.map(\.withoutProgress).removeDuplicates()) { state in
            localModelState = state
            localModelOnDisk = LocalTranscriber.isDownloadedOnDisk
        }
        .onReceive(NotificationCenter.default.publisher(for: LocalTranscriber.filesChanged)) { _ in
            localModelOnDisk = LocalTranscriber.isDownloadedOnDisk
        }
        // Entry from the palette: open the snippets section and expand the right one,
        // or create a new one — both paths must bring the user to where they see the result.
        .onReceive(NotificationCenter.default.publisher(for: .showSnippetInEditorWindow)) { note in
            snippets = SnippetStore.load()
            snippetQuery = ""
            selection = .snippets
            if let id = note.object as? UUID {
                expandedSnippetId = id
            } else if let name = note.object as? String {
                // From the palette's empty state; the search text that found nothing is the name.
                let created = Snippet(name: name.isEmpty ? nil : name, content: "")
                snippets.append(created)
                persistSnippets()
                expandedSnippetId = created.id
            }
        }
        .onAppear {
            isPaused = AppPause.isPaused
            // Decide ONCE when the window opens, not in the view body: otherwise the
            // card would flicker on every redraw.
            let version = appVersionString()
            if seenVersion.isEmpty {
                // First launch: the user is greeted by the wizard; "What's new" has nothing to compare against.
                seenVersion = WhatsNew.initialSeenVersion(currentVersion: version)
            } else {
                showWhatsNew = WhatsNew.shouldShow(currentVersion: version, seenVersion: seenVersion)
            }
            reloadAppLaunchShortcutsFromDefaults()
            hasAccessibilityAccess = AccessibilityPermission.isTrusted
            hasMicrophoneAccess = MicrophonePermission.isAuthorized
            customModules = CustomModuleStore.load()
            snippets = SnippetStore.load()
            if let initial = model.initialSelection {
                selection = initial
            } else if model.openSettings {
                selection = .settings
                model.openSettings = false
            } else if let module = model.selectedModule {
                selection = .module(module)
            }
            consumeAddKeyRequest()
            consumeOpenFeatureRequest()
            consumeOpenItemRequest()
            #if DEBUG
            switch ProcessInfo.processInfo.environment["KEYLY_SCREEN"] {
            case "snippets": selection = .snippets
            case "custom":   if let first = customModules.first { selection = .custom(first.id) }
            default: break
            }
            #endif
            syncValidationStatus()
            // Validate keys RIGHT AWAY. The network check used to run only on switching
            // to "Settings", while the start screen is "Overview": the green "all set"
            // pill showed with a known-broken key until the user looked where that fact
            // is computed. A readiness indicator cannot depend on whether the user opened
            // another screen.
            validateAllStoredKeys(forceReset: false)
        }
        .onReceive(
            Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()
        ) { _ in
            let trusted = AccessibilityPermission.isTrusted
            let micGranted = MicrophonePermission.isAuthorized
            if trusted != hasAccessibilityAccess {
                hasAccessibilityAccess = trusted
                if !trusted { selection = .overview }
            }
            // A revoked microphone does NOT pull the person off the screen they are on: it blocks
            // nothing but dictation, and the Readiness row tells about it on Overview.
            if micGranted != hasMicrophoneAccess {
                hasMicrophoneAccess = micGranted
            }
            // Allowed in System Settings meanwhile: the switch turns on by itself.
            if launchAtLoginNeedsApproval, LaunchAtLogin.current == .on {
                launchAtLogin = true
                launchAtLoginNeedsApproval = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .eventTapHealthChanged)) { _ in
            tapAlarm = HotKeyManager.shared.tapIsUnhealthy
            tapKeysStripped = HotKeyManager.shared.keysStrippedBySystem
        }
        .onChange(of: model.selectedModule) { _, newValue in
            if newValue == nil, !model.openSettings {
                selection = .overview
            }
        }
        .onChange(of: model.moduleRequest) { _, _ in
            if let module = model.selectedModule {
                selection = .module(module)
                layoutTyposScrollRequest += 1
                // A model toast leads here: step 1 is at the top, under the shortcut.
                if module == .voiceToText { requestVoiceScroll(to: Self.moduleTopAnchor) }
            }
        }
        // A command gone (deleted, or replaced by an import) — back to the list it was opened from.
        .onChange(of: customModules) { _, modules in
            if case .custom(let id) = selection, modules.first(where: { $0.id == id }) == nil {
                selection = .commands
            }
        }
        .onChange(of: model.openSettings) { _, newValue in
            if newValue {
                selection = .settings
                model.openSettings = false
            }
        }
        .onChange(of: model.addKeyFor) { _, _ in
            consumeAddKeyRequest()
        }
        .onChange(of: model.openFeature) { _, _ in
            consumeOpenFeatureRequest()
        }
        .onChange(of: model.openItem) { _, _ in
            consumeOpenItemRequest()
        }
        // The network key check runs where the keys are: on opening "AI keys" (`apiKeysScreen`).
        .onChange(of: selection) { oldValue, newValue in
            // "Advanced" collapses on leaving Settings — the promise "collapsed on every opening"
            // held only per window: once expanded, it stayed expanded on every return, with reset
            // and import a click away.
            if oldValue == .settings, newValue != .settings {
                advancedExpanded = false
            }
            // Leaving a screen — remember what was on it; coming back — restore it.
            // Otherwise someone who popped into settings for a key loses their search and
            // the expanded card and can't remember what they were typing.
            if sessionState.lastSelection == .snippets {
                sessionState.snippetQuery = snippetQuery
                sessionState.expandedSnippetId = expandedSnippetId
            }
            if newValue == .snippets {
                snippetQuery = sessionState.snippetQuery
                expandedSnippetId = sessionState.expandedSnippetId
            }
            sessionState.lastSelection = newValue
        }
        .onChange(of: apiKeyStore.keys) {
            syncValidationStatus()
        }
        .overlay(
            GeometryReader { geo in
                Color.clear
                    .onAppear { reportSizeIfNeeded(geo.size) }
                    .onChange(of: geo.size) { _, newValue in reportSizeIfNeeded(newValue) }
            }
        )
        // The shade covers the window ONLY without Accessibility: without it no feature works at
        // all. The microphone used to raise the same shade, so someone who skipped it in the
        // wizard ("can be granted later") lost the whole window — layout, snippets, keys — over
        // the one feature they don't use. A missing microphone is a Readiness row on Overview.
        .overlay(alignment: .center) {
            if !hasAccessibilityAccess {
                AccessibilityVeilView {
                    AccessibilityPermission.openAccessibilitySettings()
                    _ = AccessibilityPermission.ensurePermission(prompt: true)
                }
            }
        }
        // After the shade, so it stays ABOVE it: without Accessibility the shade swallowed every
        // click, and the window again had no visible way out but Esc and ⌘W.
        .overlay(alignment: .topLeading) { closeButton }
        .sheet(isPresented: $showAddKeySheet) {
            addKeySheet
                .frame(minWidth: 420)
        }
        .sheet(isPresented: Binding(
            get: { rotatingKeyId != nil },
            set: { if !$0 { rotatingKeyId = nil } }
        )) {
            rotateKeySheet
        }
    }

    // MARK: - Sidebar

    /// The sidebar uses an EXPLICIT layout, not `List`.
    ///
    /// Why not `List`. Three reasons converge:
    /// 1. the system source list puts a vibrancy material underneath — the sidebar stood out
    ///    in macOS gray from the flat monochrome design and did not render in QA captures;
    /// 2. in the AX tree a `List` row looks like `AXRow → AXCell → AXStaticText`, and SwiftUI
    ///    collapses any content accessibility modifiers into the cell. Measured with the driver:
    ///    after adding `.accessibilityIdentifier` there were ZERO addressable nodes, i.e.
    ///    UI automation was impossible by construction;
    /// 3. `List` imposed its own column width: 300pt instead of the intended 220.
    ///
    /// The same info the colored dot and counter carry — in words for the screen reader and the
    /// tooltip. Empty if the item has nothing to say beyond its title.
    func sidebarStateDescription(for item: NavItem) -> String {
        switch item {
        case .module(.layoutSwitch), .module(.errorFix):
            // Which card it is about: "needs setup" alone sends the person hunting on a screen of two.
            return Self.layoutTyposModules.compactMap { module in
                moduleAttention(module).labelKey.map { "\(module.title): \($0.loc)" }
            }.joined(separator: ", ")
        case .module(.appLauncher):
            let count = appLaunchShortcuts.isEmpty ? nil : "overview.appsCount".loc(appLaunchShortcuts.count)
            return [moduleAttention(.appLauncher).labelKey?.loc, count].compactMap { $0 }.joined(separator: ", ")
        case .module(let kind):
            return moduleAttention(kind).labelKey?.loc ?? ""
        case .commands:
            let count = customModules.isEmpty ? nil : "sidebar.commands.count".loc(customModules.count)
            return [commandsAttention.labelKey?.loc, count].compactMap { $0 }.joined(separator: ", ")
        case .snippets:
            // What the counter counts, in words: ALL snippets — Overview counts the ones with a
            // shortcut and says so.
            return snippets.isEmpty ? "" : "sidebar.snippets.count".loc(snippets.count)
        case .overview, .settings, .custom, .keys:
            return ""
        }
    }

    /// The two functions on the "Layout & typos" screen, in card order.
    static let layoutTyposModules: [ModuleKind] = [.layoutSwitch, .errorFix]

    /// A custom command's dot. It always needs a key — it is a model request by definition.
    func customModuleAttention(_ module: CustomAIModule) -> ModuleAttention {
        ModuleAttention.resolve(
            isEnabled: module.isEnabled,
            hasHotKey: module.hotKey != nil,
            needsKey: true,
            hasKey: apiKeyStore.entry(for: apiKeyStore.currentSelection(
                for: .customModule(module.id))) != nil)
    }

    /// The "Custom commands" row's dot: the worst of the commands (each row on the list keeps its own).
    var commandsAttention: ModuleAttention {
        ModuleAttention.worst(customModules.map(customModuleAttention))
    }

    /// Warning dot on a sidebar item.
    ///
    /// Color DISTINGUISHES states, the caption names them: relying on color alone is not
    /// allowed — not everyone can tell colors apart, and the tooltip needs text anyway.
    /// - Parameter help: the tooltip when the dot stands for several functions and must name which.
    @ViewBuilder
    func attentionDot(_ attention: ModuleAttention, help: String? = nil) -> some View {
        if let labelKey = attention.labelKey {
            Circle()
                .fill(attention == .disabled ? Theme.Colors.danger : Theme.Colors.warning)
                .frame(width: 6, height: 6)
                .help(help ?? labelKey.loc)
        }
    }

    /// Pause banner. A pause visible only in the menu bar is useless: the user opens the
    /// window, sees enabled toggles and working hotkey chips — and doesn't understand why
    /// nothing fires.
    @ViewBuilder
    var pauseBanner: some View {
        if isPaused {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: "pause.circle.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.Colors.warning)
                Text("window.paused".loc)
                    .font(Theme.Typography.bodyEmphasis)
                    .foregroundStyle(Theme.Colors.fg)
                Spacer(minLength: Theme.Space.m)
                Button("menu.resume".loc) {
                    AppPause.isPaused = false
                    isPaused = false
                }
                .buttonStyle(KeylySecondaryButtonStyle())
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            .background(Theme.Colors.warning.opacity(0.12))
            .overlay(alignment: .bottom) {
                Rectangle().fill(Theme.Colors.warning.opacity(0.35)).frame(height: 1)
            }
        }
    }

    /// Top inset of the sidebar list (see `closeButton`). 28, not 24: in the QA frame, which has no
    /// title bar strip, a 24pt inset put the selected first row 3.5pt under the cross; at 28 the
    /// row starts at 32pt, 7.5pt under it, as the guide's header line. In the live window the list
    /// also clears the title bar strip, so the row sits lower still (~66pt, measured with
    /// `KEYLY_LIVESHOT_CHROME`) and the cross never touches it.
    static let sidebarTopInset: CGFloat = 28

    /// Sidebar column width. 240, not 220: a row is its icon, the label and the dot with the counter,
    /// and the Russian app launcher label with a red dot and a two-digit counter needs 233pt of
    /// column, while the Russian "Layout & typos" with a dot did not fit 220 at all. Measured with the
    /// 13pt system font (`NSString.size`): Russian "Layout & typos" 139.6, Russian app launcher 126.4,
    /// “Custom commands” 116.9; dot 6, counter 20–26.4; around the label 70pt of row insets, icon
    /// and gaps. The rest is a margin for rendering, since a cut-off label reads as breakage.
    static let sidebarWidth: CGFloat = 240

    /// Sections by task: one row per thing the person
    /// does. No "Modules" group and no row per custom command: commands live on the "Custom commands"
    /// screen, with its search and reordering.
    var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                // No group labels: each would sit over rows whose names already say it.
                sidebarRow(.overview, "sidebar.overview".loc, "rectangle.grid.2x2") { EmptyView() }

                sidebarGap
                // Two DIFFERENT states — two colors and two captions. Red: off on purpose.
                // Yellow: on, but cannot work.
                sidebarRow(.module(.layoutSwitch), "sidebar.layoutTypos".loc, ModuleKind.layoutSwitch.icon) {
                    attentionDot(ModuleAttention.worst(Self.layoutTyposModules.map(moduleAttention)),
                                 help: sidebarStateDescription(for: .module(.layoutSwitch)))
                }
                sidebarRow(.module(.voiceToText), ModuleKind.voiceToText.title, ModuleKind.voiceToText.icon) {
                    attentionDot(moduleAttention(.voiceToText))
                }
                sidebarRow(.commands, "sidebar.commands".loc, "sparkles") {
                    attentionDot(commandsAttention)
                    sidebarCount(customModules.count, help: "sidebar.commands.count")
                }
                sidebarRow(.snippets, "sidebar.snippets".loc, "text.badge.plus") {
                    sidebarCount(snippets.count, help: "sidebar.snippets.count")
                }
                sidebarRow(.module(.appLauncher), ModuleKind.appLauncher.title, ModuleKind.appLauncher.icon) {
                    attentionDot(moduleAttention(.appLauncher))
                    sidebarCount(appLaunchShortcuts.count, help: "overview.appsCount")
                }

                // Setup, apart from the everyday tasks above.
                sidebarGap
                sidebarRow(.keys, "sidebar.keys".loc, "key") { EmptyView() }
                sidebarRow(.settings, "sidebar.settings".loc, "gearshape") { EmptyView() }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.Colors.bg)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.Colors.border).frame(width: 1)
        }
        .environment(\.colorScheme, .dark)
        // The strip above the first row, where the close cross stands (`closeButton`): with the
        // list's 4pt padding the first row starts at 32pt in the frame (lower in the live window,
        // under the title bar strip); the cross is centered at 16 from the window's top.
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: Self.sidebarTopInset) }
    }

    /// The gap between groups of rows — instead of a group label.
    private var sidebarGap: some View {
        Spacer().frame(height: Theme.Space.s)
    }

    /// How many items a section holds; nothing for none. `help` is a plural catalog key.
    @ViewBuilder
    private func sidebarCount(_ count: Int, help: String) -> some View {
        if count > 0 {
            CountBadge(count: count)
                .help(help.loc(count))
        }
    }

    /// One recipe for every row: the icon in an 18pt column, the label, then the dot and the
    /// counter at the right edge — so icons and labels form two straight lines down the column.
    @ViewBuilder
    func sidebarRow<Trailing: View>(_ item: NavItem, _ title: String, _ icon: String,
                                    @ViewBuilder trailing: () -> Trailing) -> some View {
        // Lit for the screens it stands for, not only its own: typos and a custom command have no row.
        let isSel = selection.sidebarItem == item
        // A REAL button, not an HStack with `.onTapGesture`. A gesture is not exposed to
        // Accessibility as an action: the node has no `AXPress`, and automation clicked "into
        // the void" — the driver reported a successful press while no navigation happened.
        // That cannot be told apart from broken navigation by a screenshot, so all automated
        // walkthroughs of the app were blocked.
        Button {
            withAnimation(KeylyMotion.standard) { selection = item }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .frame(width: 18)
                    .foregroundStyle(isSel ? Theme.Colors.fg : Theme.Colors.fgMuted)
                Text(title)
                    // Weight does NOT change on selection. A semibold line is wider than a regular
                    // one, and in the narrow sidebar the long name got truncated in semibold: the item
                    // broke exactly when it was clicked, and it looked like breakage, not like selection.
                    //
                    // "Where am I" is carried by three other signals, none of which touch text metrics:
                    // color (fg vs fgMuted), the `accentSoft` fill and the accent bar on the left.
                    .font(.system(size: 13))
                    .foregroundStyle(isSel ? Theme.Colors.fg : Theme.Colors.fgMuted)
                    .lineLimit(1)
                // Zero, not 6: the HStack already puts 8 on each side, and 6 more cost a long label
                // its tail (see `sidebarWidth`).
                Spacer(minLength: 0)
                HStack(spacing: 4) { trailing() }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.keylyPlain)
        // The system focus ring stretched across the WHOLE row as a bright olive frame and
        // stayed on "Overview" while another section was selected: frame on one item,
        // selection on another. It is invisible in offscreen renders (the window is not
        // key), so the defect survived until a real run.
        .focusEffectDisabled()
        // Addressable by UI automation: the key is derived from the TYPE (`axKey`), not from
        // the label — the label is copy, it changes, and automation would break on a text
        // edit. This works only because the sidebar is no longer a `List`: inside a list
        // SwiftUI collapsed these modifiers into the table cell.
        .accessibilityIdentifier("keyly.sidebar.\(item.axKey)")
        // An explicit label REPLACES all the button's content, so the warning dot
        // ("disabled" / "enabled but cannot work") and the counter never reached
        // VoiceOver. The "don't rely on color alone" rule held for the eyes and was
        // broken for the screen reader. The state goes into
        // `accessibilityValue` — the same text the tooltip shows.
        .accessibilityLabel(title)
        .accessibilityValue(sidebarStateDescription(for: item))
        .accessibilityAddTraits(isSel ? .isSelected : [])
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(isSel ? Theme.Colors.accentSoft : Color.clear)
        )
        // 2.5px accent bar on the left of the selected item: a .07 fill on its own
        // is too quiet to answer "where am I".
        .overlay(alignment: .leading) {
            if isSel {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Theme.Colors.accent)
                    .frame(width: 2.5)
                    .padding(.vertical, 3)
                    .offset(x: -6)
            }
        }
    }

    // MARK: - Navigation requests

    /// A card of the guide's "What else" step was clicked: open its section. Deferred for the same
    /// reason as `consumeAddKeyRequest`: the same `showOnboarding` call resets `selectedModule`,
    /// whose handler moves the window to Overview, and this must land after it.
    func consumeOpenItemRequest() {
        guard let item = model.openItem else { return }
        model.openItem = nil
        DispatchQueue.main.async { selection = item }
    }

    /// Asks the "Voice" screen to scroll to `anchor` — at once if it is open, once it appears if not.
    func requestVoiceScroll(to anchor: String) {
        voiceScrollTarget = anchor
        voiceScrollSerial += 1
    }

    /// A feature's screen was opened for its key or model (`consumeAddKeyRequest`,
    /// `consumeOpenFeatureRequest`): bring that place into view. When the screen is already open
    /// the selection does not change, and nothing else would scroll.
    func scrollToKeyPlace(of screen: NavItem) {
        switch screen {
        case .module(.voiceToText):
            requestVoiceScroll(to: Self.voiceKeysAnchor)
        case .module(.layoutSwitch), .module(.errorFix):
            layoutTyposScrollRequest += 1
        default:
            break
        }
    }

    // MARK: - Detail

    @ViewBuilder
    var detailContent: some View {
        switch selection {
        case .overview:
            overviewContent
        case .module(let module):
            moduleDetail(module)
        case .custom(let id):
            customModuleDetail(id: id)
        case .snippets:
            snippetsContent
        case .settings:
            settingsContent
        case .commands:
            commandsListScreen
        case .keys:
            apiKeysScreen
        }
    }
}

#Preview {
    OnboardingView(model: OnboardingViewModel())
}
