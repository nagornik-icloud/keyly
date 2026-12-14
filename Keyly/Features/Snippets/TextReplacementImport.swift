import Foundation

/// macOS "Text Replacements" (System Settings → Keyboard → Text Replacements) brought over as
/// snippets, so a person moving to Keyly doesn't retype them by hand.
///
/// Where the list lives: macOS keeps it in `~/Library/KeyboardServices/TextReplacements.db` and
/// mirrors it into the global defaults domain under `NSUserDictionaryReplacementItems` — the copy
/// Cocoa text views read. An app without a sandbox (Keyly) reads that key through
/// `UserDefaults.standard` with no permission prompt. Items are dictionaries
/// `replace` (what is typed), `with` (the phrase), `on` (1). Keyly only reads it; the macOS list
/// stays as it was.
enum TextReplacementImport {

    static let defaultsKey = "NSUserDictionaryReplacementItems"

    struct Item: Equatable {
        let shortcut: String
        let phrase: String
    }

    /// Why a replacement is not brought over. Each one is named to the user before importing.
    enum SkipReason: Equatable {
        /// One character never fires as an abbreviation (the snippet editor's rule).
        case tooShort
        /// The typed sequence breaks at a space, so the abbreviation would never fire.
        case hasSpace
        /// Another snippet already has this abbreviation, with other text.
        case taken
        /// Overlaps another abbreviation: one of the two would never fire.
        case overlaps(String)
    }

    struct Skipped: Equatable {
        let item: Item
        let reason: SkipReason
    }

    struct Plan: Equatable {
        /// What becomes new snippets.
        var toAdd: [Item] = []
        /// Already in Keyly with the same abbreviation and the same text — a repeated import adds nothing.
        var alreadyThere = 0
        var skipped: [Skipped] = []
    }

    // MARK: - Reading

    static func systemItems(from defaults: UserDefaults = .standard) -> [Item] {
        parse(defaults.array(forKey: defaultsKey))
    }

    /// Entries without an abbreviation or a phrase are not replacements; an entry switched off
    /// (`on` = 0) is not used by macOS either.
    static func parse(_ raw: [Any]?) -> [Item] {
        (raw ?? []).compactMap { entry in
            guard let dict = entry as? [String: Any],
                  let shortcut = (dict["replace"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let phrase = dict["with"] as? String,
                  !shortcut.isEmpty,
                  !phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            if let on = dict["on"] as? NSNumber, !on.boolValue { return nil }
            return Item(shortcut: shortcut, phrase: phrase)
        }
    }

    // MARK: - Planning

    /// What an import would do with `existing` snippets, judged by the same rules as the snippet
    /// editor, so nothing is created that the editor would have refused. Items are checked in
    /// order against the snippets AND the items already accepted: two system entries that overlap
    /// each other don't both get in.
    static func plan(_ items: [Item], existing: [Snippet]) -> Plan {
        var plan = Plan()
        var pool = existing
        for item in items {
            let key = item.shortcut.lowercased()
            if pool.contains(where: { snippet in
                snippet.content == item.phrase && snippet.triggers.contains { $0.lowercased() == key }
            }) {
                plan.alreadyThere += 1
                continue
            }
            if item.shortcut.count < 2 {
                plan.skipped.append(Skipped(item: item, reason: .tooShort))
                continue
            }
            if item.shortcut.rangeOfCharacter(from: .whitespacesAndNewlines) != nil {
                plan.skipped.append(Skipped(item: item, reason: .hasSpace))
                continue
            }
            if let other = SnippetSearch.conflictingTrigger(for: item.shortcut, existing: pool, excluding: nil) {
                let reason: SkipReason = other.lowercased() == key ? .taken : .overlaps(other)
                plan.skipped.append(Skipped(item: item, reason: reason))
                continue
            }
            plan.toAdd.append(item)
            pool.append(snippet(for: item))
        }
        return plan
    }

    /// A replacement as a snippet. "After space or Enter" — macOS replaces at the end of a word
    /// too, and this mode never fires inside a longer word. No name: the list shows the start of
    /// the text, as it does for any unnamed snippet.
    static func snippet(for item: Item) -> Snippet {
        Snippet(name: nil, content: item.phrase, triggers: [item.shortcut], triggerMode: .afterSeparator)
    }
}
