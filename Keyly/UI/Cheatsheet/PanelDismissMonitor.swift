import AppKit

/// Closes a non-activating floating panel the way any popover closes: Esc, a click outside it,
/// a switch to another app or to another desktop.
///
/// A non-activating panel gets none of this for free. It never becomes key, so keystrokes go to
/// the app in front; Keyly is not the active app, so `hidesOnDeactivate` never fires. Hence
/// GLOBAL monitors (events delivered to other apps) plus LOCAL ones (Keyly's own windows, e.g.
/// Settings in front when the hotkey was pressed).
///
/// Esc is observed, never swallowed, by the same rule as `OperationGate`: the key keeps working
/// in the app in front.
@MainActor
final class PanelDismissMonitor {

    private var eventMonitors: [Any] = []
    private var workspaceObservers: [NSObjectProtocol] = []

    func start(panel: NSPanel, onDismiss: @escaping @MainActor () -> Void) {
        stop()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

        add(NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
            guard Self.isBareEsc(event) else { return }
            MainActor.assumeIsolated { onDismiss() }
        })
        add(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Self.isBareEsc(event) { MainActor.assumeIsolated { onDismiss() } }
            return event
        })
        // A global monitor sees only clicks delivered to OTHER apps: every one of them is outside.
        add(NSEvent.addGlobalMonitorForEvents(matching: clicks) { _ in
            MainActor.assumeIsolated { onDismiss() }
        })
        // Keyly's own windows (Settings, the menu bar icon): outside unless the click lands in the
        // panel itself, where it scrolls the list.
        add(NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak panel] event in
            if event.window !== panel { MainActor.assumeIsolated { onDismiss() } }
            return event
        })

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.activeSpaceDidChangeNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { onDismiss() }
            })
        }
    }

    func stop() {
        eventMonitors.forEach { NSEvent.removeMonitor($0) }
        eventMonitors.removeAll()
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach { center.removeObserver($0) }
        workspaceObservers.removeAll()
    }

    private func add(_ monitor: Any?) {
        if let monitor { eventMonitors.append(monitor) }
    }

    /// Only a bare Esc: ⌘⌥Esc is Force Quit, and other combinations belong to the app in front.
    private nonisolated static func isBareEsc(_ event: NSEvent) -> Bool {
        event.keyCode == 53
            && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
    }
}
