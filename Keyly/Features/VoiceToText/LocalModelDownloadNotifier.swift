import Combine
import Foundation

/// Keeps the promise the press made: "downloading the model — will say when it's ready".
///
/// Listens to the end of a NETWORK download only (`LocalTranscriber.downloadFinished`) and tells
/// the person with a toast — the same carrier as the method-switch toast. When to stay silent is
/// decided by `LocalModelDownloadNews`; this class only gathers its inputs and shows the result.
@MainActor
final class LocalModelDownloadNotifier {

    static let shared = LocalModelDownloadNotifier()

    weak var toastPresenter: VoiceErrorToastPresenting?
    /// Where a click on the failure toast leads: the voice screen, where "Retry" lives.
    var onOpenVoiceScreen: (() -> Void)?

    private var subscription: AnyCancellable?

    private init() {}

    func start() {
        guard subscription == nil else { return }
        subscription = LocalTranscriber.shared.downloadFinished
            .receive(on: RunLoop.main)
            .sink { [weak self] result in MainActor.assumeIsolated { self?.tell(result) } }
    }

    private func tell(_ result: LocalModelDownloadResult) {
        let mode = VoiceRecognitionMode.resolved(
            stored: UserDefaults.standard.string(forKey: SettingsKeys.voiceRecognitionMode))
        guard let news = LocalModelDownloadNews.notice(
            for: result, modeIsLocal: mode == .onDevice,
            voiceScreenOnDisplay: VoiceModeReconciler.shared.voiceScreenOnDisplay) else {
            Log.info(.voice, "Локальная модель: итог скачивания (\(result)) без тоста — способ не локальный или экран голоса открыт")
            return
        }
        switch news {
        case .ready:
            toastPresenter?.showVoiceInfoToast(message: LocalModelWording.readyToast.text)
        case .failed(let failure):
            toastPresenter?.showVoiceErrorToast(
                message: LocalModelWording.toast(for: failure).text,
                actionTitle: "toast.openVoice".loc) { [weak self] in self?.onOpenVoiceScreen?() }
        }
    }
}
