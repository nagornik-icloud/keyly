import Foundation

/// Where a failed recognition is fixed — what a click on its toast opens.
///
/// Every recognition toast used to open the voice screen whatever the cause: a network failure
/// sent people to a screen where nothing changes it. The cause decides now:
/// the key goes to the voice key rows, the model to the top of the voice screen where
/// the recognition method and model are chosen, and the network or the service goes nowhere —
/// the toast already says what happened.
enum RecognitionFixRoute {
    enum Place: Equatable {
        /// The voice screen's key rows: the key is refused, belongs to another provider, or its
        /// account hit a limit — another key is chosen there.
        case keys
        /// The top of the voice screen: where the recognition method and model are chosen.
        case model
        /// Nothing to fix in Keyly: the network, the service, or the recording itself.
        case nowhere
    }

    static func place(for error: Error) -> Place {
        switch TranscriptionFailureReason.of(error) {
        // Our own refusals are key refusals too: the provider can't recognise speech, all keys
        // were tried.
        case .otherProvider, .ownMessage, .key, .quota, .rateLimit, .generic:
            return .keys
        case .model, .badRequest:
            return .model
        case .offline, .timeout, .network, .server, .badResponse, .noText, .tooLarge:
            return .nowhere
        }
    }
}
