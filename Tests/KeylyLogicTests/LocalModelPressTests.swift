import Foundation
import Testing
@testable import KeylyLogic

/// Local was chosen, so speech stays local — no model means "say so
/// and download it", never the cloud. Every press must end in "record" or an honest reason, and a
/// download promised by the message must really start.
@Suite("LocalModelPress — нет модели: сказать и скачать")
struct LocalModelPressTests {

    private static let now = Date(timeIntervalSince1970: 1_765_000_000)
    private static let plenty: Int64 = 50_000_000_000

    private func situation(onDisk: Bool = false,
                           _ state: LocalModelState = .notLoaded,
                           pauseUntil: Date? = nil,
                           offline: Bool = false,
                           free: Int64? = plenty,
                           retried: Bool = false) -> LocalModelPress.Situation {
        .init(filesOnDisk: onDisk, state: state, retryNotBefore: pauseUntil, now: Self.now,
              offline: offline, availableBytes: free, hotkeyRetriedFromDisk: retried)
    }

    private func press(_ s: LocalModelPress.Situation,
                       _ trigger: LocalModelPress.Trigger = .hotkey) -> LocalModelPress.Outcome {
        LocalModelPress.decide(s, trigger: trigger)
    }

    // MARK: - Record

    @Test("Модель в памяти — пишем")
    func readyRecords() {
        #expect(press(situation(.ready)) == .proceed)
    }

    @Test("Файлы на диске, в память не поднята — пишем (поднимется сама при распознавании)")
    func filesOnDiskRecord() {
        #expect(press(situation(onDisk: true)) == .proceed)
    }

    // MARK: - Download starts

    @Test("Нет файлов, ничего не идёт — нажатие начинает скачивание")
    func missingStartsDownload() {
        #expect(press(situation()) == .startDownload)
        #expect(press(situation(), .person) == .startDownload)
    }

    @Test("Режим по умолчанию — локальный: нажатие без модели качает, а не уходит в облако")
    func defaultModeDownloads() {
        // Nothing stored = the default method; it is local, and the press downloads.
        #expect(VoiceRecognitionMode.resolved(stored: nil) == .onDevice)
        #expect(VoiceRecognitionMode.resolved(stored: "garbage") == .onDevice)
        #expect(press(situation()) == .startDownload)
    }

    @Test("Уже качается — ход в процентах, второго скачивания нет")
    func downloadingReportsProgress() {
        #expect(press(situation(.downloading(progress: 0.42))) == .downloading(progress: 0.42))
        #expect(press(situation(.downloading(progress: 0.42)), .person) == .downloading(progress: 0.42))
    }

    @Test("Программа закрылась посреди скачивания — нажатие качает заново")
    func interruptedRestarts() {
        #expect(press(situation(.failed(.interrupted))) == .startDownload)
    }

    // MARK: - Failed: three different things

    @Test("Упало + файлы на диске: хоткей сам пробует поднять ещё раз (одна попытка), потом — «не запустилась»; клик «Повторить» — поднимает заново")
    func failedOnDisk() {
        // A failed warm-up at launch no longer refuses every press until "Retry".
        #expect(press(situation(onDisk: true, .failed(.loadFromDisk))) == .retryFromDisk)
        #expect(press(situation(onDisk: true, .failed(.download(.other)))) == .retryFromDisk)
        // The one retry is used up: refuse before recording, not after the phrase.
        #expect(press(situation(onDisk: true, .failed(.loadFromDisk), retried: true)) == .failedOnDisk)
        #expect(press(situation(onDisk: true, .failed(.loadFromDisk)), .person) == .startDownload)
        #expect(press(situation(onDisk: true, .failed(.loadFromDisk), retried: true), .person) == .startDownload)
        // The mark means nothing for a model that is fine or has no files.
        #expect(press(situation(onDisk: true, retried: true)) == .proceed)
        #expect(press(situation(retried: true)) == .startDownload)
    }

    @Test("Упало + нет файлов + пауза: хоткей — «повтор через N с» (вверх), клик — сразу")
    func failedMissingInPause() {
        let until = Self.now.addingTimeInterval(44.2)
        let failed = situation(.failed(.download(.network)), pauseUntil: until)
        #expect(press(failed) == .retryLater(seconds: 45))
        #expect(press(failed, .person) == .startDownload)
    }

    @Test("Упало + нет файлов + пауза кончилась — хоткей качает снова")
    func failedMissingPauseOver() {
        let past = Self.now.addingTimeInterval(-1)
        #expect(press(situation(.failed(.download(.network)), pauseUntil: past)) == .startDownload)
        #expect(press(situation(.failed(.download(.server)))) == .startDownload)
    }

    @Test("Пауза без сбоя не действует: она только про упавшее скачивание")
    func pauseWithoutFailureIgnored() {
        #expect(press(situation(.notLoaded, pauseUntil: Self.now.addingTimeInterval(30))) == .startDownload)
    }

    // MARK: - Nothing can start

    @Test("Мало места — оба числа, скачивание не начато (и с паузой, и без)")
    func noSpace() {
        let required = DiskSpace.modelBytes + DiskSpace.headroomBytes
        let small: Int64 = 312_000_000
        #expect(press(situation(free: small)) == .noSpace(requiredBytes: required, availableBytes: small))
        #expect(press(situation(.failed(.noSpace(requiredBytes: required, availableBytes: small)), free: small))
                == .noSpace(requiredBytes: required, availableBytes: small))
        // Space was freed: "Retry" (and the hotkey) downloads.
        #expect(press(situation(.failed(.noSpace(requiredBytes: required, availableBytes: small))), .person)
                == .startDownload)
    }

    @Test("Место не измерить — не блокируем")
    func unknownSpaceDoesNotBlock() {
        #expect(press(situation(free: nil)) == .startDownload)
    }

    @Test("Нет сети — не начинаем; место важнее сети")
    func offline() {
        #expect(press(situation(offline: true)) == .offline)
        #expect(press(situation(offline: true), .person) == .offline)
        let required = DiskSpace.modelBytes + DiskSpace.headroomBytes
        #expect(press(situation(offline: true, free: 1)) == .noSpace(requiredBytes: required, availableBytes: 1))
        // Files on disk need no network.
        #expect(press(situation(onDisk: true, offline: true)) == .proceed)
    }

    // MARK: - The state after a restart

    @Test("Скачивание шло, когда программа закрылась: без файлов — «не докачалась», с файлами — обычное")
    func atLaunch() {
        #expect(LocalModelState.atLaunch(downloadWasInFlight: true, filesOnDisk: false) == .failed(.interrupted))
        #expect(LocalModelState.atLaunch(downloadWasInFlight: true, filesOnDisk: true) == .notLoaded)
        #expect(LocalModelState.atLaunch(downloadWasInFlight: false, filesOnDisk: false) == .notLoaded)
    }
}
