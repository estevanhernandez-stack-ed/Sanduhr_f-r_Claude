import Foundation
import EventKit
import Observation
import CoreGraphics
import AppKit

struct Meeting: Identifiable, Equatable {
    let id: String
    let time: String
    let title: String
    let start: Date
    let end: Date
    /// Join link found in the event (Teams, Zoom, Google Meet, Webex), if any.
    let link: URL?
    /// Short name for the link's service, shown after the title on the desktop.
    let service: String?

    /// While streamer mode is on a meeting's title is "Meeting"; the time, the link and the rest stay.
    func masked(_ mask: StreamerMask) -> Meeting {
        guard mask.on else { return self }
        return Meeting(id: id, time: time, title: mask.meeting(title), start: start, end: end, link: link, service: service) // streamer: masked — a meeting's title
    }
}

/// What the Desk says about Calendar access, by authorization status. Pure, so each status is
/// tested; DeskModel reads the status and draws the note.
enum CalendarAccess {
    static let deniedNote = "Allow Sanduhr in Settings, Privacy, Calendars"
    static let writeOnlyNote = "Sanduhr needs Full Access in Settings, Privacy, Calendars"
    static let restrictedNote = "Calendar access is restricted on this Mac"

    /// Privacy & Security, Calendars in System Settings.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!

    /// The note under the meetings, or nil when there is nothing to explain (full access, or
    /// not asked yet: the request is on its way).
    static func note(for status: EKAuthorizationStatus) -> String? {
        switch status {
        case .fullAccess, .notDetermined: return nil
        case .writeOnly: return writeOnlyNote
        case .restricted: return restrictedNote
        case .denied: return deniedNote
        @unknown default: return deniedNote
        }
    }

    /// macOS shows its prompt only while the status is not determined; asking later does nothing.
    static func shouldRequest(_ status: EKAuthorizationStatus) -> Bool { status == .notDetermined }
}

/// What the meetings piece and the meetings menu say with no meeting left today.
enum MeetingsCopy {
    /// "Nothing else on the calendar today" after the day's last meeting; "Nothing on the
    /// calendar today" on a day that had none (Settings v2, slice 1).
    static func none(hadEarlier: Bool) -> String {
        hadEarlier ? "Nothing else on the calendar today" : "Nothing on the calendar today"
    }
}

/// Today's remaining timed meetings, read straight from macOS Calendar (no icalBuddy).
/// Refreshes every 5 minutes and whenever Calendar reports a change.
@Observable
final class DeskModel {
    var meetings: [Meeting] = []
    /// Today had a timed meeting that has already ended, so an empty list says "else".
    var hadEarlierMeetings = false
    var calendarNote: String?
    /// The line where the meetings go when none is left today.
    var noMeetingsLine: String { MeetingsCopy.none(hadEarlier: hadEarlierMeetings) }
    /// One row per Claude limit for the meters piece, in the widget's order, hidden limits left out.
    var meters: [DeskMeterRow] = []
    /// Every limit the server reported with a utilization, hidden or not, in the widget's order:
    /// Settings, Alerts, Each limit lists these, so a hidden limit can be shown again.
    var reportedTiers: [Tier] = []
    /// The reported limits believed temporary (LimitLifetime): only these get Settings' "Show
    /// this limit" switch.
    var temporaryTiers: Set<Tier> = []
    /// One line of Claude usage, or nil when there is none.
    var claudeLine: String?
    /// The line in two pieces (DeskClaudeText.parts): with two or more accounts the Desk draws the
    /// label as its own clickable element, which cycles to the next account.
    var claudeParts: DeskClaudeText.Parts?
    /// The numbers are older than 15 minutes or the sign-in was refused; the meters and the
    /// line draw dimmed.
    var claudeLineIsStale = false
    /// The widget's session key or Cloudflare clearance was refused.
    var signInNeeded = false
    /// DeskUsage.firstSignIn: the sign-in line asks to sign in, not to sign in again.
    var firstSignIn = false
    /// SignInReminder: off, the meters block draws no sign-in line.
    var signInReminder = true
    /// An account switch is under way (AccountSwitchFade): the meters and the line keep the old
    /// account's layout, drawn unseen, until the new numbers fade in.
    var veiled = false
    /// The switch's fetch outlasts the fade: the faint "switching account…".
    var switchNote = false
    /// Today's usual line from MessageEngine (messages.txt, or the pin), or nil when there is none.
    var message: String?
    /// Today's date lines (item 69), drawn above the usual line; empty on most days.
    var specialMessages: [String] = []
    /// On special days: Stack, Take turns or Scroll (MessageSpecialMode), and how long each line
    /// shows while they take turns.
    var specialMode: MessageSpecialMode = .stack
    var specialSeconds: Double = MessageSpecialMode.defaultSeconds
    /// While the lines take turns: which of `messageLines` shows. Moves with the clock
    /// (MessageSpecialMode.index), rests while the Desk can't be seen.
    var cycleIndex = 0
    @ObservationIgnored private var cycleTimer: Timer?

    /// Everything the message piece draws today, in cycle order: the date's lines, then the usual one.
    var messageLines: [String] { specialMessages + [message].compactMap { $0 } }
    /// Take turns or Scroll on a special day.
    var cycling: Bool {
        MessageSpecialMode.cycles(specialMode, today: MessageEngine.Today(special: specialMessages, usual: message))
    }
    /// The line showing now while they take turns, nil otherwise.
    var cycleLine: String? {
        guard cycling else { return nil }
        let lines = messageLines
        return lines[cycleIndex % lines.count]
    }
    /// For places with room for one line (the notch): the line taking its turn, else the first
    /// special line, else the usual one.
    var oneLineMessage: String? { cycleLine ?? specialMessages.first ?? message }

    /// Moves the turn to the clock's line and waits for the next change; while the Desk can't be
    /// seen (`motionPaused`) the turn holds and nothing waits. Nothing runs without a cycle.
    func updateCycle(now: Date = Date()) {
        cycleTimer?.invalidate()
        cycleTimer = nil
        guard cycling, !motionPaused else { return }
        let index = MessageSpecialMode.index(at: now, count: messageLines.count, seconds: specialSeconds)
        if cycleIndex != index { cycleIndex = index }
        let wait = MessageSpecialMode.nextChange(after: now, seconds: specialSeconds).timeIntervalSince(now)
        cycleTimer = Timer.scheduledTimer(withTimeInterval: max(0.05, wait), repeats: false) { [weak self] _ in
            self?.updateCycle()
        }
    }

    /// The saved On special days choice and timing (Settings, Message).
    func applySpecialSettings(mode: MessageSpecialMode, seconds: Double, now: Date = Date()) {
        if specialMode != mode { specialMode = mode }
        if specialSeconds != seconds { specialSeconds = seconds }
        updateCycle(now: now)
    }
    /// Nobody can see the Desk (covered, screens asleep, screen saver, session switched away):
    /// the message's {shimmer} rests (MessageMotion). Set by DeskController.
    var motionPaused = false {
        didSet { if motionPaused != oldValue { companion.setPaused(motionPaused) } }
    }
    /// The companion piece's runtime (CompanionDriver): idle unless the piece shows.
    @ObservationIgnored let companion = CompanionDriver()
    /// A widget proposal under review shows its sprite as the companion (WidgetProposalHandoff): the piece is drawn
    /// for the preview even while Hidden. Observed, so DeskView adds or drops it. Nothing is saved.
    private(set) var widgetPreviewsCompanion = false

    /// Puts a proposed sprite on the Desk as the companion, or (nil) takes it off and gives the Desk back what it
    /// had: the saved companion pack, and the piece only if the layout places it.
    func setWidgetPreview(companion preview: CompanionPreview?) {
        let on = preview != nil
        if widgetPreviewsCompanion != on { widgetPreviewsCompanion = on }
        companion.setPreview(preview)
    }
    /// Height of the menu bar strip at the top of the screen, so top slots sit below it.
    var topInset: CGFloat = 0
    /// How far the Dock reaches into the screen on each side (item 56, DockFollower): the Desk's
    /// corners on that side sit this much further in. Changes with an animation while an
    /// auto-hiding Dock comes and goes.
    var dockInsets = DockInsets()
    /// The auto-hiding Dock's slide on each Desk window besides the main one (2.45, DockFollower),
    /// by window key: what its DeskView lays out against in place of its geometry's reservation,
    /// changed in place with the slide's animation, so no window is rebuilt per slide.
    var extraDockInsets: [DeskDisplay: DockInsets] = [:]
    /// OLED care's drift step (OledDrift), nil while OLED care is off: each piece sits at the orbit's
    /// offset for it. Set by OledCareController inside one animation per step.
    var oledStep: Int?
    /// The Desk window's size in points, the area the drift is clamped to (0 until the window is built).
    var deskSize: CGSize = .zero
    /// The camera notch in window coordinates (top-left origin), or nil on screens without one.
    var notchRect: CGRect?
    /// The connected displays, named (DeskScreens.current), as of the last window build; empty
    /// before the first. The main window's DeskView draws its share by them (DeskWindowPlan); empty,
    /// it draws every piece, as before 2.44. The geometry above is the main window's.
    var screens: [DeskScreenInfo] = []
    /// The main window's DeskView saw the windows besides the main one change (a layout change put a
    /// piece on another display or took the last one off it): DeskController builds or drops them.
    @ObservationIgnored var onExtraScreensChange: (([DeskScreenInfo]) -> Void)?

    /// The layout the Desk draws: Arrange's working copy, else a Desk design's preview, else
    /// `saved`, with the companion a widget proposal previews and the setup's desktop switch applied.
    @MainActor func drawnArrangement(saved: String) -> DeskArrangement {
        var arrangement = arrange.working ?? DeskDesignPreview.shared.layout ?? DeskArrangement(saved)
        // A proposed sprite is previewed even while the piece is Hidden (WidgetProposalHandoff); never saved.
        if widgetPreviewsCompanion, arrangement.placement("companion") == nil {
            arrangement.pieces.append(DeskPlacement(widget: "companion", anchor: DeskArrangement.defaultAnchor("companion")))
        }
        return SetupDesk.visible(arrangement, desktop: desktopOn)
    }
    /// What the Desk is told about Codex and Primary (2.46); `claudeOnly` on a Mac with only Claude on,
    /// where every piece draws exactly as before there were sources. Set by `updateSources`.
    private(set) var sourceInput = DeskSourceInput.claudeOnly
    /// A piece set to Codex: its rows, gauges, line and staleness. Empty while Codex is off.
    private(set) var codexView = DeskSourceView()
    /// A combined piece with two sources: Claude's rows with the shared windows joined. Empty with one source.
    private(set) var combinedView = DeskSourceView()
    /// Claude has numbers, or a sign-in line to draw (`DeskSourceRows.resolve`).
    private var claudePresent = false
    private var claudeNumbers = false
    /// The Claude meters, short enough for the notch: "5h 7%  wk 63%".
    var claudeCompact: String?
    /// The `claude` piece's compact two-row form (slim style), nil when there is nothing to say.
    var claudeTwoRows: DeskClaudeCompact?
    /// The session and week limits as the `claude` piece's ring and ticks styles draw them, hidden
    /// limits included (the line reads session and week whatever the cards show); empty while a
    /// sign-in is needed.
    var claudeGauges: [DeskMeterStyleModel.Gauge] = []
    /// What plays, after Now Playing's hide rules (NowPlayingController), nil for nothing to show.
    /// In memory only.
    var nowPlaying: NowPlayingInfo?
    /// The system piece's newest reading (CPU, memory, disk), nil while it is not sampled. In memory
    /// only: read locally, never sent or stored.
    var telemetry: TelemetrySample?
    /// Runs only while the Desk runs and the layout places the system piece (`syncTelemetry`).
    @ObservationIgnored var telemetrySampler = TelemetrySampler()
    @ObservationIgnored private var telemetryLayout: String?
    /// What the weather piece draws: the saved place and nickname with the service's newest reading.
    /// In memory only; the reading is never stored.
    var weather = DeskWeatherShown()
    /// Runs only while the Desk runs and the layout places the weather piece (`syncWeather`).
    @ObservationIgnored var weatherService = WeatherService()
    /// The watchers that show (item 66), most urgent first: every watcher but the work ones while
    /// demo mode is on (WatcherBoard.shown). In memory only. Set by WatcherStore.
    var watchers: [Watcher] = []
    /// Every watcher, before the demo filter.
    @ObservationIgnored private(set) var allWatchers: [Watcher] = []
    /// While the notch plays a watcher's intro (WatcherIntro: the full line once, then the short
    /// one), when it ends; nil at rest. Observed, so the wings' width follows the phase.
    var watcherIntroUntil: Date?
    /// The top watcher's id and state the last intro was for (WatcherIntro.key).
    @ObservationIgnored private var watcherIntroKey: String?
    @ObservationIgnored private var watcherIntroTimer: Timer?
    /// Reduce Motion: no intro, straight to rest. A seam for the tests.
    @ObservationIgnored var reduceMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Every Desk window's reported frames (DeskFrames), by window: `.main`, or the display id of a
    /// window besides it (DeskWindowElements.key). A piece on All displays reports into each copy's
    /// window, so every copy takes clicks (2.45). One display: the main window's alone, as before.
    @ObservationIgnored private(set) var windowFrames: [DeskDisplay: DeskFrames] = [.main: DeskFrames()]

    /// The main window's frames: what the frame properties below read and write.
    var frames: DeskFrames {
        get { windowFrames[.main] ?? DeskFrames() }
        set { setFrames(in: .main) { $0 = newValue } }
    }

    /// A window's frames; empty for a window that has reported none.
    func frames(in window: DeskDisplay) -> DeskFrames { windowFrames[window] ?? DeskFrames() }

    /// Click areas that move, read when Desk hit-tests instead of reported, by window: a Launcher piece's Active
    /// sprites where they stand now (LauncherSprites.clickFrames), by button index. Reporting each step re-ran the
    /// mouse-through pass ten times a second per sprite.
    @ObservationIgnored var liveLauncherFrames: [DeskDisplay: () -> [Int: CGRect]] = [:]

    /// A window's frames with its moving click areas where they are now: what the hit test and the close pointer
    /// watch read.
    func hitFrames(in window: DeskDisplay) -> DeskFrames {
        var f = frames(in: window)
        if let live = liveLauncherFrames[window] {
            for (i, r) in live() { f.launcherFrames[i] = r }
        }
        return f
    }

    /// Changes one window's frames (a view reported, onDeskFrame); a change that moves anything tells
    /// DeskController (onHitAreasChange).
    func setFrames(in window: DeskDisplay, _ change: (inout DeskFrames) -> Void) {
        var f = frames(in: window)
        change(&f)
        guard windowFrames[window] != f else { return }
        windowFrames[window] = f
        onHitAreasChange?()
    }

    /// The windows besides the main one were built again: frames of windows that are gone go too.
    /// The main window's always stay.
    func keepFrames(for windows: Set<DeskDisplay>) {
        windowFrames = windowFrames.filter { $0.key == .main || windows.contains($0.key) }
    }
    /// Each Desk watcher row's frame (SwiftUI global coordinates), keyed by watcher id: a click
    /// opens its link, a two-finger click opens the watcher menu.
    var watcherRowFrames: [String: CGRect] { get { frames.watcherRowFrames } set { frames.watcherRowFrames = newValue } }
    /// The Desk's watcher stack as a whole, or .zero when it is not drawn (the pointer watch).
    var watchersFrame: CGRect { get { frames.watchersFrame } set { frames.watchersFrame = newValue } }
    /// Where the strip under the camera draws the watcher line, same coordinates.
    var stripWatcherFrame: CGRect { get { frames.stripWatcherFrame } set { frames.stripWatcherFrame = newValue } }
    /// Where the meeting list sits in the window (SwiftUI global coordinates, top-left origin).
    /// The app delegate lets clicks through everywhere except here, so the rows can be clicked.
    var meetingsFrame: CGRect { get { frames.meetingsFrame } set { frames.meetingsFrame = newValue } }
    /// Each meeting row's frame, same coordinates, keyed by meeting id. Clicks are matched here.
    var rowFrames: [String: CGRect] { get { frames.rowFrames } set { frames.rowFrames = newValue } }
    /// Where the meters sit in the window, same coordinates, or .zero when they are not drawn.
    /// The window takes the mouse here for the two-finger limit menu; a plain click does nothing.
    var metersFrame: CGRect { get { frames.metersFrame } set { frames.metersFrame = newValue } }
    /// Each meter row's frame, same coordinates: a two-finger click opens that limit's menu.
    var meterRowFrames: [Tier: CGRect] { get { frames.meterRowFrames } set { frames.meterRowFrames = newValue } }
    /// Where the calendar note sits, same coordinates, or .zero when it is not drawn. A click
    /// here opens System Settings at Privacy & Security, Calendars.
    var noteFrame: CGRect { get { frames.noteFrame } set { frames.noteFrame = newValue } }
    /// Where the account label at the start of the claude line sits, same coordinates, or .zero
    /// with one account or no line. A click here switches to the next account.
    var accountFrame: CGRect { get { frames.accountFrame } set { frames.accountFrame = newValue } }
    /// Where the Desk's now playing line sits, same coordinates. A click plays or pauses.
    var nowPlayingFrame: CGRect { get { frames.nowPlayingFrame } set { frames.nowPlayingFrame = newValue } }
    /// Where the text in the strip under the camera sits, same coordinates (clickable while it
    /// shows now playing).
    var stripFrame: CGRect { get { frames.stripFrame } set { frames.stripFrame = newValue } }
    /// Where the strip's Next button sits while paused (item 53b), same coordinates. A click skips.
    var stripNextFrame: CGRect { get { frames.stripNextFrame } set { frames.stripNextFrame = newValue } }
    /// The camera and mic indicators that show (item 67), after their switches: in-use booleans
    /// only, never which app. Set by AVIndicatorController.
    var avIndicators = AVIndicators()
    /// Where they draw now (AVIndicatorPlacement). Set by AVIndicatorController.
    var avSpot = AVIndicatorSpot.none
    /// The last indicators that showed: what the slot beside the camera draws while it fades out,
    /// so it fades the dot that was there rather than going blank. Set by AVIndicatorController.
    var avDrawn = AVIndicators()
    /// Where the strip under the camera draws them, same coordinates: a click opens their menu.
    var stripAVFrame: CGRect { get { frames.stripAVFrame } set { frames.stripAVFrame = newValue } }
    /// Where the clock, the message and the claude line sit, same coordinates. Click areas only
    /// while "Clock and message take clicks" is on (DeskPieceClicks).
    var clockFrame: CGRect { get { frames.clockFrame } set { frames.clockFrame = newValue } }
    var messageFrame: CGRect { get { frames.messageFrame } set { frames.messageFrame = newValue } }
    var claudeLineFrame: CGRect { get { frames.claudeLineFrame } set { frames.claudeLineFrame = newValue } }
    /// The main window's slanted stacks: each one's tilt and top left in the global space the frames
    /// above are in (the fold), by anchor; reported by DeskFoldStack. A stack that stands upright has
    /// none. The frames above are the boxes around what is drawn (SwiftUI reports a slanted view's
    /// bounds); `elements(on:)` recovers each one's layout frame and attaches the slant. Every other
    /// window keeps its own beside its frames (DeskFrames.folds, 2.45).
    var folds: [DeskAnchor: DeskFold] { frames.folds }

    /// Changes one window's fold at `anchor` (DeskFoldStack); nil clears it. Clearing one that is not
    /// there changes nothing, so a stack going with its window leaves no empty frames behind.
    func setFold(_ fold: DeskFold?, at anchor: DeskAnchor, in window: DeskDisplay = .main) {
        guard frames(in: window).folds[anchor] != fold else { return }
        setFrames(in: window) { $0.folds[anchor] = fold }
    }

    /// Called when a clickable piece moves or comes and goes (DeskController takes the mouse there).
    @ObservationIgnored var onHitAreasChange: (() -> Void)?
    /// "A nicer desktop" (setup spec, section 10): off, the Desk draws none of its pieces and the saved
    /// layout is left alone. Set from the stored setup at start and on `.sanduhrSetupDidChange`.
    var desktopOn = true
    /// Arrange mode (item 60): the layout being edited on the desktop, nil-session outside it.
    let arrange = DeskArrangeMode()
    /// Alert pulses so far, per source and limit (Settings, Alerts, Where alerts show). A meter row pulses
    /// when the count it reads goes up (`DeskPulses.trigger`): a Claude row on Claude's, a Codex row on Codex's.
    var pulses: [DeskPulseKey: Int] = [:]
    /// Every pulse so far, whatever the limit; the notch island pulses when it goes up.
    var pulseCount = 0

    /// The widget's last numbers (see `update`).
    @ObservationIgnored private var usage = DeskUsage()
    /// Streamer mode's mask (AppDelegate hands over the shared one and every change to it): the
    /// Claude line names the account by its codename while it is on. Setting it redraws the line.
    @ObservationIgnored var streamerMask: StreamerMask = .off {
        didSet {
            streamerStamp &+= 1
            refreshClaude()
            remaskMeetings()
            setWatchers(allWatchers)
        }
    }
    /// Bumped with every new mask, so a piece that reads the mask while drawing (the weather) redraws when it changes.
    private(set) var streamerStamp = 0
    /// Today's meetings with their real titles; `meetings` is what the Desk and the notch draw.
    @ObservationIgnored private var realMeetings: [Meeting] = []
    /// The numbers last handed over, for Settings' previews (item 68): they feed their own model
    /// the same input, so its rows come from the same functions.
    var lastUsage: DeskUsage { usage }

    /// Replaced when access turns full: a store made before the grant can keep the old answer.
    @ObservationIgnored private var store = EKEventStore()
    /// The status seen at the last check, so a change to full access is noticed once.
    @ObservationIgnored private var calendarStatus: EKAuthorizationStatus?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var claudeTimer: Timer?
    @ObservationIgnored private var storeObserver: NSObjectProtocol?
    @ObservationIgnored private var defaultsObserver: NSObjectProtocol?

    func start() {
        // Calendar access is asked only when meetings are on (Desk settings, General).
        if Self.meetingsOn { requestCalendar() }
        observeStore()
        observeMeterSettings()
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            self?.refreshEvents()
        }
        syncTelemetry()
        MainActor.assumeIsolated { weatherService.onUpdate = { [weak self] in self?.weatherChanged() } }
        MessageEngine.ensureFile()
        refreshClaude()
        refreshMessage()
        claudeTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.refreshClaude()
            self?.refreshWeatherStale()
            if self?.demo != true { self?.refreshMessage() }   // picks up messages.txt edits within a minute
            // A grant made in System Settings shows within a minute, no relaunch.
            if self?.calendarStatus != .fullAccess { self?.recheckCalendar() }
        }
    }

    private static var meetingsOn: Bool { UserDefaults.desk.object(forKey: "showMeetings") as? Bool ?? true }

    /// A Meters setting changed in Settings: restyle the rows now, not at the next minute.
    /// Any in-process defaults change counts (cheap: unchanged rows are not reassigned). A
    /// `defaults write` from another process posts nothing; the minute refresh picks that up.
    private func observeMeterSettings() {
        guard defaultsObserver == nil else { return }
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.refreshMeterWarnings()
            self?.syncTelemetry()
            self?.syncWeather()
        }
    }

    /// Whether the system piece wants readings: the Desk runs (`timer` exists), the saved layout places
    /// it and demo mode is off (demo shows made-up readings). Starts or stops the sampler to match, so
    /// there is no timer while the Desk is hidden or the piece is not placed. Cheap when the layout is
    /// unchanged, which is what most defaults changes are.
    func syncTelemetry() {
        applyTelemetry(running: timer != nil, layout: syncLayout())
    }

    /// The layout the polling pieces decide from: the saved words filtered by "A nicer desktop", so
    /// with it off nothing is placed and no sampler or weather request runs (setup D7).
    func syncLayout(saved: String? = nil) -> String {
        SetupDesk.visibleWords(saved ?? UserDefaults.desk.string(forKey: "layout") ?? DeskLayout.standard,
                               desktop: desktopOn)
    }

    /// `syncTelemetry` with its inputs given, so the rule tests without a running Desk.
    func applyTelemetry(running: Bool, layout: String) {
        if running, layout == telemetryLayout, !demo { return }
        telemetryLayout = running ? layout : nil
        let wants = running && !demo && DeskArrangement(layout).placement("telemetry") != nil
        telemetrySampler.onSample = { [weak self] in self?.setTelemetry($0) }
        if wants { telemetrySampler.start() } else { telemetrySampler.stop() }
    }

    /// Whether the weather piece wants a forecast: the Desk runs, the layout places it and demo mode is
    /// off (demo shows a made-up reading). Reads the saved place and nickname into `weather`, then starts
    /// or stops the service to match, so there is no timer while the Desk is hidden or the piece is not
    /// placed. Called wherever `syncTelemetry` is, and when Settings, Weather changes.
    func syncWeather() {
        applyWeather(running: timer != nil, layout: syncLayout())
    }

    /// `syncWeather` with its inputs given, so the rule tests without a running Desk.
    func applyWeather(running: Bool, layout: String, settings: DeskWeatherSettings = .load(), now: Date = Date()) {
        let placed = MainActor.assumeIsolated { WeatherService.isPlaced(layout: layout) }
        if !demo {
            var next = weather
            next.place = settings.place
            next.nickname = settings.nickname
            if settings.place == nil { next.reading = nil }
            if next != weather { weather = next }
        }
        MainActor.assumeIsolated {
            weatherService.onUpdate = { [weak self] in self?.weatherChanged() }
            // The settings this call was given decide, so a caller (or a test) without a place never
            // reaches a service that would read a place from the saved settings.
            weatherService.sync(running: running && !demo, placed: placed && settings.place != nil)
        }
    }

    private func weatherChanged(now: Date = Date()) {
        guard !demo else { return }
        var next = weather
        next.reading = MainActor.assumeIsolated { weatherService.latest }
        next.stale = next.reading.map { WeatherSchedule.isStale($0, now: now) } ?? false
        if next != weather { weather = next }
    }

    /// A reading goes stale after 3 hours with no redraw to say so: the minute timer re-checks it.
    private func refreshWeatherStale(now: Date = Date()) {
        guard !demo, let reading = weather.reading else { return }
        let stale = WeatherSchedule.isStale(reading, now: now)
        if stale != weather.stale { weather.stale = stale }
    }

    private func setTelemetry(_ sample: TelemetrySample?) {
        if sample != telemetry { telemetry = sample }
    }

    private func observeStore() {
        if let storeObserver { NotificationCenter.default.removeObserver(storeObserver) }
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in self?.refreshEvents() }
    }

    /// Asks for Calendar access (macOS shows its prompt only the first time) and loads today's
    /// meetings. Runs when Desk starts with meetings on, and when meetings are switched on later:
    /// new installs start with them off.
    func requestCalendar() {
        let status = EKEventStore.authorizationStatus(for: .event)
        guard CalendarAccess.shouldRequest(status) else { applyCalendar(status); return }
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.applyCalendar(EKEventStore.authorizationStatus(for: .event))
            }
        }
    }

    /// Reads the authorization again: when Sanduhr becomes active, when Settings opens and each
    /// minute while access is not full. Only while meetings are on. Asks if never asked.
    func recheckCalendar() {
        guard Self.meetingsOn else { return }
        requestCalendar()
    }

    /// Shows the note for `status`, or, on full access, loads the meetings. A change to full
    /// access gets a fresh store, so the old one's stale answer cannot hide the meetings.
    private func applyCalendar(_ status: EKAuthorizationStatus) {
        let previous = calendarStatus
        calendarStatus = status
        if status == .fullAccess {
            if previous != nil, previous != .fullAccess {
                store = EKEventStore()
                if storeObserver != nil { observeStore() }
            }
            refreshEvents()
        } else {
            setMeetings([])
            let note = CalendarAccess.note(for: status)
            if calendarNote != note { calendarNote = note }
        }
    }

    /// The calendar note was clicked: Privacy & Security, Calendars in System Settings.
    func openCalendarSettings() {
        // network: local (opens System Settings)
        NSWorkspace.shared.open(CalendarAccess.settingsURL)
    }

    func stop() {
        companion.hide()
        timer?.invalidate(); timer = nil
        syncTelemetry()
        syncWeather()
        claudeTimer?.invalidate(); claudeTimer = nil
        // A block observer is removed by its token; removeObserver(self) would leave it behind
        // and every Desk off and on would add another.
        if let storeObserver { NotificationCenter.default.removeObserver(storeObserver) }
        storeObserver = nil
    }

    /// Demo data for screenshots (`smoke do demo on`): while on, the calendar refresh and the
    /// message timer leave these alone. Nothing is written to the calendar or to defaults.
    @ObservationIgnored private(set) var demo = false

    /// The watchers, most urgent first (WatcherStore); the work ones hide while demo mode is on.
    func setWatchers(_ all: [Watcher]) {
        allWatchers = all
        let shown = WatcherBoard.shown(streamerMask.watchers(all), demo: demo) // streamer: masked — runner codenames and paths on the Desk's cards
        if shown != watchers { watchers = shown }
        companion.watchersChanged(shown)
        updateWatcherIntro(now: Date())
        onHitAreasChange?()
    }

    /// Starts the notch intro when the top watcher or its state changed (WatcherIntro), for as long
    /// as the full line takes in the widest wing; ends it with no watcher or with Reduce Motion.
    func updateWatcherIntro(now: Date) {
        let key = WatcherIntro.key(watchers)
        let reduce = reduceMotion()
        if WatcherIntro.starts(from: watcherIntroKey, to: key, reduceMotion: reduce),
           let line = WatcherText.fullLine(watchers, now: now) {
            let size = max(10, (notchRect?.height ?? 32) * 0.42)
            let font = DeskFont.resolve(saved: UserDefaults.desk.string(forKey: "font"))
            let room = NotchWingsView.maxWings - NowPlayingWingLayout.wingInsets - WatcherLook.dotRoom(size)
            let until = now.addingTimeInterval(WatcherIntro.duration(
                textWidth: NotchWingsView.textWidth(line, size, font), room: room))
            watcherIntroUntil = until
            watcherIntroTimer?.invalidate()
            let t = Timer(timeInterval: until.timeIntervalSince(now), repeats: false) { [weak self] _ in
                self?.endWatcherIntro()
            }
            RunLoop.main.add(t, forMode: .common)
            watcherIntroTimer = t
        } else if key == nil || reduce {
            endWatcherIntro()
        }
        watcherIntroKey = key
    }

    /// The intro is over: the notch rests on the short line.
    func endWatcherIntro() {
        watcherIntroTimer?.invalidate()
        watcherIntroTimer = nil
        if watcherIntroUntil != nil { watcherIntroUntil = nil }
        onHitAreasChange?()
    }

    func setDemo(_ on: Bool, now: Date = Date()) {
        demo = on
        syncTelemetry()
        syncWeather()
        if on { weather = WeatherDemo.shown(now: now) } else { weather = DeskWeatherShown(); syncWeather() }
        // Demo shows made-up readings; leaving it drops them unless the sampler is running for real.
        if on { telemetry = Telemetry.demoSample(now: now) } else if !telemetrySampler.isRunning { telemetry = nil }
        setWatchers(allWatchers)
        companion.reload(force: true)
        if on {
            setMeetings(Self.demoMeetings(now: now))
            message = Self.demoMessage
            specialMessages = []
            updateCycle()
            calendarNote = nil
        } else {
            setMeetings([])
            refreshEvents()
            refreshMessage()
        }
    }

    /// Picks today's lines again: the usual one and any date lines (MessageEngine.today).
    func refreshMessage(now: Date = Date()) {
        let today = MessageEngine.today(now: now)
        if message != today.usual { message = today.usual }
        if specialMessages != today.special { specialMessages = today.special }
        applySpecialSettings(mode: .saved(), seconds: MessageSpecialMode.savedSeconds(), now: now)
    }

    /// Demo mode's message, also the Settings previews' sample line (item 68).
    static let demoMessage = "ship small. ship often. sleep anyway."

    /// Three made-up meetings: one in 12 minutes (so the notch counts it down), two later today.
    static func demoMeetings(now: Date) -> [Meeting] {
        let fmt = DateFormatter()
        fmt.dateFormat = "h:mm"
        let minute: TimeInterval = 60
        let plan: [(id: String, title: String, inMinutes: Double, length: Double, link: String?)] = [
            ("demo-1", "Design review", 12, 30, "https://zoom.us/j/1234567890"),
            ("demo-2", "Pairing: notch glow", 75, 45, "https://meet.google.com/abc-defg-hij"),
            ("demo-3", "Ship 2.3", 180, 30, nil),
        ]
        return plan.map { p in
            let start = now.addingTimeInterval(p.inMinutes * minute)
            let link = p.link.flatMap(URL.init(string:))
            return Meeting(id: p.id, time: fmt.string(from: start), title: p.title, start: start,
                           end: start.addingTimeInterval(p.length * minute), link: link,
                           service: link.flatMap(serviceName))
        }
    }

    /// Today's meetings as the Desk and the notch draw them: while streamer mode is on every title reads "Meeting" and
    /// the time stays. The real titles are kept here, so switching off shows them without a calendar read.
    func setMeetings(_ list: [Meeting]) {
        realMeetings = list
        remaskMeetings()
    }

    private func remaskMeetings() {
        let shown = realMeetings.map { $0.masked(streamerMask) }
        if shown != meetings { meetings = shown }
    }

    func refreshEvents() {
        guard !demo else { return }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        let now = Date()
        let endOfDay = Calendar.current.startOfDay(for: now).addingTimeInterval(24 * 60 * 60)
        // From midnight, so a day whose meetings are over can say "else" and one without can't.
        let predicate = store.predicateForEvents(withStart: Calendar.current.startOfDay(for: now),
                                                 end: endOfDay, calendars: nil)
        let fmt = DateFormatter()
        fmt.dateFormat = "h:mm"
        let timed = store.events(matching: predicate).filter { !$0.isAllDay }
        let earlier = timed.contains { $0.endDate <= now }
        if hadEarlierMeetings != earlier { hadEarlierMeetings = earlier }
        let upcoming = timed
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
        setMeetings(upcoming.prefix(3).map { event in
            let link = Self.joinLink(event)
            return Meeting(id: event.eventIdentifier ?? UUID().uuidString,
                           time: fmt.string(from: event.startDate),
                           title: event.title ?? "",
                           start: event.startDate,
                           end: event.endDate,
                           link: link,
                           service: link.flatMap(Self.serviceName))
        })
        calendarNote = nil
    }

    /// The Claude meters are empty only for a moment (DeskUsage.metersPending): an account switch's
    /// fade, or a key with a client waiting for its first fetch, for a bounded time. A notch wing on
    /// the meters keeps its width meanwhile (NotchWingsView.collapses, slice 4).
    var metersPending: Bool { metersPending(now: Date()) }

    func metersPending(now: Date) -> Bool {
        usage.metersPending(waitingSince: waitingSince, now: now)
    }

    /// When the current wait for a first fetch began, nil while there is no such wait.
    @ObservationIgnored private var waitingSince: Date?

    /// Takes the widget's latest numbers. AppDelegate calls this after every refresh, whether
    /// or not Desk or the widget is showing, so Desk has them the moment it starts. No key to fetch
    /// with and no numbers reads as signed out (DeskUsage.settled).
    func update(_ input: DeskUsage, now: Date = Date()) {
        let settled = input.settled
        usage = settled
        companion.usageChanged(settled)
        if !settled.signInNeeded, settled.fetchedAt == nil, settled.keyPresent != false {
            if waitingSince == nil { waitingSince = now }
        } else {
            waitingSince = nil
        }
        refreshClaude(now: now)
    }

    /// Rebuilds the meters and the text lines from the last numbers the widget handed over.
    /// Runs on every update and once a minute, so pace ticks and staleness move with the clock.
    func refreshClaude(now: Date = Date()) {
        // The sign-in reminder switch is read here, so flipping it shows at once (SignInReminder).
        var usage = self.usage.masked(streamerMask) // streamer: masked — the Desk's Claude line names the account
        usage.signInReminder = SignInReminder.isOn(in: UserDefaults.desk)
        meters = Self.meterRows(usage.usage, now: now)
        // Settings' list of limits waits for the new account's numbers.
        let reported = Tier.allCases.filter { usage.usage?.tiers[$0]?.utilization != nil }
        if !usage.veiled, reported != reportedTiers { reportedTiers = reported }
        let temporary = MeterVisibility.temporary(usage.usage, now: now, store: UserDefaults.desk)
        if !usage.veiled, temporary != temporaryTiers { temporaryTiers = temporary }
        signInNeeded = usage.signInNeeded
        firstSignIn = usage.firstSignIn
        if signInReminder != usage.signInReminder { signInReminder = usage.signInReminder }
        if veiled != usage.veiled { veiled = usage.veiled }
        if switchNote != usage.switchNote { switchNote = usage.switchNote }
        claudeLine = DeskClaudeText.line(usage)
        let parts = DeskClaudeText.parts(usage)
        if parts != claudeParts { claudeParts = parts }
        claudeCompact = DeskClaudeText.compact(usage, now: now)
        let two = DeskClaudeCompact.make(usage)
        if two != claudeTwoRows { claudeTwoRows = two }
        let gauges = DeskMeterStyleModel.claudeGauges(Self.claudeRows(usage.usage, now: now), signInNeeded: usage.signInNeeded)
        if gauges != claudeGauges { claudeGauges = gauges }
        claudeLineIsStale = usage.isStale(now: now)
        refreshSources(usage, now: now)
    }

    /// The sources the Desk was handed changed (Codex on or off, its reading, Primary, a color).
    func updateSources(_ input: DeskSourceInput, now: Date = Date()) {
        guard input != sourceInput else { return }
        sourceInput = input
        refreshClaude(now: now)
    }

    /// What a piece set to `source` draws now (`DeskSourceRows.resolve`): `.claude` is today's piece, for
    /// every piece on a Mac with only Claude on.
    func drawn(_ source: DeskMeterSource) -> DeskMeterSource {
        DeskSourceRows.resolve(source, input: sourceInput, claudePresent: claudePresent, claudeNumbers: claudeNumbers)
    }

    /// The view of a source other than Claude's own (which the pieces read from the properties above).
    func sourceView(_ drawn: DeskMeterSource) -> DeskSourceView {
        switch drawn {
        case .codex: return codexView
        case .combined: return combinedView
        case .claude: return DeskSourceView()
        }
    }

    /// Rebuilds the Codex and combined views from the last numbers; with Codex off they are empty, so a
    /// Claude-only Mac does no extra work and sets nothing.
    private func refreshSources(_ usage: DeskUsage, now: Date) {
        let numbers = !usage.signInNeeded && (usage.usage?.tiers.values.contains { $0.utilization != nil } ?? false)
        if claudeNumbers != numbers { claudeNumbers = numbers }
        let present = numbers || usage.signInNeeded
        if claudePresent != present { claudePresent = present }
        guard sourceInput.codexOn else {
            if codexView != DeskSourceView() { codexView = DeskSourceView() }
            if combinedView != DeskSourceView() { combinedView = DeskSourceView() }
            return
        }
        let codex = DeskSourceRows.codexView(sourceInput, now: now)
        if codex != codexView { codexView = codex }
        let combined = DeskSourceRows.combinedView(meters: meters, all: Self.claudeRows(usage.usage, now: now),
                                                   claudeUsage: usage.usage, input: sourceInput, now: now)
        if combined != combinedView { combinedView = combined }
    }

    /// Settings' "Show this limit" switch: hiding records what the limit reads now
    /// (MeterVisibility.hide), showing clears the hide.
    func setShown(_ tier: Tier, _ shown: Bool) {
        // Demo mode's sample numbers never decide a hide (slice 4).
        guard !demo else { return }
        if shown {
            MeterVisibility.show(tier, store: UserDefaults.desk)
        } else {
            MeterVisibility.hide(tier, usage: usage.usage, now: Date(), store: UserDefaults.desk)
        }
    }

    /// The session and week rows for the claude piece's gauges: every reported limit, with the saved warning settings.
    private static func claudeRows(_ usage: UsageResponse?, now: Date) -> [DeskMeterRow] {
        let desk = UserDefaults.desk
        return DeskMeterRow.rows(from: usage, now: now) { MeterWarningSettings.saved($0, in: desk) }
    }

    /// The meter rows for the limits that show, with the saved warning settings (Settings, Alerts, Each limit).
    private static func meterRows(_ usage: UsageResponse?, now: Date) -> [DeskMeterRow] {
        let desk = UserDefaults.desk
        let shown = MeterVisibility.visible(usage, hidden: MeterVisibility.hidden(in: desk))
        return DeskMeterRow.rows(from: shown, now: now) { MeterWarningSettings.saved($0, in: desk) }
    }

    /// Re-applies the warning settings at once: a Meters setting changed. Rows that already match
    /// are left alone, so the Desk only redraws when a row turns red or back.
    func refreshMeterWarnings(now: Date = Date()) {
        let rows = Self.meterRows(usage.usage, now: now)
        if rows != meters { meters = rows }
        let gauges = DeskMeterStyleModel.claudeGauges(Self.claudeRows(usage.usage, now: now), signInNeeded: usage.signInNeeded)
        if gauges != claudeGauges { claudeGauges = gauges }
    }

    /// An alert chose the Desk: pulse these limits' meters once, for the source that alerted (Claude's
    /// unless told). `pulseCount` counts every pulse; the notch glow that goes with it is fired by
    /// `DeskController.pulse`.
    func pulse(_ tiers: Set<Tier>, source: AgentSource = .claude) {
        for tier in tiers { pulses[DeskPulseKey(source: source, tier: tier), default: 0] += 1 }
        pulseCount += 1
    }

    /// Whether the Desk has a meter piece that `source`'s alert can light, for the layout `saved`: Claude's
    /// alerts always pulse where the Desk runs (as they always did); another source's need a meters piece that
    /// shows it (a Codex piece, or a combined piece with a joined row). False means an alert for it has nowhere
    /// to pulse, so it stays a banner.
    @MainActor func canPulse(_ source: AgentSource, saved: String) -> Bool {
        guard source != .claude else { return true }
        return drawnArrangement(saved: saved).shown().contains { p in
            p.widget == "meters"
                && DeskPulses.shows(source, drawn: drawn(p.source), codexRows: codexView.rows, combinedRows: combinedView.rows)
        }
    }

    /// Every interactive element a Desk window draws, with the frame it reported there (.zero when
    /// none arrived): what DeskHitTest picks from for a pointer on that window, and, for the main
    /// window, what state.yaml's `desk_frames` lists. `window` is `.main` or another window's key
    /// (DeskWindowElements.key); a piece on All displays is an element on every window that draws it.
    /// Reads the same layout settings as DeskView.
    func elements(on window: DeskDisplay = .main) -> [DeskElement] {
        let desk = UserDefaults.desk
        // The layout the Desk draws: a Desk design's preview, else the saved one (Settings, Desk banner).
        let layoutWords = MainActor.assumeIsolated {
            DeskDesignPreview.shared.layoutString(saved: desk.string(forKey: "layout") ?? DeskLayout.standard)
        }
        var input = DeskElements.Input()
        input.placed = DeskLayout.placed(SetupDesk.visibleWords(layoutWords, desktop: desktopOn),
                                         showMeetings: desk.object(forKey: "showMeetings") as? Bool ?? true)
        input.meterTiers = meters.map(\.tier)
        input.signInNeeded = signInNeeded && signInReminder
        input.switchNote = switchNote
        input.hasAccount = claudeParts?.account != nil
        input.calendarNote = calendarNote != nil
        input.rows = meetings.map { DeskElements.Row(id: $0.id, hasLink: $0.link != nil) }
        input.nowPlayingLine = input.placed.contains(NowPlayingPlacement.widget) && nowPlaying != nil
        let strip = NotchContent.effective(NotchContent.saved(.strip, in: desk), at: .strip,
                                           nowPlaying: nowPlaying, idle: NowPlayingIdle.saved(in: desk),
                                           watchers: watchers, indicators: avIndicators,
                                           avPlace: AVPlace.saved(in: desk))
        let notch = desk.bool(forKey: DeskController.notchKey)
        let chin = desk.object(forKey: "notchChin") as? Double ?? 26
        let chinText = desk.bool(forKey: "notchChinText")
        input.nowPlayingStrip = DeskNowPlaying.stripShows(
            notch: notch, hasNotch: notchRect != nil, chin: chin, chinText: chinText,
            strip: strip, hasTrack: NowPlayingText.line(nowPlaying, at: .strip) != nil)
        input.nowPlayingStripNext = NowPlayingWingLayout.showsNext(nowPlaying?.state)
        if input.placed.contains(WatcherPlacement.widget) {
            input.watcherRows = watchers.prefix(WatcherPlacement.deskRows).map(\.id)
        }
        input.watcherStrip = notch && notchRect != nil && chin > 0 && chinText && strip == .watchers
        input.avStrip = notch && notchRect != nil && chin > 0 && chinText && strip == .avIndicators
        input.piecesTakeClicks = DeskPieceClicks.isOn(in: desk)
        input.launcherCount = MainActor.assumeIsolated { (DeskDesignPreview.shared.launcher ?? LauncherStore.shared.model).buttons.count }
        input.messageDrawn = cycling || !specialMessages.isEmpty || message != nil
        input.claudeLineDrawn = claudeLine != nil || claudeParts?.account != nil || switchNote
        let arrangement = DeskArrangement(layoutWords)
        // No screens known yet: the main window, every piece, as before 2.44. A window that is gone
        // (its display unplugged) has no elements.
        let plan = DeskWindowElements.window(window, connected: screens)
        if plan == nil, window != .main { return [] }
        return DeskWindowElements.elements(input, frames: hitFrames(in: window), arrangement: arrangement,
                                           window: plan, connected: screens)
    }

    /// The pieces the main window draws: its slanted stacks report into its own folds (DeskFoldStack),
    /// so a piece on another window never takes the main window's slant for its anchor. No screens
    /// known: every piece, as before 2.44.
    static func mainWindowPieces(_ arrangement: DeskArrangement, screens: [DeskScreenInfo]) -> DeskArrangement {
        guard let main = DeskWindowPlan.plan(arrangement, screens: screens).main else { return arrangement }
        var onMain = arrangement
        onMain.pieces = arrangement.pieces.filter { DeskWindowPlan.draws($0, on: main, connected: screens) }
        return onMain
    }

    /// The first meeting still to come (or in progress) that has a join link.
    var nextJoinable: Meeting? { meetings.first { $0.link != nil } }

    /// Looks for a join link in the event's URL, location and notes. Notes are only searched
    /// here, on this Mac; nothing but the time, title and service name is ever shown.
    static func joinLink(_ event: EKEvent) -> URL? {
        let haystack = [event.url?.absoluteString, event.location, event.notes]
            .compactMap { $0 }
            .joined(separator: " ")
        let patterns = [
            #"https://teams\.microsoft\.com/(l/meetup-join|meet)/[^\s<>"]+"#,
            #"https://teams\.live\.com/meet/[^\s<>"]+"#,
            #"https://[\w.-]*zoom\.us/j/[^\s<>"]+"#,
            #"https://meet\.google\.com/[a-z-]+"#,
            #"https://[\w.-]+\.webex\.com/[^\s<>"]+"#,
        ]
        for pattern in patterns {
            if let range = haystack.range(of: pattern, options: .regularExpression) {
                return URL(string: String(haystack[range]))
            }
        }
        return nil
    }

    static func serviceName(_ url: URL) -> String? {
        let host = url.host ?? ""
        if host.contains("teams") { return "teams" }
        if host.contains("zoom") { return "zoom" }
        if host.contains("meet.google") { return "meet" }
        if host.contains("webex") { return "webex" }
        return nil
    }
}
