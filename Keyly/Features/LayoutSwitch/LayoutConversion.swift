import Foundation

/// What one keyboard layout types on each physical key, plain and with Shift.
///
/// Filled from the SYSTEM layout data by `KeyboardLayoutService`; this type knows nothing about
/// TIS, so the conversion rules below are tested on fixed key maps.
struct LayoutKeyMap: Equatable {
    struct Key: Equatable {
        let code: UInt16
        let plain: Character?
        let shifted: Character?
    }
    let keys: [Key]
}

/// Conversion between the two layouts of the pair, built from what each of them types on the
/// SAME physical key.
///
/// A word used to be converted by one built-in table, "US ↔ Russian (Mac)", whatever
/// pair was chosen. In "Russian – PC" punctuation sits on other keys, Ukrainian
/// has і, ї, є, ґ, and Dvorak or Colemak move the Latin letters: the system switched to the right
/// layout while the word came out wrong. The table now comes from the chosen layouts themselves.
struct LayoutConversion: Equatable {
    private let enToRu: [Character: Character]
    private let ruToEn: [Character: Character]
    /// Letters only one side of the pair types: the evidence of which layout a text came from.
    private let enLetters: Set<Character>
    private let ruLetters: Set<Character>

    init(en: LayoutKeyMap, ru: LayoutKeyMap) {
        var ruByCode: [UInt16: LayoutKeyMap.Key] = [:]
        for key in ru.keys where ruByCode[key.code] == nil { ruByCode[key.code] = key }
        let ordered = en.keys.sorted { Self.priority($0.code) < Self.priority($1.code) }

        var enToRu: [Character: Character] = [:]
        var ruToEn: [Character: Character] = [:]
        // A character typed on two keys of one layout maps by the FIRST of them: the plain level
        // before Shift (typed more often), then a fixed key order. The same key on both sides,
        // identical characters included, claims its character: digits stay digits, and a later
        // key can't steal "1" for itself.
        for shifted in [false, true] {
            for enKey in ordered {
                guard let ruKey = ruByCode[enKey.code],
                      let a = shifted ? enKey.shifted : enKey.plain,
                      let b = shifted ? ruKey.shifted : ruKey.plain else { continue }
                if enToRu[a] == nil { enToRu[a] = b }
                if ruToEn[b] == nil { ruToEn[b] = a }
            }
        }
        self.enToRu = enToRu
        self.ruToEn = ruToEn

        let enTyped = Set(en.keys.flatMap { [$0.plain, $0.shifted].compactMap { $0 } })
        let ruTyped = Set(ru.keys.flatMap { [$0.plain, $0.shifted].compactMap { $0 } })
        enLetters = enTyped.subtracting(ruTyped).filter(\.isLetter)
        ruLetters = ruTyped.subtracting(enTyped).filter(\.isLetter)
    }

    /// Two tables of equal length, position = key. The form the built-in table is written in.
    init(enTable: [Character], ruTable: [Character]) {
        let count = min(enTable.count, ruTable.count)
        func keys(_ table: [Character]) -> [LayoutKeyMap.Key] {
            (0..<count).map { LayoutKeyMap.Key(code: UInt16($0), plain: table[$0], shifted: nil) }
        }
        self.init(en: LayoutKeyMap(keys: keys(enTable)), ru: LayoutKeyMap(keys: keys(ruTable)))
    }

    /// "US ↔ Russian (Mac)" — the fallback when the system can't describe the chosen layouts
    /// (no pair yet, or a source without key data).
    static let builtIn = LayoutConversion(enTable: LayoutMapper.layout1, ruTable: LayoutMapper.layout2)

    /// The ISO key left of "1" (§ on Apple keyboards) goes last: on ISO keyboards some layouts
    /// put the same character there and on the key by the left Shift, and the main-area key wins.
    private static func priority(_ code: UInt16) -> Int {
        code == 10 ? Int(UInt16.max) + 1 : Int(code)
    }

    // MARK: - Direction

    /// The layout a text was typed in, from the text itself: letters only the Latin side types
    /// against letters only the Cyrillic side types. Why not the current system layout — see
    /// `LayoutMapper.detectLayout`. `nil` — no such letters, or as many of one as of the other.
    func detectLayout(of text: String) -> LayoutMapper.Layout? {
        var en = 0, ru = 0
        for ch in text {
            if enLetters.contains(ch) { en += 1 } else if ruLetters.contains(ch) { ru += 1 }
        }
        if ru > en { return .ru }
        if en > ru { return .en }
        return nil
    }

    // MARK: - Conversion

    /// Conversion knowing the source layout: exactly one dictionary, so a second press with the
    /// opposite direction brings the text back.
    func convert(_ text: String, from layout: LayoutMapper.Layout) -> String {
        let table = layout == .en ? enToRu : ruToEn
        var result = String()
        result.reserveCapacity(text.count)
        for ch in text { result.append(table[ch] ?? ch) }
        return result
    }

    /// Conversion guessing per character, Latin side first. Only for when the direction is
    /// unknown: characters both sides type can't be told apart (see `LayoutMapper.convert(_:)`).
    func convert(_ text: String) -> String {
        var result = String()
        result.reserveCapacity(text.count)
        for ch in text { result.append(enToRu[ch] ?? ruToEn[ch] ?? ch) }
        return result
    }
}
