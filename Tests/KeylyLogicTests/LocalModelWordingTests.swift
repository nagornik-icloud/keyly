import Foundation
import Testing
@testable import KeylyLogic

/// Every local-model surface says something that exists in the shipped catalog, on the right
/// carrier: a short badge at the caret, a longer toast at the top. And the end of a download is
/// told only where it is news.
@Suite("LocalModelWording — что и где сказать про локальную модель")
struct LocalModelWordingTests {

    private static let failures: [LocalModelFailure] = [
        .download(.network), .download(.server), .download(.other),
        .noSpace(requiredBytes: 1_000_000_000, availableBytes: 312_000_000),
        .offline, .loadFromDisk, .interrupted,
    ]
    private static let outcomes: [LocalModelPress.Outcome] = [
        .proceed, .retryFromDisk, .startDownload, .downloading(progress: 0.42), .retryLater(seconds: 45),
        .failedOnDisk, .offline, .noSpace(requiredBytes: 1_000_000_000, availableBytes: 312_000_000),
    ]

    private static let catalogKeys: [String: [String: String]] = {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Keyly/Resources/Localizable.xcstrings")
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strings = json["strings"] as? [String: [String: Any]] else { return [:] }
        return strings.compactMapValues { entry in
            (entry["localizations"] as? [String: [String: Any]])?.compactMapValues {
                ($0["stringUnit"] as? [String: Any])?["value"] as? String
            }
        }
    }()

    private func expectInCatalog(_ key: String, arguments: Int = 0) {
        let values = Self.catalogKeys[key]
        #expect(values?["ru"] != nil && values?["en"] != nil, "«\(key)» нет в каталоге на ru/en")
        for (language, value) in values ?? [:] {
            let slots = value.components(separatedBy: "%@").count - 1
            #expect(slots == arguments, "«\(key)» [\(language)]: \(slots) мест под числа, а передаётся \(arguments)")
        }
    }

    @Test("Каждая строка про модель есть в каталоге, и числа ложатся в свои места")
    func everyLineExists() {
        for failure in Self.failures {
            for line in [LocalModelWording.status(for: failure), LocalModelWording.note(for: failure),
                         LocalModelWording.toast(for: failure)] {
                expectInCatalog(line.key, arguments: line.arguments.count + line.sizes.count)
            }
        }
        expectInCatalog(LocalModelWording.readyToast.key)
        for outcome in Self.outcomes {
            switch LocalModelWording.notice(for: outcome) {
            case .none: break
            case .badge(let key, _): expectInCatalog(key)
            case .infoToast(let line), .errorToast(let line): expectInCatalog(line.key, arguments: line.arguments.count + line.sizes.count)
            }
        }
    }

    @Test("Нажатие: пишем — молча; скачивание началось — тост; нет места — тост с числами; остальное — бейдж")
    func pressCarriers() {
        #expect(LocalModelWording.notice(for: .proceed) == .none)
        // The hotkey's retry from disk records at once — nothing to say.
        #expect(LocalModelWording.notice(for: .retryFromDisk) == .none)
        guard case .infoToast(let started) = LocalModelWording.notice(for: .startDownload) else {
            Issue.record("начало скачивания — не тост"); return
        }
        #expect(started.key == "toast.localModel.downloading")
        guard case .errorToast(let space) = LocalModelWording.notice(
            for: .noSpace(requiredBytes: 1_000_000_000, availableBytes: 312_000_000)) else {
            Issue.record("нет места — не тост"); return
        }
        #expect(space.sizes == [1_000_000_000, 312_000_000], "нужно X, свободно Y — оба числа")
        #expect(LocalModelWording.notice(for: .downloading(progress: 0.424))
                == .badge(key: "badge.localModelDownloading", number: 42))
        #expect(LocalModelWording.notice(for: .retryLater(seconds: 45))
                == .badge(key: "badge.localModelRetryLater", number: 45))
        #expect(LocalModelWording.notice(for: .offline) == .badge(key: "badge.localModelOffline", number: nil))
        #expect(LocalModelWording.notice(for: .failedOnDisk) == .badge(key: "badge.localModelNotStarted", number: nil))
    }

    @Test("Нет места — числа и в строке ряда, а не голое «Не удалось скачать»")
    func noSpaceShowsNumbersInRow() {
        let status = LocalModelWording.status(for: .noSpace(requiredBytes: 1_000_000_000, availableBytes: 312_000_000))
        #expect(status.key == "voice.model.noSpace.short")
        #expect(status.sizes == [1_000_000_000, 312_000_000])
        #expect(LocalModelWording.note(for: .noSpace(requiredBytes: 1, availableBytes: 0)).key
                == "voice.mode.onDevice.noSpace")
    }

    // MARK: - Overview "Readiness" row

    @Test("Обзор: нет модели — «Скачать модель», качается — проценты и «Остановить», сбой — причина и «Повторить», готова — строки нет")
    func readinessRowPerState() {
        let missing = LocalModelWording.readinessRow(for: .notLoaded)
        #expect(missing?.action == .download)
        #expect(missing?.hint.key == "overview.check.voiceMode.hint.model")
        #expect(missing?.progress == nil)

        let downloading = LocalModelWording.readinessRow(for: .downloading(progress: 0.429))
        #expect(downloading?.action == .stop)
        #expect(downloading?.hint == .init(key: "overview.check.voiceMode.hint.downloading", arguments: ["42"]),
                "процент — целый и не округлён вверх: 42,9 % ещё не 43 %")
        #expect(downloading?.progress == 0.429)

        let offline = LocalModelWording.readinessRow(for: .failed(.offline))
        #expect(offline?.action == .retry)
        #expect(offline?.hint == LocalModelWording.status(for: .offline), "причина — та же, что в строке на экране голоса")

        #expect(LocalModelWording.readinessRow(for: .ready) == nil)
    }

    @Test("Каждая строка Обзора есть в каталоге, и число процентов ложится в своё место")
    func readinessLinesExist() {
        let states: [LocalModelState] = [.notLoaded, .downloading(progress: 0.5)] + Self.failures.map { .failed($0) }
        for state in states {
            guard let hint = LocalModelWording.readinessRow(for: state)?.hint else {
                Issue.record("нет строки для \(state)"); continue
            }
            expectInCatalog(hint.key, arguments: hint.arguments.count + hint.sizes.count)
        }
    }

    // MARK: - Wizard "Later"

    @Test("Знакомство, «Потом»: называет настоящее сочетание голоса, а без него — кнопку «Скачать»")
    func laterHintNamesTheShortcut() {
        let named = LocalModelWording.laterHint(voiceShortcut: "Option ⌥ + Command ⌘ + R")
        #expect(named == .init(key: "wizard.model.laterHint", arguments: ["Option ⌥ + Command ⌘ + R"]))
        expectInCatalog(named.key, arguments: 1)

        for none in [nil, ""] as [String?] {
            let line = LocalModelWording.laterHint(voiceShortcut: none)
            #expect(line == .init(key: "wizard.model.laterHint.noShortcut"))
            expectInCatalog(line.key)
        }
    }

    @Test("Тост первого нажатия говорит, что запись не началась и что о готовности придёт сообщение")
    func pressToastSaysNothingRecorded() {
        let ru = Self.catalogKeys["toast.localModel.downloading"]?["ru"] ?? ""
        #expect(ru.contains("Запись не началась"), "«\(ru)»")
        #expect(ru.contains("сообщение"), "«\(ru)» — обещание сообщения о готовности")
        // The promise is kept by the ready toast — it must exist.
        #expect(Self.catalogKeys[LocalModelWording.readyToast.key]?["ru"] != nil)
    }

    @Test("Состояние для перерисовки окна — без процентов, остальное как есть")
    func withoutProgressDropsOnlyThePercent() {
        #expect(LocalModelState.downloading(progress: 0.1).withoutProgress
                == LocalModelState.downloading(progress: 0.9).withoutProgress)
        for state in [LocalModelState.notLoaded, .ready, .failed(.offline), .failed(.interrupted)] {
            #expect(state.withoutProgress == state)
        }
    }

    // MARK: - The end of a download

    @Test("Скачалась/упала — тост, только если способ всё ещё локальный и экран голоса не открыт")
    func newsOnlyWhereItIsNews() {
        for result in [LocalModelDownloadResult.ready, .failed(.download(.network))] {
            #expect(LocalModelDownloadNews.notice(for: result, modeIsLocal: true, voiceScreenOnDisplay: false) == result)
            // The method was changed to the cloud meanwhile: "ready to dictate" would mislead.
            #expect(LocalModelDownloadNews.notice(for: result, modeIsLocal: false, voiceScreenOnDisplay: false) == nil)
            // The voice screen shows it in the row — no second copy on top.
            #expect(LocalModelDownloadNews.notice(for: result, modeIsLocal: true, voiceScreenOnDisplay: true) == nil)
        }
    }
}
