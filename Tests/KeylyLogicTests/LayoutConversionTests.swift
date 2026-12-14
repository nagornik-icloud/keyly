import Testing
@testable import KeylyLogic

/// Conversion by the CHOSEN pair. The key maps below are what macOS layouts
/// really type, read from the system with `UCKeyTranslate` (ISO keyboard): keys
/// 0…50 without Return, Tab and Space, plain row and Shift row. Real data, not hand-typed
/// guesses — a guessed table would test our idea of the layout, not the layout.
struct LayoutConversionTests {

    private static let codes: [UInt16] = (0...50).map(UInt16.init).filter { ![36, 48, 49].contains($0) }

    private static func map(_ rows: (String, String)) -> LayoutKeyMap {
        let plain = Array(rows.0), shifted = Array(rows.1)
        precondition(plain.count == codes.count && shifted.count == codes.count, "строка фикстуры не той длины")
        return LayoutKeyMap(keys: codes.indices.map {
            LayoutKeyMap.Key(code: codes[$0], plain: plain[$0], shifted: shifted[$0])
        })
    }

    static let us = map(("asdfhgzxcv§bqweryt123465=97-80]ou[iplj'k;\\,/nm.`",
                         "ASDFHGZXCV±BQWERYT!@#$^%+(&_*)}OU{IPLJ\"K:|<?NM>~"))
    static let russianMac = map(("фыварпячсм>ийцукне123465=97-80ъщгхшздоэлжёб/тью]",
                                 "ФЫВАРПЯЧСМ<ИЙЦУКНЕ!\"№%,:+(._;)ЪЩГХШЗДОЭЛЖЁБ?ТЬЮ["))
    static let russianPC = map(("фыварпячсмёийцукне123465=97-80ъщгхшздоэлж\\б.тьюё",
                                "ФЫВАРПЯЧСМЁИЙЦУКНЕ!\"№;:%+(?_*)ЪЩГХШЗДОЭЛЖ/Б,ТЬЮË"))
    static let ukrainianPC = map(("фіварпячсм\\ийцукне123465=97-80їщгхшздоєлжʼб.тьюґ",
                                  "ФІВАРПЯЧСМ/ИЙЦУКНЕ!\"№;:%+(?_*)ЇЩГХШЗДОЄЛЖ₴Б,ТЬЮҐ"))
    static let dvorak = map(("aoeudi;qjk§x',.pfy123465]97[80=rg/clnh-ts\\wzbmv`",
                             "AOEUDI:QJK±X\"<>PFY!@#$^%}(&{*)+RG?CLNH_TS|WZBMV~"))

    // MARK: - The common pair behaves exactly as before

    @Test("US + Русская (Mac) из системы переводит так же, как встроенная таблица")
    func realUSRussianMatchesBuiltIn() {
        let real = LayoutConversion(en: Self.us, ru: Self.russianMac)
        for ch in LayoutMapper.layout1 {
            #expect(real.convert(String(ch), from: .en) == LayoutConversion.builtIn.convert(String(ch), from: .en),
                    "«\(ch)» с латиницы")
        }
        for ch in LayoutMapper.layout2 {
            #expect(real.convert(String(ch), from: .ru) == LayoutConversion.builtIn.convert(String(ch), from: .ru),
                    "«\(ch)» с кириллицы")
        }
        #expect(real.convert("ghbdtn", from: .en) == "привет")
        #expect(real.detectLayout(of: "ghbdtn") == .en)
        #expect(real.detectLayout(of: "руддщ") == .ru)
    }

    @Test("Повторное нажатие возвращает исходное для каждого знака пары US + Русская (Mac)")
    func directedRoundTripIsExact() {
        let table = LayoutConversion(en: Self.us, ru: Self.russianMac)
        for key in Self.us.keys {
            for ch in [key.plain, key.shifted].compactMap({ $0 }) {
                let there = table.convert(String(ch), from: .en)
                #expect(table.convert(there, from: .ru) == String(ch), "«\(ch)» → «\(there)» не вернулся")
            }
        }
    }

    // MARK: - Pairs the fixed table got wrong

    @Test("«Русская – ПК»: знаки препинания с тех клавиш, где они в ПК-раскладке")
    func russianPCPunctuation() {
        let table = LayoutConversion(en: Self.us, ru: Self.russianPC)
        // In "Russian – PC" the full stop is on the key US types "/", and "?" is Shift+7.
        #expect(table.convert("Ghbdtn/", from: .en) == "Привет.")
        #expect(table.convert("rfr ltkf&", from: .en) == "как дела?")
        #expect(table.convert("Руддщ.", from: .ru) == "Hello/")
        // The fixed Mac table puts other characters there — the reason for the change.
        #expect(LayoutConversion.builtIn.convert("Ghbdtn/", from: .en) != "Привет.")
    }

    @Test("Украинская (ПК): і, ї, є, ґ переводятся и определяют направление")
    func ukrainianLetters() {
        let table = LayoutConversion(en: Self.us, ru: Self.ukrainianPC)
        #expect(table.convert("ghbdsn", from: .en) == "привіт")
        #expect(table.convert("'", from: .en) == "є")
        #expect(table.convert("]", from: .en) == "ї")
        #expect(table.detectLayout(of: "привіт") == .ru)
        #expect(table.detectLayout(of: "її") == .ru)
        #expect(table.convert("привіт", from: .ru) == "ghbdsn")
    }

    @Test("Dvorak: латинские буквы на своих местах, слово собирается верно")
    func dvorakLetters() {
        let table = LayoutConversion(en: Self.dvorak, ru: Self.russianMac)
        // The Russian "hello" typed with Dvorak active: its six letters sit on Dvorak's i d x e y b.
        #expect(table.convert("idxeyb", from: .en) == "привет")
        #expect(table.convert("привет", from: .ru) == "idxeyb")
        #expect(LayoutConversion.builtIn.convert("idxeyb", from: .en) != "привет")
    }

    // MARK: - Edges

    @Test("Цифры и знаки, одинаковые в обеих раскладках, остаются собой")
    func sharedCharactersStay() {
        let table = LayoutConversion(en: Self.us, ru: Self.russianPC)
        #expect(table.convert("2026", from: .en) == "2026")
        #expect(table.convert("2026", from: .ru) == "2026")
        #expect(table.convert("🙂 \n", from: .en) == "🙂 \n")
    }

    @Test("Без букв направление неизвестно — решает текущая раскладка, а не догадка")
    func noLettersNoDirection() {
        let table = LayoutConversion(en: Self.us, ru: Self.ukrainianPC)
        #expect(table.detectLayout(of: "2026, !") == nil)
        #expect(table.detectLayout(of: "") == nil)
    }

    @Test("Знак на двух клавишах одной раскладки переводится по клавише основного блока")
    func duplicateCharacterPrefersMainBlock() {
        // "Russian – PC" types the letter yo both on the ISO key left of "1" (US "§") and on the key by
        // the left Shift (US "`"). Back to Latin it goes by the main-block key.
        let table = LayoutConversion(en: Self.us, ru: Self.russianPC)
        #expect(table.convert("ё", from: .ru) == "`")
        #expect(table.convert("§", from: .en) == "ё")
    }
}
