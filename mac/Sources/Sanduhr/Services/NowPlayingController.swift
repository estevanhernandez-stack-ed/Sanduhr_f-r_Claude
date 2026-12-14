import AppKit
import Observation
import os

/// Play/pause, next and previous for whatever plays, sent from Sanduhr's own process through
/// MediaRemote's `MRMediaRemoteSendCommand` (not gated like reading is; the spike, item 52).
/// The framework is private, so it is opened at run time and a missing symbol only means the
/// controls do nothing.
enum MediaRemoteControl {
    enum Command: UInt32 {
        case play = 0
        case pause = 1
        case togglePlayPause = 2
        case nextTrack = 4
        case previousTrack = 5
    }

    private typealias SendCommand = @convention(c) (UInt32, CFDictionary?) -> Bool

    private static let sendCommand: SendCommand? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY),
              let symbol = dlsym(handle, "MRMediaRemoteSendCommand") else { return nil }
        return unsafeBitCast(symbol, to: SendCommand.self)
    }()

    static var available: Bool { sendCommand != nil }

    @discardableResult
    static func send(_ command: Command) -> Bool {
        sendCommand?(command.rawValue, nil) ?? false
    }
}

/// Now playing (item 53): reads what plays on the Mac and hands it to the notch and the Desk.
/// It has no switch (item 53b): it runs while it is placed somewhere (a notch wing or the strip in
/// Settings, Notch, or the element in Settings, Layout) and Desk is on (NowPlayingPlacement).
/// Placed nowhere by default. While it runs:
///
/// 1. `test`: the bundled mediaremote-adapter's self-check, once at start and after each wake,
///    through `/usr/bin/perl` (MediaRemote answers Apple-signed hosts only).
/// 2. On success, `stream` as a child process: JSON lines on every change, no polling
///    (NowPlayingStream, NowPlayingTracker). An exit restarts it with a growing wait
///    (NowPlayingSupervisor); several quick exits in a row switch to the fallback.
/// 3. On failure: Music's and Spotify's change notifications, no prompt (NowPlayingFallback);
///    with "Ask Music and Spotify directly" also AppleScript to them when the fallback starts.
///    The self-test runs again after a minute, then every five (NowPlayingRetry); a pass goes
///    back to the stream.
///
/// Nothing leaves the Mac. Titles and artists stay in memory; the log says only the source and
/// exit codes. `SANDUHR_NOWPLAYING_TEST=fail` in the environment fails every self-test, for
/// checking the fallback by hand; `fail-once` fails only the first, for checking the retry
/// (docs/mac-smoke-test.md).
@Observable
final class NowPlayingController {
    static let shared = NowPlayingController()
    private static let log = Logger(subsystem: "com.626labs.sanduhr", category: "nowplaying")

    /// The track to draw, after the hide rules (nil: nothing, excluded, or paused and hidden).
    private(set) var visible: NowPlayingInfo?
    /// What plays, before the hide rules (state.yaml `state`).
    private(set) var state: NowPlayingState = .none
    private(set) var source: NowPlayingSource = .off
    /// The self-test is running.
    private(set) var checking = false
    /// Why it is on the fallback (Settings' source line, state.yaml `fallback_reason`).
    private(set) var fallbackReason: NowPlayingFallbackReason?
    /// macOS is not letting Sanduhr ask Music or Spotify (Automation declined or reset); set by
    /// the last ask that was denied, cleared by the next that was not. Settings shows a row.
    private(set) var automationDenied = false
    /// Apps seen playing since launch (bundle ids), for Settings' app list. Memory only.
    private(set) var seenApps: [String] = []
    /// Running: placed somewhere and Desk running.
    private(set) var active = false
    /// Where it is placed, as last read from the settings (Settings' status, state.yaml `placed`).
    private(set) var placed: [NowPlayingPlacement.Place] = []

    @ObservationIgnored private var tracker = NowPlayingTracker()
    @ObservationIgnored private var supervisor = NowPlayingSupervisor()
    @ObservationIgnored private var prefs = NowPlayingPrefs()
    @ObservationIgnored private var testProcess: Process?
    @ObservationIgnored private var streamProcess: Process?
    @ObservationIgnored private var streamStarted = Date()
    @ObservationIgnored private var outputBuffer = Data()
    /// Bumped on every start and stop, so callbacks from an old process are ignored.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var pending: [DispatchWorkItem] = []
    @ObservationIgnored private var settleItem: DispatchWorkItem?
    @ObservationIgnored private var pauseGrace = NowPlayingPauseGrace()
    /// Re-publishes when a paused track's grace ends, so Hide while paused takes it then.
    @ObservationIgnored private var graceItem: DispatchWorkItem?
    @ObservationIgnored private var fallbackObservers: [NSObjectProtocol] = []
    /// Self-test retries since the fallback started (NowPlayingRetry).
    @ObservationIgnored private var retries = 0
    @ObservationIgnored private var wakeItem: DispatchWorkItem?
    @ObservationIgnored private var forcedFailures = 0
    @ObservationIgnored private var observing = false

    private init() {}

    // MARK: Switching

    /// At launch, when Desk starts or stops, and when a placement changes: runs only while it is
    /// placed somewhere and Desk is on.
    func apply() {
        observeOnce()
        prefs = NowPlayingPrefs.saved(in: .desk)
        let places = NowPlayingPlacement.saved(in: UserDefaults.desk)
        if places != placed { placed = places }
        let wanted = NowPlayingPlacement.isRunning(deskRunning: DeskController.shared.running, places: places)
        if wanted, !active { start() }
        if !wanted, active { stop() }
        AudioBarsDriver.shared.settingsChanged()
        publish()
    }

    /// Quitting: the child processes go with Sanduhr.
    func shutdown() {
        AudioBarsDriver.shared.shutdown()
        if active { stop() }
    }

    private func start() {
        active = true
        Self.log.info("now playing on")
        runTest()
    }

    private func stop() {
        Self.log.info("now playing off")
        active = false
        teardown()
        source = .off
        checking = false
    }

    /// Stops every process, timer and observer of the current run.
    private func teardown() {
        generation += 1
        pending.forEach { $0.cancel() }
        pending = []
        settleItem?.cancel(); settleItem = nil
        wakeItem?.cancel(); wakeItem = nil
        testProcess?.terminate(); testProcess = nil
        if let p = streamProcess {
            (p.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
            p.terminate()
        }
        streamProcess = nil
        outputBuffer = Data()
        stopFallback()
        retries = 0
        if fallbackReason != nil { fallbackReason = nil }
        tracker.reset()
        supervisor.reset()
    }

    private func observeOnce() {
        guard !observing else { return }
        observing = true
        // After a wake the adapter may have died with the display; check it again.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.restartAfterWake() }
        // Placements, hide while paused, excluded apps, the AppleScript switch: Settings writes
        // defaults.
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.prefsChanged() }
    }

    private func prefsChanged() {
        let places = NowPlayingPlacement.saved(in: UserDefaults.desk)
        if places != placed { apply(); return }
        let old = prefs
        let new = NowPlayingPrefs.saved(in: .desk)
        guard new != old else { return }
        prefs = new
        if new.askApps, !old.askApps, active, source == .fallback { askApps() }
        publish()
    }

    /// Waits a few seconds first: a test run the moment the Mac wakes can fail while the session
    /// comes back.
    private func restartAfterWake() {
        guard active else { return }
        wakeItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.active else { return }
            Self.log.info("wake: checking the adapter again")
            self.teardown()
            self.source = .off
            self.runTest()
            self.publish()
        }
        wakeItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + NowPlayingRetry.wakeDelay, execute: item)
    }

    // MARK: The adapter

    /// Where the bundled adapter lives in Sanduhr.app (mac/build.sh), nil when missing.
    struct AdapterPaths {
        let script: String
        let framework: String
        let testClient: String

        static func inBundle(_ bundle: Bundle = .main) -> AdapterPaths? {
            let contents = bundle.bundleURL.appendingPathComponent("Contents")
            let paths = AdapterPaths(
                script: contents.appendingPathComponent("Resources/NowPlaying/mediaremote-adapter.pl").path,
                framework: contents.appendingPathComponent("Frameworks/MediaRemoteAdapter.framework").path,
                testClient: contents.appendingPathComponent("Helpers/MediaRemoteAdapterTestClient").path)
            let fm = FileManager.default
            guard fm.fileExists(atPath: paths.script), fm.fileExists(atPath: paths.framework),
                  fm.isExecutableFile(atPath: paths.testClient) else { return nil }
            return paths
        }
    }

    static let perl = "/usr/bin/perl"
    /// A `test` that has not finished by then counts as failed.
    static let testTimeout: TimeInterval = 10

    /// `launchTest`'s status when the adapter or perl is missing, and when the environment fails
    /// the test on purpose.
    static let missingStatus: Int32 = -1
    static let forcedFailStatus: Int32 = -3

    private func runTest() {
        checking = true
        launchTest { [weak self] passed, status in self?.testFinished(passed: passed, status: status) }
    }

    /// Runs the adapter's `test`; `done` gets the verdict on the main thread, only while this
    /// run's generation lasts.
    private func launchTest(_ done: @escaping (_ passed: Bool, _ status: Int32) -> Void) {
        let gen = generation
        let finish: (Bool, Int32) -> Void = { [weak self] passed, status in
            guard let self, gen == self.generation, self.active else { return }
            self.testProcess = nil
            done(passed, status)
        }
        let forced = ProcessInfo.processInfo.environment["SANDUHR_NOWPLAYING_TEST"]
        if forced == "fail" || (forced == "fail-once" && forcedFailures == 0) {
            forcedFailures += 1
            finish(false, Self.forcedFailStatus)
            return
        }
        guard let paths = AdapterPaths.inBundle(),
              FileManager.default.isExecutableFile(atPath: Self.perl) else {
            finish(false, Self.missingStatus)
            return
        }
        // network: local (the bundled adapter's self-test)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: Self.perl)
        p.arguments = AdapterWatchdog.arguments([paths.script, paths.framework, paths.testClient, "test"])
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { process in
            let status = process.terminationStatus
            DispatchQueue.main.async { finish(status == 0, status) }
        }
        do {
            try p.run()
            testProcess = p
            later(Self.testTimeout, gen: gen) { [weak self] in
                guard let self, let t = self.testProcess, t.isRunning else { return }
                Self.log.error("adapter test timed out")
                t.terminate()
            }
        } catch {
            finish(false, -2)
        }
    }

    private func testFinished(passed: Bool, status: Int32) {
        checking = false
        if passed {
            Self.log.info("adapter test passed")
            startStream()
        } else {
            Self.log.error("adapter test failed (exit \(status, privacy: .public)): using the fallback")
            startFallback(status == Self.missingStatus ? .adapterMissing : .testFailed)
        }
        publish()
    }

    /// On the fallback: the next self-test, after NowPlayingRetry's wait.
    private func scheduleRetry() {
        retries += 1
        later(NowPlayingRetry.wait(attempt: retries), gen: generation) { [weak self] in
            self?.retryAdapter()
        }
    }

    /// A pass leaves the fallback for the stream, with a fresh supervisor; a fail waits again.
    /// The fallback keeps showing its track while the test runs.
    private func retryAdapter() {
        guard active, source == .fallback, testProcess == nil else { return }
        launchTest { [weak self] passed, status in
            guard let self, self.source == .fallback else { return }
            guard passed else {
                Self.log.info("adapter retry failed (exit \(status, privacy: .public))")
                self.scheduleRetry()
                return
            }
            Self.log.info("adapter retry passed: back to the stream")
            self.teardown()
            self.startStream()
            self.publish()
        }
    }

    private func startStream() {
        guard let paths = AdapterPaths.inBundle() else { startFallback(.adapterMissing); return }
        source = .adapter
        let gen = generation
        // network: local (the bundled adapter's stream)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: Self.perl)
        p.arguments = AdapterWatchdog.arguments(
            [paths.script, paths.framework, "stream", "--no-artwork", "--micros"])
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.received(chunk, gen: gen) }
        }
        p.terminationHandler = { [weak self] process in
            let status = process.terminationStatus
            DispatchQueue.main.async { self?.streamExited(status: status, gen: gen) }
        }
        do {
            try p.run()
            streamProcess = p
            streamStarted = Date()
        } catch {
            Self.log.error("adapter stream did not start: using the fallback")
            startFallback(.streamExits)
        }
    }

    private func received(_ chunk: Data, gen: Int) {
        guard gen == generation else { return }
        let now = Date()
        var changed = false
        for line in NowPlayingStream.lines(appending: chunk, to: &outputBuffer) {
            guard let update = NowPlayingStream.parse(line) else { continue }
            scheduleSettle(tracker.receive(update, now: now))
            changed = true
        }
        if changed { publish() }
    }

    private func streamExited(status: Int32, gen: Int) {
        guard gen == generation, active, source == .adapter else { return }
        streamProcess = nil
        outputBuffer = Data()
        let ranFor = Date().timeIntervalSince(streamStarted)
        switch supervisor.streamExited(ranFor: ranFor) {
        case .restart(let wait):
            Self.log.info("adapter stream exited (\(status, privacy: .public)), restarting in \(Int(wait), privacy: .public)s")
            later(wait, gen: generation) { [weak self] in
                guard let self, self.active, self.source == .adapter, self.streamProcess == nil else { return }
                self.startStream()
            }
        case .fallback:
            Self.log.error("adapter stream keeps exiting: using the fallback")
            tracker.reset()
            startFallback(.streamExits)
            publish()
        }
    }

    // MARK: The fallback

    private func startFallback(_ reason: NowPlayingFallbackReason) {
        source = .fallback
        if fallbackReason != reason { fallbackReason = reason }
        tracker.reset()
        let center = DistributedNotificationCenter.default()
        for entry in NowPlayingFallback.notifications {
            let app = entry.app
            fallbackObservers.append(center.addObserver(
                forName: Notification.Name(entry.name), object: nil, queue: .main
            ) { [weak self] note in
                guard let self, self.active, self.source == .fallback else { return }
                let info = NowPlayingFallback.info(from: note.userInfo ?? [:], app: app, now: Date())
                self.fallbackTrack(info, from: app)
            })
        }
        if prefs.askApps { askApps() }
        scheduleRetry()
    }

    private func stopFallback() {
        let center = DistributedNotificationCenter.default()
        fallbackObservers.forEach { center.removeObserver($0) }
        fallbackObservers = []
    }

    /// A track from one of the two apps. Nothing from the app that is showing clears it; nothing
    /// from the other app leaves the showing one alone.
    private func fallbackTrack(_ info: NowPlayingInfo, from app: String) {
        let showingApp = tracker.latest.bundleID
        if info.state == .none, showingApp != nil, showingApp != app { return }
        scheduleSettle(tracker.replace(info, now: Date()))
        publish()
    }

    /// "Ask Music and Spotify directly": the notifications only push, so at the start of the
    /// fallback (and when the switch turns on) ask the running ones for their track. Apps that
    /// are not running are not asked, so neither is launched. The first ask per app raises
    /// macOS's Automation prompt.
    private func askApps() {
        let gen = generation
        for app in [NowPlayingFallback.music, NowPlayingFallback.spotify]
        where !NSRunningApplication.runningApplications(withBundleIdentifier: app).isEmpty {
            // network: local (osascript asks Music or Spotify what plays)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", NowPlayingFallback.script(for: app)]
            let out = Pipe(), errors = Pipe()
            p.standardOutput = out
            // Read only for the denial verdict (AutomationDenial); never logged or shown.
            p.standardError = errors
            p.terminationHandler = { [weak self] process in
                let data = out.fileHandleForReading.readDataToEndOfFile()
                let text = String(decoding: data, as: UTF8.self)
                let denied = AutomationDenial.detect(
                    exitCode: process.terminationStatus,
                    stderr: String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
                DispatchQueue.main.async {
                    guard let self, gen == self.generation, self.source == .fallback else { return }
                    if self.automationDenied != denied { self.automationDenied = denied }
                    let info = NowPlayingFallback.info(fromScript: text, app: app, now: Date())
                    // A quiet app does not clear what the notifications already showed.
                    if info.state != .none { self.fallbackTrack(info, from: app) }
                }
            }
            do { try p.run() } catch { Self.log.error("could not ask a music app") }
        }
    }

    // MARK: Showing

    private func scheduleSettle(_ wait: TimeInterval?) {
        settleItem?.cancel()
        settleItem = nil
        guard let wait else { return }
        let gen = generation
        let item = DispatchWorkItem { [weak self] in
            guard let self, gen == self.generation else { return }
            self.tracker.settle(now: Date())
            self.publish()
        }
        settleItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + wait + 0.05, execute: item)
    }

    private func scheduleGraceEnd(_ pausedFor: TimeInterval?) {
        graceItem?.cancel()
        graceItem = nil
        guard prefs.hideWhilePaused, let pausedFor, pausedFor < NowPlayingPrefs.pausedGrace else { return }
        let item = DispatchWorkItem { [weak self] in self?.publish() }
        graceItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + NowPlayingPrefs.pausedGrace - pausedFor + 0.05, execute: item)
    }

    private func later(_ wait: TimeInterval, gen: Int, _ work: @escaping () -> Void) {
        let item = DispatchWorkItem { [weak self] in
            guard let self, gen == self.generation else { return }
            work()
        }
        pending.append(item)
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: item)
    }

    /// Hands the track to the notch and the Desk, after the hide rules.
    private func publish() {
        let shown = active ? tracker.shown : nil
        let newState = shown?.state ?? .none
        if state != newState { state = newState }
        let seen = NowPlayingApps.seen(seenApps, adding: shown?.bundleID)
        if seen != seenApps { seenApps = seen }
        let pausedFor = pauseGrace.observe(newState, now: Date())
        scheduleGraceEnd(pausedFor)
        let v = prefs.visible(shown, pausedFor: pausedFor)
        if v != visible { visible = v }
        let model = DeskController.shared.model
        if model.nowPlaying != v { model.nowPlaying = v }
        // The live bars' tap follows the track the line shows (spec 14).
        AudioBarsDriver.shared.setTrack(v)
    }

    // MARK: Controls

    func togglePlayPause() { MediaRemoteControl.send(.togglePlayPause) }
    func next() { MediaRemoteControl.send(.nextTrack) }
    func previous() { MediaRemoteControl.send(.previousTrack) }

    /// The two-finger menu on the notch's and the Desk's now playing: Previous, Play/Pause, Next,
    /// Now Playing Settings….
    func menu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let playing = state == .playing
        let items: [(String, Selector)] = [
            ("Previous", #selector(NowPlayingMenuTarget.previous)),
            (playing ? "Pause" : "Play", #selector(NowPlayingMenuTarget.toggle)),
            ("Next", #selector(NowPlayingMenuTarget.next)),
        ]
        for (title, action) in items {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = NowPlayingMenuTarget.shared
            item.isEnabled = MediaRemoteControl.available
            menu.addItem(item)
        }
        if AudioBarsDriver.shared.switchOn, AudioBarsDriver.shared.denied {
            menu.addItem(.separator())
            let allow = NSMenuItem(title: AudioBarsPrefs.allowTitle + "…", action: #selector(NowPlayingMenuTarget.allowAudio), keyEquivalent: "")
            allow.target = NowPlayingMenuTarget.shared
            menu.addItem(allow)
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: SettingsSection.nowPlaying.linkTitle, action: #selector(NowPlayingMenuTarget.settings), keyEquivalent: "")
        settings.target = NowPlayingMenuTarget.shared
        menu.addItem(settings)
        return menu
    }
}

/// The menu's target: NSMenuItem needs an object with selectors.
final class NowPlayingMenuTarget: NSObject {
    static let shared = NowPlayingMenuTarget()
    @objc func previous() { NowPlayingController.shared.previous() }
    @objc func toggle() { NowPlayingController.shared.togglePlayPause() }
    @objc func next() { NowPlayingController.shared.next() }
    // network: local (opens System Settings)
    @objc func allowAudio() { NSWorkspace.shared.open(AudioBarsPrefs.settingsURL) }
    @objc func settings() {
        // Menu items act on the main thread.
        MainActor.assumeIsolated { SettingsWindowController.shared.show(.nowPlaying) }
    }
}
