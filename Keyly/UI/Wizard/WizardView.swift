import Combine
import SwiftUI

/// A "What else Keyly can do" link of the summary step: a click finishes the guide and opens THAT
/// section.
enum WizardMoreTarget: CaseIterable {
    case snippets, customModules, appLauncher, undo

    /// The window's section. Custom commands have their own list, so the link
    /// opens it whether there are commands or not. Undo's shortcut has its own card in Settings.
    var navItem: NavItem {
        switch self {
        case .snippets:      return .snippets
        case .customModules: return .commands
        case .appLauncher:   return .module(.appLauncher)
        case .undo:          return .settings
        }
    }
}

/// The welcome guide: four steps — access, voice, keys, summary. Order and transition rules live in `WizardFlow` (pure logic, covered by
/// tests); this file is the window's frame and the state the steps read.
///
/// Run again from Settings, the steps SHOW the current settings — recognition method, shortcuts,
/// launch at login — and write only on a press: "Next" to the end without touching anything
/// changes nothing but the "completed" flag.
struct WizardView: View {

    /// The guide's window — fixed, the steps are laid out for it. One number for the window
    /// (`AppDelegate`), the QA frames and the exporter's height check, which fails the capture
    /// when a step is taller than this. 600: the "Keys" step holds three shortcuts with a try-out
    /// each, and its tallest real state — a newcomer with no AI key who put the voice model off —
    /// carries two notices with buttons (586pt in Russian); at 560 its bottom was cut.
    static let windowSize = CGSize(width: 620, height: 600)

    /// `nil` — "Done"; a target — a "What else" link was clicked, open that section.
    let onFinish: (WizardMoreTarget?) -> Void
    /// The window has no traffic-light buttons (as the settings window), so the
    /// header carries its own close cross. Closed halfway, the guide comes back on next launch.
    let onClose: () -> Void

    /// Read as stored, never written on opening: on the first run nothing is stored and the switch
    /// stands off (it is asked on the summary step); run again, it shows what the person set.
    @AppStorage(SettingsKeys.launchAtLogin) private var launchAtLogin = false
    @AppStorage(SettingsKeys.voiceRecognitionMode) private var modeRaw: String = VoiceRecognitionMode.default.rawValue
    @AppStorage(SettingsKeys.layoutTried) private var layoutTriedFlag = false
    @AppStorage(SettingsKeys.undoHotKey) private var undoHotKeyData: Data?
    /// Features switched off on purpose (a re-run): their try-outs say so, and the summary doesn't
    /// ask for the voice model or key.
    @AppStorage(SettingsKeys.layoutEnabled) private var layoutModuleEnabled = true
    @AppStorage(SettingsKeys.errorFixEnabled) private var errorFixModuleEnabled = true
    @AppStorage(SettingsKeys.voiceEnabled) private var voiceModuleEnabled = true
    @State private var step: WizardStep
    @State private var accessibilityGranted: Bool
    /// The permission is shown as granted, but the event tap fails to start.
    @State private var needsRestart: Bool
    @State private var keysStripped: Bool
    @State private var microphoneGranted: Bool
    @State private var microphoneCanAsk: Bool
    @State private var triedLockedNext: Bool
    /// A cloud card picked on the voice step while that method can't work yet (no recognition key).
    /// It is SHOWN as chosen and written when a key arrives or the person moves on: written at once,
    /// the method observer would switch it back to a working one under the cursor.
    @State private var pendingCloudMode: VoiceRecognitionMode?
    /// "Later" on the typo row's key line.
    @State private var aiKeyPutOff = false
    @State private var keySheet: WizardKeySheet?
    /// Launch at login switched on, but macOS waits for the person's approval in System Settings →
    /// Login Items: the switch stays off and the card says where to allow it.
    @State private var launchAtLoginNeedsApproval = false
    @ObservedObject private var local = LocalTranscriber.shared
    @ObservedObject private var keyStore = APIKeyStore.shared
    @ObservedObject private var stats = UsageStatsStore.shared
    /// The QA catalog's frozen state: permissions on the developer machine are granted and the model
    /// is there, and the newcomer's states cannot be reproduced otherwise. `nil` — the real guide.
    private let fixture: WizardFixture?

    init(onFinish: @escaping (WizardMoreTarget?) -> Void, onClose: @escaping () -> Void) {
        self.onFinish = onFinish
        self.onClose = onClose
        self.fixture = nil
        _step = State(initialValue: .access)
        _accessibilityGranted = State(initialValue: AccessibilityPermission.isTrusted)
        _needsRestart = State(initialValue: false)
        _keysStripped = State(initialValue: false)
        _microphoneGranted = State(initialValue: MicrophonePermission.isAuthorized)
        _microphoneCanAsk = State(initialValue: MicrophonePermission.canAsk)
        _triedLockedNext = State(initialValue: false)
    }

    /// `WizardStepPreview` itself is a plain enum available in any configuration; only its
    /// RENDERER lives under `#if DEBUG`. While the enum was DEBUG-only, the Release build did not
    /// compile at all ("cannot find type 'WizardStepPreview' in scope").
    init(onFinish: @escaping (WizardMoreTarget?) -> Void, previewState: WizardStepPreview) {
        let fixture = previewState.fixture
        self.onFinish = onFinish
        self.onClose = {}
        self.fixture = fixture
        _step = State(initialValue: fixture.step)
        _accessibilityGranted = State(initialValue: fixture.accessibilityGranted)
        _needsRestart = State(initialValue: fixture.needsRestart)
        _keysStripped = State(initialValue: fixture.keysStripped)
        _microphoneGranted = State(initialValue: fixture.microphoneGranted)
        _microphoneCanAsk = State(initialValue: fixture.microphoneCanAsk)
        _triedLockedNext = State(initialValue: fixture.triedLockedNext)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            progressHeader
            Divider().overlay(Theme.Colors.border)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(Theme.Space.xl)
            Divider().overlay(Theme.Colors.border)
            footer
        }
        // The header goes INTO the title bar strip. The window has no traffic-light buttons, so
        // nothing sits there; left in the safe area, the strip was 28pt of empty band on top, and
        // the steps — laid out for the full window height, as in the QA frames — lost those 28pt.
        .ignoresSafeArea(.container, edges: .top)
        .background(Theme.Colors.bg)
        .environment(\.colorScheme, .dark)
        // Permissions are granted in SYSTEM Settings, outside the app; the only way to notice is
        // polling. Without it the user grants access, comes back, and Next is still disabled.
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            // No polling in previews: it would overwrite the preset permission state.
            guard fixture == nil else { return }
            accessibilityGranted = AccessibilityPermission.isTrusted
            // Checked on the same tick as the permission itself: the "granted but not
            // working" state appears exactly when a previously denied permission is granted.
            needsRestart = PermissionStaleness.accessibilityNeedsRestart()
            // The tap may exist and still get no key presses (Input Monitoring); the hotkey
            // manager's own poll on the same second has the answer.
            keysStripped = HotKeyManager.shared.keysStrippedBySystem
            microphoneGranted = MicrophonePermission.isAuthorized
            microphoneCanAsk = MicrophonePermission.canAsk
            // Allowed in System Settings meanwhile: the switch turns on by itself.
            if launchAtLoginNeedsApproval, LaunchAtLogin.current == .on {
                launchAtLogin = true
                launchAtLoginNeedsApproval = false
            }
        }
        .sheet(item: $keySheet) { request in
            APIKeyAddFlowSheet(provider: request.provider, context: request.context,
                               onCancel: { keySheet = nil },
                               onSaved: { _ in
                                   keySheet = nil
                                   commitPendingCloudModeIfItWorks()
                               })
        }
    }

    // MARK: - Scaffold

    private var progressHeader: some View {
        let position = WizardFlow.position(of: step)
        return HStack(spacing: Theme.Space.m) {
            // First in the header row, top-left as in the settings window and where a Mac window
            // keeps its close button; the step bar starts after it, so the two never overlap.
            WindowCloseButton(action: onClose)
            Text("wizard.step".loc(position.index, position.total))
                .font(Theme.Typography.mono(10))
                .foregroundStyle(Theme.Colors.fgDim)
            // A step bar instead of "N of M": shows both how much is done and how much is left.
            HStack(spacing: 4) {
                ForEach(Array(WizardFlow.steps.enumerated()), id: \.offset) { index, _ in
                    Capsule()
                        .fill(index < position.index ? Theme.Colors.accent : Theme.Colors.border)
                        .frame(height: 3)
                }
            }
            .animation(.easeOut(duration: 0.2), value: step)
        }
        // The cross's corner padding puts the circle where macOS centers its close button, the same
        // spot as in the settings window; the row's height and the step bar follow it. The bar ends
        // on the content's right edge.
        .padding(.leading, WindowCloseButton.cornerPadding)
        .padding(.trailing, Theme.Space.xl)
        .padding(.vertical, WindowCloseButton.cornerPadding)
    }

    private var footer: some View {
        HStack(spacing: Theme.Space.m) {
            if WizardFlow.previous(before: step) != nil {
                Button("wizard.back".loc) { goBack() }
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .accessibilityIdentifier("keyly.wizard.back")
            }
            // No "Skip": "Next" is blocked only on the access step, so "Skip" moved exactly one step
            // forward, same as "Next". Two buttons with one effect made people wonder which one
            // breaks something.
            Spacer(minLength: Theme.Space.m)
            if step == .summary {
                Button("wizard.finish".loc) { onFinish(nil) }
                    .buttonStyle(KeylyPrimaryButtonStyle())
                    .accessibilityIdentifier("keyly.wizard.finish")
            } else if offersLater {
                // The step's own button ("Download now", "Add key") is its primary action; "Later"
                // is the way around it. A bright "Later" was what a newcomer pressed first, and the
                // first dictation then started a 500 MB download.
                Button("wizard.later".loc) { goForward() }
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .accessibilityIdentifier("keyly.wizard.later")
            } else {
                Group {
                    if restartIsTheAction {
                        // "Restart" in the card is this state's one primary action: until it, not
                        // a single shortcut works. "Next" stays, as the quiet way around.
                        Button("wizard.next".loc) { goForward() }
                            .buttonStyle(KeylySecondaryButtonStyle())
                    } else {
                        Button("wizard.next".loc) { goForward() }
                            .buttonStyle(KeylyPrimaryButtonStyle())
                    }
                }
                .accessibilityIdentifier("keyly.wizard.next")
                .disabled(!canAdvance)
                .overlay {
                    // A disabled button takes a press silently; this catches it so the step
                    // can say why "Next" is locked.
                    if !canAdvance {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation(.easeOut(duration: 0.15)) { triedLockedNext = true }
                            }
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .padding(Theme.Space.xl)
    }

    /// The access step waits for a restart (Accessibility granted, not picked up yet).
    private var restartIsTheAction: Bool { step == .access && needsRestart }

    /// "Later" instead of "Next" on the voice step while the chosen method still waits for the
    /// person: the local model not downloaded and not downloading, or a cloud method
    /// without a working key. Once the download runs, "Next" — it carries on in the background.
    private var offersLater: Bool {
        guard step == .voice else { return false }
        if shownMode == .onDevice {
            return WizardModelStep.offersLater(state: modelState, filesOnDisk: modelOnDisk)
        }
        return WizardFlow.voiceMethodBlocker(tryOutState(mode: shownMode)) != nil
    }

    private var canAdvance: Bool {
        WizardFlow.canAdvance(from: step, accessibilityGranted: accessibilityGranted)
    }

    private func goForward() {
        guard canAdvance, let next = WizardFlow.next(after: step) else { return }
        // Leaving the voice step with a cloud card picked: that IS the person's choice, key or not.
        // The voice screen then shows the method chosen and what it lacks.
        if step == .voice { commitPendingCloudMode() }
        triedLockedNext = false
        withAnimation(.easeOut(duration: 0.18)) { step = next }
    }

    private func goBack() {
        guard let previous = WizardFlow.previous(before: step) else { return }
        triedLockedNext = false
        withAnimation(.easeOut(duration: 0.18)) { step = previous }
    }

    // MARK: - Steps

    @ViewBuilder
    private var content: some View {
        switch step {
        case .access:
            WizardAccessStep(accessibilityGranted: accessibilityGranted,
                             needsRestart: needsRestart,
                             keysStripped: keysStripped,
                             microphoneGranted: $microphoneGranted,
                             microphoneCanAsk: $microphoneCanAsk,
                             showsBlockedReason: !canAdvance && triedLockedNext)
        case .voice:
            WizardVoiceStep(mode: shownMode,
                            blocker: WizardFlow.voiceMethodBlocker(tryOutState(mode: shownMode)),
                            recognitionKey: recognitionKey,
                            context: noticeContext,
                            onChoose: choose)
        case .keys:
            WizardKeysStep(state: tryOutState(mode: storedMode), context: noticeContext,
                           snapshot: fixture != nil)
        case .summary:
            WizardSummaryStep(firstSteps: firstStepsInput,
                              voiceBlocker: WizardFlow.voiceMethodBlocker(tryOutState(mode: storedMode)),
                              mode: storedMode,
                              undoCombo: undoCombo,
                              context: noticeContext,
                              launchAtLogin: Binding(get: { launchAtLogin },
                                                     set: { setLaunchAtLogin($0) }),
                              launchAtLoginNeedsApproval: launchAtLoginNeedsApproval,
                              onTryLayout: { withAnimation(.easeOut(duration: 0.18)) { step = .keys } },
                              onMore: { onFinish($0) })
        }
    }

    // MARK: - What the steps read

    private var storedMode: VoiceRecognitionMode {
        fixture?.mode ?? VoiceRecognitionMode.resolved(stored: modeRaw)
    }

    private var shownMode: VoiceRecognitionMode { pendingCloudMode ?? storedMode }

    private var modelState: LocalModelState { fixture?.modelState ?? local.state }
    private var modelOnDisk: Bool { fixture == nil && LocalTranscriber.isDownloadedOnDisk }

    /// Read the way the method observer reads it: a failed load does not count as usable even with
    /// files on disk — dictation refuses after it.
    private var localModelUsable: Bool {
        VoiceModeReconciler.localModel(state: modelState, onDisk: modelOnDisk) == .usable
    }

    private var keysKnown: Bool { fixture != nil || !keyStore.keysUnknown }

    private var recognitionKey: (name: String, provider: APIProvider)? {
        if let fixture { return fixture.recognitionKey.map { (name: $0.title, provider: $0) } }
        return keyStore.entry(for: keyStore.currentSelection(for: .voiceToText))
            .map { (name: $0.name, provider: $0.provider) }
    }

    private var hasErrorFixKey: Bool {
        if let fixture { return fixture.errorFixKey }
        return keyStore.entry(for: keyStore.currentSelection(for: .errorFix)) != nil
    }

    /// A key that can recognise speech, while none is chosen for recognition.
    private var unselectedRecognitionKey: APIKeyEntry? {
        guard fixture == nil, recognitionKey == nil else { return nil }
        return keyStore.keys.first { $0.provider.canTranscribe }
    }

    private func tryOutState(mode: VoiceRecognitionMode) -> WizardTryOutState {
        WizardTryOutState(accessibilityGranted: accessibilityGranted,
                          needsRestart: needsRestart,
                          keysStripped: keysStripped,
                          microphoneGranted: microphoneGranted,
                          mode: mode,
                          localModelUsable: localModelUsable,
                          keysKnown: keysKnown,
                          hasErrorFixKey: hasErrorFixKey,
                          hasRecognitionKey: recognitionKey != nil,
                          recognitionKeyIsOpenAI: recognitionKey?.provider == .openai,
                          switchedOff: switchedOff)
    }

    private var switchedOff: Set<WizardTryOut> {
        guard fixture == nil else { return [] }
        var off: Set<WizardTryOut> = []
        if !layoutModuleEnabled { off.insert(.layout) }
        if !errorFixModuleEnabled { off.insert(.errorFix) }
        if !voiceModuleEnabled { off.insert(.voice) }
        return off
    }

    /// The same inputs the Overview "First steps" card reads (`FirstSteps`), so the two agree.
    /// While the key list is still unknown no key counts as missing — the try-out rule.
    private var firstStepsInput: FirstStepsInput {
        FirstStepsInput(
            layoutTried: fixture?.layoutTried
                ?? FirstSteps.layoutTried(flag: layoutTriedFlag,
                                          layoutSwitches: stats.stats.total(.layoutSwitches)),
            voiceIsLocal: storedMode == .onDevice,
            localModelReady: localModelUsable,
            hasRecognitionKey: recognitionKey != nil || !keysKnown,
            hasAnyAIKey: fixture.map(\.errorFixKey) ?? (keyStore.hasAnyKey || !keysKnown),
            voiceEnabled: fixture != nil || voiceModuleEnabled)
    }

    /// The undo shortcut as assigned; the QA frame of a re-run guide shows it cleared.
    private var undoCombo: KeyCombo? {
        if fixture?.undoAssigned == false { return nil }
        return undoHotKeyData.flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) }
    }

    private var noticeContext: WizardNoticeContext {
        WizardNoticeContext(
            microphoneCanAsk: microphoneCanAsk,
            unselectedRecognitionKeyName: unselectedRecognitionKey?.name,
            aiKeyPutOff: aiKeyPutOff,
            modelFixture: fixture?.modelState,
            addKey: { provider, context in
                guard fixture == nil else { return }
                keySheet = WizardKeySheet(provider: provider, context: context)
            },
            useRecognitionKey: useUnselectedRecognitionKey,
            allowMicrophone: {
                guard fixture == nil else { return }
                MicrophonePermission.ensurePermission(prompt: true) { granted in
                    microphoneGranted = granted
                    microphoneCanAsk = MicrophonePermission.canAsk
                }
            },
            openAccessibility: {
                guard fixture == nil else { return }
                _ = AccessibilityPermission.ensurePermission(prompt: true)
                AccessibilityPermission.openAccessibilitySettings()
            },
            restart: {
                guard fixture == nil else { return }
                PermissionStaleness.relaunch()
            },
            putOffAIKey: { withAnimation(.easeOut(duration: 0.15)) { aiKeyPutOff = true } })
    }

    // MARK: - Writes (only on a press)

    /// A card on the voice step. Local and a cloud method that works are written at once — by the
    /// same call as the voice screen's choice, so the method observer knows it is the person's own.
    /// A cloud method without a working key waits in `pendingCloudMode`. Picking local does NOT
    /// start the download by itself here: "Download now" stands right under the cards.
    private func choose(_ mode: VoiceRecognitionMode) {
        guard fixture == nil else { return }
        if mode != .onDevice, WizardFlow.voiceMethodBlocker(tryOutState(mode: mode)) != nil {
            pendingCloudMode = mode
            return
        }
        pendingCloudMode = nil
        if mode != storedMode { VoiceModeReconciler.shared.userChose(mode) }
    }

    /// A key was saved: the pending cloud method is written once it can work with it.
    private func commitPendingCloudModeIfItWorks() {
        guard let pending = pendingCloudMode,
              WizardFlow.voiceMethodBlocker(tryOutState(mode: pending)) == nil else { return }
        commitPendingCloudMode()
    }

    private func commitPendingCloudMode() {
        guard let pending = pendingCloudMode else { return }
        pendingCloudMode = nil
        if pending != storedMode { VoiceModeReconciler.shared.userChose(pending) }
    }

    private func useUnselectedRecognitionKey() {
        guard let key = unselectedRecognitionKey else { return }
        keyStore.select(context: .voiceToText,
                        selection: APIKeySelection(provider: key.provider, keyId: key.id, model: nil))
        commitPendingCloudModeIfItWorks()
    }

    /// The switch shows what macOS says afterwards, not what was pressed: promising a launch at
    /// login that will not happen is worse than not promising (`LaunchAtLogin`).
    private func setLaunchAtLogin(_ enabled: Bool) {
        guard fixture == nil else { return }
        let state = LaunchAtLogin.set(enabled)
        launchAtLogin = state.switchIsOn
        launchAtLoginNeedsApproval = state == .needsApproval
    }
}

/// The "Add API key" sheet the guide opens: which provider it starts on and what the key is for.
private struct WizardKeySheet: Identifiable {
    let id = UUID()
    let provider: APIProvider
    let context: APIKeyContext
}
