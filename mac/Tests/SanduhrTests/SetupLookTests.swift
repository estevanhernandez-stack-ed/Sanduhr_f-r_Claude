import Foundation
import Testing
@testable import Sanduhr

/// Start with a look, in setup (2.49, spec 6): the pick only marks until Continue, which applies it once, after the desktop choice.
@MainActor
private final class LookHost: SetupHost {
    var log: [String] = []
    var drawersOn = false
    var drawersEverSorted = true
    var drawerFiles = 0
    var addOnsInstalled = false
    var hasAccount = false
    var usageOn = false
    func turnOffDrawers() -> SetupDrawersOff { SetupDrawersOff(off: true, line: nil) }
    func turnOnDrawers() { drawersOn = true }
    func sortNow() -> String? { nil }
    func setUsage(_ on: Bool) {}
    func reloadDesk() { log.append("reload") }
}

@MainActor
@Suite("Set up Sanduhr, start with a look")
struct SetupLookTests {
    private let setupStore = MemoryDefaults()
    private let deskStore = MemoryDefaults()
    private let host = LookHost()
    private var applied: Box = Box()

    @MainActor final class Box { var calls: [(id: String, deskOnAtCall: Bool, hostLog: [String])] = [] }

    private func model(firstRun: Bool = true) -> SetupViewModel {
        let service = SetupService(storage: .defaults(setup: setupStore, desk: deskStore), host: host)
        let box = applied, desk = deskStore, host = host
        return SetupViewModel(service: service, firstRun: firstRun, applyLook: { id in
            box.calls.append((id, desk.bool(forKey: DeskController.enabledKey), host.log))
            return "applied"
        })
    }

    @Test func lookDisabledWithoutDesktop() {
        let m = model()
        #expect(m.lookEnabled)
        m.pickLook("fold")
        #expect(m.look == "fold")
        m.desktop = false
        #expect(!m.lookEnabled)
        #expect(m.look == nil, "turning the desktop off clears the pick")
        m.pickLook("fold")
        #expect(m.look == nil, "a disabled row takes no pick")
        #expect(m.choices.look == nil)
        m.desktop = true
        #expect(m.look == nil, "turning it back on does not bring the pick back")
    }

    @Test func pickTogglesMark() {
        let m = model()
        m.pickLook("terminal")
        #expect(m.look == "terminal" && m.choices.look == "terminal")
        m.pickLook("fold")
        #expect(m.look == "fold", "another card moves the mark")
        m.pickLook("fold")
        #expect(m.look == nil, "the marked card again clears it")
        #expect(applied.calls.isEmpty, "a pick alone changes nothing")
        #expect(deskStore.object(forKey: DeskController.enabledKey) == nil)

        let ids = DeskReadyLooks.all.map(\.id)
        let marked = SetupLooksStrip.cards(picked: "marquee", fit: { _ in nil })
        #expect(marked.map(\.id) == ids)
        #expect(marked.filter(\.isCurrent).map(\.id) == ["marquee"])
        #expect(marked.first { $0.id == "marquee" }?.accessibilityLabel.hasSuffix(SetupCopy.lookPicked) == true)
        #expect(SetupLooksStrip.cards(picked: nil, fit: { _ in nil }).allSatisfy { !$0.isCurrent })
    }

    @Test func continueAppliesAfterDeskOn() {
        let m = model()
        m.pickLook("editorial")
        m.continueTapped()
        #expect(applied.calls.count == 1)
        #expect(applied.calls.first?.id == "editorial")
        #expect(applied.calls.first?.deskOnAtCall == true, "the desktop choice had switched the Desk on")
        #expect(applied.calls.first?.hostLog.contains("reload") == true, "the choices were applied first")
        #expect(m.saved)
        #expect(m.resultLines == ["applied"] && m.said, "the applier's line is shown")
    }

    @Test func noPickBehavesAsBefore() {
        let m = model()
        #expect(m.choices == SetupChoices(desktop: true, drawers: true, claudeUsage: false))
        #expect(m.choices.look == nil)
        m.continueTapped()
        #expect(applied.calls.isEmpty)
        #expect(m.saved && !m.said && m.resultLines.isEmpty)
        // A pick cleared before Continue is no pick.
        let c = model()
        c.pickLook("fold")
        c.pickLook("fold")
        c.continueTapped()
        #expect(applied.calls.isEmpty)
        // A choice with no pick equals 2.48's, and the look never reaches the stored setup.
        #expect(SetupChoices(desktop: true, drawers: false, claudeUsage: true).look == nil)
        #expect(SetupChoices(desktop: true, drawers: true, claudeUsage: false, look: "fold")
            .toSettings(before: nil) == SetupChoices.firstRun.toSettings(before: nil))
    }
}
