import Foundation

/// Where one row of the Overview "Features" list stands — PURE, no UI or system calls.
///
/// The row used to look only at its own settings (shortcut, key, model) and said "working" right
/// under a "Readiness" card that listed no Accessibility, dead key presses, no microphone or a
/// broken key — the screen contradicted itself on the one thing it is for. A row of two functions
/// ("Layout & typos") also hid the shortcut of the half that worked behind the reason of the half
/// that didn't, so a newcomer without a key read that the layout switch needs one.
enum FeatureRowStatus: Equatable {
    /// Everything that is on works; the shortcuts that start it (none for a list of its own shortcuts).
    case works(shortcuts: [String])
    /// Some parts work — their shortcuts — and one does not: named, with its reason.
    case partly(shortcuts: [String], blockedPart: String, blocker: Blocker)
    /// On, but nothing in the row can work.
    case setup(Blocker)
    /// A breakage that silences every shortcut at once, whatever the row's own settings.
    case broken(SharedBreakage)
    /// Switched off on purpose.
    case off
    /// Nothing created yet (no commands, no snippets) — not a fault.
    case none

    /// The "Readiness" items that stop the WHOLE app, not one function.
    enum SharedBreakage: Equatable {
        /// No Accessibility permission.
        case noAccess
        /// Permission is there, but key presses do not reach Keyly (the event tap is dead).
        case keysNotArriving
    }

    /// Why one part can't work.
    enum Blocker: Equatable {
        /// Dictation without microphone permission.
        case noMicrophone
        /// The key the part runs on is set, but the provider refuses it ("Readiness": broken key).
        case keyBroken
        /// The part's own missing setting — the module screen's header pill, word for word.
        case setting(String)
    }

    /// Which functions the broken keys silence.
    struct KeyBreakage: Equatable {
        var errorFix = false
        var voice = false
        var commands = false
    }

    /// One function inside a row: "Layout & typos" holds two, every other row one.
    struct Part: Equatable {
        /// How the row names this part when the other one works ("typos: key needed").
        var name: String
        var isEnabled: Bool
        /// Its own reason not to work; nil — nothing missing.
        var reason: String?
        /// Its shortcut as keycap glyphs; nil — none to show (app launcher: one per app).
        var shortcut: String?
        var usesMicrophone = false
        /// Runs on a key that "Readiness" lists as broken (`keyBreakage`).
        var keyBroken = false
    }

    /// Reads the broken keys' uses — the same `APIKeyUsage.uses` the key list and "Readiness" go by,
    /// not a second map — as the functions they silence. A use only counts where the key is
    /// actually called: recognition only in the cloud, processing only at a level that needs the AI,
    /// a command only while it is on.
    static func keyBreakage(uses: [APIKeyUsage.Use], voiceInCloud: Bool, processingUsesAI: Bool,
                            enabledCommands: Set<UUID>) -> KeyBreakage {
        var out = KeyBreakage()
        for use in uses {
            switch use {
            case .errorFix:              out.errorFix = true
            case .voice(.both):          out.voice = out.voice || voiceInCloud || processingUsesAI
            case .voice(.recognition):   out.voice = out.voice || voiceInCloud
            case .voice(.processing):    out.voice = out.voice || processingUsesAI
            case .customModule(let id):  out.commands = out.commands || enabledCommands.contains(id)
            }
        }
        return out
    }

    /// Without Accessibility nothing can arrive at all, so a dead tap on top of it says nothing new:
    /// the row names the cause the person can fix first — the same order "Readiness" lists them in.
    static func sharedBreakage(noAccess: Bool, keysNotArriving: Bool) -> SharedBreakage? {
        if noAccess { return .noAccess }
        if keysNotArriving { return .keysNotArriving }
        return nil
    }

    static func resolve(_ parts: [Part], isEmpty: Bool = false, shared: SharedBreakage?,
                        microphoneMissing: Bool) -> FeatureRowStatus {
        if isEmpty { return .none }
        // Off parts are left out of the verdict: someone who switched typo correction off on purpose
        // must not read "set up: key needed" for it. Off also outranks a shared breakage — the
        // person turned it off, it is not something broken to them.
        let on = parts.filter(\.isEnabled)
        if on.isEmpty { return .off }
        if let shared { return .broken(shared) }

        func blocker(_ part: Part) -> Blocker? {
            // Breakages "Readiness" lists come before the part's own settings, so the row names the
            // card above it: a missing shortcut is useless to fix while dictation can't hear or the
            // key is refused.
            if part.usesMicrophone && microphoneMissing { return .noMicrophone }
            if part.keyBroken { return .keyBroken }
            return part.reason.map(Blocker.setting)
        }
        let working = on.filter { blocker($0) == nil }
        let shortcuts = working.compactMap(\.shortcut)
        guard let blocked = on.first(where: { blocker($0) != nil }), let why = blocker(blocked) else {
            return .works(shortcuts: shortcuts)
        }
        if working.isEmpty { return .setup(why) }
        return .partly(shortcuts: shortcuts, blockedPart: blocked.name, blocker: why)
    }
}
