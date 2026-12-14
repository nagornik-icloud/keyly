import Foundation

/// Where one API key is used, and where a key used nowhere can be picked — the line under each key
/// in "AI keys" and the delete warning. Keys are picked on each feature's own screen,
/// so the key list only says where its key stands and leads there.
///
/// Pure, apart from the store: the store reads the bindings, this decides how they read.
enum APIKeyUsage {

    enum Use: Equatable {
        case errorFix
        /// Voice: which half of it, when recognition and processing are on different keys.
        case voice(VoiceRole)
        case customModule(UUID)
    }

    enum VoiceRole: Equatable {
        /// Recognition and processing both on this key — "same as recognition" included.
        case both
        case recognition
        case processing
    }

    /// Where a key that is used nowhere can be picked.
    enum Place: Equatable {
        case errorFix
        case voice(VoiceRole)
        /// The custom commands list: each command picks its key on its own screen.
        case customCommands
    }

    /// The bindings as the features read them (`APIKeyStore.currentSelection`).
    struct Bindings {
        var errorFix: UUID
        var recognition: UUID
        /// Processing's OWN key; `nil` = "same as recognition".
        var processingOwn: UUID?
        /// Custom modules in the window's order, each with the key it uses. Only modules that
        /// exist: a binding left by a deleted module is not a use.
        var customModules: [(module: UUID, key: UUID)]
    }

    static func uses(of keyId: UUID, in bindings: Bindings) -> [Use] {
        var out: [Use] = []
        if bindings.errorFix == keyId { out.append(.errorFix) }
        let recognises = bindings.recognition == keyId
        let processes = (bindings.processingOwn ?? bindings.recognition) == keyId
        switch (recognises, processes) {
        case (true, true):   out.append(.voice(.both))
        case (true, false):  out.append(.voice(.recognition))
        case (false, true):  out.append(.voice(.processing))
        case (false, false): break
        }
        out += bindings.customModules.filter { $0.key == keyId }.map { .customModule($0.module) }
        return out
    }

    /// A key that can't recognise speech (Claude) is offered to voice processing only: a link to
    /// "Voice" promising recognition would lead to a picker that refuses it.
    static func pickPlaces(canRecognise: Bool) -> [Place] {
        [.errorFix, .voice(canRecognise ? .both : .processing), .customCommands]
    }
}

extension APIKeyUsage.Use {
    /// The feature this use is — its screen is where the key is picked.
    var context: APIKeyContext {
        switch self {
        case .errorFix:             return .errorFix
        case .voice(.processing):   return .textPolish
        case .voice:                return .voiceToText
        case .customModule(let id): return .customModule(id)
        }
    }
}
