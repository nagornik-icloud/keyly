import SwiftUI

/// The three main shortcuts on the guide's "Keys" step: layout · typos · voice — each in its own
/// card with a try-out field beside the shortcut and a line under it (the step fills both slots).
/// They can be changed right here: the recorder is the same as on the module screens, so recording
/// behavior and conflict resolution live in one place instead of being duplicated for the guide.
struct WizardHotkeyRows<Field: View, Note: View>: View {

    /// `true` in a QA snapshot: `ImageRenderer` does not capture `NSViewRepresentable` (the recorder comes out
    /// as a yellow placeholder), so there we draw a keycap with the current combination; the step becomes
    /// actually checkable, not "nominally captured".
    var snapshot: Bool = false
    /// The try-out field between the name and the shortcut.
    let field: (WizardTryOut) -> Field
    /// The line under the row: the try-out's instruction, or what stands in its way. Gets the
    /// row's current combination (`nil` — cleared).
    let note: (WizardTryOut, KeyCombo?) -> Note

    init(snapshot: Bool = false,
         @ViewBuilder field: @escaping (WizardTryOut) -> Field,
         @ViewBuilder note: @escaping (WizardTryOut, KeyCombo?) -> Note) {
        self.snapshot = snapshot
        self.field = field
        self.note = note
    }

    @AppStorage(SettingsKeys.layoutHotKey) private var layoutData: Data?
    @AppStorage(SettingsKeys.errorFixHotKey) private var errorFixData: Data?
    @AppStorage(SettingsKeys.voiceHotKey) private var voiceData: Data?

    /// The combination just recorded is taken: by the system, by another of these rows, or by a
    /// shortcut set elsewhere. The guide used to write it as is — two features on one combination,
    /// and whichever registered first fired, with no explanation.
    @State private var conflict: HotKeyConflict?

    /// The name column: one width for the three rows, so the try-out fields start in one line.
    private static var titleWidth: CGFloat { 168 }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            row(.layout, "wizard.hotkeys.layout".loc, fieldID: HotKeyFieldID.layout,
                binding(for: $layoutData, fieldID: HotKeyFieldID.layout))
            row(.errorFix, "wizard.hotkeys.errorFix".loc, fieldID: HotKeyFieldID.errorFix,
                binding(for: $errorFixData, fieldID: HotKeyFieldID.errorFix))
            row(.voice, "wizard.hotkeys.voice".loc, fieldID: HotKeyFieldID.voice,
                binding(for: $voiceData, fieldID: HotKeyFieldID.voice))
        }
    }

    private func row(_ tryOut: WizardTryOut, _ title: String, fieldID: String,
                     _ combo: Binding<KeyCombo?>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.fg)
                    // The first time the guide names a combination — by words too: a newcomer does
                    // not read "⌥⌘L". The field keeps the keycaps, as everywhere else.
                    if let combo = combo.wrappedValue {
                        Text(combo.spelledOut)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.fgMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(width: Self.titleWidth, alignment: .leading)
                shortcut(tryOut, fieldID: fieldID, combo)
            }
            note(tryOut, combo.wrappedValue)
        }
        .padding(Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.Colors.surface)
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .stroke(Theme.Colors.border, lineWidth: 1))
        )
    }

    /// The try-out field and the shortcut field. While the row's conflict banner is up, the banner
    /// gets the try-out's width: it is far wider than the field, and squeezed beside a text field
    /// it broke into a column of single words. The try-out comes back once the conflict is settled.
    @ViewBuilder
    private func shortcut(_ tryOut: WizardTryOut, fieldID: String, _ combo: Binding<KeyCombo?>) -> some View {
        if snapshot {
            field(tryOut)
            // The field as it stands in the row — hugging its value: the frame must judge the row
            // the guide really shows.
            HotKeyFieldSnapshot(combo: combo.wrappedValue)
        } else if let banner = conflictBanner(for: fieldID) {
            KeylyHotKeyField(keyCombo: combo, conflict: banner, fieldEdge: .trailing)
        } else {
            field(tryOut)
            KeylyHotKeyField(keyCombo: combo, conflict: nil, fieldEdge: .trailing)
                // Its own width, not half the row: the field fills its column to the edge by design.
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    /// `KeyCombo` is stored encoded in `UserDefaults`; the guide reads and writes it the same
    /// way as other screens so the values do not diverge in format. A taken combination is not
    /// written: the field shows who holds it, the same banner as on the module screens.
    private func binding(for data: Binding<Data?>, fieldID: String) -> Binding<KeyCombo?> {
        Binding(
            get: {
                guard let raw = data.wrappedValue else { return nil }
                return try? JSONDecoder().decode(KeyCombo.self, from: raw)
            },
            set: { combo in
                let assign = {
                    data.wrappedValue = combo.flatMap { try? JSONEncoder().encode($0) }
                    NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
                }
                if let combo, let owner = Self.owner(of: combo, except: fieldID) {
                    conflict = HotKeyConflict(fieldID: fieldID, owner: owner) {
                        Self.release(owner)
                        assign()
                        conflict = nil
                    }
                    return
                }
                conflict = nil
                assign()
            }
        )
    }

    private func conflictBanner(for fieldID: String) -> KeylyHotKeyField.Conflict? {
        guard let conflict, conflict.fieldID == fieldID else { return nil }
        return KeylyHotKeyField.Conflict(
            message: conflict.owner.message,
            // Only holders stored as plain settings are freed from here. Snippets, apps and custom
            // modules live in lists the main window keeps its own copy of; freeing them behind its
            // back would be overwritten. Their banner names the holder, and another combination is
            // one press away.
            onReassign: Self.isReleasableHere(conflict.owner) ? conflict.apply : nil,
            onDismiss: { self.conflict = nil }
        )
    }

    /// Who already holds `combo`, besides the row being recorded: the system first, then every
    /// assigned shortcut of the app (the same inventory the "All hotkeys" screen shows).
    private static func owner(of combo: KeyCombo, except fieldID: String) -> HotKeyConflictOwner? {
        if SystemHotKeys.isReserved(combo) { return .system }
        guard let holder = HotKeyInventory.build().first(where: { $0.combo == combo && $0.fieldID != fieldID }) else {
            return nil
        }
        switch holder.source {
        case .module(let builtin):  return .module(builtin)
        case .undo:                 return .global(.undo)
        case .snippetPalette:       return .global(.snippetPalette)
        case .cheatsheet:           return .global(.cheatsheet)
        case .customModule(let id): return .customModule(id: id, name: holder.title)
        case .app(let id):          return .app(id: id, name: holder.title)
        case .snippet(let id):      return .snippet(id: id, title: holder.title)
        }
    }

    private static func isReleasableHere(_ owner: HotKeyConflictOwner) -> Bool {
        settingsKey(of: owner) != nil
    }

    /// Where a holder's combination is stored, for the holders stored as plain settings.
    private static func settingsKey(of owner: HotKeyConflictOwner) -> String? {
        switch owner {
        case .module(.layoutSwitch):   return SettingsKeys.layoutHotKey
        case .module(.errorFix):       return SettingsKeys.errorFixHotKey
        case .module(.voiceToText):    return SettingsKeys.voiceHotKey
        case .global(.undo):           return SettingsKeys.undoHotKey
        case .global(.snippetPalette): return SettingsKeys.snippetPaletteHotKey
        case .global(.cheatsheet):     return SettingsKeys.cheatsheetHotKey
        case .system, .app, .customModule, .snippet: return nil
        }
    }

    /// Frees the combination from its previous holder — otherwise "Reassign" would leave the same
    /// combination on two features.
    private static func release(_ owner: HotKeyConflictOwner) {
        guard let key = settingsKey(of: owner) else { return }
        UserDefaults.standard.removeObject(forKey: key)
        NotificationCenter.default.post(name: .customHotKeyChanged, object: nil)
    }
}
