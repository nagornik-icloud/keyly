import SwiftUI

/// A menu item that carries the macOS check mark when it is the selected one.
///
/// The items used to be `Label(title, systemImage: selected ? "checkmark" : "…")`. Current macOS
/// draws no icons in these menus, so the selected item carried no mark at all — in every key,
/// model, language and microphone menu (seen on macOS 27). A `Toggle` becomes a menu
/// item with the native check state, which the system always draws.
struct MenuCheckItem: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        // Picking the already selected item calls `action` again — selection is idempotent.
        Toggle(isOn: Binding(get: { isOn }, set: { _ in action() })) {
            Text(verbatim: title)
        }
    }
}
