import Foundation

extension LocalModelWording.Line {
    /// The line in the language the person picked. Lives outside the pure type: the catalog
    /// lookup is app runtime (`LanguageManager`), the choice of line is not.
    @MainActor var text: String {
        let locale = LanguageManager.shared.locale
        let all = arguments + sizes.map { DiskSpace.format($0, locale: locale) }
        return all.isEmpty ? key.loc : String(format: key.loc, arguments: all.map { $0 as CVarArg })
    }
}
