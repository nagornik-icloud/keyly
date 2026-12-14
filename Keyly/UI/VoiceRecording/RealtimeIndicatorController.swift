import AppKit
import SwiftUI

@MainActor
protocol RealtimeIndicatorPresenting: AnyObject {
    func showRealtimeIndicator(session: RealtimeVoiceSession,
                               elapsedProvider: @escaping () -> Int,
                               placement: VoiceIndicatorPlacement)
    /// Dictation ended, processing is running. The indicator STAYS and changes its look.
    func markRealtimeIndicatorProcessing()
    func hideRealtimeIndicator()
}

/// Indicator of an active realtime recording: a capsule where the person put the recording
/// indicator (top center by default, bottom center, top right). The window spans the whole visible
/// area; the capsule is placed in it by SwiftUI alignment, so it stays in place at any width
/// (timer, status change and wave change the width on the fly). It used to be pinned to top
/// center whatever the setting said.
/// Transparent to the mouse (`ignoresMouseEvents`); stopping is hotkey-only.
@MainActor
final class RealtimeIndicatorController: RealtimeIndicatorPresenting {
    private var window: NSWindow?
    /// The indicator phase lives SEPARATELY from the session: "processing" continues after the
    /// session is closed and released. The indicator used to be hidden exactly at that moment, leaving
    /// the user with no sign of work for the whole post-processing time.
    private let state = VoiceOverlayState()
    private var spaceObserver: NSObjectProtocol?
    private let showDuration: TimeInterval = 0.28
    private let hideDuration: TimeInterval = 0.22
    /// Capsule offset from the edge of the visible area (below the menu bar, above the Dock).
    private let topInset: CGFloat = 8
    /// Whether this indicator holds the top slot: only top placements push toasts down.
    private var holdsTopSlot = false

    func showRealtimeIndicator(session: RealtimeVoiceSession,
                               elapsedProvider: @escaping () -> Int,
                               placement: VoiceIndicatorPlacement) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }

        let showTimer = UserDefaults.standard.object(forKey: SettingsKeys.voiceIndicatorShowTimer) as? Bool ?? true

        state.phase = .recording
        let content = RealtimeIndicatorRootView(
            session: session,
            elapsedProvider: elapsedProvider,
            showTimer: showTimer,
            placement: placement,
            inset: topInset,
            state: state
        )
        let hosting = NSHostingView(rootView: content)

        // visibleFrame excludes the menu bar at the top and the Dock: the window sits right under the menu bar
        // at full screen width; the capsule inside is centered by SwiftUI.
        let frame = screen.visibleFrame

        // NSPanel + .nonactivatingPanel: needed to appear over fullscreen apps.
        let panel = IndicatorWindow(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = hosting
        panel.isReleasedWhenClosed = false
        panel.level = .screenSaver
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.setFrame(frame, display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = showDuration
            panel.animator().alphaValue = 1
        }

        window?.close()
        window = panel
        // A capsule at the top takes the top: a toast must go below it, not underneath it (see
        // TopCenterOverlaySlot). At the bottom there is nothing to move the toast away from.
        if placement == .bottomCenter {
            releaseTopSlot()
        } else {
            TopCenterOverlaySlot.occupy(height: RealtimeIndicatorView.capsuleHeight + topInset)
            holdsTopSlot = true
        }
        watchSpaceChange()

        Log.info(.ui, "VoiceIndicator: show \(placement.rawValue) timer=\(showTimer) screen=\(NSStringFromRect(screen.frame))")
    }

    func markRealtimeIndicatorProcessing() {
        guard window != nil else { return }
        state.phase = .processing
        Log.info(.ui, "VoiceIndicator: фаза «обработка»")
    }

    /// The user switched to another Space. The window already shows on all Spaces, but its geometry
    /// was computed from the screen active at start: on another screen (different size,
    /// different notch) the capsule would drift off center. Recompute from the active screen.
    private func watchSpaceChange() {
        guard spaceObserver == nil else { return }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, let window = self.window,
                      let screen = NSScreen.main ?? NSScreen.screens.first else { return }
                window.setFrame(screen.visibleFrame, display: true)
                window.orderFrontRegardless()
                Log.info(.ui, "VoiceIndicator: сменился рабочий стол — переставили окно")
            }
        }
    }

    func hideRealtimeIndicator() {
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
        spaceObserver = nil
        releaseTopSlot()
        guard let window else { return }
        self.window = nil
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = hideDuration
            window.animator().alphaValue = 0
        }, completionHandler: {
            window.orderOut(nil)
            window.close()
        })
        Log.info(.ui, "VoiceIndicator: hide")
    }
}

extension RealtimeIndicatorController {
    /// Releases the top slot ONLY if this indicator took it: the batch plate shares the slot, and an
    /// unconditional release would let a toast slide under a plate that is still showing.
    fileprivate func releaseTopSlot() {
        guard holdsTopSlot else { return }
        TopCenterOverlaySlot.release()
        holdsTopSlot = false
    }
}

/// Container over the whole visible area: the capsule sits where the placement says —
/// `alignment` on a ZStack gives top/bottom center or the top-right corner.
private struct RealtimeIndicatorRootView: View {
    @ObservedObject var session: RealtimeVoiceSession
    let elapsedProvider: () -> Int
    let showTimer: Bool
    let placement: VoiceIndicatorPlacement
    let inset: CGFloat
    @ObservedObject var state: VoiceOverlayState

    private var alignment: Alignment {
        switch placement {
        case .topCenter:    return .top
        case .bottomCenter: return .bottom
        case .topTrailing:  return .topTrailing
        }
    }

    var body: some View {
        ZStack(alignment: alignment) {
            Color.clear
            RealtimeIndicatorView(
                session: session,
                elapsedProvider: elapsedProvider,
                showTimer: showTimer,
                state: state
            )
            .padding(placement == .bottomCenter ? .bottom : .top, inset)
            // Top right: the same distance from the edge as the batch plate (`plateOrigin`).
            .padding(.trailing, placement == .topTrailing ? Theme.Space.l : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }
}

private final class IndicatorWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
