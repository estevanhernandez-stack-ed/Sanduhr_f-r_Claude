import Foundation
import Testing
@testable import Sanduhr

/// Saved designs (Windows' DeskDesignLibrary and DesignStore, ported): the file shape, the ten-slot rule, the Apply hook
/// and Switch to. Scratch folders and an isolated defaults suite only.
@MainActor
@Suite("Saved designs")
struct DeskDesignLibraryTests {
    nonisolated static let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    static func look(_ ink: String = "ffffff", layout: String = "clock:bl", font: String? = nil) -> DeskDesignLook {
        DeskDesignLook(arrangement: DeskArrangement(layout), font: font, ink: ink, plate: true, shadow: true)
    }

    static func design(_ id: String, at offset: TimeInterval, pinned: Bool = false, ink: String = "ffffff") -> SavedDesign {
        SavedDesign(id: id, name: id, pinned: pinned, appliedAt: t0.addingTimeInterval(offset), design: look(ink))
    }

    final class Bed {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("sanduhr-saved-" + UUID().uuidString.prefix(8), isDirectory: true)
        let suite = "sanduhr.tests.saved." + UUID().uuidString.prefix(8)
        let defaults: UserDefaults
        var clock = DeskDesignLibraryTests.t0
        var logs: [String] = []
        lazy var store = SavedDesignStore(dir: root.appendingPathComponent("designs", isDirectory: true), defaults: defaults,
                                          now: { [unowned self] in clock }, log: { [unowned self] in logs.append($0) })
        init() {
            defaults = UserDefaults(suiteName: suite)!
            defaults.set("clock:bl claude:bl", forKey: "layout")
        }
        deinit {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        func files() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: store.dir.path)) ?? []).sorted() }
    }

    // MARK: Codable and the file

    @Test func theLookRoundTripsThroughCodable() throws {
        var l = Self.look("ff7e5f,ffd08a", layout: "clock:tr:1.4:-8 claude:bl:1:0:ring", font: "Menlo")
        l.weatherNickname = "Home"; l.glow = true; l.shadow = false; l.glowStrength = 0.6; l.messageColor = "1f4f86"
        let back = try JSONDecoder().decode(DeskDesignLook.self, from: JSONEncoder().encode(l))
        #expect(back == l)
        let o = l.jsonObject()
        #expect(o["layout"] as? String == l.arrangement.string)
        #expect(DeskDesignLook(jsonObject: o) == l)
    }

    @Test func theFileCarriesWindowsKeys() throws {
        let d = Self.design("abc123", at: 0)
        let o = try #require(try JSONSerialization.jsonObject(with: d.json()) as? [String: Any])
        #expect(Set(o.keys) == ["schema_version", "id", "name", "pinned", "applied_at", "design"])
        #expect(o["schema_version"] as? Int == 1)
        #expect((o["applied_at"] as? String)?.range(of: #"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$"#, options: .regularExpression) != nil)
        #expect(SavedDesign.parse(d.json()) == d)
        #expect(Set(d.summary.keys) == ["id", "name", "pinned", "applied_at"])
    }

    @Test func idsAreFileSafeKeys() {
        #expect(SavedDesign.isValidId(SavedDesign.newId()))
        #expect(SavedDesign.newId().count == 32)
        for bad in ["", "../x", "A1", "-a", "a/b", "a.b", String(repeating: "a", count: 41)] { #expect(!SavedDesign.isValidId(bad), "\(bad)") }
        #expect(SavedDesign.isValidId("a-b-1"))
    }

    // MARK: The rules

    @Test func prunesTheOldestUnpinnedAtEleven() {
        let all = (0..<11).map { Self.design("d\($0)", at: Double($0)) }
        let r = DeskDesignLibrary.prune(all)
        #expect(r.removed.map(\.id) == ["d0"])
        #expect(r.kept.count == 10 && r.kept.first?.id == "d10")
    }

    @Test func aPinnedDesignSurvivesAndAllPinnedMayExceedTen() {
        var all = (0..<11).map { Self.design("d\($0)", at: Double($0)) }
        all[0].pinned = true
        #expect(DeskDesignLibrary.prune(all).removed.map(\.id) == ["d1"])
        let pins = (0..<12).map { Self.design("p\($0)", at: Double($0), pinned: true) }
        let r = DeskDesignLibrary.prune(pins)
        #expect(r.removed.isEmpty && r.kept.count == 12)
    }

    @Test func theDesignJustAddedIsNeverDropped() {
        // Ten pinned and one older unpinned arrival: the arrival stays even though it is the oldest unpinned.
        let pins = (1...10).map { Self.design("p\($0)", at: Double($0 + 100), pinned: true) }
        let added = Self.design("new", at: 0)
        let r = DeskDesignLibrary.add(pins, added)
        #expect(r.removed.isEmpty && r.kept.contains { $0.id == "new" })
    }

    @Test func theSameLookIsFoundIgnoringTheName() {
        var a = Self.design("a", at: 0, ink: "ff0000")
        a.name = "Red"
        let probe = Self.look("FF0000")
        #expect(DeskDesignLibrary.findSame([a], probe)?.id == "a")
        #expect(DeskDesignLibrary.findSame([a], Self.look("00ff00")) == nil)
        // The default font spelled out is the same look as none.
        var spelled = probe; spelled.font = DeskFont.defaultFamily
        #expect(DeskDesignLibrary.findSame([a], spelled)?.id == "a")
        // A glow strength kept while the glow is off is not a difference.
        var s = probe; s.glowStrength = 0.3
        #expect(DeskDesignLibrary.findSame([a], s)?.id == "a")
    }

    @Test func namesAreCleaned() {
        #expect(DeskDesignLibrary.normalizeName("  Dusk\u{0007}\n ") == "Dusk")
        #expect(DeskDesignLibrary.normalizeName(" \u{0001} ") == nil)
        #expect(DeskDesignLibrary.normalizeName(nil) == nil)
        #expect(DeskDesignLibrary.normalizeName(String(repeating: "x", count: 60))?.count == 40)
        #expect(DeskDesignLibrary.beforeName("Dusk") == "Before Dusk")
        #expect(DeskDesignLibrary.beforeName(nil) == "Before a change")
        #expect(DeskDesignLibrary.beforeName(" ") == "Before a change")
        #expect(DeskDesignLibrary.beforeName(String(repeating: "y", count: 80)).count == 40)
    }

    // MARK: The store

    @Test func theStoreSkipsFilesThatAreNotDesigns() throws {
        let b = Bed()
        try b.store.add(Self.design("good", at: 5))
        let dir = b.store.dir
        try Data("{not json".utf8).write(to: dir.appendingPathComponent("corrupt.json"))
        try Data(#"{"schema_version":2,"id":"v2"}"#.utf8).write(to: dir.appendingPathComponent("v2.json"))
        try Data("x".utf8).write(to: dir.appendingPathComponent("notes.txt"))
        try Self.design("mismatch", at: 1).json().write(to: dir.appendingPathComponent("other.json"))
        #expect(b.store.list().map(\.id) == ["good"])
    }

    @Test func listIsNewestFirstAndAddPrunesFiles() throws {
        let b = Bed()
        for i in 0..<11 { try b.store.add(Self.design("d\(i)", at: Double(i))) }
        #expect(b.store.list().count == 10)
        #expect(b.store.list().first?.id == "d10")
        #expect(!b.files().contains("d0.json"))
    }

    @Test func renamePinDeleteSayWhatTheyDid() throws {
        let b = Bed()
        try b.store.add(Self.design("a", at: 0))
        #expect(b.store.rename("a", "  Dusk  ") == SavedDesignResult(ok: true, message: "Renamed to Dusk."))
        #expect(b.store.load("a")?.name == "Dusk")
        #expect(b.store.rename("a", "\u{0001}") == SavedDesignResult(ok: false, message: "A design needs a name."))
        #expect(b.store.setPinned("a", true).message == "Dusk is pinned. It is never dropped.")
        #expect(b.store.load("a")?.pinned == true)
        #expect(b.store.setPinned("a", false).message == "Dusk is not pinned.")
        #expect(b.store.delete("a").message == "Deleted Dusk.")
        #expect(b.store.delete("a") == SavedDesignResult(ok: false, message: "That design is gone."))
        #expect(b.store.switchTo("a").message == "That design is gone.")
        #expect(b.store.list().isEmpty)
    }

    // MARK: The Apply path and Switch to

    static let dusk = ##"{"name":"Dusk","plate":true,"shadow":false,"ink":["#ff7e5f","#ffd08a"],"font":"Menlo","layout":{"clock":{"anchor":"tr","size":1.4}}}"##

    @Test func anAgentApplyLeavesTheDeskBeforeAndTheAppliedDesign() throws {
        let w = DeskDesignReviewTests.World()
        w.send("u1", Self.dusk)
        w.handoff.apply()
        let saved = w.handoff.designs.list()
        #expect(saved.map(\.name) == ["Dusk", "Before Dusk"])
        #expect(saved[0].design == DeskDesignLook.read(w.defaults))
        #expect(saved[1].design.arrangement.string == "message:tl clock:bl claude:bl meetings:bl")
        #expect(saved[0].appliedAt > saved[1].appliedAt)
        // Put my Desk back is untouched.
        #expect(DeskDesignApply.Undo.read(w.defaults)?.name == "Dusk")
    }

    @Test func applyingTheSameDesignTwiceKeepsOneCopy() throws {
        let w = DeskDesignReviewTests.World()
        w.send("u1", Self.dusk); w.handoff.apply()
        w.send("u2", Self.dusk); w.handoff.apply()
        #expect(w.handoff.designs.list().count == 2)
    }

    @Test func anUnnamedDesignIsClaudesDesign() throws {
        let w = DeskDesignReviewTests.World()
        w.send("u1", #"{"font":"Menlo"}"#)
        w.handoff.apply()
        #expect(w.handoff.designs.list().map(\.name) == ["Claude's design", "Before a change"])
    }

    @Test func aLookApplySavesNothingAndTheNextAgentApplySavesNoBefore() throws {
        let w = DeskDesignReviewTests.World()
        let rig = DeskLookApplierTests.Rig(w.defaults)
        let look = try #require(DeskReadyLooks.all.first)
        _ = rig.apply(look.id)
        #expect(w.handoff.designs.list().isEmpty)
        // The Desk now is an untouched look: it takes no slot as the Desk an agent design replaces.
        w.send("u1", #"{"font":"Menlo"}"#)
        w.handoff.apply()
        #expect(w.handoff.designs.list().map(\.name) == ["Claude's design"])
    }

    @Test func aFailedSaveNeverStopsTheApply() throws {
        let w = DeskDesignReviewTests.World()
        // The designs path is a file, so nothing can be written under it.
        try FileManager.default.createDirectory(at: w.handoff.paths.support, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: w.handoff.designs.dir)
        w.send("u1", Self.dusk)
        w.handoff.apply()
        #expect(try w.status() == "applied")
        #expect(w.defaults.string(forKey: "font") == "Menlo")
        #expect(DeskDesignApply.Undo.read(w.defaults)?.name == "Dusk")
    }

    @Test func switchToRecordsTheUndoSnapshotSavesTheDeskFirstAndApplies() throws {
        let b = Bed()
        let target = SavedDesign(id: "dusk", name: "Dusk", pinned: false, appliedAt: Self.t0.addingTimeInterval(-500),
                                 design: Self.look("ff7e5f,ffd08a", layout: "clock:tr:1.4", font: "Menlo"))
        try b.store.add(target)
        b.clock = Self.t0.addingTimeInterval(60)

        let r = b.store.switchTo("dusk")
        #expect(r == SavedDesignResult(ok: true, message: "Switched to Dusk."))
        let now = DeskDesignLook.read(b.defaults)
        #expect(now.ink == "ff7e5f,ffd08a" && now.font == "Menlo" && now.arrangement.string == "clock:tr:1.4")
        // The undo snapshot, as an agent Apply records it.
        let undo = try #require(DeskDesignApply.Undo.read(b.defaults))
        #expect(undo.name == "Dusk")
        undo.putBack(in: b.defaults)
        #expect(DeskDesignLook.read(b.defaults).arrangement.string == "clock:bl claude:bl")
        // The Desk it replaced was saved first, and Dusk is now the newest.
        let names = b.store.list().map(\.name)
        #expect(names == ["Dusk", "Before Dusk"])
    }

    @Test func switchingToTheDeskYouHaveChangesNothing() throws {
        let b = Bed()
        try b.store.add(SavedDesign(id: "now", name: "Now", pinned: false, appliedAt: Self.t0,
                                    design: DeskDesignLook.read(b.defaults)))
        let r = b.store.switchTo("now")
        #expect(r == SavedDesignResult(ok: true, message: "Now is your Desk already."))
        #expect(DeskDesignApply.Undo.read(b.defaults) == nil)
        #expect(b.store.list().count == 1)
    }

    @Test func switchBackToTheBeforeDesignAfterAnApply() throws {
        let w = DeskDesignReviewTests.World()
        w.send("u1", Self.dusk)
        w.handoff.apply()
        let before = try #require(w.handoff.designs.list().last)
        #expect(w.handoff.designs.switchTo(before.id).ok)
        #expect(DeskDesignLook.read(w.defaults).arrangement.string == "message:tl clock:bl claude:bl meetings:bl")
        // A second switch to the design just left finds it already saved (no third copy).
        #expect(w.handoff.designs.list().count == 2)
    }

    // MARK: Save this Desk (by hand)

    @Test func saveCurrentAddsOneDesignNamedAsTyped() {
        let bed = Bed()
        let r = bed.store.save(current: nil, name: "  My\u{7}Desk  ")
        #expect(r == SavedDesignResult(ok: true, message: "Saved MyDesk."))
        let all = bed.store.list()
        #expect(all.count == 1 && all[0].name == "MyDesk" && all[0].pinned == false)
        #expect(all[0].appliedAt == Date(timeIntervalSince1970: Self.t0.timeIntervalSince1970.rounded(.down)))
        #expect(all[0].design == DeskDesignLook.read(bed.defaults))
    }

    @Test func saveCurrentCutsTheNameToForty() {
        let bed = Bed()
        _ = bed.store.save(current: nil, name: String(repeating: "x", count: 60))
        #expect(bed.store.list()[0].name.count == 40)
    }

    @Test func saveCurrentRefusesAnEmptyName() {
        let bed = Bed()
        #expect(bed.store.save(current: nil, name: "  \n ") == SavedDesignResult(ok: false, message: "A design needs a name."))
        #expect(bed.store.save(current: nil, name: nil) == SavedDesignResult(ok: false, message: "A design needs a name."))
        #expect(bed.store.list().isEmpty)
    }

    @Test func saveCurrentRefusesADeskAlreadySaved() throws {
        let bed = Bed()
        try bed.store.save(SavedDesign(id: "have", name: "Have", pinned: false, appliedAt: Self.t0, design: DeskDesignLook.read(bed.defaults)))
        let r = bed.store.save(current: nil, name: "Other")
        #expect(r == SavedDesignResult(ok: false, message: "This Desk is already saved as Have."))
        #expect(bed.store.list().map(\.name) == ["Have"])
    }

    @Test func saveCurrentAtTheCapKeepsTheNewOne() throws {
        let bed = Bed()
        for i in 0..<DeskDesignLibrary.keep { try bed.store.save(Self.design("d\(i)", at: TimeInterval(i - 1000), ink: String(format: "%06x", i + 1))) }
        bed.clock = Self.t0.addingTimeInterval(5)
        #expect(bed.store.save(current: nil, name: "Fresh").ok)
        let all = bed.store.list()
        #expect(all.count == DeskDesignLibrary.keep && all[0].name == "Fresh")
        #expect(!all.contains { $0.id == "d0" })
    }

}
