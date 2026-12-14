import XCTest
@testable import KeylyLogic

final class EscSwallowPolicyTests: XCTestCase {

    private func press(_ keyCode: Int64 = EscSwallowPolicy.escKeyCode,
                       modifiers: Bool = false,
                       repeat isRepeat: Bool = false,
                       synthetic: Bool = false) -> EscSwallowPolicy.Press {
        .init(keyCode: keyCode, hasModifiers: modifiers, isAutorepeat: isRepeat, isOurSynthetic: synthetic)
    }

    // MARK: - The press itself

    func testBareEscDuringDictationCancelsAndIsSwallowed() {
        var policy = EscSwallowPolicy()
        XCTAssertEqual(policy.verdict(for: press(), dictationCancellable: true, now: 0), .cancelDictation)
    }

    func testEscWithoutDictationPassesToTheApp() {
        var policy = EscSwallowPolicy()
        XCTAssertEqual(policy.verdict(for: press(), dictationCancellable: false, now: 0), .pass)
    }

    func testOtherKeysDuringDictationPass() {
        var policy = EscSwallowPolicy()
        XCTAssertEqual(policy.verdict(for: press(36), dictationCancellable: true, now: 0), .pass)
    }

    func testEscWithModifiersPasses_forceQuitStaysAlive() {
        var policy = EscSwallowPolicy()
        XCTAssertEqual(policy.verdict(for: press(modifiers: true), dictationCancellable: true, now: 0), .pass)
    }

    func testOurSyntheticEscPasses() {
        var policy = EscSwallowPolicy()
        XCTAssertEqual(policy.verdict(for: press(synthetic: true), dictationCancellable: true, now: 0), .pass)
    }

    // MARK: - Held Esc

    func testHeldEscRepeatsAreSwallowedAfterDictationEnded() {
        var policy = EscSwallowPolicy()
        XCTAssertEqual(policy.verdict(for: press(), dictationCancellable: true, now: 0), .cancelDictation)
        // The dictation is gone; the held key keeps repeating — none may reach the app.
        XCTAssertEqual(policy.verdict(for: press(repeat: true), dictationCancellable: false, now: 0.5), .swallowRepeat)
        XCTAssertEqual(policy.verdict(for: press(repeat: true), dictationCancellable: false, now: 9), .swallowRepeat)
    }

    func testAnyOtherFreshKeyEndsTheRepeatRun() {
        var policy = EscSwallowPolicy()
        _ = policy.verdict(for: press(), dictationCancellable: true, now: 0)
        _ = policy.verdict(for: press(0), dictationCancellable: false, now: 0.1)
        XCTAssertEqual(policy.verdict(for: press(repeat: true), dictationCancellable: false, now: 0.2), .pass)
    }

    func testRepeatsOfAnEscThatWasNotSwallowedPass() {
        var policy = EscSwallowPolicy()
        // Esc held down BEFORE dictation started: its repeats are the app's.
        XCTAssertEqual(policy.verdict(for: press(), dictationCancellable: false, now: 0), .pass)
        XCTAssertEqual(policy.verdict(for: press(repeat: true), dictationCancellable: true, now: 0.1), .pass)
    }

    func testSyntheticEventsDoNotEndTheRepeatRun() {
        var policy = EscSwallowPolicy()
        _ = policy.verdict(for: press(), dictationCancellable: true, now: 0)
        _ = policy.verdict(for: press(9, synthetic: true), dictationCancellable: false, now: 0.1)
        XCTAssertEqual(policy.verdict(for: press(repeat: true), dictationCancellable: false, now: 0.2), .swallowRepeat)
    }

    // MARK: - Second Esc to close the "Cancelled" badge

    func testSecondEscWhileCancelBadgeIsVisibleClosesItAndIsSwallowed() {
        var policy = EscSwallowPolicy(afterCancelWindow: 2.5)
        _ = policy.verdict(for: press(), dictationCancellable: true, now: 10)
        XCTAssertEqual(policy.verdict(for: press(), dictationCancellable: false, now: 11), .dismissCancelBadge)
    }

    func testOnlyOneEscIsTakenForTheBadge() {
        var policy = EscSwallowPolicy(afterCancelWindow: 2.5)
        _ = policy.verdict(for: press(), dictationCancellable: true, now: 10)
        _ = policy.verdict(for: press(), dictationCancellable: false, now: 11)
        XCTAssertEqual(policy.verdict(for: press(), dictationCancellable: false, now: 11.5), .pass)
    }

    func testEscAfterTheBadgeWindowBelongsToTheApp() {
        var policy = EscSwallowPolicy(afterCancelWindow: 2.5)
        _ = policy.verdict(for: press(), dictationCancellable: true, now: 10)
        XCTAssertEqual(policy.verdict(for: press(), dictationCancellable: false, now: 12.6), .pass)
    }

    func testEscExactlyAtTheEndOfTheWindowStillClosesTheBadge() {
        var policy = EscSwallowPolicy(afterCancelWindow: 2.5)
        _ = policy.verdict(for: press(), dictationCancellable: true, now: 10)
        XCTAssertEqual(policy.verdict(for: press(), dictationCancellable: false, now: 12.5), .dismissCancelBadge)
    }

    func testTypingAnotherKeyAfterCancelGivesEscBackToTheApp() {
        var policy = EscSwallowPolicy(afterCancelWindow: 2.5)
        _ = policy.verdict(for: press(), dictationCancellable: true, now: 10)
        _ = policy.verdict(for: press(0), dictationCancellable: false, now: 10.5)
        XCTAssertEqual(policy.verdict(for: press(), dictationCancellable: false, now: 11), .pass)
    }

    func testModifiedEscAfterCancelPassesAndEndsTheBadgeWindow() {
        var policy = EscSwallowPolicy(afterCancelWindow: 2.5)
        _ = policy.verdict(for: press(), dictationCancellable: true, now: 10)
        XCTAssertEqual(policy.verdict(for: press(modifiers: true), dictationCancellable: false, now: 10.5), .pass)
        XCTAssertEqual(policy.verdict(for: press(), dictationCancellable: false, now: 11), .pass)
    }

    func testHeldBadgeEscRepeatsAreSwallowed() {
        var policy = EscSwallowPolicy(afterCancelWindow: 2.5)
        _ = policy.verdict(for: press(), dictationCancellable: true, now: 10)
        _ = policy.verdict(for: press(), dictationCancellable: false, now: 11)
        XCTAssertEqual(policy.verdict(for: press(repeat: true), dictationCancellable: false, now: 11.4), .swallowRepeat)
    }
}
