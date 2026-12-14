import Foundation

extension HotKeyConflictOwner {
    /// "This shortcut is already taken by …" — one wording for every place that names a holder
    /// (the conflict banner on screens and in the wizard, the reset report). Each place used to
    /// build it itself, and the conflict banner inserted the global holders' catalog key untranslated.
    var message: String {
        guard let argument else { return messageKey.loc }
        return messageKey.loc(argumentIsCatalogKey ? argument.loc : argument)
    }
}
