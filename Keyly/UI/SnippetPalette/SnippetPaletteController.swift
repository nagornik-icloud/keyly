import AppKit
import SwiftUI

/// Global snippet insertion palette: hotkey → search window → Enter inserts.
/// Without it the feature does not scale beyond a dozen snippets — they can't be found in the menu bar.
///
/// The main difficulty: the palette needs KEYBOARD input, so the window must become key, and
/// the target app loses focus. Therefore focus is captured BEFORE showing and restored before
/// inserting — the same technique as voice uses (`restoreFocusIfPossible`).
@MainActor
final class SnippetPaletteController {

    static let shared = SnippetPaletteController()

    private var panel: NSPanel?
    private var focusSnapshot: FocusSnapshot?
    private var resignKeyObserver: NSObjectProtocol?
    private var becameActiveObserver: NSObjectProtocol?
    /// The app in front when the palette opened. Captured apart from `focusSnapshot`, which needs
    /// Accessibility: giving the front back must work even without it.
    private var previousApp: NSRunningApplication?
    /// Keyly's own windows (the main window) put away while the palette is up — see `show`.
    private var stashedWindows: [NSWindow] = []

    private struct FocusSnapshot {
        let app: NSRunningApplication?
        let element: AXUIElement
    }

    private init() {}

    // MARK: - Showing

    /// Open or close by the SAME hotkey. "Open" means on screen AND taking keys: a panel hidden by
    /// `hidesOnDeactivate` (the user clicked into another app) still answered `isVisible == true`,
    /// so the next press "closed" a window nobody saw and the palette opened only on the second
    /// press (measured 20.12.2026: log "hotkey pressed" without "palette opened").
    func toggle() {
        if let panel, panel.isVisible, panel.isKeyWindow { close(returnFocus: true) } else { show() }
    }

    func show() {
        // A second press while the palette is still becoming key (activation in flight) must not
        // re-capture "the user's app" — by then that is Keyly itself, and Esc/insert would lose
        // the real one.
        if let panel, panel.isVisible { return }
        // Capture focus BEFORE showing: as soon as the palette becomes key, the "current focus" is ours.
        focusSnapshot = captureFocusSnapshot()

        let snippets = SnippetStore.load()
        var view = SnippetPaletteView(
            snippets: snippets,
            onPick: { [weak self] snippet in self?.insert(snippet) },
            onCancel: { [weak self] in self?.close(returnFocus: true) }
        )
        // Both exits lead to the WINDOW: the palette closes, the window opens on snippets.
        // Otherwise someone who pressed ⌘↩ or "Create" stays in the palette and can't tell
        // whether it worked.
        view.onEdit = { [weak self] snippet in
            self?.close()
            NotificationCenter.default.post(name: .openSnippetInEditor, object: snippet.id)
        }
        view.onCreateSnippet = { [weak self] name in
            self?.close()
            // A String asks the editor for a NEW snippet with that name; nil — a blank one.
            NotificationCenter.default.post(name: .openSnippetInEditor, object: name ?? "")
        }
        view.onOpenSnippets = { [weak self] in
            self?.close()
            NotificationCenter.default.post(name: .openSnippetInEditor,
                                            object: snippets.first?.id)
        }

        // 760pt, not 560: with the preview pane to the right of the list, the old width
        // cut the text down to two or three words per line — a preview in such a column
        // answers "this one or the next?" no better than no preview at all.
        //
        // The size is pinned on the SwiftUI ROOT, not only on the hosting view: by default
        // `NSHostingView` resizes the window to the content's ideal size, and the palette opened
        // ~390pt wide — preview squeezed to "Нов…", the "select" hint wrapped letter by letter
        // (20.12.2026). Same lesson as `LiveWindowCapture.makeWindow`.
        let size = NSSize(width: Self.width, height: Self.height(for: snippets.count))
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.sizingOptions = []
        hosting.frame = NSRect(origin: .zero, size: size)

        let panel = existingPanel()
        panel.contentView = hosting
        // The pinned `size`, not `hosting.frame.size`: assigning `contentView` fits the hosting
        // view to the panel's CURRENT content size (zero for a fresh panel), and centering then
        // used width 0 — the palette's left edge landed on the screen's middle.
        panel.setContentSize(size)
        centerNearTop(panel)
        // makeKey + activate are both required — without them the search field gets no keys
        // (measured 20.12.2026: without `activate` the typed letters went to TextEdit). Because
        // Keyly becomes active, every close that is not an insert hands the front back to the app
        // the user was typing in (`close(returnFocus:)`).
        previousApp = NSWorkspace.shared.frontmostApplication
        // Activate FIRST, then make the palette key. The other order let activation hand the keys
        // back to Keyly's last key window (Settings, if open): from the second opening on, typed
        // letters never reached the search field (measured 20.12.2026).
        // Activation raises every Keyly window: an open main window jumped over the person's
        // document while the palette was up (20.12.2026; activating without
        // `.activateAllWindows` did not prevent it). Put those windows away for the palette's
        // lifetime; `close` returns them BEHIND the document. Not when the person called the
        // palette from Keyly's own window — that window is what they are looking at.
        if previousApp != NSRunningApplication.current {
            stashedWindows = NSApp.windows.filter { $0.isVisible && $0.level == .normal && $0 !== panel }
            stashedWindows.forEach { $0.orderOut(nil) }
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        // Activation completes asynchronously and then restores Keyly's last key window, taking
        // the keys from the palette again. Re-key the palette once activation has landed.
        if let becameActiveObserver { NotificationCenter.default.removeObserver(becameActiveObserver) }
        becameActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self, weak panel] _ in
            MainActor.assumeIsolated {
                guard let self, let panel, panel.isVisible else { return }
                panel.makeKeyAndOrderFront(nil)
                if let observer = self.becameActiveObserver {
                    NotificationCenter.default.removeObserver(observer)
                    self.becameActiveObserver = nil
                }
                self.closeWhenKeyIsLost(panel)
            }
        }
        // Already active (opened from a Keyly window): no activation will land, arm right away.
        if NSApp.isActive { closeWhenKeyIsLost(panel) }
        Log.info(.snippets, "Палитра открыта, сниппетов: \(snippets.count)")
    }

    /// Losing key (a click into another app or window) CLOSES the palette for real, so its
    /// state can't drift from what is on screen. Armed only after activation has landed: while it
    /// is in flight AppKit briefly hands the keys to another Keyly window, and that is not the
    /// user leaving.
    private func closeWhenKeyIsLost(_ panel: NSPanel) {
        if let resignKeyObserver { NotificationCenter.default.removeObserver(resignKeyObserver) }
        resignKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            // The user went somewhere else on purpose: do not drag them back.
            MainActor.assumeIsolated { self?.close() }
        }
    }

    /// Palette height follows the LIBRARY SIZE, not a fixed value.
    ///
    /// It used to be a hard 400pt regardless of content. With four snippets ~200pt sat empty
    /// under the list, and in the "nothing found" and "no snippets yet" states the palette
    /// popped over the work as a 760×400 black slab for a single phrase — people read that as
    /// "frozen", not as an answer.
    ///
    /// Computed ONCE on opening and not changed while typing: a window twitching on every
    /// character is worse than empty space — the target slides from under the cursor and the
    /// list below jumps. Spotlight and Raycast behave exactly this way.
    ///
    /// 48 — search field, 44 — row height (`KeylyRow.height`), 34 — footer with hints.
    /// The 400 ceiling stays as before, the 220 floor keeps the preview from collapsing into a slit.
    static let width: CGFloat = 760

    static func height(for snippetCount: Int) -> CGFloat {
        let rows = min(max(snippetCount, 1), 8)
        let ideal = 48 + CGFloat(rows) * 44 + 34
        return min(max(ideal, 220), 400)
    }

    /// `returnFocus` — Esc or the hotkey again: the user wants to keep typing where they were.
    /// Before 20.12.2026 those exits only hid the panel, Keyly stayed the active app, and the next
    /// letters went nowhere ("works stupidly").
    func close(returnFocus: Bool = false) {
        for observer in [resignKeyObserver, becameActiveObserver].compactMap({ $0 }) {
            NotificationCenter.default.removeObserver(observer)
        }
        resignKeyObserver = nil
        becameActiveObserver = nil
        // A FRESH panel per opening: a reused one came back key but its search field never
        // got the keys again — from the second opening on, typing and Enter did nothing
        // (measured 20.12.2026). The first opening always worked, so every opening is a first.
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        if returnFocus, let app = previousApp, app != NSRunningApplication.current {
            app.activate()
        }
        previousApp = nil
        // Back where they were — behind the person's app, not over it. A path that wants the main
        // window in front (the editor) brings it forward on its own.
        stashedWindows.forEach { $0.orderBack(nil) }
        stashedWindows = []
    }

    // MARK: - Insertion

    private func insert(_ snippet: Snippet) {
        // Front goes back to the user's app first; `restoreFocus` then puts the caret back into
        // the exact field (that part needs Accessibility).
        close(returnFocus: true)
        Task { @MainActor in
            // Restore focus BEFORE inserting: the palette took it, and without restoring it Cmd+V goes
            // nowhere (or into the Keyly app itself).
            await restoreFocus()
            SnippetService.shared.insert(snippet)
            focusSnapshot = nil
        }
    }

    private func restoreFocus() async {
        guard let snapshot = focusSnapshot else { return }
        snapshot.app?.activate()
        // App activation is asynchronous: without a pause the AX focus is set on a window that is
        // not active yet, and the insertion misses.
        try? await Task.sleep(nanoseconds: 140_000_000)
        AXUIElementSetAttributeValue(snapshot.element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    }

    private func captureFocusSnapshot() -> FocusSnapshot? {
        guard AXIsProcessTrusted() else { return nil }
        let app = NSWorkspace.shared.frontmostApplication
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        return FocusSnapshot(app: app, element: unsafeBitCast(focused, to: AXUIElement.self))
    }

    // MARK: - Window

    private func existingPanel() -> NSPanel {
        if let panel { return panel }
        let created = KeyablePanel(contentRect: .zero,
                                   styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered,
                                   defer: false)
        created.isFloatingPanel = true
        created.level = .floating
        created.backgroundColor = .clear
        created.isOpaque = false
        created.hasShadow = true
        created.appearance = NSAppearance(named: .darkAqua)
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // NOT `hidesOnDeactivate`: Keyly is never the active app while the palette is up (see
        // `show`), so that flag hid the palette the moment it appeared. Leaving for another
        // window still closes it — through `didResignKeyNotification` in `show`.
        created.hidesOnDeactivate = false
        panel = created
        return created
    }

    /// Top center, like system search: that is where eyes look for it, not the screen center,
    /// where the palette would cover what the user is about to paste into. The rule is shared
    /// with the cheatsheet (`FloatingPlacement`), so the two panels open in one place.
    private func centerNearTop(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        panel.setFrameOrigin(FloatingPlacement.nearTop(size: panel.frame.size, in: screen.visibleFrame))
    }
}

/// A `borderless` window cannot become key by default, and typing in the search would be impossible.
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
