import Foundation
import Testing
@testable import Sanduhr

/// Settings, Launcher (spec §8, part 1): the model behind the page. Nothing here opens an app or reads Launch
/// Services; the resolver is a fake and the images live in a temp folder.
@Suite("Launcher settings") struct LauncherSettingsTests {
    struct Bed {
        let defaults = MemoryDefaults()
        let store: LauncherStore
        let resolver = FakeResolver()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("launcher-settings-\(UUID().uuidString)")
        let apps: URL
        var designImages: Set<String> = []
        init() {
            store = LauncherStore(defaults: defaults)
            apps = dir.appendingPathComponent("Applications")
            try? FileManager.default.createDirectory(at: apps, withIntermediateDirectories: true)
        }
        func installed(_ id: String, _ name: String) throws -> InstalledApp {
            let url = apps.appendingPathComponent("\(name).app")
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            resolver.table[id] = url
            return InstalledApp(bundleID: id, name: name, url: url)
        }
        func model(designImages: @escaping () -> Set<String> = { [] }) -> LauncherSettingsModel {
            LauncherSettingsModel(store: store, defaults: defaults, images: LauncherImages(dir: dir.appendingPathComponent("launcher")),
                                  resolver: resolver, roots: [apps], designImages: designImages)
        }
        func remove() { try? FileManager.default.removeItem(at: dir) }
    }

    @Test func addingPastEightIsRefused() throws {
        let bed = Bed(); defer { bed.remove() }
        let m = bed.model()
        for n in 0..<8 { #expect(m.add(link: "https://example.test/\(n)", label: nil)) }
        #expect(m.add(link: "https://example.test/nine", label: nil) == false)
        #expect(m.buttons.count == 8)
        #expect(m.status == "A launcher holds eight buttons.")
        #expect(m.canAdd == false)
    }

    @Test func addAppSavesOnlyResolvableApps() throws {
        let bed = Bed(); defer { bed.remove() }
        let m = bed.model()
        let ghost = InstalledApp(bundleID: "com.test.ghost", name: "Ghost", url: bed.apps.appendingPathComponent("Ghost.app"))
        #expect(m.add(app: ghost) == false)
        #expect(m.buttons.isEmpty)
        #expect(m.status == "That app isn't installed on this Mac.")
        let real = try bed.installed("com.test.real", "Real")
        #expect(m.add(app: real))
        #expect(m.buttons.map(\.macTarget) == ["com.test.real"])
        #expect(m.buttons[0].kind == .app)
        #expect(bed.store.model.buttons.count == 1)
    }

    @Test func addLinkRefusesHttp() {
        let bed = Bed(); defer { bed.remove() }
        let m = bed.model()
        #expect(m.add(link: "http://example.test", label: nil) == false)
        #expect(m.status == LauncherTarget.validateLink("http://example.test"))
        #expect(m.add(link: "https://example.test/a", label: "  Notes  "))
        #expect(m.buttons[0].label == "Notes")
        #expect(m.buttons[0].target == "https://example.test/a")
    }

    @Test func firstButtonPlacesThePieceAndSaysWhere() {
        let bed = Bed(); defer { bed.remove() }
        bed.defaults.set("message:tl clock:tr", forKey: "layout")
        let m = bed.model()
        #expect(m.add(link: "https://example.test/a", label: nil))
        #expect(m.status == "Placed at bottom left. Move it under Where each piece sits.")
        #expect(DeskArrangement(bed.defaults.object(forKey: "layout") as? String ?? "").placement("launcher") != nil)
        // the second button leaves the place and the status alone
        #expect(m.add(link: "https://example.test/b", label: nil))
        #expect(m.status == nil)
    }

    @Test func moveUpDownReorders() {
        let bed = Bed(); defer { bed.remove() }
        let m = bed.model()
        for n in 0..<3 { _ = m.add(link: "https://example.test/\(n)", label: nil) }
        m.move(2, by: -1)
        #expect(m.buttons.map(\.target) == ["https://example.test/0", "https://example.test/2", "https://example.test/1"])
        m.move(0, by: 1)
        #expect(m.buttons.map(\.target) == ["https://example.test/2", "https://example.test/0", "https://example.test/1"])
        m.move(0, by: -1)
        #expect(m.buttons.map(\.target).first == "https://example.test/2")
        #expect(m.canMove(0, by: -1) == false && m.canMove(2, by: 1) == false && m.canMove(1, by: 1))
    }

    @Test func removingDeletesUnusedImages() throws {
        let bed = Bed(); defer { bed.remove() }
        let shared = "aaaaaaaaaaaaaaaa.png"
        let m = bed.model { [shared] }
        _ = m.add(link: "https://example.test/a", label: nil)
        _ = m.add(link: "https://example.test/b", label: nil)
        // a second, different image used only by button 1
        let other = LauncherImagesTests.makePNG(width: 24, height: 12)
        m.setImage(1, data: other)
        let own = try #require(m.buttons[1].image)
        let store = LauncherImages(dir: bed.dir.appendingPathComponent("launcher"))
        #expect(store.url(for: own) != nil)
        m.remove(1)
        #expect(store.url(for: own) == nil)
        // the one a saved design still names stays, and so does one another button uses
        _ = m.add(link: "https://example.test/c", label: nil)
        m.setImage(1, data: other)
        let again = try #require(m.buttons[1].image)
        _ = m.add(link: "https://example.test/d", label: nil)
        m.setImage(2, data: other)
        m.remove(2)
        #expect(store.url(for: again) != nil)
        let kept = bed.model { [again] }
        kept.remove(1)
        #expect(store.url(for: again) != nil)
        #expect(m.imagesStillUsed().contains(shared))
    }

    @Test func imageRefusalShowsItsReason() {
        let bed = Bed(); defer { bed.remove() }
        let m = bed.model()
        _ = m.add(link: "https://example.test/a", label: nil)
        m.setImage(0, data: Data())
        #expect(m.status == LauncherImageError.empty.reason)
        #expect(m.buttons[0].image == nil)
        m.setImage(0, data: LauncherImagesTests.makePNG(width: 16, height: 16))
        #expect(m.buttons[0].image != nil)
        m.useAppIcon(0)
        #expect(m.buttons[0].image == nil)
    }

    @Test func windowsOnlyButtonOffersChooseAMacApp() throws {
        let bed = Bed(); defer { bed.remove() }
        let windowsOnly = LauncherButton(kind: .app, target: "Microsoft.WindowsTerminal_8wekyb3d8bbwe!App")
        bed.store.save(LauncherModel(orientation: .row, buttons: [windowsOnly]))
        let m = bed.model()
        #expect(m.needsMacApp(0))
        let real = try bed.installed("com.test.real", "Real")
        m.chooseMacApp(at: 0, app: real)
        #expect(m.needsMacApp(0) == false)
        #expect(m.buttons[0].macTarget == "com.test.real")
        #expect(m.buttons[0].target == windowsOnly.target)
    }

    @Test func labelsGlowAndOrientationSave() {
        let bed = Bed(); defer { bed.remove() }
        let m = bed.model()
        _ = m.add(link: "https://example.test/a", label: nil)
        m.setLabel(0, String(repeating: "a", count: 30))
        #expect(m.buttons[0].label?.count == 24)
        m.setLabel(0, "")
        #expect(m.buttons[0].label == nil)
        #expect(m.setGlow(0, "#ABC") == nil)
        #expect(m.buttons[0].glow == "#aabbcc")
        #expect(m.setGlow(0, "red") != nil)
        #expect(m.buttons[0].glow == "#aabbcc")
        #expect(m.setGlow(0, "") == nil && m.buttons[0].glow == nil)
        m.setOrientation(.column)
        #expect(bed.store.model.orientation == .column)
    }

    @MainActor @Test func streamerMasksLinkRows() {
        let link = LauncherButton(kind: .link, target: "https://example.test/private/path?q=1")
        // The title is the site; the line under it is the link, path and query hidden while streaming.
        #expect(LauncherSettingsModel.rowTitle(link, appName: nil, streamer: false) == "example.test")
        #expect(LauncherSettingsModel.rowDetail(link, appName: nil, streamer: false) == "https://example.test/private/path?q=1")
        #expect(LauncherSettingsModel.rowDetail(link, appName: nil, streamer: true) == "https://example.test/…")
        #expect(LauncherSettingsModel.rowTitle(link, appName: nil, streamer: true) == StreamerMode.shared.mask.name(.host, "example.test"))
        let bare = LauncherButton(kind: .link, target: "https://example.test")
        #expect(LauncherSettingsModel.rowDetail(bare, appName: nil, streamer: true) == "https://example.test")
        var labelled = link
        labelled.label = "Notes"
        #expect(LauncherSettingsModel.rowTitle(labelled, appName: nil, streamer: true) == "Notes")
        let app = LauncherButton(kind: .app, macTarget: "com.test.one")
        #expect(LauncherSettingsModel.rowTitle(app, appName: "One", streamer: true) == "One")
        // The app's name shows once: as the title, or under a label.
        #expect(LauncherSettingsModel.rowDetail(app, appName: "One", streamer: false) == "App")
        var named = app
        named.label = "Write"
        #expect(LauncherSettingsModel.rowDetail(named, appName: "One", streamer: false) == "App, One")
        #expect(LauncherSettingsModel.rowDetail(app, appName: nil, streamer: false) == "App")
        #expect(LauncherSettingsModel.linkText(link, streamer: true) == "https://example.test/…")
    }

    @Test func searchFindsLauncher() {
        for word in ["launcher", "button", "shortcut", "app", "sprite"] {
            let hit = SettingsSearch.hits(word).first { $0.entry.anchor == SettingsAnchor.deskLauncher }
            #expect(hit?.entry.page == .launcher, "\(word)")
        }
        #expect(SettingsAnchor.exists("desk-launcher", on: .launcher))
    }

    @Test func pickerFiltersByName() {
        let apps = [InstalledApp(bundleID: "com.test.one", name: "Notes", url: URL(fileURLWithPath: "/Applications/Notes.app")),
                    InstalledApp(bundleID: "com.test.two", name: "Terminal", url: URL(fileURLWithPath: "/Applications/Terminal.app"))]
        #expect(LauncherAppPicker.filter(apps, query: "") .count == 2)
        #expect(LauncherAppPicker.filter(apps, query: " term ").map(\.name) == ["Terminal"])
        #expect(LauncherAppPicker.filter(apps, query: "zzz").isEmpty)
    }
}
