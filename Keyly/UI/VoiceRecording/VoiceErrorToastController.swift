import AppKit
import SwiftUI

/// Narrow "show an error toast" protocol for modules that only need errors
/// (text features: error fix, custom modules), without info toasts
/// and the sound details of the voice path.
@MainActor
protocol ErrorToastPresenting: AnyObject {
    /// `fix` — where a click leads: the feature's screen, a system pane, or nowhere (network,
    /// outage, the provider account's money). Decided by `FixRoute`.
    func showErrorToast(message: String, fix: FixPlace)
}

@MainActor
final class VoiceErrorToastController: VoiceErrorToastPresenting, ErrorToastPresenting {

    /// Click on an error toast. Set by AppDelegate: opens the place where the failure is fixed.
    var onOpenFix: ((FixPlace) -> Void)?

    func showErrorToast(message: String, fix: FixPlace) {
        let view = VoiceErrorToastView(message: message, actionTitle: fix.accessibilityHintKey.loc) { [weak self] in
            self?.dismiss()
            self?.onOpenFix?(fix)
        }
        showToast(content: AnyView(view), interactive: true)
    }
    private var window: NSWindow?
    private var hideTask: DispatchWorkItem?

    #if DEBUG
    /// Toast window for the live probe (`VoicePillProbe`): its position is checked by machine.
    var debugWindow: NSWindow? { window }
    #endif

    func showVoiceInfoToast(message: String, kind: BadgeView.Kind) {
        showToast(content: AnyView(ToastShell(kind: kind, message: message)), interactive: false)
    }

    /// A voice failure without its own route. Voice keys and models are chosen on the voice screen,
    /// so that is where the click leads; it used to open Settings as a whole, on the key list.
    func showVoiceErrorToast(message: String) {
        showErrorToast(message: message, fix: .feature(.voiceToText))
    }

    func showVoiceErrorToast(message: String, fix: FixPlace) {
        showErrorToast(message: message, fix: fix)
    }

    func showVoiceErrorToast(message: String, actionTitle: String, action: @escaping () -> Void) {
        let view = VoiceErrorToastView(message: message, actionTitle: actionTitle) { [weak self] in
            self?.dismiss()
            action()
        }
        showToast(content: AnyView(view), interactive: true)
    }

    /// Bumped on every show; a fade-out finishing for an older generation leaves the window alone.
    private var generation = 0

    /// Remove the toast immediately (on click) without waiting for the auto timer.
    private func dismiss() {
        hideTask?.cancel()
        guard let window else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            window.animator().alphaValue = 0
        }, completionHandler: { [weak self, generation] in
            // A newer toast may already be on screen in this same window: do not hide it.
            guard self?.generation == generation else { return }
            window.orderOut(nil)
        })
    }

    private func showToast(content: AnyView, interactive: Bool) {
        hideTask?.cancel()
        // Every show starts a new generation. A fade-out of the previous toast that is already
        // running finishes on the SAME reused window; without this check its `orderOut` hid the
        // new toast a moment after it appeared (found 20.12.2026; the badge has the same guard).
        generation &+= 1
        let generation = generation

        let targetScreen = NSScreen.main ?? NSScreen.screens.first
        guard let targetScreen else { return }

        // The window is sized TO CONTENT, not a fixed 420pt.
        //
        // A fixed width was the cause of "toast left of center": the capsule inside the window
        // hugs the text, but the window stayed 420pt, so the window was centered, not what
        // the user sees. Plus the shadow margin, same as the dictation pill: without it
        // the blur gets clipped by the window edge at a right angle.
        let margin = Theme.Elevation.pillShadowMargin
        let hosting = NSHostingView(rootView: content.padding(margin))
        // The hosting layer is opaque by default: a dark rectangular backing with sharp corners
        // showed through under the rounded pill.
        hosting.wantsLayer = true
        hosting.layer?.isOpaque = false
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.layoutSubtreeIfNeeded()
        let fitted = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: fitted)

        let toastWindow: NSWindow
        if let existing = window {
            toastWindow = existing
            toastWindow.contentView = hosting
            toastWindow.setContentSize(fitted)
        } else {
            let created = NSWindow(
                contentRect: NSRect(origin: .zero, size: fitted),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            created.isOpaque = false
            created.backgroundColor = .clear
            created.hasShadow = false
            created.level = .statusBar
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            created.contentView = hosting
            created.alphaValue = 0
            toastWindow = created
            window = created
        }

        // Interactive (error): catches the click and opens the place of the fix. An info toast does not.
        toastWindow.ignoresMouseEvents = !interactive

        // Top center, the same place as the recording pill and the badge. The toast used to
        // slide under the menu bar icon: three surfaces of one
        // product appeared in three different places on screen.
        //
        // If the top is taken by the dictation pill, go BELOW it. The pill lives at a higher level
        // (`.screenSaver`), and a toast placed in the same spot would stick out from under it at the edges:
        // it is wider than the pill. A recognition error arrives exactly when
        // the pill is still on screen, so this is the typical case, not a rare one.
        // Edge offsets are measured from the VISIBLE capsule, so the shadow margin, which is part of
        // the window size, is subtracted; otherwise the pill would sit lower than intended
        // by exactly the invisible margin (same math as for the dictation pill).
        let size = toastWindow.frame.size
        let x = targetScreen.visibleFrame.midX - size.width / 2
        let y = targetScreen.visibleFrame.maxY - size.height - Theme.Space.xl + margin
            - TopCenterOverlaySlot.dropDown
        toastWindow.setFrameOrigin(NSPoint(x: max(targetScreen.visibleFrame.minX + 12, x), y: y))
        toastWindow.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            toastWindow.animator().alphaValue = 1
        }

        let hide = DispatchWorkItem { [weak self] in
            guard let self, let window = self.window, self.generation == generation else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.2
                window.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                guard self?.generation == generation else { return }
                window.orderOut(nil)
            })
        }
        hideTask = hide
        // Eight seconds: the toast carries the failure reason and, for errors, an action;
        // in three seconds people could not finish reading it, let alone click.
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0, execute: hide)
    }
}

private extension FixPlace {
    /// What VoiceOver says a click does — the toast itself shows no action caption.
    var accessibilityHintKey: String {
        switch self {
        case .feature:          return "toast.hint.feature"
        case .microphoneAccess: return "toast.hint.micAccess"
        case .soundInput:       return "toast.hint.soundInput"
        case .nowhere:          return "toast.hint.close"
        }
    }
}

private struct VoiceErrorToastView: View {
    let message: String
    /// Action caption, now for VoiceOver only: it is not shown on screen
    /// (the whole toast is clickable instead).
    var actionTitle: String?
    var onTap: () -> Void

    var body: some View {
        // The WHOLE toast is clickable, and it is a real button, not `.onTapGesture`: a gesture is not
        // exposed to Accessibility as an action (the same bug class fixed on the
        // sidebar row). There is NO separate "Open Settings" chip on the pill: the design is
        // a clean capsule; the VoiceOver hint says where the click leads.
        //
        // Yellow, not red: "didn't work, here is why" is the warning of the one status table, the
        // same as the badge's refusals. Red belongs to the recording dot, and this toast shows up
        // exactly where the recording pill just was.
        Button(action: onTap) {
            ToastShell(kind: .warning, message: message)
        }
        .buttonStyle(.keylyPlain)
        .accessibilityLabel(message)
        .accessibilityHint(actionTitle ?? "toast.openSettings".loc)
    }
}

/// The toast is a CAPSULE in the dictation pill's visual language.
///
/// The previous look had an icon in a colored tile, an all-caps "FAILED" title, text and an action
/// caption: four levels of styling for one phrase, and the phrase itself ended up
/// as the quietest element. Here the text is the only content, a colored dot carries the state,
/// and the action is not shown at all: the whole pill is clickable.
///
/// Shape, fill and shadow come from the same recipe as the dictation capsule (`keylyPillPlate`),
/// and the dot from the same component as the badge (`StatusDot`), so the surfaces that appear in
/// the same spot read as one family.
struct ToastShell: View {
    /// The state, not a color: the color comes from the one table (`BadgeView.Kind.tint`).
    let kind: BadgeView.Kind
    let message: String
    var snapshot = false

    /// Width cap: a long reason wraps to a second line instead of stretching
    /// the capsule across the whole screen.
    static let maxTextWidth: CGFloat = 380
    /// Line height of the 13pt text (measured on `toast-01-error`: lines step by 16pt).
    static let lineHeight: CGFloat = 16

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            StatusDot(kind: kind, snapshot: snapshot)
            // Measured AT the capped width, not on one line, and then narrowed to the narrowest
            // width that keeps the same number of lines: see `BalancedWidthLayout`. Without the
            // second step a two-line toast kept the full 380 pt and showed 50–70 pt of empty plate
            // to the right of its text (toast-01, toast-05).
            BalancedWidthLayout(maxWidth: Self.maxTextWidth) {
                Text(Self.typeset(message))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.Colors.fg)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .keylyPillPlate(ToastPlateShape())
        .fixedSize()
    }

    /// A dash never starts a line: the space before it becomes non-breaking. Nearly every toast
    /// is "cause — what helps", and with the plate hugging its text the break often fell right
    /// before the dash (toast-03 broke as "…not downloaded / — downloading…").
    static func typeset(_ message: String) -> String {
        message.replacingOccurrences(of: " —", with: "\u{00A0}—")
    }
}

/// The toast plate: a capsule up to three lines of text, a card beyond that.
///
/// A capsule's corner radius is half its height. At four lines and more that radius cuts into
/// the corners of the first and last lines, and the plate stops looking like a plate. A long
/// text (a long failure reason, a custom module's "Show" answer) gets the card corner instead.
///
/// Insettable because the shared capsule recipe (`keylyPillPlate`) takes an `InsettableShape`, as
/// `Capsule` is one; the plate itself has no edge.
struct ToastPlateShape: InsettableShape {
    /// Plate height of 3.5 lines: three lines stay a capsule, four become a card.
    static let capsuleMaxHeight: CGFloat = 2 * Theme.Space.m + 3.5 * ToastShell.lineHeight

    private var insetAmount: CGFloat = 0

    init() {}

    func path(in rect: CGRect) -> Path {
        // `rect` is the plate's own frame (an inset shape still gets it), so capsule-or-card is
        // decided by the plate, not by the inset outline: near the threshold the edge would
        // otherwise turn into a capsule inside a card.
        let inner = rect.insetBy(dx: insetAmount, dy: insetAmount)
        if rect.height <= Self.capsuleMaxHeight {
            // `.circular` like the other plates (`keylyPillPlate`): the default capsule grows flat
            // "ears" as soon as anything outlines it.
            return Capsule(style: .circular).path(in: inner)
        }
        // The radius shrinks by the inset, so the edge runs parallel to the card's corner.
        return RoundedRectangle(cornerRadius: max(0, Theme.Elevation.longToastRadius - insetAmount),
                                style: .continuous)
            .path(in: inner)
    }

    func inset(by amount: CGFloat) -> ToastPlateShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}
