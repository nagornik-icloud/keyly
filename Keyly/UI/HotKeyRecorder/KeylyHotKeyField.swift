import SwiftUI

/// Hotkey recording field: recorder, actions menu ("Remove", "Restore default") and problem messages.
///
/// The "bare" key warning no longer STAYS on screen: the yellow line "while Keyly is running, F5
/// will stop working in other apps" sat under every field and in every list row — the launcher
/// screen had four of them in a row. The fact is true, but people learn it once and would read it
/// every time they open the screen.
///
/// Removing the warning ENTIRELY was a mistake: the problem was the REPETITION, not the fact; after
/// removal a user would assign "]" and "]" silently stopped typing in all apps, without a single
/// hint as to why. The dead-code gate caught it: `BareKeyWarning` was still covered by seven tests
/// that guarded nothing, because the product never called it.
///
/// Now it is shown EXACTLY at the moment of assignment — while the user is looking at the field they
/// just pressed keys in — and disappears the next time the screen opens: `@State` lives no longer than
/// the view. Not a single permanent yellow triangle remains on screen.
///
/// The remaining messages require ACTION and therefore live right at the field: a taken shortcut
/// (can be taken over) and a registration failure (another one must be chosen).
struct KeylyHotKeyField: View {

    /// Message that the shortcut is already taken. Lives HERE, not in a modal window: the user is
    /// looking at the field they just pressed keys in, and the answer must be right there.
    struct Conflict {
        let message: String
        /// Take the shortcut away from whoever currently uses it. `nil` means there's no one to take it from (the system).
        let onReassign: (() -> Void)?
        let onDismiss: () -> Void
    }

    @Binding var keyCombo: KeyCombo?
    var conflict: Conflict?
    /// Field identifier (`HotKeyFieldID`) — used by the field to learn whether the system rejected
    /// the registration of this particular shortcut.
    var fieldID: String?
    /// Remove the shortcut. The action lives INSIDE the component: outside it ended up after the whole
    /// column, and the column is wider than the field because of messages — so the ✕ drifted a hundred
    /// and fifty points to the right of the field it belongs to.
    var onClear: (() -> Void)?
    /// The out-of-the-box shortcut of this field, or `nil` where there is none.
    ///
    /// Gives the menu "Restore default". Without it the only way back after "Remove" was to
    /// remember the combination and record it again, or to reset ALL shortcuts in Settings.
    /// Restoring writes through the same binding as recording, so a default that is taken
    /// by now raises the usual conflict under the field instead of landing twice.
    var defaultCombo: KeyCombo?
    /// Which edge the field ITSELF is pinned to inside the messages column.
    ///
    /// Messages are wider than the field, so the column stretches to fit them.
    /// In a launcher row the field sits after a `Spacer()` — and at the moment of assignment it slid
    /// about 200pt left from under the cursor that had just clicked it. Pinning the field to the edge
    /// it lives at lets the message grow the other way: the field stays put, only the text moves.
    var fieldEdge: HorizontalAlignment = .leading

    /// The setting name INSIDE the row — then the field is drawn as a full-width horizontal strip.
    /// `nil` means a bare field, as in lists and the wizard.
    ///
    /// The strip solves exactly the complaint that started the redesign: "the hotkey is hidden
    /// somewhere on the right while taking up a huge width, even though it will literally contain one
    /// or two characters". The STRIP holds the row width, the field stays small and sits on the left,
    /// next to its name.
    var rowLabel: String?

    @ObservedObject private var registration = HotKeyRegistrationStatus.shared

    /// The "assigned just now" state lives in a shared object, not in `@State`: otherwise only the
    /// field itself could draw the message — and then it would inevitably widen the field's column.
    /// See `BareKeyNoticeStatus`.
    @ObservedObject private var bareKeyNotice = BareKeyNoticeStatus.shared

    /// Whether the field draws the warning ITSELF.
    ///
    /// `false` where a 360pt-wide message breaks the row layout: the caller then owns the layout
    /// and places `BareKeyNoticeRow` wherever it fits.
    var rendersBareKeyNotice = true

    /// What will break in the system because of the bare key just assigned, or `nil`.
    private var freshBareKeyWarning: String? {
        bareKeyNotice.message(fieldID: fieldID, combo: keyCombo)
    }

    private var canRemove: Bool { keyCombo != nil && onClear != nil }

    /// The default worth offering: none when the field already holds it.
    private var restorableDefault: KeyCombo? {
        guard let defaultCombo, defaultCombo != keyCombo else { return nil }
        return defaultCombo
    }

    private var registrationFailed: Bool {
        guard keyCombo != nil, let fieldID else { return false }
        return registration.isFailed(fieldID)
    }

    var body: some View {
        VStack(alignment: fieldEdge, spacing: 6) {
            // Messages (conflict, registration failure, bare key) go UNDER the strip, not inside it:
            // they are far wider than the field and would inflate the strip on every taken shortcut.
            if let rowLabel {
                lyingRow(label: rowLabel)
            } else {
                fieldWithMenu
                    // Shrink to content so the "…" sits right next to the field instead of drifting
                    // to the edge of a wider message.
                    .fixedSize(horizontal: true, vertical: true)
                    .frame(maxWidth: .infinity,
                           alignment: fieldEdge == .trailing ? .trailing : .leading)
            }

            if registrationFailed {
                // Separate from the conflict: a conflict is "taken inside Keyly, can be taken over",
                // here the shortcut is held by something outside, and the only option is to pick another.
                // Full width, like the conflict banner: capped at 360pt this one line broke into a
                // column with the card empty beside it.
                Label {
                    Text("hotkey.registrationFailed".loc)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                } icon: {
                    Image(systemName: "bolt.slash.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.Colors.danger)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let conflict {
                HotKeyConflictBannerView(conflict: conflict)
            }

            if rendersBareKeyNotice, let freshBareKeyWarning {
                BareKeyNoticeView(message: freshBareKeyWarning)
                    .transition(.opacity)
            }
        }
        .animation(KeylyMotion.standard, value: freshBareKeyWarning)
        .onChange(of: keyCombo) { _, combo in
            // Mark ONLY the assignment. A reset (`nil`) removes the mark, otherwise assigning the
            // same key again wouldn't count as new.
            guard let fieldID else { return }
            bareKeyNotice.report(fieldID: fieldID, combo: combo)
        }
        .onDisappear {
            // "Learned once": forget when leaving the screen — next time it opens a saved bare key
            // stays silent.
            guard let fieldID else { return }
            bareKeyNotice.forget(fieldID: fieldID)
        }
    }

    /// The field and the actions menu. The menu is "…", not ✕: a cross to the right of the
    /// hotkey doesn't fit the style here.
    ///
    /// The menu belongs to the HOTKEY ROW, not the module. The first idea was to put removal into
    /// the module's "…" — but only custom modules have that menu (`OnboardingView+CustomModules`),
    /// while Layout, Typos, Voice and Launcher don't: removal would become unreachable on four
    /// screens out of five.
    @ViewBuilder
    private var fieldWithMenu: some View {
        HStack(spacing: 6) {
            field
            if hasMenu {
                Menu {
                    // "Remove", not "Reset": Settings has "Reset hotkeys", which RESTORES the
                    // defaults, and the same word here erased the shortcut — people chose it to
                    // get ⌥⌘Z back and were left with no key at all.
                    if canRemove, let onClear {
                        Button("hotkey.remove".loc, action: onClear)
                    }
                    if let restorableDefault {
                        Button("hotkey.restoreDefault".loc(restorableDefault.description)) {
                            keyCombo = restorableDefault
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: Self.menuGlyphSize))
                        .foregroundStyle(Theme.Colors.fgDim)
                        // The name goes ON THE LABEL, not only on the menu. The menu button takes
                        // its AX title from the label's content — the "ellipsis" symbol, "More" — and
                        // a name set on the menu from outside reached it on some screens and not on
                        // others: on a custom command's screen this "…" read "More", while the
                        // header "…" of the same screen, named inside its label, read its own name
                        // (checked in the AX tree).
                        .accessibilityLabel("hotkey.actions".loc)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                // A project helper, not `.frame(width: 22)`: the target was 22×15pt vs 26×26pt for
                // the same "…" in the module header — the smallest clickable element on the screen
                // turned out to be the only entry point to the hotkey actions. Outside the label: a
                // frame inside it does not grow the menu button (the header "…" measured 20×14).
                .iconHitArea("hotkey.actions".loc)
                .accessibilityLabel("hotkey.actions".loc)
                .accessibilityIdentifier(fieldID.map { "keyly.hotkey.\($0).actions" }
                                         ?? "keyly.hotkey.actions")
            }
        }
    }

    private var hasMenu: Bool { canRemove || restorableDefault != nil }

    /// Size of the "…" glyph and how much of the 26pt hit area is empty on each side of it.
    ///
    /// The strip's right edge is measured from the GLYPH, not from the hit area: padded from the hit
    /// area, the "…" had 30pt of air on its right against 12pt left of the caption (12 padding +
    /// 6.5 empty half of the hit area + 12 of HStack spacing before a zero-width `Spacer`).
    /// The SF Symbol "ellipsis" at 12pt is 13pt wide (`NSImage(systemSymbolName:)`).
    private static let menuGlyphSize: CGFloat = 12
    private static let menuGlyphSlack: CGFloat = (26 - 13) / 2

    /// Horizontal strip: the setting name and the field sit side by side, the strip holds the card width.
    ///
    /// There is NO permanent hint on the right ("press a shortcut while the field is active"), even
    /// though the mockup had one: 250pt of text that is true for exactly one second in the life of the
    /// setting and is always visible. The field itself already plays the hint's role — while recording
    /// it says "Recording keys…" when that fits and gets a dashed outline (`HotKeyRecorderNSView`).
    private func lyingRow(label: String) -> some View {
        HStack(spacing: Theme.Space.m) {
            SectionLabel(text: label)
            fieldWithMenu
        }
        .padding(.leading, Theme.Space.m)
        .padding(.trailing, hasMenu ? Theme.Space.m - Self.menuGlyphSlack : Theme.Space.m)
        .padding(.vertical, Theme.Space.s)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .fill(Theme.Colors.surfaceHover)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                        .stroke(Theme.Colors.border, lineWidth: 1)
                )
        )
        // The plate HUGS its content instead of stretching to full width.
        //
        // A full-width strip moved the card's emptiness into the plate itself: a measurement showed
        // 581pt (78.6%) of bare fill, which read as a defect. Now to the right of the plate is the clean
        // card background, like any other block; the row as a whole still takes the full width, but
        // the empty space is no longer outlined and doesn't look like an unfilled container.
        .fixedSize(horizontal: true, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The field itself: ONE look on every screen — recessed, outlined, as wide as its value.
    ///
    /// It used to come in two: inside the module strip a recessed box hugging its value, everywhere
    /// else (Settings, launcher rows, snippet editor, wizard) a filled box of a fixed 140–160pt around
    /// the same two characters. Together with the Overview keycaps that made one shortcut look five
    /// ways, and the wide box is exactly the complaint that started the strip: "the hotkey is
    /// hidden somewhere on the right while taking up a huge width, even though it will contain one or
    /// two characters". Hugging the value frees ≈100pt in a launcher row.
    ///
    /// Recessed (`bg`, the darkest tone) with an accented edge, not filled with `surfaceHover`: inside
    /// the strip that fill made three nested frames of almost one tone around two characters — card,
    /// strip, field.
    ///
    /// The width does not change while recording — `HotKeyRecorderNSView` holds it. It used to grow by
    /// 69pt for the second of recording ("F3" → "Recording keys…") and shrink back, dragging the "…"
    /// and the whole strip with it.
    private var field: some View {
        // The test identifier is passed INSIDE, to the NSView itself: the SwiftUI modifier
        // `.accessibilityIdentifier` on a representable NSView doesn't reach the AX tree.
        HotKeyRecorderView(keyCombo: $keyCombo, fieldID: fieldID)
            // The width — value, minimum, held while recording — is the view's own (`preferredWidth`).
            .fixedSize(horizontal: true, vertical: false)
            .frame(minHeight: Theme.Size.control, maxHeight: Theme.Size.control)
            .hotKeyFieldBox(failed: registrationFailed)
    }
}

extension View {
    /// The hotkey field's box — recessed fill and outline — shared by the live field and its
    /// snapshot stand-in (`HotKeyFieldSnapshot`), so the two can't drift apart.
    ///
    /// The outline is mandatory: without a frame the hotkey field dissolves — "F4" reads as plain text.
    func hotKeyFieldBox(failed: Bool = false) -> some View {
        background(
            RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .fill(Theme.Colors.bg)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                        .stroke(failed ? Theme.Colors.danger : Theme.Colors.borderStrong, lineWidth: 1)
                )
        )
    }
}
