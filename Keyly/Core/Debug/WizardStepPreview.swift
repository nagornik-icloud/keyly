import SwiftUI

/// Which welcome-guide step to capture and in which state.
///
/// The enum ITSELF is available in every configuration; only its renderer is under `#if DEBUG`.
/// While it was entirely behind the flag, `WizardView` referenced a type that doesn't exist in
/// Release, and the Release build failed to compile. It went unnoticed for a long time because
/// only Debug was built.
///
/// The "Keys" cases are the try-out table: each blocker has its own honest line, and a
/// state nobody captures is a state nobody checks.
enum WizardStepPreview: CaseIterable {
    // Step 1 "Access"
    case accessDenied
    /// Not granted, and the locked "Next" was pressed: the reason line shows only then.
    case accessLockedNext
    case accessGranted
    /// Accessibility shows as granted, but macOS applies it only after a restart.
    case accessNeedsRestart
    // Step 2 "Voice"
    case voiceLocalNotDownloaded
    case voiceLocalDownloading
    case voiceCloudNoKey
    // Step 3 "Keys"
    case keys
    case keysNoAccess
    case keysNeedsRestart
    case keysInputMonitoring
    case accessInputMonitoring
    /// Typos without a key and the local model put off: two rows with a line — the tallest step.
    case keysNoKeyModelPutOff
    case keysModelDownloading
    case keysCloudNoKey
    case keysNoMicrophone
    // Step 4 "Summary"
    /// Some done, some left (the model downloading, no key) — the tallest summary.
    case summary
    case summaryAllDone
    /// The guide run again from Settings with undo cleared: its link shows no shortcut.
    case summaryUndoUnassigned

    /// The frozen inputs of this state.
    var fixture: WizardFixture {
        switch self {
        case .accessDenied:
            return WizardFixture(step: .access, accessibilityGranted: false, microphoneGranted: false,
                                 microphoneCanAsk: true)
        case .accessLockedNext:
            return WizardFixture(step: .access, accessibilityGranted: false, microphoneGranted: false,
                                 microphoneCanAsk: true, triedLockedNext: true)
        case .accessGranted:
            return WizardFixture(step: .access)
        case .accessNeedsRestart:
            // The tallest variant: the microphone still asks.
            return WizardFixture(step: .access, needsRestart: true, microphoneGranted: false,
                                 microphoneCanAsk: true)
        case .voiceLocalNotDownloaded:
            return WizardFixture(step: .voice, modelState: .notLoaded)
        case .voiceLocalDownloading:
            return WizardFixture(step: .voice, modelState: .downloading(progress: 0.42))
        case .voiceCloudNoKey:
            return WizardFixture(step: .voice, mode: .cloudBatch, modelState: .notLoaded)
        case .keys:
            return WizardFixture(step: .keys)
        case .keysNoAccess:
            return WizardFixture(step: .keys, accessibilityGranted: false)
        case .keysNeedsRestart:
            return WizardFixture(step: .keys, needsRestart: true)
        case .keysInputMonitoring:
            return WizardFixture(step: .keys, keysStripped: true)
        case .accessInputMonitoring:
            return WizardFixture(step: .access, keysStripped: true)
        case .keysNoKeyModelPutOff:
            return WizardFixture(step: .keys, modelState: .notLoaded, errorFixKey: false)
        case .keysModelDownloading:
            return WizardFixture(step: .keys, modelState: .downloading(progress: 0.42))
        case .keysCloudNoKey:
            return WizardFixture(step: .keys, mode: .cloudBatch, modelState: .notLoaded)
        case .keysNoMicrophone:
            return WizardFixture(step: .keys, microphoneGranted: false, microphoneCanAsk: true)
        case .summary:
            return WizardFixture(step: .summary, modelState: .downloading(progress: 0.42),
                                 errorFixKey: false, layoutTried: true)
        case .summaryAllDone:
            return WizardFixture(step: .summary, layoutTried: true)
        case .summaryUndoUnassigned:
            return WizardFixture(step: .summary, modelState: .downloading(progress: 0.42),
                                 errorFixKey: false, layoutTried: true, undoAssigned: false)
        }
    }
}

/// What the real guide reads from the system, the model and the key store, frozen for one
/// captured state: on the developer's Mac permissions are granted and the model is there, and the
/// newcomer's states can't be reproduced otherwise.
struct WizardFixture {
    var step: WizardStep
    var accessibilityGranted = true
    var needsRestart = false
    var keysStripped = false
    var microphoneGranted = true
    var microphoneCanAsk = false
    var triedLockedNext = false
    var mode: VoiceRecognitionMode = .onDevice
    var modelState: LocalModelState = .ready
    var errorFixKey = true
    /// The recognition key's provider; `nil` — no recognition key. The name is a placeholder.
    var recognitionKey: APIProvider? = nil
    var layoutTried = false
    var undoAssigned = true
}

#if DEBUG
/// Renders individual wizard steps for the QA catalog.
extension WizardStepPreview {
    @MainActor
    static func view(_ preview: WizardStepPreview) -> some View {
        WizardView(onFinish: { _ in }, previewState: preview)
            // Matches the real wizard window (AppDelegate) — otherwise the frame shows the wrong size,
            // and the dead space in the snapshot doesn't match the product.
            .frame(width: WizardView.windowSize.width, height: WizardView.windowSize.height)
    }

    /// The step at the window's width with its height left free — what it NEEDS. In the fixed
    /// frame above an overflow does not grow the picture: the header is squeezed off the top
    /// instead (a step once lost its header that way), so the exporter checks this one.
    @MainActor
    static func naturalView(_ preview: WizardStepPreview) -> some View {
        WizardView(onFinish: { _ in }, previewState: preview)
            .frame(width: WizardView.windowSize.width)
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
