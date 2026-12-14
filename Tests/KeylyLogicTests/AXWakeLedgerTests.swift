import Foundation
import Testing
@testable import KeylyLogic

/// Who gets switched back out of accessibility mode. A wrong "clear" switches VoiceOver off in
/// Chrome or Slack for a person who relies on it; a missed "clear" leaves the app slower until it
/// is restarted — the cost this ledger exists to avoid.
struct AXWakeLedgerTests {

    typealias Ledger = AXWakeLedger

    private let chrome: pid_t = 501
    private let slack: pid_t = 502

    @Test("Флаг — по устройству программы: Chrome — VoiceOver-флаг, Electron — свой, AppKit и VS Code — никакого")
    func flagPerFamily() {
        #expect(Ledger.Flag.for(.chromiumBrowser) == .enhancedUserInterface)
        #expect(Ledger.Flag.for(.electron) == .manualAccessibility)
        #expect(Ledger.Flag.for(.vscodeFamily) == nil)
        #expect(Ledger.Flag.for(.other) == nil)
        #expect(Ledger.Flag.enhancedUserInterface.rawValue == "AXEnhancedUserInterface")
        #expect(Ledger.Flag.manualAccessibility.rawValue == "AXManualAccessibility")
    }

    @Test("Записанное Keyly снимается — ровно у тех, кому писали, и тем же флагом")
    func clearsWhatWasWritten() {
        var ledger = Ledger()
        #expect(ledger.step(pid: chrome, current: false) == .write)
        ledger.wrote(.enhancedUserInterface, pid: chrome, succeeded: true)
        #expect(ledger.step(pid: slack, current: false) == .write)
        ledger.wrote(.manualAccessibility, pid: slack, succeeded: true)

        #expect(ledger.toClear(screenReaderRunning: false) == [
            .init(pid: chrome, flag: .enhancedUserInterface),
            .init(pid: slack, flag: .manualAccessibility),
        ])
        #expect(!ledger.needsVisit(chrome))
    }

    @Test("Флаг уже стоял до Keyly (VoiceOver, сама программа) — не пишется и не снимается")
    func foreignFlagIsLeftAlone() {
        var ledger = Ledger()
        #expect(ledger.step(pid: chrome, current: true) == .notOurs)
        #expect(!ledger.needsVisit(chrome), "чужой флаг не перечитывается на каждом переключении")
        #expect(ledger.toClear(screenReaderRunning: false).isEmpty)
    }

    @Test("Программа не отвечает на чтение (старый Electron) — пишем и считаем своим")
    func unreadableFlagIsWrittenAndOwned() {
        var ledger = Ledger()
        #expect(ledger.step(pid: slack, current: nil) == .write)
        ledger.wrote(.manualAccessibility, pid: slack, succeeded: true)
        #expect(ledger.toClear(screenReaderRunning: false) == [.init(pid: slack, flag: .manualAccessibility)])
    }

    @Test("Пока работает VoiceOver, ничего не снимается — и записи ждут следующего раза")
    func screenReaderKeepsFlags() {
        var ledger = Ledger()
        _ = ledger.step(pid: chrome, current: false)
        ledger.wrote(.enhancedUserInterface, pid: chrome, succeeded: true)
        #expect(ledger.toClear(screenReaderRunning: true).isEmpty)
        #expect(ledger.toClear(screenReaderRunning: false) == [.init(pid: chrome, flag: .enhancedUserInterface)])
    }

    @Test("Снятое забывается; неснятое остаётся до следующего раза")
    func clearOutcome() {
        var ledger = Ledger()
        _ = ledger.step(pid: chrome, current: false)
        ledger.wrote(.enhancedUserInterface, pid: chrome, succeeded: true)
        _ = ledger.step(pid: slack, current: false)
        ledger.wrote(.manualAccessibility, pid: slack, succeeded: true)

        ledger.cleared(chrome, succeeded: true)
        ledger.cleared(slack, succeeded: false) // e.g. the permission is already gone
        #expect(ledger.toClear(screenReaderRunning: false) == [.init(pid: slack, flag: .manualAccessibility)])
    }

    @Test("После снятия программу снова будят: флаг перечитан, свой остаётся своим")
    func startOverRewakes() {
        var ledger = Ledger()
        _ = ledger.step(pid: chrome, current: false)
        ledger.wrote(.enhancedUserInterface, pid: chrome, succeeded: true)
        _ = ledger.step(pid: slack, current: false)
        ledger.wrote(.manualAccessibility, pid: slack, succeeded: true)
        ledger.cleared(chrome, succeeded: true)
        ledger.cleared(slack, succeeded: false)
        ledger.startOver()

        #expect(ledger.needsVisit(chrome) && ledger.needsVisit(slack))
        // Chrome was cleared: off again → written again.
        #expect(ledger.step(pid: chrome, current: false) == .write)
        // Slack's clear failed, its flag is still on — still Keyly's, not "someone else's".
        #expect(ledger.step(pid: slack, current: true) == .alreadyOn)
        #expect(ledger.toClear(screenReaderRunning: false).contains(.init(pid: slack, flag: .manualAccessibility)))
    }

    @Test("Неудачная запись повторяется до трёх раз и всё равно считается своей: сообщение могло дойти позже")
    func failedWritesRetryThenSettle() {
        var ledger = Ledger()
        for attempt in 1...Ledger.maxAttempts {
            #expect(ledger.needsVisit(slack), "попытка \(attempt)")
            #expect(ledger.step(pid: slack, current: false) == .write)
            ledger.wrote(.manualAccessibility, pid: slack, succeeded: false)
        }
        #expect(!ledger.needsVisit(slack))
        #expect(ledger.toClear(screenReaderRunning: false) == [.init(pid: slack, flag: .manualAccessibility)])
    }

    @Test("Запись не удалась, а флаг потом оказался включён — это наш флаг, не чужой")
    func timedOutWriteThatLandedIsOurs() {
        var ledger = Ledger()
        _ = ledger.step(pid: chrome, current: false)
        ledger.wrote(.enhancedUserInterface, pid: chrome, succeeded: false)
        #expect(ledger.step(pid: chrome, current: true) == .alreadyOn)
        #expect(ledger.toClear(screenReaderRunning: false) == [.init(pid: chrome, flag: .enhancedUserInterface)])
    }

    @Test("Программа закрылась — её запись пропадает, новый процесс с тем же pid будится заново")
    func processEndForgets() {
        var ledger = Ledger()
        _ = ledger.step(pid: chrome, current: false)
        ledger.wrote(.enhancedUserInterface, pid: chrome, succeeded: true)
        ledger.processEnded(chrome)
        #expect(ledger.toClear(screenReaderRunning: false).isEmpty)
        #expect(ledger.needsVisit(chrome))
        // The relaunched app found its flag on (VoiceOver this time) — not ours.
        #expect(ledger.step(pid: chrome, current: true) == .notOurs)
    }

    @Test("AppKit и VS Code не трогаются и не пересматриваются")
    func notWakeableSettles() {
        var ledger = Ledger()
        ledger.notWakeable(chrome)
        #expect(!ledger.needsVisit(chrome))
        #expect(ledger.toClear(screenReaderRunning: false).isEmpty)
    }

    @Test("Флаги, оставленные прошлым запуском (убили, упал), — наши: снимаются, «уже включён» не чужой")
    func adoptsLeftoversOfEarlierRun() {
        let records = [
            Ledger.Record(pid: chrome, flag: "AXEnhancedUserInterface", launch: 1000),
            Ledger.Record(pid: slack, flag: "AXManualAccessibility", launch: 2000),
        ]
        let alive = Ledger.survivors(of: records) { pid in pid == chrome ? 1000.4 : 2000 }
        var ledger = Ledger()
        ledger.adopt(alive)
        #expect(ledger.step(pid: chrome, current: true) == .alreadyOn)
        #expect(ledger.toClear(screenReaderRunning: false) == [
            .init(pid: chrome, flag: .enhancedUserInterface), .init(pid: slack, flag: .manualAccessibility),
        ])
    }

    @Test("Чужой процесс на том же номере (другой запуск) и закрытая программа — не наши")
    func dropsRecycledAndDeadPids() {
        let records = [
            Ledger.Record(pid: chrome, flag: "AXEnhancedUserInterface", launch: 1000),
            Ledger.Record(pid: slack, flag: "AXManualAccessibility", launch: 2000),
            Ledger.Record(pid: 503, flag: "что-то другое", launch: 3000),
        ]
        let alive = Ledger.survivors(of: records) { pid in
            switch pid {
            case chrome: return 1500      // relaunched, the pid recycled
            case 503:    return 3000
            default:     return nil       // quit
            }
        }
        #expect(alive.isEmpty)
    }
}
