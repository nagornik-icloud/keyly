import Foundation

/// Why a module has a dot in the sidebar.
///
/// There used to be ONE dot meaning two different things: "module is off" and "module is on
/// but not fully set up". The label was the same too — "Needs setup". So the app alarmed about
/// something the user did ON PURPOSE, with no way to tell it from a real problem.
///
/// Now the states differ by color: off is red, incomplete is orange.
enum ModuleAttention: Equatable {
    /// Turned off by the master toggle. A deliberate user action, not a breakage.
    case disabled
    /// On, but can't work: no hotkey or no key.
    case incomplete
    /// All set — no dot.
    case none

    static func resolve(isEnabled: Bool, hasHotKey: Bool,
                        needsKey: Bool, hasKey: Bool) -> ModuleAttention {
        // "Off" is checked FIRST: for a disabled module a missing key means nothing, and
        // showing "incomplete" on top of "off" is noise.
        guard isEnabled else { return .disabled }
        if !hasHotKey { return .incomplete }
        if needsKey && !hasKey { return .incomplete }
        return .none
    }

    /// A built-in module, judged by the same reason its header pill and its Overview row show
    /// (`moduleWarningText`): the sidebar used to know only "shortcut" and "key", so a voice with
    /// the model not downloaded had a yellow pill and row and no dot.
    static func resolve(isEnabled: Bool, hasBlocker: Bool) -> ModuleAttention {
        guard isEnabled else { return .disabled }
        return hasBlocker ? .incomplete : .none
    }

    /// The dot of a sidebar row that stands for several functions: "Layout & typos" (two cards)
    /// and "Custom commands" (every command).
    ///
    /// "Incomplete" outranks "off" here, unlike inside one module: off is a choice the person
    /// made, incomplete is something on that silently does nothing — the thing worth a look.
    /// With layout switched off and typos missing a key, the row must point at the key.
    static func worst(_ states: [ModuleAttention]) -> ModuleAttention {
        if states.contains(.incomplete) { return .incomplete }
        if states.contains(.disabled) { return .disabled }
        return .none
    }

    /// Catalog key for the label. The label must differ just like the color: otherwise the
    /// distinction lives only in color and is lost on anyone who can't tell colors apart.
    var labelKey: String? {
        switch self {
        case .disabled:   return "sidebar.moduleOff"
        case .incomplete: return "sidebar.needsSetup"
        case .none:       return nil
        }
    }
}
