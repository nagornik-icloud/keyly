import CoreGraphics
import Testing
@testable import KeylyLogic

/// The "Show" panel of a custom module opens at the caret and never off screen.
@Suite("Result panel placement")
struct ResultPanelPlacementTests {
    private let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
    private let size = CGSize(width: 440, height: 200)

    @Test("No caret → centre of the screen")
    func centreWithoutCaret() {
        let origin = ResultPanelPlacement.origin(size: size, caret: nil, visible: visible)
        #expect(origin.x == visible.midX - size.width / 2)
        #expect(origin.y == visible.midY - size.height / 2)
    }

    @Test("Room below → under the caret line, left edge at the caret")
    func underTheCaret() {
        let caret = CGRect(x: 300, y: 600, width: 2, height: 16)
        let origin = ResultPanelPlacement.origin(size: size, caret: caret, visible: visible)
        #expect(origin.x == 300)
        #expect(origin.y + size.height == caret.minY - ResultPanelPlacement.gap)
    }

    @Test("No room below → above the caret line, the line itself stays uncovered")
    func aboveWhenNoRoomBelow() {
        let caret = CGRect(x: 300, y: 100, width: 2, height: 16)
        let origin = ResultPanelPlacement.origin(size: size, caret: caret, visible: visible)
        #expect(origin.y == caret.maxY + ResultPanelPlacement.gap)
    }

    @Test("Caret at the right edge → the panel stays inside the screen")
    func clampedAtRightEdge() {
        let caret = CGRect(x: 1430, y: 600, width: 2, height: 16)
        let origin = ResultPanelPlacement.origin(size: size, caret: caret, visible: visible)
        #expect(origin.x + size.width <= visible.maxX - ResultPanelPlacement.gap)
    }

    @Test("AX rect (top-left origin) flips to Cocoa (bottom-left) by the primary screen height")
    func axToCocoa() {
        let ax = CGRect(x: 10, y: 100, width: 2, height: 20)
        let cocoa = ResultPanelPlacement.cocoaRect(fromAX: ax, primaryScreenHeight: 900)
        #expect(cocoa == CGRect(x: 10, y: 780, width: 2, height: 20))
    }
}
