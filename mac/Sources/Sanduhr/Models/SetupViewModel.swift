import Foundation
import Observation

/// Set up Sanduhr's window model (setup spec, section 10): three ticks, the lines a change says,
/// Continue and Not now or Cancel. No AppKit, so it tests on its own. Nothing here draws a name, a
/// path or a usage number: the lines are fixed copy, and the drawers count is a number of files.
@MainActor
@Observable
final class SetupViewModel {
    /// A first run (no setup saved yet): the default ticks, and Not now. Otherwise the ticks show
    /// what is on now, and the dismiss button says Cancel.
    let firstRun: Bool

    var desktop: Bool {
        didSet {
            guard desktop != oldValue else { return }
            // A look is a way to start the desktop: with the desktop off there is nothing to start.
            if !desktop { look = nil }
            refresh()
        }
    }
    /// The picked ready-made look (a `DeskReadyLooks` id), nil for none. Only Continue applies it.
    private(set) var look: String?
    /// The looks row is live only while "A nicer desktop" is on.
    var lookEnabled: Bool { desktop }
    var drawers: Bool { didSet { if drawers != oldValue { refresh() } } }
    var claudeUsage: Bool {
        didSet {
            guard claudeUsage != oldValue else { return }
            if !settingUsage { usageTouched = true }
            refresh()
        }
    }

    /// Codex is ticked. It never asks to sign in: it is read from its own files on this Mac.
    var codexUsage: Bool { didSet { if codexUsage != oldValue { refresh() } } }
    /// There is a Codex folder to read. Without one the choice is greyed, unless it is already ticked (so it can be cleared).
    let codexInstalled: Bool
    var codexEnabled: Bool { codexInstalled || codexUsage }
    var codexNotInstalledLine: String? { codexInstalled ? nil : SetupCopy.codexNotInstalled }

    /// What unticking does, said before Continue applies it. Empty on a first run: nothing is on yet.
    private(set) var changeLines: [String] = []
    /// Why Continue is off, or nil.
    private(set) var blocked: String?
    /// What Continue said that is worth reading (the window then shows them and a Done button), or
    /// the save failure (the window stays as it was, with the line).
    private(set) var resultLines: [String] = []
    /// Continue applied and has something to say: the window shows `resultLines` until Done.
    private(set) var said = false
    /// Continue saved the choices. Closing any other way saves nothing.
    private(set) var saved = false

    /// Continue applied the choices (the caller starts what follows: the widget, the tour).
    var onApplied: (SetupResult) -> Void = { _ in }
    /// The window should close: Not now, Cancel, or Continue with nothing to say.
    var onClose: () -> Void = {}
    /// Design it with an AI chat: the window sets it; nil hides the button.
    var onDesignWithChat: (() -> Void)?

    private let service: SetupService
    private let hasAccount: () -> Bool
    /// Applies a look by id and answers its status line (nil while Reset runs). A seam for tests.
    private let applyLook: @MainActor (String) -> String?
    private var usageTouched = false
    private var settingUsage = false

    /// `hasAccount`: an account added while the screen was up (a first run) means usage is wanted,
    /// so it is ticked when the window opens, and again at Continue if that tick was never touched.
    /// `codexInstalled`: whether a Codex folder exists (`CodexInstall.isInstalled`).
    /// `applyLook`: the look applier, called once by Continue with a pick, after the choices are applied.
    init(service: SetupService, firstRun: Bool, hasAccount: @escaping () -> Bool = { false },
         codexInstalled: Bool = false,
         applyLook: @escaping @MainActor (String) -> String? = { DeskLookApplier.shared.apply(id: $0) }) {
        self.service = service
        self.applyLook = applyLook
        self.hasAccount = hasAccount
        self.firstRun = firstRun
        self.codexInstalled = codexInstalled
        let now = firstRun ? SetupChoices.firstRun : service.current()
        desktop = now.desktop
        drawers = now.drawers
        claudeUsage = now.claudeUsage || (firstRun && hasAccount())
        codexUsage = now.codexUsage
        refresh()
    }

    var dismissLabel: String { firstRun ? SetupCopy.notNow : SetupCopy.cancel }
    var canContinue: Bool { blocked == nil && !said }
    var choices: SetupChoices {
        SetupChoices(desktop: desktop, drawers: drawers, claudeUsage: claudeUsage, codexUsage: codexUsage, look: look)
    }

    /// A click on a look's card marks it; a click on the marked one clears it. Nothing changes on the Desk until Continue.
    func pickLook(_ id: String) {
        guard lookEnabled else { return }
        look = look == id ? nil : id
    }

    /// The trademark line shows whenever Claude is named on the screen: usage ticked, or a change
    /// line that says Claude (the add-ons line names Claude Code with usage unticked).
    var showTrademark: Bool { claudeUsage || changeLines.contains { $0.contains("Claude") } }

    private func refresh() {
        blocked = SetupChange.blocked(choices)
        changeLines = firstRun ? [] : service.preview(choices)
        resultLines = []
    }

    func continueTapped() {
        guard canContinue else { return }
        if firstRun, !usageTouched, !claudeUsage, hasAccount() {
            // Signed in while the screen was up: that sign-in said yes to usage.
            settingUsage = true
            claudeUsage = true
            settingUsage = false
        }
        let result = service.apply(choices)
        if result.lines.contains(SetupCopy.saveFailed) {
            // Nothing was saved: stay open with the line, so the person can try again or back out.
            resultLines = result.lines
            return
        }
        saved = true
        // After the choices: the desktop choice has switched the Desk on, so the applier finds it on and
        // does not run setup again.
        var lookLine: String?
        if let id = choices.look, result.now.desktop { lookLine = applyLook(id) }
        onApplied(result)
        var notes = result.lines.filter { $0 != SetupCopy.drawersFirstOnLine }
        if let lookLine { notes.append(lookLine) }
        if notes.isEmpty {
            onClose()
        } else {
            resultLines = notes
            said = true
        }
    }

    /// Not now, Cancel, the close button and Done after the notes: nothing more is saved.
    func dismiss() { onClose() }
}
