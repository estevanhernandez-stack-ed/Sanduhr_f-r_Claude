import Foundation

/// The coding guard (spec §7): on while Claude Code works, off ten minutes after it goes quiet. Pure: times are
/// `TimeInterval`s on a monotonic clock the caller supplies (the app's includes sleep, tests inject their own), so a
/// sleep, a wake or a wall-clock change can never leave it on. A turn with no end counts for at most `cap` from its
/// start, a wait the same, so a missed Stop never pins it on.
struct LauncherGuard: Equatable, Sendable {
    /// How long it stays on after the last thing went quiet.
    static let tail: TimeInterval = 600
    /// The longest a turn with no end, or a wait, counts.
    static let cap: TimeInterval = 1800
    /// Open turns and waits kept at once; the oldest goes past this.
    static let maxOpen = 64

    private var turns: [String: TimeInterval] = [:]
    private var waits: [String: TimeInterval] = [:]
    /// The latest moment something ended or ran out its cap.
    private var quiet: TimeInterval?

    /// A turn began. Turns may overlap across sessions: `session` keys them (an event with none shares one slot).
    mutating func turnStarted(session: String = "", at now: TimeInterval) {
        settle(at: now)
        Self.insert(&turns, session, now)
    }

    /// A turn finished or stopped.
    mutating func turnEnded(session: String = "", at now: TimeInterval) {
        settle(at: now)
        if turns.removeValue(forKey: session) != nil { quiet = max(quiet ?? now, now) }
    }

    mutating func waitingStarted(id: String, at now: TimeInterval) {
        settle(at: now)
        Self.insert(&waits, id, now)
    }

    mutating func waitingEnded(id: String, at now: TimeInterval) {
        settle(at: now)
        if waits.removeValue(forKey: id) != nil { quiet = max(quiet ?? now, now) }
    }

    func isOn(at now: TimeInterval) -> Bool {
        if open.contains(where: { now < $0 + Self.cap }) { return true }
        guard let last = lastQuiet else { return false }
        return now < last + Self.tail
    }

    /// The next time `isOn` can flip with no new input, or nil when nothing is pending. The owner sets one timer for it
    /// and asks again when it fires: a cap running out only starts the tail, so the answer after it is the tail's end.
    func nextChange(at now: TimeInterval) -> TimeInterval? {
        let live = open.filter { now < $0 + Self.cap }.map { $0 + Self.cap }
        if let edge = live.min() { return edge }
        guard let last = lastQuiet, now < last + Self.tail else { return nil }
        return last + Self.tail
    }

    /// The caption under Runs away when the hooks are missing (the guard still works without them, less sharply).
    static func hooksCaption(hooksInstalled: Bool) -> String? {
        hooksInstalled ? nil : "Works best with the Claude Code hooks (Settings ▸ Claude Code)."
    }

    // MARK: private

    private var open: [TimeInterval] { Array(turns.values) + Array(waits.values) }

    /// The latest quiet moment, counting open entries that already ran out their cap.
    private var lastQuiet: TimeInterval? {
        let capped = open.map { $0 + Self.cap }
        return ([quiet].compactMap { $0 } + capped).max()
    }

    /// Folds entries past their cap into `quiet` and drops them, so the tables stay small.
    private mutating func settle(at now: TimeInterval) {
        for (k, s) in turns where now >= s + Self.cap { quiet = max(quiet ?? 0, s + Self.cap); turns[k] = nil }
        for (k, s) in waits where now >= s + Self.cap { quiet = max(quiet ?? 0, s + Self.cap); waits[k] = nil }
    }

    private static func insert(_ table: inout [String: TimeInterval], _ key: String, _ now: TimeInterval) {
        if table.count >= maxOpen, table[key] == nil, let oldest = table.min(by: { $0.value < $1.value })?.key {
            table[oldest] = nil
        }
        table[key] = now
    }
}
