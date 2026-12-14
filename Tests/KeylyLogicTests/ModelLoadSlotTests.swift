import Foundation
import Testing
@testable import KeylyLogic

/// "Stop" → "Download" at once: the new load must not begin while the stopped one is still running.
/// The package answers cancellation by deleting the model folder and trying again, so an overlap
/// could delete the new download's files.
@MainActor
@Suite("ModelLoadSlot — новая загрузка ждёт, пока остановленная закончится")
struct ModelLoadSlotTests {

    /// A load that ignores cancellation until released — like the package's cleanup after "Stop".
    @MainActor
    private final class StubbornLoad {
        var log: [String] = []
        private var release: CheckedContinuation<Void, Never>?
        var hasStarted: Bool { release != nil }

        func run(_ name: String) async {
            log.append("\(name) начата")
            await withCheckedContinuation { release = $0 }
            log.append("\(name) кончилась")
        }

        func finish() {
            release?.resume()
            release = nil
        }
    }

    private func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    @Test("Остановить → сразу Скачать: новая начинается только после конца старой")
    func newLoadWaitsForStopped() async {
        let slot = ModelLoadSlot()
        let old = StubbornLoad()
        slot.start { _ in await old.run("старая") }
        while !old.hasStarted { await Task.yield() }

        slot.stop()
        #expect(!slot.isRunning)
        slot.start { _ in old.log.append("новая начата") }
        await settle()
        #expect(old.log == ["старая начата"], "новая не должна начаться, пока старая ещё чистит папку")

        old.finish()
        await slot.wait()
        #expect(old.log == ["старая начата", "старая кончилась", "новая начата"])
        #expect(!slot.isRunning)
    }

    @Test("Остановили и ту, что ещё ждала, — она не начнётся вовсе; третья ждёт обе")
    func stoppedWhileWaitingNeverRuns() async {
        let slot = ModelLoadSlot()
        let old = StubbornLoad()
        slot.start { _ in await old.run("первая") }
        while !old.hasStarted { await Task.yield() }
        slot.stop()
        slot.start { _ in old.log.append("вторая начата") }
        slot.stop()
        slot.start { _ in old.log.append("третья начата") }
        await settle()
        #expect(old.log == ["первая начата"])

        old.finish()
        await slot.wait()
        #expect(old.log == ["первая начата", "первая кончилась", "третья начата"])
    }

    @Test("Поколение сдвигается остановкой: поздний результат остановленной узнаёт, что он не нужен")
    func generationMovesOnStop() async {
        let slot = ModelLoadSlot()
        let old = StubbornLoad()
        var seen: [Bool] = []
        slot.start { generation in
            await old.run("загрузка")
            seen.append(slot.generation == generation)
        }
        while !old.hasStarted { await Task.yield() }
        slot.stop()
        old.finish()
        await settle()
        #expect(seen == [false], "остановленная загрузка не должна писать результат")
    }

    @Test("Пока идёт загрузка, второй старт ничего не делает")
    func secondStartWhileRunningIsIgnored() async {
        let slot = ModelLoadSlot()
        let load = StubbornLoad()
        slot.start { _ in await load.run("первая") }
        while !load.hasStarted { await Task.yield() }
        slot.start { _ in load.log.append("вторая начата") }
        load.finish()
        await slot.wait()
        await settle()
        #expect(load.log == ["первая начата", "первая кончилась"])
    }
}
