import AppKit
import ImageIO
import Observation
import QuartzCore

/// What a Launcher button's sprite does (spec §6). Settings and the Desk read the same plan.
enum SpriteRole: Equatable {
    /// No sprite drawn: Still, or no sprite picked.
    case still
    /// Stands in its slot: sits, naps, cheers on hover, pops on a click.
    case alive
    /// Walks its pack's roam edges. `start` is where along the route it begins, 0 to under 1.
    case active(start: Double)
    /// Saved as Active, but three already roam: behaves as Alive.
    case aliveCapped
    /// Saved as Active, but its pack names no roam edges: behaves as Alive.
    case aliveNoEdges
    /// Wants a sprite whose pack isn't installed: the button draws its other art.
    case missingPack

    /// A sprite layer draws this button.
    var drawsSprite: Bool {
        switch self {
        case .alive, .active, .aliveCapped, .aliveNoEdges: true
        case .still, .missingPack: false
        }
    }

    var isActive: Bool { if case .active = self { true } else { false } }
}

/// Which buttons' sprites roam (pure): at most three, in button order, each starting at its own point of the route.
enum LauncherSpritePlan {
    static let maxActive = 3
    static let cappedNote = "Three can roam at once. This one stays home."
    static let noWalkNote = "This sprite doesn't walk."
    static let missingNote = "Sprite not installed."

    /// Where along the route the nth Active sprite starts: thirds, so no two begin within a quarter of each other.
    static func start(ordinal: Int) -> Double { Double(min(max(ordinal, 0), maxActive - 1)) / Double(maxActive) }

    static func plan(_ model: LauncherModel, packs: [WidgetPack]) -> [Int: SpriteRole] {
        plan(model) { id in packs.first { $0.packId == id }?.sprite }
    }

    /// `sprite` answers for an installed pack's sprite.json (nil when it is not installed).
    static func plan(_ model: LauncherModel, sprite lookup: (String) -> CompanionSprite?) -> [Int: SpriteRole] {
        var out: [Int: SpriteRole] = [:]
        var actives = 0
        for (i, button) in model.buttons.enumerated() {
            guard let id = button.sprite, button.behavior != .still else { out[i] = .still; continue }
            guard let sprite = lookup(id) else { out[i] = .missingPack; continue }
            switch button.behavior {
            case .still: out[i] = .still
            case .alive: out[i] = .alive
            case .active:
                if !sprite.declaresEdges {
                    out[i] = .aliveNoEdges
                } else if actives >= maxActive {
                    out[i] = .aliveCapped
                } else {
                    out[i] = .active(start: start(ordinal: actives))
                    actives += 1
                }
            }
        }
        return out
    }

    /// The line Settings says under a button's Behavior, verbatim; nil when there is nothing to say.
    static func note(for role: SpriteRole) -> String? {
        switch role {
        case .aliveCapped: cappedNote
        case .aliveNoEdges: noWalkNote
        case .missingPack: missingNote
        case .still, .alive, .active: nil
        }
    }
}

/// Which animation a Launcher sprite plays (pure).
enum LauncherSpritePose {
    /// Idle this long and an Alive sprite naps (the shared IdleClock).
    static let napAfter: TimeInterval = 20 * 60

    /// Standing still: `nap` after twenty idle minutes, else `sit`, or the companion's mood animation while
    /// the companion runs (`mood` is nil when it doesn't, and launcher sprites then stay content).
    static func resting(_ sprite: CompanionSprite, mood: CompanionMood?, idleSeconds: TimeInterval) -> String {
        if idleSeconds >= napAfter, !sprite.frames("nap").isEmpty { return "nap" }
        guard let mood, let name = sprite.moods[mood], !sprite.frames(name).isEmpty else { return "sit" }
        return name
    }

    /// A click plays `pop` as the app opens, else `cheer`.
    static func click(_ sprite: CompanionSprite) -> String { sprite.frames("pop").isEmpty ? "cheer" : "pop" }
}

/// An installed sprite pack Settings offers.
struct SpriteChoice: Equatable {
    let id: String
    let name: String
}

/// What Settings and the plan ask about installed sprite packs: the list, and a pack's sprite.json.
struct LauncherSpriteCatalog {
    var list: () -> [SpriteChoice]
    var sprite: (String) -> CompanionSprite?

    static func installed(in store: WidgetStore = .shared) -> LauncherSpriteCatalog {
        LauncherSpriteCatalog(
            list: { store.installed(ofKind: "sprite").map { SpriteChoice(id: $0.row.id, name: $0.info.name) } },
            sprite: { id in
                guard WidgetStore.isSafeId(id), store.readInfo(id)?.kind == "sprite",
                      let data = try? Data(contentsOf: store.packDir(id).appendingPathComponent("sprite.json"))
                else { return nil }
                return CompanionSprite.parse(data)
            })
    }
}

/// Loads installed sprite packs to draw: the first stage's sheet (a launcher has no growth of its own).
enum LauncherPackLoader {
    static func load(ids: [String], store: WidgetStore = .shared) -> [WidgetPack] {
        let catalog = LauncherSpriteCatalog.installed(in: store)
        var out: [WidgetPack] = []
        for id in ids where !out.contains(where: { $0.packId == id }) {
            guard let sprite = catalog.sprite(id) else { continue }
            let stage = sprite.stage(at: 0)
            let url = CompanionSheet.drawnFile(store: store, packId: id, stage: stage)
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
            out.append(WidgetPack(packId: id, sprite: sprite, stage: stage, sheet: image))
        }
        return out
    }
}

/// The Launcher's sprite buttons (spec §6): one `SpriteActor` per Alive or Active button, in one container layer the
/// piece hosts. No brain runs here: the mood is the companion's, handed in while it runs, else content.
///
/// Idle cost: frames and walks are the render server's (SpriteActor). The only timers are each Active
/// sprite's walk/rest boundary (the actor's), one 250 ms pointer check that exists only while an Active sprite
/// walks, a short one-shot timer after a hover or a click, and the shared IdleClock subscription. With no sprite
/// button there is no actor, timer, subscription or observer. Main thread only.
///
/// Part 3 (spec §7): a button that runs away has its own `LauncherChase`, run by the extension in
/// LauncherChaseDriver.swift. A chased sprite leaves its slot and is then read like an Active one: its click area is
/// where it stands now. Runners do not count toward the three that roam (they only run while the guard is on).
@Observable
final class LauncherSprites {
    /// Where the piece's sprites live, in the window they draw in.
    struct Surface: Equatable {
        /// The roam area, y down in window points (CompanionRoom.area).
        var area: CGRect
        var windowHeight: Double
        /// The hosting view's origin in window base coordinates (y up).
        var viewOrigin: CGPoint
        /// Each button's art rectangle in window base coordinates (y up).
        var slots: [Int: CGRect]
    }

    /// How often a walking sprite looks for the pointer (`checkPointer`).
    static let pointerCheck: TimeInterval = 0.25
    /// The same look while a runs-away sprite is fleeing: a flick of the pointer crosses its reach in less than a
    /// quarter second, so the dodge would never fire.
    static let chasePointerCheck: TimeInterval = 0.1

    /// The Active sprites' click areas now, y down in the window's points (the Desk's frames), by button index: where
    /// the render server shows each one, at home or mid-walk. The Desk reads them when it hit-tests
    /// (DeskModel.liveLauncherFrames); nothing is pushed while they walk, which cost a mouse-through pass per move.
    var clickFrames: [Int: CGRect] {
        guard let s = surface else { return [:] }
        var out: [Int: CGRect] = [:]
        for e in entries where e.role.isActive || e.out {
            guard let r = s.slots[e.index] else { continue }
            let f = e.actor.presentationFrame
            out[e.index] = CGRect(x: r.minX + f.minX, y: s.windowHeight - (r.minY + f.minY + f.height),
                                  width: f.width, height: f.height)
        }
        return out
    }
    /// What the last sync planned, by button index.
    private(set) var roles: [Int: SpriteRole] = [:]
    /// The buttons whose runs-away sprite is out of its slot (the slot draws nothing and takes no click).
    var away: Set<Int> = []
    /// Reduce Motion with the guard on: the runs-away buttons that wear the shoe badge and sit at half opacity.
    var shoes: Set<Int> = []
    /// The line under a button for a few seconds (Reduce Motion's "Ship first?" asks), by button index.
    var lines: [Int: String] = [:]
    /// The shared guard, handed in by the piece (`guardChanged`).
    var guardOn = false

    /// The layer the hosting view adds: the actors' layers are its sublayers.
    @ObservationIgnored let container = CALayer()

    /// Re-runs the Desk's mouse-through pass (DeskModel.onHitAreasChange): the pointer is near a walking sprite.
    @ObservationIgnored var poke: (() -> Void)?
    /// The sprites within the close watch's reach of the pointer at the last check (DeskPointerWatch.reach): a poke
    /// goes out only when this changes, so a sprite that walks under a still pointer takes the click.
    @ObservationIgnored private var nearPointer: Set<Int> = []
    /// The pointer in `clickFrames`' space (y down, the window's points), nil when it is not on this window.
    @ObservationIgnored var pointer: (() -> CGPoint?)?
    /// The companion's mood while it runs, nil while it doesn't; read on each idle tick.
    @ObservationIgnored var moodSource: (() -> CompanionMood?)?
    @ObservationIgnored var reduceMotionSource: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    @ObservationIgnored var idleClock: IdleClock?
    @ObservationIgnored var loadPacks: ([String]) -> [WidgetPack] = { LauncherPackLoader.load(ids: $0) }
    @ObservationIgnored var surface: Surface? {
        didSet { if surface != oldValue { surfaceChanged() } }
    }

    /// The chase's monotonic clock (LauncherGuardMonitor's); tests inject one.
    @ObservationIgnored var chaseClock: () -> TimeInterval = { LauncherGuardMonitor.monotonicNow() }
    @ObservationIgnored var reduceChases: [String: ReduceMotionChase] = [:]
    @ObservationIgnored var lineTimers: [Int: Timer] = [:]

    @ObservationIgnored let clock: () -> Date
    @ObservationIgnored var entries: [Entry] = []
    @ObservationIgnored var model = LauncherModel.empty
    @ObservationIgnored private var packs: [WidgetPack] = []
    @ObservationIgnored private var cache: [String: WidgetPack] = [:]
    @ObservationIgnored private var mood: CompanionMood?
    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored private var idleSeconds: TimeInterval = 0
    @ObservationIgnored var paused = false
    @ObservationIgnored private var clickTimer: Timer?
    @ObservationIgnored private var idleToken: IdleClock.Token?
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    @ObservationIgnored static let live = NSHashTable<LauncherSprites>.weakObjects()

    struct PlayKey: Equatable {
        let animation: String
        let once: Bool
        let fps: Int
    }

    /// One button's sprite. The identity is what the button opens and shows, not where it sits, so removing or
    /// moving a neighbour leaves it walking.
    final class Entry {
        var index: Int
        let identity: String
        var role: SpriteRole
        var pack: WidgetPack
        let actor: SpriteActor
        var key: PlayKey?
        var animation: String?
        var shot: (animation: String, until: Date)?
        var shotTimer: Timer?
        var shotLeft: TimeInterval?
        /// The art rectangle it was last laid out in.
        var slot: CGRect?
        /// Runs-away buttons only: this button's own chase, what the actor is doing for it, and whether the sprite is
        /// out of its slot.
        var chase: LauncherChase?
        var leg: ChaseLeg = .none
        var out = false
        var chaseTimer: Timer?

        init(index: Int, identity: String, role: SpriteRole, pack: WidgetPack, actor: SpriteActor) {
            self.index = index; self.identity = identity; self.role = role; self.pack = pack; self.actor = actor
        }
    }

    init(now: @escaping () -> Date = Date.init) {
        clock = now
        container.masksToBounds = false
        Self.live.add(self)
    }

    deinit { shutDown() }

    // MARK: Questions

    var actorCount: Int { entries.count }
    var roamingCount: Int { entries.filter { ($0.role.isActive || $0.out) && $0.actor.isRoaming }.count }
    /// Chase timers pending (nap ends, calm ends): none unless a chase is tired or calm.
    var chaseTimerCount: Int { entries.filter { $0.chaseTimer != nil }.count + lineTimers.count }
    /// Active sprites walking or resting on a roam, across every Launcher piece (state.yaml).
    static var totalRoaming: Int { live.allObjects.reduce(0) { $0 + $1.roamingCount } }
    var pointerCheckInterval: TimeInterval? { clickTimer?.timeInterval }
    var observerCount: Int { observers.count }
    /// Nothing drawn and nothing running.
    var isDormant: Bool {
        entries.isEmpty && clickTimer == nil && idleToken == nil && observers.isEmpty
            && (container.sublayers?.isEmpty ?? true) && clickFrames.isEmpty && chaseTimerCount == 0
    }

    func animation(at index: Int) -> String? { entry(at: index)?.animation }
    func fps(at index: Int) -> Int? { entry(at: index)?.actor.fps }
    func isRoaming(at index: Int) -> Bool { entry(at: index)?.actor.isRoaming == true }
    func isPlayingOnce(at index: Int) -> Bool { entry(at: index)?.key?.once == true }
    func entry(at index: Int) -> Entry? { entries.first { $0.index == index } }

    // MARK: Sync

    /// Reads the model and loads what its sprite buttons name (the pack list is cached until the packs change).
    func update(model: LauncherModel, mood: CompanionMood?, reduceMotion: Bool) {
        let wanted = Self.wantedPacks(model)
        for id in wanted where cache[id] == nil {
            for pack in loadPacks([id]) { cache[pack.packId] = pack }
        }
        sync(model: model, packs: wanted.compactMap { cache[$0] }, mood: mood, reduceMotion: reduceMotion)
    }

    /// The pack ids the buttons that want a sprite name: those that draw one, and those that run away (a Still one
    /// draws its sprite only while it runs).
    static func wantedPacks(_ model: LauncherModel) -> [String] {
        var out: [String] = []
        for b in model.buttons {
            if let id = b.sprite, b.behavior != .still || b.runsAway, !out.contains(id) { out.append(id) }
        }
        return out
    }

    /// A button that runs away while the guard is on: it asks for a sprite, whatever its behavior.
    static func isRunner(_ b: LauncherButton) -> Bool { b.runsAway && b.sprite != nil }

    /// Brings the actors in line with the buttons: new ones made, gone ones torn down at once, the rest kept as
    /// they are, wherever they have walked to.
    func sync(model: LauncherModel, packs: [WidgetPack], mood: CompanionMood?, reduceMotion: Bool) {
        self.packs = packs
        self.mood = mood
        self.reduceMotion = reduceMotion
        if model != self.model { clearLines() }
        self.model = model
        let plan = LauncherSpritePlan.plan(model, packs: packs)
        if plan != roles { roles = plan }
        setObservers(on: !Self.wantedPacks(model).isEmpty)

        var free = entries
        var next: [Entry] = []
        for (i, button) in model.buttons.enumerated() {
            let role = plan[i] ?? .still
            guard role.drawsSprite || Self.isRunner(button),
                  let pack = packs.first(where: { $0.packId == button.sprite }) else { continue }
            let id = Self.identity(button)
            if let k = free.firstIndex(where: { $0.identity == id }) {
                let kept = free.remove(at: k)
                kept.index = i
                kept.role = role
                if kept.pack.packId != pack.packId || kept.pack.sheet !== pack.sheet || kept.pack.stage != pack.stage {
                    kept.pack = pack
                    kept.actor.setPack(pack)
                    kept.key = nil
                }
                next.append(kept)
            } else {
                next.append(make(index: i, identity: id, role: role, pack: pack))
            }
        }
        for gone in free { discard(gone) }
        entries = next
        setIdle(on: entries.contains { $0.role.drawsSprite })
        for e in entries { applyVisibility(e); place(e); applyRoam(e); refreshPose(e) }
        for e in entries { configureChase(e) }
        publishChase()
        settle()
    }

    /// A runs-away button's catch step is part of who it is: a new step is a new chase, started fresh.
    static func identity(_ b: LauncherButton) -> String {
        var parts = [b.kind.rawValue, b.target ?? "", b.macTarget ?? "", b.sprite ?? "", b.behavior.rawValue]
        if b.runsAway { parts.append("ra\(CatchDifficulty.level(b.catchLevel).level)") }
        return parts.joined(separator: "|")
    }

    /// Everything away: no actor, timer, subscription or observer.
    func stop() {
        shutDown()
        roles = [:]
    }

    private func shutDown() {
        for e in entries { discard(e) }
        entries = []
        clearLines()
        if !away.isEmpty { away = [] }
        if !shoes.isEmpty { shoes = [] }
        setIdle(on: false)
        setObservers(on: false)
        clickTimer?.invalidate(); clickTimer = nil
        container.removeFromSuperlayer()
    }

    private func surfaceChanged() {
        for e in entries { place(e); e.actor.forgetPath() }
    }

    // MARK: Actors

    private func make(index: Int, identity: String, role: SpriteRole, pack: WidgetPack) -> Entry {
        let size = slot(index)?.size ?? CGSize(width: 96, height: 96)
        let actor = SpriteActor(pack: pack, fitTo: size, now: clock)
        let entry = Entry(index: index, identity: identity, role: role, pack: pack, actor: actor)
        container.addSublayer(actor.layer)
        actor.geometry = { [weak self, weak entry] in
            guard let self, let entry, let s = self.surface, let r = s.slots[entry.index] else { return nil }
            return SpriteSpace(viewFrame: r, windowHeight: s.windowHeight)
        }
        actor.onBoundary = { [weak self, weak entry] in
            guard let self, let entry else { return }
            if entry.leg != .none { self.legEnded(entry); return }
            self.applyRoam(entry)
            self.refreshPose(entry)
            self.settle()
        }
        if paused { actor.pause() }
        return entry
    }

    private func discard(_ e: Entry) {
        e.chaseTimer?.invalidate(); e.chaseTimer = nil
        e.chase = nil
        e.shotTimer?.invalidate(); e.shotTimer = nil
        e.actor.tearDown()
    }

    private func slot(_ index: Int) -> CGRect? { surface?.slots[index] }

    /// The actor stands in its slot (the host's local coordinates, y up) at the slot's size.
    /// A roaming sprite whose slot moved (its button was reordered, a neighbour removed) stops where it stands
    /// and walks on from there: its walk is drawn relative to the slot it was started in.
    private func place(_ e: Entry) {
        guard let s = surface, let r = s.slots[e.index] else { return }
        var standing: CompanionSpot?
        if let was = e.slot, was != r, e.actor.isRoaming || e.out {
            // A chased sprite is read in the slot it was drawn in, and stands again in the new one.
            if e.out { standing = spot(of: e, in: was) }
            e.actor.stopRoaming(commit: true)
            e.key = nil
        }
        e.slot = r
        e.actor.fit(to: r.size)
        e.actor.layout(in: CGRect(origin: .zero, size: r.size))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        e.actor.layer.frame = r.offsetBy(dx: -s.viewOrigin.x, dy: -s.viewOrigin.y)
        CATransaction.commit()
        if let standing {
            e.actor.stand(at: standing)
            e.leg = e.leg == .nap ? .nap : .none
        }
    }

    // MARK: Roaming

    /// Starts or stops the walk to match what is allowed now: an Active sprite, motion allowed, a mood that
    /// isn't asleep (the companion's own rule), and a place to walk.
    func applyRoam(_ e: Entry) {
        guard !e.out else { return }
        guard e.role.isActive else {
            e.actor.stopRoaming(commit: true)
            e.actor.goHome()
            return
        }
        let allowed = CompanionRoamer.allowed(reduceMotion: reduceMotion, mood: mood ?? .content, triggerPlaying: false)
        guard allowed else {
            e.actor.stopRoaming(commit: true)
            if reduceMotion { e.actor.goHome() }
            return
        }
        guard !e.actor.isRoaming, !paused, case .active(let start) = e.role, let s = surface, s.slots[e.index] != nil else { return }
        let size = e.actor.fittedSize
        guard let path = CompanionPath.build(edges: e.pack.sprite.edges, area: s.area, spriteWidth: size.width,
                                             spriteHeight: size.height) else { return }
        e.actor.roam(path: path, startAt: start * path.length, speed: e.pack.sprite.speedPxPerSecond)
        e.key = nil
    }

    /// The pointer check runs while something walks.
    func settle() {
        let moving = !paused && entries.contains { ($0.role.isActive || $0.out) && $0.actor.isWalking }
        let interval = entries.contains { $0.isRunningAway } ? Self.chasePointerCheck : Self.pointerCheck
        if moving, clickTimer?.timeInterval != interval {
            clickTimer?.invalidate()
            let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.checkPointer() }
            t.tolerance = interval / 4
            RunLoop.main.add(t, forMode: .common)
            clickTimer = t
        } else if !moving {
            clickTimer?.invalidate(); clickTimer = nil
        }
    }

    /// Pokes the Desk while the pointer is near a walking sprite, so one that walks under a still pointer takes the
    /// click (a moving pointer runs the Desk's pass itself). Nowhere near, it does nothing: one pointer read.
    func checkPointer() {
        guard let at = pointer?() else {
            if !nearPointer.isEmpty { nearPointer = []; poke?() }
            return
        }
        // Poke only when a sprite comes within the close watch's reach of the pointer or leaves it: the poke starts
        // (or lets go of) DeskController's close watch, which follows the sprite from there. Poking on every check
        // re-ran the whole mouse-through pass four to ten times a second while a sprite passed a resting pointer.
        let near = Set(clickFrames.filter { Self.near(at, $0.value) }.keys)
        if near != nearPointer {
            nearPointer = near
            poke?()
        }
        dodgeCheck(at)
    }

    private static func near(_ point: CGPoint, _ rect: CGRect) -> Bool {
        rect.insetBy(dx: -DeskPointerWatch.reach, dy: -DeskPointerWatch.reach).contains(point)
    }

    // MARK: Drawing

    func refreshPose(_ e: Entry) {
        // A runs-away sprite that is home and not drawn plays nothing.
        if e.actor.layer.isHidden { e.key = nil; return }
        let now = clock()
        if let shot = e.shot, shot.until <= now { e.shot = nil }
        let sprite = e.pack.sprite
        let fps = CompanionAnimator.fps(for: sprite, reduceMotion: reduceMotion)
        let name: String
        var once = false
        if let shot = e.shot {
            name = shot.animation
            once = true
        } else if e.leg == .nap, !sprite.frames("nap").isEmpty {
            name = "nap"
        } else if e.actor.isWalking, mood != .exhausted || e.out, !sprite.frames(CompanionSprite.walk).isEmpty {
            name = CompanionSprite.walk
        } else {
            name = LauncherSpritePose.resting(sprite, mood: mood, idleSeconds: idleSeconds)
        }
        let key = PlayKey(animation: name, once: once, fps: fps)
        guard key != e.key else { return }
        e.key = key
        e.animation = name
        e.actor.fps = fps
        e.actor.play(name, once: once)
    }

    /// A hover or a click: the animation plays once, then the sprite goes back to what it was doing.
    private func playOnce(_ e: Entry, _ animation: String) {
        guard !paused, !e.role.isActive, !e.actor.isRoaming, !e.out else { return }
        let frames = e.pack.sprite.frames(animation).count
        guard frames > 0 else { return }
        let fps = CompanionAnimator.fps(for: e.pack.sprite, reduceMotion: reduceMotion)
        let length = Double(frames) / Double(max(1, fps))
        e.shot = (animation, clock().addingTimeInterval(length))
        e.key = nil
        refreshPose(e)
        e.shotTimer?.invalidate()
        arm(e, after: length + 0.02)
    }

    private func arm(_ e: Entry, after seconds: TimeInterval) {
        let t = Timer(timeInterval: seconds, repeats: false) { [weak self, weak e] _ in
            guard let self, let e else { return }
            e.shotTimer = nil
            e.shot = nil
            e.key = nil
            self.refreshPose(e)
        }
        RunLoop.main.add(t, forMode: .common)
        e.shotTimer = t
    }

    /// The pointer came onto an Alive button: the sprite cheers, once.
    func hover(_ index: Int) {
        guard let e = entry(at: index), e.shot == nil else { return }
        playOnce(e, "cheer")
    }

    /// A button was clicked: an Alive sprite pops as its app opens.
    func clicked(_ index: Int) {
        guard let e = entry(at: index) else { return }
        playOnce(e, LauncherSpritePose.click(e.pack.sprite))
    }

    // MARK: Time

    /// Out of sight (DeskModel.motionPaused, the companion's own flag): everything holds.
    func setPaused(_ value: Bool) {
        guard value != paused else { return }
        paused = value
        let now = clock()
        for e in entries {
            if value {
                e.actor.pause()
                if let t = e.shotTimer { e.shotLeft = max(0.05, t.fireDate.timeIntervalSince(now)) }
                e.shotTimer?.invalidate(); e.shotTimer = nil
            } else {
                e.actor.resume()
                if let left = e.shotLeft { arm(e, after: left) }
                e.shotLeft = nil
                applyRoam(e)
                refreshPose(e)
                reconcile(e)
            }
        }
        settle()
    }

    /// The shared idle clock's reading (every 15 s): naps, and the companion's mood.
    func idle(_ seconds: TimeInterval) {
        idleSeconds = seconds
        if let moodSource { mood = moodSource() }
        guard !paused else { return }
        for e in entries { applyRoam(e); refreshPose(e) }
        settle()
    }

    private func setIdle(on: Bool) {
        if on, idleToken == nil {
            let clock = idleClock ?? MainActor.assumeIsolated { IdleClock.shared }
            idleClock = clock
            idleToken = MainActor.assumeIsolated {
                clock.subscribe(every: 15) { [weak self] seconds in self?.idle(seconds) }
            }
        } else if !on, let token = idleToken {
            let clock = idleClock ?? MainActor.assumeIsolated { IdleClock.shared }
            MainActor.assumeIsolated { clock.unsubscribe(token) }
            idleToken = nil
        }
    }

    private func setObservers(on: Bool) {
        if on, observers.isEmpty {
            let ws = NSWorkspace.shared.notificationCenter
            observers.append((ws, ws.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                                                 object: nil, queue: .main) { [weak self] _ in self?.reduceMotionChanged() }))
            let nc = NotificationCenter.default
            observers.append((nc, nc.addObserver(forName: .widgetPacksDidChange, object: nil,
                                                 queue: .main) { [weak self] _ in self?.packsChanged() }))
        } else if !on {
            for (center, token) in observers { center.removeObserver(token) }
            observers = []
        }
    }

    private func reduceMotionChanged() {
        update(model: model, mood: mood, reduceMotion: reduceMotionSource())
    }

    private func packsChanged() {
        cache = [:]
        update(model: model, mood: mood, reduceMotion: reduceMotion)
    }
}
