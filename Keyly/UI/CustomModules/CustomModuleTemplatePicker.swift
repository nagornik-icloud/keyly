import SwiftUI

/// The first thing a new custom module shows: ready commands and "From scratch".
///
/// A person comes with a thought — "I want a button that makes text politer" — not with a prompt.
/// A ready command fills the instruction and the name in one click; the module then opens as
/// usual, with everything editable. Nothing here goes to the network: the templates are text
/// from the string catalog.
struct CustomModuleTemplatePicker: View {
    let onPick: (CustomModuleTemplate) -> Void
    let onScratch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text("modules.custom.start.title".loc)
                    .font(Theme.Typography.title(15))
                    .foregroundStyle(Theme.Colors.fg)
                Text("modules.custom.start.hint".loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // `Grid`, not a lazy grid: a handful of cards gains nothing from laziness, and a lazy
            // container does not lay out in an offscreen snapshot.
            Grid(horizontalSpacing: Theme.Space.m, verticalSpacing: Theme.Space.m) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    GridRow(alignment: .top) {
                        ForEach(row) { choice in
                            option(choice)
                        }
                        if row.count == 1 { Color.clear.gridCellUnsizedAxes([.horizontal, .vertical]) }
                    }
                }
            }
        }
        .keylyCard()
    }

    /// The ready commands, then "From scratch" last.
    private enum Choice: Identifiable {
        case template(CustomModuleTemplate)
        case scratch
        var id: String {
            switch self {
            case .template(let t): return t.rawValue
            case .scratch:         return "scratch"
            }
        }
    }

    private var rows: [[Choice]] {
        let all = CustomModuleTemplate.allCases.map(Choice.template) + [.scratch]
        return stride(from: 0, to: all.count, by: 2).map { Array(all[$0..<min($0 + 2, all.count)]) }
    }

    private func option(_ choice: Choice) -> some View {
        switch choice {
        case .template(let template):
            return option(icon: template.icon, title: template.titleKey.loc,
                          detail: template.promptKey.loc) { onPick(template) }
        case .scratch:
            return option(icon: "square.and.pencil", title: "modules.custom.template.scratch.title".loc,
                          detail: "modules.custom.template.scratch.hint".loc, action: onScratch)
        }
    }

    /// One choice: what it is called and the instruction it writes, so the person sees what an
    /// instruction looks like before writing their own.
    private func option(icon: String, title: String, detail: String,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Colors.fg)
                    .frame(width: 20, height: 18)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(Theme.Typography.bodyEmphasis)
                        .foregroundStyle(Theme.Colors.fg)
                    Text(detail)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.fgDim)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(Theme.Space.m)
            // Cards of a row share its height whatever their text: a grid with a ragged bottom
            // edge reads as unfinished.
            .frame(maxWidth: .infinity, minHeight: 74, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.Colors.surfaceHover,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .stroke(Theme.Colors.border, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .keylyHoverHighlight(cornerRadius: Theme.Radius.md)
    }
}

/// Shows the template picker in place of the module's settings until a start is chosen.
///
/// The choice is remembered only while the module stays open: a module that is still empty when
/// opened again offers the commands again — an empty instruction is exactly what they help with.
/// A module that already has an instruction opens straight to its settings.
struct CustomModuleStartGate<Editor: View>: View {
    let onPick: (CustomModuleTemplate) -> Void
    @ViewBuilder let editor: () -> Editor
    @State private var hasStarted: Bool

    init(hasInstruction: Bool,
         onPick: @escaping (CustomModuleTemplate) -> Void,
         @ViewBuilder editor: @escaping () -> Editor) {
        self.onPick = onPick
        self.editor = editor
        _hasStarted = State(initialValue: hasInstruction)
    }

    var body: some View {
        if hasStarted {
            editor()
        } else {
            CustomModuleTemplatePicker(
                onPick: { template in
                    onPick(template)
                    withAnimation(KeylyMotion.emphasis) { hasStarted = true }
                },
                onScratch: { withAnimation(KeylyMotion.emphasis) { hasStarted = true } })
        }
    }
}
