import AppKit
import SwiftUI
import Carbon.HIToolbox

/// Sanduhr's desk surfaces: a click-through layer on the desktop (clock, Claude meters,
/// meetings, the message) and the notch island. Off until turned on in Settings, General,
/// Surfaces, so nothing changes for widget-only users; a brand-new
/// install starts with it on (DeskFirstRun). Its settings
/// live in their own defaults suite (UserDefaults.desk) so their short names never collide
/// with the widget's.
final class DeskController: NSObject, NSMenuDelegate {
    static let shared = DeskController()
    static let enabledKey = "deskEnabled"
    /// The notch island, off until switched on in Settings (General or Notch).
    static let notchKey = "notch"
    /// 2.10.0's one switch for ⌥J and ⌥S; slice 2 split it (SanduhrHotKeys).
    static let hotKeysKey = SanduhrHotKeys.legacyKey
    private(set) var running = false
    private(set) var window: NSWindow?
    private var statusItem: NSStatusItem?
    private var mouseMonitors: [Any] = []
    /// The close pointer watch (DeskPointerWatch): runs only while the pointer is near a block.
    private var approachTimer: Timer?
    /// Where the pointer was at the close watch's last tick (screen coordinates).
    private var lastWatchedPointer: NSPoint?
    /// The walking Launcher sprites' click areas at the close watch's last tick (DeskModel.liveLauncherFrames).
    private var lastWatchedLive: [Int: CGRect] = [:]
    private(set) var wingsWindow: NSWindow?
    /// Re-fronts the wings and the pill every few seconds (buildWingsWindow, buildPillWindow).
    private var wingsTimer: Timer?
    /// The top-center pill (NotchPill, issue #119): the island's wings as one capsule over the
    /// middle of the menu bar on a screen without a notch, nil on a notched screen (unless the
    /// debug override asks) and with the switch off.
    private(set) var pillWindow: NSWindow?
    /// The pill's content width as its wings last reported it (NotchWingsView.onPillWidth), 0
    /// while nothing draws: then the window stays hidden.
    private var pillContentWidth: CGFloat = 0
    /// The click layer (DeskClickLayer): stands in for the Desk window's click areas while the
    /// Desk is under the desktop icons, nil otherwise and while arranging.
    private(set) var clickWindow: NSWindow?
    /// A Desk window on a display besides the main one (DeskWindowPlan): its pieces only (the
    /// companion too, when it is placed there), no notch, wings, pill or drawers. Its frames reach the model moved by `offset`, in the main
    /// window's coordinates, into its own frames (`key`, DeskModel.windowFrames), so a click on it is
    /// judged against its own elements with the same pointer reading and click handling.
    private struct ExtraWindow {
        let window: DeskWindow
        var clickWindow: NSWindow?
        let screen: DeskScreenInfo
        let offset: CGPoint
        let geometry: DeskScreenGeometry
        let key: DeskDisplay
    }
    private var extras: [ExtraWindow] = []
    /// The Desk windows besides the main one, for the debug hooks' window list.
    var extraDeskWindows: [NSWindow] { extras.map(\.window) }
    /// Every Desk window, the main one first: OLED care dims them all.
    var deskWindows: [NSWindow] { (window.map { [$0] } ?? []) + extraDeskWindows }
    let model = DeskModel()
    /// Keeps the corners clear of the Dock (item 56).
    let dock = DockFollower()
    /// The pointer was near a Desk block at the last mouse-through check.
    private var nearBlocks = false
    private let hotKeys = DeskHotKeys()
    /// The shortcuts asked for now, by switch and keys (applyHotKeys).
    private var registeredShortcuts: [HotKeyRequest] = []
    private struct HotKeyRequest: Equatable {
        let shortcut: SanduhrHotKeys.Shortcut
        let combo: HotKeyCombo
    }
    /// The shortcuts whose keys another app holds, so they did not register (state.yaml
    /// `hot_keys.<name>_taken`, the note under the switch on General).
    private(set) var takenShortcuts: Set<SanduhrHotKeys.Shortcut> = []
    /// While General's recorder listens, nothing is registered, so the keys pressed reach it
    /// instead of opening Settings or joining a meeting.
    var hotKeysSuspended = false {
        didSet { if hotKeysSuspended != oldValue { applyHotKeys() } }
    }
    /// How many shortcuts are registered (state.yaml `hot_keys.registered`).
    var hotKeysRegistered: Int { hotKeys.count }

    var enabled: Bool { UserDefaults.desk.bool(forKey: Self.enabledKey) }

    /// Desk's on/off as of the last apply(), nil before the first (at launch).
    private var appliedEnabled: Bool?

    /// Called at launch and whenever the Desk switch flips. A flip after launch also lets the
    /// widget follow its When the widget shows choice (AppDelegate.deskDidChange).
    func apply() {
        // Reset Sanduhr… (slice 5): the Desk stays down until Sanduhr quits.
        if stoppedForReset {
            if running { stop() }
            return
        }
        if enabled, !running { start() }
        if !enabled, running { stop() }
        // Now playing runs only while Desk does (and its own switch is on).
        NowPlayingController.shared.apply()
        // The camera and mic indicators run only while Desk does (and their switches are on).
        MainActor.assumeIsolated { AVIndicatorController.shared.apply() }
        // The two shortcuts work whenever Sanduhr runs, Desk or not (slice 2).
        applyHotKeys()
        let previous = appliedEnabled
        appliedEnabled = enabled
        if let previous, previous != enabled {
            MainActor.assumeIsolated { (NSApp.delegate as? AppDelegate)?.deskDidChange() }
        }
        // The drawer panels come up and go down with the Desk.
        MainActor.assumeIsolated { DrawerPanelController.shared.refresh() }
    }

    /// Reads the stored setup's desktop flag into the Desk (the setup service calls this after it saves).
    /// Off, the pieces stop drawing at once and an Arrange in progress ends untouched.
    func reloadSetup() {
        let on = SetupDesk.desktopOn()
        guard on != model.desktopOn else { return }
        if !on { endArrange(keep: false) }
        model.desktopOn = on
        model.syncTelemetry()
        model.syncWeather()
        MainActor.assumeIsolated { RunnerWatchController.shared.refresh() }
    }

    @objc private func setupChanged() { reloadSetup() }

    private func start() {
        running = true
        // The standalone Desk and Sanduhr Desk apps did this job before; one desk is enough.
        for id in ["com.estevan.desk", "com.626labs.sanduhrdesk"] {
            NSRunningApplication.runningApplications(withBundleIdentifier: id).forEach { $0.terminate() }
        }
        dock.apply = { [weak self] insets, animation in self?.applyDock(insets, animation: animation) }
        dock.applyExtra = { [weak self] key, insets, animation in
            self?.applyExtraDock(key, insets, animation: animation)
        }
        dock.start()
        buildWindow()
        applyOled()
        // The clock menu is off by default: Sanduhr owns the menu bar, meetings join from the
        // desktop or the join shortcut. `defaults write com.626labs.sanduhr.desk menuIcon -bool true` brings it back.
        if UserDefaults.desk.bool(forKey: "menuIcon") { buildMenu() }
        model.start()
        watchMouse()
        applyHotKeys()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(spaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        // Back from System Settings: a Calendar grant shows without waiting for the minute tick.
        NotificationCenter.default.addObserver(
            self, selector: #selector(appBecameActive),
            name: NSApplication.didBecomeActiveNotification, object: nil)
        // Command-Tab or a click elsewhere: the pointer may rest on the meters without moving.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(otherAppActivated),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        reloadSetup()
        NotificationCenter.default.addObserver(
            self, selector: #selector(setupChanged), name: .sanduhrSetupDidChange, object: nil)
        watchVisibility()
        // CI watchers follow runners only while the Desk shows.
        MainActor.assumeIsolated { RunnerWatchController.shared.refresh() }
    }

    @objc private func otherAppActivated() {
        // Back from System Settings, Desktop & Dock: the Dock may have moved or stopped hiding.
        dock.refreshPrefs()
        refreshExtraGeometry()
        updateMouseThrough()
    }

    /// The Dock's reach changed (DockFollower): the corners move, sliding with the auto-hiding
    /// Dock (no slide with Reduce Motion, which DockFollower passes as no animation).
    private func applyDock(_ insets: DockInsets, animation: Animation?) {
        refreshExtraGeometry()
        guard model.dockInsets != insets else { return }
        if let animation {
            withAnimation(animation) { model.dockInsets = insets }
        } else {
            model.dockInsets = insets
        }
    }

    /// The auto-hiding Dock's slide on another display's window (2.45): its DeskView reads it from
    /// the model, so the window slides in place. Nil hands the window back to its geometry.
    private func applyExtraDock(_ key: DeskDisplay, _ insets: DockInsets?, animation: Animation?) {
        guard model.extraDockInsets[key] != insets else { return }
        if let animation {
            withAnimation(animation) { model.extraDockInsets[key] = insets }
        } else {
            model.extraDockInsets[key] = insets
        }
    }

    /// The pointer in global CoreGraphics coordinates, for the Dock's slide on every display.
    private func dockPointer() -> CGPoint {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return DockTarget.topLeft(NSEvent.mouseLocation, primaryHeight: primaryHeight)
    }

    /// OLED care follows the switch and the Desk: the drift timer and the idle subscription exist only
    /// while both are on (OledCareController).
    func applyOled() {
        MainActor.assumeIsolated { OledCareController.shared.apply(deskRunning: running) }
    }

    // MARK: Out of sight (item 54: the message's {shimmer} rests)

    private var screensAsleep = false
    private var screenSaver = false
    private var sessionAway = false
    private static let screenSaverStarted = Notification.Name("com.apple.screensaver.didstart")
    private static let screenSaverStopped = Notification.Name("com.apple.screensaver.didstop")

    private func watchVisibility() {
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(self, selector: #selector(visibilityEvent(_:)), name: name, object: nil)
        }
        let dist = DistributedNotificationCenter.default()
        dist.addObserver(self, selector: #selector(visibilityEvent(_:)), name: Self.screenSaverStarted, object: nil)
        dist.addObserver(self, selector: #selector(visibilityEvent(_:)), name: Self.screenSaverStopped, object: nil)
    }

    @objc private func visibilityEvent(_ note: Notification) {
        switch note.name {
        case NSWorkspace.screensDidSleepNotification: screensAsleep = true
        case NSWorkspace.screensDidWakeNotification: screensAsleep = false
        case NSWorkspace.sessionDidResignActiveNotification: sessionAway = true
        case NSWorkspace.sessionDidBecomeActiveNotification: sessionAway = false
        case Self.screenSaverStarted: screenSaver = true
        case Self.screenSaverStopped: screenSaver = false
        default: break
        }
        updateMotion()
    }

    @objc private func occlusionChanged() { updateMotion() }

    private func updateMotion() {
        // Seen on any display: the one model's motion serves every window.
        let visible = deskWindows.contains { $0.occlusionState.contains(.visible) }
        let paused = MessageMotion.paused(deskVisible: visible, screensAsleep: screensAsleep,
                                          screenSaver: screenSaver, sessionAway: sessionAway)
        // The live now playing bars' tap exists only while the Desk can be seen (spec 14).
        AudioBarsDriver.shared.setDeskShowing(!paused)
        if model.motionPaused != paused {
            model.motionPaused = paused
            model.updateCycle()   // the turns rest while nobody can see them (item 69)
        }
    }

    @objc private func appBecameActive() {
        recheckCalendar()
        updateMouseThrough()
        updatePill()
    }

    /// An alert chose the Desk (or the debug pulse): pulse those meters once and glow the notch,
    /// whatever the Glow switches, so a pulse has the one notch glow (item 27).
    @MainActor func pulse(_ tiers: Set<Tier>, source: AgentSource = .claude) {
        model.pulse(tiers, source: source)
        NotchGlowController.shared.fire()
    }

    /// Whether an alert for `source` has a Desk piece to pulse: the Desk runs and, for another source than
    /// Claude, a meters piece shows it (`DeskModel.canPulse`). Alerts' delivery reads this as "Desk running",
    /// so a Codex alert with no Codex piece stays a banner instead of going nowhere.
    @MainActor func canPulse(_ source: AgentSource) -> Bool {
        guard running else { return false }
        let saved = UserDefaults.desk.object(forKey: DeskArrangeMode.layoutKey) as? String ?? DeskLayout.standard
        return model.canPulse(source, saved: saved)
    }

    /// Reads Calendar access again (Settings opening, Sanduhr becoming active), while Desk runs.
    func recheckCalendar() {
        if running { model.recheckCalendar() }
    }

    private(set) var stoppedForReset = false

    /// Reset Sanduhr… (slice 5): the Desk, its timers, now playing and both shortcuts stop and
    /// stay stopped until Sanduhr quits.
    func stopForReset() {
        stoppedForReset = true
        hotKeysSuspended = true
        if running { stop() }
        NowPlayingController.shared.shutdown()
        hotKeys.unregister()
        registeredShortcuts = []
    }

    var isStoppedForReset: Bool { stoppedForReset && !running && wingsTimer == nil && approachTimer == nil }

    private func stop() {
        // Arrange mode ends with Desk; nothing was saved, so the layout stays as it was.
        endArrange(keep: false)
        running = false
        applyOled()
        window?.close(); window = nil
        closeExtraWindows()
        model.onExtraScreensChange = nil
        wingsWindow?.close(); wingsWindow = nil
        pillWindow?.close(); pillWindow = nil
        pillContentWidth = 0
        clickWindow?.close(); clickWindow = nil
        wingsTimer?.invalidate(); wingsTimer = nil
        mouseMonitors.forEach { NSEvent.removeMonitor($0) }
        mouseMonitors = []
        watchApproach(false)
        model.onHitAreasChange = nil
        dock.stop()
        dock.apply = nil
        dock.applyExtra = nil
        model.dockInsets = DockInsets()
        model.extraDockInsets = [:]
        setMenuIcon(false)
        model.stop()
        applyHotKeys()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        screensAsleep = false; screenSaver = false; sessionAway = false
        AudioBarsDriver.shared.setDeskShowing(false)
        MainActor.assumeIsolated { RunnerWatchController.shared.refresh() }
    }

    /// Called at launch, when Desk starts or stops, when either shortcut's switch flips and when
    /// its keys change (General, Shortcuts). Each registers its saved keys while its switch is on,
    /// with or without the Desk.
    func applyHotKeys() {
        let desk = UserDefaults.desk
        let wanted = hotKeysSuspended ? [] : SanduhrHotKeys.Shortcut.allCases
            .filter { SanduhrHotKeys.isOn($0, in: desk) }
            .map { HotKeyRequest(shortcut: $0, combo: SanduhrHotKeys.combo($0, in: desk)) }
        guard wanted != registeredShortcuts else { return }
        registeredShortcuts = wanted
        var taken: Set<SanduhrHotKeys.Shortcut> = []
        if wanted.isEmpty {
            hotKeys.unregister()
        } else {
            let failed = hotKeys.register(wanted.map { r -> DeskHotKeys.Binding in
                let action: () -> Void = switch r.shortcut {
                case .join: { [weak self] in self?.joinNext() }
                case .settings: { [weak self] in self?.showSettings() }
                }
                // Test It (item 73) takes the keys while it waits for them, instead of the action.
                return DeskHotKeys.Binding(keyCode: r.combo.keyCode, modifiers: r.combo.modifiers) {
                    MainActor.assumeIsolated {
                        if !ShortcutRecorderModel.shared.arrived(r.shortcut) { action() }
                    }
                }
            })
            taken = Set(failed.map { wanted[$0].shortcut })
        }
        // Suspended for the recorder, the last answer stands.
        if !hotKeysSuspended, taken != takenShortcuts {
            takenShortcuts = taken
            NotificationCenter.default.post(name: .sanduhrHotKeysDidRegister, object: nil)
        }
    }

    @objc private func screensChanged() { if running { buildWindow() } }

    /// "Keep the Desk under desktop icons" flipped, Arrange begun or ended, the window rebuilt:
    /// the Desk window goes to its layer, and the click layer (DeskClickLayer) comes up or goes
    /// away. Under the icons the Desk window itself never takes the mouse, so a plate left taking
    /// it is let go; the click layer takes it from there. Arrange mode brings the Desk window up
    /// to the click layer's level, so the whole frame takes the mouse as it always has.
    func applyLayer() {
        guard let w = window else { return }
        let under = DeskLayer.isOn(in: UserDefaults.desk)
        let layerActive = DeskClickLayer.active(underIcons: under, arranging: model.arrange.active)
        w.level = DeskLayer.level(underIcons: under && !model.arrange.active)
        if layerActive {
            if !w.ignoresMouseEvents { w.ignoresMouseEvents = true }
            if clickWindow == nil { clickWindow = makeClickWindow(frame: w.frame) }
        } else {
            clickWindow?.close(); clickWindow = nil
        }
        // The other displays' windows follow the same layer; under the icons each has its own click layer.
        for i in extras.indices {
            let e = extras[i].window
            e.level = DeskLayer.level(underIcons: under && !model.arrange.active)
            if layerActive {
                if !e.ignoresMouseEvents { e.ignoresMouseEvents = true }
                if extras[i].clickWindow == nil { extras[i].clickWindow = makeClickWindow(frame: e.frame) }
            } else {
                extras[i].clickWindow?.close(); extras[i].clickWindow = nil
            }
        }
        syncClickAreas()
        updateMouseThrough()
    }

    /// The click layer: a transparent window the Desk's size at the Desk's old level, holding
    /// only the plates over the click areas (DeskClickLayerView). Click-through until the pointer
    /// is over a plate, exactly as the Desk window is (updateMouseThrough).
    private func makeClickWindow(frame: NSRect) -> NSWindow {
        let w = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.level = DeskClickLayer.level
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.contentView = DeskClickLayerView(frame: NSRect(origin: .zero, size: frame.size))
        w.setFrame(frame, display: true)
        w.orderFront(nil)
        syncClickAreas(w, key: .main, offset: .zero)
        return w
    }

    /// The plates follow the frames (onHitAreasChange, every mouse-through check), on every
    /// display's click layer, each from its own window's elements (2.45): the frames are in the main
    /// window's coordinates, so another window's plates, its slanted ones too, move back by its offset.
    private func syncClickAreas() {
        if let main = clickWindow { syncClickAreas(main, key: .main, offset: .zero) }
        for e in extras { if let c = e.clickWindow { syncClickAreas(c, key: e.key, offset: e.offset) } }
    }

    private func syncClickAreas(_ w: NSWindow, key: DeskDisplay, offset: CGPoint) {
        guard let view = w.contentView as? DeskClickLayerView else { return }
        let plates = DeskClickLayer.plates(in: model.elements(on: key), offset: offset)
        view.areas = plates.areas
        view.slanted = plates.slanted
    }

    /// The window a Desk menu pops in and a click is judged against: the click layer while it
    /// stands in for the Desk window, else the Desk window. Both are the screen's size, so
    /// `pointerInWindow()` reads the same either way.
    /// On another display, that display's window (or its click layer) under the pointer.
    private var clickHost: NSWindow? {
        if let e = extraUnderPointer() { return e.clickWindow ?? e.window }
        return clickWindow ?? window
    }

    /// The window besides the main one whose display the pointer is on, nil on the main display.
    private func extraUnderPointer() -> ExtraWindow? {
        let m = NSEvent.mouseLocation
        return extras.first { $0.window.frame.contains(m) }
    }

    /// The key of the Desk window the pointer is on (DeskModel.windowFrames): a click there is
    /// judged against that window's elements.
    private var keyUnderPointer: DeskDisplay { extraUnderPointer()?.key ?? .main }

    /// True for an event from a Desk window or a click layer (or none: a global monitor's).
    private func isDeskEvent(_ event: NSEvent) -> Bool {
        guard let w = event.window else { return true }
        return w === window || w === clickWindow || extras.contains { $0.window === w || $0.clickWindow === w }
    }

    /// A transparent, click-through Desk window covering `frame`, above the desktop icons and
    /// below every app window. Every display's window is built the same way.
    private func makeDeskWindow(frame: NSRect, arranging: Bool) -> DeskWindow {
        let w = DeskWindow(contentRect: frame, styleMask: [.borderless],
                           backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        // Arrange mode carries over a rebuild (a display change): the window can still take the key.
        w.takesKey = arranging
        // Just below normal windows by default, not in the desktop layer: on newer macOS a click
        // on the desktop layer counts as clicking the wallpaper, which sweeps the windows away
        // instead of reaching the meeting row. Under the icons when the user chose that
        // (DeskLayer): then the click layer (DeskClickLayer) takes the clicks at this level.
        w.level = DeskLayer.level(underIcons: DeskLayer.isOn(in: UserDefaults.desk) && !arranging)
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        return w
    }

    /// One Desk window per display with pieces (DeskWindowPlan): the main one on the menu bar
    /// display with every role (wings, pill, notch, Dock follower, drawers, click layer, Arrange),
    /// and a plain one on each other display a piece draws on (the companion's included).
    private func buildWindow() {
        if let old = window {
            NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: old)
        }
        window?.close()
        // The menu bar display, not NSScreen.main (the screen with the key window).
        guard let screen = NSScreen.screens.first else { return }
        model.screens = MainActor.assumeIsolated { DeskScreens.current() }
        let w = makeDeskWindow(frame: screen.frame, arranging: model.arrange.active)
        model.topInset = screen.frame.maxY - screen.visibleFrame.maxY
        model.notchRect = screen.cameraNotch
        dock.screenChanged(screen)
        buildWingsWindow(on: screen)
        buildPillWindow(on: screen)
        model.deskSize = screen.frame.size
        MainActor.assumeIsolated { OledCareController.shared.deskWindowRebuilt(w) }
        w.contentView = FirstClickHostingView(rootView: DeskView(model: model))
        w.setFrame(screen.frame, display: true)
        w.orderFront(nil)
        window = w
        clickWindow?.close(); clickWindow = nil
        if DeskClickLayer.active(underIcons: DeskLayer.isOn(in: UserDefaults.desk), arranging: model.arrange.active) {
            clickWindow = makeClickWindow(frame: screen.frame)
        }
        // The bar's panel follows the Desk to its new screen.
        if model.arrange.active {
            arrangeBarScreen = 0
            arrangeBar.place(on: screen)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged),
            name: NSWindow.didChangeOcclusionStateNotification, object: w)
        buildExtraWindows(plannedExtraScreens())
        model.onExtraScreensChange = { [weak self] screens in self?.extraScreensChanged(screens) }
        updateMotion()
        // A pointer already resting near the Desk is watched from the start, before any movement;
        // once the frames arrive (onHitAreasChange) it takes the mouse over a click area.
        updateMouseThrough()
        DispatchQueue.main.async { [weak self] in self?.updateMouseThrough() }
        // A new screen: the drawer panels follow the Desk to it.
        MainActor.assumeIsolated { DrawerPanelController.shared.refresh() }
    }

    // MARK: The other displays' windows (DeskWindowPlan)

    /// The screens besides the main one that the layout draws on now.
    private func plannedExtraScreens() -> [DeskScreenInfo] {
        let desk = UserDefaults.desk
        let showMeetings = desk.object(forKey: "showMeetings") as? Bool ?? true
        var shown = MainActor.assumeIsolated {
            model.drawnArrangement(saved: desk.string(forKey: "layout") ?? DeskLayout.standard)
        }
        shown.pieces = shown.shown(showMeetings: showMeetings)
        return DeskWindowPlan.plan(shown, screens: model.screens, arranging: model.arrange.active).extraScreens
    }

    /// A layout change (DeskView's watch) added or emptied another display: its window comes or
    /// goes, and the main window stays as it is. Any other layout change builds nothing.
    private func extraScreensChanged(_ screens: [DeskScreenInfo]) {
        guard running, window != nil, screens != extras.map(\.screen) else { return }
        buildExtraWindows(screens)
        applyLayer()
    }

    /// The Dock moved to another display, resized or started or stopped hiding: the other displays'
    /// windows are built again when their Dock clearance or notch no longer matches. Screen
    /// parameter changes rebuild every window anyway (screensChanged).
    private func refreshExtraGeometry() {
        guard running, !extras.isEmpty else { return }
        let prefs = dock.prefs
        let stale = extras.contains { e in
            guard let ns = NSScreen.screens.first(where: { $0.frame == e.screen.frame && DeskScreens.id(of: $0) == e.screen.id }) else { return false }
            return DeskScreenGeometry.extra(e.screen, visibleFrame: ns.visibleFrame, notch: ns.cameraNotch,
                                            dockPrefs: prefs) != e.geometry
        }
        if stale { buildExtraWindows(extras.map(\.screen)) }
    }

    /// The Dock follower watches the other displays' windows as built now; a gone window's slide
    /// leaves the model.
    private func followDockOnExtras() {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let keys = Set(extras.map(\.key))
        model.extraDockInsets = model.extraDockInsets.filter { keys.contains($0.key) }
        dock.setExtras(extras.map { DockDisplay(key: $0.key, frame: DebugTree.topLeft($0.window.frame, primaryHeight: primaryHeight)) })
    }

    private func closeExtraWindows() {
        for e in extras {
            model.arrange.removeWindow(.id(e.screen.id ?? ""))
            NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: e.window)
            e.window.close()
            e.clickWindow?.close()
        }
        extras = []
    }

    /// A plain Desk window on each of `screens`: the pieces whose display shows there, at that
    /// screen's size and menu bar, its own notch and the always-shown Dock's clearance (the auto-hiding
    /// Dock's slide follows each one too, DockFollower), at the main window's layer, click-through, with a click layer under the icons.
    private func buildExtraWindows(_ screens: [DeskScreenInfo]) {
        closeExtraWindows()
        defer { followDockOnExtras() }
        guard let mainFrame = window?.frame else { return }
        let underIcons = DeskLayer.isOn(in: UserDefaults.desk)
        let dockPrefs = dock.prefs
        for info in screens {
            guard let ns = NSScreen.screens.first(where: { $0.frame == info.frame && DeskScreens.id(of: $0) == info.id }) else { continue }
            let w = makeDeskWindow(frame: ns.frame, arranging: model.arrange.active)
            let extra = DeskExtraWindow(geometry: DeskScreenGeometry.extra(info, visibleFrame: ns.visibleFrame, notch: ns.cameraNotch,
                                                                         dockPrefs: dockPrefs),
                                        offset: DeskWindowPlan.offset(of: ns.frame, from: mainFrame))
            w.contentView = FirstClickHostingView(rootView: DeskView(model: model, extra: extra))
            w.setFrame(ns.frame, display: true)
            w.orderFront(nil)
            let click = DeskClickLayer.active(underIcons: underIcons, arranging: model.arrange.active)
                ? makeClickWindow(frame: ns.frame) : nil
            extras.append(ExtraWindow(window: w, clickWindow: click, screen: info, offset: extra.offset,
                                      geometry: extra.geometry, key: extra.key))
            NotificationCenter.default.addObserver(
                self, selector: #selector(occlusionChanged),
                name: NSWindow.didChangeOcclusionStateNotification, object: w)
        }
        MainActor.assumeIsolated { OledCareController.shared.deskWindowsRebuilt(extraDeskWindows) }
        // A window that went takes its frames with it; a new one reports its own as it draws.
        model.keepFrames(for: Set(extras.map(\.key)))
        syncClickAreas()
    }

    /// A menu-bar-tall, click-through window over the notch, one level above the menu bar,
    /// that carries the island's wings (see NotchWingsView).
    private func buildWingsWindow(on screen: NSScreen) {
        wingsWindow?.close()
        wingsWindow = nil
        guard let notch = model.notchRect else { return }
        // The menu bar can be a point taller than the notch (39 vs 38 on a 14-inch MacBook Pro);
        // wings only as tall as the notch leave its bottom row showing under them.
        let barHeight = max(notch.height, model.topInset)
        // The wing itself, the camera and mic indicators beside the camera (item 67) and the flare.
        let pad = NotchWingsView.windowPad(notchHeight: notch.height)
        let frame = NSRect(x: screen.frame.minX + notch.minX - pad,
                           y: screen.frame.maxY - barHeight,
                           width: notch.width + pad * 2, height: barHeight)
        let w = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        // Above the menu bar and above menu bar tools that keep their own overlay on top of it
        // (Ice's tint re-raises itself, which is what hid the wings after a second).
        w.level = .popUpMenu
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        // Clickable (the island opens settings); clicks on its transparent edges fall through.
        w.ignoresMouseEvents = false
        w.contentView = FirstClickHostingView(rootView: NotchWingsView(model: model, notchWidth: notch.width, notchHeight: notch.height, barHeight: barHeight))
        w.setFrame(frame, display: true)
        w.orderFrontRegardless()
        wingsWindow = w
        // Keep winning: re-front every few seconds and whenever the Space changes.
        scheduleRefront()
    }

    /// The 3-second re-front the wings always had, shared with the pill (the Space change runs
    /// it too). Started by whichever of the two is built first.
    private func scheduleRefront() {
        wingsTimer?.invalidate()
        wingsTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.refrontIslands()
        }
    }

    /// Brings the wings, and the pill while it shows, back over menu bar tools that re-raise
    /// their own overlays. A hidden pill stays hidden.
    private func refrontIslands() {
        wingsWindow?.orderFrontRegardless()
        if let pill = pillWindow, pill.isVisible { pill.orderFrontRegardless() }
    }

    // MARK: The top-center pill (NotchPill, issue #119)

    /// The island as a pill over the middle of the menu bar, for a screen without a notch
    /// (NotchPill.builds): a borderless, clear window at the wings' level and collection
    /// behavior, sized by `NotchPill.frame` to the width its wings report
    /// (NotchWingsView.onPillWidth), hosting the wings view in its pill form. Nothing with the
    /// switch off, and nothing on a notched screen without the debug override, so the wings
    /// window and everything around it stay as they are there.
    private func buildPillWindow(on screen: NSScreen) {
        pillWindow?.close()
        pillWindow = nil
        pillContentWidth = 0
        let desk = UserDefaults.desk
        guard NotchPill.builds(on: NotchPill.isOn(in: desk), hasNotch: model.notchRect != nil,
                               forced: NotchPill.forced(in: desk)) else { return }
        let bar = Self.menuBarHeight(of: screen)
        // A hidden menu bar (full screen at launch) gives no frame yet: a round placeholder at
        // the top center, hidden until updatePill finds the bar.
        let initial = NotchPill.frame(screen: screen.frame, visibleFrame: screen.visibleFrame, contentWidth: 0)
            ?? CGRect(x: screen.frame.midX - bar / 2, y: screen.frame.maxY - bar, width: bar, height: bar)
        let w = NSWindow(contentRect: initial, styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.level = .popUpMenu
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        // Clickable (the pill opens Settings, its wings carry their menus); the window server
        // hands it only clicks on drawn pixels, so the clear margins fall through.
        w.ignoresMouseEvents = false
        // The bar is the pill's notch: text sized for its height, black the bar's full height.
        var view = NotchWingsView(model: model, notchWidth: 0, notchHeight: bar, barHeight: bar)
        view.pill = true
        view.onPillWidth = { [weak self] width in
            // Reported from inside a SwiftUI update: the window moves after it.
            DispatchQueue.main.async { self?.pillContentChanged(width) }
        }
        w.contentView = FirstClickHostingView(rootView: view)
        w.setFrame(initial, display: true)
        pillWindow = w
        if wingsTimer == nil { scheduleRefront() }
        updatePill()
    }

    /// The pill's wings want another width (text came, went or grew): the window takes the frame
    /// for it, shows or hides, and the camera light follows.
    private func pillContentChanged(_ width: CGFloat) {
        guard pillWindow != nil, pillContentWidth != width else { return }
        pillContentWidth = width
        updatePill()
        MainActor.assumeIsolated { CameraLightController.shared.followPill() }
    }

    /// Shows or hides the pill by `NotchPill.shows`: the switch on, no notch (or the override),
    /// the menu bar visible and the pointer out of it, and something to draw. Runs on every
    /// mouse move (one guard without a pill window), on a Space, screen or width change and when
    /// Sanduhr becomes active. While it shows it also follows the menu bar's frame.
    private func updatePill() {
        guard let w = pillWindow else { return }
        guard let screen = w.screen ?? window?.screen ?? NSScreen.screens.first else {
            if w.isVisible { w.orderOut(nil) }
            return
        }
        let desk = UserDefaults.desk
        let frame = NotchPill.frame(screen: screen.frame, visibleFrame: screen.visibleFrame, contentWidth: pillContentWidth)
        let shows = NotchPill.shows(
            on: NotchPill.isOn(in: desk),
            hasNotch: model.notchRect != nil && !NotchPill.forced(in: desk),
            isMainScreen: true,
            menuBarVisible: frame != nil,
            pointerInMenuBar: NotchPill.pointerInMenuBar(NSEvent.mouseLocation, screen: screen.frame,
                                                         barHeight: screen.frame.maxY - screen.visibleFrame.maxY))
            && pillContentWidth > 0
        if shows, let frame {
            if w.frame != frame { w.setFrame(frame, display: true) }
            if !w.isVisible { w.orderFrontRegardless() }
        } else if w.isVisible {
            w.orderOut(nil)
        }
    }

    /// The pill switch flipped (Settings, Desk, Notch) or the hook wrote it: the pill comes up
    /// or goes away on the Desk's screen, live, as applyLayer does for the click layer.
    func applyPill() {
        guard running, let screen = window?.screen ?? NSScreen.screens.first else { return }
        buildPillWindow(on: screen)
        MainActor.assumeIsolated { CameraLightController.shared.followPill() }
        // The pill counts as the island for the camera and mic indicators (AVIndicatorPlacement).
        MainActor.assumeIsolated { AVIndicatorController.shared.update() }
    }

    /// The pill's frame in screen coordinates while the pill is up (built, with something
    /// drawn), nil otherwise: the glow and the camera light hug it (NotchGlowController,
    /// CameraLightController). The pointer passing through the menu bar hides the window for a
    /// moment without changing this, so a light already on keeps its place.
    var pillFrame: CGRect? {
        guard let w = pillWindow, pillContentWidth > 0 else { return nil }
        return w.frame
    }

    /// `pillFrame` in points from `screen`'s top-left corner, the way `NSScreen.cameraNotch`
    /// reports the notch, so the glow and the camera light can treat the pill as one. Nil while
    /// the pill is not up, or sits on another screen.
    func pillRect(on screen: NSScreen) -> CGRect? {
        guard let frame = pillFrame, pillWindow?.screen === screen else { return nil }
        return Self.pillLocalRect(frame, screen: screen.frame)
    }

    /// A pill frame (AppKit screen coordinates) as a rect hanging from `screen`'s top edge, in
    /// points from its top-left corner.
    static func pillLocalRect(_ frame: CGRect, screen: CGRect) -> CGRect {
        CGRect(x: frame.minX - screen.minX, y: screen.maxY - frame.maxY, width: frame.width, height: frame.height)
    }

    /// The menu bar's height on `screen`; its usual thickness while the bar is hidden (full
    /// screen, auto-hide), when the screen reports no inset.
    static func menuBarHeight(of screen: NSScreen) -> CGFloat {
        let inset = screen.frame.maxY - screen.visibleFrame.maxY
        return inset > 0 ? inset : NSStatusBar.system.thickness
    }

    @objc private func spaceChanged() {
        dock.refreshPrefs()
        refrontIslands()
        updateMouseThrough()
    }

    /// The window ignores the mouse, except while the pointer is over a Desk element that takes
    /// clicks (DeskHitTest), so the desktop and its icons keep working and those can be clicked.
    private func watchMouse() {
        let moved: (NSEvent) -> Void = { [weak self] _ in self?.updateMouseThrough() }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved], handler: moved) {
            mouseMonitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved], handler: { event in
            moved(event); return event
        }) {
            mouseMonitors.append(l)
        }
        // A drag ends (DeskPointerDrag): the window was held as it was while the button was down,
        // so it catches up with the pointer now, wherever the drop landed.
        let released: (NSEvent) -> Void = { [weak self] _ in
            DispatchQueue.main.async { [weak self] in self?.updateMouseThrough() }
        }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .rightMouseUp], handler: released) {
            mouseMonitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseUp, .rightMouseUp], handler: { event in
            released(event); return event
        }) {
            mouseMonitors.append(l)
        }
        // Clicks: whichever app macOS gives the click to, if it landed on a meeting row with a
        // link, open the meeting (DeskHitTest decides what is under the pointer). A plain click
        // on the meters does nothing. A click that reaches Desk itself is consumed.
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown], handler: { [weak self] event in
            // Another app's window over the clock means the click was meant for that app.
            guard let self, !self.model.arrange.active, !Self.appWindowCoversPointer() else { return }
            // A control-click is a two-finger click.
            if event.modifierFlags.contains(.control) { self.limitMenuAfterMissedClick(); return }
            _ = self.clickUnderPointer()
        }) {
            mouseMonitors.append(g)
        }
        // A two-finger click that still went to another app (the desktop) over the meters.
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.rightMouseDown], handler: { [weak self] _ in
            guard let self, !self.model.arrange.active else { return }
            self.limitMenuAfterMissedClick()
        }) {
            mouseMonitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown], handler: { [weak self] event in
            // Same process as the widget and its settings: only clicks on the desk layer (or
            // its click layer) count.
            guard let self, self.isDeskEvent(event) else { return event }
            // Arrange mode: the click is the pieces' and the bar's (SwiftUI's gestures), never a join.
            if self.model.arrange.active { return event }
            // Control-click is a two-finger click.
            if event.modifierFlags.contains(.control) { return self.limitMenuUnderPointer(event) ? nil : event }
            return self.clickUnderPointer() ? nil : event
        }) {
            mouseMonitors.append(l)
        }
        // Two-finger clicks: on the meters, the limit menu. The window takes the mouse while the
        // pointer is over the meters and the hit plate behind them (DeskPointerMenu) gives every
        // point there a drawn pixel, so the click reaches Desk and the desktop never sees it.
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown], handler: { [weak self] event in
            guard let self, self.isDeskEvent(event) else { return event }
            if self.model.arrange.active { return event }
            return self.limitMenuUnderPointer(event) ? nil : event
        }) {
            mouseMonitors.append(l)
        }
        // The meters moved under a still pointer (a limit came or went, a font change): take the
        // mouse or let it through again without waiting for the pointer to move.
        model.onHitAreasChange = { [weak self] in self?.updateMouseThrough() }
    }

    /// A two-finger click over the meters that went to another app anyway (the window had not
    /// taken the mouse yet): Desk opens the limit menu itself, a moment later, unless an app
    /// window covers the meters or that app opened its own menu (DeskPointerMenu.fallbackOpens).
    /// The window then takes the mouse, so the next click reaches Desk directly.
    private func limitMenuAfterMissedClick() {
        guard DeskHitTest.hasMenu(elementUnderPointer()), !Self.appWindowCoversPointer() else { return }
        updateMouseThrough()
        DispatchQueue.main.asyncAfter(deadline: .now() + DeskPointerMenu.fallbackDelay) { [weak self] in
            guard let self, let w = self.clickHost, let view = w.contentView else { return }
            let hit = self.elementUnderPointer()
            guard DeskPointerMenu.fallbackOpens(overMeters: DeskHitTest.hasMenu(hit),
                                                appWindowCovers: Self.appWindowCoversPointer(),
                                                otherMenuOpen: Self.otherAppMenuOpen()) else { return }
            let at = view.convert(w.mouseLocationOutsideOfEventStream, from: nil)
            self.menu(for: hit).popUp(positioning: nil, at: at, in: view)
        }
    }

    /// True when another app has a menu open (a window on the pop-up menu layer). Window list
    /// metadata only: no Screen Recording permission needed.
    private static func otherAppMenuOpen() -> Bool {
        let menuLayer = Int(CGWindowLevelForKey(.popUpMenuWindow))
        let mine = ProcessInfo.processInfo.processIdentifier
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return false }
        return list.contains {
            ($0[kCGWindowLayer as String] as? Int) == menuLayer && ($0[kCGWindowOwnerPID as String] as? Int32) != mine
        }
    }

    /// The Desk element under the pointer (DeskHitTest), nil where Desk lets the mouse through.
    private func elementUnderPointer() -> DeskElement? {
        guard let point = pointerInWindow() else { return nil }
        return DeskHitTest.element(at: point, in: clickableElements())
    }

    /// The elements that take a click right now on the window under the pointer (2.45: each window
    /// its own, so every copy of a piece on All displays takes clicks): all of them, or the click
    /// layer's small pieces while it stands in for the Desk window under the icons
    /// (DeskClickLayer.elements).
    private func clickableElements() -> [DeskElement] {
        let extra = extraUnderPointer()
        let all = model.elements(on: extra?.key ?? .main)
        let layer = extra.map { $0.clickWindow } ?? clickWindow
        return layer == nil ? all : DeskClickLayer.elements(in: all)
    }

    /// A two-finger click on the meters opens the limit menu for the row under the pointer
    /// (LimitMenu): Accounts, Hide, the warnings item, Alerts Settings…, then the shared menu.
    /// On now playing (the Desk line or the strip under the camera), its menu instead.
    private func limitMenuUnderPointer(_ event: NSEvent) -> Bool {
        let hit = elementUnderPointer()
        guard let view = clickHost?.contentView, DeskHitTest.hasMenu(hit) else { return false }
        NSMenu.popUpContextMenu(menu(for: hit), with: event, for: view)
        return true
    }

    /// The two-finger menu for a hit: now playing's, a watcher's, the indicators', the shared menu
    /// on the meetings and the account name, or the limit menu on the meters. Every one of them
    /// has Arrange Desk… (item 60): the shared menu carries it, the others end with it.
    private func menu(for hit: DeskElement?) -> NSMenu {
        if hit?.kind == .watcher {
            return withArrangeItem(WatcherMenu.menu(for: DeskHitTest.watcher(hit, in: model.watchers)?.id))
        }
        if hit?.kind == .avIndicators { return withArrangeItem(AVIndicatorMenu.menu(model.avIndicators)) }
        if hit?.kind == .nowPlaying || hit?.kind == .nowPlayingNext {
            return withArrangeItem(NowPlayingController.shared.menu())
        }
        if DeskHitTest.hasSharedMenu(hit) {
            let menu = NSMenu()
            // The clock's Desk Look Settings… and the message's Edit Messages… (DeskPieceClicks), above
            // the shared items, whose Settings… then reads All Settings….
            let extra = hit.flatMap { DeskPieceClicks.menuItem($0.kind) }
            if let extra {
                // A Launcher button's item opens Settings, Launcher at that button.
                let launcher = hit?.kind == .launcherButton
                let item = NSMenuItem(title: extra.title,
                                      action: launcher ? #selector(launcherSettingsFromMenu(_:)) : #selector(pieceSettingsFromMenu(_:)),
                                      keyEquivalent: "")
                item.target = self
                item.representedObject = launcher ? (hit?.key ?? "") : extra.section.rawValue
                menu.addItem(item)
                menu.addItem(.separator())
            }
            addStandardItems(to: menu, allSettings: extra != nil)
            return menu
        }
        return limitMenu(for: hit)
    }

    /// Desk Look Settings… (the clock's menu) or Edit Messages… (the message's): Settings at that page.
    @objc private func pieceSettingsFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let page = SettingsSection.resolve(raw) else { return }
        MainActor.assumeIsolated { SettingsWindowController.shared.show(page.section, anchor: page.anchor) }
    }

    /// Launcher Settings… (a Launcher button's menu): Settings, Launcher, at that button.
    @objc private func launcherSettingsFromMenu(_ sender: NSMenuItem) {
        let index = (sender.representedObject as? String).flatMap(Int.init)
        MainActor.assumeIsolated { SettingsWindowController.shared.showLauncher(button: index) }
    }

    /// "Arrange Desk…" (item 60), at the end of a Desk menu that has no shared items.
    private func withArrangeItem(_ menu: NSMenu) -> NSMenu {
        menu.addItem(.separator())
        menu.addItem(arrangeMenuItem())
        return menu
    }

    private func arrangeMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: DeskArrangeCopy.menuItem, action: #selector(arrangeFromMenu), keyEquivalent: "")
        item.target = self
        return item
    }

    /// After the menu has closed, so the window takes the mouse and the key with nothing tracking.
    @objc private func arrangeFromMenu() {
        DispatchQueue.main.async { [weak self] in self?.arrangeDesk() }
    }

    /// Pops `menu` at the pointer in the Desk window.
    private func popUpAtPointer(_ menu: NSMenu) {
        guard let w = clickHost, let view = w.contentView else { return }
        menu.popUp(positioning: nil, at: view.convert(w.mouseLocationOutsideOfEventStream, from: nil), in: view)
    }

    /// The limit menu for a hit on the meters: that row's limit, or none beside the rows.
    private func limitMenu(for hit: DeskElement?) -> NSMenu {
        let tier = hit?.kind == .meterRow ? hit?.key.flatMap(Tier.init(rawValue:)) : nil
        let menu = NSMenu()
        // Event monitors and their follow-ups run on the main thread. Arrange Desk… comes with
        // the shared items under the limit's own.
        MainActor.assumeIsolated { (NSApp.delegate as? AppDelegate)?.addLimitMenuItems(to: menu, tier: tier) }
        return menu
    }

    /// Pointer position in the window's SwiftUI coordinates (top-left origin).
    /// The pointer on one Desk window, y down in its points (the Desk's frames), nil when it is on another window
    /// or Desk is off: the close watch and a walking launcher sprite's pointer check compare it with the sprites' live areas.
    func pointer(on display: DeskDisplay) -> CGPoint? {
        let m = NSEvent.mouseLocation
        guard let w = display == .main ? window : extras.first(where: { $0.key == display })?.window,
              w.frame.contains(m) else { return nil }
        let p = w.convertPoint(fromScreen: m)
        return CGPoint(x: p.x, y: w.frame.height - p.y)
    }

    private func pointerInWindow() -> CGPoint? {
        guard let w = window else { return nil }
        let p = w.convertPoint(fromScreen: NSEvent.mouseLocation)
        return CGPoint(x: p.x, y: w.frame.height - p.y)
    }

    /// The Desk window's size, for checking the frames (DeskFrameCheck); nil while Desk is off.
    var windowSize: CGSize? { window?.frame.size }

    /// True when a normal app window (layer 0) is under the pointer. Desk sits at layer -1.
    private static func appWindowCoversPointer() -> Bool {
        guard let screen = NSScreen.screens.first else { return false }
        let m = NSEvent.mouseLocation
        let point = CGPoint(x: m.x, y: screen.frame.height - m.y)   // CoreGraphics: top-left origin
        let mine = ProcessInfo.processInfo.processIdentifier
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return false }
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerPID as String] as? Int32) != mine,
                  let b = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = b["X"], let y = b["Y"], let w = b["Width"], let h = b["Height"] else { continue }
            if CGRect(x: x, y: y, width: w, height: h).contains(point) { return true }
        }
        return false
    }

    /// A left click on whatever DeskHitTest finds under the pointer: a meeting row opens its
    /// link, the calendar note opens System Settings, the account label switches to the next
    /// account (as the widget chip does; a manual switch, so following pauses). The meters are
    /// passive (item 41): a plain click there does nothing at all, and the widget, history and
    /// tools are in their two-finger menu. True when the click was Desk's, so it goes no further.
    private func clickUnderPointer() -> Bool {
        guard let hit = elementUnderPointer() else { return false }
        switch hit.kind {
        case .meetingRow:
            guard let i = hit.key.flatMap(Int.init), model.meetings.indices.contains(i),
                  let link = model.meetings[i].link else { return false }
            MeetingOpener.open(link)
        case .note:
            model.openCalendarSettings()
        case .account:
            // Event monitors run on the main thread.
            MainActor.assumeIsolated { (NSApp.delegate as? AppDelegate)?.viewModel.cycleAccount() }
        case .nowPlaying:
            NowPlayingController.shared.togglePlayPause()
        case .nowPlayingNext:
            NowPlayingController.shared.next()
        case .watcher:
            // Its link, https only; a watcher without one takes the click and does nothing (the
            // window holds the mouse there for the two-finger menu).
            WatcherMenu.open(DeskHitTest.watcher(hit, in: model.watchers))
        case .avIndicators:
            // Read-only: a click opens the same menu as a two-finger click, a moment later so it
            // doesn't track inside the event monitor.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.popUpAtPointer(AVIndicatorMenu.menu(self.model.avIndicators))
            }
        case .launcherButton:
            clickLauncher(hit)
        case .meters, .meterRow, .clock, .message, .claudeLine:
            // The window holds the mouse over these so a two-finger click reaches their menu
            // (DeskPieceClicks for the clock, message and claude line); a plain click is
            // swallowed there, so nothing reacts to it. Their settings are in that menu.
            break
        case .meetings:
            return false
        }
        return true
    }

    /// A left click on a Launcher button: it dips, then opens its app or link through Launch Services (the id is
    /// resolved again now; a button with no Mac app here opens Settings, Launcher at it instead).
    private func clickLauncher(_ hit: DeskElement) {
        guard let index = LauncherClick.index(of: hit) else { return }
        // A runs-away button: a fleeing sprite takes the click and opens nothing (it dodges), a tired one opens, and
        // with Reduce Motion the first click only asks (LauncherSprites.chaseClick).
        guard LauncherSprites.clickAllowed(index: index) else { return }
        let store = LauncherStore.shared
        store.pressed = index
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { if store.pressed == index { store.pressed = nil } }
        let masked = MainActor.assumeIsolated { StreamerMode.shared.mask.on }
        let shown = MainActor.assumeIsolated { DeskDesignPreview.shared.launcher } ?? store.model
        LauncherClick.perform(index: index, model: shown, resolver: LaunchServicesResolver(), workspace: LiveWorkspace(),
                              masked: masked,
                              openSettings: { i in DispatchQueue.main.async { MainActor.assumeIsolated { SettingsWindowController.shared.showLauncher(button: i) } } },
                              toast: { text in DispatchQueue.main.async { Notifier.shared.launcherFailed(text) } })
    }

    /// The limit menu's Show Widget: a hidden widget comes back beside the meters, or where it
    /// was when the meters are not drawn.
    func showWidgetBesideMeters() {
        // The copy of the meters the menu was opened on, else the main window's, else any window's.
        let f = DeskWindowElements.metersFrame(model.windowFrames, preferring: keyUnderPointer)
        guard let w = window, !f.isEmpty else {
            MainActor.assumeIsolated { (NSApp.delegate as? AppDelegate)?.showPanel() }
            return
        }
        let onScreen = CGRect(x: w.frame.minX + f.minX, y: w.frame.maxY - f.maxY,
                              width: f.width, height: f.height)
        // The meters may draw on another display's window: the screen they are on.
        let screen = NSScreen.screens.first { $0.frame.intersects(onScreen) } ?? w.screen
        // Menu items act on the main thread.
        MainActor.assumeIsolated { (NSApp.delegate as? AppDelegate)?.showPanel(beside: onScreen, on: screen) }
    }

    /// Takes the mouse over the clickable pieces (DeskHitTest: meeting rows with a link, the
    /// calendar note, the account label, the meters) and lets it through everywhere else. Runs on
    /// every mouse move, when the frames change, when the window appears, on a Space or app
    /// switch, and on the close watch's tick while the pointer is near a block (DeskPointerWatch).
    private func updateMouseThrough() {
        // The pill hides under the pointer in the menu bar and comes back after (NotchPill).
        updatePill()
        guard let w = window, let point = pointerInWindow() else {
            watchApproach(false)
            return
        }
        // Arrange mode (item 60) takes the whole frame; otherwise only the click areas, as before.
        let arranging = model.arrange.active
        let wanted = DeskArrange.takesMouse(arranging: arranging,
                                            overElement: DeskHitTest.element(at: point, in: clickableElements()) != nil)
        // Outside Arrange mode, a button held down (a file dragged from the desktop) keeps the
        // window as it was, so a drag that started elsewhere crosses the plates to the Finder
        // (DeskPointerDrag); the button coming up runs this again.
        // Under the desktop icons (DeskLayer) the Desk window can't be clicked: Finder's icon
        // window covers it. The click layer (DeskClickLayer) takes the mouse in its place, over
        // the same areas, and the Desk window keeps ignoring it.
        syncClickAreas()
        if arranging {
            // Arrange mode (2.44) runs on every Desk window: each takes the mouse over its whole
            // frame (they sit on different displays), so a drag starts on any of them, and the bar
            // follows the pointer to its display.
            for d in deskWindows where d.ignoresMouseEvents { d.ignoresMouseEvents = false }
            arrangeBarFollowPointer()
        } else {
            // On another display, that display's window (or its click layer) takes the mouse, and
            // every other Desk window lets it through.
            let extra = extraUnderPointer()
            let taker = extra.map { $0.clickWindow ?? $0.window } ?? clickWindow ?? w
            let over = DeskPointerDrag.takesMouse(wanted: wanted, buttonDown: NSEvent.pressedMouseButtons != 0,
                                                  takingNow: !taker.ignoresMouseEvents)
            if taker.ignoresMouseEvents == over { taker.ignoresMouseEvents = !over }
            let others: [NSWindow] = [w, clickWindow].compactMap { $0 } + extras.flatMap { [$0.window, $0.clickWindow].compactMap { $0 } }
            for o in others where o !== taker && !o.ignoresMouseEvents { o.ignoresMouseEvents = true }
        }
        // The blocks of the window the pointer is on.
        let blocks = model.hitFrames(in: keyUnderPointer).watchedBlocks(piecesTakeClicks: DeskPieceClicks.isOn(in: UserDefaults.desk))
        nearBlocks = DeskPointerWatch.near(point, frames: blocks)
        // The auto-hiding Dock's edge (item 56) runs the same watch, which reads the window list.
        watchApproach(nearBlocks || dock.wantsWatch(pointer: dockPointer()))
    }

    /// The close watch's tick: a pointer that has not moved since the last tick needs nothing
    /// for the click areas (layout changes arrive through onHitAreasChange), so a resting pointer
    /// costs one read. Near the auto-hiding Dock's edge the tick also looks for the Dock
    /// (DockFollower, DockWatch), and the watch stops once neither needs it.
    private func watchTick() {
        let p = NSEvent.mouseLocation
        // A walking Launcher sprite moves its click area under a still pointer.
        let key = keyUnderPointer
        let live = DeskPointerWatch.liveNear(model.liveLauncherFrames[key]?() ?? [:], pointer: pointer(on: key))
        let moved = p != lastWatchedPointer
        if moved || live != lastWatchedLive {
            lastWatchedPointer = p
            lastWatchedLive = live
            updateMouseThrough()
        }
        guard approachTimer != nil, window != nil else { return }
        let point = dockPointer()
        dock.tick(pointer: point, moved: moved)
        if !nearBlocks, !dock.wantsWatch(pointer: point) { watchApproach(false) }
    }

    /// Starts the close watch when `on` and none runs, stops it when off. Common run loop modes,
    /// so it keeps ticking while a menu tracks or a window drags.
    private func watchApproach(_ on: Bool) {
        if !on {
            approachTimer?.invalidate()
            approachTimer = nil
            lastWatchedPointer = nil
            lastWatchedLive = [:]
            return
        }
        guard approachTimer == nil else { return }
        let t = Timer(timeInterval: DeskPointerWatch.interval, repeats: true) { [weak self] _ in
            self?.watchTick()
        }
        t.tolerance = DeskPointerWatch.interval / 2
        RunLoop.main.add(t, forMode: .common)
        approachTimer = t
    }

    // MARK: Arrange mode (item 60)

    private var arrangeKeyMonitor: Any?
    /// The bar with Cancel and Done, in its own floating panel while arranging.
    private let arrangeBar = DeskArrangeBarController()
    /// The windows put away while arranging (Settings), brought back when it ends.
    private var arrangeStash: DeskArrangeStash?

    /// state.yaml's `desk_arrange.click_through`: `whole` while arranging with the window taking
    /// the mouse, `drawn` otherwise.
    var clickThrough: String {
        DeskArrange.clickThrough(arranging: model.arrange.active, windowTakesMouse: window.map { !$0.ignoresMouseEvents } ?? false)
    }

    /// The screen the bar's panel is on while arranging, by index in NSScreen.screens.
    private var arrangeBarScreen: Int?

    /// The bar's panel moves to the display under the pointer when the pointer crosses to another
    /// one (DeskArrange.barScreen); on the same display it stays put.
    private func arrangeBarFollowPointer() {
        let screens = NSScreen.screens
        guard let i = DeskArrange.barScreen(pointer: NSEvent.mouseLocation, screens: screens.map(\.frame),
                                            current: arrangeBarScreen),
              i != arrangeBarScreen, i < screens.count else { return }
        arrangeBarScreen = i
        arrangeBar.place(on: screens[i])
    }

    /// state.yaml's `desk_arrange.bar_visible`: the bar's panel is on screen.
    var arrangeBarVisible: Bool { arrangeBar.isVisible }

    /// "Arrange Desk…" in every Desk menu, the menu bar item's and the widget's menus, and on
    /// Settings, Desk, Layout: the pieces get outlines and handles and the window takes clicks over
    /// the whole screen. Settings steps aside until it ends, and the bar with Cancel and Done floats
    /// above every window at the middle of the Desk's screen, taking the key: Return is Done,
    /// Escape is Cancel, wherever the key focus is in Sanduhr. Nothing is saved until Done. While
    /// Desk is off, or already arranging, nothing happens.
    func arrangeDesk() {
        guard running, model.desktopOn, !model.arrange.active, let w = window as? DeskWindow else { return }
        model.arrange.begin()
        w.takesKey = true
        // Every display gets a window while arranging (DeskWindowPlan.plan), so a piece can go to
        // one that has none yet; each can take the key after a click on a piece.
        extraScreensChanged(plannedExtraScreens())
        for e in extras { e.window.takesKey = true }
        // Under the icons (DeskLayer) the windows come up for the edit, and the click layers rest.
        applyLayer()
        // Arrange runs on the main thread (menus, Settings' button, the debug hooks).
        arrangeStash = MainActor.assumeIsolated {
            let stash = DeskArrangeStash()
            stash.hide([SettingsWindowController.shared.window])
            return stash
        }
        NSApp.activate()
        // The bar opens on the display under the pointer (else the Desk's) and follows the pointer.
        let screens = NSScreen.screens
        arrangeBarScreen = DeskArrange.barScreen(pointer: NSEvent.mouseLocation, screens: screens.map(\.frame), current: nil)
        arrangeBar.show(on: arrangeBarScreen.map { screens[$0] } ?? w.screen ?? screens.first)
        arrangeKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.model.arrange.active,
                  let end = DeskArrange.endKey(event.keyCode) else { return event }
            self.endArrange(keep: end.keep)
            return nil
        }
        updateMouseThrough()
    }

    /// Done (or Return) keeps the edit, writing the layout once; Cancel (or Escape) drops it.
    /// Either way the bar's panel closes, Settings comes back if Arrange put it away, and the
    /// window goes back to taking clicks only where something is drawn.
    func endArrange(keep: Bool) {
        if let m = arrangeKeyMonitor {
            NSEvent.removeMonitor(m)
            arrangeKeyMonitor = nil
        }
        guard model.arrange.active else { return }
        if keep { model.arrange.done() } else { model.arrange.cancel() }
        arrangeBar.close()
        arrangeBarScreen = nil
        for case let d as DeskWindow in deskWindows {
            d.takesKey = false
            d.resignKey()
        }
        // The displays that only had a window for the edit lose it; one that gained a piece keeps it.
        extraScreensChanged(plannedExtraScreens())
        if let stash = arrangeStash {
            arrangeStash = nil
            MainActor.assumeIsolated { stash.restore() }
        }
        // Back under the icons, with the click layer, when that is the choice (DeskLayer).
        applyLayer()
        updateMouseThrough()
    }

    /// estedesk://join-next opens the next meeting's link (the join shortcut does the same, see applyHotKeys).
    /// estedesk://join-next, estedesk://settings (and the same on sanduhr://), forwarded by
    /// the app delegate. settings/<page>#<anchor> opens a page at a section (Settings v2, slice 3);
    /// the host alone opens Settings where it was left.
    func handle(_ url: URL) {
        if url.host == "join-next" { joinNext() }
        if url.host == "desk" { showSettings() }
        if url.host == "settings" {
            let target = SettingsLink.target(url)
            MainActor.assumeIsolated { SettingsWindowController.shared.show(target.section, anchor: target.anchor) }
        }
    }

    private func joinNext() {
        model.refreshEvents()
        if let link = model.nextJoinable?.link { MeetingOpener.open(link) } else { NSSound.beep() }
    }

    @objc private func joinNextFromMenu() { joinNext() }

    @objc private func joinMeeting(_ sender: NSMenuItem) {
        if let link = sender.representedObject as? URL { MeetingOpener.open(link) }
    }

    /// Rebuilt each time it opens: today's meetings first, each one clickable when it has a link.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        model.refreshEvents()
        if model.meetings.isEmpty {
            let none = NSMenuItem(title: model.calendarNote ?? model.noMeetingsLine, action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        }
        for meeting in model.meetings {
            let label = meeting.service.map { "\(meeting.time)   \(meeting.title)   (join on \($0))" } // streamer: masked — the Desk model hands over meetings already masked
                ?? "\(meeting.time)   \(meeting.title)" // streamer: masked — the Desk model hands over meetings already masked
            let row = NSMenuItem(title: label, action: meeting.link == nil ? nil : #selector(joinMeeting(_:)), keyEquivalent: "")
            row.target = self
            row.representedObject = meeting.link
            row.isEnabled = meeting.link != nil
            menu.addItem(row)
        }
        let next = NSMenuItem(title: "Join next meeting", action: #selector(joinNextFromMenu), keyEquivalent: "j")
        next.target = self
        next.isEnabled = model.nextJoinable != nil
        menu.addItem(.separator())
        menu.addItem(next)
        menu.addItem(.separator())
        addStandardItems(to: menu)
    }

    /// The Settings shortcut, …/settings links and the notch island: the one Settings window, at `section`
    /// when given.
    func showSettings(_ section: SettingsSection? = nil) {
        // Hotkeys, links and taps all arrive on the main thread.
        MainActor.assumeIsolated { SettingsWindowController.shared.show(section) }
    }

    /// Settings' "Desk menu in the menu bar" switch.
    func setMenuIcon(_ on: Bool) {
        if on, statusItem == nil { buildMenu() }
        if !on, let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    /// The same items as the menu bar item's menu and the widget's menu (SanduhrMenu).
    /// `allSettings` names Settings… "All Settings…", for a menu with a page's own Settings item.
    private func addStandardItems(to menu: NSMenu, allSettings: Bool = false) {
        // Menus are built on the main thread.
        MainActor.assumeIsolated { (NSApp.delegate as? AppDelegate)?.addMenuItems(to: menu, allSettings: allSettings) }
    }

    private func buildMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "clock", accessibilityDescription: "Desk")
        let menu = NSMenu()
        menu.delegate = self
        menuNeedsUpdate(menu)
        item.menu = menu
        statusItem = item
    }
}

/// The Desk window. It never takes the key, except in Arrange mode (item 60), where a click on a
/// piece may make it key; Return and Escape still reach the key monitor from there.
final class DeskWindow: NSWindow {
    var takesKey = false
    override var canBecomeKey: Bool { takesKey }
}

/// Takes the first click instead of spending it on activating Desk, so one click joins.
/// Desk sets these windows' frames itself, so the view never sizes its window: by default a
/// hosting view resizes the window to its content, which shrank the notch wings window to
/// 0 x 0 when the notch was switched off and regrew it above the screen when switched back on.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        sizingOptions = []
    }

    @MainActor @preconcurrency required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Opens a join link in the meeting's own app when it is installed (Teams, Zoom), so there is
/// no browser tab in between; anything else, or a Mac without the app, goes to the browser.
enum MeetingOpener {
    private static let apps: [(host: String, bundleIDs: [String])] = [
        ("teams.microsoft.com", ["com.microsoft.teams2", "com.microsoft.teams"]),
        ("teams.live.com", ["com.microsoft.teams2", "com.microsoft.teams"]),
        ("zoom.us", ["us.zoom.xos"]),
    ]

    static func open(_ link: URL) {
        let host = link.host ?? ""
        for entry in apps where host.hasSuffix(entry.host) {
            for id in entry.bundleIDs {
                if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                    let config = NSWorkspace.OpenConfiguration()
                    config.activates = true
                    // network: your-browser (a meeting link opens in its app, else the browser)
                    NSWorkspace.shared.open([link], withApplicationAt: app, configuration: config) { _, error in
                        if error != nil { DispatchQueue.main.async { _ = NSWorkspace.shared.open(link) } } // network: your-browser (the fallback when the app will not open it)
                    }
                    return
                }
            }
        }
        // network: your-browser (a meeting link opens in the browser)
        NSWorkspace.shared.open(link)
    }
}

extension Notification.Name {
    /// The shortcuts registered again; DeskController.takenShortcuts may have changed.
    static let sanduhrHotKeysDidRegister = Notification.Name("sanduhrHotKeysDidRegister")
}
