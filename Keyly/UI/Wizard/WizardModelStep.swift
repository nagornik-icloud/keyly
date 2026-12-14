import SwiftUI

/// The local model on the guide's "Voice" step, under the "Local model" card (formerly a step
/// of its own): its state, "Download now" — and "Later" in the footer. "Download now" (and "Retry") is the step's primary button and
/// "Later" the secondary one: the step's norm is reaching working dictation.
///
/// A model that isn't downloaded is named and offered for download right here. The
/// default method is local, so without this step a newcomer learned about half a gigabyte only
/// when the first dictation press started downloading it.
struct WizardModelStep: View {

    @ObservedObject private var local = LocalTranscriber.shared
    /// The voice shortcut as it is set now — the "Later" line names it.
    @AppStorage(SettingsKeys.voiceHotKey) private var voiceHotKeyData: Data?
    /// Frozen state for the QA catalog: the step is shown without touching the real model.
    var fixture: LocalModelState? = nil

    private var state: LocalModelState { fixture ?? local.state }
    private var filesOnDisk: Bool { fixture == nil && LocalTranscriber.isDownloadedOnDisk }

    /// "Later" makes sense only while nothing is running or done — the footer reads it.
    static func offersLater(state: LocalModelState, filesOnDisk: Bool) -> Bool {
        switch state {
        case .ready, .downloading: return false
        case .notLoaded, .failed:  return !filesOnDisk
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            card
            Text(hint)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.Colors.fgMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Below the card: what happens if the person moves on now.
    private var hint: String {
        switch state {
        case .downloading:              return "wizard.model.background".loc
        case .ready:                    return "wizard.model.readyHint".loc
        case .notLoaded where filesOnDisk: return "wizard.model.readyHint".loc
        case .notLoaded, .failed:       return LocalModelWording.laterHint(voiceShortcut: voiceShortcut).text
        }
    }

    /// Spelled out ("Option ⌥ + Command ⌘ + R"): this step comes before the shortcuts step, so it
    /// is the first time the guide names the combination.
    private var voiceShortcut: String? {
        voiceHotKeyData.flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) }?.spelledOut
    }

    private var card: some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            Image(systemName: icon.name)
                .font(.system(size: 14))
                .foregroundStyle(icon.tint)
                .frame(width: 20)
            content
        }
        .padding(Theme.Space.m)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.Colors.surface)
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .stroke(Theme.Colors.border, lineWidth: 1))
        )
    }

    private var icon: (name: String, tint: Color) {
        switch state {
        case .ready:                       return ("checkmark.circle.fill", Theme.Colors.success)
        case .notLoaded where filesOnDisk: return ("checkmark.circle.fill", Theme.Colors.success)
        case .failed:                      return ("exclamationmark.triangle.fill", Theme.Colors.warning)
        case .notLoaded, .downloading:     return ("arrow.down.circle", Theme.Colors.fgMuted)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .ready:
            label("voice.model.ready".loc)
        case .notLoaded where filesOnDisk:
            label("voice.model.ready".loc)
        case .notLoaded:
            label("voice.model.notLoaded".loc)
            // The step's primary action; the footer's "Later" is secondary while this is offered.
            Button("wizard.model.download".loc) { start() }
                .buttonStyle(KeylyPrimaryButtonStyle())
        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("voice.model.downloading".loc)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.fg)
                    Spacer(minLength: Theme.Space.m)
                    Text("\(Int(progress * 100)) %")
                        .font(Theme.Typography.mono(11))
                        .foregroundStyle(Theme.Colors.fgDim)
                        .monospacedDigit()
                }
                KeylyProgressBar(value: progress)
            }
            Button("voice.model.stop".loc) { stop() }
                .buttonStyle(KeylySecondaryButtonStyle())
        case .failed(let failure):
            label(LocalModelWording.status(for: failure).text)
            Button("voice.model.retry".loc) { start() }
                .buttonStyle(KeylyPrimaryButtonStyle())
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typography.body)
            .foregroundStyle(Theme.Colors.fg)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func start() {
        guard fixture == nil else { return }
        local.startDownload(.person)
    }

    private func stop() {
        guard fixture == nil else { return }
        local.cancelDownload()
    }
}
