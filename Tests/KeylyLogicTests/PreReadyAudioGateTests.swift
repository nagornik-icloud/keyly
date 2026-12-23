import Foundation
import Testing
@testable import KeylyLogic

/// Audio sent before the session settings are confirmed garbled the start of the phrase.
struct PreReadyAudioGateTests {

    private let a = Data([1]), b = Data([2]), c = Data([3])

    @Test("До подтверждения настроек звук не уходит, после — уходит весь и по порядку")
    func holdsThenReleasesInOrder() {
        var gate = PreReadyAudioGate()
        #expect(gate.offer(a).isEmpty)
        #expect(gate.offer(b).isEmpty)
        #expect(gate.open() == [a, b])
        #expect(gate.offer(c) == [c])
    }

    @Test("Повторное подтверждение не отправляет звук второй раз")
    func secondOpenSendsNothing() {
        var gate = PreReadyAudioGate()
        _ = gate.offer(a)
        _ = gate.open()
        #expect(gate.open().isEmpty)
    }
}
