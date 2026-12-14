import Foundation

/// "Reset hotkeys" that respects who already holds a default.
///
/// The reset used to write all the defaults blindly. If ⌥⌘L had meanwhile gone to a snippet or
/// an app, layout got it too: two holders of one key, and whichever registered first fired. Every
/// other way of assigning a shortcut passes the conflict check; the reset skipped it.
///
/// Pure: the holders are passed in, so the decision is tested without `UserDefaults`.
struct HotKeyResetPlan: Equatable {

    /// A value to store. `nil` — clear the field (explicit "not assigned").
    struct Write: Equatable {
        let key: String
        let combo: KeyCombo?
    }

    /// A default that was NOT put back because something outside the reset holds it.
    struct Skipped: Equatable {
        let key: String
        let combo: KeyCombo
        let owner: HotKeyConflictOwner
        /// What the field holds after the reset — its previous shortcut, or `nil`.
        let left: KeyCombo?
    }

    let writes: [Write]
    let skipped: [Skipped]

    /// - Parameters:
    ///   - defaults: the out-of-the-box table (`HotKeyManager.defaultHotKeys`).
    ///   - current: what a field of that table holds now.
    ///   - outsideOwner: who holds a combination OUTSIDE the reset fields — apps, custom modules,
    ///     snippets. The reset fields themselves are not asked: they are rewritten together, and
    ///     their defaults never collide with each other.
    static func make(defaults: [(key: String, combo: KeyCombo)],
                     current: (String) -> KeyCombo?,
                     outsideOwner: (KeyCombo) -> HotKeyConflictOwner?) -> HotKeyResetPlan {
        var restored: [Write] = []
        var taken: [(key: String, combo: KeyCombo, owner: HotKeyConflictOwner)] = []
        for (key, combo) in defaults {
            if let owner = outsideOwner(combo) {
                taken.append((key, combo, owner))
            } else {
                restored.append(Write(key: key, combo: combo))
            }
        }

        // A field whose default is taken KEEPS its shortcut: the reset must not leave it with no key
        // when it can avoid it. The exception is a shortcut that is now another field's restored
        // default (someone had moved ⌥⌘R to layout) — keeping it would create the very duplicate
        // this plan exists to prevent.
        let restoredCombos = Set(restored.compactMap(\.combo))
        var clears: [Write] = []
        var skipped: [Skipped] = []
        for item in taken {
            let now = current(item.key)
            var left = now
            if let now, restoredCombos.contains(now) {
                left = nil
                clears.append(Write(key: item.key, combo: nil))
            }
            skipped.append(Skipped(key: item.key, combo: item.combo, owner: item.owner, left: left))
        }
        return HotKeyResetPlan(writes: restored + clears, skipped: skipped)
    }
}
