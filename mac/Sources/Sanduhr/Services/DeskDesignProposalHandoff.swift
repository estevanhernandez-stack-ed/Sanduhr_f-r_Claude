import AppKit
import Foundation
import Observation

/// The words of the Desk design review (Windows' `DeskReviewCopy`, with the Mac's own places).
enum DeskDesignReviewCopy {
    static let heading = "Claude suggests a Desk design"
    /// The heading of a design pasted from an AI chat in Set up Sanduhr: it names no product.
    static let pastedHeading = "An AI chat suggests a Desk design"
    static let changesTitle = "What changed"
    static let fontsTitle = "Fonts to install"
    static let nothingChanges = "This design leaves your Desk as it is."
    static let untitled = "A new look for your Desk"
    static let previewOnDesk = "Preview on the Desk"
    static let endPreview = "End preview"
    static let apply = "Apply"
    static let dismiss = "Dismiss"
    /// Shown instead of the preview's effect when the Desk is off (the preview needs it).
    static let deskOff = "Turn the Desk on to preview it."
    static let applyWaiting = "Apply waits until the font is installed."

    static func fontLine(family: String, link: String?) -> String {
        link.map { "\(family) is not installed. Get it from \($0), then install it." }
            ?? "\(family) is not installed. Install it to apply this design."
    }
}

/// A font a previewed design names that this Mac lacks, with the link to get it when the design gave a safe one.
struct DeskReviewFont: Equatable {
    let family: String
    let link: String?
    var line: String { DeskDesignReviewCopy.fontLine(family: family, link: link) }
}

/// What the banner shows for the design under review.
struct DeskDesignReviewModel: Equatable {
    let id: String
    let heading: String
    let name: String
    let note: String?
    let changesTitle: String
    let changes: [String]
    let missingFonts: [DeskReviewFont]
    let deskOff: Bool
    let previewing: Bool
    /// A nicer desktop is off: Apply still saves the design, for when it is turned on.
    var desktopOff = false

    /// The line under the heading while desktop is off, else nil.
    var applyNote: String? { SetupDesk.designNote(desktop: !desktopOff) }

    /// Apply is available once every font the design names is installed.
    var canApply: Bool { missingFonts.isEmpty }

    /// Why Preview on the Desk can't be pressed, or nil when it can (or is showing, and End preview takes its place).
    var previewHint: String? { deskOff && !previewing ? DeskDesignReviewCopy.deskOff : nil }

    /// A link the banner may show: absolute https only, no user info (the design's validator already held this).
    static func safeLink(_ link: String?) -> String? {
        guard let link, link.utf16.count <= 300, DeskDesign.linkProblem(link) == nil else { return nil }
        return link
    }
}

/// What a Desk preview draws. A nil field is left as the saved setting.
struct DeskDesignPreviewState: Equatable {
    var layout: DeskArrangement?
    var font: String?
    /// The Desk ink spec (`"ff2a6d,d16ba5"`), as `inkColor` stores it.
    var ink: String?
    var plate: Bool?
    var shadow: Bool?
    var weatherNickname: String?
    /// The neon glow and its strength (2.49): a design that sets either, or turns the glow off through `shadow: true`.
    var glow: Bool?
    var glowStrength: Double?
    /// The whole Launcher a design carries, drawn from memory.
    var launcher: LauncherModel?
}

/// The Desk side of a review, behind a seam so the review's tests need no Desk window.
@MainActor
protocol DeskDesignPreviewHost: AnyObject {
    /// The Desk is on, so a preview would be seen.
    var deskRunning: Bool { get }
    /// The Desk is taken (its layout is being arranged), so a design waits: Windows' `DeskBusy`.
    var deskBusy: Bool { get }
    /// Shows `preview` on the Desk, replacing a preview already up.
    func show(_ preview: DeskDesignPreviewState)
    /// Puts the Desk back as it was.
    func end()
}

/// Claude's proposed Desk designs, the app's half of `propose_desk` (spec 8); a port of Windows' `DeskDesignService`
/// review path, shaped like 2.36.0's `WidgetProposalHandoff`. The MCP server drops `desk-request.json` into Sanduhr's
/// Application Support folder; this takes it through the shared `HandoffWatch`, checks the design again
/// (`DeskDesignHandoff.decode`: the app never trusts the server), and holds a good one in memory only. Every request is
/// answered in `desk-result.json` (atomic, owner only). The request file is removed as soon as it is read, and one older
/// than ten minutes is dropped unanswered.
///
/// - A good design is held and answered `previewing`, with the lines of what it changes and any font this Mac lacks
///   (`fonts`: Windows answers a missing font the same way, and `needs_font` is the MCP server's own word for it before
///   the app is asked). The banner on Settings, Desk offers **Preview on the Desk**, **Apply** and **Dismiss**. Nothing is
///   drawn on the Desk until the user presses Preview.
/// - **Preview on the Desk** draws the design from memory: the layout, font, plate and shadow through
///   `DeskDesignPreview`, the ink through `DeskInkPreview` (so the message follows; the notch text does not). No saved setting is
///   written. Dismiss, Apply and a newer request take it down.
/// - **Apply** writes the design into the saved Desk settings (`DeskDesignApply.write`) and answers `applied`; it waits
///   while a font the design names is missing. **Dismiss** answers `rejected`, `dismissed`.
/// - A newer request answers the older one `rejected`, `replaced`. `busy` while Arrange Desk is active; `not_ready` with
///   no Desk wired or after Reset Sanduhr… ran.
/// - No setting lets Claude skip Apply for a whole design: the direct switches (messages, themes, song looks) are never
///   read here. Nothing here logs a design's name or content.
@MainActor
@Observable
final class DeskDesignProposalHandoff {
    static let shared = DeskDesignProposalHandoff()

    struct Paths {
        /// ~/Library/Application Support/Sanduhr: the request and result files, as `Paths.support_dir` in the MCP.
        var support: URL

        static var standard: Paths { Paths(support: HandoffFiles.support) }

        var request: URL { support.appendingPathComponent(DeskDesignHandoff.requestFile) }
        var result: URL { support.appendingPathComponent(DeskDesignHandoff.resultFile) }
    }

    /// A design waiting for the user: the request id, the design Sanduhr checked, the fonts it found missing.
    struct Review {
        let id: String
        let design: DeskDesign
        let fonts: [MissingFont]
        /// Pasted from the AI chat window: held in memory only, no notification and no result file.
        var pasted = false
    }

    /// The design waiting for the user, if any. In memory only: quitting Sanduhr drops it.
    private(set) var pending: Review?
    /// The pending design is on the Desk now (Preview on the Desk).
    private(set) var previewing = false
    /// One sentence when Preview on the Desk could not show it, else nil.
    private(set) var previewNote: String?
    /// Counts font changes, so the banner re-reads which fonts are still missing.
    private(set) var fontTick = 0

    @ObservationIgnored let paths: Paths
    /// The saved designs: Apply keeps the Desk it replaces and the design it writes here (additive: the undo snapshot is separate).
    @ObservationIgnored let designs: SavedDesignStore
    @ObservationIgnored private let defaults: DefaultsStore
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let installedFamilies: @MainActor () -> [String]
    /// How an app button's bundle id resolves, for the review's "Not installed on this Mac" lines; tests inject their own.
    @ObservationIgnored var launcherResolver: AppResolving = LaunchServicesResolver()
    /// The displays connected now (`DeskScreens.current()`); tests inject their own.
    @ObservationIgnored private let screens: @MainActor () -> [DeskScreenInfo]
    /// What the ink words auto and theme read now (the wallpaper and the widget theme's text color); tests inject their own.
    @ObservationIgnored private let inkContext: @MainActor ([DeskScreenInfo]) -> DeskInkContext
    /// The Desk side of a review; nil answers a design `not_ready` (tests, a build with no Desk).
    @ObservationIgnored var host: DeskDesignPreviewHost?
    /// A design arrived and waits (the notification is the caller's).
    @ObservationIgnored var onSuggestion: (@MainActor (DeskDesignReviewModel) -> Void)?
    /// The design was applied, dismissed or replaced (its notification can go).
    @ObservationIgnored var onDecided: (@MainActor (String) -> Void)?
    /// Every answer written (a test seam: the result file holds only the last).
    @ObservationIgnored var onAnswered: ((String, DeskAnswer) -> Void)?
    @ObservationIgnored private var watching = false

    /// - Parameters:
    ///   - defaults: The Desk defaults suite an Apply writes (the app's, or an isolated one in tests).
    ///   - installedFamilies: The font families this Mac has (the picker's list); tests inject their own.
    ///   - screens: The connected displays, for a piece's monitor; tests inject their own.
    ///   - inkContext: The wallpaper reading and theme text color the ink words resolve against (given the displays).
    ///   - designs: The saved-designs library; by default `designs/` in `paths.support`.
    init(paths: Paths = .standard, defaults: DefaultsStore = UserDefaults.desk, now: @escaping () -> Date = Date.init,
         installedFamilies: (@MainActor () -> [String])? = nil, screens: (@MainActor () -> [DeskScreenInfo])? = nil,
         inkContext: (@MainActor ([DeskScreenInfo]) -> DeskInkContext)? = nil, designs: SavedDesignStore? = nil) {
        self.paths = paths
        self.designs = designs ?? SavedDesignStore(dir: paths.support.appendingPathComponent("designs", isDirectory: true),
                                                   defaults: defaults, now: now)
        self.defaults = defaults
        self.now = now
        self.screens = screens ?? { DeskScreens.current() }
        self.inkContext = inkContext ?? { DeskInkContext.live(screens: $0) }
        self.installedFamilies = installedFamilies ?? {
            DeskFont.pickerFamilies(installed: NSFontManager.shared.availableFontFamilies)
        }
    }

    // MARK: - The file half

    /// Watches Sanduhr's folder (the shared HandoffWatch) and takes a request already waiting.
    func start(watch: HandoffWatch? = nil) {
        guard !watching else { return }
        watching = true
        (watch ?? .shared).add { [weak self] in self?.check() }
        check()
    }

    /// Reads and removes a waiting request, if there is one.
    func check() {
        guard let data = HandoffFiles.take(paths.request, maxBytes: DeskDesignHandoff.maxRequestBytes) else { return }
        receive(data)
    }

    /// One request's bytes, as read from the file.
    func receive(_ data: Data) {
        let request = DeskDesignHandoff.decode(data, now: now(), context: designContext())
        switch request.kind {
        case .discard:
            return
        case .refused:
            answer(request.id!, .refused(request.reasons))
        case .proposal:
            answer(request.id!, take(id: request.id!, validation: request.validation!))
        }
    }

    private func answer(_ id: String, _ answer: DeskAnswer) {
        onAnswered?(id, answer)
        HandoffFiles.writeOwnerOnly(DeskDesignHandoff.resultJson(id: id, answer: answer, now: now()), to: paths.result)
    }

    /// The rules' view of this Mac: its fonts, its displays and the display each placed piece is on.
    private func designContext() -> DeskDesignContext {
        let arrangement = DeskDesignLook.read(defaults).arrangement
        var displays: [String: DeskDisplay] = [:]
        for p in arrangement.pieces { displays[p.widget] = p.monitor }
        // get_desk's image names: the Launcher's own and every saved design's (a design may reuse them, never add one).
        return DeskDesignContext(installedFonts: installedFamilies(), monitors: screens(), displays: displays,
                                 launcherImages: designs.launcherImagesInUse())
    }

    // MARK: - The review

    /// A font the design names that this Mac has not: neither bundled, system, nor installed.
    func fontInstalled(_ family: String) -> Bool {
        if family.isEmpty || BundledFonts.bundled(family) != nil { return true }
        return installedFamilies().contains { $0.lowercased() == family.lowercased() }
    }

    private func missing(_ r: Review) -> [MissingFont] { r.fonts.filter { !fontInstalled($0.family) } }

    /// A design that passed the rules: held for the banner, never written here. The direct switches are deliberately not
    /// read: a whole design always waits for Apply.
    private func take(id: String, validation: DeskValidation) -> DeskAnswer {
        guard !ResetGate.isOn, let host, let design = validation.design else { return .notReady }
        if host.deskBusy {
            return DeskAnswer(DeskAnswer.rejected, reason: "busy",
                reasons: [DeskReason("design", "the Desk is busy (its layout is being arranged); ask the user to finish arranging, then propose the design again")])
        }
        replacePending()
        let fonts = validation.fonts.filter { !fontInstalled($0.family) }
        let review = Review(id: id, design: design, fonts: fonts)
        pending = review
        previewNote = nil
        let changes = changeLines(for: review)
        if let model { onSuggestion?(model) }
        return DeskAnswer(DeskAnswer.previewing, fonts: fonts.isEmpty ? nil : fonts, changes: changes.isEmpty ? nil : changes)
    }

    /// The Desk's rules for a pasted design, with this Mac's fonts: `propose_desk`'s own validator, unchanged.
    func validatePasted(_ node: PackValue) -> DeskValidation {
        DeskDesign.validate(node, context: designContext())
    }

    /// A design pasted from the AI chat window that passed `validatePasted`: held for the review like a proposal, in memory
    /// only, with a neutral heading. No result file is written and no notification is raised; Apply, Dismiss and a newer
    /// design behave as for a proposal. While desktop is off the review says Apply saves it for later.
    func proposePasted(_ validation: DeskValidation) -> DeskAnswer {
        guard !ResetGate.isOn, host != nil, let design = validation.design else { return .notReady }
        if host?.deskBusy == true {
            return DeskAnswer(DeskAnswer.rejected, reason: "busy",
                reasons: [DeskReason("design", "the Desk is busy (its layout is being arranged); finish arranging, then try again")])
        }
        replacePending()
        let fonts = validation.fonts.filter { !fontInstalled($0.family) }
        var review = Review(id: "paste", design: design, fonts: fonts)
        review.pasted = true
        pending = review
        previewNote = nil
        let changes = changeLines(for: review)
        return DeskAnswer(DeskAnswer.previewing, fonts: fonts.isEmpty ? nil : fonts, changes: changes.isEmpty ? nil : changes)
    }

    /// A newer design takes the place of the one waiting: the older one is answered `replaced`.
    private func replacePending() {
        guard let old = pending else { return }
        pending = nil
        endPreview()
        if old.pasted { return }
        onDecided?(old.id)
        answer(old.id, DeskAnswer(DeskAnswer.rejected, reason: "replaced",
                                  reasons: [DeskReason("design", "replaced by a newer proposal")]))
    }

    private func changeLines(for r: Review) -> [String] {
        let current = DeskDesignLook.read(defaults)
        let screens = screens()
        let next = DeskDesignApply.merged(current, r.design, screens: screens, inkContext: inkContext(screens))
        return DeskDesignApply.changes(from: current, to: next, available: { [self] in fontInstalled($0) },
                                       screens: screens, inkWord: DeskInkWord.word(of: r.design.ink),
                                       launcherResolver: launcherResolver)
    }

    /// What the banner shows for the pending design, nil with none.
    var model: DeskDesignReviewModel? {
        guard let p = pending else { return nil }
        _ = fontTick
        var lines = changeLines(for: p)
        if lines.isEmpty { lines = [DeskDesignReviewCopy.nothingChanges] }
        let name = p.design.name ?? DeskDesignReviewCopy.untitled
        return DeskDesignReviewModel(
            id: p.id, heading: p.pasted ? DeskDesignReviewCopy.pastedHeading : DeskDesignReviewCopy.heading, name: name, note: p.design.note,
            changesTitle: DeskDesignReviewCopy.changesTitle, changes: lines,
            missingFonts: missing(p).map { DeskReviewFont(family: $0.family, link: DeskDesignReviewModel.safeLink($0.link)) },
            deskOff: !(host?.deskRunning ?? false), previewing: previewing,
            desktopOff: !SetupDesk.desktopOn())
    }

    /// The state a preview draws: only the fields the design sets. A font this Mac lacks previews in the nearest look
    /// it has; the design keeps the family it asked for.
    private func previewState(_ p: Review) -> DeskDesignPreviewState {
        let current = DeskDesignLook.read(defaults)
        let screens = screens()
        let next = DeskDesignApply.merged(current, p.design, screens: screens, inkContext: inkContext(screens))
        var state = DeskDesignPreviewState()
        if p.design.layout != nil { state.layout = next.arrangement }
        if let asked = p.design.font {
            state.font = DeskDesignApply.previewFont(DeskDesignApply.fontSetting(asked)) { [self] in fontInstalled($0) }
        }
        if p.design.ink != nil { state.ink = next.ink }
        if p.design.plate != nil { state.plate = next.plate }
        if p.design.shadow != nil { state.shadow = next.shadow }
        // The shadow and the glow are one or the other, so either field can move the glow.
        if p.design.glow != nil || p.design.shadow != nil {
            state.glow = next.glow
            if p.design.glow != nil { state.glowStrength = next.glowStrength }
        }
        if p.design.weatherNickname != nil { state.weatherNickname = next.weatherNickname }
        if p.design.launcher != nil { state.launcher = next.launcher }
        return state
    }

    /// Preview on the Desk. False (and `previewNote` says why) when the Desk is off. A preview already up is replaced.
    @discardableResult
    func previewOnDesk() -> Bool {
        guard let p = pending, let host else { return false }
        guard host.deskRunning else { previewNote = DeskDesignReviewCopy.deskOff; return false }
        host.show(previewState(p))
        previewing = true
        previewNote = nil
        return true
    }

    /// Takes the preview down: the Desk is as it was. Nothing is answered (the design still waits).
    func endPreview() {
        guard previewing else { return }
        previewing = false
        host?.end()
    }

    /// The Mac's font set changed: the banner re-reads the missing fonts, and a preview up draws with the new font.
    func fontsChanged() {
        fontTick &+= 1
        if previewing { previewOnDesk() }
    }

    /// Dismiss: nothing is written, the preview goes, and the caller is told.
    func dismiss() {
        guard let p = pending else { return }
        pending = nil
        endPreview()
        previewNote = nil
        if p.pasted { return }
        onDecided?(p.id)
        answer(p.id, DeskAnswer(DeskAnswer.rejected, reason: "dismissed",
                                reasons: [DeskReason("design", "dismissed by the user")]))
    }

    /// Apply: writes the design into the saved Desk settings, takes the preview down and tells the caller. Waits while a
    /// font the design names is missing.
    func apply() {
        guard let p = pending, missing(p).isEmpty else { return }
        pending = nil
        previewNote = nil
        let current = DeskDesignLook.read(defaults)
        let screens = screens()
        let next = DeskDesignApply.merged(current, p.design, screens: screens, inkContext: inkContext(screens))
        let changes = DeskDesignApply.changes(from: current, to: next, available: { [self] in fontInstalled($0) },
                                              screens: screens, inkWord: DeskInkWord.word(of: p.design.ink),
                                              launcherResolver: launcherResolver)
        // The library first (a failure is logged and never stops the Apply: the undo snapshot below still protects it).
        designs.keepBefore(current, incomingName: p.design.name)
        DeskDesignApply.recordBefore(next, over: current, name: p.design.name, now: now(), in: defaults)
        DeskDesignApply.write(next, over: current, to: defaults)
        designs.keepApplied(next, name: p.design.name)
        endPreview()   // the preview gives way to what was written
        if p.pasted { return }
        onDecided?(p.id)
        answer(p.id, DeskAnswer(DeskAnswer.applied, changes: changes.isEmpty ? nil : changes))
    }
}

/// The running app's side: the layout, font, plate and shadow go to `DeskDesignPreview`, the ink to `DeskInkPreview`
/// (the message follows it; the notch text does not, since 2.49.0). The previews are the app's shared ones; tests pass their own.
@MainActor
final class DeskDesignDeskHost: DeskDesignPreviewHost {
    private let controllerOverride: DeskController?
    private let preview: DeskDesignPreview
    private let ink: DeskInkPreview

    init(controller: DeskController? = nil, preview: DeskDesignPreview? = nil, ink: DeskInkPreview? = nil) {
        self.controllerOverride = controller
        self.preview = preview ?? .shared
        self.ink = ink ?? .shared
    }

    private var controller: DeskController { controllerOverride ?? .shared }

    var deskRunning: Bool { controller.running }
    var deskBusy: Bool { controller.model.arrange.active }

    func show(_ state: DeskDesignPreviewState) {
        // One preview at a time: a widget proposal's palette uses the same ink.
        WidgetProposalHandoff.shared.endPreview()
        preview.layout = state.layout
        preview.font = state.font
        preview.plate = state.plate
        preview.shadow = state.shadow
        preview.glow = state.glow
        preview.glowStrength = state.glowStrength
        preview.weatherNickname = state.weatherNickname
        preview.launcher = state.launcher
        ink.showDeskDesignInk(state.ink)
    }

    func end() {
        preview.clear()
        ink.clear()
    }
}

extension DeskDesignProposalHandoff {
    /// The app's wiring: the Desk preview host, the suggestion notification, and the font watch.
    func startForApp() {
        host = DeskDesignDeskHost()
        onSuggestion = { Notifier.shared.suggestDeskDesign($0) }
        onDecided = { Notifier.shared.clearDeskDesignSuggestion(id: $0) }
        NotificationCenter.default.addObserver(forName: NSFont.fontSetChangedNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.fontsChanged() }
        }
        start()
    }
}
