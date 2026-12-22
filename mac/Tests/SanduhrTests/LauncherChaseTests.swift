import Foundation
import Testing
@testable import Sanduhr

/// The launcher chase (plan Task 11): the Catch difficulty table, one button's chase and the Reduce Motion click rule.
/// Pure, on a caller-supplied monotonic clock.
@Suite("Launcher chase")
struct LauncherChaseTests {
    @Test func tableMatchesSpec() {
        let rows: [(Int, String, Int, Double, Double, Double, TimeInterval, TimeInterval, Int)] = [
            (1, "Pushover", 1, 1.25, 0.5, 1.0 / 8, 120, 1200, 2),
            (2, "Easy", 2, 1.5, 0.75, 1.0 / 6, 90, 900, 2),
            (3, "Fair", 3, 2, 1, 1.0 / 4, 60, 600, 2),
            (4, "Slippery", 5, 2.5, 1.25, 1.0 / 3, 40, 420, 3),
            (5, "Greased", 7, 3, 1.5, 1.0 / 3, 30, 300, 3),
        ]
        #expect(CatchDifficulty.all.count == 5)
        #expect(CatchDifficulty.defaultLevel == 3)
        for (row, d) in zip(rows, CatchDifficulty.all) {
            #expect(d.level == row.0)
            #expect(d.name == row.1)
            #expect(d.dodges == row.2)
            #expect(d.runSpeed == row.3)
            #expect(d.reach == row.4)
            #expect(d.hop == row.5)
            #expect(d.nap == row.6)
            #expect(d.calm == row.7)
            #expect(d.reduceMotionClicks == row.8)
        }
    }

    @Test func outOfRangeCatchClamps() {
        #expect(CatchDifficulty.level(0).level == 1)
        #expect(CatchDifficulty.level(-4).level == 1)
        #expect(CatchDifficulty.level(6).level == 5)
        #expect(CatchDifficulty.level(99).level == 5)
        #expect(CatchDifficulty.level(3).name == "Fair")
    }

    @Test func everyStepIsCatchable() {
        for d in CatchDifficulty.all {
            var c = LauncherChase(difficulty: d)
            #expect(c.state == .home)
            c.guardChanged(on: true, at: 0)
            #expect(c.state == .fleeing(dodgesLeft: d.dodges))
            // A click while it runs opens nothing.
            let got1 = c.clicked(at: 1)
            #expect(got1 == false)
            var hops = 0
            var t: TimeInterval = 2
            while case .fleeing = c.state {
                let got2 = c.pointerNear(at: t)
                #expect(got2 == .hop)
                hops += 1
                t += 1
                #expect(hops <= d.dodges)
            }
            #expect(hops == d.dodges)
            #expect(c.state == .tired(until: t - 1 + d.nap))
            let got3 = c.pointerNear(at: t)
            #expect(got3 == ChaseAction.none)
            let got4 = c.clicked(at: t)
            #expect(got4 == true)
            #expect(c.state == .calm(until: t + d.calm))
        }
    }

    @Test func napThenRecovers() {
        let d = CatchDifficulty.level(3)
        var c = LauncherChase(difficulty: d)
        c.guardChanged(on: true, at: 0)
        for i in 0..<d.dodges { _ = c.pointerNear(at: Double(i)) }
        let napStart = Double(d.dodges - 1)
        #expect(c.state == .tired(until: napStart + d.nap))
        c.tick(at: napStart + d.nap - 1)
        #expect(c.state == .tired(until: napStart + d.nap))
        c.tick(at: napStart + d.nap)
        #expect(c.state == .fleeing(dodgesLeft: d.dodges))
    }

    @Test func calmAfterCatch() {
        let d = CatchDifficulty.level(3)
        var c = LauncherChase(difficulty: d)
        c.guardChanged(on: true, at: 0)
        for i in 0..<d.dodges { _ = c.pointerNear(at: Double(i)) }
        let got5 = c.clicked(at: 10)
        #expect(got5)
        #expect(c.state == .calm(until: 10 + d.calm))
        // Calm: stays home, the pointer does nothing, a click is an ordinary open.
        let got6 = c.pointerNear(at: 20)
        #expect(got6 == nil)
        let got7 = c.clicked(at: 20)
        #expect(got7 == true)
        c.tick(at: 10 + d.calm - 1)
        #expect(c.state == .calm(until: 10 + d.calm))
        c.tick(at: 10 + d.calm)
        #expect(c.state == .fleeing(dodgesLeft: d.dodges))
    }

    @Test func calmEndsHomeWhenGuardLifted() {
        let d = CatchDifficulty.level(3)
        var c = LauncherChase(difficulty: d)
        c.guardChanged(on: true, at: 0)
        for i in 0..<d.dodges { _ = c.pointerNear(at: Double(i)) }
        _ = c.clicked(at: 10)
        c.guardChanged(on: false, at: 20)
        #expect(c.state == .calm(until: 10 + d.calm))
        c.tick(at: 10 + d.calm)
        #expect(c.state == .home)
    }

    @Test func guardLiftEndsChase() {
        let d = CatchDifficulty.level(3)
        var c = LauncherChase(difficulty: d)
        c.guardChanged(on: true, at: 0)
        c.guardChanged(on: false, at: 5)
        #expect(c.state == .returning)
        let got8 = c.pointerNear(at: 6)
        #expect(got8 == nil)
        c.arrivedHome()
        #expect(c.state == .home)
        // Tired, then lifted.
        c.guardChanged(on: true, at: 10)
        for i in 0..<d.dodges { _ = c.pointerNear(at: 10 + Double(i)) }
        c.guardChanged(on: false, at: 20)
        #expect(c.state == .returning)
        c.arrivedHome()
        // Home with the guard off: an ordinary button.
        let got9 = c.clicked(at: 30)
        #expect(got9 == true)
        #expect(c.state == .home)
    }

    @Test func guardReturnStartsFresh() {
        let d = CatchDifficulty.level(3)
        var c = LauncherChase(difficulty: d)
        c.guardChanged(on: true, at: 0)
        _ = c.pointerNear(at: 1)
        #expect(c.state == .fleeing(dodgesLeft: d.dodges - 1))
        c.guardChanged(on: false, at: 2)
        c.guardChanged(on: true, at: 3)
        #expect(c.state == .fleeing(dodgesLeft: d.dodges))
        // Repeating the same signal changes nothing.
        _ = c.pointerNear(at: 4)
        c.guardChanged(on: true, at: 5)
        #expect(c.state == .fleeing(dodgesLeft: d.dodges - 1))
        // A calm button stays calm through a lift and a return.
        for i in 0..<d.dodges { _ = c.pointerNear(at: 6 + Double(i)) }
        _ = c.clicked(at: 20)
        c.guardChanged(on: false, at: 21)
        c.guardChanged(on: true, at: 22)
        #expect(c.state == .calm(until: 20 + d.calm))
    }

    @Test func chaseSurvivesSleep() {
        let d = CatchDifficulty.level(5)
        var c = LauncherChase(difficulty: d)
        c.guardChanged(on: true, at: 0)
        for i in 0..<d.dodges { _ = c.pointerNear(at: Double(i)) }
        c.tick(at: 1_000_000)
        #expect(c.state == .fleeing(dodgesLeft: d.dodges))
        for i in 0..<d.dodges { _ = c.pointerNear(at: 1_000_001 + Double(i)) }
        _ = c.clicked(at: 1_000_010)
        c.guardChanged(on: false, at: 1_000_011)
        c.tick(at: 9_000_000)
        #expect(c.state == .home)
        // A click after a sleep, before any tick, still reads the expired nap.
        var t = LauncherChase(difficulty: d)
        t.guardChanged(on: true, at: 0)
        for i in 0..<d.dodges { _ = t.pointerNear(at: Double(i)) }
        let got10 = t.clicked(at: 5_000_000)
        #expect(got10 == false)
        #expect(t.state == .fleeing(dodgesLeft: d.dodges))
    }

    @Test func reduceMotionClicks() {
        var fair = ReduceMotionChase(difficulty: .level(3))
        var r = fair.clicked(at: 0, guardOn: true)
        #expect(r.open == false)
        #expect(r.line == "Ship first? Click again to open.")
        r = fair.clicked(at: 5, guardOn: true)
        #expect(r.open == true)
        #expect(r.line == nil)
        // After 5 s it starts over.
        r = fair.clicked(at: 100, guardOn: true)
        #expect(r.open == false)
        r = fair.clicked(at: 105.5, guardOn: true)
        #expect(r.open == false)
        #expect(r.line == "Ship first? Click again to open.")
        // Guard off opens at once, no line.
        r = fair.clicked(at: 106, guardOn: false)
        #expect(r.open == true)
        #expect(r.line == nil)

        var greased = ReduceMotionChase(difficulty: .level(5))
        let got11 = greased.clicked(at: 0, guardOn: true).line
        #expect(got11 == "Ship first? Click again to open.")
        r = greased.clicked(at: 2, guardOn: true)
        #expect(r.open == false)
        #expect(r.line == "Ship first? Click once more to open.")
        r = greased.clicked(at: 4, guardOn: true)
        #expect(r.open == true)
        #expect(r.line == nil)
        // A late second click restarts the count.
        _ = greased.clicked(at: 10, guardOn: true)
        r = greased.clicked(at: 20, guardOn: true)
        #expect(r.open == false)
        #expect(r.line == "Ship first? Click again to open.")
    }
}
