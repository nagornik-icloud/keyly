import SwiftUI

/// One line of the guide about something still in the way, with the buttons that fix it. The
/// same order and tones as an Overview "Readiness" row (icon, what, why, then the actions), so a
/// newcomer meets one kind of line in both places.
struct WizardNotice: View {
    struct Action: Identifiable {
        let title: String
        /// `keyly.wizard.…` — UI automation and VoiceOver checks address the button by it.
        let id: String
        let perform: () -> Void
    }

    let icon: String
    let title: String
    var hint: String? = nil
    /// 0…1 — a download bar under the hint, the bar the Overview row and the voice screen draw.
    var progress: Double? = nil
    var actions: [Action] = []
    /// Not a problem to act on now (an instruction, a step put off): a dim icon instead of yellow.
    var quiet = false

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            // The icon stands on the title's first line (inner, by baseline), the buttons are
            // centered on the whole block (outer): centered as a whole, the icon hung between the
            // lines of a two-line title.
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(quiet ? Theme.Colors.fgDim : Theme.Colors.warning)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.fg)
                        .fixedSize(horizontal: false, vertical: true)
                    if let hint {
                        Text(hint)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.fgDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let progress {
                        KeylyProgressBar(value: progress)
                            .padding(.top, 5)
                    }
                }
            }
            Spacer(minLength: Theme.Space.s)
            ForEach(actions) { action in
                Button(action.title, action: action.perform)
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .accessibilityIdentifier(action.id)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// What the blocker lines need from the guide: a few facts and the ways out. One bundle, so the
/// "Keys" rows and the summary hand the same things to the same mapping.
struct WizardNoticeContext {
    var microphoneCanAsk: Bool
    /// A key that can recognise speech exists but none is chosen (the chosen one was deleted):
    /// "add a key" would send someone who has one to add another.
    var unselectedRecognitionKeyName: String?
    /// "Later" was pressed on the typo row's key line.
    var aiKeyPutOff: Bool
    /// The QA capture's model state; `nil` — the real model.
    var modelFixture: LocalModelState?
    var addKey: (APIProvider, APIKeyContext) -> Void
    var useRecognitionKey: () -> Void
    var allowMicrophone: () -> Void
    var openAccessibility: () -> Void
    var openInputMonitoring: () -> Void = { AccessibilityPermission.openInputMonitoringSettings() }
    var restart: () -> Void
    var putOffAIKey: () -> Void
}

/// The honest line for one try-out blocker. One mapping for every place that shows a
/// blocker, so the "Keys" step and the summary never describe the same state two ways.
///
/// The local model says the words, percent and buttons of the Overview's model row
/// (`WizardLocalModelNotice`: name it and download it; never a key as the way out of a missing
/// model).
struct WizardBlockerNotice: View {
    let blocker: WizardTryOutBlocker
    let context: WizardNoticeContext

    var body: some View {
        switch blocker {
        case .noAccessibility:
            WizardNotice(icon: "lock", title: "overview.check.ax".loc, hint: "overview.check.ax.hint".loc,
                         actions: [.init(title: "wizard.permissions.open".loc,
                                         id: "keyly.wizard.keys.openAccessibility",
                                         perform: context.openAccessibility)])
        case .needsRestart:
            WizardNotice(icon: "exclamationmark.triangle.fill", title: "overview.check.ax".loc,
                         hint: "wizard.permissions.needsRestart".loc,
                         actions: [.init(title: "wizard.permissions.restart".loc,
                                         id: "keyly.wizard.keys.restart", perform: context.restart)])
        case .keysStripped:
            WizardNotice(icon: "exclamationmark.triangle.fill", title: "overview.check.deadTap".loc,
                         hint: "overview.check.deadTap.hint.inputMonitoring".loc,
                         actions: [.init(title: "common.open".loc,
                                         id: "keyly.wizard.keys.openInputMonitoring",
                                         perform: context.openInputMonitoring),
                                   .init(title: "wizard.permissions.restart".loc,
                                         id: "keyly.wizard.keys.restartAfterInputMonitoring",
                                         perform: context.restart)])
        case .featureOff:
            WizardNotice(icon: "power", title: "overview.chip.moduleOff".loc)
        case .noShortcut:
            WizardNotice(icon: "keyboard", title: "wizard.keys.noShortcut".loc)
        case .noAIKey:
            aiKeyNotice
        case .noMicrophone:
            WizardNotice(icon: "mic.slash", title: "overview.check.mic".loc, hint: "overview.check.mic.hint".loc,
                         actions: [.init(title: (context.microphoneCanAsk ? "common.allow" : "wizard.permissions.open").loc,
                                         id: "keyly.wizard.keys.allowMicrophone",
                                         perform: context.allowMicrophone)])
        case .localModel:
            WizardLocalModelNotice(fixture: context.modelFixture)
        case .noRecognitionKey:
            if let name = context.unselectedRecognitionKeyName {
                WizardNotice(icon: "mic.slash", title: "overview.check.voiceMode".loc,
                             hint: "voice.mode.keyNotSelected".loc,
                             actions: [.init(title: "voice.mode.useKey".loc(name),
                                             id: "keyly.wizard.voiceKey.use", perform: context.useRecognitionKey)])
            } else {
                WizardNotice(icon: "mic.slash", title: "overview.check.voiceMode".loc,
                             hint: "overview.check.voiceMode.hint.transcribingKey".loc,
                             actions: [addKeyAction(.openai, .voiceToText, id: "keyly.wizard.voiceKey.add")])
            }
        case .liveNeedsOpenAI:
            WizardNotice(icon: "mic.slash", title: "overview.check.voiceMode".loc,
                         hint: "voice.mode.cloudLive.needsOpenAI".loc,
                         actions: [addKeyAction(.openai, .voiceToText, id: "keyly.wizard.voiceKey.add")])
        }
    }

    /// Typo correction needs an API key — said in the guide, with "Add key" and "Later". After
    /// "Later" the line stays, quiet, and says where the key is added.
    private var aiKeyNotice: some View {
        let add = addKeyAction(.openai, .errorFix, id: "keyly.wizard.aiKey.add")
        return Group {
            if context.aiKeyPutOff {
                WizardNotice(icon: "key", title: "errorfix.needsKey".loc, hint: "wizard.keys.aiKey.later".loc,
                             actions: [add], quiet: true)
            } else {
                WizardNotice(icon: "key", title: "errorfix.needsKey".loc, hint: "wizard.keys.aiKey.why".loc,
                             actions: [add, .init(title: "wizard.later".loc, id: "keyly.wizard.aiKey.later",
                                                  perform: context.putOffAIKey)])
            }
        }
    }

    private func addKeyAction(_ provider: APIProvider, _ keyContext: APIKeyContext, id: String) -> WizardNotice.Action {
        .init(title: "keys.picker.add".loc, id: id) { context.addKey(provider, keyContext) }
    }
}

/// The chosen local model while it is missing, as a guide line: the Overview's model row
/// (`LocalModelWording.readinessRow` — its hint, percent, bar and one button) on the guide's own
/// grid. The Overview row itself carries a 14pt inset and a fixed 240pt tail for its list: in the
/// guide that moved the line 14pt in from both edges of the "API key" line beside it and squeezed
/// its hint into three lines.
///
/// Watches the model itself for the percent — the guide redraws only on a change of state.
struct WizardLocalModelNotice: View {
    @ObservedObject private var local = LocalTranscriber.shared
    /// Frozen state for the QA catalog: the line is shown without touching the real model.
    var fixture: LocalModelState? = nil

    private var state: LocalModelState { fixture ?? local.state }

    var body: some View {
        if let row = LocalModelWording.readinessRow(for: state) {
            WizardNotice(icon: "mic.slash", title: "overview.check.voiceMode".loc, hint: row.hint.text,
                         progress: row.progress, actions: [action(row.action)])
        }
    }

    /// The same names the Overview row and the model row on the voice screen give these actions.
    private func action(_ action: LocalModelWording.ReadinessAction) -> WizardNotice.Action {
        switch action {
        case .download:
            return .init(title: LocalModelWording.ReadinessAction.download.buttonTitle, id: "keyly.wizard.model.download") { start() }
        case .stop:
            return .init(title: LocalModelWording.ReadinessAction.stop.buttonTitle, id: "keyly.wizard.model.stop") {
                guard fixture == nil else { return }
                local.cancelDownload()
            }
        case .retry:
            return .init(title: LocalModelWording.ReadinessAction.retry.buttonTitle, id: "keyly.wizard.model.retry") { start() }
        }
    }

    /// A click is a deliberate request: no pause after a failure, an honest reason when it can't
    /// start — the line then shows that reason and "Retry".
    private func start() {
        guard fixture == nil else { return }
        local.startDownload(.person)
    }
}
