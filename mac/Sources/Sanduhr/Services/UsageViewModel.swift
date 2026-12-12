import Foundation
import SwiftUI
import Combine
import os

/// Hidden limits showing again (item 42): tier raw values and reasons only, never labels.
private let limitsLog = Logger(subsystem: "com.626labs.sanduhr", category: "limits")

extension Notification.Name {
    /// Posted by `UsageViewModel` whenever `compact` flips. AppDelegate
    /// listens so it can shrink/grow the NSPanel to match the new content
    /// height — SwiftUI alone can't drive the underlying window size.
    static let sanduhrCompactDidChange = Notification.Name("sanduhr.compactDidChange")
}

/// Central state for the widget. Owns the API client, refresh/countdown
/// timers, theme + compact/pin preferences, and the last-fetched `UsageResponse`.
@Observable
@MainActor
final class UsageViewModel {
    // MARK: Config (persisted)

    var theme: Theme {
        didSet {
            UserDefaults.standard.set(theme.id, forKey: "theme")
            applyDeskLook()
        }
    }

    /// The one way a theme is picked: the widget's Theme menu and the Settings gallery both
    /// call it, so they always agree. Takes the registry's current copy of the theme; Match
    /// Desk is built from Desk's settings as they are now.
    func selectTheme(id: String) {
        if let picked = Self.resolve(id) { theme = picked }
    }

    /// A theme by id as the widget draws it: the registry's copy, or for the built-in Match
    /// Desk, the theme drawn in Desk's current ink.
    nonisolated static func resolve(_ id: String, desk: DefaultsStore = UserDefaults.desk) -> Theme? {
        guard let registered = ThemeRegistry.theme(id: id) else { return nil }
        guard registered.palette.ink != nil else { return registered }
        let look = DeskLook.read(desk)
        return DeskThemeMapping.theme(ink: look.ink, shadow: look.shadow)
    }

    /// Re-reads the current theme by id, so a user theme edited and reloaded, or Desk's ink
    /// changed under Match Desk, restyles the widget without being picked again. A user theme
    /// whose file is gone falls back to the default at once (and says so in the log); one whose
    /// file is still there but no longer loads (half-saved in an editor) stays as it is.
    func reresolveTheme() {
        switch Self.afterReload(theme, fileExists: { UserThemes.fileIDs().contains($0) }) {
        case .keep: break
        case .update(let fresh): theme = fresh
        case .fallBack(let fallback):
            NSLog("[Sanduhr] Theme \(theme.id) was removed from the themes folder; using \(fallback.displayName)")
            theme = fallback
        }
        applyDeskLook()
    }

    /// What a reload means for the current theme.
    enum ThemeAfterReload: Equatable {
        /// Unchanged, or no longer loading while its file is still there.
        case keep
        /// The registry (or Desk, for Match Desk) has a newer copy.
        case update(Theme)
        /// Its file is gone: the default theme.
        case fallBack(Theme)
    }

    /// The current theme after the themes folder was read again. `fileExists` says whether the
    /// folder has a file for an id; it is asked only when the theme no longer resolves.
    nonisolated static func afterReload(_ current: Theme, fileExists: (String) -> Bool,
                                        desk: DefaultsStore = UserDefaults.desk) -> ThemeAfterReload {
        if ThemeRegistry.theme(id: current.id) != nil {
            return reresolved(current, desk: desk).map { .update($0) } ?? .keep
        }
        if fileExists(current.id) { return .keep }
        return .fallBack(resolve(ThemeRegistry.default.id, desk: desk) ?? ThemeRegistry.default)
    }

    /// The current theme as the registry (or Desk, for Match Desk) has it now, or nil when it
    /// is unchanged or no longer resolves.
    nonisolated static func reresolved(_ current: Theme, desk: DefaultsStore = UserDefaults.desk) -> Theme? {
        guard let fresh = resolve(current.id, desk: desk), fresh != current else { return nil }
        return fresh
    }

    /// Match Desk's font and glass-free drawing while it is current; the user's own font and
    /// subtle switch otherwise. Neither saved setting is touched.
    private func applyDeskLook() {
        let matching = theme.palette.ink != nil
        let font: String? = matching ? DeskLook.read(UserDefaults.desk).font : nil
        if FontSettings.shared.deskFamily != font { FontSettings.shared.deskFamily = font }
        if DisplaySettings.shared.themeDrawsSubtle != matching {
            DisplaySettings.shared.themeDrawsSubtle = matching
        }
    }

    /// Follows Desk's font, ink and shadow while Match Desk is current.
    @ObservationIgnored private var deskObserver: DeskLookObserver?
    @ObservationIgnored private var meterSettingsObserver: NSObjectProtocol?
    /// Reloads the user themes when a file in the themes folder changes outside the app.
    @ObservationIgnored private var themeWatcher: ThemeFolderWatcher?

    var compact: Bool = false {            // double-click title to toggle
        didSet {
            if oldValue != compact {
                NotificationCenter.default.post(
                    name: .sanduhrCompactDidChange, object: nil)
            }
        }
    }
    var pinned: Bool = true                // floats on top when true

    // MARK: Runtime state

    var usage: UsageResponse? {
        didSet { refreshMeterWarnings() }
    }
    /// The tiers whose card bar draws red with a glow: the same rule and settings as the Desk
    /// meters (MeterWarning, Settings, Alerts, Each limit). Re-applied when the numbers arrive, on the
    /// countdown tick (the reset draws nearer) and at once when a Meters setting changes.
    private(set) var warningTiers: Set<Tier> = []
    /// The limits switched off in Settings, Alerts, Each limit (MeterVisibility): left off the cards
    /// and out of `warningTiers`. Re-read with the warnings; a change resizes the panel.
    private(set) var hiddenTiers: Set<Tier> = MeterVisibility.hidden(in: UserDefaults.desk)
    /// The limits believed temporary with the current numbers (LimitLifetime): the only ones a
    /// card's menu offers to hide. Re-read with the warnings.
    private(set) var temporaryTiers: Set<Tier> = []
    var lastUpdated: Date?
    var status: StatusMessage = .connecting
    /// An account switch's crossfade (AccountSwitchFade): the old account's cards and Desk meters
    /// have faded out and stay in the layout unseen, so nothing jumps, until the new numbers land.
    private(set) var switchVeil = false
    /// The faint "Switching account…" while a switch's fetch outlasts the fade.
    private(set) var switchNote = false
    /// The departing account's name, kept on the chip and the Desk line until the old numbers
    /// have faded out (AccountSwitchFade.NameHold).
    private(set) var nameHold = AccountSwitchFade.NameHold()
    /// The old account's numbers and history, held only as the veiled layout; nil outside a switch.
    @ObservationIgnored private var departingUsage: UsageResponse?
    @ObservationIgnored private var departingHistory: HistoryStore.History?
    @ObservationIgnored private var switchStartedAt: Date?
    @ObservationIgnored private var switchNoteTask: Task<Void, Never>?

    /// What the cards and the Desk meters lay out: the numbers, or during a switch the old
    /// account's, drawn unseen (`switchVeil`). Everything else (the menu bar, alerts,
    /// snapshot.json) reads `usage`, which a switch clears at once.
    var shownUsage: UsageResponse? { usage ?? (switchVeil ? departingUsage : nil) }
    /// The sparklines that go with `shownUsage`.
    var shownHistory: HistoryStore.History {
        switchVeil && usage == nil ? departingHistory ?? history : history
    }
    /// The active account's sparklines: the recent window of its history (HistoryStore.sparklines),
    /// never the 30 days on file.
    var history: HistoryStore.History = HistoryStore.sparklines(HistoryStore.load(account: KeychainStore.accounts.active))
    /// The accounts whose Meter history is off (MeterHistory), as Settings, Accounts shows them.
    private(set) var historyOffAccounts: Set<String> = Set(MeterHistory.offLabels(in: KeychainStore.accounts.defaults))
    /// Every account's data choices (AccountData), as Settings, Accounts, Data shows them. Holds
    /// linked folder paths: never logged or written to state.yaml.
    private(set) var accountDataChoices: [String: AccountDataChoices] = AccountData.allChoices(in: KeychainStore.accounts.defaults)
    /// Every named account's kept plan name (AccountPlans), as Settings, Accounts shows it.
    private(set) var accountPlans: [String: String] = AccountPlans.allPlans(in: KeychainStore.accounts.defaults)
    /// Live Claude Code activity (item 45): the tokens the shown account's linked folder used
    /// since the last meter refresh, by tier, for the cards' "+Nk". Zero after each refresh, grown
    /// by the 30-second scans; empty when its activity is Not tracked or no folder is linked.
    private(set) var localBurn = LocalBurn()
    /// Whether the shown account's folder is being read (state.yaml `local_activity.reading`).
    private(set) var localActivityReading = false
    @ObservationIgnored private let localBurnSource = LocalBurnSource()
    @ObservationIgnored private var localScanRunning = false
    @ObservationIgnored private var localScanPending = false
    /// The vault (item 46): records Claude Code activity for every account that keeps one, off
    /// the main thread, at launch, after each refresh and when a choice changes.
    @ObservationIgnored let vault = VaultService.standard
    /// Bumped after each ingest cycle and each erase from the Claude Usage page, so the page
    /// reloads what the record now holds.
    private(set) var vaultCycles = 0
    /// The footer's agent pieces: each agent's burn between its last two ingests.
    private(set) var agentDeltas = AgentBurnDeltas()
    /// The accounts in list order and the active one, as the Accounts page, the menus and the
    /// widget chip show them. Read from the registry's defaults (never the Keychain) and kept
    /// current by every account change here (`reloadAccounts`).
    private(set) var accountLabels: [String] = KeychainStore.accounts.labels
    private(set) var activeAccount: String? = KeychainStore.accounts.active
    /// The accounts with a session key in this launch's store (asked without reading a value).
    private(set) var signedInAccounts: Set<String> = UsageViewModel.signedIn(KeychainStore.accounts)

    /// Demo mode (DemoMode, slice 4): the sample accounts and numbers stand in for the real ones
    /// on every surface. In memory only; the real state waits in `demoSession` and comes back with off.
    private(set) var demo = false
    /// The active account's plan badge, from the same client that fetches usage. Nil signed out,
    /// between accounts, in demo mode (item 4 owns demo plans) and until the first fetch answers.
    private(set) var plan: PlanBadge?
    var planName: String? { plan?.name }
    /// The badge the footer shows: demo mode's sample plan for the shown sample account (never a
    /// real one), otherwise the fetched plan.
    var shownPlan: PlanBadge? {
        demo ? PlanLabel.badge(named: activeAccount.flatMap(DemoMode.plan(for:))) : plan
    }
    @ObservationIgnored private var demoSession = DemoSession()

    /// The real accounts, whatever demo mode shows: what the Claude Code folders, the Mods page and
    /// state.yaml list (a sample name never stands for a real folder).
    var realAccountLabels: [String] { demoSession.real?.labels ?? accountLabels }

    /// Settings, Accounts, Follow the account I'm using: off by default (AccountFollower).
    var followEnabled: Bool = UserDefaults.standard.bool(forKey: AccountFollower.enabledKey) {
        didSet {
            guard followEnabled != oldValue else { return }
            UserDefaults.standard.set(followEnabled, forKey: AccountFollower.enabledKey)
            follower.apply(enabled: followEnabled && usageOn)
            refreshInUse()
        }
    }
    /// The accounts whose saved key claude.ai refused at their last fetch, active or not (2.42.5).
    private(set) var expiredAccounts = ExpiredAccounts()
    /// Settings, Accounts: this account's key was refused at its last fetch. The active account
    /// reads its own status; another reads what its last fetch got. Never in demo mode.
    func keyRefused(_ label: String) -> Bool {
        if label == activeAccount { return status.needsSignIn }
        return !demo && expiredAccounts.contains(label)
    }
    /// The other accounts following saw in use: "· in use" in the Accounts menu, a dot on the chip.
    private(set) var accountsInUse: Set<String> = []
    /// For a minute after an automatic switch the chip and the Desk line read "Label (in use)".
    private(set) var followNote = false
    @ObservationIgnored private let follower = AccountFollower()
    /// Per-seat meters (item 74): the per-account files and the inactive linked accounts' fetches.
    @ObservationIgnored private let seatMeters = SeatMeters()
    @ObservationIgnored private var followNoteTask: Task<Void, Never>?
    /// Bumped every 30s so countdown labels re-render without refetching.
    var countdownTick: Int = 0 {
        didSet { refreshMeterWarnings() }
    }
    /// Bumped whenever the user installs/reloads/deletes a theme so the
    /// theme dropdown re-reads `ThemeRegistry.themes`. SwiftUI can't
    /// observe a static registry otherwise. The current theme is re-read by id at each bump.
    var userThemesTick: Int = 0 {
        didSet { reresolveTheme() }
    }
    /// The overlay open on the widget (Deep Work or Cooldown Snake), nil for the cards. The
    /// Tools items in every menu set it and show it checked.
    var activeTool: WidgetTool?
    /// The pacing calculators (cool down, surplus) stay showing on every card instead of only
    /// under the pointer. Turned on and off from the Tools items and Settings, Widget; not saved.
    var pacingPinned: Bool = false

    /// The widget overlays a menu can ask for.
    enum WidgetTool { case deepWork, snake }

    /// Called after each successful refresh (and whenever `status` flips
    /// meaningfully). The menu bar status item uses this to re-render its
    /// title. Kept as a plain closure to avoid dragging AppKit into the
    /// view model's import list.
    var onUsageUpdate: (() -> Void)?

    enum StatusMessage: Equatable {
        case connecting
        case refreshing
        case idle
        case noTiers
        case error(String, isAuth: Bool)
        /// After Sign Out: no credentials, nothing fetched until a new key is saved.
        case signedOut
        /// An account switch, until the new account's first fetch answers.
        case switching
        /// No session key yet (a fresh install, or none saved): the welcome sheet or Accounts signs in.
        case notSignedIn
        /// Claude usage is switched off in Set up Sanduhr: nothing is fetched, the account is kept.
        /// Not a sign-in state: no surface asks to sign in while it holds.
        case usageOff

        var text: String {
            switch self {
            case .connecting:           return "Connecting…"
            case .refreshing:           return "Refreshing…"
            case .idle, .noTiers:       return ""
            case .error(let m, _):      return m
            case .signedOut:            return "Signed out — sign in"
            case .switching:            return "Switching account…"
            case .notSignedIn:          return "Not signed in — sign in"
            case .usageOff:             return SetupCopy.usageOffSettingsLine
            }
        }
        var isError: Bool {
            if case .error = self { return true }
            return false
        }
        /// Only a new sign-in helps: Desk and the notch show the sign-in line.
        var needsSignIn: Bool {
            switch self {
            case .signedOut, .notSignedIn: return true
            case .error(_, let isAuth): return isAuth
            default:                    return false
            }
        }
    }

    // MARK: Private

    /// Claude usage on or off (setup spec, section 11), wired to this model's own pieces in `init`.
    @ObservationIgnored private(set) lazy var usageSwitch = makeUsageSwitch()

    /// Claude usage is on: read from the stored setup, absent meaning on.
    var usageOn: Bool { usageSwitch.isOn }

    /// Set up Sanduhr's Track my AI usage. Off stops fetching and deletes snapshot.json, keeping the
    /// account, its key, history and settings; on fetches at once when a key exists.
    func setUsageOn(_ on: Bool) { usageSwitch.set(on) }

    private func makeUsageSwitch() -> UsageSwitch {
        UsageSwitch(effects: UsageSwitch.Effects(
            stopFetching: { [weak self] in self?.stopFetching() },
            deleteSnapshot: { SnapshotWriter.delete() },
            setStatus: { [weak self] in self?.status = $0 },
            hasKey: { KeychainStore.exists(account: KeychainAccount.sessionKey) },
            beginFetching: { [weak self] in self?.beginFetching() ?? false },
            pauseSides: { [weak self] paused in self?.pauseSideFetchers(paused) },
            announce: { [weak self] in self?.onUsageUpdate?() }))
    }

    /// A client from the saved key, a fetch at once and the timers. False when there is no key.
    private func beginFetching() -> Bool {
        guard connect() else { return false }
        Task { await refresh() }
        startTimers()
        return true
    }

    /// Account following and the per-seat meters fetch on their own: they pause with usage off
    /// (and with demo mode) and resume as their own switches say.
    /// Usage off pauses following and the seat meters, and the seat meters remove their files; on, they write them again.
    private func pauseSideFetchers(_ paused: Bool) {
        seatMeters.paused = paused || demo
        seatMeters.usageOff = paused
        follower.apply(enabled: followEnabled && !paused && !demo)
        if !paused { seatMeters.sync() }
    }

    private var api: ClaudeAPI?
    /// The account `api` was built for (nil while a launch runs on the legacy key): history and
    /// snapshot.json's `account_ref` follow the client, not whatever is active when a fetch ends.
    private var apiAccount: String?
    private var refreshTimer: Timer?
    private var countdownTimer: Timer?

    /// 5 min between API calls, mirroring sanduhr.py:37.
    private let refreshInterval: TimeInterval = 5 * 60
    /// 30 s between countdown UI updates, mirroring sanduhr.py:38.
    private let countdownInterval: TimeInterval = 30

    // MARK: Init

    init() {
        let stored = UserDefaults.standard.string(forKey: "theme") ?? ""
        self.theme = Self.resolve(stored) ?? ThemeRegistry.default
        applyDeskLook()
        deskObserver = DeskLookObserver { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.theme.palette.ink != nil else { return }
                self.reresolveTheme()
            }
        }
        // A Meters setting changed in Settings: restyle the cards now. Any in-process defaults
        // change counts (cheap: an unchanged set is not reassigned). A `defaults write` from
        // another process posts nothing; the countdown tick picks that up.
        meterSettingsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshMeterWarnings() }
        }
        // A theme file added, edited or deleted in Finder or an editor: reload, and the tick
        // re-lists the gallery and the Theme menu and re-reads (or drops) the current theme.
        themeWatcher = ThemeFolderWatcher { [weak self] in
            MainActor.assumeIsolated {
                UserThemes.reload()
                self?.userThemesTick &+= 1
            }
        }
        follower.context = { [weak self] in self?.followContext() ?? AccountFollow.State() }
        follower.onSwitch = { [weak self] label in self?.switchAccount(to: label, automatic: true) }
        follower.onReadings = { [weak self] in self?.refreshInUse() }
        follower.onPlan = { [weak self] label, name in self?.keepPlan(name, for: label) }
        seatMeters.planFor = { AccountPlans.plan(for: $0, in: KeychainStore.accounts.defaults) }
        follower.onResult = { [weak self] label, result in
            self?.noteAnswer(label, result)
            self?.seatMeters.followerAnswered(label, result)
        }
        seatMeters.onSeats = { StreamerMode.shared.setSeats($0) }
        seatMeters.onAnswer = { [weak self] label, result in self?.noteAnswer(label, result) }
        seatMeters.context = { [weak self] in self?.seatContext() ?? SeatMeters.Context() }
        follower.apply(enabled: followEnabled && usageOn)
        vault.onCycleEnd = { [weak self] in
            // On the vault's queue: the agents' totals for today are read here, off the main thread.
            let totals = self?.readAgentBurnToday()
            Task { @MainActor in
                self?.vaultCycles += 1
                if let totals { self?.noteAgentBurn(totals) }
            }
        }
    }

    /// Called once the app has a window + a session key.
    /// Checks `exists()` first so a first launch goes straight to onboarding.
    func bootstrap() {
        // The record keeps up for every recording account, signed in or not.
        vault.trigger()
        // The access file as this launch's choices say, before any tool call can read it.
        reloadAccounts()
        // Usage off: nothing fetches and no snapshot is written (UsageSwitch.launch).
        guard usageSwitch.launch() else { return }
        guard KeychainStore.exists(account: KeychainAccount.sessionKey) else {
            status = .notSignedIn    // onboarding sheet will drive the next step
            // The Desk and the notch hear it too: without this they waited for a first fetch
            // that could never come (2026-10-11, a blank meters wing).
            onUsageUpdate?()
            return
        }
        if connect() {
            Task { await refresh() }
            startTimers()
        } else {
            status = .notSignedIn
            onUsageUpdate?()
        }
    }

    /// The active account's key is in this launch's credential store and a client fetches with it.
    /// The credential store's answer (`connect` read the key), not the account list's.
    var canFetch: Bool { api != nil }

    /// Whether `label` has a usable key on this Mac: the client's answer for the active account,
    /// the credential store's (AccountRegistry.hasKey) for the others.
    func hasUsableKey(_ label: String) -> Bool {
        label == activeAccount ? canFetch : signedInAccounts.contains(label)
    }

    /// Called after the user saves new credentials: rebuilds the API client and refreshes.
    /// `turnsUsageOn` is false for a Save that did not put a key in (cf_clearance only, or a clear).
    func credentialsChanged(turnsUsageOn: Bool = true) {
        reloadAccounts()
        // Saving a key turns usage on (Windows does the same): the switch saves and resumes the side
        // fetchers, and this connects and fetches right below.
        if turnsUsageOn { usageSwitch.set(true, fetchNow: false) }
        guard connect() else {
            if status == .connecting { status = .notSignedIn }
            return
        }
        // The first key saved creates Personal, whose history may be the upgrade's.
        history = HistoryStore.sparklines(HistoryStore.load(account: apiAccount))
        Task { await refresh() }
        startTimers()
    }

    /// A fresh client from the active account's key: no cookie or org id carries over from
    /// another account (the org rule from item 35 runs again). False when it has no key.
    @discardableResult
    private func connect() -> Bool {
        guard let key = KeychainStore.get(account: KeychainAccount.sessionKey), !key.isEmpty else { return false }
        let cf = KeychainStore.get(account: KeychainAccount.cfClearance)
        api = ClaudeAPI(sessionKey: key, cfClearance: cf)
        apiAccount = KeychainStore.accounts.active
        return true
    }

    /// Settings, Credentials, Sign Out (after its confirmation): signs out the active account.
    /// Deletes its credentials from both stores, stops fetching, drops the shown numbers and
    /// writes snapshot.json signed out; the account stays listed, and history and settings stay.
    /// Saving a key again goes through `credentialsChanged()`.
    @discardableResult
    func signOut() -> SignOutResult {
        let active = KeychainStore.accounts.active
        let result = KeychainStore.signOut(label: active)
        if let active { forgetAnswer(active) }
        stopFetching()
        // With usage off the status stays `usageOff` and no snapshot is written.
        if usageOn {
            status = .signedOut
            SnapshotWriter.writeSignedOut(accountRef: AccountRef.of(active))
        }
        reloadAccounts()
        onUsageUpdate?()
        return result
    }

    /// Sign Out for any account: the active one as `signOut()`, another one quietly.
    @discardableResult
    func signOut(account label: String) -> SignOutResult {
        guard label != KeychainStore.accounts.active else { return signOut() }
        let result = KeychainStore.signOut(label: label)
        forgetAnswer(label)
        follower.forget(label)
        reloadAccounts()
        refreshInUse()
        return result
    }

    /// Remove Account (after its own confirmation): Sign Out, its history file deleted, dropped
    /// from the list. Removing the active account shows the next one, or the no-account state
    /// when it was the last.
    @discardableResult
    func removeAccount(_ label: String) -> SignOutResult {
        let wasActive = label == KeychainStore.accounts.active
        let folder = dataChoices(for: label).folder
        let result = KeychainStore.remove(label: label)
        forgetAnswer(label)
        // Removing forgets the account's choices (the tombstone), so its record can go.
        if let folder { vault.erase(folder: folder) }
        follower.forget(label)
        if wasActive { showActiveAccount(leaving: accountLabel) } else { reloadAccounts() }
        refreshInUse()
        return result
    }

    /// Any account's fetch answered: a refused key marks it for Settings, a good answer clears it.
    /// Assigns only on a change, so views redraw only then.
    private func noteAnswer(_ label: String?, _ result: Result<UsageResponse, Error>) {
        var next = expiredAccounts
        next.answered(label, result)
        if let label, case .success = result { clearExpiredNotice(label) }
        if next != expiredAccounts { expiredAccounts = next }
        guard !expiredAccounts.labels.isEmpty else { return }
        if let told = ExpiredAccountNotice.toldByPrompt(expired: expiredAccounts, active: activeAccount),
           !expiredNotified.contains(told) {
            expiredNotified.insert(told)
        }
        let announce = ExpiredAccountNotice.toNotify(expired: expiredAccounts, active: activeAccount, demo: demo,
                                                     notified: expiredNotified,
                                                     bannerAllowed: Notifier.shared.accountBannerAllowed)
        guard !announce.isEmpty else { return }
        expiredNotified.formUnion(announce)
        for label in announce.sorted() { Notifier.shared.accountExpired(label, mask: StreamerMode.shared.mask) }
    }

    private func forgetAnswer(_ label: String) {
        clearExpiredNotice(label)
        guard expiredAccounts.contains(label) else { return }
        expiredAccounts.forget(label)
    }

    /// The accounts whose expiry was announced (ExpiredAccountNotice), kept across launches so one left expired
    /// is announced once, not at every start.
    private var expiredNotified: Set<String> {
        get { Set(KeychainStore.accounts.defaults.object(forKey: Self.expiredNotifiedKey) as? [String] ?? []) }
        set { KeychainStore.accounts.defaults.set(newValue.isEmpty ? nil : newValue.sorted(), forKey: Self.expiredNotifiedKey) }
    }
    static let expiredNotifiedKey = "expiredAccountsNotified"

    private func clearExpiredNotice(_ label: String) {
        guard expiredNotified.contains(label) else { return }
        expiredNotified.remove(label)
        Notifier.shared.clearAccountExpired(label)
    }

    /// Keeps an account's plan name (nil clears it) and refreshes what Accounts shows.
    private func keepPlan(_ name: String?, for account: String?) {
        AccountPlans.set(name, for: account, in: KeychainStore.accounts.defaults)
        let kept = AccountPlans.allPlans(in: KeychainStore.accounts.defaults)
        if kept != accountPlans { accountPlans = kept }
    }

    /// Rename an account; its secrets, history file and sign-in marker follow (AccountRegistry).
    func renameAccount(_ old: String, to new: String) throws {
        try KeychainStore.accounts.rename(old, to: new)
        if apiAccount == old { apiAccount = new }
        follower.rename(old, to: new)
        seatMeters.rename(old, to: new)
        var renamed = expiredAccounts
        renamed.rename(old, to: new)
        if renamed != expiredAccounts { expiredAccounts = renamed }
        if expiredNotified.contains(old) { expiredNotified.remove(old); expiredNotified.insert(new) }
        reloadAccounts()
        refreshInUse()
        onUsageUpdate?()
    }

    /// Settings, Accounts, Meter history (item 43): Off stops recording the account's meters from
    /// its next fetch; what was kept stays until `eraseHistory`. 30 days records again.
    func setMeterHistory(_ label: String, on: Bool) {
        MeterHistory.set(on, for: label, in: KeychainStore.accounts.defaults)
        reloadAccounts()
        onUsageUpdate?()
    }

    /// Deletes the account's history file (after the confirmation Off offers). The active
    /// account's sparklines empty at once.
    func eraseHistory(_ label: String) {
        HistoryStore.Files.standard.delete(label)
        if label == KeychainStore.accounts.active { history = [:] }
        onUsageUpdate?()
    }

    // MARK: Data choices (item 44)

    /// An account's data choices, the defaults until one is made.
    func dataChoices(for label: String) -> AccountDataChoices {
        accountDataChoices[label] ?? .defaults
    }

    /// Settings, Accounts, Data: activity (items 45 and 46), project names (item 46) and sharing
    /// (item 47, through `mcp-access.json`).
    func setActivity(_ value: ActivityChoice, for label: String) {
        AccountData.setActivity(value, for: label, in: KeychainStore.accounts.defaults)
        reloadAccounts()
    }

    func setProjectNames(_ value: ProjectNamesChoice, for label: String) {
        AccountData.setNames(value, for: label, in: KeychainStore.accounts.defaults)
        reloadAccounts()
    }

    func setShare(_ value: ShareChoice, for label: String) {
        AccountData.setShare(value, for: label, in: KeychainStore.accounts.defaults)
        reloadAccounts()
    }

    /// Settings, Accounts: the side set to Work (item 66). Watchers from its folder hide in demo mode.
    func setWork(_ value: Bool, for label: String) {
        AccountData.setWork(value, for: label, in: KeychainStore.accounts.defaults)
        reloadAccounts()
    }

    /// Settings, Accounts: the account's side (Work, Personal, not set), beside its folder link.
    /// Its linked folder takes it on Mods & Config; Work also hides its watchers in demo mode.
    func setSide(_ value: SeatMark, for label: String) {
        AccountData.setSide(value, for: label, in: KeychainStore.accounts.defaults)
        reloadAccounts()
    }

    // MARK: The record (item 46)

    /// Whether Sanduhr holds a record of the folder (any account's, kept until erased).
    func hasRecord(folder: String) -> Bool {
        vault.hasRecord(folder: folder)
    }

    /// Deletes the record of a folder no account records any more (the caller turned Keep a
    /// record off or unlinked it first: the choice is the tombstone). Off the main thread.
    func eraseRecord(folder: String) {
        vault.erase(folder: folder)
    }

    /// Erase from the Claude Usage page's list of records (item 48), by vault id, so a record
    /// whose folder no account links any more can go too. An account still keeping this record
    /// switches to Live only first (item 46's order: the choice is the tombstone), then the
    /// record is deleted off the main thread; `done` gets whether it is gone.
    func eraseRecord(id: String, done: (@MainActor (Bool) -> Void)? = nil) {
        let defaults = KeychainStore.accounts.defaults
        var changed = false
        for (label, c) in AccountData.allChoices(in: defaults) where c.activity == .record {
            guard let folder = c.folder, VaultFolderID.of(folder) == id else { continue }
            AccountData.setActivity(.live, for: label, in: defaults)
            changed = true
        }
        if changed { reloadAccounts() }
        vault.erase(id: id) { [weak self] ok in
            Task { @MainActor in
                self?.vaultCycles += 1
                done?(ok)
            }
        }
    }

    /// Erase this account's data: its meter history and its Claude Code record. Keep a record
    /// becomes Live only first, so a cycle can't bring the record back.
    func eraseAccountData(_ label: String) {
        let choices = dataChoices(for: label)
        if choices.activity == .record {
            AccountData.setActivity(.live, for: label, in: KeychainStore.accounts.defaults)
            reloadAccounts()
        }
        eraseHistory(label)
        if let folder = choices.folder { vault.erase(folder: folder) }
    }

    /// Links a Claude Code folder to the account. A folder linked to another account is moved
    /// only with `move` (after the page's confirmation); otherwise nothing changes.
    @discardableResult
    func linkFolder(_ path: String, to label: String, move: Bool = false) -> AccountData.LinkOutcome {
        let outcome = AccountData.link(path, to: label, move: move, in: KeychainStore.accounts.defaults)
        reloadAccounts()
        return outcome
    }

    func unlinkFolder(_ label: String) {
        AccountData.unlink(label, in: KeychainStore.accounts.defaults)
        reloadAccounts()
    }

    /// The account another account's folder is linked to, for the move confirmation.
    func account(linkedTo path: String) -> String? {
        AccountData.account(linkedTo: path, in: KeychainStore.accounts.defaults)
    }

    /// The found folder signed in to the account's organization, if exactly one is and it is not
    /// another account's. The account's organization comes from its client (the active one's,
    /// already fetched) or from one `/organizations` request with its key; the folders' from
    /// their `.claude.json`, one field. Both uuids are compared here and dropped: never stored,
    /// returned or logged.
    func suggestedFolder(for label: String, among folders: [ClaudeCodeFolders.Folder],
                         home: String) async -> ClaudeCodeFolders.Folder? {
        guard usageOn, !folders.isEmpty else { return nil }
        let defaults = KeychainStore.accounts.defaults
        let elsewhere = Set(folders.filter { f in
            AccountData.account(linkedTo: f.path, in: defaults).map { $0 != label } ?? false
        }.map(\.path))
        guard folders.contains(where: { !elsewhere.contains($0.path) }),
              let organization = await organization(of: label) else { return nil }
        return await Task.detached(priority: .userInitiated) {
            ClaudeCodeFolders.suggestion(among: folders, organization: organization,
                                         isLinkedElsewhere: { elsewhere.contains($0.path) },
                                         organizationOf: { ClaudeCodeFolders.organizationUuid(of: $0.path, home: home) })
        }.value
    }

    /// The organization the account fetches (item 35's choice), nil without a key or on a failure.
    private func organization(of label: String) async -> String? {
        if label == apiAccount, let api { return try? await api.organizationID() }
        let creds = KeychainStore.accounts.credentials(for: label)
        guard let key = creds.sessionKey, !key.isEmpty else { return nil }
        return try? await ClaudeAPI(sessionKey: key, cfClearance: creds.cfClearance).organizationID()
    }

    /// Settings, Accounts, Add Account: a new account with its key, at the end of the list. It
    /// is fetched at once when it becomes active: asked for, or the first account there is.
    /// Refusals (`AccountError`) name no label and no value, so their text can be shown as is.
    func addAccount(_ label: String, sessionKey: String, cfClearance: String?, makeActive: Bool) throws {
        let accounts = KeychainStore.accounts
        let wasEmpty = accounts.labels.isEmpty
        try accounts.add(label, sessionKey: sessionKey, cfClearance: cfClearance)
        forgetAnswer(label)
        // A sign-in turns usage on; the fetch below (or the switch's) follows.
        if wasEmpty || makeActive { usageSwitch.set(true, fetchNow: false) }
        if wasEmpty {
            // The first account: no legacy copy may outlive it (KeychainStore.set does the same).
            accounts.dropLegacy()
            accounts.adoptLegacyHistory(into: label)
            credentialsChanged()
        } else if makeActive {
            switchAccount(to: label)
        } else {
            reloadAccounts()
        }
    }

    /// A Save puts a key in only when it carries a non-empty session key.
    nonisolated static func savesKey(_ sessionKey: String?) -> Bool { !(sessionKey ?? "").isEmpty }

    /// Settings, Accounts, Save for one account: a value replaces, nil keeps, "" deletes. Saving
    /// the active account's key fetches with it at once.
    func saveCredentials(_ label: String, sessionKey: String?, cfClearance: String?) throws {
        try KeychainStore.accounts.save(label, sessionKey: sessionKey, cfClearance: cfClearance)
        if Self.savesKey(sessionKey) { forgetAnswer(label) }
        if label == KeychainStore.accounts.active {
            credentialsChanged(turnsUsageOn: Self.savesKey(sessionKey))
        } else { reloadAccounts() }
    }

    /// Re-reads the account list and the active label from the registry. Assigns only on a
    /// change, so views redraw only then.
    func reloadAccounts() {
        let accounts = KeychainStore.accounts
        let labels = accounts.labels
        let active = accounts.active
        let signedIn = Self.signedIn(accounts)
        if demo {
            // The sample accounts stay on screen; the real ones wait for demo mode's end.
            demoSession.accountsChanged(labels: labels, active: active, signedIn: signedIn)
        } else {
            if labels != accountLabels { accountLabels = labels }
            if active != activeAccount { activeAccount = active }
            if signedIn != signedInAccounts { signedInAccounts = signedIn }
        }
        let off = Set(MeterHistory.offLabels(in: accounts.defaults))
        if off != historyOffAccounts { historyOffAccounts = off }
        let kept = AccountPlans.allPlans(in: accounts.defaults)
        if kept != accountPlans { accountPlans = kept }
        let data = AccountData.allChoices(in: accounts.defaults)
        if data != accountDataChoices {
            accountDataChoices = data
            // Activity or the linked folder may have changed: read, stop reading or switch folder,
            // and start (or catch up) a record that was just asked for.
            refreshLocalBurn()
            vault.trigger()
        }
        // What the MCP server may read follows every change to choices, links, the account list
        // and the active account (item 47). Rewritten only when its bytes change.
        MCPAccess.sync(labels: labels, active: active, choices: data,
                       agents: MCPAgentConsent.load(from: accounts.defaults))
        syncSeats()
    }

    // MARK: Per-seat meters (item 74)

    /// What SeatMeters reads of the accounts, at each step.
    /// Always the real accounts: demo mode's samples never reach a seat file.
    private func seatContext() -> SeatMeters.Context {
        if let s = demoSession.real {
            return SeatMeters.Context(labels: s.labels, choices: accountDataChoices, signedIn: s.signedIn,
                                      active: s.active, inUse: accountsInUse)
        }
        return SeatMeters.Context(labels: accountLabels, choices: accountDataChoices, signedIn: signedInAccounts,
                                  active: activeAccount, inUse: accountsInUse)
    }

    /// seats.json and the per-account files follow every change to the accounts, their sign-in
    /// and their links; the active account's seat starts from the numbers on screen (the real
    /// ones under demo mode).
    private func syncSeats() {
        seatMeters.sync()
        if let s = demoSession.real {
            seatMeters.seed(s.usage, at: s.lastUpdated, label: apiAccount)
            return
        }
        seatMeters.seed(usage, at: lastUpdated, label: apiAccount, plan: planName)
    }

    nonisolated private static func signedIn(_ accounts: AccountRegistry) -> Set<String> {
        Set(accounts.labels.filter(accounts.hasKey))
    }

    /// Two or more accounts: the chip, the Accounts submenu and the Desk's label show.
    var showsAccounts: Bool { accountLabels.count > 1 }

    /// What the widget's account chip shows.
    struct AccountChipText: Equatable {
        var text: String
        /// Another account is in use too (following saw both): a small dot beside the label.
        var otherInUse = false
    }

    /// The chip in the title area, nil with fewer than two accounts.
    var accountChip: AccountChipText? {
        guard let label = shownAccountLabel else { return nil }
        return AccountChipText(text: label, otherInUse: !accountsInUse.isEmpty)
    }

    /// The active label as the chip and the Desk line show it, nil with fewer than two
    /// accounts: "Work", or "Work (in use)" for a minute after an automatic switch.
    var accountLabel: String? {
        guard showsAccounts, let active = activeAccount else { return nil }
        return followNote ? "\(active) (in use)" : active
    }

    /// The name the chip and the Desk line show: `accountLabel`, except during a switch's fade
    /// out, when the departing account's name stays until its numbers are gone.
    var shownAccountLabel: String? { nameHold.shown(active: accountLabel) }

    // MARK: Following

    /// The view model's part of the decision state.
    /// Read from the registry each time (defaults, and Keychain attributes only), so a key
    /// saved or signed out anywhere counts at once.
    private func followContext() -> AccountFollow.State {
        let accounts = KeychainStore.accounts
        var s = AccountFollow.State()
        // Demo mode pauses following: no check, no fetch, no switch.
        s.enabled = followEnabled && !demo && usageOn
        s.active = accounts.active
        s.signedIn = Self.signedIn(accounts)
        s.activeSignedOut = status == .signedOut || api == nil
        s.switching = status == .switching
        return s
    }

    private func refreshInUse() {
        let fresh = AccountFollow.othersInUse(follower.current(), now: Date())
        if fresh != accountsInUse {
            accountsInUse = fresh
            onUsageUpdate?()
        }
    }

    /// Whether a manual switch is holding following back (state.yaml's `follow_paused`).
    var followPaused: Bool { AccountFollow.isPaused(follower.current(), now: Date()) }

    /// "Label (in use)" for a minute, then the plain label. No notification.
    private func showFollowNote(_ on: Bool) {
        followNoteTask?.cancel()
        followNoteTask = nil
        followNote = on
        guard on else { return }
        followNoteTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(AccountFollow.noteLength * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.followNote = false
            self.onUsageUpdate?()
        }
    }

    // MARK: Accounts

    /// Switches the active account (spec "Switching"): sets it, deletes snapshot.json at once,
    /// clears the shown numbers and the menu bar percent, says "Switching account…", resets the
    /// alert baseline, loads that account's history, then builds a new client and fetches. A
    /// fetch still running for the old account is discarded when it answers (`refresh`).
    /// A switch from the chip, a menu or Settings pauses following (AccountFollow.isPaused).
    func switchAccount(to label: String) {
        switchAccount(to: label, automatic: false)
    }

    /// Both kinds of switch take the same path; an automatic one starts the 30-minute spacing
    /// and the minute of "(in use)", a manual one pauses following.
    private func switchAccount(to label: String, automatic: Bool) {
        // Demo mode switches between the sample accounts only, and never by following.
        if demo {
            if !automatic, let shown = demoSession.pick(label, now: Date()) { apply(shown) }
            return
        }
        let accounts = KeychainStore.accounts
        // The name as it showed before anything changes (the follow note included).
        let leaving = accountLabel
        guard label != accounts.active, (try? accounts.setActive(label)) != nil else { return }
        if automatic { follower.automaticSwitch() } else { follower.manualSwitch(to: label) }
        showFollowNote(automatic)
        showActiveAccount(leaving: leaving)
        refreshInUse()
    }

    /// The next account, wrapping (the widget chip's click, Windows `CycleAccount`). Nothing
    /// with fewer than two accounts.
    func cycleAccount() {
        if demo {
            if let shown = demoSession.next(after: activeAccount, now: Date()) { apply(shown) }
            return
        }
        guard let next = KeychainStore.accounts.nextLabel else { return }
        switchAccount(to: next)
    }

    // MARK: Demo mode (slice 4)

    /// Demo mode on or off (the debug hook's `demo`). On, the real numbers, accounts and history
    /// step aside for DemoMode's samples and fetches wait; off brings the real ones back (with any
    /// account change made meanwhile) and fetches at once. Writes nothing anywhere.
    func setDemo(_ on: Bool, now: Date = Date()) {
        if on {
            // A switch's fade would hold the old account's name and numbers over the samples.
            endSwitchVeil()
            let shown = demoSession.start(shownState, now: now)
            demo = true
            vault.agentsPaused = true
            plan = nil
            seatMeters.paused = true
            apply(shown)
            refreshLocalBurn()
            return
        }
        guard let real = demoSession.end() else { return }
        demo = false
        vault.agentsPaused = false
        seatMeters.paused = !usageOn
        apply(real)
        reloadAccounts()
        refreshLocalBurn()
        if api != nil { Task { await refresh() } }
    }

    /// What demo mode swaps, as it stands now.
    private var shownState: DemoShown {
        DemoShown(usage: usage, lastUpdated: lastUpdated, status: status, labels: accountLabels,
                  active: activeAccount, signedIn: signedInAccounts, history: history)
    }

    /// Puts a DemoShown on screen (samples, or the real state back) and tells the surfaces.
    private func apply(_ shown: DemoShown) {
        if accountLabels != shown.labels { accountLabels = shown.labels }
        if activeAccount != shown.active { activeAccount = shown.active }
        if signedInAccounts != shown.signedIn { signedInAccounts = shown.signedIn }
        usage = shown.usage
        lastUpdated = shown.lastUpdated
        status = shown.status
        history = shown.history
        onUsageUpdate?()
    }

    /// After the active account changed: nothing of the old account stays on screen or in
    /// snapshot.json, then the new one is fetched, or shown signed out when it has no key.
    /// The old account's meters fade out (AccountSwitchFade) while the numbers themselves go at once;
    /// `leaving`, the name the chip showed, stays up until they are gone.
    private func showActiveAccount(leaving: String?) {
        let reduceMotion = AccountSwitchFade.reduceMotion
        withAnimation(AccountSwitchFade.outAnimation(reduceMotion: reduceMotion)) {
            beginSwitchVeil(leaving: leaving, reduceMotion: reduceMotion)
            SnapshotWriter.delete()
            stopFetching()
            Notifier.shared.resetForSwitch()
            reloadAccounts()
            let active = KeychainStore.accounts.active
            history = active.map { HistoryStore.sparklines(HistoryStore.load(account: $0)) } ?? [:]
            if !usageOn {
                // Usage off: the account switches, nothing is fetched or written.
                status = .usageOff
                onUsageUpdate?()
            } else if connect() {
                status = .switching
                onUsageUpdate?()
                Task { await refresh() }
                startTimers()
            } else {
                status = .signedOut
                if active != nil { SnapshotWriter.writeSignedOut(accountRef: AccountRef.of(active)) }
                onUsageUpdate?()
            }
        }
    }

    /// Starts a switch's crossfade: the shown numbers are kept as the veiled layout and the
    /// departing name stays up. A second switch during the first keeps the first one's layout,
    /// name and clock.
    private func beginSwitchVeil(leaving: String?, reduceMotion: Bool) {
        if !switchVeil {
            departingUsage = usage
            departingHistory = history
            switchStartedAt = Date()
            switchVeil = true
            nameHold.begin(leaving: leaving, reduceMotion: reduceMotion)
        }
        switchNote = false
        switchNoteTask?.cancel()
        switchNoteTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(AccountSwitchFade.noteDelay * 1_000_000_000))
            guard let self, !Task.isCancelled, self.switchVeil else { return }
            // The old numbers are gone: the name crosses over to the new account.
            self.releaseName()
            if self.status == .switching {
                // The fetch outlasts the fade: the faint note.
                withAnimation(AccountSwitchFade.inAnimation(reduceMotion: AccountSwitchFade.reduceMotion)) {
                    self.switchNote = true
                    self.onUsageUpdate?()
                }
            } else {
                // Signed out, or the fetch already failed: nothing new is coming.
                self.endSwitchVeil()
            }
        }
    }

    /// The departing name gives way to the active one, crossfading on the chip.
    private func releaseName() {
        guard nameHold.holding else { return }
        withAnimation(AccountSwitchFade.nameAnimation(reduceMotion: AccountSwitchFade.reduceMotion)) {
            nameHold.release()
            onUsageUpdate?()
        }
    }

    /// Ends the crossfade: the new numbers (or the sign-in or error line) fade in.
    private func endSwitchVeil() {
        guard switchVeil else { return }
        switchNoteTask?.cancel()
        switchNoteTask = nil
        // The answer waited out the fade out (waitOutSwitchFade), so the old numbers are gone.
        releaseName()
        withAnimation(AccountSwitchFade.inAnimation(reduceMotion: AccountSwitchFade.reduceMotion)) {
            switchVeil = false
            switchNote = false
            departingUsage = nil
            departingHistory = nil
            switchStartedAt = nil
            onUsageUpdate?()
        }
    }

    /// A switch's first answer waits out the rest of the fade out, so the new numbers never land
    /// while the old ones are still fading.
    private func waitOutSwitchFade() async {
        guard switchVeil else { return }
        let wait = AccountSwitchFade.holdBack(since: switchStartedAt, now: Date(),
                                              reduceMotion: AccountSwitchFade.reduceMotion)
        guard wait > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
    }

    /// Stops the timers, drops the client (an answer still on its way is ignored) and the shown
    /// numbers.
    /// Reset Sanduhr… (slice 5): what this model runs on its own, each a step of the shutdown.
    /// Fetching stops and the client (holding the active key) goes; following and the per-seat
    /// reads stop and drop their clients; the vault starts no cycle; the themes folder isn't
    /// watched any more.
    var resetShutdownSteps: [ResetShutdown.Step] {
        [ResetShutdown.Step(name: "refresh", stop: { [weak self] in self?.stopFetching() },
                            isStopped: { [weak self] in self.map { $0.api == nil && $0.refreshTimer == nil && $0.countdownTimer == nil } ?? true }),
         ResetShutdown.Step(name: "account follower", stop: { [weak self] in self?.follower.stop() },
                            isStopped: { [weak self] in self?.follower.isStopped ?? true }),
         ResetShutdown.Step(name: "seat meters", stop: { [weak self] in self?.seatMeters.stop() },
                            isStopped: { [weak self] in self?.seatMeters.isStopped ?? true }),
         ResetShutdown.Step(name: "vault", stop: { [weak self] in self?.vault.stop() },
                            isStopped: { [weak self] in self?.vault.isStopped ?? true }),
         ResetShutdown.Step(name: "theme watcher", stop: { [weak self] in self?.themeWatcher?.stop() },
                            isStopped: { [weak self] in self?.themeWatcher?.isStopped ?? true })]
    }

    private func stopFetching() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        countdownTimer?.invalidate()
        countdownTimer = nil
        api = nil
        apiAccount = nil
        plan = nil
        usage = nil
        lastUpdated = nil
        refreshLocalBurn()
    }

    // MARK: Timers

    private func startTimers() {
        refreshTimer?.invalidate()
        countdownTimer?.invalidate()

        // Common modes, so an open menu or a drag does not hold up a refresh.
        let refresh = Timer(timeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        refresh.tolerance = 30
        RunLoop.main.add(refresh, forMode: .common)
        refreshTimer = refresh
        countdownTimer = Timer.scheduledTimer(withTimeInterval: countdownInterval,
                                              repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.countdownTick &+= 1
                self?.refreshLocalBurn()
            }
        }
    }

    // MARK: Refresh

    func refresh() async {
        // Demo mode's samples stay until it ends; off fetches at once.
        guard let api, !demo, usageOn else { return }
        let account = apiAccount
        let ref = AccountRef.of(account)
        // "Switching account…" stays up until the new account's first answer.
        if status != .switching { status = .refreshing }
        onUsageUpdate?()
        defer { onUsageUpdate?() }
        let u: UsageResponse
        do {
            u = try await api.getUsage()
        } catch {
            await waitOutSwitchFade()
            // Signed out, switched, or a new key saved while this fetch ran: its answer is stale.
            // So is one that lands under demo mode.
            guard DemoSession.answerApplies(sameClient: self.api === api, demo: demo) else { return }
            showFailure(error, accountRef: ref)
            noteAnswer(account, .failure(error))
            if apiAccount == account { seatMeters.activeAnswered(account, .failure(error), plan: planName) }
            endSwitchVeil()
            return
        }
        await waitOutSwitchFade()
        guard DemoSession.answerApplies(sameClient: self.api === api, demo: demo) else { return }
        // Hidden limits that reset, refilled or are no longer temporary show again before the
        // numbers do (item 42).
        Self.reconcileHidden(u, now: Date())
        self.usage = u
        self.lastUpdated = Date()
        noteAnswer(account, .success(u))
        // The org list is cached on the client by now, so this adds no request. A plan failure
        // never fails the fetch.
        let badge = try? await api.plan()
        guard DemoSession.answerApplies(sameClient: self.api === api, demo: demo) else { return }
        self.plan = badge
        keepPlan(badge?.name, for: account)
        // A fresh refresh re-anchors the local burn: the badges start again from zero.
        self.localBurn = LocalBurn()
        refreshLocalBurn()
        vault.trigger()
        Notifier.shared.evaluate(u)
        SnapshotWriter.writeOk(u, accountRef: ref, plan: planName)
        follower.recordActive(account, usage: u)
        // One write of the history file per fetch, off the main thread, skipped while the
        // account's Meter history is off (item 43). The sparklines gain the same points in memory.
        let readings: [(Tier, Double)] = u.tiers.compactMap { tier, t in t.utilization.map { (tier, $0) } }
        let now = Date()
        if HistoryStore.record(readings, account: account, defaults: KeychainStore.accounts.defaults, now: now) {
            self.history = HistoryStore.sparklines(history, adding: readings, at: now)
        }
        self.status = u.tiers.isEmpty ? .noTiers : .idle
        // A switch's new numbers: they fade in.
        endSwitchVeil()
        // The active account's seat file, then the round of inactive seats in use.
        if apiAccount == account { seatMeters.activeAnswered(account, .success(u), plan: planName) }
    }

    /// A failed fetch: the status line and snapshot.json's error kind.
    private func showFailure(_ error: Error, accountRef ref: String?) {
        switch error as? ClaudeAPI.APIError {
        case .unauthorized?: status = .error("Session expired — sign in again", isAuth: true)
        case .cloudflareChallenge?: status = .error("Cloudflare check — sign in again", isAuth: true)
        case .http(let c)?: status = .error("HTTP \(c)", isAuth: false)
        default: status = .error(error.localizedDescription, isAuth: false)
        }
        SnapshotWriter.writeError(SnapshotWriter.errorKind(error), accountRef: ref, plan: planName)
    }

    // MARK: Local Claude Code activity (item 45)

    /// The shown account's data choices (the account the client was built for).
    private var shownAccountChoices: AccountDataChoices {
        accountDataChoices[AccountData.label(apiAccount)] ?? .defaults
    }

    /// Scans the shown account's linked folder for the tokens used since the last refresh, off
    /// the main thread and one scan at a time (a request during a scan runs once it ends). With
    /// activity Not tracked, no folder or no refresh yet, clears the badges and reads nothing.
    func refreshLocalBurn() {
        let choices = shownAccountChoices
        // Demo mode shows no real token counts.
        guard !demo, let anchor = lastUpdated, let folder = LocalActivity.folder(for: choices) else {
            localBurnSource.drop()
            if localBurn != LocalBurn() { localBurn = LocalBurn() }
            if localActivityReading { localActivityReading = false }
            return
        }
        if !localActivityReading { localActivityReading = true }
        guard !localScanRunning else {
            localScanPending = true
            return
        }
        localScanRunning = true
        let source = localBurnSource
        let account = apiAccount
        Task { [weak self] in
            let burn = await Task.detached(priority: .utility) {
                source.scan(choices, since: anchor)
            }.value
            guard let self else { return }
            self.localScanRunning = false
            // A refresh, a switch or a changed choice since the scan began makes it stale.
            if let burn, self.lastUpdated == anchor, self.apiAccount == account,
               LocalActivity.folder(for: self.shownAccountChoices) == folder, burn != self.localBurn {
                self.localBurn = burn
            }
            if self.localScanPending {
                self.localScanPending = false
                self.refreshLocalBurn()
            }
        }
    }

    // MARK: UI helpers

    /// Re-applies the saved warning settings to the current numbers. The set is only reassigned
    /// when a tier turns red or back, so the cards only redraw then.
    func refreshMeterWarnings(now: Date = Date()) {
        let hidden = MeterVisibility.hidden(in: UserDefaults.desk)
        if hidden != hiddenTiers {
            hiddenTiers = hidden
            // Cards came or went: the panel fits its new height, as after a compact toggle.
            NotificationCenter.default.post(name: .sanduhrCompactDidChange, object: nil)
        }
        let fresh = Self.warningTiers(usage, now: now, desk: UserDefaults.desk)
        if fresh != warningTiers { warningTiers = fresh }
        let temporary = MeterVisibility.temporary(usage, now: now, store: UserDefaults.desk)
        if temporary != temporaryTiers { temporaryTiers = temporary }
    }

    /// MeterVisibility.reconcile over fresh numbers, with each limit that shows again logged by
    /// its raw value and the reason, never its label.
    private static func reconcileHidden(_ usage: UsageResponse, now: Date) {
        let shown = MeterVisibility.reconcile(usage, now: now, store: UserDefaults.desk)
        for tier in Tier.allCases {
            guard let why = shown[tier] else { continue }
            limitsLog.info("hidden limit \(tier.rawValue, privacy: .public) shows again: \(why.rawValue, privacy: .public)")
        }
    }

    /// The widget's warning tiers for these numbers with the Meters settings saved in `desk`:
    /// `MeterWarning.tiers`, the rule the Desk rows use, over the limits that show.
    nonisolated static func warningTiers(_ usage: UsageResponse?, now: Date, desk: DefaultsStore) -> Set<Tier> {
        let shown = MeterVisibility.visible(usage, hidden: MeterVisibility.hidden(in: desk))
        return MeterWarning.tiers(shown, now: now) { MeterWarningSettings.saved($0, in: desk) }
    }

    /// Returns the tiers the server reported (with a non-nil utilization) that are not hidden
    /// (MeterVisibility), in display order. If compact mode is on, returns only the highest of
    /// those, so a hidden limit never takes compact mode's one card. Read from `shownUsage`, so
    /// during a switch these are the old account's veiled cards.
    /// Mirrors sanduhr.py:468-478.
    func visibleTiers() -> [(tier: Tier, usage: TierUsage)] {
        Self.visibleTiers(shownUsage, hidden: hiddenTiers, compact: compact)
    }

    /// `visibleTiers()` for any numbers: Settings' widget preview (item 68) draws its sample
    /// cards through this, so they hide and compact as the widget's do.
    nonisolated static func visibleTiers(_ usage: UsageResponse?, hidden: Set<Tier>,
                                         compact: Bool) -> [(tier: Tier, usage: TierUsage)] {
        guard let u = MeterVisibility.visible(usage, hidden: hidden) else { return [] }
        let active = Tier.allCases.compactMap { t -> (Tier, TierUsage)? in
            guard let tu = u.tiers[t], tu.utilization != nil else { return nil }
            return (t, tu)
        }
        if compact, let top = active.max(by: {
            ($0.1.utilization ?? 0) < ($1.1.utilization ?? 0)
        }) {
            return [top]
        }
        return active
    }

    func footerText() -> String {
        let mode = compact ? "Compact" : (pinned ? "Pinned" : "Float")
        return FooterText.make(updated: lastUpdated, mode: mode, agentPieces: agentDeltas.footerPieces(), demo: demo)
    }

    /// Today's Vault total for each agent that is ingesting now (a source on and not stopped, and
    /// not demo). Safe off the main thread.
    nonisolated private func readAgentBurnToday() -> (day: CCLocalDay, active: [AgentSource], totals: [AgentSource: Int64]) {
        let day = CCLocalDay(Date(), calendar: .current)
        let active = vault.activeAgents(in: KeychainStore.accounts.defaults).map(\.agent)
        return (day, active, AgentBurnToday.totals(active, reader: vault.reader, today: day))
    }

    /// One ingest's reading for the footer: an agent no longer ingesting is forgotten.
    func noteAgentBurn(_ read: (day: CCLocalDay, active: [AgentSource], totals: [AgentSource: Int64])) {
        agentDeltas.observe(active: read.active, day: read.day) { read.totals[$0] ?? 0 }
    }
}
