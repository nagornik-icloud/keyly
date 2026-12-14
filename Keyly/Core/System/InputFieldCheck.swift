import AppKit

/// Collects the facts for `InputFieldGate` from the live system and returns its verdict.
///
/// Three independent sources, each answering a question AX alone gets wrong:
///  - the window list — is a menu open (the app's focus underneath still says "text view");
///  - the keyboard focus — is it a writable element, and whose (Spotlight is not Finder);
///  - the typed-text echo — are the characters the user just typed sitting before the caret.
/// Read-only: no keys, no clipboard. Runs before the first synthetic keystroke.
@MainActor
enum InputFieldCheck {

    struct Result {
        let verdict: InputFieldGate.Verdict
        /// One line for the log and the debug probe: verdict, facts, signals, time.
        let summary: String
        /// The process holding keyboard focus at the check, for `focusLeft(sinceOwner:)`.
        let owner: pid_t?
    }

    /// `typed` — the characters typed continuously just before the hotkey ("" when the feature
    /// acts on a selection: there is nothing to echo).
    static func evaluate(_ feature: InputFieldGate.Feature, typed: String) -> Result {
        let started = ProcessInfo.processInfo.systemUptime
        let menuOpen = MenuTracking.isMenuOpen()
        let evidence = CaretProbe.focusEvidence()
        let owner = evidence.owner
        var facts = InputFieldGate.Facts(
            menuOpen: menuOpen,
            focusIsTerminal: TerminalTargets.isTerminal(bundleID: owner?.bundleIdentifier),
            focus: evidence.field,
            axSilentByDesign: owner.map(AXTreeWaker.isSilentByDesign) ?? false)
        // The echo is read only when the focus said nothing: it costs two more AX calls, a proven
        // field needs no second proof, and the gate does not let it overturn "not a field".
        var echoNote = "skip"
        if !menuOpen, !facts.focusIsTerminal, evidence.field == .silent, !typed.isEmpty,
           let element = evidence.element {
            facts.echo = TypedEcho.judge(textBeforeCaret: FocusedText.beforeCaret(in: element), typed: typed)
            echoNote = "\(facts.echo)"
        }
        let verdict = InputFieldGate.decide(feature, facts)
        let ms = Int((ProcessInfo.processInfo.systemUptime - started) * 1000)
        let summary = "\(verdict) | menu=\(menuOpen) terminal=\(facts.focusIsTerminal) focus=\(evidence.field) "
            + "echo=\(echoNote) silentByDesign=\(facts.axSilentByDesign) | \(ms)ms | "
            + evidence.signals.joined(separator: " | ")
        Log.info(.caret, "[gate.\(feature)] \(summary)")
        return Result(verdict: verdict, summary: summary, owner: owner?.processIdentifier)
    }

    /// Right before a paste that comes seconds after `evaluate` (a model request runs in between):
    /// has the keyboard focus left the field — to another app, into a menu, onto a non-field?
    /// A silent focus in the same app is not "left": that is how an Electron field answers.
    static func focusLeft(sinceOwner owner: pid_t?) -> Bool {
        if MenuTracking.isMenuOpen() { return true }
        let evidence = CaretProbe.focusEvidence()
        if evidence.field == .notField { return true }
        guard let owner, let now = evidence.owner?.processIdentifier else { return false }
        return now != owner
    }
}
