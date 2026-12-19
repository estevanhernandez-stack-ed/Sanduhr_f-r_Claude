import Foundation

/// One step of the Catch difficulty slider (spec §7). Five steps, step 3 the default.
struct CatchDifficulty: Equatable, Sendable {
    let level: Int
    let name: String
    /// Hops away from the pointer before it is tired.
    let dodges: Int
    /// Run speed as a multiple of the sprite's walk speed.
    let runSpeed: Double
    /// How close the pointer must come to start a dodge, in sprite widths.
    let reach: Double
    /// How far one hop goes along the route, as a fraction of the screen width.
    let hop: Double
    /// Seconds it naps where it stands, the catch window.
    let nap: TimeInterval
    /// Seconds it stays home and calm after a catch.
    let calm: TimeInterval
    /// Clicks Reduce Motion needs, each within `ReduceMotionChase.window` of the last.
    let reduceMotionClicks: Int

    static let defaultLevel = 3

    static let all: [CatchDifficulty] = [
        CatchDifficulty(level: 1, name: "Pushover", dodges: 1, runSpeed: 1.25, reach: 0.5, hop: 1.0 / 8, nap: 120, calm: 1200, reduceMotionClicks: 2),
        CatchDifficulty(level: 2, name: "Easy", dodges: 2, runSpeed: 1.5, reach: 0.75, hop: 1.0 / 6, nap: 90, calm: 900, reduceMotionClicks: 2),
        CatchDifficulty(level: 3, name: "Fair", dodges: 3, runSpeed: 2, reach: 1, hop: 1.0 / 4, nap: 60, calm: 600, reduceMotionClicks: 2),
        CatchDifficulty(level: 4, name: "Slippery", dodges: 5, runSpeed: 2.5, reach: 1.25, hop: 1.0 / 3, nap: 40, calm: 420, reduceMotionClicks: 3),
        CatchDifficulty(level: 5, name: "Greased", dodges: 7, runSpeed: 3, reach: 1.5, hop: 1.0 / 3, nap: 30, calm: 300, reduceMotionClicks: 3),
    ]

    /// The step for a stored catch level; one out of range reads as its nearest step.
    static func level(_ n: Int) -> CatchDifficulty { all[min(max(n, 1), all.count) - 1] }
}

enum ChaseAction: Equatable, Sendable {
    /// Hop along the route away from the pointer.
    case hop
    /// The pointer is near but nothing happens (napping).
    case none
}

/// One runs-away button's chase (spec §7). Pure: times are `TimeInterval`s on a monotonic clock the caller supplies, and
/// every entry point settles expired timers first, so a sleep or a huge jump never leaves a state stuck.
struct LauncherChase: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case home
        case fleeing(dodgesLeft: Int)
        case tired(until: TimeInterval)
        case calm(until: TimeInterval)
        case returning
    }

    let difficulty: CatchDifficulty
    private(set) var state: State = .home
    private var guardOn = false

    init(difficulty: CatchDifficulty) { self.difficulty = difficulty }

    /// The shared guard flipped. Repeating the current value changes nothing.
    mutating func guardChanged(on: Bool, at now: TimeInterval) {
        settle(at: now)
        guard on != guardOn else { return }
        guardOn = on
        switch (on, state) {
        case (true, .home), (true, .returning): state = .fleeing(dodgesLeft: difficulty.dodges)
        case (false, .fleeing), (false, .tired): state = .returning
        default: break  // calm stays calm, either way
        }
    }

    /// The pointer came within reach. Fleeing: a hop, and the hop that uses the last dodge makes it tired on the spot,
    /// so exactly `dodges` hops happen. Tired: `.none`. Any other state: nil.
    mutating func pointerNear(at now: TimeInterval) -> ChaseAction? {
        settle(at: now)
        switch state {
        case .fleeing(let left):
            state = left <= 1 ? .tired(until: now + difficulty.nap) : .fleeing(dodgesLeft: left - 1)
            return .hop
        case .tired: return ChaseAction.none
        default: return nil
        }
    }

    /// A click on the button. True means open the app. Fleeing refuses; tired opens and goes calm; every other state
    /// is an ordinary button (a calm catch is not extended).
    mutating func clicked(at now: TimeInterval) -> Bool {
        settle(at: now)
        switch state {
        case .fleeing: return false
        case .tired:
            state = .calm(until: now + difficulty.calm)
            return true
        default: return true
        }
    }

    mutating func tick(at now: TimeInterval) { settle(at: now) }

    /// The sprite reached its slot after the guard lifted.
    mutating func arrivedHome() {
        if state == .returning { state = .home }
    }

    private mutating func settle(at now: TimeInterval) {
        switch state {
        case .tired(let until) where now >= until: state = .fleeing(dodgesLeft: difficulty.dodges)
        case .calm(let until) where now >= until:
            state = guardOn ? .fleeing(dodgesLeft: difficulty.dodges) : .home
        default: break
        }
    }
}

/// Reduce Motion has no chase: with the guard on, the button asks for `reduceMotionClicks` clicks, each within
/// `window` of the last, and says so on a line under it.
struct ReduceMotionChase: Equatable, Sendable {
    static let window: TimeInterval = 5
    static let firstLine = "Ship first? Click again to open."
    static let nextLine = "Ship first? Click once more to open."

    let difficulty: CatchDifficulty
    private var count = 0
    private var last: TimeInterval?

    init(difficulty: CatchDifficulty) { self.difficulty = difficulty }

    mutating func clicked(at now: TimeInterval, guardOn: Bool) -> (open: Bool, line: String?) {
        guard guardOn else {
            count = 0; last = nil
            return (true, nil)
        }
        if let last, now - last > Self.window || now < last { count = 0 }
        count += 1
        last = now
        if count >= difficulty.reduceMotionClicks {
            count = 0; last = nil
            return (true, nil)
        }
        return (false, count == 1 ? Self.firstLine : Self.nextLine)
    }
}
