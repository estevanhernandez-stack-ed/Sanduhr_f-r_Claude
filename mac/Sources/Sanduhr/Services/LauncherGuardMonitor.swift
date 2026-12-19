import AppKit
import Foundation
import Observation

/// Owns the launcher's coding guard (spec §7): Claude Code's turn events and the watchers' waiting cards go in, `isOn`
/// comes out. Subscribe only: it reads what AgentNotifier and WatcherStore already see and changes nothing there.
/// Only Claude Code's turns count (the spec's guard is Claude Code's); a Codex or Antigravity turn does not, and a
/// watcher that is an agent's turn card is left to the events, so nothing counts twice. Recomputed on each input and by
/// one timer set for the next edge: nothing is scheduled while the guard is off and nothing is pending.
@MainActor
@Observable
final class LauncherGuardMonitor {
    static let shared = LauncherGuardMonitor()

    /// The guard on now. Views and the chase read this.
    private(set) var isOn = false

    @ObservationIgnored private var guardState = LauncherGuard()
    @ObservationIgnored private let clock: () -> TimeInterval
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var watcherWaits: Set<String> = []
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?

    /// The default clock keeps counting through sleep (CLOCK_MONOTONIC), so a wake lands past every cap and tail.
    nonisolated static func monotonicNow() -> TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000
    }

    init(clock: @escaping () -> TimeInterval = LauncherGuardMonitor.monotonicNow) {
        self.clock = clock
    }

    /// Recompute on wake: the timer may have been due while asleep.
    func observeWake() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    /// One agent turn event (from `routeAgentEvent`). Claude Code only; `.idle` is not a wait.
    func agentEvent(_ e: AgentTurnEvent) {
        guard e.agent == .claude else { return }
        let now = clock()
        switch e.kind {
        case .started: guardState.turnStarted(session: e.session, at: now)
        case .finished, .stopped:
            guardState.turnEnded(session: e.session, at: now)
            guardState.waitingEnded(id: Self.eventWaitID(e.session), at: now)
        case .waiting: guardState.waitingStarted(id: Self.eventWaitID(e.session), at: now)
        case .idle: break
        }
        refresh()
    }

    /// The watchers that are waiting on you now (WatcherStore calls this on each change). A watcher leaving the set
    /// ends its wait. Turn cards are skipped: their events already came through `agentEvent`.
    func watchersChanged(_ watchers: [Watcher]) {
        let waiting = Set(watchers.filter { $0.state == .waiting && $0.source != .turn }.map(\.id))
        guard waiting != watcherWaits else { return }
        let now = clock()
        for id in waiting.subtracting(watcherWaits) { guardState.waitingStarted(id: Self.watcherWaitID(id), at: now) }
        for id in watcherWaits.subtracting(waiting) { guardState.waitingEnded(id: Self.watcherWaitID(id), at: now) }
        watcherWaits = waiting
        refresh()
    }

    /// Recompute `isOn` and set the one timer for the next edge, or none.
    func refresh() {
        let now = clock()
        let on = guardState.isOn(at: now)
        if on != isOn { isOn = on }
        timer?.invalidate()
        timer = nil
        guard let next = guardState.nextChange(at: now) else { return }
        let t = Timer(timeInterval: max(0.05, next - now), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// A timer is set. Tests read it; nothing else does.
    var hasPendingTimer: Bool { timer != nil }

    nonisolated static func eventWaitID(_ session: String) -> String { "s:\(session)" }
    nonisolated static func watcherWaitID(_ id: String) -> String { "w:\(id)" }

    /// Whether Claude Code's hooks are installed in any folder Settings ▸ Claude Code lists (the same folders and test
    /// as `state.yaml`'s `hooks_installed`). Reads a few small files: call it when Settings opens, not per frame.
    nonisolated static func hooksInstalled() -> Bool {
        let folders = ClaudeCodeFolders.discover(home: NSHomeDirectory(), environment: ProcessInfo.processInfo.environment).map(\.path)
        return IntegrationInstaller.standard.installedCounts(folders: folders).hooks > 0
    }
}
