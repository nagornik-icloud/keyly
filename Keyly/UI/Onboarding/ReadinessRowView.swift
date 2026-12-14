import SwiftUI

/// A two-line Overview row — icon, title, hint, a trailing slot — on the SAME recipe as `KeylyRow`:
/// 14pt inset, a trailing slot of one fixed width, the trailing content against the right edge.
///
/// `KeylyRow` itself can't carry these rows: it is one line high (fixed 44pt, `lineLimit(1)`), and a
/// hint like "untick and tick again, then restart" needs two. The Readiness rows used to have no
/// inset and no fixed tail, so their text started 14pt left of the list below and their buttons stuck
/// out past its right edge. Readiness, "First steps" and the feature list now share one grid.
struct OverviewTwoLineRow<Trailing: View>: View {
    let icon: String
    var iconTint: Color = Theme.Colors.fgMuted
    let title: String
    let hint: String
    /// 0…1 — a download bar under the hint, the same bar the voice screen and the guide draw.
    var progress: Double? = nil
    var showsSeparator: Bool = false
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(iconTint)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fg)
                Text(hint)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgDim)
                    .fixedSize(horizontal: false, vertical: true)
                if let progress {
                    KeylyProgressBar(value: progress)
                        .padding(.top, 5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
                .frame(width: ReadinessRowView.trailingWidth, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Theme.Space.s)
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) {
            if showsSeparator {
                Rectangle().fill(Theme.Colors.border).frame(height: 1)
            }
        }
    }
}

/// One row of the Overview "Readiness" card: what is broken, why, and the button that fixes it.
///
/// A standalone view, not a function of the Overview screen, so the QA catalog renders the SAME
/// row the screen shows (`ReadinessLocalModelRow` states can't be reached on a Mac with the model).
///
/// A row is ALWAYS an open item: resolved items leave the card rather than turn green, so there is
/// no "done" state. `secondaryAction` — a second step of the same fix (the dead-tap row: "Open",
/// then "Restart"), shown after the main button in the order the steps are done.
struct ReadinessRowView: View {
    /// The one trailing width of every Overview row. Fits the widest pair of buttons ("Open" +
    /// "Restart") and the longest single one ("Add recognition key") on both languages.
    static let trailingWidth: CGFloat = 240

    let icon: String
    let title: String
    let hint: String
    let action: String
    var secondaryAction: String? = nil
    var performSecondary: () -> Void = {}
    var progress: Double? = nil
    /// Yellow in "Readiness" (something broke); quiet grey in "First steps" (nothing broke, a step
    /// is simply not taken yet).
    var iconTint: Color = Theme.Colors.warning
    var showsSeparator: Bool = false
    let perform: () -> Void

    var body: some View {
        OverviewTwoLineRow(icon: icon, iconTint: iconTint, title: title, hint: hint,
                           progress: progress, showsSeparator: showsSeparator) {
            HStack(spacing: Theme.Space.s) {
                Button(action, action: perform)
                    .buttonStyle(KeylySecondaryButtonStyle())
                if let secondaryAction {
                    Button(secondaryAction, action: performSecondary)
                        .buttonStyle(KeylySecondaryButtonStyle())
                }
            }
        }
    }
}

/// The "Voice" row while the chosen local model is missing. It downloads the model itself and shows
/// how far the download got (`LocalModelWording.readinessRow`).
///
/// It used to say "the download starts on the Voice screen" next to "Open", and opening that
/// screen started nothing. A missing model should be named and downloaded. Once the model is ready the "First steps" card shows the
/// step as done; the end of the download is also told by a toast (`LocalModelDownloadNotifier`),
/// because the Overview is not the voice screen.
///
/// Watches the model itself for the percent — the window redraws only on a change of state.
struct ReadinessLocalModelRow: View {

    @ObservedObject private var local = LocalTranscriber.shared
    /// Frozen state for the QA catalog: the row is shown without touching the real model.
    var fixture: LocalModelState? = nil
    var title: String = "overview.check.voiceMode".loc
    var iconTint: Color = Theme.Colors.warning
    var showsSeparator: Bool = false

    private var state: LocalModelState { fixture ?? local.state }

    var body: some View {
        if let row = LocalModelWording.readinessRow(for: state) {
            ReadinessRowView(icon: "mic.slash", title: title,
                             hint: row.hint.text, action: row.action.buttonTitle,
                             progress: row.progress, iconTint: iconTint,
                             showsSeparator: showsSeparator) {
                perform(row.action)
            }
        }
    }


    private func perform(_ action: LocalModelWording.ReadinessAction) {
        guard fixture == nil else { return }
        switch action {
        // A click is a deliberate request: no pause after a failure, an honest reason when it can't
        // start (no network, no space) — the row then shows that reason and "Retry".
        case .download, .retry: local.startDownload(.person)
        case .stop:             local.cancelDownload()
        }
    }
}

extension LocalModelWording.ReadinessAction {
    /// One set of words for the model's actions — the Overview row, the voice screen and the guide.
    var buttonTitle: String {
        switch self {
        case .download: return "voice.model.downloadModel".loc
        case .stop:     return "voice.model.stop".loc
        case .retry:    return "voice.model.retry".loc
        }
    }
}
