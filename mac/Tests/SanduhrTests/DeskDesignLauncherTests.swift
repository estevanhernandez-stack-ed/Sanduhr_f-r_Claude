import Foundation
import Testing
@testable import Sanduhr

/// Designs carry the launcher (plan Task 6): the format on `DeskDesign`, Apply, the review's "Not installed on this
/// Mac" lines, saved designs and their images, and `desk-state.json`'s `launcher` and `sprite_packs`.
@MainActor
@Suite("Desk design launcher")
struct DeskDesignLauncherTests {
    static let imgA = String(repeating: "a1", count: 16) + ".png"
    static let imgB = String(repeating: "b2", count: 16) + ".png"
    static let imgC = String(repeating: "c3", count: 16) + ".png"

    static func button(_ target: String = "https://example.com", image: String? = nil) -> LauncherButton {
        LauncherButton(kind: .link, target: target, image: image)
    }

    static func windowsOnlyDesign() -> PackValue {
        TJ.parse(#"{"launcher":{"buttons":[{"kind":"app","target":"Contoso.Notes_8wekyb3d8bbwe!App","label":"Notes"}]}}"#)
    }

    // MARK: the format

    @Test func theLauncherPieceIsPlaceableInADesign() {
        #expect(DeskDesign.pieces.contains("launcher"))
        #expect(DeskDesign.windowsOnlyPieces["launcher"] == nil)
        #expect(DeskDesign.windowsOnlyFields.map(\.field).contains("launcher") == false)
    }

    @Test func aDesignsImageMustBeANameGetDeskReturned() {
        let node = TJ.parse(#"{"launcher":{"buttons":[{"kind":"link","target":"https://example.com","image":"\#(Self.imgA)"}]}}"#)
        let known = DeskDesign.validate(node, context: DeskDesignContext(installedFonts: nil, launcherImages: [Self.imgA]))
        #expect(known.ok)
        let unknown = DeskDesign.validate(node, context: DeskDesignContext(installedFonts: nil, launcherImages: [Self.imgB]))
        #expect(unknown.reasons.map(\.message) == ["must be the stored image name from get_desk, or null; Claude cannot supply a new image"])
    }

    @Test func windowsOnlyAppButtonIsKeptAndDimmed() throws {
        let v = DeskDesign.validate(Self.windowsOnlyDesign())
        #expect(v.ok)
        let design = try #require(v.design)
        let launcher = try #require(design.launcher)
        #expect(launcher.buttons.count == 1 && launcher.buttons[0].macTarget == nil)

        let look = DeskDesignLook(arrangement: DeskArrangement("clock:bl"), font: nil, ink: "ffffff", plate: true, shadow: true)
        let next = DeskDesignApply.merged(look, design)
        #expect(next.launcher == launcher)
        // Dimmed: nothing to open here, so the piece's missing set holds it (a click opens Settings at it).
        #expect(LauncherClick.missing(launcher, resolver: FakeResolver()) == [0])
    }

    @Test func aDesignWithoutALauncherLeavesTheUsersAlone() {
        let mine = LauncherModel(orientation: .row, buttons: [Self.button()])
        var look = DeskDesignLook(arrangement: DeskArrangement("clock:bl"), font: nil, ink: "ffffff", plate: true, shadow: true)
        look.launcher = mine
        let design = DeskDesign.validate(TJ.parse(#"{"plate":false}"#)).design!
        #expect(DeskDesignApply.merged(look, design).launcher == mine)
    }

    @Test func applyWritesTheLauncherAndPutBackRestoresIt() throws {
        let suite = "sanduhr.tests.deskdesignlauncher." + UUID().uuidString.prefix(8)
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        d.set("clock:bl", forKey: "layout")
        let before = DeskDesignLook.read(d)
        #expect(before.launcher == nil || before.launcher?.isEmpty == true)
        let design = try #require(DeskDesign.validate(Self.windowsOnlyDesign()).design)
        let next = DeskDesignApply.merged(before, design)
        DeskDesignApply.recordBefore(next, over: before, name: "x", now: Date(), in: d)
        DeskDesignApply.write(next, over: before, to: d)
        #expect(LauncherStore(defaults: d).model.buttons.count == 1)
        try #require(DeskDesignApply.Undo.read(d)).putBack(in: d)
        #expect(LauncherStore(defaults: d).model.isEmpty)
    }

    // MARK: the review

    @Test func reviewSaysNotInstalled() throws {
        let w = DeskDesignReviewTests.World()
        let resolver = FakeResolver()
        w.handoff.launcherResolver = resolver
        w.send("l1", #"{"launcher":{"buttons":[{"kind":"app","mac_target":"com.example.gone"},{"kind":"app","target":"Contoso.Notes!App"},{"kind":"link","target":"https://example.com"}]}}"#)
        #expect(try w.status() == "previewing")
        let lines = try #require(TJ.get(try w.result(), ["result", "changes"])?.array).compactMap(\.string)
        let notes = lines.filter { $0.contains("Not installed on this Mac") }
        #expect(notes == ["Launcher, button 1: Not installed on this Mac", "Launcher, button 2: Not installed on this Mac"])
        #expect(try w.reason() == nil, "never a refusal")
    }

    // MARK: saved designs

    @Test func savedDesignKeepsLauncher() throws {
        var look = DeskDesignLauncherTests.look()
        look.launcher = LauncherModel(orientation: .column, buttons: [Self.button(image: Self.imgA)])
        let saved = SavedDesign(id: "abc", name: "x", pinned: false, appliedAt: Date(timeIntervalSince1970: 1_800_000_000), design: look)
        let back = try #require(SavedDesign.parse(saved.json()))
        #expect(back.design.launcher == look.launcher)
        // A file from before the launcher has none, and leaves the user's alone.
        let old = SavedDesign(id: "abc", name: "x", pinned: false, appliedAt: saved.appliedAt, design: Self.look())
        #expect(try #require(SavedDesign.parse(old.json())).design.launcher == nil)
    }

    static func look() -> DeskDesignLook {
        DeskDesignLook(arrangement: DeskArrangement("clock:bl"), font: nil, ink: "ffffff", plate: true, shadow: true)
    }

    static func saved(_ id: String, _ images: [String?]) -> SavedDesign {
        var l = look()
        l.launcher = LauncherModel(orientation: .row, buttons: images.map { button(image: $0) })
        return SavedDesign(id: id, name: id, pinned: false, appliedAt: Date(timeIntervalSince1970: 1_800_000_000), design: l)
    }

    @Test func imagesToDeleteKeepsShared() {
        let gone = [Self.saved("g1", [Self.imgA, Self.imgB]), Self.saved("g2", [Self.imgC, nil])]
        let remaining = [Self.saved("r1", [Self.imgA])]
        let current = LauncherModel(orientation: .row, buttons: [Self.button(image: Self.imgC)])
        #expect(DeskDesignLibrary.imagesToDelete(gone: gone, remaining: remaining, current: current) == [Self.imgB])
        #expect(DeskDesignLibrary.imagesToDelete(gone: gone, remaining: [], current: .empty) == [Self.imgA, Self.imgB, Self.imgC])
    }

    @Test func deletingADesignDeletesItsUnusedImageFiles() throws {
        let bed = DeskDesignLibraryTests.Bed()
        let folder = bed.root.appendingPathComponent("launcher", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for n in [Self.imgA, Self.imgB] { try Data([1]).write(to: folder.appendingPathComponent(n)) }
        try bed.store.add(Self.saved("keep", [Self.imgA]))
        try bed.store.add(Self.saved("drop", [Self.imgA, Self.imgB]))
        #expect(bed.store.delete("drop").ok)
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent(Self.imgA).path))
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent(Self.imgB).path))
    }

    @Test func imagesStillUsedCountsTheSavedDesigns() {
        let bed = DeskDesignLibraryTests.Bed()
        try? bed.store.add(Self.saved("s", [Self.imgA]))
        #expect(bed.store.launcherImagesInUse() == [Self.imgA])
    }

    // MARK: get_desk

    @Test func theStateCarriesTheLauncherAndSpritePacks() throws {
        let suite = "sanduhr.tests.deskdesignlauncher." + UUID().uuidString.prefix(8)
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        let model = LauncherModel(orientation: .column, buttons: [
            LauncherButton(kind: .app, macTarget: "com.example.pet", image: Self.imgA, label: "Pet", glow: "#9ad7ff", sprite: "hopper",
                           behavior: .alive, runsAway: true, catchLevel: 4),
            Self.button(),
        ])
        d.set(String(decoding: try JSONSerialization.data(withJSONObject: model.json(), options: [.sortedKeys]), as: UTF8.self),
              forKey: LauncherModel.key)
        let data = DeskStateExport.stateJson(defaults: d, installedFonts: [], writerVersion: "4.0.0",
                                             spritePacks: [("hopper", "Hopper")], fontAvailable: { _ in true })
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let launcher = try #require(root["launcher"] as? [String: Any])
        #expect(launcher["orientation"] as? String == "column")
        let buttons = try #require(launcher["buttons"] as? [[String: Any]])
        #expect(buttons.count == 2)
        let b = buttons[0]
        #expect(b["kind"] as? String == "app" && b["mac_target"] as? String == "com.example.pet" && b["image"] as? String == Self.imgA)
        #expect(b["label"] as? String == "Pet" && b["glow"] as? String == "#9ad7ff" && b["sprite"] as? String == "hopper")
        #expect(b["behavior"] as? String == "alive" && b["runs_away"] as? Bool == true && b["catch"] as? Int == 4)
        #expect(buttons[1]["behavior"] as? String == "still" && buttons[1]["catch"] as? Int == 3)
        #expect((root["sprite_packs"] as? [[String: String]]) == [["id": "hopper", "name": "Hopper"]])
        #expect((root["pieces"] as? [String])?.contains("launcher") == true)
    }
}
