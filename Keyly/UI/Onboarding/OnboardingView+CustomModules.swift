import SwiftUI
import AppKit

extension OnboardingView {
    func customModuleCard(module: Binding<CustomAIModule>) -> some View {
        let moduleId = module.wrappedValue.id
        return VStack(alignment: .leading, spacing: Theme.Space.xl) {
            // The shared screen header: the name is edited in its title line, and above the
            // name a way back to the list the command was opened from — the sidebar has no row per
            // command any more, so without it the list is one more click away.
            KeylyScreenHeader(icon: "sparkles", title: {
                // 6pt: the back link's focus ring stands 4pt outside it (3pt gap + half of its 2pt line) and must not touch the name.
                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        withAnimation(KeylyMotion.standard) { selection = .commands }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 9, weight: .semibold))
                            Text("sidebar.commands".loc)
                                .font(Theme.Typography.caption)
                        }
                        .foregroundStyle(Theme.Colors.fgMuted)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.keylyPlain)
                    .keylyHoverHighlight()
                    .accessibilityLabel("sidebar.commands".loc)
                    .accessibilityIdentifier("keyly.custom.back")
                    TextField(keylyPlaceholder: "modules.custom.namePlaceholder".loc, text: module.name)
                        .textFieldStyle(.plain)
                        .font(KeylyScreenHeader<Text, EmptyView>.titleFont)
                        .foregroundStyle(Theme.Colors.fg)
                        .focused($focusedCommandName, equals: moduleId)
                        .accessibilityLabel("modules.custom.namePlaceholder".loc)
                        .accessibilityIdentifier("keyly.custom.name")
                        .onAppear {
                            guard pendingCommandNameFocus == moduleId else { return }
                            pendingCommandNameFocus = nil
                            // Next turn: the field is not in the window yet while it appears.
                            DispatchQueue.main.async { focusedCommandName = moduleId }
                        }
                }
            }, trailing: {
                HStack(spacing: Theme.Space.m) {
                    // Custom modules have no master switch — so NOT "active/off" (that would promise
                    // a switch that does not exist), but an honest warning ONLY when it cannot run:
                    // no hotkey. Hotkey set → no pill (it is visible in the "Module hotkey" field below).
                    if module.wrappedValue.hotKey == nil {
                        Text("modules.custom.needsHotkey".loc)
                            .font(Theme.Typography.mono(9, .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.Colors.warning.opacity(0.15)))
                            .foregroundStyle(Theme.Colors.warning)
                            .fixedSize()
                    }
                    // Master toggle — in THE SAME SLOT as on the four built-in modules. It used
                    // to be missing: there was no way to disable a custom module, and someone
                    // wanting to free the combo deleted their configured prompt.
                    Toggle("", isOn: Binding(
                        get: { module.wrappedValue.isEnabled },
                        set: { module.wrappedValue.isEnabled = $0; persistCustomModules() }
                    ))
                    .toggleStyle(KeylyToggleStyle())
                    .labelsHidden()
                    .help(module.wrappedValue.isEnabled
                          ? "modules.custom.toggleOn".loc
                          : "modules.custom.toggleOff".loc)
                    .accessibilityLabel(module.wrappedValue.name)
                    .accessibilityIdentifier("keyly.custom.enabled")

                    // Delete lives in the "…" menu, NOT as a red trash in the header. On four neighboring
                    // screens this slot holds the master toggle: muscle memory led straight to
                    // "delete", and the red trash was the brightest element on the screen.
                    Menu {
                        Button("module.delete".loc, systemImage: "trash", role: .destructive) {
                            confirmDeleteCustomModule(id: moduleId, name: module.wrappedValue.name)
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(Theme.Colors.fgMuted)
                            // What is inside, not "More": the menu holds one action.
                            .iconHitArea("module.delete".loc)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .accessibilityIdentifier("keyly.custom.actions")
                    .fixedSize()
                }
            })
            .keylyCard()

            // A module without an instruction starts from the choice "what to do with the text":
            // ready commands and "From scratch". The settings come once a start is chosen —
            // also when it was chosen on the empty "Custom commands" list.
            CustomModuleStartGate(hasInstruction: module.wrappedValue.hasInstruction
                                    || commandsStartedFromScratch.contains(moduleId),
                                  onPick: { applyTemplate($0, to: module) }) {
                // Body mirrors moduleCardLayout of built-ins: settings + instruction in one card.
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    hotkeyRow(label: "modules.custom.hotkey".loc,
                              fieldID: HotKeyFieldID.customModule(moduleId),
                              keyCombo: hotKeyBinding(
                        fieldID: HotKeyFieldID.customModule(moduleId),
                        get: { module.wrappedValue.hotKey },
                        ignoringCustomModuleId: moduleId,
                        assign: { combo in
                            module.wrappedValue.hotKey = combo
                            persistCustomModules()
                        }
                    ))
                    apiKeyPicker(context: .customModule(moduleId), title: "keys.picker.title".loc)

                    Divider().overlay(Theme.Colors.border)

                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        SectionLabel(text: "modules.custom.prompt".loc)
                        Text("modules.custom.promptHint".loc)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.fgMuted)
                        TextEditor(text: module.prompt)
                            .font(Theme.Typography.body)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 90)
                            .accessibilityLabel("modules.custom.prompt".loc)
                            // A grey hint, not real text: a new module used to get "Describe what should
                            // be done with the text" as its INSTRUCTION — it looked like a hint, people
                            // left it, and the model got that phrase as the task. `TextEditor` has no
                            // placeholder of its own, so it is drawn over the empty field; 5pt is the
                            // editor's own text inset, so the hint sits where typing starts.
                            .overlay(alignment: .topLeading) {
                                if !module.wrappedValue.hasInstruction {
                                    Text("modules.custom.prompt.placeholder".loc)
                                        .font(Theme.Typography.body)
                                        .foregroundStyle(Theme.Colors.fgDim)
                                        .padding(.leading, 5)
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                }
                            }
                            .padding(Theme.Space.s)
                            .background(
                                RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                                    .fill(Theme.Colors.surfaceHover)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                                    .stroke(Theme.Colors.border, lineWidth: 1)
                            )
                    }

                    Divider().overlay(Theme.Colors.border)

                    VStack(alignment: .leading, spacing: Theme.Space.l) {
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            SectionLabel(text: "modules.custom.source".loc)
                            // Custom segment instead of the stock one: the stock one draws segments off
                            // palette and LIGHTER than the card, and selected differed from unselected by
                            // only +28 brightness — from a distance it is unclear what is selected.
                            KeylySegmented(selection: module.textSource, options: [
                                (.selected, "module.source.selected".loc),
                                (.wholeWindow, "module.source.window".loc),
                                (.clipboard, "module.source.clipboard".loc),
                            ])
                            Text(sourceHint(module.wrappedValue.textSource))
                                .font(Theme.Typography.caption)
                                .foregroundStyle(Theme.Colors.fgMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        HStack(alignment: .top, spacing: Theme.Space.xl) {
                            VStack(alignment: .leading, spacing: Theme.Space.s) {
                                SectionLabel(text: "modules.custom.result".loc)
                                // One choice (not two toggles): "nowhere" is impossible, no extra decision.
                                // Three outcomes in one choice. It used to be two toggles — four
                                // combinations, two of them meaningless, and the user could set any of
                                // them.
                                KeylySegmented(selection: module.output, options: [
                                    (CustomOutput.insert, "module.result.insert".loc),
                                    (CustomOutput.copy, "module.result.copy".loc),
                                    (CustomOutput.panel, "module.result.panel".loc),
                                ])
                                Text(outputHint(module.wrappedValue.output))
                                    .font(Theme.Typography.caption)
                                    .foregroundStyle(Theme.Colors.fgMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    Divider().overlay(Theme.Colors.border)

                    // Prompt try-out right here: the user writes the prompt, and before this the
                    // only way to test it was on real text in another app — a bad prompt ruined
                    // whatever was there.
                    ModuleTryOutSection(
                        kind: .custom(module.wrappedValue),
                        isReady: customModuleHasKey(moduleId) && module.wrappedValue.hasInstruction,
                        // The instruction first: it is fixed right here, a key is fixed elsewhere.
                        notReadyReason: module.wrappedValue.hasInstruction
                            ? "module.tryOut.needsKey".loc
                            : "module.tryOut.needsInstruction".loc
                    )
                }
                .font(Theme.Typography.body)
                .toggleStyle(KeylyToggleStyle())
                .keylyCard()
            }
            // The start choice belongs to THIS module: opening another one starts over.
            .id(moduleId)
        }
        .onChange(of: module.wrappedValue) {
            persistCustomModules()
        }
    }

    /// Fills the module from a ready command. Local text only, no request.
    func applyTemplate(_ template: CustomModuleTemplate, to module: Binding<CustomAIModule>) {
        template.apply(to: &module.wrappedValue,
                       title: template.titleKey.loc,
                       prompt: template.promptKey.loc,
                       placeholderName: "modules.custom.new.name".loc)
        persistCustomModules()
    }

    private func customModuleHasKey(_ id: UUID) -> Bool {
        apiKeyStore.entry(for: apiKeyStore.currentSelection(for: .customModule(id))) != nil
    }

    /// What happens to the result — in words, under the choice itself.
    func outputHint(_ output: CustomOutput) -> String {
        switch output {
        // Insert REPLACES text in someone's field, so the way back is named right here, with the
        // shortcut that is actually assigned.
        case .insert:
            return assignedUndoKey.map { "modules.custom.result.paste.undo".loc($0) }
                ?? "modules.custom.result.paste".loc + " " + "undo.hint.unassigned".loc
        case .copy:   return "modules.custom.result.clipboard".loc
        case .panel:  return "modules.custom.result.panel".loc
        }
    }

    /// Hint under the "Text source" segment — changes with the selection.
    func sourceHint(_ s: CustomTextSource) -> String {
        switch s {
        case .selected:    return "modules.custom.source.selected".loc
        case .wholeWindow: return "modules.custom.source.window".loc
        case .clipboard:   return "modules.custom.source.clipboard".loc
        }
    }

    @discardableResult
    func addCustomModule() -> CustomAIModule {
        // The instruction starts EMPTY: the field shows a grey hint instead (see the editor above).
        let module = CustomAIModule(name: "modules.custom.new.name".loc, prompt: "")
        customModules.append(module)
        persistCustomModules()
        return module
    }

    /// "+ Add command": the new command's screen, with the name field focused — the first thing
    /// to do with a command called "New command" is to name it.
    func addCommandAndOpen() {
        let created = addCustomModule()
        pendingCommandNameFocus = created.id
        withAnimation(KeylyMotion.standard) { selection = .custom(created.id) }
    }

    /// A start picked on the empty "Custom commands" list: a ready command fills the new one and
    /// opens it on its settings; "From scratch" opens an empty one with the name focused.
    func startCommand(from template: CustomModuleTemplate?) {
        let placeholder = "modules.custom.new.name".loc
        var created = CustomAIModule(name: placeholder, prompt: "")
        if let template {
            template.apply(to: &created, title: template.titleKey.loc,
                           prompt: template.promptKey.loc, placeholderName: placeholder)
        } else {
            commandsStartedFromScratch.insert(created.id)
            pendingCommandNameFocus = created.id
        }
        customModules.append(created)
        persistCustomModules()
        withAnimation(KeylyMotion.standard) { selection = .custom(created.id) }
    }

    /// Moves a command one place up (−1) or down (+1) — the screen reader's way to reorder, where
    /// dragging is out of reach. Saved at once, like a drop.
    func moveCustomModule(_ id: UUID, by offset: Int) {
        guard let from = customModules.firstIndex(where: { $0.id == id }),
              customModules.indices.contains(from + offset) else { return }
        customModules.swapAt(from, from + offset)
        persistCustomModules()
    }

    func confirmDeleteCustomModule(id: UUID, name: String) {
        let alert = NSAlert()
        alert.messageText = "modules.custom.delete.title".loc
        alert.informativeText = "modules.custom.delete.body".loc(name)
        // "Cancel" FIRST — it becomes the default button, so Enter cancels rather than
        // deletes. Previously in all three alerts of the app Enter meant "Delete": a habit
        // of clicking through dialogs would cost the user a configured snippet, module
        // or key.
        alert.addButton(withTitle: "common.cancel".loc)
        alert.addButton(withTitle: "common.delete".loc)
        if alert.runModal() == .alertSecondButtonReturn {
            customModules.removeAll { $0.id == id }
            persistCustomModules()
        }
    }

    func persistCustomModules() {
        CustomModuleStore.save(customModules)
    }

    func bindingForModule(id: UUID) -> Binding<CustomAIModule>? {
        guard let index = customModules.firstIndex(where: { $0.id == id }) else { return nil }
        return $customModules[index]
    }
}
