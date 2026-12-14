import AppKit
import SwiftUI

/// What the panel's buttons do. The panel itself knows nothing about fields, the clipboard or
/// undo: it only shows the text and reports which way out was chosen.
struct ResultPanelActions {
    /// Runs AFTER the panel has closed, so the keyboard is free to go back to the user's field.
    let insert: () -> Void
    let copy: () -> Void
}

/// Show a custom module's result in a panel at the caret. A narrow protocol — the module runner
/// does not need to know about windows.
@MainActor
protocol ResultPanelPresenting: AnyObject {
    /// `caretRect` — the caret in AX coordinates (top-left origin), `nil` when unknown: then the
    /// panel opens in the centre of the screen.
    func showResultPanel(title: String, text: String, caretRect: CGRect?, actions: ResultPanelActions)
}

/// The panel window.
///
/// - **Stays until closed**: no timer — the answer is read, copied or inserted at the reader's pace.
/// - **Takes the keyboard without activating Keyly** (`.nonactivatingPanel` + `makeKey`): Esc and
///   ⌘C reach the panel, while the other app stays the active one and keeps its selection, and the
///   Keyly window does not jump forward.
/// - **Not hidden on deactivation**: a click into another window must not destroy the answer.
@MainActor
final class ResultPanelController: ResultPanelPresenting {

    private var panel: ResultPanelWindow?

    func showResultPanel(title: String, text: String, caretRect: CGRect?, actions: ResultPanelActions) {
        let view = ResultPanelView(
            title: title,
            text: text,
            onInsert: { [weak self] in
                self?.close()
                actions.insert()
            },
            onCopy: { [weak self] in
                self?.close()
                actions.copy()
            },
            onClose: { [weak self] in self?.close() })

        let hosting = NSHostingView(rootView: view)
        // The hosting layer is opaque by default: a dark rectangle would show under the rounded plate.
        hosting.wantsLayer = true
        hosting.layer?.isOpaque = false
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)

        let panel = existingPanel()
        panel.contentView = hosting
        panel.setContentSize(size)
        panel.setFrameOrigin(windowOrigin(windowSize: size, caretRect: caretRect))
        panel.makeKeyAndOrderFront(nil)
        Log.info(.modules, "Панель результата открыта (\(text.count) симв., каретка: \(caretRect != nil))")
    }

    private func close() {
        panel?.orderOut(nil)
    }

    // MARK: - Window

    private func existingPanel() -> ResultPanelWindow {
        if let panel { return panel }
        let created = ResultPanelWindow(contentRect: .zero,
                                        styleMask: [.borderless, .nonactivatingPanel],
                                        backing: .buffered,
                                        defer: false)
        created.isFloatingPanel = true
        created.level = .floating
        created.backgroundColor = .clear
        created.isOpaque = false
        created.hasShadow = false          // the plate draws its own shadow, otherwise it would be doubled
        created.appearance = NSAppearance(named: .darkAqua)
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        created.hidesOnDeactivate = false
        // Not movable by background: a drag over the text must select it, not carry the window away.
        created.isMovableByWindowBackground = false
        created.onCancel = { [weak self] in self?.close() }
        panel = created
        return created
    }

    /// The window is larger than the plate by the shadow margin on every side, so the placement is
    /// computed for the PLATE and shifted back by that margin.
    private func windowOrigin(windowSize: CGSize, caretRect: CGRect?) -> NSPoint {
        let margin = Theme.Elevation.shadowMargin
        let plate = CGSize(width: windowSize.width - 2 * margin, height: windowSize.height - 2 * margin)
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let caret = caretRect.map {
            ResultPanelPlacement.cocoaRect(fromAX: $0, primaryScreenHeight: primaryHeight)
        }
        // The screen WITH the caret, not just the main one: on a second monitor the panel must
        // open next to the text, not on another display.
        let screen = caret.flatMap { rect in
            NSScreen.screens.first { $0.frame.contains(CGPoint(x: rect.midX, y: rect.midY)) }
        } ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = ResultPanelPlacement.origin(size: plate, caret: caret, visible: visible)
        return NSPoint(x: origin.x - margin, y: origin.y - margin)
    }
}

/// A `borderless` window cannot become key by default — then neither Esc nor text selection
/// would reach the panel.
private final class ResultPanelWindow: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    /// Esc that no control took (focus in the text, for example) still closes the panel.
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}
