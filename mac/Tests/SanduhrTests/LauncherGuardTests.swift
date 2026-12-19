import Foundation
import Testing
@testable import Sanduhr

/// The launcher's coding guard (plan Task 10): on while Claude Code works, off ten minutes after it goes quiet, capped
/// at thirty minutes for a turn or a wait that never ends, on a monotonic clock that survives sleep.
@Suite("Launcher guard")
struct LauncherGuardTests {
    @Test func onDuringATurn() {
        var g = LauncherGuard()
        #expect(!g.isOn(at: 0))
        g.turnStarted(at: 100)
        #expect(g.isOn(at: 100))
        #expect(g.isOn(at: 1000))
    }

    @Test func offTenMinutesAfterStop() {
        var g = LauncherGuard()
        g.turnStarted(at: 0)
        g.turnEnded(at: 60)
        #expect(g.isOn(at: 60 + 599))
        #expect(!g.isOn(at: 60 + 600))
    }

    @Test func turnCappedAtThirty() {
        var g = LauncherGuard()
        g.turnStarted(at: 0)
        #expect(g.isOn(at: 1799))
        #expect(g.isOn(at: 1800 + 599))
        #expect(!g.isOn(at: 1800 + 600))
    }

    @Test func waitingCappedAtThirty() {
        var g = LauncherGuard()
        g.waitingStarted(id: "w1", at: 0)
        #expect(g.isOn(at: 1799))
        #expect(!g.isOn(at: 1800 + 600))
    }

    @Test func watcherWaitingTurnsItOn() {
        var g = LauncherGuard()
        g.waitingStarted(id: "w1", at: 10)
        #expect(g.isOn(at: 11))
        g.waitingEnded(id: "w1", at: 100)
        #expect(g.isOn(at: 100 + 599))
        #expect(!g.isOn(at: 100 + 600))
    }

    @Test func guardSurvivesSleep() {
        var g = LauncherGuard()
        g.turnStarted(at: 0)
        g.waitingStarted(id: "w", at: 5)
        #expect(g.isOn(at: 30))
        // The clock jumps two hours with no events (sleep): everything has run out its cap and tail.
        #expect(!g.isOn(at: 7200))
        #expect(g.nextChange(at: 7200) == nil)
    }

    @Test func hooksCaption() {
        #expect(LauncherGuard.hooksCaption(hooksInstalled: false) == "Works best with the Claude Code hooks (Settings ▸ Claude Code).")
        #expect(LauncherGuard.hooksCaption(hooksInstalled: true) == nil)
    }

    @Test func overlappingTurnsAcrossSessions() {
        var g = LauncherGuard()
        g.turnStarted(session: "a", at: 0)
        g.turnStarted(session: "b", at: 10)
        g.turnEnded(session: "a", at: 20)
        #expect(g.isOn(at: 2000 - 1)) // b still open until its cap at 1810
        #expect(g.isOn(at: 1809))
        g.turnEnded(session: "b", at: 100)
        #expect(!g.isOn(at: 100 + 600))
    }

    @Test func aLateStopStillStartsTheTailFromTheStop() {
        var g = LauncherGuard()
        g.turnStarted(at: 0)
        g.turnEnded(at: 1000)
        #expect(g.isOn(at: 1599))
        #expect(!g.isOn(at: 1600))
    }

    // MARK: nextChange

    @Test func nextChangeIsNilWhileOffAndIdle() {
        let g = LauncherGuard()
        #expect(g.nextChange(at: 0) == nil)
    }

    @Test func nextChangeIsTheCapWhileATurnRuns() {
        var g = LauncherGuard()
        g.turnStarted(at: 100)
        #expect(g.nextChange(at: 200) == 1900)
        g.waitingStarted(id: "w", at: 50)
        #expect(g.nextChange(at: 200) == 1850)
    }

    @Test func nextChangeIsTheTailEndAfterAStop() {
        var g = LauncherGuard()
        g.turnStarted(at: 0)
        g.turnEnded(at: 40)
        #expect(g.nextChange(at: 50) == 640)
        #expect(g.nextChange(at: 640) == nil)
    }

    @Test func afterTheCapTheNextEdgeIsTheTailEnd() {
        var g = LauncherGuard()
        g.turnStarted(at: 0)
        #expect(g.nextChange(at: 1800) == 2400)
    }
}

/// The owner: events and watchers in, `isOn` out, one timer to the next edge and none while nothing is pending.
@MainActor
@Suite("Launcher guard monitor")
struct LauncherGuardMonitorTests {
    final class Clock { var now: TimeInterval = 1000 }

    static func event(_ kind: AgentTurnEvent.Kind, agent: AgentSource = .claude, session: String = "s1") -> AgentTurnEvent {
        AgentTurnEvent(agent: agent, kind: kind, project: nil, session: session, at: Date(timeIntervalSince1970: 0), duration: nil)
    }

    static func watcher(_ id: String, _ state: WatcherState, source: WatcherSource = .agent) -> Watcher {
        Watcher(id: id, source: source, title: "t", state: state, started: Date(timeIntervalSince1970: 0),
                touched: Date(timeIntervalSince1970: 0))
    }

    @Test func aClaudeTurnTurnsItOnAndAStopStartsTheTail() {
        let c = Clock(); let m = LauncherGuardMonitor(clock: { c.now })
        #expect(!m.isOn && !m.hasPendingTimer)
        m.agentEvent(Self.event(.started))
        #expect(m.isOn && m.hasPendingTimer)
        c.now += 30
        m.agentEvent(Self.event(.finished))
        #expect(m.isOn)
        c.now += 599; m.refresh(); #expect(m.isOn)
        c.now += 1; m.refresh(); #expect(!m.isOn && !m.hasPendingTimer)
    }

    @Test func otherAgentsAndIdleDoNotCount() {
        let c = Clock(); let m = LauncherGuardMonitor(clock: { c.now })
        m.agentEvent(Self.event(.started, agent: .codex))
        m.agentEvent(Self.event(.idle))
        #expect(!m.isOn && !m.hasPendingTimer)
    }

    @Test func aWaitingEventCountsUntilTheTurnEnds() {
        let c = Clock(); let m = LauncherGuardMonitor(clock: { c.now })
        m.agentEvent(Self.event(.waiting))
        #expect(m.isOn)
        m.agentEvent(Self.event(.stopped))
        c.now += 600; m.refresh()
        #expect(!m.isOn)
    }

    @Test func aWatcherWaitingTurnsItOnAndLeavingEndsIt() {
        let c = Clock(); let m = LauncherGuardMonitor(clock: { c.now })
        m.watchersChanged([Self.watcher("a:1", .waiting), Self.watcher("a:2", .running)])
        #expect(m.isOn)
        m.watchersChanged([Self.watcher("a:1", .running)])
        c.now += 600; m.refresh()
        #expect(!m.isOn)
    }

    @Test func turnCardsAreLeftToTheEvents() {
        let c = Clock(); let m = LauncherGuardMonitor(clock: { c.now })
        m.watchersChanged([Self.watcher("t:1", .waiting, source: .turn)])
        #expect(!m.isOn)
    }

    @Test func aTwoHourJumpWithNoEventsIsOff() {
        let c = Clock(); let m = LauncherGuardMonitor(clock: { c.now })
        m.agentEvent(Self.event(.started))
        c.now += 7200
        m.refresh()
        #expect(!m.isOn && !m.hasPendingTimer)
    }
}
