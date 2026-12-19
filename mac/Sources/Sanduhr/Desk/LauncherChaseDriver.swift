import AppKit
import QuartzCore

/// What the actor is doing for a runs-away button's chase.
enum ChaseLeg: Equatable {
    case none
    /// Running the route (leaving its slot, or on to the other end).
    case run
    /// One dodge: a hop along the route away from the pointer.
    case hop
    /// Napping where it stands (tired).
    case nap
    /// Walking back to its slot (a catch, or the guard lifted).
    case home
}

extension LauncherSprites.Entry {
    /// Fleeing and on the move: the pointer check looks for a dodge.
    var isRunningAway: Bool {
        if case .fleeing = chase?.state { return leg == .run || leg == .hop }
        return false
    }
}

/// The chase's route arithmetic (pure): where a hop lands, and a trip as even-in-time spots for the actor.
enum LauncherChaseRoute {
    /// Where along the route (0 to `length`) a dodge from `pointer` lands: away from it by `hop` of the roam area's
    /// width, or the route's end. A sprite already at that end hops the other way, so a dodge always moves.
    static func hopTarget(at position: Double, pointer: Double, hop: Double, areaWidth: Double, length: Double) -> Double {
        let distance = hop * areaWidth
        var direction: Double = position >= pointer ? 1 : -1
        var target = min(max(position + direction * distance, 0), length)
        if abs(target - position) < 1 {
            direction = -direction
            target = min(max(position + direction * distance, 0), length)
        }
        return target
    }

    /// The trip from `start` onto the route, along it to `target`, and on to `home` when there is one (window points,
    /// y down).
    static func polyline(from start: CGPoint, path: CompanionPath, to target: Double, home: CGPoint?) -> [CGPoint] {
        var points = [start]
        let begin = path.nearest(Double(start.x), Double(start.y))
        let on = path.at(begin)
        let onPoint = CGPoint(x: on.x, y: on.y)
        if hypot(onPoint.x - start.x, onPoint.y - start.y) > 1 { points.append(onPoint) }
        let span = target - begin
        let steps = max(1, Int(abs(span) / 8))
        for k in 1...steps {
            let spot = path.at(begin + span * Double(k) / Double(steps))
            points.append(CGPoint(x: spot.x, y: spot.y))
        }
        if let home { points.append(home) }
        return points
    }

    /// The polyline as spots evenly spaced in time at `speed` points a second, facing the way each step goes. Nil when
    /// it goes nowhere.
    static func spots(along points: [CGPoint], speed: Double) -> (spots: [CompanionSpot], duration: TimeInterval)? {
        guard points.count > 1, speed > 0 else { return nil }
        var lengths: [Double] = []
        for (a, b) in zip(points, points.dropFirst()) { lengths.append(hypot(b.x - a.x, b.y - a.y)) }
        let total = lengths.reduce(0, +)
        guard total >= 1 else { return nil }
        let duration = total / speed
        let count = max(2, Int(duration / CompanionRoamMath.sampleEvery))
        var out: [CompanionSpot] = []
        var facingLeft = false
        var segment = 0
        var before = 0.0
        for k in 0...count {
            let at = total * Double(k) / Double(count)
            while segment < lengths.count - 1, at > before + lengths[segment] {
                before += lengths[segment]
                segment += 1
            }
            let a = points[segment], b = points[segment + 1]
            let f = lengths[segment] <= 0 ? 0 : min(max((at - before) / lengths[segment], 0), 1)
            let dx = Double(b.x - a.x)
            if dx < -0.01 { facingLeft = true } else if dx > 0.01 { facingLeft = false }
            out.append(CompanionSpot(x: Double(a.x) + dx * f, y: Double(a.y) + Double(b.y - a.y) * f,
                                     facingLeft: facingLeft, edge: .bottom))
        }
        return (out, duration)
    }
}

/// The chase on the Desk (spec §7): each runs-away button's own `LauncherChase` drives its actor. Idle cost: a chase
/// that is home or calm schedules nothing; a tired one holds one timer to the end of its nap, a calm one to the end of
/// its calm. The pointer look is the walking sprites' own (`settle`), faster only while a chase is fleeing.
extension LauncherSprites {
    // MARK: The guard

    /// The shared guard flipped (the piece observes LauncherGuardMonitor and hands it in).
    func guardChanged(_ on: Bool) {
        guard on != guardOn else { return }
        guardOn = on
        let now = chaseClock()
        for e in entries where e.chase != nil {
            e.chase?.guardChanged(on: on, at: now)
            reconcile(e)
        }
        if !on { clearLines() }
        publishChase()
        settle()
    }

    // MARK: Which buttons chase

    /// Gives a runs-away button its chase (and a button that stopped running away loses it at once).
    func configureChase(_ e: Entry) {
        guard model.buttons.indices.contains(e.index) else { return }
        let button = model.buttons[e.index]
        let runs = Self.isRunner(button) && !reduceMotion && e.pack.sprite.declaresEdges
        if runs {
            if e.chase == nil {
                var chase = LauncherChase(difficulty: .level(button.catchLevel))
                chase.guardChanged(on: guardOn, at: chaseClock())
                e.chase = chase
            }
            reconcile(e)
        } else if e.chase != nil {
            endChase(e)
        }
    }

    /// The chase ends at once: the sprite is home again and the button is an ordinary one.
    func endChase(_ e: Entry) {
        e.chaseTimer?.invalidate(); e.chaseTimer = nil
        e.chase = nil
        if e.out { snapHome(e) }
        e.leg = .none
        applyVisibility(e)
    }

    /// Publishes what the view reads: which slots are vacant, which buttons wear the shoe.
    func publishChase() {
        let out = Set(entries.filter(\.out).map(\.index))
        if out != away { away = out }
        var wearing: Set<Int> = []
        if reduceMotion, guardOn {
            for (i, b) in model.buttons.enumerated() where Self.isRunner(b) { wearing.insert(i) }
        }
        if wearing != shoes { shoes = wearing }
    }

    /// A runs-away sprite that is home and not drawn has its layer hidden; out, or drawn, it shows.
    func applyVisibility(_ e: Entry) {
        let visible = e.role.drawsSprite || e.out
        guard e.actor.layer.isHidden == visible else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        e.actor.layer.isHidden = !visible
        CATransaction.commit()
        e.key = nil
    }

    // MARK: The state, in the actor

    /// Brings the actor in line with the chase's state. Every entry point (guard, timer, trip end, click) ends here.
    func reconcile(_ e: Entry) {
        guard e.chase != nil else { return }
        e.chase?.tick(at: chaseClock())
        guard let state = e.chase?.state else { return }
        switch state {
        case .fleeing:
            if e.leg != .run, e.leg != .hop { startRun(e) }
        case .tired:
            // A hop that used the last dodge finishes, then the nap starts where it lands (legEnded).
            if e.leg != .hop, e.leg != .nap { nap(e) }
        case .calm, .returning:
            if e.out {
                if e.leg != .home { startHome(e) }
            } else if state == .returning {
                e.chase?.arrivedHome()
            }
        case .home:
            if e.out { snapHome(e) }
        }
        armChaseTimer(e)
    }

    /// The one timer: the end of a nap or of a calm. Nothing else is scheduled.
    private func armChaseTimer(_ e: Entry) {
        e.chaseTimer?.invalidate(); e.chaseTimer = nil
        let until: TimeInterval
        switch e.chase?.state {
        case .tired(let u)?: until = u
        case .calm(let u)?: until = u
        default: return
        }
        let t = Timer(timeInterval: max(0.05, until - chaseClock()), repeats: false) { [weak self, weak e] _ in
            guard let self, let e else { return }
            e.chaseTimer = nil
            self.reconcile(e)
        }
        RunLoop.main.add(t, forMode: .common)
        e.chaseTimer = t
    }

    private func nap(_ e: Entry) {
        e.actor.stopRoaming(commit: true)
        e.leg = .nap
        e.key = nil
        refreshPose(e)
        settle()
    }

    private func startRun(_ e: Entry) {
        guard !paused else { return }
        guard let path = route(e), let from = spot(of: e), let difficulty = e.chase?.difficulty else {
            if surface != nil { endChase(e) }
            return
        }
        let here = path.nearest(from.x, from.y)
        var target = here < path.length / 2 ? path.length : 0
        if abs(target - here) < 1 { target = path.length - target }
        begin(e, path: path, from: from, to: target, home: nil,
              speed: difficulty.runSpeed * e.pack.sprite.speedPxPerSecond, leg: .run)
    }

    private func startHop(_ e: Entry, from pointer: CGPoint) {
        guard let path = route(e), let from = spot(of: e), let difficulty = e.chase?.difficulty, let area = surface?.area else {
            reconcile(e)
            return
        }
        let here = path.nearest(from.x, from.y)
        let there = path.nearest(Double(pointer.x), Double(pointer.y))
        let target = LauncherChaseRoute.hopTarget(at: here, pointer: there, hop: difficulty.hop,
                                                  areaWidth: Double(area.width), length: path.length)
        begin(e, path: path, from: from, to: target, home: nil,
              speed: difficulty.runSpeed * e.pack.sprite.speedPxPerSecond, leg: .hop)
    }

    private func startHome(_ e: Entry) {
        guard !paused else { return }
        guard let path = route(e), let from = spot(of: e), let home = e.actor.homePoint(),
              let difficulty = e.chase?.difficulty else {
            snapHome(e)
            return
        }
        let target = path.nearest(Double(home.x), Double(home.y))
        begin(e, path: path, from: from, to: target, home: home,
              speed: difficulty.runSpeed * e.pack.sprite.speedPxPerSecond, leg: .home)
    }

    /// Sets the actor off on one trip. A trip that goes nowhere ends at once.
    private func begin(_ e: Entry, path: CompanionPath, from: CompanionSpot, to target: Double, home: CGPoint?,
                       speed: Double, leg: ChaseLeg) {
        if e.actor.isRoaming { e.actor.stopRoaming(commit: true) }
        let line = LauncherChaseRoute.polyline(from: CGPoint(x: from.x, y: from.y), path: path, to: target, home: home)
        e.out = true
        e.leg = leg
        applyVisibility(e)
        guard let trip = LauncherChaseRoute.spots(along: line, speed: speed) else {
            // Nowhere to go. A walk home that is already there has arrived; a run or a hop just stands.
            e.leg = .none
            if leg == .home { arrivedHome(e) }
            return
        }
        e.actor.travel(spots: trip.spots, duration: trip.duration)
        e.key = nil
        refreshPose(e)
        publishChase()
        settle()
    }

    /// A trip ran its course: the next step of the chase.
    func legEnded(_ e: Entry) {
        let ended = e.leg
        e.leg = .none
        switch ended {
        case .home: arrivedHome(e)
        case .run, .hop: reconcile(e)
        case .none, .nap: break
        }
        e.key = nil
        refreshPose(e)
        settle()
    }

    private func arrivedHome(_ e: Entry) {
        landHome(e)
        e.chase?.arrivedHome()
        reconcile(e)
    }

    /// The sprite is back in its slot, facing right, and takes up its own behavior again.
    private func snapHome(_ e: Entry) {
        e.actor.stopRoaming(commit: true)
        landHome(e)
    }

    private func landHome(_ e: Entry) {
        e.actor.goHome()
        e.out = false
        e.leg = .none
        applyVisibility(e)
        applyRoam(e)
        e.key = nil
        refreshPose(e)
        publishChase()
    }

    // MARK: Where it stands

    private func route(_ e: Entry) -> CompanionPath? {
        guard let s = surface else { return nil }
        let size = e.actor.fittedSize
        return CompanionPath.build(edges: e.pack.sprite.edges, area: s.area, spriteWidth: size.width, spriteHeight: size.height)
    }

    /// The sprite's bottom-centre now, in window points y down (the space the route and the pointer are in). `rect` is
    /// the slot it was drawn in, when that is not its slot now.
    func spot(of e: Entry, in rect: CGRect? = nil) -> CompanionSpot? {
        guard let s = surface, let r = rect ?? s.slots[e.index] else { return nil }
        let f = e.actor.presentationFrame
        return CompanionSpot(x: r.minX + f.midX, y: s.windowHeight - (r.minY + f.minY), facingLeft: false, edge: .bottom)
    }

    /// The sprite's click area now (the Desk's frames), where the render server shows it.
    func liveFrame(_ e: Entry) -> CGRect? {
        guard let s = surface, let r = s.slots[e.index] else { return nil }
        let f = e.actor.presentationFrame
        return CGRect(x: r.minX + f.minX, y: s.windowHeight - (r.minY + f.minY + f.height), width: f.width, height: f.height)
    }

    // MARK: The pointer

    /// A fleeing sprite looks for the pointer: within its step's reach (in sprite widths) it dodges.
    func dodgeCheck(_ at: CGPoint) {
        for e in entries where e.isRunningAway && e.leg == .run {
            guard let frame = liveFrame(e), let difficulty = e.chase?.difficulty else { continue }
            let reach = difficulty.reach * frame.width
            if frame.insetBy(dx: -reach, dy: -reach).contains(at) { dodge(e, at) }
        }
    }

    /// One dodge: the chase spends it, and a hop takes the sprite along the route away from `point`. A sprite already
    /// mid-hop is not asked again, so a pointer that stays put costs one dodge, not one a tick.
    func dodge(_ e: Entry, _ point: CGPoint) {
        guard e.leg == .run, !paused, case .fleeing = e.chase?.state else { return }
        guard e.chase?.pointerNear(at: chaseClock()) == .hop else { reconcile(e); return }
        startHop(e, from: point)
        armChaseTimer(e)
    }

    // MARK: Clicks

    /// A click on button `index`. True opens it; false opens nothing (a fleeing sprite, or Reduce Motion's first ask).
    /// Nil: this is not a runs-away button here, an ordinary click.
    func chaseClick(index: Int) -> Bool? {
        guard model.buttons.indices.contains(index), Self.isRunner(model.buttons[index]) else { return nil }
        if reduceMotion { return reduceMotionClick(index) }
        guard let e = entry(at: index), e.chase != nil else { return nil }
        let open = e.chase?.clicked(at: chaseClock()) ?? true
        if open {
            reconcile(e)
        } else if let at = pointer?() ?? liveFrame(e).map({ CGPoint(x: $0.midX, y: $0.midY) }) {
            // A click that lands on a fleeing sprite is a pointer in reach, however fast it got there.
            dodge(e, at)
        }
        return open
    }

    /// Every piece that draws this launcher answers; a click opens when any of them says open (a tired copy), and
    /// is ordinary when none is chasing.
    static func clickAllowed(index: Int) -> Bool {
        allow(live.allObjects.compactMap { $0.chaseClick(index: index) })
    }

    /// The pieces' answers together: no one chasing is an ordinary click; else one open is enough.
    static func allow(_ answers: [Bool]) -> Bool { answers.isEmpty || answers.contains(true) }

    private func reduceMotionClick(_ index: Int) -> Bool {
        let button = model.buttons[index]
        let id = Self.identity(button)
        var ask = reduceChases[id] ?? ReduceMotionChase(difficulty: .level(button.catchLevel))
        let answer = ask.clicked(at: chaseClock(), guardOn: guardOn)
        reduceChases[id] = ask
        setLine(index, answer.line)
        return answer.open
    }

    /// The line under a button for `ReduceMotionChase.window` seconds; nil clears it.
    func setLine(_ index: Int, _ text: String?) {
        lineTimers[index]?.invalidate(); lineTimers[index] = nil
        guard let text else {
            if lines[index] != nil { lines[index] = nil }
            return
        }
        lines[index] = text
        let t = Timer(timeInterval: ReduceMotionChase.window, repeats: false) { [weak self] _ in
            self?.lineTimers[index] = nil
            self?.lines[index] = nil
        }
        RunLoop.main.add(t, forMode: .common)
        lineTimers[index] = t
    }

    func clearLines() {
        for t in lineTimers.values { t.invalidate() }
        lineTimers = [:]
        if !lines.isEmpty { lines = [:] }
    }
}
