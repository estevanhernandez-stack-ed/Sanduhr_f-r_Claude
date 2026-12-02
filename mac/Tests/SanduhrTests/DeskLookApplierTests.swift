import CoreGraphics
import Foundation
import Testing
@testable import Sanduhr

/// Applying a ready-made look in one click and the one way back (2.49, spec 5): the snapshot rule, the status lines,
/// the guards. A fake store (or an isolated suite for the agent design's review), made-up displays, a dark wallpaper.
@MainActor
@Suite("Desk look applier")
struct DeskLookApplierTests {
    static let mainID = DeskLookFitTests.mainID
    static let sideID = DeskLookFitTests.sideID
    static let now = Date(timeIntervalSince1970: 1_795_000_000)

    /// Every Desk key a look or Put my Desk back may write.
    static let deskKeys = [DeskArrangeMode.layoutKey, DeskFont.key, DeskLook.inkKey, DeskPlate.key, DeskLook.shadowKey,
                           DeskLook.glowKey, DeskLook.glowStrengthKey, DeskLook.messageColorKey, DeskWeatherSettings.key]

    /// A Desk someone made their own: a piece on a second display, two sources, a warm ink, the shadow off, a glow
    /// strength kept while the glow is off, a weather nickname. The font, plate, glow and message color were never set.
    static func startLayout() -> String {
        var a = DeskArrangement("message:tl clock:bl claude:bl meters:tr meetings:bl")
        a.setSource("claude", .codex)
        a.setSource("meters", .claude)
        a.setDisplay("meters", .id(sideID))
        return a.string
    }

    static func startStore() -> MemoryDefaults {
        let d = MemoryDefaults()
        d.set(startLayout(), forKey: DeskArrangeMode.layoutKey)
        d.set("ffd08a", forKey: DeskLook.inkKey)
        d.set(false, forKey: DeskLook.shadowKey)
        d.set(0.8, forKey: DeskLook.glowStrengthKey)
        d.set(["nickname": "Home base"], forKey: DeskWeatherSettings.key)
        d.set(112.0, forKey: "timeSize")
        return d
    }

    /// The applier over a store, with switches a test can read.
    @MainActor
    final class Rig {
        let defaults: DefaultsStore
        var deskOn = true
        var busy = false
        var resetting = false
        var dismissed = 0
        var switchCalls = 0
        var screens = DeskLookFitTests.twoScreens
        var dismiss: () -> Void = {}
        lazy var applier = DeskLookApplier(
            defaults: defaults, screens: { [unowned self] in screens }, reading: { [unowned self] in dark() },
            installed: { _ in true }, deskBusy: { [unowned self] in busy }, resetting: { [unowned self] in resetting },
            dismissPendingDesign: { [unowned self] in dismissed += 1; dismiss() },
            switchDeskOn: { [unowned self] in
                switchCalls += 1
                defer { deskOn = true }
                return !deskOn
            })

        init(_ defaults: DefaultsStore) { self.defaults = defaults }

        /// A dark wallpaper on every display: each look as designed.
        func dark() -> DeskWallpaperReading {
            let cells = Dictionary(uniqueKeysWithValues: DeskAnchor.allCases.map { ($0, 0.02) })
            return DeskWallpaperReading(luminance: Dictionary(uniqueKeysWithValues: screens.map { ($0.id ?? "main", cells) }))
        }

        func apply(_ id: String) -> String? { applier.apply(id: id, now: DeskLookApplierTests.now) }

        /// Every Desk key's stored value (absent keys absent), for comparing two moments.
        func saved() -> NSDictionary {
            var out: [String: Any] = [:]
            for k in DeskLookApplierTests.deskKeys { if let v = defaults.object(forKey: k) { out[k] = v } }
            return NSDictionary(dictionary: out)
        }

        var undo: DeskDesignApply.Undo? { DeskDesignApply.Undo.read(defaults) }

        /// The snapshot's raw `keys` object.
        func snapshotKeys() throws -> [String: Any] {
            let text = try #require(defaults.object(forKey: DeskDesignApply.beforeKey) as? String)
            let obj = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
            return try #require(obj["keys"] as? [String: Any])
        }
    }

    // MARK: - Flipping and Put my Desk back

    @Test func flipThreeThenPutBack() throws {
        let store = Self.startStore()
        let r = Rig(store)
        let start = r.saved()
        #expect(r.apply("fold") == "Fold is on your Desk.")
        #expect(r.apply("marquee") == "Marquee is on your Desk.")
        #expect(store.object(forKey: DeskLook.glowKey) as? Bool == true)
        #expect(r.apply("editorial") == "Editorial is on your Desk.")
        #expect(r.applier.currentLookID() == "editorial")
        try #require(r.undo).putBack(in: store)
        // Every saved Desk key is the start's again, absent ones absent.
        for k in Self.deskKeys {
            let was = start[k] as? NSObject, now = store.object(forKey: k) as? NSObject
            #expect(was == now, "\(k): \(String(describing: was)) vs \(String(describing: now))")
        }
        #expect(r.saved() == start)
        #expect(store.object(forKey: DeskLook.glowKey) == nil)
        #expect(store.object(forKey: DeskLook.messageColorKey) == nil)
        #expect(store.object(forKey: DeskFont.key) == nil)
        #expect(store.object(forKey: DeskPlate.key) == nil)
        #expect(store.object(forKey: DeskDesignApply.beforeKey) == nil)
        #expect(r.applier.currentLookID() == nil)
        // Nothing outside the design was touched.
        #expect(store.object(forKey: "timeSize") as? Double == 112)
    }

    @Test func extendAddsOnlyMissingKeys() throws {
        let store = Self.startStore()
        let r = Rig(store)
        _ = r.apply("fold")
        let afterFold = try r.snapshotKeys()
        #expect(afterFold[DeskLook.glowKey] == nil)
        #expect(afterFold[DeskLook.inkKey] as? String == "ffd08a")
        #expect(afterFold[DeskLook.messageColorKey] is NSNull)
        _ = r.apply("marquee")
        let afterMarquee = try r.snapshotKeys()
        // The glow joins with the user's value (absent), and the strength with theirs.
        #expect(afterMarquee[DeskLook.glowKey] is NSNull)
        #expect(afterMarquee[DeskLook.glowStrengthKey] as? Double == 0.8)
        // Keys already held keep their original value, not Fold's.
        #expect(afterMarquee[DeskLook.inkKey] as? String == "ffd08a")
        #expect(afterMarquee[DeskArrangeMode.layoutKey] as? String == Self.startLayout())
        #expect(afterMarquee[DeskLook.messageColorKey] is NSNull)
        #expect(Set(afterMarquee.keys).isSuperset(of: Set(afterFold.keys)))
        #expect(r.undo?.name == "Fold")
    }

    @Test func changedLookIsSnapshotted() throws {
        let store = Self.startStore()
        let r = Rig(store)
        _ = r.apply("fold")
        // The user moves the clock: no longer an untouched look.
        var moved = DeskArrangement(store.object(forKey: DeskArrangeMode.layoutKey) as! String)
        moved.place("clock", at: .tr)
        store.set(moved.string, forKey: DeskArrangeMode.layoutKey)
        #expect(r.applier.currentLookID() == nil)
        let changed = r.saved()
        #expect(r.apply("terminal") == "Terminal is on your Desk.")
        let undo = try #require(r.undo)
        #expect(undo.name == "Terminal" && undo.fromLook)
        #expect(try r.snapshotKeys()[DeskArrangeMode.layoutKey] as? String == moved.string)
        undo.putBack(in: store)
        #expect(r.saved() == changed)
    }

    @Test func lookSnapshotClearedTakesAFreshOne() throws {
        let store = Self.startStore()
        let r = Rig(store)
        _ = r.apply("fold")
        DeskDesignApply.keepIt(in: store)
        let fold = r.saved()
        // An untouched look with no snapshot: the next look records one, so there is still a way back.
        _ = r.apply("terminal")
        let undo = try #require(r.undo)
        #expect(undo.name == "Terminal" && undo.fromLook)
        undo.putBack(in: store)
        #expect(r.saved() == fold)
        #expect(r.applier.currentLookID() == "fold")
    }

    @Test func agentDesignAfterLookTakesFreshSnapshot() throws {
        let w = DeskDesignReviewTests.World()
        let r = Rig(w.defaults)
        r.dismiss = { w.handoff.dismiss() }
        _ = r.apply("fold")
        _ = r.apply("terminal")
        _ = r.apply("editorial")
        let lookC = r.saved()
        w.send("a1", ##"{"name":"Mint","plate":true,"ink":["#7cfc9a"]}"##)
        w.handoff.apply()
        let undo = try #require(r.undo)
        #expect(!undo.fromLook && undo.name == "Mint")
        undo.putBack(in: w.defaults)
        // Back to the look C, not the Desk before the first look: the agent design took a fresh snapshot.
        #expect(r.saved() == lookC)
        #expect(r.applier.currentLookID() == "editorial")
        #expect(r.undo == nil)
    }

    // MARK: - Status lines and guards

    @Test func deskSwitchedOn() {
        let r = Rig(Self.startStore())
        r.deskOn = false
        #expect(r.apply("fold") == "Fold is on your Desk. The Desk was switched on.")
        #expect(r.deskOn)
        #expect(r.apply("terminal") == "Terminal is on your Desk.")
        // Already that look with the Desk off: switched on, and said.
        r.deskOn = false
        #expect(r.apply("terminal") == "Terminal is your Desk already. The Desk was switched on.")
    }

    @Test func alreadyThatLook() throws {
        let store = Self.startStore()
        let r = Rig(store)
        _ = r.apply("fold")
        let before = r.saved()
        let snapshot = store.object(forKey: DeskDesignApply.beforeKey) as? String
        #expect(r.apply("fold") == "Fold is your Desk already.")
        #expect(r.saved() == before)
        #expect(store.object(forKey: DeskDesignApply.beforeKey) as? String == snapshot)
    }

    @Test func unknownID() {
        let store = Self.startStore()
        let r = Rig(store)
        let before = r.saved()
        #expect(r.apply("disco") == "That look is gone.")
        #expect(r.saved() == before)
        #expect(store.object(forKey: DeskDesignApply.beforeKey) == nil)
        #expect(r.dismissed == 0 && r.switchCalls == 0)
    }

    @Test func busyRefuses() {
        let store = Self.startStore()
        let r = Rig(store)
        r.busy = true
        let before = r.saved()
        #expect(r.apply("fold") == "Finish arranging the Desk first.")
        #expect(r.saved() == before)
        #expect(store.object(forKey: DeskDesignApply.beforeKey) == nil)
        #expect(r.dismissed == 0 && r.switchCalls == 0)
    }

    @Test func resettingDoesNothing() {
        let store = Self.startStore()
        let r = Rig(store)
        r.resetting = true
        r.deskOn = false
        let before = r.saved()
        #expect(r.apply("fold") == nil)
        #expect(r.apply("disco") == nil)
        #expect(r.saved() == before)
        #expect(store.object(forKey: DeskDesignApply.beforeKey) == nil)
        #expect(r.dismissed == 0 && r.switchCalls == 0 && !r.deskOn)
    }

    @Test func keepsDisplays() throws {
        let store = Self.startStore()
        let r = Rig(store)
        _ = r.apply("fold")
        let a = DeskArrangement(store.object(forKey: DeskArrangeMode.layoutKey) as! String)
        let meters = try #require(a.placement("meters"))
        #expect(meters.monitor == .id(Self.sideID))
        #expect(meters.anchor == .mr && meters.style == .ring && meters.source == .claude)
        #expect(a.tilt(of: "meters") == 16)
        let claude = try #require(a.placement("claude"))
        #expect(claude.monitor == .main && claude.source == .codex && claude.anchor == .mr)
        // A piece the Desk did not show lands on the main display.
        #expect(a.placement("nowPlaying")?.monitor == .main)
        // The look's pieces and nothing else: the layout is replaced whole.
        #expect(Set(a.pieces.map(\.widget)) == ["message", "clock", "meetings", "meters", "claude", "nowPlaying"])
        #expect(r.applier.currentLookID() == "fold")
    }

    @Test func messageColorIsTheFittedInk() {
        let store = Self.startStore()
        let r = Rig(store)
        _ = r.apply("terminal")
        #expect(store.object(forKey: DeskLook.inkKey) as? String == "7cfc9a")
        #expect(store.object(forKey: DeskLook.messageColorKey) as? String == "7cfc9a")
        #expect(store.object(forKey: DeskFont.key) as? String == "Menlo")
    }

    @Test func lookCaption() throws {
        let r = Rig(Self.startStore())
        _ = r.apply("fold")
        #expect(r.undo?.caption(now: Self.now) == "Put back your Desk from before Fold.")
        _ = r.apply("terminal")
        let undo = try #require(r.undo)
        #expect(undo.fromLook)
        #expect(undo.caption(now: Self.now) == "Put back your Desk from before Fold.")
    }

    @Test func agentCaptionUnchanged() throws {
        let w = DeskDesignReviewTests.World()
        w.send("a1", ##"{"name":"Mint","ink":["#7cfc9a"]}"##)
        w.handoff.apply()
        let undo = try #require(DeskDesignApply.Undo.read(w.defaults))
        #expect(!undo.fromLook)
        #expect(undo.caption(now: Self.now).hasPrefix("Undo \"Mint\" from Claude, applied "))
        // A snapshot written before 2.49 (no `from`) reads as an agent's.
        let old = MemoryDefaults()
        old.set(#"{"at":"2026-11-01T10:00:00Z","keys":{"plate":null},"name":"Dusk"}"#, forKey: DeskDesignApply.beforeKey)
        #expect(DeskDesignApply.Undo.read(old)?.fromLook == false)
    }

    @Test func pendingAgentDesignDismissed() throws {
        let w = DeskDesignReviewTests.World()
        let r = Rig(w.defaults)
        r.dismiss = { w.handoff.dismiss() }
        w.send("a1", ##"{"name":"Mint","plate":true}"##)
        #expect(w.handoff.pending != nil)
        #expect(r.apply("quiet-corner") == "Quiet corner is on your Desk.")
        #expect(w.handoff.pending == nil)
        #expect(try w.reason() == "dismissed")
        // The look, not the dismissed design, is what was written.
        #expect(r.applier.currentLookID() == "quiet-corner")
        #expect(r.undo?.fromLook == true)
    }

    @Test func currentLookIDNamesTheUntouchedLook() {
        let r = Rig(Self.startStore())
        #expect(r.applier.currentLookID() == nil)
        for l in DeskReadyLooks.all {
            _ = r.apply(l.id)
            #expect(r.applier.currentLookID() == l.id)
        }
    }
}
