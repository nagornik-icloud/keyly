import CoreGraphics
import XCTest
@testable import KeylyLogic

/// The check behind "Key presses are not arriving — Input Monitoring". Masks are the ones measured
/// on 14.12.2026: the tap asks for keyDown + system-defined (0x4400); with a stale Input Monitoring
/// entry macOS grants only system-defined (0x4000).
final class EventTapGrantTests: XCTestCase {

    func testStrippedMaskIsCaught() {
        XCTAssertEqual(EventTapGrant.keysStripped(grantedMasks: [0x4000]), true)
    }

    func testFullMaskIsFine() {
        XCTAssertEqual(EventTapGrant.keysStripped(grantedMasks: [0x4400]), false)
    }

    /// The hotkey recorder's tap may sit next to the main one: one tap that still gets key presses
    /// means the system does deliver them.
    func testOneLiveTapIsEnough() {
        XCTAssertEqual(EventTapGrant.keysStripped(grantedMasks: [0x4000, 0x0400]), false)
    }

    func testEveryTapStrippedIsCaught() {
        XCTAssertEqual(EventTapGrant.keysStripped(grantedMasks: [0x4000, 0x4000]), true)
    }

    /// No tap listed is a different failure (the tap is dead or not created) with its own alarm.
    func testNoTapIsNotJudged() {
        XCTAssertNil(EventTapGrant.keysStripped(grantedMasks: []))
    }

    /// This test process owns no taps, so the system call must answer "nothing to judge".
    func testOwnTapsOfAProcessWithoutTapsAreEmpty() {
        XCTAssertTrue(EventTapGrant.grantedHIDMasks().isEmpty)
    }
}
