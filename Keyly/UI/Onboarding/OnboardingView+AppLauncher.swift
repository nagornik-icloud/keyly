import UniformTypeIdentifiers
import SwiftUI
import AppKit

extension OnboardingView {
    var appLaunchersSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionLabel(text: "launcher.section".loc)

            // Adding is the screen's main action — the primary button, not a grey caption.
            LauncherAddBarView(linkDraft: $launcherLinkDraft,
                               canAddLink: LaunchTarget.resolve(launcherLinkDraft) != nil,
                               onAddApp: addPickedApplication,
                               onAddLink: addLinkTarget)

            if appLaunchShortcuts.isEmpty {
                Text("launcher.empty".loc)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Theme.Space.l)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(Theme.Colors.border)
                    )
            } else {
                // Same drag-and-drop mechanism as snippets (see ReorderDropDelegate).
                // There used to be List + onMove here — visibly different behavior for the same
                // action.
                VStack(spacing: 10) {
                    ForEach(Array(appLaunchShortcuts.enumerated()), id: \.element.id) { index, shortcut in
                        appLauncherRow(for: index)
                            // The drag source is the WHOLE row (see keylyDragSource).
                            .keylyDragSource(id: shortcut.id, draggingId: $draggingShortcutId)
                            .keylyReorderTarget(index: index,
                                                id: shortcut.id,
                                                items: $appLaunchShortcuts,
                                                draggingId: $draggingShortcutId,
                                                onReorder: persistAppLaunchShortcuts)
                    }
                }

            }
        }
        // Drop is accepted on the WHOLE section, not just empty space: a list of four
        // targets leaves almost no empty space, and a drop zone tied to it would only
        // work for people with no targets yet.
        .onDrop(of: ["public.file-url"], isTargeted: nil) { providers in
            acceptDroppedTargets(providers)
        }
    }

    private func addPickedApplication() {
        pickApplication { url in
            let newShortcut = AppLaunchShortcut(
                appPath: url.path,
                appName: url.deletingPathExtension().lastPathComponent,
                keyCombo: nil,
                bookmark: AppLaunchShortcut.makeBookmark(for: url)
            )
            appLaunchShortcuts.append(newShortcut)
            persistAppLaunchShortcuts()
        }
    }

    /// The link is validated BEFORE adding: a string that cannot be opened would land in the
    /// list as a working-looking target and do nothing when the shortcut is pressed.
    private func addLinkTarget() {
        let raw = launcherLinkDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard LaunchTarget.resolve(raw) != nil else { return }
        appLaunchShortcuts.append(AppLaunchShortcut(appPath: raw,
                                                    appName: LaunchTarget.suggestedName(for: raw),
                                                    keyCombo: nil))
        persistAppLaunchShortcuts()
        launcherLinkDraft = ""
    }

    /// Dragging an item from Finder straight into the list. The second way to add is not
    /// cosmetic: the app is usually already visible in Finder or the Dock, and "drag it" is
    /// shorter than "open picker → find folder → select".
    func acceptDroppedTargets(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier("public.file-url") {
            accepted = true
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in
                    // No duplicates: a second row for the same app silently steals the first one's
                    // hotkey on the next registration.
                    guard !appLaunchShortcuts.contains(where: { $0.appPath == url.path }) else { return }
                    appLaunchShortcuts.append(AppLaunchShortcut(
                        appPath: url.path,
                        appName: LaunchTarget.suggestedName(for: url.path),
                        keyCombo: nil,
                        bookmark: AppLaunchShortcut.makeBookmark(for: url)))
                    persistAppLaunchShortcuts()
                }
            }
        }
        return accepted
    }

    /// Target icon side. Square: an app icon is square by nature, but its height used to come
    /// from `Theme.Size.control` with width 32 — the image was stretched into a rectangle, and
    /// the list looked squashed.
    static var launcherIconSize: CGFloat { 42 }

    func appLauncherRow(for index: Int) -> some View {
        let shortcut = appLaunchShortcuts[index]
        // Through the link to the real bundle: /Applications/Safari.app is a symlink into the
        // system's cryptex, and taken as is it got the alias arrow on the icon of the most common
        // app in this list.
        let icon = NSWorkspace.shared.icon(forFile: (shortcut.appPath as NSString).resolvingSymlinksInPath)
        return HStack(spacing: 10) {
            KeylyDragHandle()
            // SQUARE. An app icon is square by nature, but its height used to come from
            // `Theme.Size.control` (38) with width 32 — `.resizable()` stretched it into a
            // rectangle, and the whole list looked squashed horizontally. The control size
            // token does not apply here: it is about input field height, not image
            // proportions.
            Image(nsImage: icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: Self.launcherIconSize, height: Self.launcherIconSize)
                .cornerRadius(6)

            VStack(alignment: .leading, spacing: 2) {
                // The name is editable in place: people call "Google Chrome" "browser", and
                // renaming must be easier than deleting and re-adding — the only path that
                // existed before.
                TextField("", text: Binding(
                    get: { appLaunchShortcuts[index].appName },
                    set: { newValue in
                        appLaunchShortcuts[index].appName = newValue.isEmpty
                            ? LaunchTarget.suggestedName(for: appLaunchShortcuts[index].appPath)
                            : newValue
                        persistAppLaunchShortcuts()
                    }
                ))
                    .textFieldStyle(.plain)
                    .font(Theme.Typography.bodyEmphasis)
                    .foregroundStyle(Theme.Colors.fg)
                    .accessibilityLabel("launcher.name.label".loc)
                // The path is noise: name + icon identify the app. The full path is in the tooltip.
                //
                // EVERY entry has this line, always with real text.
                //
                // Earlier it was missing for standard /Applications, so the name in those rows
                // sat at the card center while in rows with a path it sat higher: measured
                // insets were 26/19/26/19pt. The first fix made the line invisible — the zigzag
                // went away but something WORSE appeared: the name moved up while the icon and
                // hotkey field stayed centered, and the name's center drifted 7.5pt from its own
                // hotkey. That fixed the "eye down the column" axis and broke the "eye right
                // from name to its key" axis.
                //
                // An invisible placeholder is no solution: it gives a two-line structure but
                // strips the second line of meaning. A real caption gives both.
                //
                // ONE format for every row: a folder name in the regular caption font. It used to be
                // a word for /Applications ("Applications") but a raw mono path for everything else
                // ("/System/Applications/Utilities") — two formats in one column, and a path is
                // noise to a newcomer. The full path stays in the tooltip.
                Text(targetCaption(shortcut.appPath))
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgDim)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .help(shortcut.appPath)

            Spacer()

            KeylyHotKeyField(keyCombo: hotKeyBinding(
                fieldID: HotKeyFieldID.app(shortcut.id),
                get: { appLaunchShortcuts[index].keyCombo },
                ignoringAppID: shortcut.id,
                assign: { combo in
                    appLaunchShortcuts[index].keyCombo = combo
                    persistAppLaunchShortcuts()
                }
            ),
               conflict: hotKeyConflictBanner(HotKeyFieldID.app(shortcut.id)),
               fieldID: HotKeyFieldID.app(shortcut.id),
               // ✕ was not drawn here at all: `onClear` was not passed. This is exactly the
               // screen where four bare keys can sit in a row — and there was nothing to clear
               // a combo with; the nearest button deleted the APP itself.
               onClear: {
                   appLaunchShortcuts[index].keyCombo = nil
                   persistAppLaunchShortcuts()
               },
               // The field sits at the RIGHT edge of the row — pin it there, otherwise an
               // appearing message drags it left from under the cursor.
               fieldEdge: .trailing)

            Button {
                // Confirmation: the trash button sat right in the row and deleted instantly —
                // one mis-click and the configured combo vanished along with its target.
                let alert = NSAlert()
                alert.messageText = "launcher.delete.title".loc(shortcut.appName)
                alert.informativeText = "launcher.delete.body".loc
                alert.addButton(withTitle: "common.cancel".loc)
                alert.addButton(withTitle: "common.delete".loc)
                guard alert.runModal() == .alertSecondButtonReturn else { return }
                appLaunchShortcuts.remove(at: index)
                persistAppLaunchShortcuts()
            } label: {
                // Named with the app, for the eye and for VoiceOver alike: the trash sits 18pt from
                // the hotkey's "…", both unlabeled, and in a list "Remove app" on every row does
                // not say which one.
                Image(systemName: "trash")
                    .iconHitArea("launcher.delete.help".loc(shortcut.appName))
            }
            .buttonStyle(.keylyBorderless)
            .foregroundColor(Theme.Colors.fgDim)  // quiet, not 4 red spots at rest
        }
        // Row height follows the TALLEST content. The icon (42pt) is taller than the hotkey
        // field (`Size.control`, 38pt), and a row pinned to 38 would declare a height it does
        // not have: content overflows the declared frame and eats the card padding.
        .frame(height: max(Theme.Size.control, Self.launcherIconSize))
        .padding(Theme.Space.m)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .fill(Theme.Colors.surfaceHover)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .stroke(Theme.Colors.border, lineWidth: 1)
        )
    }

    /// Caption under the name: where the target lives, as Finder names it. The full path stays
    /// in the row tooltip.
    ///
    /// Every row has it, even for /Applications where it is no news: the row STRUCTURE must be the
    /// same for all entries — otherwise the list either zigzags or misaligns with the trailing
    /// items (both happened).
    ///
    /// /System/Applications is "Applications" too: Finder shows the system apps inside the one
    /// Applications folder, and that is where a person looks for Notes. The common folders are
    /// named in KEYLY's language, from its own catalog: Finder's names follow the system language,
    /// so a Russian interface on an English Mac showed a Russian folder name next to "Utilities" in
    /// one column. Other folders keep Finder's display name — they are mostly the user's
    /// own. A link has no folder: its address without the scheme (`deletingLastPathComponent`
    /// used to cut it into "https:/host").
    private func targetCaption(_ raw: String) -> String {
        if case .link(let url) = LaunchTarget.resolve(raw) {
            let address = url.absoluteString
            guard let schemeEnd = address.range(of: "://") else { return address }
            let rest = address[schemeEnd.upperBound...]
            return String(rest.hasSuffix("/") ? rest.dropLast() : rest)
        }
        let folder = (raw as NSString).deletingLastPathComponent
        if let key = Self.knownFolderKey(folder) { return key.loc }
        return FileManager.default.displayName(atPath: folder)
    }

    private static func knownFolderKey(_ folder: String) -> String? {
        switch folder {
        case "/Applications", "/System/Applications":
            return "launcher.folder.applications"
        case "/Applications/Utilities", "/System/Applications/Utilities":
            return "launcher.folder.utilities"
        default:
            break
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        switch folder {
        case home + "/Documents": return "launcher.folder.documents"
        case home + "/Downloads": return "launcher.folder.downloads"
        case home + "/Desktop":   return "launcher.folder.desktop"
        default:                  return nil
        }
    }

    /// Reads and writes go through `AppLauncherStore` — the ONLY home of this data.
    ///
    /// The screen used to decode the raw array from `UserDefaults` directly, while the store
    /// wrote an envelope with a schema and a backup. While nobody touched the store, the
    /// screen worked; as soon as any code accessed `AppLauncherStore.shared`, the data was
    /// rewritten as an envelope and the screen could no longer read it: the target list went
    /// EMPTY although everything was in storage. Two readers of the same data always diverge.
    func reloadAppLaunchShortcutsFromDefaults() {
        appLaunchShortcuts = AppLauncherStore.shared.shortcuts
    }

    func persistAppLaunchShortcuts() {
        AppLauncherStore.shared.replace(all: appLaunchShortcuts)
    }

    func pickApplication(completion: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.applicationBundle]
        panel.begin { result in
            if result == .OK, let url = panel.url {
                completion(url)
            }
        }
    }
}
