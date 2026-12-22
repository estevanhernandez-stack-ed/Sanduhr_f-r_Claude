import AppKit
import Combine
import Sparkle
import SwiftUI

/// Creates the borderless floating panel + menu bar status item.
/// Runs headless (LSUIElement=YES in Info.plist) so there's no dock icon.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Reset Sanduhr… ran (Settings v2, slice 5): quitting writes nothing back into the folders
    /// the reset just emptied (ResetGate turns the writers off).
    static var resetting: Bool { ResetGate.isOn }

    /// The reset's last sweep, run at quit: whatever a stray write put back since the run, once
    /// more, for the parts that were checked.
    static var resetSweep: (() -> Void)?

    let viewModel = UsageViewModel()
    /// Codex's limits from its own rollouts (agent sources, item 3): polls only while Codex is ticked
    /// in the setup and demo mode is off. Nothing draws it yet.
    let codexUsage = CodexUsageService()
    /// What the widget needs about sources beyond the view model (WidgetSources).
    let widgetSources = WidgetSourcesState()
    /// Codex's history, `snapshot.codex.json` and alerts (item 4), fed by the service's readings.
    private let codexRecorder = CodexRecorder()
    private var panel: FloatingPanel?
    private var statusItem: NSStatusItem?
    /// Rotate's timer (Settings, General, Menu bar), nil in every other mode; the step counts its turns.
    private var menuBarRotateTimer: Timer?
    private var menuBarStep = 0
    // network: sparkle-update (Sparkle checks the appcast once a day; Settings, Updates turns that off)
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    /// Sparkle's settings and Check for Updates… for Settings, Updates; the same updater the menus use.
    private(set) lazy var updates = UpdaterSettings(controller: updaterController)
    /// Keeps Sanduhr out of App Nap. Its windows sit on the desktop layer, under every app window,
    /// so macOS counts them as hidden and naps the app: the five-minute refresh timer then stops
    /// firing, and after fifteen minutes Desk drops the meters as stale. A fetch every five
    /// minutes costs next to nothing; idle system sleep is still allowed.
    private var appNapActivity: NSObjectProtocol?

    /// Claude Code's hooks post `com.626labs.sanduhr.claude-code.waiting` and `.done` (Darwin
    /// notifications, never a launch); registered for the life of the app.
    private var claudeCodeSignal: ClaudeCodeSignal?

    // MARK: Agent notifications (2.47.0)

    /// Which agents the watcher follows now (`syncAgentNotifications`). The notifier's `isOn` reads it, so an
    /// agent switched off raises nothing even for an event already on its way.
    private var agentWants: AgentNotificationsWiring.Wants = (false, false, false)
    /// Follows Codex's and the Antigravity CLI's files and Claude Code's signal files. Creating it starts no
    /// stream and no timer: `update` does, and only for what is on.
    private lazy var agentWatcher = AgentActivityWatcher(
        homes: .live(), files: TurnDisk(), clock: Date.init, ticker: TimerTicker(),
        events: { [weak self] in self?.routeAgentEvent($0) })
    /// Applies the rules to each turn event and calls the notification, the glow and the Desk card.
    private lazy var agentNotifier = AgentNotifier(
        settings: { AgentNotificationSettings.load(standard: UserDefaults.standard, desk: UserDefaults.desk) },
        banner: { Notifier.shared.postAgent($0) },
        glow: { NotchGlowController.shared.fire(topFallback: true, color: $0) },
        card: { WatcherStore.shared.applyTurn($0) },
        front: .workspace, clock: Date.init,
        isOn: { [weak self] agent in
            switch agent {
            case .claude: self?.agentWants.claude ?? false
            case .codex: self?.agentWants.codex ?? false
            case .antigravity: self?.agentWants.antigravity ?? false
            }
        })

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // EsteFont Pro and EsteFont 26, from Contents/Resources/Fonts, for this process only: before any
        // view draws, so the Desk and the widget find it on a Mac that never had it installed.
        BundledFonts.register()
        // Installed font packs' faces, the same way: this process only, before any view draws.
        PackFonts.shared.sync()
        NSApp.setActivationPolicy(.accessory)
        followStreamerMode()
        // A quit Apple Event (a script, logging out) ends any sheet first, or AppKit answers it
        // "user canceled" while the Welcome sheet is up (AppQuit).
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleQuitEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kCoreEventClass), andEventID: AEEventID(kAEQuitApplication))
        // Tooltips (the theme gallery's descriptions, the widget's buttons) come up a little
        // sooner than AppKit's default of about a second. Registered, so a defaults write wins.
        UserDefaults.standard.register(defaults: ["NSInitialToolTipDelay": 600])
        appNapActivity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Refreshes Claude usage every five minutes for the widget and Desk")

        // A brand-new install starts with Desk on and the widget hidden while Desk is on, once it
        // has signed in. Decided once, before the panel shows and before DeskMigration marks the suite.
        let firstRun = DeskFirstRun.run()
        // Before DeskMigration marks the suite: an earlier version's Desk with no font picked keeps
        // the system font, one that drew in EsteFont 26 keeps it; a new install draws in EsteFont Pro.
        DeskFont.keepExistingDefault()
        // The welcome tour (item 61), decided once, before What's New records its version: pending
        // only on a fresh install with no key, accounts or What's New; it shows after the first
        // successful fetch. Reads whether a key exists and how many accounts, never a key.
        let tour = WelcomeTour.atLaunch(
            fresh: firstRun == .fresh, hasKey: KeychainStore.exists(account: KeychainAccount.sessionKey),
            accounts: KeychainStore.accounts.labels.count, lastSeen: WhatsNew.lastSeen())
        // Set up Sanduhr's migration, once, before anything can fetch or place the widget: an account
        // keeps usage on, Just the Desk alone leaves it off (SetupMigration).
        Self.runSetupMigration()
        lastUsageOn = viewModel.usageOn
        // Agent notifications' upgrade rule, once: the idle reminder follows an old "glow when waiting".
        AgentNotificationSettings.migrateOnce(standard: UserDefaults.standard, desk: UserDefaults.desk)

        // Build widget panel.
        let hosting = NSHostingController(rootView: RootView(vm: viewModel, sources: widgetSources, codex: codexUsage))
        hosting.view.wantsLayer = true
        hosting.view.layer?.cornerRadius = 14
        hosting.view.layer?.masksToBounds = true

        let panel = FloatingPanel(hosting: hosting)
        self.panel = panel
        // Self-delegate so `windowWillResize` can clamp the height to
        // content — user horizontal drag works, vertical drag snaps back
        // so the window never gains empty space.
        panel.delegate = panel
        placeInTopRightCorner(panel)
        // When the widget shows (Settings, General, Surfaces) decides at launch; with "Always
        // shown", hidden stays hidden across launches: Sanduhr keeps fetching, alerting and
        // writing snapshot.json, so a desktop clock or statusline can show the numbers while
        // the widget itself stays out of the way. Until a saved session key has fetched once
        // (SignInGate; a brand-new install, no key, or a key that never worked) the widget
        // shows for sign-in and the choice takes over after the first successful fetch.
        awaitingSignIn = SignInGate.awaitingSignIn(
            fresh: firstRun == .fresh,
            hasSessionKey: KeychainStore.exists(account: KeychainAccount.sessionKey),
            account: KeychainStore.accounts.active, in: UserDefaults.standard)
        let wasShowing = !UserDefaults.standard.bool(forKey: Self.panelHiddenKey)
        let show = WidgetVisibilityRule.resolve(
            showing: wasShowing, setting: .saved(), deskOn: DeskController.shared.enabled,
            hasSessionKey: !awaitingSignIn, event: .launch,
            usageOn: viewModel.usageOn)
        // Before any setup the Set up Sanduhr window is what shows: the widget waits behind it, and
        // Continue brings it back as the choices say (SetupLaunch).
        let setupPending = SetupLaunch.opensSetup(SetupStore.load())
        let held = setupPending && SetupLaunch.widgetStartsHidden(SetupStore.load(), deskEnabled: DeskController.shared.enabled)
        if held { awaitingSignIn = false }
        let showNow = show && !held
        if show != wasShowing && !held { UserDefaults.standard.set(!show, forKey: Self.panelHiddenKey) }
        if showNow {
            panel.makeKeyAndOrderFront(nil)
        }
        fitPanelToContent()

        // Build menu bar status item.
        setupStatusItem()

        // The lock screen line (#137): keeps lock-line.txt current while its switch is on.
        LockLineController.shared.start(viewModel: viewModel)

        // Codex polls while its source is on; a setup change or demo mode flipping re-decides. What a
        // reading leaves behind (history, snapshot, alerts) is the recorder's; a Mac with only Claude on
        // never starts the service, so neither callback ever runs there.
        codexRecorder.onSparklines = { [weak self] in self?.codexUsage.setSparklines($0) }
        codexUsage.onUpdate = { [weak self] in
            self?.codexRecorder.record($0)
            self?.syncDeskSources()
            self?.fitPanelToContent()
            self?.renderStatusItem()   // the menu bar follows Primary, so a Codex reading can change it
            self?.triggerCodexIngest()
        }
        codexUsage.onStop = { [weak self] in
            let on = AgentSourceSettings.load().isOn(.codex, setup: SetupStore.load())
            self?.codexRecorder.stopped(codexOn: on)
            self?.syncDeskSources()
            self?.fitPanelToContent()
            self?.renderStatusItem()
        }
        // A section's chevron changes the widget's height.
        widgetSources.onChange = { [weak self] in self?.fitPanelToContent() }
        syncCodexSource()
        NotificationCenter.default.addObserver(forName: .sanduhrSetupDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncCodexSource()
                self?.fitPanelToContent()
                self?.renderStatusItem()
            }
        }
        // Claude Code's hook was installed, updated or removed: its notifications follow the updated hook.
        NotificationCenter.default.addObserver(forName: .sanduhrHooksDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.syncAgentNotifications() }
        }
        // Settings, Usage, Sources: a color, Primary or Antigravity's switch changed.
        NotificationCenter.default.addObserver(forName: .sanduhrSourcesDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncCodexSource()
                self?.viewModel.vault.trigger()   // Antigravity switched on: its record catches up now
                self?.fitPanelToContent()
                self?.renderStatusItem()
            }
        }

        // Wire up status-item updates.
        viewModel.onUsageUpdate = { [weak self] in
            self?.syncCodexSource()
            self?.renderStatusItem()
            self?.fitPanelToContent()
            // Desk takes the numbers straight from the view model, so its meters move with
            // every refresh even while the widget is hidden (or Desk is off, ready for when it starts).
            guard let vm = self?.viewModel else { return }
            // Demo mode's samples are no sign-in: nothing is recorded and nothing waits on them.
            if !vm.demo { self?.afterUsageUpdate(vm) }
            // During a switch the Desk lays out the old account's meters unseen (veiled), as the
            // widget's cards do, and fades in the new ones with the view model's animation. The
            // line keeps the old account's name until those numbers have faded out.
            DeskController.shared.model.update(DeskUsage(
                usage: vm.shownUsage, fetchedAt: vm.lastUpdated, signInNeeded: vm.status.needsSignIn,
                firstSignIn: vm.status == .notSignedIn,
                account: vm.shownAccountLabel, veiled: vm.switchVeil, switchNote: vm.switchNote,
                keyPresent: vm.canFetch, usageOff: vm.status == .usageOff))
        }

        // When the user toggles compact mode, resize the panel to fit the
        // (now much smaller) content instead of leaving an empty window.
        NotificationCenter.default.addObserver(
            self, selector: #selector(applyCompactState),
            name: .sanduhrCompactDidChange, object: nil)

        viewModel.bootstrap()
        applyMenuBarRotation()
        renderStatusItem()

        // Desk: the desktop layer and the notch, when switched on (Settings, General, Surfaces).
        DeskMigration.run()
        // Item 53's Now Playing switch becomes a place in the Desk layout, once (item 53b).
        NowPlayingPlacement.upgrade(UserDefaults.desk)
        // Settings v2's moves (item 72, slice 2): the Claude meters switch into the layout, the
        // shortcuts split in two, Camera and mic's one placement. Idempotent; after the upgrade
        // above, which still reads the retired Claude meters switch.
        SettingsMigrations.run(UserDefaults.desk)
        DeskController.shared.apply()
        // Drawers: closes a run a crash left open and starts the watcher. Does nothing while Drawers is off.
        DrawerService.shared.launch()
        DrawerPanelController.shared.refresh()
        // The camera light watches the cameras while its switch is on, with or without Desk.
        CameraLightController.shared.apply()
        // The notch glow checks for meetings a minute out while its meetings switch is on.
        NotchGlowController.shared.apply()
        // Claude's suggested Desk messages (item 54): watches for propose_desk_messages' requests.
        DeskMessageHandoff.shared.startForApp()
        // Claude's suggested themes (item 55): propose_theme's requests, on the same folder watch.
        ThemeProposalHandoff.shared.startForApp(vm: viewModel)
        // Claude-made widgets (2.36.0): propose_widget's requests, on the same folder watch. Held in memory,
        // previewed on the Desk on request, installed only on the user's Apply.
        WidgetProposalHandoff.shared.startForApp()
        // Claude's sprite motion (2.39.0): propose_sprite_motion's requests, same watch. Previewed on the Desk on
        // request, written to the sprite only on the user's Apply.
        SpriteMotionHandoff.shared.startForApp()
        // Claude's Desk designs (2.37.0): propose_desk's requests, on the same folder watch. Held in memory,
        // previewed on the Desk on request, written to the Desk settings only on the user's Apply.
        DeskDesignProposalHandoff.shared.startForApp()
        // The Desk for Claude (2.37.0): desk-state.json follows the Desk settings, for get_desk.
        DeskStateExporter.shared.startForApp()
        // Watchers (item 66): the MCP server's watch_* requests and the Stop hook's background
        // work, on the same folder watch; watchers.json follows the two switches.
        WatcherStore.shared.startForApp()
        // The launcher's coding guard re-reads its clock on wake (it subscribes to turn events and watchers, nothing else).
        LauncherGuardMonitor.shared.observeWake()
        // CI watchers (2.38.0): cards for local runner jobs from Docker's socket, while their switch
        // is on and the Desk shows. Off by default.
        RunnerWatchController.shared.startForApp()
        // Per-song looks (item 65c): propose_now_playing_looks' requests, on the same folder watch.
        NowPlayingLookStore.shared.start()
        // Claude's proposed mods (item 75, slice G): propose_mod's requests, on the same folder
        // watch; mods-agents.json follows Let agents propose mods.
        ModProposalStore.shared.start()
        // The meters mod's band (items 65f, 66): band.json, the looks and the watchers it draws.
        BandFileWriter.shared.startForApp()
        // Claude Code's hooks (items 51, 66): their Darwin notifications go where the
        // sanduhr://claude-code link goes.
        // A post whose signal files the watcher found takes the new path; a bare one is an older hook's, and
        // only its waiting and done posts glow, as in 2.46 (AgentNotificationsWiring.handlePost).
        claudeCodeSignal = ClaudeCodeSignal { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.routeClaudeCodePost(event)
            }
        }
        // Claude Code integrations (item 49): where they are installed, this version's scripts
        // replace the last one's (a new stamped folder, the link swapped). No install, no write.
        Task.detached(priority: .utility) { IntegrationScripts.standard.refreshIfInstalled() }
        showWhatsNewIfUpdated(fresh: firstRun == .fresh, tourPending: tour == .pending)
        openSetupIfPending()
    }

    /// What a refresh's answer means for sign-in: the launch gate, the tour and the
    /// widget waiting for numbers. Skipped under demo mode, whose samples are no sign-in.
    private func afterUsageUpdate(_ vm: UsageViewModel) {
        let fetched = vm.usage != nil && (vm.status == .idle || vm.status == .noTiers)
        // Remembered for the next launch: has the active account's key fetched (SignInGate)?
        SignInGate.record(fetched: fetched, needsSignIn: vm.status.needsSignIn,
                          account: KeychainStore.accounts.active, in: UserDefaults.standard)
        // A fresh install's welcome tour, once the first fetch has the user's own numbers.
        offerTourIfPending(fetched: fetched)
        // The widget showed for sign-in; once the numbers arrive the choice takes over.
        if awaitingSignIn, fetched {
            awaitingSignIn = false
            applyWidgetVisibility(.signedIn)
        }
        // Usage went off or on (Set up Sanduhr): off puts the widget away; on brings it up until the
        // first fetch answers, as a launch does, then the choice takes over.
        if vm.usageOn != lastUsageOn {
            lastUsageOn = vm.usageOn
            if vm.usageOn { awaitingSignIn = true }
            applyWidgetVisibility(.usageChanged)
        }
        // Signed out (Settings, Credentials): the widget shows for sign-in again, as at a
        // launch without a key, until the next successful fetch.
        if vm.status == .signedOut, !awaitingSignIn {
            awaitingSignIn = true
            applyWidgetVisibility(.signedOut)
        }
    }

    /// The Vault's Codex root catches up from the Codex poll at most every five minutes, so a Mac
    /// with Claude off (no Claude refresh to trigger it) still records Codex's burn.
    private var lastCodexIngest: Date?

    private func triggerCodexIngest(now: Date = Date()) {
        if let last = lastCodexIngest, now.timeIntervalSince(last) < 300 { return }
        lastCodexIngest = now
        viewModel.vault.trigger()
    }

    /// Starts or stops the Codex reader from the stored setup and demo mode. Idempotent.
    private func syncCodexSource() {
        widgetSources.reload()
        codexUsage.update(on: CodexUsageService.wants(
            setup: SetupStore.load(), sources: AgentSourceSettings.load(), demo: viewModel.demo))
        syncDeskSources()
        syncAgentNotifications()
    }

    /// One agent turn event to the notifier, remembering the decision for the smoke's state.yaml (`agent_notifications`).
    private func routeAgentEvent(_ raised: AgentTurnEvent) {
        let e = raised.masked(StreamerMode.shared.mask) // streamer: masked — the one place a turn's project becomes a banner and a card
        let decision = agentNotifier.handle(e)
        LauncherGuardMonitor.shared.agentEvent(raised) // subscribe only: the launcher's coding guard
        agentEventCount += 1
        lastAgentDecision = .of(e, decision)
    }

    private var agentEventCount = 0
    private var lastAgentDecision: AgentNotificationsDebug.Last?

    /// A Darwin post from Claude Code's hook: the signal files the watcher finds take the new path, a bare post is an
    /// older hook's and glows as in 2.46. The smoke's `notify kind=post` runs this too, without posting a name.
    private func routeClaudeCodePost(_ event: ClaudeCodeEvent) {
        AgentNotificationsWiring.handlePost(
            event, posted: { self.agentWatcher.claudeCodePosted() },
            legacyGlow: { NotchGlowController.shared.claudeCode($0) })
    }

    /// The smoke hook's `notify`: a made-up turn through the notifier, or a post through the Darwin routing.
    func notifyForSmoke(_ step: DebugNotify) {
        switch step {
        case .turn: if let e = step.event(at: Date()) { routeAgentEvent(e) }
        case .post(let event): routeClaudeCodePost(event)
        }
    }

    /// state.yaml's `agent_notifications`.
    func agentNotificationsDebug() -> AgentNotificationsDebug {
        let settings = AgentNotificationSettings.load(standard: UserDefaults.standard, desk: UserDefaults.desk)
        return .of(settings: settings, events: agentEventCount, last: lastAgentDecision)
    }

    /// state.yaml's `agent_watch`: what the watcher follows, by label.
    func agentWatchDebug() -> [AgentWatchDebug] {
        AgentWatchDebug.rows(followed: agentWatcher.followedFolders, claudeSignals: agentWants.claude)
    }

    /// Settings, Notifications' Try it: a made-up sample through one real surface (never a real Darwin name, never a
    /// file read).
    func tryAgentNotification(_ surface: AgentNotifier.TrySurface) {
        agentNotifier.tryIt(surface)
    }

    /// Starts and stops what follows the agents from the stored setup, the Sources switches, demo mode and the
    /// hook's state. Idempotent, and called on every one of those changes (and each usage refresh), so a home
    /// that appears later is noticed. A Mac with the hook not updated and Codex and Antigravity off follows
    /// nothing: no stream, no timer, and not even a read of the hook's folders beyond the settings files.
    private func syncAgentNotifications() {
        let setup = SetupStore.load()
        let sources = AgentSourceSettings.load()
        let demo = viewModel.demo
        let hooked = !demo && agentHookInstalled()
        let was = agentWants
        let now = AgentNotificationsWiring.wants(setup: setup, sources: sources, demo: demo, hookInstalled: hooked)
        agentWants = now
        agentWatcher.update(codexOn: now.codex, antigravityOn: now.antigravity, claudeOn: now.claude)
        // An agent switched off takes its turn cards and its notifier memory with it (no event says so).
        for (agent, before, after) in [(AgentSource.claude, was.claude, now.claude),
                                       (.codex, was.codex, now.codex),
                                       (.antigravity, was.antigravity, now.antigravity)] where before && !after {
            WatcherStore.shared.clear(agent: agent)
            agentNotifier.forget(agent)
        }
    }

    /// Whether the 2.47 hook is current in at least one folder Sanduhr knows (found, linked to an account,
    /// installed into, or added by hand). Reads only the settings files.
    private func agentHookInstalled() -> Bool {
        let installer = IntegrationInstaller.standard
        var paths = ClaudeCodeFolders.discover(home: NSHomeDirectory(),
                                               environment: ProcessInfo.processInfo.environment).map(\.path)
        let linked = viewModel.realAccountLabels.compactMap { viewModel.dataChoices(for: $0).folder }
        for p in linked + installer.installedFolders() + SeatPreferences.added(in: KeychainStore.accounts.defaults) {
            let n = AccountData.normalized(p)
            if !paths.contains(n) { paths.append(n) }
        }
        return AgentNotificationsWiring.hookInstalled(folders: paths) { installer.status(.hooks, folder: $0) }
    }

    /// Tells the Desk which sources are on and what Codex read, so its Claude pieces can show Codex or both.
    /// A Mac with only Claude on hands it `claudeOnly`, which changes nothing the pieces draw.
    private func syncDeskSources() {
        let reading = CodexWidgetReading(usage: codexUsage.codexUsage, asOf: codexUsage.asOf,
                                         freshTiers: codexUsage.freshTiers, emptyState: codexUsage.emptyState)
        DeskController.shared.model.updateSources(DeskSourceInput.make(
            setup: SetupStore.load(), sources: AgentSourceSettings.load(), codex: reading,
            demo: viewModel.demo, now: Date()))
    }

    private var streamerSink: AnyCancellable?

    /// The Desk's Claude line, meetings, watchers and weather follow streamer mode: the switch, a shuffle, a rename or a
    /// shown change hands it the mask again, so the names flip at once. The hop lets the change land first.
    private func followStreamerMode() {
        DeskController.shared.model.streamerMask = StreamerMode.shared.mask
        streamerSink = StreamerMode.shared.objectWillChange.sink { _ in
            DispatchQueue.main.async {
                DeskController.shared.model.streamerMask = StreamerMode.shared.mask
                // band.json names watchers: rewrite it so a switch never leaves the other mode's titles in it.
                BandFileWriter.shared.refresh()
            }
        }
    }

    /// Claude usage as the last update saw it, to tell a switch from an ordinary refresh.
    private var lastUsageOn = true

    /// Runs Set up Sanduhr's migration once and applies what it decided. The Desk switch and the
    /// sign-in reminder are the only things it touches; usage itself is read from the stored setup.
    private static func runSetupMigration() {
        let desk = UserDefaults.desk
        let deskEnabled = DeskController.shared.enabled
        guard let result = SetupMigration.runOnce(
            hasAccount: KeychainStore.exists(account: KeychainAccount.sessionKey),
            justTheDesk: JustTheDesk.isOn(),
            silencedReminder: UserDefaults.standard.object(forKey: JustTheDesk.silencedKey) as? Bool == true,
            deskEnabled: deskEnabled) else { return }
        if result.deskOn != deskEnabled { desk.set(result.deskOn, forKey: DeskController.enabledKey) }
        if result.reminderOn { SignInReminder.set(true, in: desk) }
    }

    /// The welcome tour has been offered in this launch.
    private var tourOffered = false

    /// The welcome tour (item 61), a moment after a successful fetch while it is pending, once a
    /// launch. A launch that ends before Finish or Skip leaves it pending for the next one.
    private func offerTourIfPending(fetched: Bool) {
        guard WelcomeTour.showsAfterFetch(state: WelcomeTour.state(), fetched: fetched,
                                          offeredThisLaunch: tourOffered) else { return }
        tourOffered = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated { WelcomeTourWindowController.shared.show() }
        }
    }

    /// What's New after an update (item 57): the cards of the releases since the last one seen,
    /// once, a moment after the widget and Desk are up. A fresh install's first launch only
    /// records the version; while onboarding is up (no session key) the cards wait for a later
    /// launch. The version is recorded as the window opens, so it shows once even if Sanduhr quits.
    /// Never in a launch with the welcome tour pending: the tour covers it.
    private func showWhatsNewIfUpdated(fresh: Bool, tourPending: Bool) {
        let current = AppInfo.current.version
        let lastSeen = WhatsNew.lastSeen()
        let decision = WhatsNew.atLaunch(
            lastSeen: lastSeen, current: current, fresh: fresh,
            onboarding: Self.welcomePending(),
            hidden: WhatsNew.hidden(),
            tour: tourPending)
        if decision.record { WhatsNew.record(current) }
        if fresh { WhatsNew.recordInstalled(current) }
        guard !decision.show.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            MainActor.assumeIsolated { WhatsNewWindowController.shared.show(decision.show, lastSeen: lastSeen) }
        }
    }

    /// estedesk:// and sanduhr:// links (the join shortcut joins the next meeting, …/settings opens
    /// Sanduhr Settings). sanduhr://debug/… goes to the smoke tools' hooks, which ignore it
    /// unless they are switched on (DebugGate). sanduhr://claude-code?event=… is what Claude
    /// Code's hooks opened before they posted ClaudeCodeSignal (item 51); it stays for those and
    /// for manual tests, and is public: it carries only an event, and anything else on that host
    /// is dropped.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if url.isFileURL, url.pathExtension.lowercased() == ModPack.fileExtension {
                // A .sanduhrpack (item 76, slice B): New Mod opens it for review.
                PackInbox.shared.urls.append(url)
                SettingsWindowController.shared.show(.mods)
            } else if DebugLink.isDebug(url) {
                DebugHooks.handle(url, app: self)
            } else if ClaudeCodeLink.isClaudeCode(url) {
                if let event = ClaudeCodeLink.event(url) { NotchGlowController.shared.claudeCode(event) }
            } else if ["estedesk", "sanduhr"].contains(url.scheme ?? "") {
                DeskController.shared.handle(url)
            }
        }
    }

    /// The widget is on screen.
    var widgetVisible: Bool { panel?.isVisible ?? false }

    /// True from a launch whose session key has not fetched yet (SignInGate: none saved, never
    /// worked, or a brand-new install's first launch), or from a sign-out, until the first
    /// successful fetch.
    private var awaitingSignIn = false

    /// Desk was switched on or off (DeskController.apply, from the Settings switch or a debug
    /// hook): the When the widget shows choice takes over again.
    func deskDidChange() { applyWidgetVisibility(.deskChanged) }

    /// The When the widget shows picker changed (Settings, General, Surfaces).
    func widgetVisibilityDidChange() { applyWidgetVisibility(.choiceChanged) }

    /// The welcome has not been dealt with: the Set up Sanduhr window is due (no setup yet), or usage
    /// is ticked with no key and the sign-in sheet is due. What's New waits for it.
    static func welcomePending(notNow: Bool = false) -> Bool {
        let setup = SetupStore.load()
        return SetupLaunch.opensSetup(setup)
            || SetupLaunch.showsSignIn(setup, hasSessionKey: KeychainStore.exists(account: KeychainAccount.sessionKey), notNow: notNow)
    }

    /// Opens Set up Sanduhr a moment after launch while no setup exists (a new install, or an upgrade
    /// with no account that never chose Just the Desk). Closing it saves nothing, so it asks again at
    /// the next launch.
    private func openSetupIfPending() {
        guard SetupLaunch.opensSetup(SetupStore.load()) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated { SetupWindowController.shared.show() }
        }
    }

    /// Set up Sanduhr's Continue saved: the widget follows the new choices, the menu bar item redraws,
    /// and a pending welcome tour opens for what was turned on (with usage ticked it waits for the
    /// first fetch, as before; without it no fetch is coming, so it opens now, Desk-only).
    func afterSetup(_ result: SetupResult) {
        let hasKey = KeychainStore.exists(account: KeychainAccount.sessionKey)
        if result.now.claudeUsage {
            // On from a first run with no key: the widget comes up for sign-in, as a launch does.
            awaitingSignIn = !SignInGate.fetched(KeychainStore.accounts.active, in: UserDefaults.standard) || !hasKey
        }
        lastUsageOn = viewModel.usageOn
        syncCodexSource()
        applyWidgetVisibility(.usageChanged)
        DeskController.shared.model.refreshClaude()
        renderStatusItem()
        // Usage ticked and no key: the sign-in sheet opens now, not at the next launch.
        if SetupLaunch.showsSignIn(result.now.toSettings(before: SetupStore.load()), hasSessionKey: hasKey, notNow: false) {
            NotificationCenter.default.post(name: .sanduhrSetupSignInDue, object: nil)
        }
        guard !result.now.claudeUsage,
              WelcomeTour.showsAfterSetup(state: WelcomeTour.state(), offeredThisLaunch: tourOffered) else { return }
        tourOffered = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated { WelcomeTourWindowController.shared.show() }
        }
    }

    /// The smoke hook's `just-the-desk`: Set up Sanduhr with usage ticked off (on) or back on (off),
    /// the other two ticks as they are, applied the way Continue applies them.
    func setUsageForSmoke(_ on: Bool) {
        applySetupForSmoke(desktop: on ? nil : true, usage: on)
    }

    /// The smoke hook's `setup`: the desktop, usage and Codex ticks it names, applied the way Continue
    /// applies them. Drawers stay as they are, so a hook never moves a file.
    func applySetupForSmoke(desktop: Bool?, usage: Bool?, codex: Bool? = nil) {
        let host = AppSetupHost(usage: viewModel, confirm: { _ in true })
        let service = SetupService(storage: .defaults(setup: UserDefaults.standard, desk: UserDefaults.desk), host: host)
        var choices = service.current()
        if let desktop { choices.desktop = desktop }
        if let usage { choices.claudeUsage = usage }
        if let codex {
            // No stored setup reads as Claude on, so a first Codex tick must not turn it off (as the Sources switch).
            if SetupStore.load() == nil, usage == nil { choices.claudeUsage = true }
            choices.codexUsage = codex
        }
        afterSetup(service.apply(choices))
    }

    /// The smoke hook's `sources`: each word through `SourcesSettingsModel`, built and wired as the Sources group
    /// builds it, so a change lands as a click would. The first refusal is the error; nil when all applied.
    func applySourcesForSmoke(_ steps: [DebugAction.SourcesStep]) -> String? {
        let host = AppSetupHost(usage: viewModel, confirm: { _ in false })
        let service = SetupService(storage: .defaults(setup: UserDefaults.standard, desk: UserDefaults.desk), host: host)
        let model = SourcesSettingsModel(
            service: service, hasVaultRoot: { VaultService.standard.reader.agentRoots().contains($0) })
        model.onApplied = { [weak self] in self?.afterSetup($0) }
        model.onChanged = { NotificationCenter.default.post(name: .sanduhrSourcesDidChange, object: nil) }
        model.onConsentChanged = { [weak viewModel] in viewModel?.reloadAccounts() }
        return DebugSources.apply(steps, to: model)
    }

    /// What the menu bar shows now (text and tooltip): the status item renders this, and the smoke state reads it.
    func menuBarDisplay() -> MenuBarDisplay {
        let setup = SetupStore.load()
        let sources = AgentSourceSettings.load()
        return MenuBarText.display(
            primary: sources.primary(setup: setup),
            claude: viewModel.usage, claudeOn: viewModel.usageOn,
            codex: codexUsage.codexUsage, codexOn: sources.isOn(.codex, setup: setup),
            codexFresh: codexUsage.freshTiers, mode: .saved(), step: menuBarStep)
    }

    /// The widget's source layout as the root view builds it now (WidgetSourcesInput.live).
    func widgetSourceLayout() -> WidgetSourceLayout {
        widgetSources.reload()
        return WidgetSources.build(.live(vm: viewModel, sources: widgetSources, codex: codexUsage, now: Date()))
    }

    /// Shows or hides the widget as WidgetVisibilityRule says for `event`; leaves it alone when
    /// the rule does ("Always shown"), so a manual show or hide lasts until the next event.
    private func applyWidgetVisibility(_ event: WidgetVisibilityEvent) {
        guard let show = WidgetVisibilityRule.shouldShow(
            setting: .saved(), deskOn: DeskController.shared.enabled,
            hasSessionKey: !awaitingSignIn, event: event,
            usageOn: viewModel.usageOn) else { return }
        if !show { hidePanel(); return }
        guard let panel, !panel.isVisible else { return }
        // Comes back without taking focus from whatever flipped Desk (the Settings window).
        UserDefaults.standard.set(false, forKey: Self.panelHiddenKey)
        panel.orderFrontRegardless()
    }

    /// Shrink or grow the panel so its height equals the SwiftUI
    /// content's fitting size. Called after the model signals a change
    /// (`onUsageUpdate`), when the user toggles compact, and at startup.
    @objc func applyCompactState() { fitPanelToContent() }

    /// Single source of truth for panel height: whatever SwiftUI's
    /// `.fixedSize(vertical: true)` reports as the hosting-view's
    /// fittingSize. Keeps the top edge pinned so the widget doesn't appear
    /// to jump when its height changes.
    func fitPanelToContent() {
        guard let panel else { return }
        DispatchQueue.main.async {
            guard let content = panel.contentView else { return }
            let fit = content.fittingSize.height
            guard fit > 0 else { return }
            // Allow the window to match content exactly; user horizontal
            // drags are preserved (width stays whatever it is).
            panel.minSize = NSSize(width: 340, height: fit)
            if abs(panel.frame.height - fit) < 0.5 { return }
            var frame = panel.frame
            let delta = frame.size.height - fit
            frame.origin.y += delta          // pin the top edge
            frame.size.height = fit
            panel.setFrame(frame, display: true, animate: true)
        }
    }

    /// Now playing's adapter runs as a child process (item 53): it goes when Sanduhr quits.
    func applicationWillTerminate(_ notification: Notification) {
        NowPlayingController.shared.shutdown()
        // A codename drawn in the last half second is still waiting on its debounce: save it now.
        // Nothing is written after Reset (flush honors ResetGate).
        StreamerMode.shared.flush()
        guard !Self.resetting else {
            Self.resetSweep?()
            return
        }
        // Watchers go with Sanduhr: the band shows none from now on.
        BandFileWriter.shared.refresh(quitting: true)
    }

    // LSUIElement apps never get this called, but set it false anyway.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: Status item
    // The hourglass and the percent beside it; MenuBarItemLook styles the text, for the status
    // item and Settings, General's preview alike (item 68).

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.statusItem = item

        if let button = item.button {
            button.image = NSImage(systemSymbolName: "hourglass",
                                   accessibilityDescription: "Sanduhr")
            button.image?.isTemplate = true        // tints to menu bar colour
            button.imagePosition = .imageLeft
            button.title = ""
            // Respond to both mouse buttons so we can distinguish L (toggle)
            // from R (menu). An attached `menu` would intercept every click.
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        item.isVisible = !MenuBarItem.isHidden()
    }

    /// Settings, General, Menu bar's hourglass switch changed.
    func menuBarItemVisibilityDidChange() {
        statusItem?.isVisible = !MenuBarItem.isHidden()
    }

    /// Settings, General, Menu bar changed: start or stop Rotate's timer and redraw at once.
    func menuBarModeDidChange() {
        applyMenuBarRotation()
        renderStatusItem()
    }

    /// Rotate's timer runs only while Rotate is chosen. Added in the common modes so the text
    /// keeps turning while a menu is open; only the shown text changes, nothing is fetched.
    private func applyMenuBarRotation() {
        let rotating = MenuBarMode.saved() == .rotate
        if rotating, menuBarRotateTimer == nil {
            let timer = Timer(timeInterval: MenuBarMode.rotateInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.menuBarStep &+= 1
                    self.renderStatusItem()
                }
            }
            timer.tolerance = 1
            RunLoop.main.add(timer, forMode: .common)
            menuBarRotateTimer = timer
        } else if !rotating, let timer = menuBarRotateTimer {
            timer.invalidate()
            menuBarRotateTimer = nil
            menuBarStep = 0
        }
    }

    /// Re-renders the status item title from the current usage and the Menu bar choice
    /// (MenuBarText: the session, the weekly limit, the higher of the two, or both in turn).
    func renderStatusItem() {
        guard let button = statusItem?.button else { return }
        let display = menuBarDisplay()
        // Only with another source further out, or a stale Codex primary; a Claude-only Mac has none.
        button.toolTip = display.tooltip

        if let reading = display.reading {
            let look = MenuBarItemLook(reading)
            button.attributedTitle = NSAttributedString(
                string: look.title,
                attributes: [.foregroundColor: look.color, .font: MenuBarItemLook.font])
        } else {
            // No data yet — just the icon.
            button.attributedTitle = NSAttributedString(string: "")
        }
    }

    // MARK: Actions

    /// Every Quit in Sanduhr: menus, ⌘Q and Settings' buttons (AppQuit).
    @objc func quitSanduhr(_ sender: Any?) {
        AppQuit.now()
    }

    @objc private func handleQuitEvent(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
        AppQuit.now()
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        // Reset Sanduhr… ran: the only thing left to do is quit.
        if Self.resetting {
            let menu = NSMenu()
            menu.addItem(withTitle: "Quit Sanduhr", action: #selector(AppDelegate.quitSanduhr(_:)), keyEquivalent: "q")
            statusItem?.menu = menu
            sender.performClick(nil)
            statusItem?.menu = nil
            return
        }
        let event = NSApp.currentEvent
        let rightClick = event?.type == .rightMouseUp
            || (event?.modifierFlags.contains(.control) ?? false)

        if rightClick {
            showStatusMenu(from: sender)
        } else if SetupLaunch.menuBarClickOpensSetup(setupPending: SetupLaunch.opensSetup(SetupStore.load()),
                                                     hasAccount: KeychainStore.exists(account: KeychainAccount.sessionKey)) {
            SetupWindowController.shared.show()
        } else {
            togglePanel()
        }
    }

    private func showStatusMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        addMenuItems(to: menu)

        // Briefly attach, pop, detach — so default L-click behavior stays
        // as "toggle panel" rather than "always show menu".
        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    /// The shared menu (SanduhrMenu) as AppKit items, for the menu bar item's menu and Desk's
    /// clock menu. The widget's own two-finger menu (RootView) renders the same groups.
    /// `accounts` false leaves the Accounts submenu out, for a limit menu that already has it.
    /// Menu Bar Shows follows it in every menu (SanduhrMenu.submenus, Settings v2's slice 1).
    /// `showHide` false leaves Show or Hide Widget out, for a Desk limit menu that has it on top;
    /// the submenus then open the shared items.
    /// `allSettings` names Settings… "All Settings…", for a menu with a page's own Settings item.
    func addMenuItems(to menu: NSMenu, accounts withAccounts: Bool = true,
                      showHide: Bool = true, allSettings: Bool = false) {
        let accounts = withAccounts ? currentAccountsMenu() : nil
        var groups = currentMenu(widgetVisible: panel?.isVisible ?? false, allSettings: allSettings)
        // A Desk limit menu has Show or Hide Widget at its top already.
        if !showHide {
            groups = SanduhrMenu.without(.showHide, in: groups)
            addSubmenus(to: menu, accounts: accounts)
            menu.addItem(.separator())
        }
        for (i, group) in groups.enumerated() {
            if i > 0 { menu.addItem(.separator()) }
            if let header = group.header { menu.addItem(.sectionHeader(title: header)) }
            for entry in group.entries {
                let m = NSMenuItem(title: entry.title, action: #selector(menuItemChosen(_:)),
                                   keyEquivalent: entry.key)
                m.target = self
                m.tag = entry.command.rawValue
                m.state = entry.checked ? .on : .off
                // An item that is off has no action, so the menu's auto-enabling leaves it off;
                // its reason shows under it and as its tooltip.
                if !entry.enabled { m.action = nil }
                if let note = entry.note {
                    m.toolTip = note
                    if #available(macOS 14.4, *) { m.subtitle = note }
                }
                menu.addItem(m)
            }
            // The submenus sit after Show/Hide.
            if i == 0, showHide {
                menu.addItem(.separator())
                addSubmenus(to: menu, accounts: accounts)
            }
        }
    }

    /// SanduhrMenu.submenus as AppKit items: Accounts (with two or more), then Menu Bar Shows.
    private func addSubmenus(to menu: NSMenu, accounts: AccountsMenu?) {
        for title in SanduhrMenu.submenus(accounts: accounts) {
            if title == AccountsMenu.title, let accounts { menu.addItem(accountsMenuItem(accounts)) }
            if title == MenuBarModeMenu.title {
                menu.addItem(menuBarModesMenuItem(SanduhrMenu.menuBarModes(current: .saved())))
            }
        }
    }

    /// "Menu Bar Shows ▸": the four Menu bar choices, the current one checked.
    private func menuBarModesMenuItem(_ modes: MenuBarModeMenu) -> NSMenuItem {
        let sub = NSMenu(title: MenuBarModeMenu.title)
        for item in modes.items {
            let m = NSMenuItem(title: item.title, action: #selector(menuBarModeChosen(_:)), keyEquivalent: "")
            m.target = self
            m.representedObject = item.mode.rawValue
            m.state = item.checked ? .on : .off
            sub.addItem(m)
        }
        let top = NSMenuItem(title: MenuBarModeMenu.title, action: nil, keyEquivalent: "")
        top.submenu = sub
        return top
    }

    /// A Menu Bar Shows choice: saved where Settings, General, Menu bar reads it (the picker
    /// follows), and the menu bar redrawn at once.
    @objc private func menuBarModeChosen(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = MenuBarMode(rawValue: raw) else { return }
        MenuBarMode.save(mode)
        menuBarModeDidChange()
    }

    /// A Desk meter row's two-finger menu (LimitMenu): Show or Hide Widget, Accounts, Hide and the
    /// warnings item for `tier`, Alerts Settings…, then the shared menu under a separator, less its
    /// own Show or Hide Widget. `tier` nil, a click beside the rows, leaves the limit's own items out.
    func addLimitMenuItems(to menu: NSMenu, tier: Tier?) {
        // Demo mode's sample numbers never decide a hide: no Hide item while it is on (slice 4).
        let groups = LimitMenu.groups(tier: tier, accounts: currentAccountsMenu(), store: UserDefaults.desk,
                                      usage: viewModel.demo ? nil : viewModel.usage, now: Date(),
                                      widgetVisible: widgetVisible)
        for (i, group) in groups.enumerated() {
            if i > 0 { menu.addItem(.separator()) }
            for entry in group { menu.addItem(limitMenuItem(entry)) }
        }
        menu.addItem(.separator())
        addMenuItems(to: menu, accounts: false, showHide: false, allSettings: true)
    }

    private func limitMenuItem(_ entry: LimitMenuEntry) -> NSMenuItem {
        if case .accounts(let accounts) = entry { return accountsMenuItem(accounts) }
        if case .hiddenLimits(let tiers) = entry { return hiddenLimitsMenuItem(tiers) }
        let m = NSMenuItem(title: entry.title, action: #selector(limitItemChosen(_:)), keyEquivalent: "")
        m.target = self
        m.representedObject = LimitMenuBox(entry)
        return m
    }

    @objc private func limitItemChosen(_ sender: NSMenuItem) {
        if let box = sender.representedObject as? LimitMenuBox { performLimit(box.entry) }
    }

    /// "Hidden Limits ▸": each hidden limit; picking one shows it again.
    private func hiddenLimitsMenuItem(_ tiers: [Tier]) -> NSMenuItem {
        let sub = NSMenu(title: LimitMenu.hiddenLimits)
        for tier in tiers { sub.addItem(limitMenuItem(.show(tier))) }
        let top = NSMenuItem(title: LimitMenu.hiddenLimits, action: nil, keyEquivalent: "")
        top.submenu = sub
        return top
    }

    /// What a limit menu's items do, from Desk and the widget alike: Hide, a Hidden Limits item
    /// and the warnings item write the desk-suite keys Settings, Alerts, Each limit reads (both refresh
    /// on the change notice; Hide records the limit's current numbers), Alerts Settings… opens
    /// that page at Each limit.
    func performLimit(_ entry: LimitMenuEntry) {
        switch entry {
        case .widget(let visible):
            if visible { hidePanel() } else { DeskController.shared.showWidgetBesideMeters() }
        case .accounts, .hiddenLimits: break
        case .meterSettings: SettingsWindowController.shared.show(LimitMenu.meterSection, anchor: LimitMenu.meterAnchor)
        case .hide where viewModel.demo: break
        case .hide, .show, .warnings: LimitMenu.apply(entry, to: UserDefaults.desk, usage: viewModel.usage)
        }
    }

    /// "Accounts ▸": each account (the active one checked), then Manage Accounts….
    private func accountsMenuItem(_ accounts: AccountsMenu) -> NSMenuItem {
        let sub = NSMenu(title: AccountsMenu.title)
        for item in accounts.items {
            let m = NSMenuItem(title: item.title, action: #selector(accountChosen(_:)), keyEquivalent: "")
            m.target = self
            m.representedObject = item.label // streamer: key — the real label rides along so the click can switch; the title is the masked one
            m.state = item.checked ? .on : .off
            sub.addItem(m)
        }
        sub.addItem(.separator())
        let manage = NSMenuItem(title: AccountsMenu.manage, action: #selector(manageAccounts), keyEquivalent: "")
        manage.target = self
        sub.addItem(manage)
        let top = NSMenuItem(title: AccountsMenu.title, action: nil, keyEquivalent: "")
        top.submenu = sub
        return top
    }

    /// The shared menu with the tools' current checkmarks.
    func currentMenu(widgetVisible: Bool, allSettings: Bool = false) -> [MenuGroup] {
        SanduhrMenu.groups(widgetVisible: widgetVisible,
                           deepWork: viewModel.activeTool == .deepWork,
                           pacing: viewModel.pacingPinned,
                           snake: viewModel.activeTool == .snake,
                           cameraLight: CameraLightController.shared.manual,
                           deskOn: DeskController.shared.running,
                           streamer: StreamerMode.shared.isOn,
                           allSettings: allSettings)
    }

    /// The Accounts submenu as it stands, nil with fewer than two accounts.
    func currentAccountsMenu() -> AccountsMenu? {
        SanduhrMenu.accounts(viewModel.accountLabels, active: viewModel.activeAccount,
                             inUse: viewModel.accountsInUse, mask: StreamerMode.shared.mask)
    }

    @objc private func menuItemChosen(_ sender: NSMenuItem) {
        if let command = MenuCommand(rawValue: sender.tag) { perform(command) }
    }

    @objc private func accountChosen(_ sender: NSMenuItem) {
        if let label = sender.representedObject as? String { viewModel.switchAccount(to: label) }
    }

    /// Manage Accounts…: Settings, Accounts.
    @objc func manageAccounts() {
        SettingsWindowController.shared.show(.credentials)
    }

    /// What every menu's items do. Each tool works with the widget hidden: it shows the widget
    /// first. Chosen again while it shows on a visible widget, a tool turns off. Camera Light
    /// leaves the widget alone.
    func perform(_ command: MenuCommand) {
        // Reset Sanduhr… ran: every menu command but Quit does nothing.
        if Self.resetting && command != .quit { return }
        let visible = panel?.isVisible ?? false
        switch command {
        case .showHide: showOrHidePanel()
        case .deepWork: toggleTool(.deepWork, visible: visible)
        case .snake: toggleTool(.snake, visible: visible)
        case .cameraLight: CameraLightController.shared.toggleManual()
        case .usage: SettingsWindowController.shared.show(.usage)
        case .pacing:
            if viewModel.pacingPinned && visible {
                viewModel.pacingPinned = false
            } else {
                viewModel.pacingPinned = true
                showPanel()
            }
        case .refresh: refreshNow()
        case .settings: SettingsWindowController.shared.show()
        // After the menu has closed, so nothing is tracking when the bar's panel takes the key.
        case .arrangeDesk: DispatchQueue.main.async { DeskController.shared.arrangeDesk() }
        case .streamer: StreamerMode.shared.setOn(!StreamerMode.shared.isOn)
        // network: sparkle-update (the menu's Check for Updates…)
        case .checkForUpdates: updaterController.checkForUpdates(nil)
        case .setup: SetupWindowController.shared.show()
        case .whatsNew: WhatsNewWindowController.shared.show()
        case .tour: WelcomeTourWindowController.shared.show()
        case .quit: AppQuit.now()
        }
    }

    private func toggleTool(_ tool: UsageViewModel.WidgetTool, visible: Bool) {
        if viewModel.activeTool == tool && visible {
            viewModel.activeTool = nil
        } else {
            showPanel()
            viewModel.activeTool = tool
        }
    }

    @objc func togglePanel() {
        guard let panel else { return }
        // Status-item left-click UX:
        //   • Hidden  → show + bring to front.
        //   • Visible and active → hide.
        //   • Visible but behind other windows → bring to front (don't hide).
        //
        // NSApp.activate is required because the panel is a `.nonactivating`
        // NSPanel in an `.accessory` app — makeKeyAndOrderFront on its own
        // won't raise the window above other apps' windows if Sanduhr isn't
        // the frontmost process.
        if panel.isVisible && panel.isKeyWindow {
            panel.orderOut(nil)
            UserDefaults.standard.set(true, forKey: Self.panelHiddenKey)
        } else {
            UserDefaults.standard.set(false, forKey: Self.panelHiddenKey)
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            panel.orderFrontRegardless()
        }
    }

    /// Reset Sanduhr… (slice 5), before anything is removed: everything that runs on its own
    /// stops, in this order, and every window but Settings (where the sheet shows the results)
    /// goes. Returns the names of any service that didn't stop.
    @discardableResult
    func shutDownForReset() -> [String] {
        let steps = viewModel.resetShutdownSteps + [
            ResetShutdown.Step(name: "desk", stop: { DeskController.shared.stopForReset() },
                               isStopped: { DeskController.shared.isStoppedForReset }),
            ResetShutdown.Step(name: "handoff watch", stop: { HandoffWatch.shared.stop() },
                               isStopped: { HandoffWatch.shared.isStopped }),
            ResetShutdown.Step(name: "band", stop: { BandFileWriter.shared.stop() },
                               isStopped: { BandFileWriter.shared.isStopped }),
            ResetShutdown.Step(name: "updates", stop: { [weak self] in self?.updates.stopForReset() },
                               isStopped: { [weak self] in self?.updates.isStoppedForReset ?? true }),
        ]
        let left = ResetShutdown(steps: steps).run()
        if !left.isEmpty { NSLog("Sanduhr reset: still running: \(left.joined(separator: ", "))") }
        // The widget and the other windows go without writing their hidden state.
        panel?.orderOut(nil)
        let settings = SettingsWindowController.shared.window
        // The menu bar icon's own window stays: its menu now offers only Quit Sanduhr, so it
        // shows even when Settings had hidden it.
        statusItem?.isVisible = true
        for w in NSApp.windows where w !== settings && w.sheetParent == nil && w.isVisible
            && !String(describing: type(of: w)).contains("StatusBar") {
            w.orderOut(nil)
        }
        return left
    }

    @objc func hidePanel() {
        panel?.orderOut(nil)
        UserDefaults.standard.set(true, forKey: Self.panelHiddenKey)
    }

    /// Shows the widget where it was and brings it forward. Unlike togglePanel, never hides it.
    func showPanel() {
        guard let panel else { return }
        UserDefaults.standard.set(false, forKey: Self.panelHiddenKey)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
    }

    /// Show Widget in the Desk meters' menu: a hidden widget comes back beside them (`meters` is
    /// their frame on screen); a widget already showing is only brought forward.
    func showPanel(beside meters: CGRect, on screen: NSScreen?) {
        if let panel, !panel.isVisible, let screen {
            let frame = DeskPanelPlacement.frame(beside: meters, size: panel.frame.size,
                                                 screen: screen.frame, visible: screen.visibleFrame)
            panel.setFrame(frame, display: false)
        }
        showPanel()
    }

    /// The menus' first item: "Hide Widget" when the widget shows, "Show Widget" when it doesn't.
    @objc func showOrHidePanel() {
        if panel?.isVisible ?? false { hidePanel() } else { showPanel() }
    }

    static let panelHiddenKey = "panelHidden"

    /// `open -a Sanduhr` (or a launcher, or clicking it in Applications) while it is
    /// already running toggles the widget, so a hidden Sanduhr is one command away.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // With the hourglass hidden, reopening is a way back in: it never puts the widget away.
        if MenuBarItem.isHidden(), panel?.isVisible == true {
            DeskController.shared.showSettings()
        } else {
            togglePanel()
        }
        return false
    }

    @objc func refreshNow() {
        Task { await viewModel.refresh() }
    }

    // MARK: Panel placement

    private func placeInTopRightCorner(_ win: NSWindow) {
        // Restore both position AND size if a valid frame was persisted
        // last session. Users who resize the widget expect that to stick.
        if let s = UserDefaults.standard.string(forKey: "windowFrame") {
            let r = NSRectFromString(s)
            if r.size.width >= 340 && r.size.height >= 480,
               NSScreen.screens.contains(where: { $0.frame.intersects(r) }) {
                win.setFrame(r, display: true)
                return
            }
        }
        guard let screen = NSScreen.main else { return }
        let vf = screen.visibleFrame
        let size = win.frame.size
        let origin = CGPoint(x: vf.maxX - size.width - 24,
                             y: vf.maxY - size.height - 24)
        win.setFrameOrigin(origin)
    }
}

// MARK: - Floating Panel

/// Borderless, always-on-top, non-activating panel. Self-delegates so it
/// can clamp vertical drag-resize to the SwiftUI content's fitting size,
/// eliminating the dead-space-below-footer problem while keeping
/// horizontal drag-resize working.
final class FloatingPanel: NSPanel, NSWindowDelegate {
    /// Last Pin state the widget asked for; subtle-mode changes re-apply it.
    private static var pinned = true

    /// Pin floats the widget above every window, except in subtle mode (or Match Desk), where Pin
    /// sets it on the desktop instead: below every app window, above the wallpaper, on every Space.
    static func refreshLevel(pinned newValue: Bool? = nil) {
        if let newValue { pinned = newValue }
        guard let panel = NSApp.windows.compactMap({ $0 as? FloatingPanel }).first else { return }
        let subtle = DisplaySettings.shared.drawsSubtle
        if pinned && subtle {
            panel.isFloatingPanel = false
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue - 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            panel.hasShadow = false
        } else {
            panel.isFloatingPanel = pinned
            panel.level = pinned ? .floating : .normal
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.hasShadow = !subtle
        }
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        let fit = self.contentView?.fittingSize.height ?? frameSize.height
        return NSSize(width: frameSize.width, height: fit)
    }
    init(hosting: NSHostingController<RootView>) {
        // NOTE: deliberately no `.utilityWindow` here — that mask forces
        // always-on-top regardless of `level` / `isFloatingPanel`, which
        // makes the Pin toggle ineffective. `.resizable` enables edge-drag
        // resize so users can make the widget larger or taller.
        let styleMask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel, .resizable]
        let initial = NSRect(x: 0, y: 0, width: 340, height: 520)
        super.init(contentRect: initial,
                   styleMask: styleMask,
                   backing: .buffered,
                   defer: false)
        self.isFloatingPanel = true
        self.level = .floating
        self.hidesOnDeactivate = false
        self.isMovableByWindowBackground = true
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = true
        self.titlebarAppearsTransparent = true
        self.titleVisibility = .hidden
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // Minimum size matches Windows v2.0.4's 380×520 spec, adjusted down
        // 40 pts wide for Mac's tighter intrinsic card layout (340-wide
        // cards already fit the content; we just want enough vertical room
        // for 4-5 tier cards + footer without overflow).
        self.minSize = NSSize(width: 340, height: 480)
        // Subtle mode saved from last time: start on the desktop instead of floating.
        DispatchQueue.main.async { FloatingPanel.refreshLevel() }
        self.standardWindowButton(.closeButton)?.isHidden = true
        self.standardWindowButton(.miniaturizeButton)?.isHidden = true
        self.standardWindowButton(.zoomButton)?.isHidden = true

        let root = hosting.view
        root.autoresizingMask = [.width, .height]
        self.contentView = root

        // Persist both moves and resizes so the frame survives a quit.
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(persistFrame),
                           name: NSWindow.didMoveNotification, object: self)
        center.addObserver(self, selector: #selector(persistFrame),
                           name: NSWindow.didResizeNotification, object: self)
    }

    @objc private func persistFrame() {
        guard frame.size.width >= 340, frame.size.height >= 480 else { return }
        UserDefaults.standard.set(NSStringFromRect(frame), forKey: "windowFrame")
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Carries a limit menu item's entry on its NSMenuItem.
private final class LimitMenuBox: NSObject {
    let entry: LimitMenuEntry
    init(_ entry: LimitMenuEntry) { self.entry = entry }
}
