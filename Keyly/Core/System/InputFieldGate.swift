import Foundation

/// "May the layout switch / typo fix act here?" — a PURE decision over facts already collected.
///
/// Both features send synthetic keys (⌘⇧←, ⌘C, ⌘A, ⌘V, a typed word) to whatever has keyboard
/// focus. Outside a text field those keys do damage: in Finder typing starts a search by file
/// name, on a web page letters are the site's hotkeys, in Safari ⌘⇧← switches tabs, and an open
/// menu takes the keystrokes as type-to-select. So these two features act ONLY where a field is
/// proven, and refuse everywhere else ("better a refusal than a spoiled input").
///
/// Voice, modules and snippets keep their own, looser checks: they paste a result and do not
/// select or retype anything.
///
/// No AppKit/ApplicationServices import: the rules are tested in the logic package.
enum InputFieldGate {

    enum Feature: Equatable {
        case layoutSwitch
        case errorFix
    }

    /// What the keyboard focus itself says, from the system-wide focus.
    enum FocusField: Equatable {
        /// A writable text element (value settable / `AXEditable` / text role, an editable web
        /// document, or the focused editable inside a focused container).
        case proven
        /// Clearly not a field: a list, a button, plain web page text, read-only text.
        case notField
        /// The app said nothing useful (an Electron or web view without an accessibility tree).
        case silent
    }

    struct Facts: Equatable {
        /// A menu (menu bar, context or status item) is open: keystrokes go to the menu, although
        /// the app's focus underneath still points at its text view.
        var menuOpen = false
        /// The element holding keyboard focus belongs to a terminal.
        var focusIsTerminal = false
        var focus: FocusField = .silent
        /// The characters the user just typed sit right before the caret. Heard only where the
        /// focus said nothing (`.silent`).
        var echo: TypedEcho.Verdict = .noEvidence
        /// The app is never woken (the VS Code family: waking buys nothing there and older forks
        /// react with screen-reader prompts), so its silence is expected, not "no field".
        var axSilentByDesign = false
    }

    enum Refusal: Equatable {
        case menuOpen
        /// The focus itself says it is not a field (a list, a button, page text).
        case noField
        /// The app said nothing and the typing echo didn't prove a field: the user may well be IN
        /// a field the app doesn't show to the system (Electron, web views). The refusal is the
        /// same, the words are not: "no text field" would be a lie to someone typing in one.
        case fieldUnseen
        /// Typo fixing in a terminal: there is nothing to select and replace — ⌘V would type the
        /// model's answer into the command line.
        case terminal
    }

    enum Verdict: Equatable {
        /// A field is proven: the feature runs its normal path.
        case proceed
        /// Layout switch in a terminal: erase the typed word and paste it converted.
        case terminalRetype
        /// The app is silent by design: the behavior from before this gate (layout on recent
        /// typing; typo fix only on a selection taken with ⌘C, never ⌘A).
        case legacy
        case refuse(Refusal)

        /// Whether the destructive ⌘A ("take the whole field") is allowed.
        var allowsSelectAll: Bool { self == .proceed }
    }

    /// The order is a law, not style: an open menu beats everything (the focus underneath lies),
    /// a terminal has its own path before any field proof (its input is a read-only text area),
    /// then the focus answer. The echo speaks only where the focus said nothing: an explicit "not a
    /// field" is not overturned by a matching tail — the typed buffer has no age limit, and a short
    /// stale word can coincide with read-only text before a caret.
    static func decide(_ feature: Feature, _ facts: Facts) -> Verdict {
        if facts.menuOpen { return .refuse(.menuOpen) }
        if facts.focusIsTerminal {
            return feature == .layoutSwitch ? .terminalRetype : .refuse(.terminal)
        }
        switch facts.focus {
        case .proven:
            return .proceed
        case .notField:
            return .refuse(.noField)
        case .silent:
            if facts.echo == .confirmed { return .proceed }
            return facts.axSilentByDesign ? .legacy : .refuse(.fieldUnseen)
        }
    }
}
