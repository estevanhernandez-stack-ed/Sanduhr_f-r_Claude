import AppKit
import CoreGraphics
import Foundation
import ImageIO
import QuartzCore
import Testing
@testable import Sanduhr

/// Sprite buttons (spec §6, §8; plan task 9). Packs are the hourglass fixture's sprite.json (with or without its
/// roam block) over a blank in-memory sheet; the clock is injected, so nothing waits and nothing touches the
/// real Application Support folder.
@MainActor
@Suite("Launcher sprites")
struct LauncherSpritesTests {
    // MARK: made-up packs

    private func sheet() -> CGImage {
        let ctx = CGContext(data: nil, width: 512, height: 256, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }

    private func spriteJSON(edges: Bool) -> Data {
        var o = try! JSONSerialization.jsonObject(with: Data(CompanionTestKit.hourglassText().utf8)) as! [String: Any]
        if !edges { o.removeValue(forKey: "roam") }
        return try! JSONSerialization.data(withJSONObject: o)
    }

    private func pack(_ id: String, edges: Bool = true) -> WidgetPack {
        let sprite = CompanionSprite.parse(spriteJSON(edges: edges))!
        return WidgetPack(packId: id, sprite: sprite, stage: sprite.stages[0], sheet: sheet())
    }

    private func button(_ target: String, sprite: String? = "pixie", _ behavior: LauncherBehavior = .active) -> LauncherButton {
        LauncherButton(kind: .link, target: "https://example.test/\(target)", sprite: sprite, behavior: behavior)
    }

    private func model(_ buttons: [LauncherButton]) -> LauncherModel {
        LauncherModel(orientation: .row, buttons: buttons)
    }

    private final class Clock {
        var now = Date(timeIntervalSinceReferenceDate: 5_000)
        func advance(_ s: TimeInterval) { now = now.addingTimeInterval(s) }
    }

    /// 96 pt slots in a row at the bottom of a 1000 x 700 window (window base coordinates, y up).
    private func surface(_ count: Int) -> LauncherSprites.Surface {
        var slots: [Int: CGRect] = [:]
        for i in 0..<count { slots[i] = CGRect(x: 20 + Double(i) * 120, y: 20, width: 96, height: 96) }
        return LauncherSprites.Surface(area: CGRect(x: 0, y: 0, width: 1000, height: 700), windowHeight: 700,
                                       viewOrigin: .zero, slots: slots)
    }

    private func bed(_ count: Int = 3) -> (LauncherSprites, Clock) {
        let clock = Clock()
        let s = LauncherSprites(now: { clock.now })
        s.idleClock = IdleClock(reader: { 0 })
        s.surface = surface(count)
        return (s, clock)
    }

    // MARK: the plan

    @Test func fourthActiveStaysHome() {
        let m = model((0..<4).map { button("a\($0)") })
        let roles = LauncherSpritePlan.plan(m, packs: [pack("pixie")])
        #expect(roles.keys.sorted() == [0, 1, 2, 3])
        let actives = roles.values.filter { if case .active = $0 { return true } else { return false } }
        #expect(actives.count == 3)
        #expect(roles[3] == .aliveCapped)
        #expect(LauncherSpritePlan.note(for: roles[3]!) == "Three can roam at once. This one stays home.")
        // A fifth, and one more: all capped.
        let more = LauncherSpritePlan.plan(model((0..<5).map { button("b\($0)") }), packs: [pack("pixie")])
        #expect(more[3] == .aliveCapped && more[4] == .aliveCapped)
    }

    @Test func packWithoutEdgesCantBeActive() {
        let m = model([button("a", sprite: "flat"), button("b", sprite: "pixie")])
        let roles = LauncherSpritePlan.plan(m, packs: [pack("flat", edges: false), pack("pixie")])
        #expect(roles[0] == .aliveNoEdges)
        #expect(LauncherSpritePlan.note(for: .aliveNoEdges) == "This sprite doesn't walk.")
        // It does not use up one of the three.
        guard case .active = roles[1] else { Issue.record("a pack with edges is Active"); return }
        let four = model([button("a", sprite: "flat"), button("b"), button("c"), button("d")])
        let r4 = LauncherSpritePlan.plan(four, packs: [pack("flat", edges: false), pack("pixie")])
        #expect(r4[0] == .aliveNoEdges)
        for i in 1...3 { guard case .active = r4[i] else { Issue.record("button \(i) is Active"); return } }
        // The flag the plan reads: the pack named no roam edges.
        #expect(pack("flat", edges: false).sprite.declaresEdges == false)
        #expect(pack("pixie").sprite.declaresEdges)
    }

    @Test func activeStartsAreSpread() {
        let m = model((0..<3).map { button("s\($0)") })
        let roles = LauncherSpritePlan.plan(m, packs: [pack("pixie")])
        var starts: [Double] = []
        for i in 0..<3 { if case .active(let s) = roles[i]! { starts.append(s) } }
        #expect(starts.count == 3)
        #expect(Set(starts).count == 3)
        #expect(starts.allSatisfy { $0 >= 0 && $0 < 1 })
        let sorted = starts.sorted()
        for pair in zip(sorted, sorted.dropFirst()) { #expect(pair.1 - pair.0 >= 0.25) }
        // Round the route's other way too: first and last are a quarter apart.
        #expect(1 - sorted.last! + sorted.first! >= 0.25)
    }

    @Test func missingPackDrawsOtherArt() {
        let ghost = button("ghost", sprite: "nobody", .alive)
        let m = model([ghost, button("still", sprite: nil, .still), button("hidden", sprite: "nobody", .still)])
        let roles = LauncherSpritePlan.plan(m, packs: [pack("pixie")])
        #expect(roles[0] == .missingPack)
        #expect(roles[1] == .still)
        #expect(roles[2] == .still)
        #expect(LauncherSpritePlan.note(for: .missingPack) == "Sprite not installed.")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("launcher-sprite-art-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let images = LauncherImages(dir: dir)
        let missing = LauncherArt.art(for: ghost, images: images, resolver: FakeResolver(), roles: roles, index: 0)
        #expect(missing == .linkGlyph)
        let alive = LauncherArt.art(for: ghost, images: images, resolver: FakeResolver(), roles: [0: .alive], index: 0)
        #expect(alive == .sprite("nobody"))
        let active = LauncherArt.art(for: ghost, images: images, resolver: FakeResolver(), roles: [0: .active(start: 0)], index: 0)
        #expect(active == .sprite("nobody"))
    }

    @Test func moodFollowsCompanionOnlyWhileItRuns() throws {
        let p = pack("pixie")
        #expect(LauncherSpritePose.resting(p.sprite, mood: nil, idleSeconds: 0) == "sit")
        #expect(LauncherSpritePose.resting(p.sprite, mood: .worried, idleSeconds: 0) == "worry")
        #expect(LauncherSpritePose.resting(p.sprite, mood: .worried, idleSeconds: 1300) == "nap")
        // The companion's own driver says nothing while it is not running.
        #expect(CompanionDriver().runningMood == nil)

        let (sprites, _) = bed(1)
        defer { sprites.stop() }
        let m = model([button("a", .alive)])
        sprites.sync(model: m, packs: [p], mood: nil, reduceMotion: false)
        #expect(sprites.animation(at: 0) == "sit")
        sprites.sync(model: m, packs: [p], mood: .worried, reduceMotion: false)
        #expect(sprites.animation(at: 0) == "worry")
        sprites.sync(model: m, packs: [p], mood: nil, reduceMotion: false)
        #expect(sprites.animation(at: 0) == "sit")
    }

    // MARK: Alive

    @Test func aliveNapsAfterTwentyMinutesIdleHoversAndPops() {
        let (sprites, _) = bed(1)
        defer { sprites.stop() }
        sprites.sync(model: model([button("a", .alive)]), packs: [pack("pixie")], mood: nil, reduceMotion: false)
        #expect(sprites.animation(at: 0) == "sit")
        sprites.idle(1199)
        #expect(sprites.animation(at: 0) == "sit")
        sprites.idle(1200)
        #expect(sprites.animation(at: 0) == "nap")
        sprites.idle(3)
        #expect(sprites.animation(at: 0) == "sit")
        sprites.hover(0)
        #expect(sprites.animation(at: 0) == "cheer")
        #expect(sprites.isPlayingOnce(at: 0))
        sprites.clicked(0)
        #expect(sprites.animation(at: 0) == "pop")
        #expect(LauncherSpritePose.click(pack("pixie").sprite) == "pop")
    }

    // MARK: Active

    @Test func reduceMotionKeepsActiveHome() {
        let (sprites, _) = bed(1)
        defer { sprites.stop() }
        let m = model([button("a")])
        sprites.sync(model: m, packs: [pack("pixie")], mood: nil, reduceMotion: true)
        #expect(sprites.isRoaming(at: 0) == false)
        #expect(sprites.pointerCheckInterval == nil)
        #expect(sprites.roamingCount == 0)
        #expect(sprites.fps(at: 0) == 1)
        #expect(sprites.animation(at: 0) == "sit")
        // Home: the sprite stands in its slot, and that is its click area.
        let slot = surface(1).slots[0]!
        let frame = sprites.clickFrames[0]!
        #expect(abs(frame.midX - slot.midX) < 0.5)
        #expect(abs(frame.maxY - (700 - slot.minY)) < 0.5)
        // Reduce Motion off: it walks.
        sprites.sync(model: m, packs: [pack("pixie")], mood: nil, reduceMotion: false)
        #expect(sprites.isRoaming(at: 0))
        #expect(sprites.roamingCount == 1)
        #expect(sprites.animation(at: 0) == "walk")
    }

    /// The click areas are read where the sprites stand now, so nothing is pushed while they walk. The pointer check
    /// pokes the Desk's mouse-through pass only when a sprite comes within the close watch's reach or leaves it (each
    /// poke re-runs that pass; the close watch follows the sprite in between).
    @Test func walkingSpritePokesOnlyNearThePointer() throws {
        let (sprites, clock) = bed(1)
        defer { sprites.stop() }
        var pokes = 0
        sprites.poke = { pokes += 1 }
        sprites.sync(model: model([button("a")]), packs: [pack("pixie")], mood: nil, reduceMotion: false)
        let start = try #require(sprites.clickFrames[0])
        #expect(pokes == 0)
        clock.advance(2)
        let now = try #require(sprites.clickFrames[0])
        #expect(now != start)
        // Pointer far away, or off this window: nothing.
        sprites.pointer = { CGPoint(x: now.midX + 2000, y: now.midY) }
        sprites.checkPointer()
        sprites.pointer = { nil }
        sprites.checkPointer()
        #expect(pokes == 0)
        // Within reach of where it is now: one poke, then none while it stays near.
        sprites.pointer = { CGPoint(x: now.maxX + DeskPointerWatch.reach - 1, y: now.midY) }
        sprites.checkPointer()
        sprites.checkPointer()
        #expect(pokes == 1)
        // Outside the close watch's reach (the old 120 pt reach no longer counts): the leave pokes once.
        sprites.pointer = { CGPoint(x: now.maxX + 100, y: now.midY) }
        sprites.checkPointer()
        sprites.checkPointer()
        #expect(pokes == 2)
        // Off this window while it was far: nothing more.
        sprites.pointer = { nil }
        sprites.checkPointer()
        #expect(pokes == 2)
    }

    /// The close watch re-runs the mouse-through pass when the walking sprites near the pointer move, not when one
    /// moves anywhere on the Desk.
    @Test func closeWatchFollowsOnlySpritesNearThePointer() {
        let near = CGRect(x: 100, y: 100, width: 96, height: 96)
        let far = CGRect(x: 900, y: 100, width: 96, height: 96)
        let live = [0: near, 1: far, 2: .zero]
        let pointer = CGPoint(x: near.maxX + DeskPointerWatch.reach - 1, y: near.midY)
        #expect(DeskPointerWatch.liveNear(live, pointer: pointer) == [0: near])
        // The far sprite moving changes nothing the watch compares.
        #expect(DeskPointerWatch.liveNear([0: near, 1: far.offsetBy(dx: 40, dy: 0)], pointer: pointer) == [0: near])
        // The near one moving does.
        #expect(DeskPointerWatch.liveNear([0: near.offsetBy(dx: 10, dy: 0), 1: far], pointer: pointer) != [0: near])
        #expect(DeskPointerWatch.liveNear(live, pointer: nil).isEmpty)
    }

    @Test func clickFramesFollowTheWalk() throws {
        let (sprites, clock) = bed(2)
        defer { sprites.stop() }
        // One still-standing Alive button and one Active.
        let m = model([button("a", .alive), button("b")])
        sprites.sync(model: m, packs: [pack("pixie")], mood: nil, reduceMotion: false)
        #expect(sprites.pointerCheckInterval == LauncherSprites.pointerCheck)
        #expect(sprites.clickFrames.keys.sorted() == [1])
        let before = try #require(sprites.clickFrames[1])
        clock.advance(2)
        let after = try #require(sprites.clickFrames[1])
        #expect(after != before)
        // The Desk reads them at hit-test time, over the frame the button reported, and finds the moving sprite
        // where it is now.
        let desk = DeskModel()
        let home = CGRect(x: 0, y: 0, width: 40, height: 40)
        desk.setFrames(in: .main) { $0.launcherFrames = [0: home, 1: before] }
        desk.liveLauncherFrames[.main] = { sprites.clickFrames }
        let frames = desk.hitFrames(in: .main)
        #expect(frames.launcherFrames[0] == home)
        #expect(frames.launcherFrames[1] == after)
        #expect(desk.frames(in: .main).launcherFrames[1] == before)
        var input = DeskElements.Input()
        input.placed = DeskLayout.placed("launcher:bl")
        input.launcherCount = 2
        input.launcherFrames = frames.launcherFrames
        let hit = DeskHitTest.element(at: CGPoint(x: after.midX, y: after.midY), in: DeskElements.build(input))
        #expect(LauncherClick.index(of: hit) == 1)
        // Nothing moving, no pointer check.
        sprites.sync(model: model([button("a", .alive), button("b", .alive)]), packs: [pack("pixie")], mood: nil, reduceMotion: false)
        #expect(sprites.pointerCheckInterval == nil)
        sprites.sync(model: m, packs: [pack("pixie")], mood: nil, reduceMotion: false)
        #expect(sprites.pointerCheckInterval != nil)
        sprites.setPaused(true)
        #expect(sprites.pointerCheckInterval == nil)
        sprites.setPaused(false)
        #expect(sprites.pointerCheckInterval != nil)
    }

    /// A sprite that was re-seated stands where it was, give or take the walk's sampling.
    private func near(_ a: CGRect?, _ b: CGRect, _ tolerance: Double = 4) -> Bool {
        guard let a else { return false }
        return abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance && a.size == b.size
    }

    @Test func editingButtonsStopsTheirSprites() throws {
        let (sprites, clock) = bed(3)
        let shared = pack("pixie")
        defer { sprites.stop() }
        let a = button("a"), b = button("b"), c = button("c")
        sprites.sync(model: model([a, b, c]), packs: [shared], mood: nil, reduceMotion: false)
        #expect(sprites.actorCount == 3)
        clock.advance(2)
        let first = try #require(sprites.clickFrames[0])
        let third = try #require(sprites.clickFrames[2])
        #expect(first != third)
        // Remove the middle one mid-roam: its actor and click area go at once, the others carry on.
        sprites.sync(model: model([a, c]), packs: [shared], mood: nil, reduceMotion: false)
        #expect(sprites.actorCount == 2)
        #expect(sprites.container.sublayers?.count == 2)
        #expect(sprites.clickFrames.keys.sorted() == [0, 1])
        #expect(sprites.clickFrames[0] == first)
        #expect(near(sprites.clickFrames[1], third))
        #expect(sprites.isRoaming(at: 0) && sprites.isRoaming(at: 1))
        // Reordered: the sprites follow their buttons.
        sprites.sync(model: model([c, a]), packs: [shared], mood: nil, reduceMotion: false)
        #expect(sprites.actorCount == 2)
        #expect(near(sprites.clickFrames[0], third))
        #expect(near(sprites.clickFrames[1], first))
        // Set back to Still: gone.
        var stilled = a
        stilled.behavior = .still
        sprites.sync(model: model([c, stilled]), packs: [shared], mood: nil, reduceMotion: false)
        #expect(sprites.actorCount == 1)
        #expect(sprites.clickFrames.keys.sorted() == [0])
        #expect(near(sprites.clickFrames[0], third))
        #expect(sprites.container.sublayers?.count == 1)
    }

    @Test func nothingRunsWithoutSpriteButtons() {
        let clock = Clock()
        let idle = IdleClock(reader: { 0 })
        let sprites = LauncherSprites(now: { clock.now })
        sprites.idleClock = idle
        sprites.surface = surface(2)
        #expect(sprites.isDormant)
        // Buttons, none with a sprite: still nothing.
        let plain = model([button("a", sprite: nil, .still), button("b", sprite: "pixie", .still)])
        sprites.sync(model: plain, packs: [pack("pixie")], mood: nil, reduceMotion: false)
        #expect(sprites.isDormant)
        #expect(idle.subscriberCount == 0)
        #expect(sprites.observerCount == 0)
        // A sprite button wakes it; the last one going puts it all away.
        sprites.sync(model: model([button("a")]), packs: [pack("pixie")], mood: nil, reduceMotion: false)
        #expect(!sprites.isDormant)
        #expect(idle.subscriberCount == 1)
        #expect(sprites.observerCount > 0)
        #expect(sprites.pointerCheckInterval != nil)
        sprites.sync(model: plain, packs: [pack("pixie")], mood: nil, reduceMotion: false)
        #expect(sprites.isDormant)
        #expect(idle.subscriberCount == 0)
        #expect(idle.isPolling == false)
        #expect(sprites.observerCount == 0)
        #expect(sprites.pointerCheckInterval == nil)
        #expect(sprites.container.sublayers?.isEmpty ?? true)
        #expect(sprites.clickFrames.isEmpty)
        // A button that wants a sprite whose pack is missing holds no actor, but listens for the pack.
        sprites.sync(model: model([button("a", sprite: "nobody", .alive)]), packs: [], mood: nil, reduceMotion: false)
        #expect(sprites.actorCount == 0)
        sprites.stop()
        #expect(sprites.isDormant)
        #expect(sprites.observerCount == 0)
    }

    @Test func roamingCountIsOnlyActiveSpritesInMotion() {
        let (sprites, _) = bed(3)
        defer { sprites.stop() }
        sprites.sync(model: model([button("a"), button("b", .alive), button("c")]), packs: [pack("pixie")],
                     mood: nil, reduceMotion: false)
        #expect(sprites.roamingCount == 2)
        #expect(LauncherSprites.totalRoaming >= 2)
        #expect(LauncherDebug(model: model([button("a")]), roaming: 2).roaming == 2)
        let yaml = String(describing: LauncherDebug.yaml(LauncherDebug(buttons: 1, roaming: 2)))
        #expect(!yaml.contains("example"))
    }

    // MARK: the pack loader and Settings

    @Test func packLoaderReadsInstalledSpritePacksOnly() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("launcher-packs-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = WidgetStore(root: root)
        let dir = root.appendingPathComponent("pixie")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("sprites"), withIntermediateDirectories: true)
        try Data(#"{"name":"Pixie","kind":"sprite","description":"x"}"#.utf8).write(to: dir.appendingPathComponent("pack.json"))
        try spriteJSON(edges: true).write(to: dir.appendingPathComponent("sprite.json"))
        let png = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(png, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, sheet(), nil)
        #expect(CGImageDestinationFinalize(dest))
        let sprite = try #require(CompanionSprite.parse(spriteJSON(edges: true)))
        let file = CompanionSheet.drawnFile(store: store, packId: "pixie", stage: sprite.stages[0])
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (png as Data).write(to: file)
        let other = root.appendingPathComponent("a-theme")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try Data(#"{"name":"Theme","kind":"theme"}"#.utf8).write(to: other.appendingPathComponent("pack.json"))

        let loaded = LauncherPackLoader.load(ids: ["pixie", "a-theme", "nobody", "../escape"], store: store)
        #expect(loaded.map(\.packId) == ["pixie"])
        #expect(loaded[0].sheet.width == 512)
        let catalog = LauncherSpriteCatalog.installed(in: store)
        #expect(catalog.sprite("pixie")?.declaresEdges == true)
        #expect(catalog.sprite("a-theme") == nil)
    }

    private func settingsBed() -> (LauncherSettingsModel, LauncherStore, () -> Void) {
        let defaults = MemoryDefaults()
        let store = LauncherStore(defaults: defaults)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("launcher-sprite-settings-\(UUID().uuidString)")
        let catalog = LauncherSpriteCatalog(
            list: { [SpriteChoice(id: "pixie", name: "Pixie"), SpriteChoice(id: "flat", name: "Flat")] },
            sprite: { ["pixie": self.pack("pixie").sprite, "flat": self.pack("flat", edges: false).sprite][$0] })
        let m = LauncherSettingsModel(store: store, defaults: defaults, images: LauncherImages(dir: dir),
                                      resolver: FakeResolver(), roots: [], designImages: { [] }, sprites: catalog)
        return (m, store, { try? FileManager.default.removeItem(at: dir) })
    }

    @Test func settingsSpriteAndBehavior() {
        let (m, store, cleanup) = settingsBed(); defer { cleanup() }
        #expect(m.add(link: "https://example.test/a", label: nil))
        #expect(m.add(link: "https://example.test/b", label: nil))
        #expect(m.spriteChoices.map(\.id) == ["pixie", "flat"])
        // Behavior is off without a sprite.
        #expect(m.canChooseBehavior(0) == false)
        m.setBehavior(0, .active)
        #expect(store.model.buttons[0].behavior == .still)
        // Picking a sprite makes the button Alive; None puts it all back.
        m.setSprite(0, "pixie")
        #expect(store.model.buttons[0].sprite == "pixie")
        #expect(store.model.buttons[0].behavior == .alive)
        #expect(m.canChooseBehavior(0))
        m.setBehavior(0, .active)
        #expect(store.model.buttons[0].behavior == .active)
        #expect(m.spriteNote(0) == nil)
        m.setSprite(0, nil)
        #expect(store.model.buttons[0].sprite == nil && store.model.buttons[0].behavior == .still)
        // A pack that doesn't walk can't be Active, and says so.
        m.setSprite(1, "flat")
        #expect(m.canBeActive(1) == false)
        m.setBehavior(1, .active)
        #expect(store.model.buttons[1].behavior == .alive)
        #expect(m.spriteNote(1) == "This sprite doesn't walk.")
        // Saved as Active but the pack went away: the note says it isn't installed.
        var ghost = store.model.buttons[1]
        ghost.sprite = "gone"; ghost.behavior = .active
        store.save(store.model.replace(at: 1, with: ghost))
        #expect(m.spriteNote(1) == "Sprite not installed.")
        // A fourth Active is saved, and the page says it stays home.
        for n in 0..<3 { _ = m.add(link: "https://example.test/c\(n)", label: nil) }
        for i in 0..<5 { m.setSprite(i, "pixie"); m.setBehavior(i, .active) }
        #expect(store.model.buttons.filter { $0.behavior == .active }.count == 5)
        #expect(m.spriteNote(3) == "Three can roam at once. This one stays home.")
        #expect(m.spriteNote(4) == "Three can roam at once. This one stays home.")
        #expect(m.spriteNote(2) == nil)
    }
}
