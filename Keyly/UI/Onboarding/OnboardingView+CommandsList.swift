import SwiftUI

/// "Custom commands" (`NavItem.commands`): every custom command in the person's order, with its
/// shortcut, dot and switch; a click opens the command's own screen (`NavItem.custom`).
///
/// The sidebar used to give each command a row of its own, with search and dragging there. With
/// sections by task the sidebar keeps one row with a counter, and the
/// list moved here — together with the only way to change the order.
extension OnboardingView {
    /// From this many commands on the list gets a search: a flat list of twenty is hunted by eye.
    static let commandsSearchThreshold = 8

    var commandsListScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                KeylyScreenHeader(icon: "sparkles", title: "sidebar.commands".loc,
                                  subtitle: "commands.subtitle".loc) {
                    // Adding is the screen's main action — the primary button, as on the launcher.
                    Button(action: addCommandAndOpen) {
                        Label("commands.add".loc, systemImage: "plus")
                    }
                    .buttonStyle(KeylyPrimaryButtonStyle())
                    .accessibilityIdentifier("keyly.commands.add")
                }
                .keylyCard()

                if customModules.isEmpty {
                    commandsEmptyState
                } else {
                    commandsList
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .contentEdgeFade()
    }

    /// No commands yet: what a command is, the header says; under it, the ready starts — the same
    /// choice a new command opens with — so the first one is a click, not a blank instruction.
    /// The choice is the first card, 24pt under the header, as on every screen.
    private var commandsEmptyState: some View {
        CustomModuleTemplatePicker(onPick: { startCommand(from: $0) },
                                   onScratch: { startCommand(from: nil) })
    }

    private var commandsList: some View {
        let searchable = customModules.count > Self.commandsSearchThreshold
        let query = searchable
            ? commandsQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() : ""
        let matches: (CustomAIModule) -> Bool = { query.isEmpty || $0.name.lowercased().contains(query) }
        let found = customModules.filter(matches).count
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            if searchable {
                commandsSearchField
                if !query.isEmpty {
                    Text(found == 0 ? "commands.notFound".loc : "sidebar.myModules.found".loc(found))
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.fgDim)
                }
            }
            // A card per row: the rows are dragged, and the card is the edge to grab (`KeylyRow`).
            VStack(spacing: Theme.Space.s) {
                ForEach(Array(customModules.enumerated()), id: \.element.id) { index, module in
                    if matches(module) {
                        // No dragging while searching: only part of the list is visible, and "to
                        // second place" would mean second among the visible ones while another
                        // order got saved (same as snippets).
                        if query.isEmpty {
                            commandRow(module, index: index, canReorder: true)
                                .keylyDragSource(id: module.id, draggingId: $draggingModuleId)
                                .keylyReorderTarget(index: index,
                                                    id: module.id,
                                                    items: $customModules,
                                                    draggingId: $draggingModuleId,
                                                    onReorder: persistCustomModules)
                        } else {
                            commandRow(module, index: index, canReorder: false)
                        }
                    }
                }
            }
        }
    }

    private var commandsSearchField: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Colors.fgDim)
            TextField(keylyPlaceholder: "commands.search".loc, text: $commandsQuery)
                .textFieldStyle(.plain)
                .font(Theme.Typography.body)
                .accessibilityIdentifier("keyly.commands.search")
            if !commandsQuery.isEmpty {
                Button {
                    commandsQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.Colors.fgDim)
                }
                .buttonStyle(.keylyBorderless)
                .accessibilityLabel("commands.search.clear".loc)
            }
        }
        .padding(.horizontal, Theme.Space.m)
        .frame(height: Theme.Size.control)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .fill(Theme.Colors.surface)
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                    .stroke(Theme.Colors.border, lineWidth: 1))
        )
    }

    /// One command: handle, name with its dot, shortcut, switch, way in. The whole row opens the
    /// command; the switch turns it off right here, without opening it.
    private func commandRow(_ module: CustomAIModule, index: Int, canReorder: Bool) -> some View {
        let open = { withAnimation(KeylyMotion.standard) { selection = .custom(module.id) } }
        let name = module.name.trimmingCharacters(in: .whitespaces).isEmpty
            ? "modules.custom.namePlaceholder".loc : module.name
        return HStack(spacing: Theme.Space.s) {
            KeylyDragHandle()
                .opacity(canReorder ? 1 : 0.25)
                .help(canReorder ? "reorder.handle".loc : "snippets.reorder.disabledBySearch".loc)
                .accessibilityHidden(true)

            Button(action: open) {
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.fgMuted)
                        .frame(width: 20)
                    Text(name)
                        .font(Theme.Typography.bodyEmphasis)
                        .foregroundStyle(Theme.Colors.fg)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    attentionDot(customModuleAttention(module))
                    Spacer(minLength: Theme.Space.m)
                    if let combo = module.hotKey {
                        HotkeyChip(text: combo.description)
                    } else {
                        Text("commands.noHotkey".loc)
                            .font(Theme.Typography.mono(10))
                            .foregroundStyle(Theme.Colors.fgDim)
                    }
                }
                // Off, the name and the shortcut dim: the shortcut is unregistered, and a bright
                // keycap would promise a key that does nothing.
                .opacity(module.isEnabled ? 1 : 0.45)
                .contentShape(Rectangle())
            }
            .buttonStyle(.keylyPlain)
            .accessibilityIdentifier("keyly.commands.row.\(module.id.uuidString)")
            .accessibilityLabel(name)
            .accessibilityValue(commandRowDescription(module))
            // Dragging is out of reach for the screen reader: the same reorder as actions.
            .accessibilityActions {
                if canReorder, index > 0 {
                    Button("reorder.moveUp".loc) { moveCustomModule(module.id, by: -1) }
                }
                if canReorder, index < customModules.count - 1 {
                    Button("reorder.moveDown".loc) { moveCustomModule(module.id, by: 1) }
                }
            }

            Toggle("", isOn: Binding(
                get: { module.isEnabled },
                set: { newValue in
                    guard let i = customModules.firstIndex(where: { $0.id == module.id }) else { return }
                    customModules[i].isEnabled = newValue
                    persistCustomModules()
                }
            ))
            .toggleStyle(KeylyToggleStyle())
            .labelsHidden()
            .help(module.isEnabled ? "modules.custom.toggleOn".loc : "modules.custom.toggleOff".loc)
            .accessibilityLabel(name)
            .accessibilityIdentifier("keyly.commands.\(module.id.uuidString).enabled")

            Button(action: open) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.Colors.fgDim)
            }
            .buttonStyle(.keylyPlain)
            .iconHitArea("overview.open".loc)
            // The row's own button opens it already; a second "Open" per row is noise to the reader.
            .accessibilityHidden(true)
        }
        .padding(.leading, Theme.Space.xs)
        .padding(.trailing, Theme.Space.s)
        .frame(height: 44)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .fill(Theme.Colors.surfaceHover)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .stroke(Theme.Colors.border, lineWidth: 1)
        )
    }

    /// What the keycap and the dot show, in words: the label replaces the row's content for VoiceOver.
    private func commandRowDescription(_ module: CustomAIModule) -> String {
        [module.hotKey?.description ?? "commands.noHotkey".loc,
         customModuleAttention(module).labelKey?.loc]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}
