import AppKit
import CoreGraphics
import Foundation
import Testing
@testable import Sanduhr

/// The chase on the Desk (spec §7, §8; plan task 12). Packs are the hourglass fixture's sprite.json over a blank
/// in-memory sheet; the actors' clock and the chase's monotonic clock are both injected, so nothing waits. A trip's
/// end is the render server's timer, so a test that needs one calls the actor's boundary itself.
@MainActor
@Suite("Launcher chase on the Desk")
struct LauncherChaseDeskTests {
    // MARK: made-up packs and a bed

    private func sheet() -> CGImage {
        let ctx = CGContext(data: nil, width: 512, height: 256, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }

    /// One pack for every sync of a test: a new sheet reads as a new pack and re-seats the sprites.
    private static let shared = LauncherChaseDeskTests().makePack("pixie", edges: true)

    private func pack(_ id: String = "pixie", edges: Bool = true) -> WidgetPack {
        id == "pixie" && edges ? Self.shared : makePack(id, edges: edges)
    }

    private func makePack(_ id: String, edges: Bool) -> WidgetPack {
        var o = try! JSONSerialization.jsonObject(with: Data(CompanionTestKit.hourglassText().utf8)) as! [String: Any]
        if !edges { o.removeValue(forKey: "roam") }
        let sprite = CompanionSprite.parse(try! JSONSerialization.data(withJSONObject: o))!
        return WidgetPack(packId: id, sprite: sprite, stage: sprite.stages[0], sheet: sheet())
    }

    private func runner(_ name: String, _ behavior: LauncherBehavior = .alive, level: Int = 3) -> LauncherButton {
        LauncherButton(kind: .link, target: "https://example.test/\(name)", sprite: "pixie", behavior: behavior,
                       runsAway: true, catchLevel: level)
    }

    private func plain(_ name: String, _ behavior: LauncherBehavior = .alive) -> LauncherButton {
        LauncherButton(kind: .link, target: "https://example.test/\(name)", sprite: "pixie", behavior: behavior)
    }

    private func model(_ buttons: [LauncherButton]) -> LauncherModel { LauncherModel(orientation: .row, buttons: buttons) }

    private final class Clock {
        var now = Date(timeIntervalSinceReferenceDate: 5_000)
        var chase: TimeInterval = 1_000
        func advance(_ s: TimeInterval) { now = now.addingTimeInterval(s); chase += s }
    }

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
        s.chaseClock = { clock.chase }
        s.surface = surface(count)
        return (s, clock)
    }

    private func sync(_ s: LauncherSprites, _ m: LauncherModel, reduceMotion: Bool = false) {
        s.sync(model: m, packs: [pack()], mood: nil, reduceMotion: reduceMotion)
    }

    /// The render server's timer for a trip, by hand: the trip is over and the actor tells its owner.
    private func endTrip(_ s: LauncherSprites, _ index: Int) {
        let e = s.entry(at: index)!
        e.actor.stopRoaming(commit: true)
        e.actor.onBoundary?()
    }

    private func distance(_ a: CGRect, _ b: CGRect) -> Double { hypot(a.midX - b.midX, a.midY - b.midY) }

    // MARK: the guard sends runaways running

    @Test func guardOnSendsRunawaysRunning() throws {
        let (sprites, clock) = bed(3)
        defer { sprites.stop() }
        // A runs-away Alive, a plain Alive, a runs-away Still.
        sync(sprites, model([runner("a"), plain("b"), runner("c", .still)]))
        #expect(sprites.away.isEmpty)
        #expect(sprites.roamingCount == 0)
        #expect(sprites.pointerCheckInterval == nil)
        sprites.guardChanged(true)
        #expect(sprites.away == [0, 2])
        #expect(sprites.roamingCount == 2)
        #expect(sprites.isRoaming(at: 0) && sprites.isRoaming(at: 2))
        #expect(sprites.isRoaming(at: 1) == false)
        #expect(sprites.animation(at: 0) == "walk")
        #expect(sprites.clickFrames.keys.sorted() == [0, 2])
        #expect(sprites.pointerCheckInterval == LauncherSprites.chasePointerCheck)
        let start = try #require(sprites.clickFrames[2])
        clock.advance(1)
        let after = try #require(sprites.clickFrames[2])
        // Fair runs at twice the pack's 30 a second.
        #expect(distance(start, after) > 30 && distance(start, after) <= 61)
        // The Still one is drawn only while it runs.
        #expect(sprites.entry(at: 2)?.actor.layer.isHidden == false)
        #expect(sprites.entry(at: 1)?.actor.layer.isHidden == false)
    }

    @Test func runSpeedFollowsTheStep() throws {
        for (level, speed) in [(1, 37.5), (5, 90.0)] {
            let (sprites, clock) = bed(1)
            defer { sprites.stop() }
            sync(sprites, model([runner("a", .alive, level: level)]))
            sprites.guardChanged(true)
            let start = try #require(sprites.clickFrames[0])
            clock.advance(1)
            let moved = distance(start, try #require(sprites.clickFrames[0]))
            #expect(moved > speed * 0.35 && moved <= speed + 1, "step \(level) moved \(moved)")
        }
    }

    @Test func stillRunnerIsHiddenAtHomeAndCostsNothingWhileGuardIsOff() {
        let clock = Clock()
        let idle = IdleClock(reader: { 0 })
        let sprites = LauncherSprites(now: { clock.now })
        sprites.idleClock = idle
        sprites.chaseClock = { clock.chase }
        sprites.surface = surface(2)
        defer { sprites.stop() }
        sync(sprites, model([runner("a", .still), runner("b", .alive)]))
        #expect(sprites.entry(at: 0)?.actor.layer.isHidden == true)
        #expect(sprites.entry(at: 1)?.actor.layer.isHidden == false)
        #expect(sprites.pointerCheckInterval == nil)
        #expect(sprites.chaseTimerCount == 0)
        #expect(sprites.roamingCount == 0)
        #expect(sprites.away.isEmpty)
        // Only the drawn one listens to the idle clock.
        #expect(idle.subscriberCount == 1)
        // A runner with no guard and no chase leaves nothing running; so does a button that does not run away.
        let plainOnly = LauncherSprites(now: { clock.now })
        plainOnly.idleClock = IdleClock(reader: { 0 })
        plainOnly.surface = surface(1)
        defer { plainOnly.stop() }
        plainOnly.sync(model: model([plain("a", .still)]), packs: [pack()], mood: nil, reduceMotion: false)
        #expect(plainOnly.isDormant)
    }

    @Test func runnersDoNotUseUpTheThreeThatRoam() {
        let (sprites, _) = bed(5)
        defer { sprites.stop() }
        let buttons = [plain("a", .active), plain("b", .active), plain("c", .active), runner("d", .alive), runner("e", .still)]
        sync(sprites, model(buttons))
        #expect(sprites.roamingCount == 3)
        sprites.guardChanged(true)
        #expect(sprites.roamingCount == 5)
        #expect(sprites.roles[3] == .alive)
        #expect(sprites.roles[4] == .still)
        #expect(sprites.pointerCheckInterval == LauncherSprites.chasePointerCheck)
    }

    // MARK: dodging

    @Test func hopTargetIsAwayFromThePointerOrTheRoutesEnd() {
        // The pointer behind: on, by the step's share of the area's width.
        #expect(LauncherChaseRoute.hopTarget(at: 500, pointer: 400, hop: 0.25, areaWidth: 1000, length: 2000) == 750)
        // The pointer ahead: back.
        #expect(LauncherChaseRoute.hopTarget(at: 500, pointer: 600, hop: 0.25, areaWidth: 1000, length: 2000) == 250)
        // Near the end: to the end.
        #expect(LauncherChaseRoute.hopTarget(at: 1900, pointer: 1800, hop: 0.25, areaWidth: 1000, length: 2000) == 2000)
        // Backed into the end with the pointer behind it: the other way, so a dodge always moves.
        #expect(LauncherChaseRoute.hopTarget(at: 2000, pointer: 1990, hop: 0.25, areaWidth: 1000, length: 2000) == 1750)
        #expect(LauncherChaseRoute.hopTarget(at: 0, pointer: 10, hop: 0.25, areaWidth: 1000, length: 2000) == 250)
    }

    @Test func hopMovesAwayFromPointer() throws {
        let (sprites, clock) = bed(1)
        defer { sprites.stop() }
        sync(sprites, model([runner("a")]))
        sprites.guardChanged(true)
        clock.advance(3)
        let before = try #require(sprites.clickFrames[0])
        // The pointer comes up behind it, inside its reach (one sprite width at Fair).
        let pointer = CGPoint(x: before.minX - 20, y: before.midY)
        sprites.pointer = { pointer }
        sprites.checkPointer()
        #expect(sprites.entry(at: 0)?.leg == .hop)
        #expect(sprites.entry(at: 0)?.chase?.state == .fleeing(dodgesLeft: 2))
        // A pointer that stays put does not spend another dodge while it hops.
        sprites.checkPointer()
        #expect(sprites.entry(at: 0)?.chase?.state == .fleeing(dodgesLeft: 2))
        clock.advance(30)
        let after = try #require(sprites.clickFrames[0])
        #expect(distance(after, CGRect(origin: pointer, size: .zero)) > distance(before, CGRect(origin: pointer, size: .zero)) + 100)
        // A quarter of the roam area's width, give or take the corner.
        #expect(abs(after.midX - before.midX) > 150 && abs(after.midX - before.midX) < 260)
        // Hop over: it runs on.
        endTrip(sprites, 0)
        #expect(sprites.entry(at: 0)?.leg == .run)
    }

    @Test func pointerOutOfReachDoesNotDodge() throws {
        let (sprites, clock) = bed(1)
        defer { sprites.stop() }
        sync(sprites, model([runner("a")]))
        sprites.guardChanged(true)
        clock.advance(3)
        let f = try #require(sprites.clickFrames[0])
        sprites.pointer = { CGPoint(x: f.maxX + f.width + 40, y: f.midY) }
        sprites.checkPointer()
        #expect(sprites.entry(at: 0)?.leg == .run)
        #expect(sprites.entry(at: 0)?.chase?.state == .fleeing(dodgesLeft: 3))
    }

    @Test func lastDodgeTiresItAndItNapsWhereItLands() throws {
        let (sprites, clock) = bed(1)
        defer { sprites.stop() }
        sync(sprites, model([runner("a", .alive, level: 1)]))
        sprites.guardChanged(true)
        clock.advance(2)
        let f = try #require(sprites.clickFrames[0])
        sprites.pointer = { CGPoint(x: f.minX - 10, y: f.midY) }
        sprites.checkPointer()
        // Pushover has one dodge: that hop is the last, and the nap is already counting.
        #expect(sprites.entry(at: 0)?.chase?.state == .tired(until: clock.chase + 120))
        #expect(sprites.entry(at: 0)?.leg == .hop)
        #expect(sprites.chaseTimerCount == 1)
        clock.advance(20)
        endTrip(sprites, 0)
        #expect(sprites.entry(at: 0)?.leg == .nap)
        #expect(sprites.animation(at: 0) == "nap")
        #expect(sprites.isRoaming(at: 0) == false)
        #expect(sprites.away == [0])
        // Standing, but still the click area.
        #expect(sprites.clickFrames[0] != nil)
        #expect(sprites.pointerCheckInterval == nil)
    }

    @Test func gettingUpAfterTheNapStartsTheDodgesOver() throws {
        let (sprites, clock) = bed(1)
        defer { sprites.stop() }
        sync(sprites, model([runner("a", .alive, level: 1)]))
        sprites.guardChanged(true)
        clock.advance(2)
        let f = try #require(sprites.clickFrames[0])
        sprites.pointer = { CGPoint(x: f.minX - 10, y: f.midY) }
        sprites.checkPointer()
        endTrip(sprites, 0)
        #expect(sprites.entry(at: 0)?.leg == .nap)
        // Not caught within the nap: one timer to its end, then it flees with every dodge back.
        clock.advance(120)
        sprites.reconcile(try #require(sprites.entry(at: 0)))
        #expect(sprites.entry(at: 0)?.chase?.state == .fleeing(dodgesLeft: 1))
        #expect(sprites.entry(at: 0)?.leg == .run)
        #expect(sprites.animation(at: 0) == "walk")
        #expect(sprites.chaseTimerCount == 0)
    }

    // MARK: catching

    @Test func clicksWhileFleeingOpenNothingAndSpendADodge() throws {
        let (sprites, clock) = bed(1)
        defer { sprites.stop() }
        sync(sprites, model([runner("a")]))
        sprites.guardChanged(true)
        clock.advance(2)
        #expect(sprites.chaseClick(index: 0) == false)
        #expect(sprites.entry(at: 0)?.chase?.state == .fleeing(dodgesLeft: 2))
        #expect(sprites.entry(at: 0)?.leg == .hop)
        // Several pieces answer together: one open is enough, none chasing is ordinary.
        #expect(LauncherSprites.allow([false, true]) && LauncherSprites.allow([]) && !LauncherSprites.allow([false]))
        // A button that does not run away is an ordinary click.
        #expect(sprites.chaseClick(index: 5) == nil)
    }

    @Test func catchingATiredSpriteOpensAndGoesCalm() throws {
        let (sprites, clock) = bed(1)
        defer { sprites.stop() }
        sync(sprites, model([runner("a", .alive, level: 1)]))
        sprites.guardChanged(true)
        clock.advance(2)
        let f = try #require(sprites.clickFrames[0])
        sprites.pointer = { CGPoint(x: f.minX - 10, y: f.midY) }
        sprites.checkPointer()
        endTrip(sprites, 0)
        #expect(sprites.entry(at: 0)?.leg == .nap)
        // The click opens, and it walks home to stay there for the step's calm.
        #expect(sprites.chaseClick(index: 0) == true)
        #expect(sprites.entry(at: 0)?.chase?.state == .calm(until: clock.chase + 1200))
        #expect(sprites.entry(at: 0)?.leg == .home)
        #expect(sprites.animation(at: 0) == "walk")
        #expect(sprites.away == [0])
        // Home: slot occupied again, nothing moving, one timer for the calm.
        endTrip(sprites, 0)
        #expect(sprites.away.isEmpty)
        #expect(sprites.entry(at: 0)?.out == false)
        #expect(sprites.pointerCheckInterval == nil)
        #expect(sprites.chaseTimerCount == 1)
        // Calm with the guard on: an ordinary button.
        #expect(sprites.chaseClick(index: 0) == true)
        // The calm ends (the one timer): it runs again, fresh.
        clock.advance(1200)
        sprites.reconcile(try #require(sprites.entry(at: 0)))
        #expect(sprites.entry(at: 0)?.chase?.state == .fleeing(dodgesLeft: 1))
        #expect(sprites.away == [0])
        #expect(sprites.chaseTimerCount == 0)
    }

    // MARK: the guard lifts

    @Test func guardLiftingWalksHomeAndResumesTheBehavior() throws {
        let (sprites, clock) = bed(1)
        defer { sprites.stop() }
        sync(sprites, model([runner("a", .active)]))
        #expect(sprites.isRoaming(at: 0))
        sprites.guardChanged(true)
        clock.advance(2)
        #expect(sprites.away == [0])
        sprites.guardChanged(false)
        #expect(sprites.entry(at: 0)?.chase?.state == .returning)
        #expect(sprites.entry(at: 0)?.leg == .home)
        // Clicks on the way are ordinary.
        #expect(sprites.chaseClick(index: 0) == true)
        endTrip(sprites, 0)
        #expect(sprites.entry(at: 0)?.chase?.state == .home)
        #expect(sprites.away.isEmpty)
        // Active again: roaming its own edges, counted as roaming, with the ordinary pointer look.
        #expect(sprites.isRoaming(at: 0))
        #expect(sprites.pointerCheckInterval == LauncherSprites.pointerCheck)
        sprites.guardChanged(true)
        #expect(sprites.entry(at: 0)?.leg == .run)
        sprites.guardChanged(true)
        #expect(sprites.entry(at: 0)?.chase?.state == .fleeing(dodgesLeft: 3))
    }

    @Test func nothingIsScheduledAfterTheChaseIsOver() throws {
        let (sprites, clock) = bed(1)
        defer { sprites.stop() }
        sync(sprites, model([runner("a")]))
        sprites.guardChanged(true)
        #expect(sprites.pointerCheckInterval == LauncherSprites.chasePointerCheck)
        sprites.guardChanged(false)
        endTrip(sprites, 0)
        #expect(sprites.pointerCheckInterval == nil)
        #expect(sprites.chaseTimerCount == 0)
        #expect(sprites.roamingCount == 0)
        clock.advance(10_000)
        #expect(sprites.clickFrames.isEmpty)
    }

    // MARK: the two-finger menu

    @Test func twoFingerMenuWorksMidChase() throws {
        let (sprites, clock) = bed(2)
        defer { sprites.stop() }
        sync(sprites, model([plain("a"), runner("b")]))
        sprites.guardChanged(true)
        clock.advance(3)
        // Dodge once too: the click area follows the hop.
        let f = try #require(sprites.clickFrames[1])
        sprites.pointer = { CGPoint(x: f.minX - 10, y: f.midY) }
        sprites.checkPointer()
        clock.advance(2)
        let live = try #require(sprites.clickFrames[1])
        #expect(live != f)
        let desk = DeskModel()
        desk.setFrames(in: .main) { $0.launcherFrames = [0: CGRect(x: 0, y: 0, width: 40, height: 40),
                                                         1: CGRect(x: 200, y: 0, width: 40, height: 40)] }
        desk.liveLauncherFrames[.main] = { sprites.clickFrames }
        var input = DeskElements.Input()
        input.placed = DeskLayout.placed("launcher:bl")
        input.launcherCount = 2
        input.launcherFrames = desk.hitFrames(in: .main).launcherFrames
        let hit = DeskHitTest.element(at: CGPoint(x: live.midX, y: live.midY), in: DeskElements.build(input))
        #expect(LauncherClick.index(of: hit) == 1)
        #expect(DeskHitTest.hasSharedMenu(hit))
        #expect(DeskPieceClicks.menuItem(try #require(hit).kind)?.title == "Launcher Settings…")
        #expect(DeskPieceClicks.menuItem(try #require(hit).kind)?.section == .launcher)
        #expect(hit?.key == "1")
        // Its old home frame is not where the button is any more.
        let stale = DeskHitTest.element(at: CGPoint(x: 220, y: 20), in: DeskElements.build(input))
        #expect(LauncherClick.index(of: stale) != 1)
    }

    // MARK: Reduce Motion

    private func missingTarget() -> LauncherButton { LauncherButton(kind: .app, macTarget: "com.example.nothing") }

    @Test func missingTargetAndReduceMotionLookDifferent() throws {
        let (sprites, _) = bed(3)
        defer { sprites.stop() }
        let m = model([missingTarget(), runner("b"), plain("c")])
        let missing = LauncherClick.missing(m, resolver: FakeResolver(), roots: [])
        #expect(missing == [0])
        sync(sprites, m, reduceMotion: true)
        // Guard off: ordinary buttons, no badge.
        #expect(sprites.shoes.isEmpty)
        sprites.guardChanged(true)
        // Guard on: the badge is on the chase, never on the missing target; and nothing runs.
        #expect(sprites.shoes == [1])
        #expect(sprites.shoes.isDisjoint(with: missing))
        #expect(sprites.away.isEmpty)
        #expect(sprites.roamingCount == 0)
        #expect(sprites.pointerCheckInterval == nil)
        #expect(sprites.entry(at: 1)?.chase == nil)
        let frame = try #require(sprites.entry(at: 1).flatMap { sprites.liveFrame($0) })
        let slot = surface(3).slots[1]!
        #expect(abs(frame.midX - slot.midX) < 0.5)
        // The badge is a real symbol.
        #expect(NSImage(systemSymbolName: LauncherShoeBadge.symbol, accessibilityDescription: nil) != nil)
        // Reduce Motion off: it runs instead, and wears no badge.
        sync(sprites, m)
        #expect(sprites.shoes.isEmpty)
        #expect(sprites.away == [1])
        sprites.guardChanged(false)
        sync(sprites, m, reduceMotion: true)
        #expect(sprites.shoes.isEmpty)
    }

    @Test func reduceMotionClicksAskThenOpen() {
        let (sprites, clock) = bed(1)
        defer { sprites.stop() }
        sync(sprites, model([runner("a")]), reduceMotion: true)
        // Guard off: ordinary.
        #expect(sprites.chaseClick(index: 0) == true)
        #expect(sprites.lines.isEmpty)
        sprites.guardChanged(true)
        #expect(sprites.chaseClick(index: 0) == false)
        #expect(sprites.lines[0] == "Ship first? Click again to open.")
        #expect(sprites.chaseTimerCount == 1)
        clock.advance(2)
        #expect(sprites.chaseClick(index: 0) == true)
        #expect(sprites.lines[0] == nil)
        #expect(sprites.chaseTimerCount == 0)
        // Slippery wants three, and the second ask reads "once more".
        sync(sprites, model([runner("a", .alive, level: 4)]), reduceMotion: true)
        #expect(sprites.chaseClick(index: 0) == false)
        #expect(sprites.chaseClick(index: 0) == false)
        #expect(sprites.lines[0] == "Ship first? Click once more to open.")
        #expect(sprites.chaseClick(index: 0) == true)
        // The line goes with the guard.
        #expect(sprites.chaseClick(index: 0) == false)
        sprites.guardChanged(false)
        #expect(sprites.lines.isEmpty)
        #expect(sprites.chaseTimerCount == 0)
    }

    // MARK: editing mid-chase

    @Test func removingAChasedButtonEndsItsChase() throws {
        let (sprites, clock) = bed(3)
        defer { sprites.stop() }
        let a = runner("a"), b = runner("b", .alive, level: 1), c = runner("c")
        sync(sprites, model([a, b, c]))
        sprites.guardChanged(true)
        clock.advance(2)
        // Tire b so it holds a timer.
        #expect(sprites.chaseClick(index: 1) == false)
        #expect(sprites.chaseTimerCount == 1)
        let first = try #require(sprites.clickFrames[0])
        let third = try #require(sprites.clickFrames[2])
        // Remove b: its layer, click area and timer go at once; the others keep running.
        sync(sprites, model([a, c]))
        #expect(sprites.actorCount == 2)
        #expect(sprites.container.sublayers?.count == 2)
        #expect(sprites.chaseTimerCount == 0)
        #expect(sprites.away == [0, 1])
        #expect(sprites.clickFrames.keys.sorted() == [0, 1])
        #expect(sprites.clickFrames[0] == first)
        #expect(abs((sprites.clickFrames[1]?.midX ?? -1) - third.midX) < 4)
        #expect(sprites.entry(at: 0)?.chase?.state == .fleeing(dodgesLeft: 3))
        #expect(sprites.entry(at: 1)?.chase?.state == .fleeing(dodgesLeft: 3))
        #expect(sprites.entry(at: 1)?.leg == .run)
        // Reordered: they follow their buttons and keep running.
        sync(sprites, model([c, a]))
        #expect(sprites.away == [0, 1])
        #expect(sprites.roamingCount == 2)
        #expect(sprites.entry(at: 0)?.leg == .run && sprites.entry(at: 1)?.leg == .run)
        // Runs away switched off for one: it is home at once and the other keeps its chase.
        var calmed = c
        calmed.runsAway = false
        sync(sprites, model([calmed, a]))
        #expect(sprites.away == [1])
        #expect(sprites.entry(at: 0)?.chase == nil)
        #expect(sprites.entry(at: 0)?.out == false)
        #expect(sprites.entry(at: 1)?.chase?.state == .fleeing(dodgesLeft: 3))
        #expect(sprites.clickFrames[0] == nil)
        #expect(sprites.clickFrames[1] != nil)
        // Its sprite gone altogether: no actor, no chase.
        var bare = a
        bare.sprite = nil
        bare.behavior = .still
        bare.runsAway = false
        sync(sprites, model([calmed, bare]))
        #expect(sprites.actorCount == 1)
        #expect(sprites.away.isEmpty)
        // Reduce Motion arriving ends every chase at once.
        sync(sprites, model([a, c]))
        sprites.guardChanged(true)
        #expect(sprites.away == [0, 1])
        sync(sprites, model([a, c]), reduceMotion: true)
        #expect(sprites.away.isEmpty)
        #expect(sprites.roamingCount == 0)
        #expect(sprites.shoes == [0, 1])
    }

    @Test func aPackThatDoesNotWalkNeverChases() {
        let (sprites, _) = bed(1)
        defer { sprites.stop() }
        sprites.sync(model: model([runner("a")]), packs: [pack("pixie", edges: false)], mood: nil, reduceMotion: false)
        sprites.guardChanged(true)
        #expect(sprites.away.isEmpty)
        #expect(sprites.entry(at: 0)?.chase == nil)
        // An ordinary button then: every click opens.
        #expect(sprites.chaseClick(index: 0) == nil)
    }

    // MARK: Settings

    private func settingsBed(hooks: @escaping () -> Bool = { true }) -> (LauncherSettingsModel, LauncherStore, () -> Void) {
        let defaults = MemoryDefaults()
        let store = LauncherStore(defaults: defaults)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("launcher-chase-settings-\(UUID().uuidString)")
        let catalog = LauncherSpriteCatalog(list: { [SpriteChoice(id: "pixie", name: "Pixie")] },
                                            sprite: { $0 == "pixie" ? self.pack().sprite : nil })
        let m = LauncherSettingsModel(store: store, defaults: defaults, images: LauncherImages(dir: dir),
                                      resolver: FakeResolver(), roots: [], designImages: { [] }, sprites: catalog, hooks: hooks)
        return (m, store, { try? FileManager.default.removeItem(at: dir) })
    }

    @Test func sliderHiddenWithoutRunsAway() {
        let (m, store, cleanup) = settingsBed(); defer { cleanup() }
        #expect(m.add(link: "https://example.test/a", label: nil))
        // No sprite: the switch is off, and turning it on does nothing.
        #expect(m.canRunAway(0) == false)
        m.setRunsAway(0, true)
        #expect(store.model.buttons[0].runsAway == false)
        #expect(m.showsCatchDifficulty(0) == false)
        // A sprite: the switch works, the slider shows only while it is on.
        m.setSprite(0, "pixie")
        #expect(m.canRunAway(0))
        #expect(m.showsCatchDifficulty(0) == false)
        m.setRunsAway(0, true)
        #expect(store.model.buttons[0].runsAway)
        #expect(m.showsCatchDifficulty(0))
        // Five steps, named; the default is Fair; out of range is clamped.
        #expect(m.catchName(0) == "Fair")
        m.setCatchLevel(0, 5)
        #expect(store.model.buttons[0].catchLevel == 5)
        #expect(m.catchName(0) == "Greased")
        m.setCatchLevel(0, 1)
        #expect(m.catchName(0) == "Pushover")
        m.setCatchLevel(0, 99)
        #expect(store.model.buttons[0].catchLevel == 5)
        m.setCatchLevel(0, -3)
        #expect(store.model.buttons[0].catchLevel == 1)
        // Off again: hidden; the step is kept for next time.
        m.setRunsAway(0, false)
        #expect(m.showsCatchDifficulty(0) == false)
        #expect(store.model.buttons[0].catchLevel == 1)
        // Dropping the sprite takes the switch with it.
        m.setRunsAway(0, true)
        m.setSprite(0, nil)
        #expect(store.model.buttons[0].runsAway == false)
        #expect(m.showsCatchDifficulty(0) == false)
        #expect(m.catchName(9) == "Fair")
        #expect(LauncherSettingsModel.runsAwayCaption == "While Claude Code works, it runs. Catch it to open it.")
    }

    @Test func hooksCaptionAppearsWhenHooksAreMissingAndIsCheckedOnAppear() {
        var installed = false
        var reads = 0
        let (m, _, cleanup) = settingsBed(hooks: { reads += 1; return installed }); defer { cleanup() }
        // Not read until the page appears.
        #expect(reads == 0)
        #expect(m.hooksCaption == nil)
        m.refreshHooks()
        #expect(reads == 1)
        #expect(m.hooksCaption == "Works best with the Claude Code hooks (Settings ▸ Claude Code).")
        installed = true
        m.refreshHooks()
        #expect(m.hooksCaption == nil)
        #expect(reads == 2)
    }

    // MARK: state.yaml

    @Test func snapshotGuardIsOnOffOnly() throws {
        let m = model([runner("secret-target"), plain("other")])
        let on = LauncherDebug(model: m, roaming: 1, guard: true)
        let off = LauncherDebug(model: m)
        #expect(on.guard && !off.guard)
        guard case .map(let pairs) = LauncherDebug.yaml(on) else { Issue.record("a map"); return }
        #expect(pairs.map(\.key) == ["buttons", "roaming", "guard"])
        #expect(pairs.map(\.value) == [.int(2), .int(1), .bool(true)])
        guard case .map(let offPairs) = LauncherDebug.yaml(off) else { Issue.record("a map"); return }
        #expect(offPairs.last?.value == .bool(false))
        let text = String(describing: LauncherDebug.yaml(on))
        #expect(!text.contains("example") && !text.contains("secret"))
    }
}
