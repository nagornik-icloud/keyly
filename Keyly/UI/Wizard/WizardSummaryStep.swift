import SwiftUI

/// Step 4 "Summary": what works and what is left, launch at login, and what else Keyly can do.
///
/// "What is left" is `FirstSteps` — the same answer the Overview "First steps" card gives, so the
/// guide and the window never disagree. A step left undone shows the line that fixes it right
/// here (download the model, add a key), not a pointer to somewhere else.
struct WizardSummaryStep: View {
    let firstSteps: FirstStepsInput
    /// The voice line's blocker when voice is not ready — by the chosen method.
    let voiceBlocker: WizardTryOutBlocker?
    let mode: VoiceRecognitionMode
    let undoCombo: KeyCombo?
    let context: WizardNoticeContext
    @Binding var launchAtLogin: Bool
    /// macOS waits for the person to allow the login item: the card says where.
    var launchAtLoginNeedsApproval = false
    let onTryLayout: () -> Void
    let onMore: (WizardMoreTarget) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: 6) {
                Text("wizard.summary.title".loc)
                    .font(Theme.Typography.title(20))
                    .foregroundStyle(Theme.Colors.fg)
                Text("wizard.done.subtitle".loc)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Done first, then what is left: the eye reads "works" before "to do".
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                ForEach(ordered, id: \.self) { step in
                    line(step)
                }
            }
            launchAtLoginCard
            more
        }
    }

    /// The steps that apply (voice switched off has none), done ones first.
    private var ordered: [FirstStep] {
        let remaining = FirstSteps.remaining(firstSteps)
        return FirstSteps.steps(firstSteps).filter { !remaining.contains($0) } + remaining
    }

    @ViewBuilder
    private func line(_ step: FirstStep) -> some View {
        if FirstSteps.isDone(step, firstSteps) {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Colors.success)
                    .frame(width: 20)
                Text(doneText(step))
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fg)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            switch step {
            case .layout:
                WizardNotice(icon: "keyboard", title: "wizard.summary.layout.todo".loc,
                             actions: [.init(title: "wizard.summary.layout.try".loc,
                                             id: "keyly.wizard.summary.tryLayout", perform: onTryLayout)],
                             quiet: true)
            case .voice:
                if let voiceBlocker {
                    WizardBlockerNotice(blocker: voiceBlocker, context: context)
                }
            case .aiKey:
                WizardNotice(icon: "key", title: "errorfix.needsKey".loc, hint: "wizard.summary.aiKey.why".loc,
                             actions: [.init(title: "keys.picker.add".loc, id: "keyly.wizard.summary.addKey") {
                                 context.addKey(.openai, .errorFix)
                             }])
            }
        }
    }

    private func doneText(_ step: FirstStep) -> String {
        switch step {
        case .layout: return "wizard.summary.layout.done".loc
        case .voice:  return "wizard.summary.voice.done".loc(methodTitle)
        case .aiKey:  return "wizard.summary.aiKey.done".loc
        }
    }

    private var methodTitle: String {
        switch mode {
        case .onDevice:   return "voice.mode.onDevice".loc
        case .cloudBatch: return "voice.mode.cloudBatch".loc
        case .cloudLive:  return "voice.mode.cloudLive".loc
        }
    }

    /// Off by default, but asked prominently and with the reason.
    /// Keyly is a background utility: without launch at login, after a restart the shortcuts stay
    /// silent until Keyly is opened by hand — a newcomer then decides it broke.
    private var launchAtLoginCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Toggle(isOn: $launchAtLogin) {
                // The label takes the full width, so the switch stands at the card's right edge
                // whatever the hint's wrap.
                VStack(alignment: .leading, spacing: 4) {
                    Text("wizard.summary.launchAtLogin".loc)
                        .font(Theme.Typography.title(15))
                        .foregroundStyle(Theme.Colors.fg)
                    Text("wizard.more.launchAtLogin.hint".loc)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.fgMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(KeylyToggleStyle())
            .accessibilityIdentifier("keyly.wizard.summary.launchAtLogin")
            if launchAtLoginNeedsApproval {
                LaunchAtLoginApprovalNote(buttonID: "keyly.wizard.summary.launchAtLogin.open")
            }
        }
        .padding(Theme.Space.m)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.Colors.surface)
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .stroke(Theme.Colors.borderStrong, lineWidth: 1))
        )
    }

    /// "What else Keyly can do", compact: one row of links, each finishes the guide and opens its
    /// section. What each does is in its tooltip and VoiceOver hint; undo shows its
    /// real shortcut, the one thing worth remembering from it.
    private var more: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(text: "wizard.more.title".loc)
            // One row where it fits; two by two where it doesn't (a longer language, a long undo
            // shortcut) — a cut-off name would read as a broken screen.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Space.s) {
                    ForEach(WizardMoreTarget.allCases, id: \.self) { moreLink($0) }
                }
                // Two by two in two EQUAL columns, each chip as wide as its column: chips of their own
                // width left a 72pt hole in one row and 8pt in the other, and one read as dropped out.
                // Each row halves the same width, so the columns line up by construction.
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    HStack(spacing: Theme.Space.s) {
                        moreLink(.snippets, fillsColumn: true); moreLink(.customModules, fillsColumn: true)
                    }
                    HStack(spacing: Theme.Space.s) {
                        moreLink(.appLauncher, fillsColumn: true); moreLink(.undo, fillsColumn: true)
                    }
                }
            }
        }
    }

    /// `fillsColumn` — the chip stretches to its column (the two-by-two layout); in the one-row
    /// layout chips keep their own width.
    private func moreLink(_ target: WizardMoreTarget, fillsColumn: Bool = false) -> some View {
        let (icon, title, hint) = moreLinkContent(target)
        return Button { onMore(target) } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.Colors.accent)
                Text(title)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fg)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.Colors.fgDim)
            }
            .frame(maxWidth: fillsColumn ? .infinity : nil, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .keylyHoverHighlight(cornerRadius: Theme.Radius.md)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                    .fill(Theme.Colors.surface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                        .stroke(Theme.Colors.border, lineWidth: 1))
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
        .help(hint)
        .accessibilityLabel(title)
        .accessibilityHint("wizard.more.open".loc(title) + ". " + hint)
        .accessibilityIdentifier("keyly.wizard.summary.more.\(axKey(target))")
    }

    private func moreLinkContent(_ target: WizardMoreTarget) -> (icon: String, title: String, hint: String) {
        switch target {
        case .snippets:
            return ("text.badge.plus", "wizard.more.snippets".loc, "wizard.more.snippets.hint".loc)
        case .customModules:
            return ("sparkles", "wizard.more.commands".loc, "wizard.more.modules.hint".loc)
        case .appLauncher:
            return ("square.on.square", "wizard.more.launcher".loc, "wizard.more.launcher.hint".loc)
        case .undo:
            return ("arrow.uturn.backward",
                    undoCombo.map { "wizard.more.undo".loc + " · " + $0.description } ?? "wizard.more.undo".loc,
                    undoCombo.map { "wizard.more.undo.hint".loc($0.spelledOut) } ?? "undo.hint.unassigned".loc)
        }
    }

    private func axKey(_ target: WizardMoreTarget) -> String {
        switch target {
        case .snippets:      return "snippets"
        case .customModules: return "commands"
        case .appLauncher:   return "appLauncher"
        case .undo:          return "undo"
        }
    }
}
