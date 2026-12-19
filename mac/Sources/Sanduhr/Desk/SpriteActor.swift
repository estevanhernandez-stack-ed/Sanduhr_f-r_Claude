import AppKit
import QuartzCore

/// A sprite pack ready to draw: its sprite.json, the stage being drawn and that stage's sheet.
struct WidgetPack {
    let packId: String
    let sprite: CompanionSprite
    var stage: CompanionStage
    var sheet: CGImage
}

/// Where a sprite's layer sits in the window it draws in: the view's frame in window base
/// coordinates (y-up) and the window's height (CompanionRoamMath).
struct SpriteSpace: Equatable {
    var viewFrame: CGRect
    var windowHeight: Double
}

/// One sprite: its sheet layer, the frame animation the render server steps, and, when asked to roam, its
/// own walk (a `CompanionRoamer` clock, one segment at a time). Extracted from the companion's view and
/// driver (spec 6) so the Launcher can run several at once: no singletons, no shared state, every
/// actor owns its layers and its one timer. Main thread only.
///
/// Idle cost: frames and the walk are keyframe animations the render server steps (the BreathLayerView
/// pattern). There is no display link and no per-frame timer; the only timer is the one for the next
/// walk/rest boundary, and only while roaming.
///
/// The pack's own `scale` is ignored: the frame is fitted (aspect kept) inside `fitTo`.
/// Layers: `layer` (the host, whose speed pauses everything under it) and the sprite, anchored
/// bottom-centre. Positions are in the host layer's space (y-up).
final class SpriteActor {
    /// The host layer: add it under a view's layer and give it a frame with `layout(in:)`.
    let layer = CALayer()
    private let sprite = CALayer()

    private(set) var pack: WidgetPack
    private(set) var fitTo: CGSize
    /// Frames a second for `play`. The pack's rate until the owner sets one (Reduce Motion drops it).
    var fps: Int
    /// Where the host layer sits in its window; nil while it is not in one (a walk then waits).
    /// Unset, the host layer's own bounds are the room.
    var geometry: (() -> SpriteSpace?)?
    /// A walk or rest part ended (the roamer has counted it and the sprite stands where it ended).
    var onBoundary: (() -> Void)?

    private let clock: () -> Date

    private struct Segment {
        let walking: Bool
        var startedAt: Date
        let length: TimeInterval
        /// The walk's keyframe points in layer space, evenly spaced over `length`; empty for a rest
        /// or once the render server's animation was dropped.
        var points: [CGPoint]
        /// Where a one-way trip (`travel`) ends; nil for a roam's part.
        var end: CompanionSpot?
    }

    private var roamer: CompanionRoamer?
    private var path: CompanionPath?
    private var speed = 30.0
    private var segment: Segment?
    private var segmentTimer: Timer?
    private var segmentLeft: TimeInterval?
    private var pausedAt: Date?
    private var paused = false
    /// Standing at the anchor (not somewhere on a roam): layout keeps it bottom-centre.
    private var atHome = true
    private var tornDown = false

    /// `now` is the time source for the walk (tests inject one); `fps` defaults to the pack's.
    init(pack: WidgetPack, fitTo: CGSize, now: @escaping () -> Date = Date.init) {
        self.pack = pack
        self.fitTo = fitTo
        self.fps = pack.sprite.fps
        self.clock = now
        layer.addSublayer(sprite)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        sprite.magnificationFilter = .nearest
        sprite.minificationFilter = .nearest
        sprite.contentsGravity = .resize
        sprite.isOpaque = false
        noActions {
            sprite.bounds = CGRect(origin: .zero, size: fittedSize)
            sprite.position = CGPoint(x: layer.bounds.midX, y: 0)
            sprite.contents = pack.sheet
            sprite.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        }
    }

    // MARK: Size and place

    /// The frame at the size it draws: the stage's frame fitted inside `fitTo`, aspect kept.
    var fittedSize: CGSize {
        let fw = Double(max(1, pack.stage.frameWidth)), fh = Double(max(1, pack.stage.frameHeight))
        let factor = min(fitTo.width / fw, fitTo.height / fh)
        return CGSize(width: fw * factor, height: fh * factor)
    }

    func fit(to size: CGSize) {
        guard size != fitTo, !tornDown else { return }
        fitTo = size
        noActions {
            sprite.bounds = CGRect(origin: .zero, size: fittedSize)
            if atHome { sprite.position = CGPoint(x: layer.bounds.midX, y: 0) }
        }
    }

    /// The host fills `bounds`; at home the sprite stands bottom-centre.
    func layout(in bounds: CGRect) {
        guard !tornDown else { return }
        noActions {
            layer.frame = bounds
            sprite.bounds = CGRect(origin: .zero, size: fittedSize)
            if atHome { sprite.position = CGPoint(x: bounds.midX, y: 0) }
        }
    }

    /// The sprite's frame now in the host layer's space (y-up). A walking sprite is read where the
    /// render server has it: the animation's position at the actor's time, not the model value.
    var presentationFrame: CGRect {
        let size = fittedSize
        let p = presentationPosition
        return CGRect(x: p.x - size.width / 2, y: p.y, width: size.width, height: size.height)
    }

    private var presentationPosition: CGPoint {
        guard let seg = segment, seg.walking, seg.points.count > 1 else { return sprite.position }
        let t = (pausedAt ?? clock()).timeIntervalSince(seg.startedAt)
        let f = min(max(t / seg.length, 0), 1) * Double(seg.points.count - 1)
        let i = min(Int(f), seg.points.count - 2)
        let k = CGFloat(f - Double(i))
        let a = seg.points[i], b = seg.points[i + 1]
        return CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)
    }

    /// Whether anything is timed or animating: no timer pending and no animation on the layers.
    var isIdle: Bool { segmentTimer == nil && sprite.animationKeys() == nil && layer.animationKeys() == nil }
    var hasPendingTimer: Bool { segmentTimer != nil }

    /// A walk or rest part is under way.
    var isRoaming: Bool { segment != nil }
    /// In the walking part of a roam, not resting.
    var isWalking: Bool { segment?.walking == true }

    /// The standing place in window points (y-down), where a roam starts from.
    func homePoint() -> CGPoint? {
        space().map { CompanionRoamMath.windowPoint(viewFrame: $0.viewFrame, windowHeight: $0.windowHeight) }
    }

    private func space() -> SpriteSpace? {
        if let geometry { return geometry() }
        return SpriteSpace(viewFrame: CGRect(origin: .zero, size: layer.bounds.size), windowHeight: Double(layer.bounds.height))
    }

    // MARK: Drawing

    /// A new sheet or stage: nearest-neighbour, pixels square. Drops what the render server was playing.
    func setPack(_ next: WidgetPack) {
        guard !tornDown else { return }
        pack = next
        noActions {
            sprite.removeAllAnimations()
            sprite.bounds = CGRect(origin: .zero, size: fittedSize)
            sprite.contents = next.sheet
            sprite.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        if var seg = segment {
            seg.points = []
            segment = seg
        }
    }

    /// Steps the animation's frames at `fps` on the render server: forever for a loop, once for a one-shot.
    func play(_ animation: String, once: Bool) {
        guard !tornDown else { return }
        let rects = CompanionFrames.rects(pack.sprite.frames(animation), sheetWidth: pack.sheet.width,
                                          sheetHeight: pack.sheet.height, frameWidth: pack.stage.frameWidth,
                                          frameHeight: pack.stage.frameHeight)
        guard let first = rects.first else { return }
        noActions {
            sprite.removeAnimation(forKey: "frames")
            sprite.contentsRect = first
            sprite.add(CompanionFrames.animation(rects, fps: fps, repeatForever: !once), forKey: "frames")
        }
    }

    /// The layers go with a new view: back at the anchor, nothing playing. The walk's clock goes on.
    func rehome() {
        guard !tornDown else { return }
        atHome = true
        layer.removeFromSuperlayer()
        noActions {
            sprite.removeAllAnimations()
            sprite.setValue(1, forKeyPath: "transform.scale.x")
            sprite.position = CGPoint(x: layer.bounds.midX, y: 0)
        }
        if var seg = segment {
            seg.points = []
            segment = seg
        }
    }

    /// Back at the anchor, facing right.
    func goHome() {
        guard !tornDown else { return }
        atHome = true
        noActions {
            sprite.removeAnimation(forKey: "walk")
            sprite.removeAnimation(forKey: "flip")
            sprite.setValue(1, forKeyPath: "transform.scale.x")
            sprite.position = CGPoint(x: layer.bounds.midX, y: 0)
        }
    }

    private func noActions(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }

    // MARK: Roaming

    /// Starts the walk/rest cycle's next part along `path` (the route for this sprite's size), at `speed`
    /// points a second. `startAt` is where along the route the clock begins, used the first time only:
    /// the actor keeps its place through `stopRoaming`. Does nothing while a part runs or paused.
    func roam(path: CompanionPath, startAt: Double, speed: Double) {
        guard !tornDown, !paused, segment == nil else { return }
        self.path = path
        self.speed = speed
        if roamer == nil { roamer = CompanionRoamer(start: startAt) }
        guard let roamer else { return }
        let length = max(0.05, roamer.secondsLeftInPhase)
        let walking = roamer.walking
        var points: [CGPoint] = []
        if walking {
            let d0 = roamer.distance(speed: speed)
            let d1 = d0 + length * speed
            let spots = CompanionRoamMath.samples(path, from: d0, to: d1,
                                                  count: max(2, Int(length / CompanionRoamMath.sampleEvery)))
            points = walk(spots, duration: length)
        } else {
            hold(at: path.at(roamer.distance(speed: speed)))
        }
        segment = Segment(walking: walking, startedAt: clock(), length: length, points: points)
        armSegment(after: length)
    }

    /// Ends the part now (a trigger, sleep, roaming switched off). `commit` counts the time it ran and
    /// leaves the sprite standing where it got to.
    func stopRoaming(commit counts: Bool = true) {
        segmentTimer?.invalidate(); segmentTimer = nil
        segmentLeft = nil
        guard let seg = segment else { return }
        if seg.end != nil {
            // A trip: stand where the render server has it, with no roam clock to count.
            let at = presentationPosition
            segment = nil
            noActions {
                sprite.removeAnimation(forKey: "walk")
                sprite.removeAnimation(forKey: "flip")
                sprite.position = at
            }
            return
        }
        segment = nil
        if counts {
            let ran = min(seg.length, max(0, (pausedAt ?? clock()).timeIntervalSince(seg.startedAt)))
            commit(ran)
            stand()
        }
    }

    /// A one-way trip over `spots` (evenly spaced in time across `duration`, in window points y-down): the chase's run,
    /// hop and walk home. It leaves the roam's clock alone and ends standing at the last spot, then tells the owner
    /// through `onBoundary`. Does nothing while a part runs, or paused.
    func travel(spots: [CompanionSpot], duration: TimeInterval) {
        guard !tornDown, !paused, segment == nil, spots.count > 1, let last = spots.last else { return }
        let length = max(0.05, duration)
        let points = walk(spots, duration: length)
        segment = Segment(walking: true, startedAt: clock(), length: length, points: points, end: last)
        armSegment(after: length)
    }

    /// Stands at `spot` (window points, y-down), wherever the actor was.
    func stand(at spot: CompanionSpot) { hold(at: spot) }

    /// Forgets the route but keeps the clock (a new stage changes the size, so the next part builds a new route).
    func forgetPath() { path = nil }

    /// Forgets the route and the place on it: the next roam starts from where it is asked to.
    func forgetPlace() {
        path = nil
        roamer = nil
    }

    private func armSegment(after seconds: TimeInterval) {
        segmentTimer?.invalidate()
        let t = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in self?.segmentEnded() }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        segmentTimer = t
    }

    /// One boundary: the part of the cycle ran out. Count it, stand where it ended, tell the owner.
    private func segmentEnded() {
        segmentTimer = nil
        guard let seg = segment else { return }
        segment = nil
        if let end = seg.end {
            hold(at: end)
        } else {
            commit(seg.length)
            stand()
        }
        onBoundary?()
    }

    private func commit(_ seconds: TimeInterval) {
        var left = seconds
        while left > 0 {
            let chunk = min(1, left)
            roamer?.advance(chunk, allowed: true)
            left -= chunk
        }
    }

    private func stand() {
        guard let path, let roamer else { return }
        hold(at: path.at(roamer.distance(speed: speed)))
    }

    /// Walks the sampled route over `duration`. The model value ends at the last spot. Returns the
    /// keyframe points (empty with no window to place them in).
    private func walk(_ spots: [CompanionSpot], duration: TimeInterval) -> [CGPoint] {
        guard let g = space(), let last = spots.last else { return [] }
        atHome = false
        noActions {
            sprite.removeAnimation(forKey: "walk")
            sprite.removeAnimation(forKey: "flip")
            sprite.position = CompanionRoamMath.layerPoint(last, windowHeight: g.windowHeight, viewFrame: g.viewFrame)
            sprite.setValue(CompanionRoamMath.xScale(facingLeft: last.facingLeft), forKeyPath: "transform.scale.x")
            sprite.add(CompanionRoamMath.positionAnimation(spots, windowHeight: g.windowHeight, viewFrame: g.viewFrame,
                                                           duration: duration), forKey: "walk")
            sprite.add(CompanionRoamMath.flipAnimation(spots, duration: duration), forKey: "flip")
        }
        return spots.map { CompanionRoamMath.layerPoint($0, windowHeight: g.windowHeight, viewFrame: g.viewFrame) }
    }

    /// Stands at `spot` (a roam paused for a trigger or sleep).
    private func hold(at spot: CompanionSpot) {
        guard let g = space() else { return }
        atHome = false
        noActions {
            sprite.removeAnimation(forKey: "walk")
            sprite.removeAnimation(forKey: "flip")
            sprite.position = CompanionRoamMath.layerPoint(spot, windowHeight: g.windowHeight, viewFrame: g.viewFrame)
            sprite.setValue(CompanionRoamMath.xScale(facingLeft: spot.facingLeft), forKeyPath: "transform.scale.x")
        }
    }

    // MARK: Pausing

    /// Out of sight: the layers hold (speed 0 keeps every animation under the host where it is) and so
    /// does the boundary timer, which carries on with the time it had left.
    func pause() {
        guard !tornDown, !paused else { return }
        paused = true
        let now = clock()
        if layer.speed != 0 {
            let t = layer.convertTime(CACurrentMediaTime(), from: nil)
            layer.speed = 0
            layer.timeOffset = t
        }
        pausedAt = now
        if let t = segmentTimer { segmentLeft = max(0.05, t.fireDate.timeIntervalSinceNow) }
        segmentTimer?.invalidate(); segmentTimer = nil
    }

    func resume() {
        guard !tornDown, paused else { return }
        paused = false
        resumeLayer()
        let now = clock()
        let gone = pausedAt.map { now.timeIntervalSince($0) } ?? 0
        pausedAt = nil
        if var seg = segment {
            seg.startedAt = seg.startedAt.addingTimeInterval(gone)
            segment = seg
            if let left = segmentLeft { armSegment(after: left) }
        }
        segmentLeft = nil
    }

    private func resumeLayer() {
        guard layer.speed == 0 else { return }
        let t = layer.timeOffset
        layer.speed = 1
        layer.timeOffset = 0
        layer.beginTime = 0
        layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - t
    }

    // MARK: Tearing down

    /// Nothing left running or drawn: no timer, no animation, no layer in a tree, no callback. The
    /// actor draws nothing after this.
    func tearDown() {
        guard !tornDown else { return }
        segmentTimer?.invalidate(); segmentTimer = nil
        segment = nil
        segmentLeft = nil
        pausedAt = nil
        paused = false
        resumeLayer()
        onBoundary = nil
        geometry = nil
        noActions {
            sprite.removeAllAnimations()
            sprite.contents = nil
            sprite.removeFromSuperlayer()
            layer.removeAllAnimations()
            layer.removeFromSuperlayer()
        }
        roamer = nil
        path = nil
        tornDown = true
    }
}
