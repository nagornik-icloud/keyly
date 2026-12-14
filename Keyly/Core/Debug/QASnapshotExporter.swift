#if DEBUG
import SwiftUI
import AppKit

/// Deterministic visual dump for visual checks.
///
/// With env `KEYLY_QA_SNAPSHOT=1` (hook in `AppDelegate`) renders EVERY `QACatalog` entry via
/// `ImageRenderer` into a separate PNG (`<id>.png`) in `.qa-shots/` and quits the app.
/// This is the "full visual" for the team — no flaky screenshots and no manual walk through
/// screens. The `MANIFEST.txt` next to them is for matching against `docs/qa/visual-inventory.md`.
@MainActor
enum QASnapshotExporter {

    static func run() {
        if VitrinaOverlayShots.isRequested { VitrinaOverlayShots.run(); return }
        if VitrinaFieldShots.isRequested { Task { await VitrinaFieldShots.run() }; return }
        let outDir = outputDirectory()
        do {
            try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        } catch {
            err("не удалось создать \(outDir.path): \(error.localizedDescription)")
            NSApp.terminate(nil)
            return
        }

        let entries = QACatalog.entries
        var written: [String] = []
        var tooTall: [String] = []
        for entry in entries {
            if let url = render(entry, into: outDir) {
                written.append(entry.id)
                log("wrote \(url.lastPathComponent)")
            } else {
                err("FAILED \(entry.id)")
            }
            if let fit = entry.fit, !fits(entry, fit) { tooTall.append(entry.id) }
        }

        let manifest = written.joined(separator: "\n") + "\n"
        try? manifest.write(to: outDir.appendingPathComponent("MANIFEST.txt"),
                            atomically: true, encoding: .utf8)
        log("done: \(written.count)/\(entries.count) → \(outDir.path)")
        if !tooTall.isEmpty {
            // A non-zero exit, not a log line: `qa-capture.sh` stops on it, and a run that only
            // printed would be read as a passed capture.
            err("ВЫШЕ ОКНА: \(tooTall.joined(separator: ", ")) — шаг не помещается в окно, низ срезан")
            exit(1)
        }
        NSApp.terminate(nil)
    }

    /// Whether the content fits its fixed window. Measured on the content with its height left
    /// free: in the window-sized frame an overflow does not show as a taller picture — the header
    /// gets squeezed off the top instead, so the frame itself can't tell.
    private static func fits(_ entry: QACatalogEntry, _ fit: QAFitCheck) -> Bool {
        let renderer = ImageRenderer(content: fit.natural.environment(\.colorScheme, .dark))
        // 2x, as the frames: half-point heights (a 4.5pt margin) survive the rounding to pixels.
        renderer.scale = 2
        guard let image = renderer.cgImage else {
            err("\(entry.id): высоту не измерить — проверка окна НЕ СОСТОЯЛАСЬ")
            return false
        }
        let needed = CGFloat(image.height) / renderer.scale
        let room = fit.windowHeight - needed
        let pt = { (value: CGFloat) in String(format: "%.1f", value) }
        log("\(entry.id): нужно \(pt(needed)) pt из \(pt(fit.windowHeight)), запас \(pt(room)) pt")
        if room < 0 {
            err("\(entry.id): нужно \(pt(needed)) pt, окно \(pt(fit.windowHeight)) pt — выше на \(pt(-room)) pt")
            return false
        }
        return true
    }

    /// Where to write: `KEYLY_QA_OUT` (set by `scripts/qa-capture.sh`), otherwise `.qa-shots`
    /// in the current working directory.
    static func outputDirectory() -> URL {
        let env = ProcessInfo.processInfo.environment
        if let custom = env["KEYLY_QA_OUT"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(".qa-shots", isDirectory: true)
    }

    private static func render(_ entry: QACatalogEntry, into dir: URL) -> URL? {
        let content = entry.content
            .frame(width: entry.width, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(entry.padding)
            .frame(width: entry.width + entry.padding * 2, alignment: .topLeading)
            .background(Theme.Colors.bg)
            .environment(\.colorScheme, .dark)

        let renderer = ImageRenderer(content: content)
        renderer.scale = 2.0
        renderer.isOpaque = true

        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            return nil
        }
        let url = dir.appendingPathComponent("\(entry.id).png")
        do {
            try png.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    private static func log(_ s: String) {
        FileHandle.standardOutput.write("QA-SNAPSHOT: \(s)\n".data(using: .utf8)!)
    }
    private static func err(_ s: String) {
        FileHandle.standardError.write("QA-SNAPSHOT: \(s)\n".data(using: .utf8)!)
    }
}
#endif
