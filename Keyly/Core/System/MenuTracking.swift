import AppKit

/// "Is a menu open right now?" — a menu bar menu, a context menu or a status item menu.
///
/// While a menu is tracking, keystrokes go to the MENU (type-to-select an item), yet the AX focus
/// of the app underneath still points at its text view — `CaretProbe` would answer "field", and the
/// layout switch would send ⌘⇧← and type a word into an open menu. Menus are windows on their own
/// level, and the window list shows them without any extra permission (only names are restricted).
@MainActor
enum MenuTracking {

    private static let menuLevel = Int(CGWindowLevelForKey(.popUpMenuWindow))

    static func isMenuOpen() -> Bool {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]] else { return false }
        let ownPID = Int(ProcessInfo.processInfo.processIdentifier)
        return windows.contains { info in
            (info[kCGWindowLayer as String] as? Int) == menuLevel
                && (info[kCGWindowOwnerPID as String] as? Int) != ownPID
                && ((info[kCGWindowAlpha as String] as? Double) ?? 1) > 0
        }
    }
}
