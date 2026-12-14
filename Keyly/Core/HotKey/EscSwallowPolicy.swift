import Foundation

/// Whether an Esc press belongs to Keyly (cancel dictation, swallow the key) or to the app in front.
///
/// Why swallow at all. Dictation cancel used to listen to Esc only passively (`OperationGate`), so
/// the same press also reached the app under the cursor: cancelling a recording in a full-screen
/// app threw the user out of full screen. While dictation runs, Esc is the pill's advertised
/// cancel — the press is ours, and the app must not see it.
///
/// Why ONLY dictation. The other operations (typo fix, modules, layout) keep Esc observe-only:
/// they run for seconds with no visible "listening" state, and taking a standard key away from
/// the user's app for that time would break their work more than it helps ours.
///
/// Why only a BARE Esc. ⌘⌥Esc is Force Quit (`SystemHotKeys`: never intercept), and any other
/// combination is a command of the app in front, not "cancel dictation".
///
/// Pure value type without AppKit: the decision is what goes wrong here, so it is unit-tested.
struct EscSwallowPolicy {

    static let escKeyCode: Int64 = 53

    /// One key-down as the event tap sees it.
    struct Press: Equatable {
        var keyCode: Int64
        /// ⌘ ⌥ ⌃ or ⇧ held.
        var hasModifiers: Bool
        var isAutorepeat: Bool
        /// Our own synthetic event (paste, backspace) — never ours to judge.
        var isOurSynthetic: Bool
    }

    enum Verdict: Equatable {
        /// Let the press through, as before.
        case pass
        /// Swallow it and cancel the dictation.
        case cancelDictation
        /// Swallow an autorepeat of an Esc that already cancelled dictation; cancel nothing.
        case swallowRepeat
        /// Swallow it and close the "Cancelled" badge the cancel just showed.
        case dismissCancelBadge
    }

    /// How long after a cancel the next bare Esc still belongs to Keyly — the lifetime of the
    /// "Cancelled" badge. The badge advertises closing on Esc, so people press Esc a second time to
    /// clear it; that press reaching the app would undo the whole point (full screen exits anyway).
    let afterCancelWindow: TimeInterval

    init(afterCancelWindow: TimeInterval = 2.5) {
        self.afterCancelWindow = afterCancelWindow
    }

    /// A held Esc keeps sending autorepeats after the first press cancelled dictation. By then the
    /// dictation is gone, and every repeat would reach the app — the very full-screen exit this
    /// type prevents. So the repeats of a swallowed press are swallowed too, until a fresh
    /// (non-repeat) press of any key ends the run.
    private(set) var swallowingRepeats = false
    private var cancelledAt: TimeInterval?

    /// - Parameters:
    ///   - dictationCancellable: a dictation holds the operation lock and has not been cancelled yet.
    ///   - now: monotonic seconds (injected so the badge window is testable).
    mutating func verdict(for press: Press, dictationCancellable: Bool, now: TimeInterval) -> Verdict {
        if press.isOurSynthetic { return .pass }
        let isEsc = press.keyCode == Self.escKeyCode
        if press.isAutorepeat {
            return isEsc && swallowingRepeats ? .swallowRepeat : .pass
        }
        swallowingRepeats = false
        guard isEsc, !press.hasModifiers else {
            cancelledAt = nil          // the user moved on: the next Esc is the app's again
            return .pass
        }
        if dictationCancellable {
            swallowingRepeats = true
            cancelledAt = now
            return .cancelDictation
        }
        if let cancelledAt, now - cancelledAt <= afterCancelWindow {
            self.cancelledAt = nil     // only ONE press is taken for the badge
            swallowingRepeats = true
            return .dismissCancelBadge
        }
        cancelledAt = nil
        return .pass
    }
}
