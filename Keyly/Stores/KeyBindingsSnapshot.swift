import Foundation

/// Which key (and model) every feature uses — the module-to-key bindings, WITHOUT the keys.
///
/// Import clears the bindings (the export file has no keys, so a module can't be tied to one),
/// but "Revert" restored only what the file carries: after it, typos, voice and custom modules
/// stayed "not selected" although they had keys before the import. The automatic pre-import
/// backup now keeps this snapshot, so reverting puts the bindings back.
///
/// Only ids, provider names and model names — never a key value. It goes into the automatic
/// backup on this Mac and never into an export: on another Mac these ids point at nothing.
struct KeyBindingsSnapshot: Codable, Equatable {
    var errorFix: APIKeySelection
    var voiceToText: APIKeySelection
    /// `nil` — processing follows the recognition key ("same as recognition").
    var textPolish: TextPolishSelection?
    var customModules: [UUID: APIKeySelection]

    /// What applying a settings file does to the bindings.
    enum OnApply: Equatable {
        /// The file carries bindings (it is this Mac's automatic backup) — put them back; ones that
        /// point at a key deleted since then become "not selected" in the store.
        case restore(KeyBindingsSnapshot)
        /// An export file: it can't carry bindings, and the old ones may not fit what came in.
        case clear
        /// Reverting to a backup made before backups kept bindings: there is nothing to restore,
        /// and clearing would only lose more.
        case keep
    }

    /// `isRevert` — the file is the automatic backup being reverted to (no new backup is made).
    static func onApply(fileBindings: KeyBindingsSnapshot?, isRevert: Bool) -> OnApply {
        if let fileBindings { return .restore(fileBindings) }
        return isRevert ? .keep : .clear
    }
}
