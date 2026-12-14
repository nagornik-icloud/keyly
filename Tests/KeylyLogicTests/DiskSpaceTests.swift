import Foundation
import Testing
@testable import KeylyLogic

/// Disk space check before downloading a model.
struct DiskSpaceTests {

    private var required: Int64 { DiskSpace.modelBytes + DiskSpace.headroomBytes }

    @Test("Места хватает ровно впритык — пускаем")
    func exactlyEnoughPasses() {
        #expect(DiskSpace.check(availableBytes: required) == .enough)
    }

    @Test("На байт меньше — отказ с ОБОИМИ числами")
    func oneByteShortRefuses() {
        let verdict = DiskSpace.check(availableBytes: required - 1)
        #expect(verdict == .notEnough(requiredBytes: required, availableBytes: required - 1))
    }

    @Test("Запас сверх модели заложен — на голом размере модели не пускаем")
    func headroomIsRequired() {
        // Unpacking and compiling need space, and the system behaves unpredictably on a full disk
        // long before zero.
        #expect(DiskSpace.check(availableBytes: DiskSpace.modelBytes) != .enough)
    }

    @Test("Не смогли измерить — НЕ блокируем")
    func unknownDoesNotBlock() {
        // Refusing because we cannot measure is worse than letting the user try.
        #expect(DiskSpace.check(availableBytes: nil) == .unknown)
    }

    @Test("Объём форматируется человекочитаемо")
    func formatsHumanReadable() {
        let text = DiskSpace.format(DiskSpace.modelBytes, locale: Locale(identifier: "en"))
        #expect(!text.isEmpty)
        #expect(text.rangeOfCharacter(from: .decimalDigits) != nil)
    }

    @Test("Единицы — на языке, выбранном в Keyly, а не системы: «1 ГБ», а не «1 GB»")
    func unitsFollowChosenLanguage() {
        #expect(DiskSpace.format(1_000_000_000, locale: Locale(identifier: "ru")) == "1 ГБ")
        #expect(DiskSpace.format(312_000_000, locale: Locale(identifier: "ru")) == "312 МБ")
        #expect(DiskSpace.format(1_000_000_000, locale: Locale(identifier: "en")) == "1 GB")
    }
}
