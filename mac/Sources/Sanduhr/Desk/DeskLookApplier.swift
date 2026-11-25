import AppKit
import Foundation

/// The words the applier answers with (spec 5): one status line per click.
enum DeskLookCopy {
    static let gone = "That look is gone."
    static let busy = "Finish arranging the Desk first."
    static let switchedOn = " The Desk was switched on."

    static func already(_ name: String) -> String { "\(name) is your Desk already." }
    static func applied(_ name: String) -> String { "\(name) is on your Desk." }
}

/// Applies a ready-made look in one click, with one way back (spec 5). The look is fitted to the wallpaper, written
/// through `DeskDesignApply.write` with the layout replaced whole by the look's pieces (each keeping its display and
/// source) and `messageColor` set to the fitted ink, and the Desk is switched on when it was off.
///
/// **The snapshot** behind Put my Desk back: a Desk that is not an untouched look is recorded as an agent design is,
/// named for the look and marked `from: "look"`. A Desk that is an untouched look keeps the snapshot the first look took
/// and gains only the keys this apply changes that it does not hold yet (their stored values are still the user's), so
/// flipping through looks and then putting the Desk back returns the Desk from before the first one, glow included.
/// An untouched look with no look snapshot (Keep it cleared it, or an agent's snapshot stands) records a fresh one,
/// so there is always a way back from what this writes.
@MainActor
final class DeskLookApplier {
    static let shared = DeskLookApplier(
        defaults: UserDefaults.desk,
        screens: { DeskScreens.current() },
        reading: { DeskWallpaperCache.shared.reading(screens: DeskScreens.current()) },
        installed: { DeskFont.isAvailable($0) },
        deskBusy: { DeskController.shared.model.arrange.active },
        resetting: { ResetGate.isOn },
        dismissPendingDesign: { DeskDesignProposalHandoff.shared.dismiss() },
        switchDeskOn: { DeskLookApplier.switchAppDeskOn() })

    private let defaults: DefaultsStore
    private let screens: () -> [DeskScreenInfo]
    private let reading: () -> DeskWallpaperReading?
    private let installed: (String) -> Bool
    private let deskBusy: () -> Bool
    private let resetting: () -> Bool
    private let dismissPendingDesign: () -> Void
    private let switchDeskOn: () -> Bool

    /// - Parameters:
    ///   - switchDeskOn: Turns the Desk on (and setup's "A nicer desktop"); true when it changed anything.
    init(defaults: DefaultsStore, screens: @escaping () -> [DeskScreenInfo], reading: @escaping () -> DeskWallpaperReading?,
         installed: @escaping (String) -> Bool, deskBusy: @escaping () -> Bool, resetting: @escaping () -> Bool,
         dismissPendingDesign: @escaping () -> Void, switchDeskOn: @escaping () -> Bool) {
        self.defaults = defaults
        self.screens = screens
        self.reading = reading
        self.installed = installed
        self.deskBusy = deskBusy
        self.resetting = resetting
        self.dismissPendingDesign = dismissPendingDesign
        self.switchDeskOn = switchDeskOn
    }

    /// Applies the look `id` and answers the status line; nil while Reset runs (nothing at all happens then).
    func apply(id: String, now: Date = Date()) -> String? {
        guard !resetting() else { return nil }
        guard let look = DeskReadyLooks.look(id) else { return DeskLookCopy.gone }
        guard !deskBusy() else { return DeskLookCopy.busy }
        dismissPendingDesign()

        let current = DeskDesignLook.read(defaults)
        let fit = DeskLookFit.fit(look, current: current, reading: reading(), screens: screens(), installed: installed)
        let next = Self.applied(fit, over: current)
        let keys = DeskDesignApply.changedKeys(next, over: current)
        guard !keys.isEmpty else {
            return DeskLookCopy.already(look.name) + (switchDeskOn() ? DeskLookCopy.switchedOn : "")
        }

        let untouched = DeskReadyLooks.all.contains { DeskLookFit.isUntouched(current, look: $0) }
        let lookSnapshot = DeskDesignApply.Undo.read(defaults)?.fromLook == true
        if untouched && lookSnapshot {
            DeskDesignApply.extendBefore(next, over: current, in: defaults)
        } else {
            DeskDesignApply.recordBefore(next, over: current, name: look.name, now: now, in: defaults, fromLook: true)
        }
        DeskDesignApply.write(next, over: current, to: defaults)
        return DeskLookCopy.applied(look.name) + (switchDeskOn() ? DeskLookCopy.switchedOn : "")
    }

    /// The fit of `look` as an apply would make it right now: this Mac's wallpaper, displays, fonts and the Desk as it
    /// stands. The gallery's cards show exactly this.
    func fit(_ look: DeskReadyLook) -> DeskLookFit.Result {
        DeskLookFit.fit(look, current: DeskDesignLook.read(defaults), reading: reading(), screens: screens(), installed: installed)
    }

    /// The id of the ready-made look the Desk is untouched in, nil when it is none of them.
    func currentLookID() -> String? {
        let current = DeskDesignLook.read(defaults)
        return DeskReadyLooks.all.first { DeskLookFit.isUntouched(current, look: $0) }?.id
    }

    /// The Desk a fit makes over `current`: the layout replaced whole by the look's pieces (each with the display and
    /// source the fit carried over from `current`, written as stored), the look's font, ink, plate, shadow and glow,
    /// and the message in the fitted ink. Everything a design does not touch stays `current`'s.
    static func applied(_ fit: DeskLookFit.Result, over current: DeskDesignLook) -> DeskDesignLook {
        var base = current
        base.arrangement = DeskArrangement()
        // No screens: a display word is written as the piece has it stored, never respelled.
        var next = DeskDesignApply.merged(base, fit.design, screens: [])
        if !fit.messageColor.isEmpty { next.messageColor = fit.messageColor }
        return next
    }

    /// The running app's Desk switch: on, and setup's "A nicer desktop" ticked the way Set up's Continue ticks it.
    /// True when either changed.
    static func switchAppDeskOn() -> Bool {
        let desk = UserDefaults.desk
        let enabled = desk.bool(forKey: DeskController.enabledKey)
        let desktop = SetupDesk.desktopOn()
        guard !enabled || !desktop else { return false }
        if !desktop, let app = NSApp.delegate as? AppDelegate {
            // Through the setup service, as Continue saves it: the stored setup and the Desk switch change together.
            // Only the desktop tick moves; drawers and usage are read back as they are, so nothing else follows.
            let host = AppSetupHost(usage: app.viewModel, confirm: { _ in false })
            let service = SetupService(storage: .defaults(setup: UserDefaults.standard, desk: desk), host: host)
            var choices = service.current()
            choices.desktop = true
            _ = service.apply(choices)
        }
        if !desk.bool(forKey: DeskController.enabledKey) { desk.set(true, forKey: DeskController.enabledKey) }
        DeskController.shared.apply()
        return true
    }
}
