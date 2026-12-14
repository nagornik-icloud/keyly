import Foundation

/// Erases the answer to the old "no local model: download or recognise in the cloud?" dialog.
///
/// Versions up to 3.1 asked it once and remembered the answer; "cloud" then sent the recording to
/// the cloud while "Local model" stayed selected. The rule now: if the person chose the local
/// model, nothing goes to the cloud and recognition is local; if they chose a cloud method, the
/// local model isn't needed. The dialog is gone, so its answer must stop
/// acting too.
///
/// The method itself is NOT touched: someone on "Local model" stays on it, and the next press
/// starts the download and says so. Runs on every launch and does nothing once the key is gone.
enum LegacyCloudAnswerMigration {

    /// Where the old dialog kept its answer (`useCloud` / `download`).
    static let storageKey = "voiceToText.modelMissingChoice"

    /// - Returns: the erased answer, `nil` when there was nothing to erase.
    @discardableResult
    static func run(defaults: UserDefaults) -> String? {
        guard let answer = defaults.string(forKey: storageKey) else { return nil }
        defaults.removeObject(forKey: storageKey)
        let mode = defaults.string(forKey: SettingsKeys.voiceRecognitionMode) ?? "default"
        Log.info(.voice, "Старый ответ диалога про модель (\(answer)) стёрт: способ распознавания "
                       + "не меняется (\(mode)), речь без модели в облако больше не уходит")
        return answer
    }
}
