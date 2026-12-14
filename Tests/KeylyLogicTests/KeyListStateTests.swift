import Foundation
import Testing
@testable import KeylyLogic

/// The key list is read from Keychain off the main thread, so for a while it is "not known yet".
/// An empty list in that state must never pass for "no keys": settings would reset every feature's
/// key choice, and a write would replace keys still unread.
@Suite("Key list: unknown until read")
struct KeyListStateTests {

    private let data = Data("keys".utf8)

    @Test("While reading, the list is unknown and writes are refused")
    func reading() {
        #expect(KeyListState.reading.keysUnknown)
        #expect(!KeyListState.reading.allowsWrites)
    }

    @Test("Read from Keychain: the list is known and may be written")
    func readFine() {
        let state = KeyListState.afterRead(.alreadyInVault(data), decodedFine: true)
        #expect(state == .known)
        #expect(!state.keysUnknown)
        #expect(state.allowsWrites)
    }

    @Test("Nothing stored: an empty list is the truth, not an unknown")
    func nothingStored() {
        #expect(KeyListState.afterRead(.nothingToMove, decodedFine: true) == .known)
    }

    @Test("Moved from the plain copy: known")
    func moved() {
        #expect(KeyListState.afterRead(.moved(data), decodedFine: true) == .known)
    }

    @Test("Keychain refused: unknown, writes blocked — even when the plain copy reads fine")
    func refused() {
        let state = KeyListState.afterRead(.failed, decodedFine: true)
        #expect(state == .unreadable)
        #expect(state.keysUnknown)
        #expect(!state.allowsWrites)
    }

    @Test("Stored data unreadable: unknown, writes blocked")
    func corrupted() {
        #expect(KeyListState.afterRead(.alreadyInVault(data), decodedFine: false) == .unreadable)
        #expect(KeyListState.afterRead(.moved(data), decodedFine: false) == .unreadable)
    }
}
