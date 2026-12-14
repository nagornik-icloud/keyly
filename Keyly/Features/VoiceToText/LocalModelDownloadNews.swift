import Foundation

/// How a NETWORK download of the local model ended. Loading files already on disk is not news:
/// it takes seconds and happens on its own at the first dictation.
enum LocalModelDownloadResult: Equatable {
    case ready
    case failed(LocalModelFailure)
}

/// Whether to tell the person that the download ended. A PURE type.
///
/// The press promised "will say when it's ready", so the end is told — but only where it is news:
/// - the method is no longer local: "ready to dictate" would mislead someone now dictating in the
///   cloud, and a failure no longer stops their dictation;
/// - the voice screen is on display: its model row already shows the result, a toast on top of it
///   would say it twice (the method observer silences its own toast the same way).
enum LocalModelDownloadNews {

    static func notice(for result: LocalModelDownloadResult,
                       modeIsLocal: Bool,
                       voiceScreenOnDisplay: Bool) -> LocalModelDownloadResult? {
        guard modeIsLocal, !voiceScreenOnDisplay else { return nil }
        return result
    }
}
