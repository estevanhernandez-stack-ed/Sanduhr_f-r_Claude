import AppKit
import Foundation
import Testing
@testable import Sanduhr

/// A resolver over a fixed table; nothing here asks Launch Services about a real app.
final class FakeResolver: AppResolving {
    var table: [String: URL] = [:]
    var apps: [InstalledApp] = []
    func url(forBundleID id: String) -> URL? { table[id] }
    func installedApps() -> [InstalledApp] { apps }
}

/// A workspace that records instead of opening anything.
final class FakeWorkspace: Workspacing {
    var appCalls: [(url: URL, configuration: NSWorkspace.OpenConfiguration)] = []
    var linkCalls: [URL] = []
    var appError: Error?
    var linkResult = true
    func openApplication(at url: URL, configuration: NSWorkspace.OpenConfiguration, completion: @escaping (Error?) -> Void) {
        appCalls.append((url, configuration))
        completion(appError)
    }
    func open(_ url: URL) -> Bool { linkCalls.append(url); return linkResult }
}

@Suite("Launcher apps") struct LauncherAppsTests {
    struct Sandbox {
        let base: URL
        let roots: [URL]
        init() throws {
            base = FileManager.default.temporaryDirectory.appendingPathComponent("launcher-apps-\(UUID().uuidString)")
            roots = [base.appendingPathComponent("Applications"), base.appendingPathComponent("SystemApplications"), base.appendingPathComponent("home/Applications")]
            for r in roots { try FileManager.default.createDirectory(at: r, withIntermediateDirectories: true) }
            try FileManager.default.createDirectory(at: base.appendingPathComponent("outside"), withIntermediateDirectories: true)
        }
        func app(_ path: String) throws -> URL {
            let u = base.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
            return u
        }
        func remove() { try? FileManager.default.removeItem(at: base) }
    }

    @Test func rootsAreTheThree() {
        let paths = LauncherApps.roots.map(\.path)
        #expect(paths.count == 3)
        #expect(paths[0] == "/Applications")
        #expect(paths[1] == "/System/Applications")
        #expect(paths[2].hasSuffix("/Applications"))
        #expect(paths[2] != "/Applications")
    }

    @Test func resolvesOnlyInsideTheRoots() throws {
        let box = try Sandbox(); defer { box.remove() }
        let fake = FakeResolver()
        fake.table["com.test.inside"] = try box.app("Applications/Inside.app")
        fake.table["com.test.outside"] = try box.app("outside/Outside.app")
        fake.table["com.test.nested"] = try box.app("home/Applications/Chrome Apps/Nested.app")
        #expect(LauncherApps.resolve("com.test.inside", with: fake, roots: box.roots) != nil)
        #expect(LauncherApps.resolve("com.test.outside", with: fake, roots: box.roots) == nil)
        #expect(LauncherApps.resolve("com.test.nested", with: fake, roots: box.roots) != nil)
        #expect(LauncherApps.resolve("com.test.unknown", with: fake, roots: box.roots) == nil)
    }

    @Test func refusesNonAppsTraversalAndSymlinkEscapes() throws {
        let box = try Sandbox(); defer { box.remove() }
        let fake = FakeResolver()
        // a folder that is not an .app, and a plain file named .app
        fake.table["com.test.folder"] = try box.app("Applications/NotAnApp")
        let file = box.base.appendingPathComponent("Applications/File.app")
        try Data("x".utf8).write(to: file)
        fake.table["com.test.file"] = file
        // .. traversal out of the root
        _ = try box.app("outside/Out.app")
        fake.table["com.test.dots"] = box.base.appendingPathComponent("Applications/../outside/Out.app")
        // a symlink inside a root that points outside
        let link = box.base.appendingPathComponent("Applications/Sneaky.app")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: box.base.appendingPathComponent("outside/Out.app"))
        fake.table["com.test.link"] = link
        // a prefix lookalike of a root
        fake.table["com.test.lookalike"] = try box.app("ApplicationsEvil/X.app")
        for id in ["com.test.folder", "com.test.file", "com.test.dots", "com.test.link", "com.test.lookalike"] {
            #expect(LauncherApps.resolve(id, with: fake, roots: box.roots) == nil, "\(id)")
        }
    }

    @Test func badBundleIDNeverReachesTheResolver() throws {
        let box = try Sandbox(); defer { box.remove() }
        let fake = FakeResolver()
        fake.table["/Applications/X.app"] = try box.app("Applications/X.app")
        #expect(LauncherApps.resolve("/Applications/X.app", with: fake, roots: box.roots) == nil)
    }

    @Test func clickReResolves() throws {
        let box = try Sandbox(); defer { box.remove() }
        let fake = FakeResolver(); let ws = FakeWorkspace()
        fake.table["com.test.app"] = try box.app("Applications/App.app")
        let button = LauncherButton(kind: .app, macTarget: "com.test.app")
        #expect(LauncherApps.resolve("com.test.app", with: fake, roots: box.roots) != nil)   // at save
        fake.table["com.test.app"] = nil                                                      // deleted or moved
        let outcome = LauncherApps.open(button, resolver: fake, workspace: ws, roots: box.roots)
        #expect(outcome == .missing)
        #expect(ws.appCalls.isEmpty)
        #expect(ws.linkCalls.isEmpty)
    }

    @Test func appOpensWithoutArguments() throws {
        let box = try Sandbox(); defer { box.remove() }
        let fake = FakeResolver(); let ws = FakeWorkspace()
        let url = try box.app("Applications/App.app")
        fake.table["com.test.app"] = url
        let outcome = LauncherApps.open(LauncherButton(kind: .app, macTarget: "com.test.app"), resolver: fake, workspace: ws, roots: box.roots)
        #expect(outcome == .opened)
        #expect(ws.appCalls.count == 1)
        #expect(ws.appCalls[0].configuration.arguments.isEmpty)
        #expect(ws.appCalls[0].configuration.environment.isEmpty)
        #expect(ws.appCalls[0].url.lastPathComponent == "App.app")
    }

    @Test func windowsOnlyAppButtonIsMissing() throws {
        let fake = FakeResolver(); let ws = FakeWorkspace()
        let button = LauncherButton(kind: .app, target: "Microsoft.WindowsTerminal_8wekyb3d8bbwe!App")
        #expect(LauncherApps.open(button, resolver: fake, workspace: ws) == .missing)
        #expect(ws.appCalls.isEmpty)
    }

    @Test func launchFailureIsReported() throws {
        struct Boom: LocalizedError { var errorDescription: String? { "boom" } }
        let box = try Sandbox(); defer { box.remove() }
        let fake = FakeResolver(); let ws = FakeWorkspace()
        fake.table["com.test.app"] = try box.app("Applications/App.app")
        ws.appError = Boom()
        let outcome = LauncherApps.open(LauncherButton(kind: .app, macTarget: "com.test.app"), resolver: fake, workspace: ws, roots: box.roots)
        #expect(outcome == .failed("boom"))
    }

    @Test func linkOpensThroughWorkspace() {
        let fake = FakeResolver(); let ws = FakeWorkspace()
        let outcome = LauncherApps.open(LauncherButton(kind: .link, target: "https://example.test/a?b=1"), resolver: fake, workspace: ws)
        #expect(outcome == .opened)
        #expect(ws.linkCalls == [URL(string: "https://example.test/a?b=1")!])
        #expect(ws.appCalls.isEmpty)
    }

    @Test func badLinksOpenNothing() {
        let fake = FakeResolver(); let ws = FakeWorkspace()
        for bad in ["http://x.test", "file:///etc/passwd", "javascript:alert(1)", "https://", ""] {
            let outcome = LauncherApps.open(LauncherButton(kind: .link, target: bad), resolver: fake, workspace: ws)
            if case .failed = outcome {} else { Issue.record("\(bad) gave \(outcome)") }
        }
        #expect(ws.linkCalls.isEmpty)
    }

    @Test func failedLinkOpenIsFailed() {
        let fake = FakeResolver(); let ws = FakeWorkspace()
        ws.linkResult = false
        let outcome = LauncherApps.open(LauncherButton(kind: .link, target: "https://example.test"), resolver: fake, workspace: ws)
        if case .failed = outcome {} else { Issue.record("expected failed, got \(outcome)") }
    }

    @Test func iconReturnsAnImageOfTheSize() throws {
        let img = LauncherApps.icon(for: URL(fileURLWithPath: "/System/Applications"), pixels: 64)
        #expect(img.size.width == 64)
    }
}
