import Foundation
import Carbon

/// System keyboard layouts via TIS. A thin adapter: all pair, direction and conversion logic
/// lives in `KeyboardLayoutPair` / `LayoutConversion` and is covered by tests.
///
/// Replaces the old "switch to the NEXT one in the cycle": with three or more layouts
/// installed, cycling sent the system to an unrelated source (Ukrainian, emoji, a second
/// English variant) — the text was converted, but the layout ended up wrong.
@MainActor
enum KeyboardLayoutService {

    /// The chosen pair survives restarts: auto-detection runs only the first time; after that
    /// it's the user's choice (module screen) and must not be silently overridden.
    /// Not private: the pair picker watches this key to redraw on a change.
    static let pairKey = "layoutSwitchPair"

    // MARK: - Pair

    static var pair: KeyboardLayoutPair? {
        get {
            if let data = UserDefaults.standard.data(forKey: pairKey),
               let stored = try? JSONDecoder().decode(KeyboardLayoutPair.self, from: data) {
                return stored
            }
            // First launch: detect and remember, so the choice stays stable afterwards.
            guard let detected = KeyboardLayoutPair.autoDetect(from: availableSourceIDs()) else {
                Log.warn(.layout, "Пара раскладок не определена — нет RU или EN среди установленных")
                return nil
            }
            if let data = try? JSONEncoder().encode(detected) {
                UserDefaults.standard.set(data, forKey: pairKey)
            }
            Log.info(.layout, "Пара раскладок определена: en=\(detected.enSourceID) ru=\(detected.ruSourceID)")
            return detected
        }
        set {
            guard let newValue, let data = try? JSONEncoder().encode(newValue) else {
                UserDefaults.standard.removeObject(forKey: pairKey); return
            }
            UserDefaults.standard.set(data, forKey: pairKey)
        }
    }

    // MARK: - Reading system state

    /// Id of the layout active RIGHT NOW. Used to determine conversion direction.
    static func currentSourceID() -> String? {
        guard let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return sourceID(of: current)
    }

    static func availableSourceIDs() -> [String] {
        selectableSources().compactMap(sourceID(of:))
    }

    /// Installed layouts with human-readable names — for the pair picker.
    /// The name comes from the SYSTEM: the user picks by the same name they see in the macOS
    /// input menu, not by an id like `com.apple.keylayout.RussianWin`.
    static func availableLayouts() -> [(id: String, name: String)] {
        selectableSources().compactMap { source in
            guard let id = sourceID(of: source) else { return nil }
            let name = TISGetInputSourceProperty(source, kTISPropertyLocalizedName)
                .map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
            return (id: id, name: name ?? id)
        }
    }

    /// The layout the user TYPED in — if it's in our pair.
    /// `nil` means "a third layout is active": converting by guesswork is not allowed.
    static func currentLayout() -> LayoutMapper.Layout? {
        guard let pair, let id = currentSourceID() else { return nil }
        return pair.layout(for: id)
    }

    // MARK: - Conversion table

    /// Conversion by the CHOSEN pair, read from the layouts themselves (the word
    /// used to go through the built-in "US ↔ Russian (Mac)" table whatever the pair was).
    /// Falls back to that table when there is no pair or a layout has no key data.
    ///
    /// Cached per pair and keyboard type: building asks the system for ~100 key translations,
    /// and the ISO/ANSI type moves two keys (§ and `), so a plugged-in keyboard gets a fresh table.
    static func conversion() -> LayoutConversion {
        guard let pair else { return .builtIn }
        let keyboardType = UInt32(LMGetKbdType())
        if let cached = cachedConversion, cached.pair == pair, cached.keyboardType == keyboardType {
            return cached.table
        }
        guard let en = keyMap(sourceID: pair.enSourceID, keyboardType: keyboardType),
              let ru = keyMap(sourceID: pair.ruSourceID, keyboardType: keyboardType) else {
            Log.warn(.layout, "Нет данных клавиш у раскладок пары — перевод по встроенной таблице US ↔ Русская")
            return .builtIn
        }
        let table = LayoutConversion(en: en, ru: ru)
        cachedConversion = (pair, keyboardType, table)
        return table
    }

    private static var cachedConversion: (pair: KeyboardLayoutPair, keyboardType: UInt32, table: LayoutConversion)?

    /// Typing keys of the main block: letters, digits and punctuation. Return, Tab and Space
    /// type the same thing in every layout and are left out.
    private static let typingKeyCodes: [UInt16] = (0...50).map(UInt16.init).filter { ![36, 48, 49].contains($0) }

    private static func keyMap(sourceID target: String, keyboardType: UInt32) -> LayoutKeyMap? {
        guard let source = selectableSources().first(where: { sourceID(of: $0) == target }),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer -> LayoutKeyMap? in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            let keys = typingKeyCodes.map { code in
                LayoutKeyMap.Key(code: code,
                                 plain: character(layout, code: code, shift: false, keyboardType: keyboardType),
                                 shifted: character(layout, code: code, shift: true, keyboardType: keyboardType))
            }
            return LayoutKeyMap(keys: keys)
        }
    }

    /// The character a key types, dead keys taken as their own spacing character. `nil` for
    /// nothing, several characters, or a control/space character.
    private static func character(_ layout: UnsafePointer<UCKeyboardLayout>, code: UInt16,
                                  shift: Bool, keyboardType: UInt32) -> Character? {
        var deadKeyState: UInt32 = 0
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let modifiers: UInt32 = shift ? UInt32(shiftKey >> 8) & 0xFF : 0
        let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), modifiers, keyboardType,
                                    OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeyState,
                                    chars.count, &length, &chars)
        guard status == noErr, length > 0 else { return nil }
        let string = String(utf16CodeUnits: chars, count: length)
        guard string.count == 1, let ch = string.first,
              !ch.isWhitespace, !(ch.unicodeScalars.first?.properties.generalCategory == .control)
        else { return nil }
        return ch
    }

    // MARK: - Switching

    /// Switches the system to the other side of the pair. Targeted, not cycling.
    static func switchToOpposite(of layout: LayoutMapper.Layout) {
        guard let pair else { return }
        select(sourceID: pair.opposite(of: layout))
    }

    private static func select(sourceID target: String) {
        guard let source = selectableSources().first(where: { sourceID(of: $0) == target }) else {
            Log.warn(.layout, "Раскладка \(target) не найдена среди установленных — переключение пропущено")
            return
        }
        TISSelectInputSource(source)
    }

    // MARK: - TIS helpers

    private static func selectableSources() -> [TISInputSource] {
        let props: [CFString: Any] = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as Any,
            kTISPropertyInputSourceIsSelectCapable: true
        ]
        guard let listRef = TISCreateInputSourceList(props as CFDictionary, false)?.takeRetainedValue(),
              let list = listRef as? [TISInputSource] else { return [] }
        return list
    }

    private static func sourceID(of source: TISInputSource) -> String? {
        TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
            .map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
    }
}
