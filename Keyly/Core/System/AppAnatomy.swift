import Foundation

/// What an app is built on, read from its bundle layout — not from a list of bundle ids.
///
/// A list goes stale with every fork and rebrand (Cursor, Windsurf, VSCodium, Kiro… are all VS Code
/// underneath), while the layout of the bundle says it directly: Electron apps ship
/// `Electron Framework.framework`, VS Code and its forks also carry `Resources/app/out/vs`, and
/// Chromium browsers ship `<Name> Framework.framework` ("Google Chrome Framework", "Microsoft Edge
/// Framework", "Brave Browser Framework") with Chromium's ICU data `Resources/icudtl.dat` inside —
/// the name alone would also catch an AppKit app that happens to bundle "Some Framework.framework",
/// and AppKit reacts to `AXEnhancedUserInterface` by turning window animations off.
enum AppAnatomy {

    enum Kind: Equatable {
        /// A Chromium browser: builds its accessibility tree on `AXEnhancedUserInterface`.
        case chromiumBrowser
        /// An Electron app: builds the tree on `AXManualAccessibility`.
        case electron
        /// VS Code or a fork: Electron that switches its editor into screen-reader mode when woken.
        case vscodeFamily
        /// AppKit, SwiftUI, Catalyst and the rest: the tree is always there.
        case other
    }

    static func kind(ofBundleAt url: URL?, fileManager: FileManager = .default) -> Kind {
        guard let url else { return .other }
        let frameworks = url.appendingPathComponent("Contents/Frameworks").path
        let names = (try? fileManager.contentsOfDirectory(atPath: frameworks)) ?? []
        if names.contains("Electron Framework.framework") {
            var isDirectory: ObjCBool = false
            let vs = url.appendingPathComponent("Contents/Resources/app/out/vs").path
            let isVSCode = fileManager.fileExists(atPath: vs, isDirectory: &isDirectory) && isDirectory.boolValue
            return isVSCode ? .vscodeFamily : .electron
        }
        let isChromium = names.contains { name in
            name.hasSuffix(" Framework.framework")
                && fileManager.fileExists(atPath: "\(frameworks)/\(name)/Resources/icudtl.dat")
        }
        if isChromium { return .chromiumBrowser }
        return .other
    }
}
