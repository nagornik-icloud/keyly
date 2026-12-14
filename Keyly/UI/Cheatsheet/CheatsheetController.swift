import AppKit
import SwiftUI

/// Cheatsheet floating above all windows.
///
/// A non-activating floating window, not a regular one: it must not take focus from what the user
/// is working in — they open it to RECALL a shortcut and press it right away.
@MainActor
final class CheatsheetController {
    static let shared = CheatsheetController()

    private var panel: NSPanel?
    /// The cheatsheet is opened exactly when a shortcut is forgotten, so closing it ONLY by that
    /// shortcut left people stuck with it: Esc, a click outside and an app or desktop switch
    /// close it too, like the palette next door.
    private let dismissMonitor = PanelDismissMonitor()

    func toggle() {
        if panel != nil {
            close()
        } else {
            show()
        }
    }

    func close() {
        dismissMonitor.stop()
        panel?.orderOut(nil)
        panel = nil
    }

    private func show() {
        let sections = CheatsheetRows.build()
        let size = CGSize(width: CheatsheetView.width, height: Self.height(for: sections))
        let hosting = NSHostingView(rootView: CheatsheetView(sections: sections))
        hosting.frame = NSRect(origin: .zero, size: size)

        let panel = NSPanel(contentRect: hosting.frame,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.contentView = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        // Show on the screen that currently has focus: on a second monitor a window that opened
        // on the main one is useless — the user simply won't see it. Placed by the same rule as
        // the snippet palette: two hotkey panels open in one spot.
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            panel.setFrameOrigin(FloatingPlacement.nearTop(size: size, in: frame))
        }
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.orderFrontRegardless()
        self.panel = panel
        dismissMonitor.start(panel: panel) { [weak self] in self?.close() }
    }

    /// Panel height follows the CONTENT, up to the ceiling where the list starts to scroll.
    ///
    /// It used to be a hard 480pt: with four shortcuts ~300pt of black slab hung empty under the
    /// list and read as "not loaded yet" (the palette had the same class and was fixed the same
    /// way). The height is measured on the plain, non-scrolling layout of the same view: a
    /// `ScrollView` has no height of its own, the rows do. Measuring the real view, not adding up
    /// row heights by hand, keeps the number right when a font, a padding or a translation changes.
    static func height(for sections: [CheatsheetView.Section]) -> CGFloat {
        let probe = NSHostingView(rootView: CheatsheetView(sections: sections, snapshot: true))
        return min(ceil(probe.fittingSize.height), CheatsheetView.maxHeight)
    }
}
