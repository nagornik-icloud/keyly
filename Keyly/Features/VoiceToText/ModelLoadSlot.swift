import Foundation

/// The local model's load slot: one load at a time, and a stopped load is waited out before the
/// next one begins. Knows nothing about the model package, so the order is checked by a test.
///
/// Why the wait: the package answers a cancelled download by deleting the model folder and trying
/// once more (`DownloadUtils.loadModels` in FluidAudio). "Stop" and then "Download" at once used to
/// start a new download into the same folder while the stopped task was still cleaning it up — its
/// cleanup could delete the new files.
@MainActor
final class ModelLoadSlot {

    /// Which load is current. `stop()` moves it on, so a stopped load that still finishes later
    /// (the package may be mid-compile) can tell its result is no longer wanted.
    private(set) var generation = 0
    private var running: Task<Void, Never>?
    /// The last stopped load. The next `start` waits for it; waiting for a finished task is instant.
    private var stopping: Task<Void, Never>?

    var isRunning: Bool { running != nil }

    /// Runs `body` once any stopped load has ended. Does nothing while a load is running.
    /// `body` gets its generation: compare it with `generation` before writing a result.
    func start(_ body: @escaping @MainActor (_ generation: Int) async -> Void) {
        guard running == nil else { return }
        generation += 1
        let mine = generation
        let previous = stopping
        running = Task { @MainActor in
            await previous?.value
            // Stopped while it was still waiting: the body never runs.
            guard self.generation == mine else { return }
            await body(mine)
            if self.generation == mine { self.running = nil }
        }
    }

    /// Cancels the running load and moves the generation on. The task keeps running until the
    /// package notices; the next `start` waits for it.
    func stop() {
        generation += 1
        if let running {
            running.cancel()
            stopping = running
        }
        running = nil
    }

    /// Waits for the running load, if there is one.
    func wait() async {
        await running?.value
    }
}
