import AppKit
import CoreGraphics
import Foundation
import Testing
@testable import Sanduhr

/// The Launcher piece on the Desk (spec §4): placement, click areas, art and the click itself. Nothing here opens
/// an app: every launch goes through the fakes of LauncherAppsTests.
@Suite("Launcher piece") struct LauncherPieceTests {
    let image = "0123456789abcdef.png"

    func appButton(_ id: String? = "com.test.one", target: String? = nil, image: String? = nil, label: String? = nil) -> LauncherButton {
        LauncherButton(kind: .app, target: target, macTarget: id, image: image, label: label)
    }

    func linkButton() -> LauncherButton { LauncherButton(kind: .link, target: "https://example.test/a") }

    /// Three buttons drawn side by side with a gap between them.
    func input(count: Int = 3, takesClicks: Bool = true) -> DeskElements.Input {
        var i = DeskElements.Input()
        i.placed = DeskLayout.placed("launcher:bl")
        i.launcherCount = count
        for n in 0..<count { i.launcherFrames[n] = CGRect(x: 100 + CGFloat(n) * 120, y: 800, width: 96, height: 96) }
        i.piecesTakeClicks = takesClicks
        return i
    }

    // MARK: placement

    @Test func pieceIsUnplacedByDefault() {
        #expect(DeskLayout.widgets.contains { $0.key == "launcher" && $0.name == "Launcher" })
        #expect(DeskArrangement.known.contains("launcher"))
        #expect(!DeskLayout.placed(DeskLayout.standard).contains("launcher"))
        #expect(DeskArrangement(DeskLayout.standard).placement("launcher") == nil)
        #expect(DeskElements.build(DeskElements.Input()).isEmpty)
    }

    @Test func firstAddPlacesAtFirstFreeCorner() {
        let free = LauncherStore(defaults: MemoryDefaults()).firstPlacement(in: DeskArrangement("message:tl clock:tr"))
        #expect(free.0 == .bl)
        #expect(free.1 == "Placed at bottom left. Move it under Where each piece sits.")
        let taken = LauncherStore(defaults: MemoryDefaults()).firstPlacement(in: DeskArrangement("claude:bl"))
        #expect(taken.0 == .br)
        #expect(taken.1 == "Placed at bottom right. Move it under Where each piece sits.")
        let more = LauncherStore(defaults: MemoryDefaults()).firstPlacement(in: DeskArrangement("claude:bl clock:br message:tl"))
        #expect(more.0 == .tr)
        let full = LauncherStore(defaults: MemoryDefaults()).firstPlacement(in: DeskArrangement("claude:bl clock:br message:tl telemetry:tr"))
        #expect(full.0 == .bl)
    }

    // MARK: click areas

    @Test func everyButtonIsAClickArea() {
        let out = DeskElements.build(input())
        let buttons = out.filter { $0.kind == .launcherButton }
        #expect(buttons.map(\.key) == ["0", "1", "2"])
        #expect(DeskElement.Kind.launcherButton.rawValue == "launcher_button")
        #expect(DeskHitTest.element(at: CGPoint(x: 140, y: 840), in: out)?.key == "0")
        #expect(DeskHitTest.element(at: CGPoint(x: 380, y: 840), in: out)?.key == "2")
        // The gap between buttons 0 and 1 (196 to 220) passes clicks to the desktop.
        #expect(DeskHitTest.element(at: CGPoint(x: 208, y: 840), in: out) == nil)
        #expect(DeskFrameCheck.problem(out, window: CGSize(width: 1512, height: 982)) == nil)
    }

    @Test func takesClicksWithTheSwitchOff() {
        let out = DeskElements.build(input(takesClicks: false))
        #expect(out.filter { $0.kind == .launcherButton }.count == 3)
        #expect(DeskHitTest.element(at: CGPoint(x: 140, y: 840), in: out)?.kind == .launcherButton)
        #expect(DeskClickLayer.elements(in: out).count == 3)
    }

    @Test func unplacedOrEmptyHasNoElements() {
        var i = input()
        i.placed = []
        #expect(DeskElements.build(i).isEmpty)
        #expect(DeskElements.build(input(count: 0)).isEmpty)
    }

    // MARK: art

    func sandbox() throws -> (base: URL, roots: [URL], images: LauncherImages) {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("launcher-piece-\(UUID().uuidString)")
        let root = base.appendingPathComponent("Applications")
        let dir = base.appendingPathComponent("launcher")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data([1, 2, 3]).write(to: dir.appendingPathComponent(image))
        return (base, [root], LauncherImages(dir: dir))
    }

    @Test func artPrecedence() throws {
        let box = try sandbox(); defer { try? FileManager.default.removeItem(at: box.base) }
        let app = box.roots[0].appendingPathComponent("One.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let resolver = FakeResolver()
        resolver.table["com.test.one"] = app
        func art(_ b: LauncherButton) -> LauncherArt { LauncherArt.art(for: b, images: box.images, resolver: resolver, roots: box.roots) }
        // A picked image beats the app's icon.
        #expect(art(appButton(image: image)) == .image(box.images.url(for: image)!))
        // An image name with no file falls back to the app's icon.
        #expect(art(appButton(image: "fedcba9876543210.png")) == .appIcon(app.standardizedFileURL.resolvingSymlinksInPath()))
        #expect(art(appButton()) == .appIcon(app.standardizedFileURL.resolvingSymlinksInPath()))
        // A link has no app icon: its glyph, unless an image was picked.
        #expect(art(linkButton()) == .linkGlyph)
        var picked = linkButton(); picked.image = image
        #expect(art(picked) == .image(box.images.url(for: image)!))
        // An app that is not installed here has nothing to draw but the generic glyph.
        #expect(art(appButton("com.test.gone")) == .appGlyph)
    }

    // MARK: the click

    @Test func missingButtonsAreTheAppsThatDoNotResolve() throws {
        let box = try sandbox(); defer { try? FileManager.default.removeItem(at: box.base) }
        let app = box.roots[0].appendingPathComponent("One.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let resolver = FakeResolver()
        resolver.table["com.test.one"] = app
        let model = LauncherModel(orientation: .row, buttons: [
            appButton(), linkButton(), appButton(nil, target: "Vendor.App!App"), appButton("com.test.gone")])
        #expect(LauncherClick.missing(model, resolver: resolver, roots: box.roots) == [2, 3])
    }

    @Test func missingTargetClickOpensSettings() {
        let resolver = FakeResolver()
        let workspace = FakeWorkspace()
        var opened: [Int] = []
        var toasts: [String] = []
        // A Windows design's app button: an AUMID and no Mac target.
        let model = LauncherModel(orientation: .row, buttons: [linkButton(), appButton(nil, target: "Vendor.App!App")])
        LauncherClick.perform(index: 1, model: model, resolver: resolver, workspace: workspace,
                              openSettings: { opened.append($0) }, toast: { toasts.append($0) })
        #expect(opened == [1])
        #expect(workspace.appCalls.isEmpty)
        #expect(workspace.linkCalls.isEmpty)
        #expect(toasts.isEmpty)
    }

    @Test func linkClickOpensItAndFailureToasts() {
        let resolver = FakeResolver()
        let workspace = FakeWorkspace()
        var opened: [Int] = [], toasts: [String] = []
        let model = LauncherModel(orientation: .row, buttons: [linkButton()])
        LauncherClick.perform(index: 0, model: model, resolver: resolver, workspace: workspace,
                              openSettings: { opened.append($0) }, toast: { toasts.append($0) })
        #expect(workspace.linkCalls.count == 1)
        #expect(opened.isEmpty && toasts.isEmpty)
        workspace.linkResult = false
        LauncherClick.perform(index: 0, model: model, resolver: resolver, workspace: workspace,
                              openSettings: { opened.append($0) }, toast: { toasts.append($0) })
        #expect(toasts.count == 1)
        #expect(toasts[0].contains("example.test"))
        #expect(opened.isEmpty)
    }

    @Test func clickOutOfRangeDoesNothing() {
        let workspace = FakeWorkspace()
        var opened: [Int] = []
        LauncherClick.perform(index: 5, model: LauncherModel(orientation: .row, buttons: [linkButton()]),
                              resolver: FakeResolver(), workspace: workspace, openSettings: { opened.append($0) }, toast: { _ in })
        #expect(opened.isEmpty && workspace.linkCalls.isEmpty)
    }

    // MARK: the menu

    @Test func twoFingerMenuHasLauncherSettings() {
        let element = DeskElement(kind: .launcherButton, key: "1", frame: CGRect(x: 0, y: 0, width: 96, height: 96))
        #expect(DeskHitTest.hasMenu(element))
        #expect(DeskHitTest.hasSharedMenu(element))
        #expect(DeskPieceClicks.menuItem(.launcherButton)?.title == "Launcher Settings…")
        #expect(DeskPieceClicks.menuItem(.launcherButton)?.section == .launcher)
        #expect(LauncherClick.index(of: element) == 1)
        #expect(SettingsSection.launcher.title == "Launcher")
    }

    // MARK: the store

    @Test func storeRoundTripsThroughTheDeskSuite() {
        let defaults = MemoryDefaults()
        let store = LauncherStore(defaults: defaults)
        #expect(store.model == .empty)
        let model = LauncherModel(orientation: .column, buttons: [linkButton(), appButton(label: "One")])
        store.save(model)
        #expect(store.model == model)
        #expect(LauncherStore(defaults: defaults).model == model)
        #expect(defaults.object(forKey: "deskLauncher") != nil)
    }
}
