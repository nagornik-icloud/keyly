import Foundation

/// The "this feature needs an API key" refusal of the text features (typo correction, custom
/// modules). A narrow protocol: a service says WHICH feature lacks a key, not how to show it.
@MainActor
protocol MissingKeyPresenting: AnyObject {
    /// `feature` — what the message starts with: the module title or the custom module's name.
    func presentMissingKey(for context: APIKeyContext, feature: String)
}

/// The refusal goes by the common rule for refusals: a toast with a way out,
/// not a modal window.
///
/// It used to be a system `NSAlert`: in the middle of typing in another app it took the focus,
/// had to be closed by hand, and its button opened Settings as a whole, where the key form still
/// had to be found. Every other refusal (key rejected, quota, no network) arrives as a toast that
/// takes no focus — this one now does too, and a click leads straight to the "Add API key" sheet
/// on the feature's own screen.
@MainActor
final class MissingKeyToastPresenter: MissingKeyPresenting {
    weak var toastPresenter: VoiceErrorToastPresenting?
    /// Click on the toast. Set by AppDelegate: opens the key sheet for this feature.
    var onAddKey: ((APIKeyContext) -> Void)?

    func presentMissingKey(for context: APIKeyContext, feature: String) {
        toastPresenter?.showVoiceErrorToast(message: "toast.missingKey".loc(feature),
                                            actionTitle: "keys.picker.add".loc) { [weak self] in
            self?.onAddKey?(context)
        }
    }
}
