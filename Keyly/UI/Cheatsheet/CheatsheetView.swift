import AppKit
import SwiftUI

/// Cheatsheet of active shortcuts.
///
/// The product is all about hotkeys, but the only way to recall an assignment was to open the window
/// and scroll through screens — exactly when your hands are busy with something else. A floating
/// window above all others shows everything at once and closes with the same keypress, Esc or a
/// click outside (`PanelDismissMonitor`).
struct CheatsheetView: View {
    struct Row: Identifiable {
        let id = UUID()
        let combo: String
        let title: String
        /// SF Symbol of the matching "Overview" row.
        let icon: String
    }

    /// A group of "Overview" (modules, my modules, apps, snippets, global) with its rows.
    struct Section: Identifiable {
        let id = UUID()
        let titleKey: String
        let rows: [Row]
    }

    let sections: [Section]

    static let width: CGFloat = 420
    /// Height ceiling: past it the list scrolls. Below it the window takes the content's height
    /// (`CheatsheetController.height(for:)`).
    ///
    /// Raised from 480 with the group headings (~30 pt per group): ten typical shortcuts in five
    /// groups take ~515 pt, and at 480 the last group would hide below the edge — with no scroll
    /// bars in the product, nothing would say it is there. 600 still fits under the 18 % top inset
    /// of a 13" screen (visible height ~875 pt).
    ///
    /// 600 was still a fixed cap: with a few custom commands and apps the GLOBAL group (snippet
    /// palette, the cheatsheet itself) fell below the edge — the one place that names the palette
    /// shortcut hid it (found 20.12.2026). Now the cap is what the screen allows under the same
    /// 18 % top inset, never less than 600.
    /// Where the cheatsheet opens: the screen under the mouse, else the main one.
    @MainActor static func targetScreen() -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    }

    @MainActor static var maxHeight: CGFloat {
        // The SAME screen the controller places the panel on (the one under the mouse), not
        // `NSScreen.main`: with a tall external monitor holding the key window, a cap measured
        // there pushed the panel's top off a smaller laptop screen (review 20.12.2026).
        let visible = CheatsheetView.targetScreen()?.visibleFrame.height ?? 875
        return max(600, floor(visible * (1 - FloatingPlacement.topInsetFraction)) - 24)
    }

    /// Gallery capture. `ImageRenderer` doesn't draw `ScrollView` content — it comes out empty,
    /// and the window in the frame looks like an empty frame with a title. Same class as with
    /// live `TextField` (see `APIKeyRowView`): the single source of truth with the real screen
    /// is kept, only the container is swapped.
    var snapshot = false

    @ViewBuilder
    private func scrollOrPlain<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        if snapshot { content() } else { ScrollView { content() } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("cheatsheet.title".loc)
                    .font(Theme.Typography.bodyEmphasis)
                    .foregroundStyle(Theme.Colors.fg)
                Spacer(minLength: Theme.Space.m)
                Text("cheatsheet.close".loc)
                    .font(Theme.Typography.mono(10))
                    .foregroundStyle(Theme.Colors.fgDim)
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)

            Divider().overlay(Theme.Colors.border)

            if sections.isEmpty {
                // An empty cheatsheet says so too: otherwise the window looks broken.
                Text("cheatsheet.empty".loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .padding(Theme.Space.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                scrollOrPlain {
                    // Grouped LIKE ON "OVERVIEW": same group names, same order, same icons. A flat
                    // list made the eye run through everything, and a custom module and an app
                    // with the same name ("Claude") looked identical.
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        ForEach(sections) { section in
                            VStack(alignment: .leading, spacing: 0) {
                                SectionLabel(text: section.titleKey.loc)
                                    .padding(.horizontal, Theme.Space.l)
                                    .padding(.top, Theme.Space.s)
                                    .padding(.bottom, Theme.Space.xs)
                                ForEach(section.rows) { row in rowView(row) }
                            }
                        }
                    }
                    .padding(.vertical, Theme.Space.xs)
                }
            }
        }
        .frame(width: Self.width)
        .frame(maxHeight: snapshot ? nil : Self.maxHeight)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.Colors.bg)
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .stroke(Theme.Colors.borderStrong, lineWidth: 1))
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    /// The row is laid out LIKE ON "OVERVIEW": icon, name on the left, bright, key on the right in
    /// a keycap. It used to be the other way round.
    ///
    /// Three problems at once. (1) The shortcut was bare monospace, while EVERYWHERE else in the
    /// product a hotkey sits in a `HotkeyChip` frame; the cheatsheet, the only surface made entirely
    /// of hotkeys, was the only one where they didn't look like keys. (2) The emphasis was inverted:
    /// the key was #EDEDED (17:1) and the action name #8A8A8A (5.8:1) — people scan the names, and
    /// they were three times dimmer. (3) The 92pt column was never filled (the widest real shortcut
    /// is 72pt), leaving up to 91pt of empty space, while the labels got truncated.
    private func rowView(_ row: Row) -> some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: row.icon)
                .font(.system(size: 13))
                .foregroundStyle(Theme.Colors.fgMuted)
                .frame(width: 20)
            Text(row.title)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.Colors.fg)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: Theme.Space.m)
            HotkeyChip(text: row.combo)
        }
        .padding(.horizontal, Theme.Space.l)
        .frame(height: 32)
    }
}
