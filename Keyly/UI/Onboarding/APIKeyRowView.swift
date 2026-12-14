import SwiftUI

/// One saved API key entry — a COMPACT ROW (not a heavy card with 40 dots):
/// `name · key tail · [health label] · [⋯ menu]`, and under it where the key is used — or, used
/// nowhere, where it can be picked — each name a link to that screen.
///
/// There is no "Use for…" menu: a key is picked on each feature's own screen,
/// and this list only adds keys. The "In use" mark went with the menu — the line
/// under the key says where, which the mark never did.
/// Single source of truth for the real screen (`apiKeyRow` delegates here) and the QA gallery.
///
/// `snapshot=true` is a static render for `ImageRenderer` (it doesn't capture live TextField/Menu):
/// the name is drawn as `Text`, the menu as a bare icon, links as text.
struct APIKeyRowView: View {
    @Binding var name: String
    @Binding var keyValue: String
    let validation: ValidationState
    /// The row's key — needed to get the time of the last check.
    var keyId: UUID = UUID()
    var snapshot: Bool = false
    var onValidate: () -> Void = {}
    var onDelete: () -> Void = {}
    /// Features whose picked model this key can't use. "Wrong model" alone didn't say WHICH
    /// module to open when the key works for one module and not for another.
    var badModelIn: [String] = []
    /// Open the module screen where the model is chosen. Needed exactly for the "wrong model"
    /// status: the error text sends the user there, while the only button nearby was called
    /// "Select" and assigned the key to a module — i.e. didn't do what was promised.
    var onOpenModuleForModel: (() -> Void)?
    /// Rotation: replacing the key's VALUE without losing references. There used to be no such
    /// item anywhere, and an expired key had to be deleted and re-added — which reset the selection
    /// in every module referring to it.
    var onRotate: () -> Void = {}
    /// Who uses the key. An empty list means the key is set up but assigned nowhere: that is
    /// useful to know too, so the row doesn't stay silent but says where it can be picked.
    var usedIn: [String] = []
    /// Open the consumer's screen by its index in `usedIn`.
    var onOpenConsumer: ((Int) -> Void)?
    /// Used nowhere: the screens where the key can be picked. Empty as well — the row just says
    /// "not used".
    var pickPlaces: [String] = []
    /// Open a screen from `pickPlaces` by its index.
    var onOpenPickPlace: ((Int) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            row
            failureExplanation
        }
    }

    /// The refusal reason — as a VISIBLE line, not a tooltip.
    ///
    /// The explanation used to live only in `.help` over the status label: after pasting a key that
    /// was known to be wrong, all you saw was the word "error" and nothing more — "I don't see a
    /// message, just a key with an error". A hover hint doesn't work as a carrier of the reason:
    /// you have to find it first, and there is nothing to look for — nothing on screen hints that
    /// there is text somewhere.
    @ViewBuilder
    private var failureExplanation: some View {
        if case .failure(let why) = validation {
            VStack(alignment: .leading, spacing: 4) {
                Text(statusText)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                // The "wrong model" reason is fixed on the module screen — that's where we lead.
                // Previously the only button nearby was "Select", which assigns the key to a
                // module: the user pressed it and fixed nothing.
                if why == .badModel, !badModelIn.isEmpty {
                    Text("keys.status.badModel.where".loc(badModelIn.joined(separator: ", ")))
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                if why == .badModel, let onOpenModuleForModel {
                    Button("keys.status.badModel.action".loc, action: onOpenModuleForModel)
                        .buttonStyle(.link)
                        .keylyFocusRing(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous))
                        .font(Theme.Typography.caption)
                }
            }
            // Aligned to the key NAME, not the edge: the reason belongs to the key, and a line
            // indented to the right reads as a caption for the value mask.
            .padding(.leading, Theme.Space.m)
        }
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: Theme.Space.m) {
                // The NAME comes first. The row used to open with the health label, so a list of keys
                // read "ok · 2 days ago, ok · 2 days ago…" and the eye had to skip a 116pt column to
                // find which key is which. The name is what people look for. Wider than the
                // old 150pt now that the "Use for…" column is gone; still too long — whole on hover.
                nameField
                    .frame(maxWidth: 260, alignment: .leading)
                    .help(name)

                // Key tail — recognizable (••••a1b2), not 40 meaningless dots.
                Text(maskedTail)
                    .font(Theme.Typography.mono(11))
                    .foregroundStyle(Theme.Colors.fgDim)
                    .lineLimit(1)
                    .fixedSize()

                Spacer(minLength: Theme.Space.s)

                // The health label is a quiet MONO word on the right, not a colored dot: four colored
                // dots in one window were the only rainbow in a monochrome system, and a red dot on a
                // merely UNCHECKED key read as "everything is broken". Color remains only for errors.
                // A fixed column, so in a list of keys "ok · 2 min ago" and "checking…" end on one axis.
                Text(statusWithAge)
                    .font(Theme.Typography.mono(10))
                    .foregroundStyle(statusColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: 116, alignment: .trailing)
                    .help(statusText)

                keyMenu
            }
            usageLine
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.s)
        .background(Theme.Colors.surface,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous))
        // ONE border for every row: where the key is used is said by the line under it, not by a
        // brighter border, a dot and a word on top of it.
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .stroke(Theme.Colors.border, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyly.keys.row.\(keyId.uuidString)")
    }

    /// "Used in: A · B" — each name opens the screen where this key is picked. Used nowhere:
    /// "not used anywhere — pick it on: …" with links to those screens. Names are not truncated:
    /// tail truncation once turned "Translate to Russian" and "Translate to English" into two
    /// indistinguishable "Translate to…"; the line wraps instead.
    @ViewBuilder private var usageLine: some View {
        if !usedIn.isEmpty {
            APIKeyLinksLine(prefix: "keys.row.usedIn".loc, names: usedIn, tone: .used, snapshot: snapshot,
                            identifier: "keyly.keys.row.\(keyId.uuidString).usedIn",
                            open: onOpenConsumer)
        } else if !pickPlaces.isEmpty {
            APIKeyLinksLine(prefix: "keys.row.unusedPick".loc, names: pickPlaces, tone: .unused, snapshot: snapshot,
                            identifier: "keyly.keys.row.\(keyId.uuidString).pick",
                            open: onOpenPickPlace)
        } else {
            Text("keys.row.unused".loc)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.fgDim)
                .help("keys.row.unused.help".loc)
        }
    }

    @ViewBuilder private var nameField: some View {
        if snapshot {
            Text(name.isEmpty ? "keys.row.untitled".loc : name)
                .font(Theme.Typography.bodyEmphasis)
                .foregroundStyle(name.isEmpty ? Theme.Colors.fgDim : Theme.Colors.fg)
                .lineLimit(1)
                .truncationMode(.tail)
        } else {
            TextField(keylyPlaceholder: "keys.row.name".loc, text: $name)
                .textFieldStyle(.plain)
                .font(Theme.Typography.bodyEmphasis)
                .foregroundStyle(Theme.Colors.fg)
                .lineLimit(1)
        }
    }

    /// Actions (check/delete) live in one "⋯" menu instead of three icons outside.
    @ViewBuilder private var keyMenu: some View {
        let glyph = Image(systemName: "ellipsis")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.Colors.fgMuted)
            .frame(width: 26, height: 26)
            .contentShape(Rectangle())
            // On the label too: a menu button takes its AX title from the label, and a name set
            // only on the menu reached it on some screens and read "More" on others
            // (`KeylyHotKeyField.fieldWithMenu`).
            .accessibilityLabel("keys.row.menu.a11y".loc(name))
        if snapshot {
            glyph
        } else {
            Menu {
                Button("keys.row.validate".loc, action: onValidate)
                Button("keys.row.rotate".loc, action: onRotate)
                Divider()
                Button("keys.row.delete".loc, role: .destructive, action: onDelete)
            } label: {
                glyph
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("keys.row.menu".loc)
            .accessibilityLabel("keys.row.menu.a11y".loc(name))
        }
    }

    private var maskedTail: String {
        let v = keyValue.trimmingCharacters(in: .whitespaces)
        if v.isEmpty { return "key.status.unknown".loc }
        if v.count <= 4 { return String(repeating: "•", count: v.count) }
        return "••••" + v.suffix(4)
    }

    /// Short label in the list. The full wording is in `statusText` (hover hint).
    private var statusLabel: String {
        switch validation {
        case .unknown:  return "key.status.unknown".loc
        case .checking: return "key.status.checking".loc
        case .success:  return "key.status.ok".loc
        case .failure(let why):  return why.short
        }
    }

    /// Status together with how fresh the check is. Age is added only to a check that
    /// ACTUALLY HAPPENED: "not checked" and "checking…" have no age by definition.
    private var statusWithAge: String {
        switch validation {
        case .success, .failure:
            guard let checked = KeyCheckLog.lastCheck(keyId: keyId) else { return statusLabel }
            return "\(statusLabel) · \(KeyCheckLog.humanized(checked))"
        case .unknown, .checking:
            return statusLabel
        }
    }

    private var statusColor: Color {
        switch validation {
        // Color is for errors ONLY. "ok" and "checking…" read as words, and the monochrome stays intact.
        case .failure:  return Theme.Colors.danger
        case .checking: return Theme.Colors.fgMuted
        case .success:  return Theme.Colors.fgMuted
        case .unknown:  return Theme.Colors.fgDim
        }
    }

    private var statusText: String {
        switch validation {
        case .unknown:  return "key.status.unknown.full".loc
        case .checking: return "key.status.checking.full".loc
        case .success:  return "key.status.ok.full".loc
        case .failure(let why):  return why.full
        }
    }
}

/// "Prefix: A · B · C", where each name opens a screen; wraps when the width runs out. Shared by the
/// key row and the "key added" note, so both lead to screens the same way.
struct APIKeyLinksLine: View {
    /// "Used in" and "used nowhere — pick it on" were drawn alike, and at a glance a key picked
    /// nowhere read as working in three features: the mark and the tone of
    /// the names tell the two apart before the words are read.
    enum Tone { case plain, used, unused }

    let prefix: String
    let names: [String]
    var tone: Tone = .plain
    var snapshot: Bool = false
    /// Base accessibility identifier; each link gets `.<index>`.
    let identifier: String
    var open: ((Int) -> Void)?

    var body: some View {
        KeylyFlowLayout(spacing: 4) {
            HStack(spacing: 4) {
                switch tone {
                case .used:
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.Colors.success)
                        .accessibilityHidden(true)
                case .unused:
                    Image(systemName: "circle.dashed")
                        .foregroundStyle(Theme.Colors.fgDim)
                        .accessibilityHidden(true)
                case .plain:
                    EmptyView()
                }
                Text(prefix)
                    .foregroundStyle(Theme.Colors.fgDim)
            }
            ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                HStack(spacing: 4) {
                    link(name, index: index)
                    if index < names.count - 1 {
                        Text("·").foregroundStyle(Theme.Colors.fgDim)
                    }
                }
            }
        }
        .font(Theme.Typography.caption)
    }

    @ViewBuilder private func link(_ name: String, index: Int) -> some View {
        // Muted, not the accent: a caption brighter than the key it belongs to outranked the row.
        // The underline and the hand pointer say it opens a screen.
        // A place it COULD be picked is dimmer than a place it IS used.
        let label = Text(name).underline()
            .foregroundStyle(tone == .unused ? Theme.Colors.fgDim : Theme.Colors.fgMuted)
        if snapshot {
            label
        } else {
            Button { open?(index) } label: { label }
                .buttonStyle(.keylyPlain)
                .pointerStyle(.link)
                .help("keys.row.openConsumer".loc(name))
                .accessibilityIdentifier("\(identifier).\(index)")
        }
    }
}
