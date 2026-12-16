import AppKit
import Foundation

/// Launch Services for the Desk Launcher (spec §4). An app button stores a bundle identifier, never a path. The id
/// resolves to an `.app` under `/Applications`, `/System/Applications` or `~/Applications`, at save, at preview and
/// again at every click, and it opens with `NSWorkspace.openApplication(at:configuration:)` with no arguments.
/// Nothing here takes a path from a design or a setting.

struct InstalledApp: Equatable {
    var bundleID: String
    var name: String
    var url: URL
}

protocol AppResolving {
    func url(forBundleID: String) -> URL?
    func installedApps() -> [InstalledApp]
}

protocol Workspacing {
    func openApplication(at url: URL, configuration: NSWorkspace.OpenConfiguration, completion: @escaping (Error?) -> Void)
    func open(_ url: URL) -> Bool
}

enum LaunchOutcome: Equatable {
    case opened
    /// The app is not installed here (or not where Launch Services may open it from), or the button has no Mac app.
    case missing
    case failed(String)
}

enum LauncherApps {
    /// Where an app may live: `/Applications`, `/System/Applications` and `~/Applications` (subfolders allowed).
    static var roots: [URL] {
        [URL(fileURLWithPath: "/Applications", isDirectory: true),
         URL(fileURLWithPath: "/System/Applications", isDirectory: true),
         FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)]
    }

    /// The `.app` for a bundle id, or nil. Nil when the id is not the bundle id shape, Launch Services has no app for
    /// it, the path (symlinks resolved) is not a directory ending in `.app`, or it is not inside one of the roots.
    static func resolve(_ bundleID: String, with resolver: AppResolving, roots: [URL] = LauncherApps.roots) -> URL? {
        guard LauncherTarget.validateBundleID(bundleID) == nil, let found = resolver.url(forBundleID: bundleID) else { return nil }
        return checked(found, roots: roots)
    }

    /// The URL to open, after standardising and resolving symlinks, or nil when it fails the checks above.
    static func checked(_ url: URL, roots: [URL]) -> URL? {
        let real = url.standardizedFileURL.resolvingSymlinksInPath().standardizedFileURL
        guard real.isFileURL, real.pathExtension == "app" else { return nil }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: real.path, isDirectory: &isDir), isDir.boolValue else { return nil }
        let path = real.path
        for root in roots {
            let r = root.standardizedFileURL.resolvingSymlinksInPath().standardizedFileURL.path
            let prefix = r.hasSuffix("/") ? r : r + "/"
            if path.hasPrefix(prefix), path.count > prefix.count { return real }
        }
        return nil
    }

    /// Opens a button's target. An app re-resolves first; a missing one opens nothing. `completion` reports a launch
    /// that fails after it was handed to the system.
    @discardableResult
    static func open(_ button: LauncherButton, resolver: AppResolving, workspace: Workspacing,
                     roots: [URL] = LauncherApps.roots, completion: ((LaunchOutcome) -> Void)? = nil) -> LaunchOutcome {
        switch button.kind {
        case .link:
            if let why = LauncherTarget.validateLink(button.target) { return .failed(why) }
            guard let target = button.target, let url = URL(string: target) else { return .failed("That link is not valid.") }
            return workspace.open(url) ? .opened : .failed("The link could not be opened.")
        case .app:
            guard let id = button.macTarget, let url = resolve(id, with: resolver, roots: roots) else { return .missing }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.arguments = []
            configuration.activates = true
            var early: Error?
            var returned = false
            workspace.openApplication(at: url, configuration: configuration) { error in
                if !returned { early = error } else if let error { completion?(.failed(error.localizedDescription)) }
            }
            returned = true
            if let early { return .failed(early.localizedDescription) }
            return .opened
        }
    }

    /// The app's icon at a pixel size, for a button with no picked image.
    static func icon(for url: URL, pixels: Int) -> NSImage {
        let image = NSWorkspace.shared.icon(forFile: url.path)
        image.size = NSSize(width: pixels, height: pixels)
        return image
    }
}

/// The live resolver: Launch Services for ids, a bounded walk of the three roots for the picker.
struct LaunchServicesResolver: AppResolving {
    var roots: [URL] = LauncherApps.roots

    func url(forBundleID id: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
    }

    func installedApps() -> [InstalledApp] {
        var seen = Set<String>()
        var apps: [InstalledApp] = []
        let fm = FileManager.default
        for root in roots {
            guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: nil,
                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let url as URL in walker {
                if walker.level > 3 { walker.skipDescendants(); continue }
                guard url.pathExtension == "app", let real = LauncherApps.checked(url, roots: roots),
                      let bundle = Bundle(url: real), let id = bundle.bundleIdentifier,
                      LauncherTarget.validateBundleID(id) == nil, seen.insert(id).inserted else { continue }
                let info = bundle.infoDictionary ?? [:]
                let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String)
                    ?? url.deletingPathExtension().lastPathComponent
                apps.append(InstalledApp(bundleID: id, name: name, url: real))
            }
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

struct LiveWorkspace: Workspacing {
    func openApplication(at url: URL, configuration: NSWorkspace.OpenConfiguration, completion: @escaping (Error?) -> Void) {
        // network: local (opens an installed app Launch Services resolved; no arguments)
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in completion(error) }
    }
    func open(_ url: URL) -> Bool {
        // network: your-browser (a button's https link, validated, and nothing else)
        NSWorkspace.shared.open(url)
    }
}
