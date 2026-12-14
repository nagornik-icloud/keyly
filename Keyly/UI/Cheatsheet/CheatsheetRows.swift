import Foundation

/// Collecting cheatsheet rows: what actually WORKS right now.
///
/// Built from `HotKeyInventory`, the one list of assigned shortcuts, and not from the stores
/// directly. The cheatsheet used to collect its own copy, and the two drifted: the copy checked
/// the switches of built-in modules but forgot the app launcher's, so with the launcher off the
/// cheatsheet kept promising app shortcuts that did nothing. The inventory already knows which
/// entries are live (`isActive`); the cheatsheet answers "what works now", so it shows only those.
@MainActor
enum CheatsheetRows {

    static func build() -> [CheatsheetView.Section] {
        sections(from: HotKeyInventory.build().filter(\.isActive))
    }

    /// The sections of the sidebar, in its order and under its names (sections by task):
    /// the same shortcuts must not be laid out two ways. In one flat list "Claude" on F4 could be an
    /// app or a custom command — nothing told them apart. Empty groups are left out.
    static func sections(from entries: [HotKeyInventory.Entry]) -> [CheatsheetView.Section] {
        SectionKind.allCases.compactMap { group in
            let rows = entries
                .filter { SectionKind(source: $0.source) == group }
                .map { CheatsheetView.Row(combo: $0.combo.description, title: $0.title, icon: icon(for: $0.source)) }
            return rows.isEmpty ? nil : CheatsheetView.Section(titleKey: group.titleKey, rows: rows)
        }
    }

    private enum SectionKind: CaseIterable {
        case layoutTypos, voice, custom, snippets, apps, global

        init(source: HotKeyInventory.Source) {
            switch source {
            case .module(.layoutSwitch), .module(.errorFix): self = .layoutTypos
            case .module(.voiceToText):               self = .voice
            case .customModule:                       self = .custom
            case .app:                                self = .apps
            case .snippet:                            self = .snippets
            case .undo, .snippetPalette, .cheatsheet: self = .global
            }
        }

        var titleKey: String {
            switch self {
            case .layoutTypos: return "sidebar.layoutTypos"
            case .voice:       return "module.voiceToText.title"
            case .custom:      return "sidebar.commands"
            case .snippets:    return "sidebar.snippets"
            case .apps:        return "module.appLauncher.title"
            case .global:      return "overview.section.global"
            }
        }
    }

    /// The icons of the matching sidebar and "Overview" rows. Built-in modules take theirs from
    /// `ModuleKind`; the rest repeat the names the window draws, which keeps no shared table of them.
    private static func icon(for source: HotKeyInventory.Source) -> String {
        switch source {
        case .module(.layoutSwitch): return ModuleKind.layoutSwitch.icon
        case .module(.errorFix):     return ModuleKind.errorFix.icon
        case .module(.voiceToText):  return ModuleKind.voiceToText.icon
        case .customModule:          return "sparkles"
        case .app:                   return "app.badge"
        case .snippet:               return "text.badge.plus"
        case .undo:                  return "arrow.uturn.backward"
        case .snippetPalette:        return "square.grid.2x2"
        case .cheatsheet:            return "questionmark.circle"
        }
    }
}
