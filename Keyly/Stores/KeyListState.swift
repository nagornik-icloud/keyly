import Foundation

/// What is known about the stored API key list. Apart from `APIKeyVault` (Keychain, main actor),
/// so the rule "unknown is not none" is covered by `KeyListStateTests`.
enum KeyListState: Equatable {
    /// The Keychain read is under way. It runs off the main thread: a Keychain password prompt used
    /// to hold the whole launch, and until it is answered the list is simply not known.
    case reading
    /// Read: the list — empty included — is the truth.
    case known
    /// Keychain refused, stored data unreadable, or a tool run: the list is unknown, and a write
    /// could replace keys that do exist.
    case unreadable

    /// An empty list may not be taken as "no keys": nothing is reset or reported missing because of it.
    var keysUnknown: Bool { self != .known }

    /// A write replaces the whole stored list — allowed only when that list is known.
    var allowsWrites: Bool { self == .known }

    /// The state once the Keychain has answered. `decodedFine` — the data it returned (or the
    /// plain-text copy) could be read.
    static func afterRead(_ outcome: SecretMigration.Outcome, decodedFine: Bool) -> KeyListState {
        switch outcome {
        case .nothingToMove:          return .known
        case .alreadyInVault, .moved: return decodedFine ? .known : .unreadable
        // Keys may exist in the Keychain; the plain copy, if any, is only a stand-in.
        case .failed:                 return .unreadable
        }
    }
}
