import Foundation

/// Where a failure is fixed — what a click on its error toast opens.
///
/// The error toast is clickable for the way to the fix (people expect it to open the settings of
/// the right module), but every click opened Settings as a whole, on the key list. A model is
/// chosen on the module's screen, the microphone in System Settings, and a network failure is
/// fixed nowhere in Keyly — sending people to the key list for those made them search themselves.
enum FixPlace: Equatable {
    /// The screen where this feature's key and model are chosen.
    case feature(APIKeyContext)
    /// System Settings → Privacy & Security → Microphone.
    case microphoneAccess
    /// System Settings → Sound → Input: the microphone is busy or the wrong input is selected.
    case soundInput
    /// Nothing to fix in Keyly or the system: no network, provider outage, the provider account's
    /// money. The toast already says what happened; a click only closes it.
    case nowhere
}

/// Failure → place of the fix. Pure, so the route is checked by a test, not by breaking a key.
enum FixRoute {

    /// Where a text request failure of `context` is fixed.
    static func place(for failure: LLMFailure, context: APIKeyContext) -> FixPlace {
        switch failure {
        // The key or the model is wrong, or the model answered unusably — both are chosen on the
        // feature's screen.
        case .missingKey, .otherProvider, .badKey, .badModel, .badParams, .noModelAccess,
             .modelUnavailable, .emptyAnswer, .truncated, .refused, .generic:
            return .feature(context)
        // The network, the provider, or money on the provider account: nothing on a Keyly screen
        // changes that, and the toast text already says where it is fixed.
        case .offline, .timeout, .network, .outage, .rateLimited, .providerQuota,
             .noCredit, .billing, .spendLimit, .tierCap:
            return .nowhere
        }
    }

    static func place(for error: Error, provider: APIProvider, context: APIKeyContext) -> FixPlace {
        place(for: LLMFailure.classify(error, provider: provider), context: context)
    }
}
