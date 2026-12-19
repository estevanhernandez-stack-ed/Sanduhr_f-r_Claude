import Foundation
import CoreGraphics

/// The plain values state.yaml is made from, gathered by DebugHooks from the running app.
struct DebugStateInput {
    var deskEnabled = false
    var deskRunning = false
    /// The Desk layout string as saved, nil when never set.
    var layout: String?
    /// The pieces the Desk draws from it (item 59), in order: each anchor's stack top to bottom.
    var deskPieces: [DeskPlacement] = []
    /// The companion piece while it shows (CompanionDriver.debug), nil otherwise.
    var companion: CompanionDebug?
    /// The Launcher's counts (never a target or a label).
    var launcher = LauncherDebug()
    /// Settings, Widgets: the installed packs, the companion's pick and the file install's last sentence.
    var widgets = WidgetsDebug()
    /// Arrange mode (item 60): on or off, an unsaved change, the layout being edited, and whether
    /// the Desk window takes clicks over its whole frame or only where it draws.
    var deskArrange = DeskArrangeDebug()
    /// The notch switch.
    var notch = false
    /// This screen has a camera notch and Desk built the island's window for it.
    var hasNotch = false
    /// The top-center pill (NotchPill, issue #119): its switch, the debug override, whether its
    /// window is up and visible, and where.
    var notchPill = NotchPillDebug()
    /// What each place on the notch island shows, as saved or its default.
    var notchLeft = NotchContent.Place.left.fallback
    var notchRight = NotchContent.Place.right.fallback
    var notchStrip = NotchContent.Place.strip.fallback
    /// An app is using a camera (only known while the camera light switch is on).
    var cameraInUse = false
    /// The camera light shows (for the camera, or switched on by hand).
    var cameraLight = false
    /// Now playing (item 53): the switch, the source the self-test chose, and whether something
    /// plays. Never a title, an artist or an app.
    var nowPlaying = NowPlayingDebug()
    /// What a notch place on Now playing shows while there is no line (Settings, Desk, Now
    /// Playing, When nothing is playing).
    var nowPlayingIdle = NowPlayingIdle.automatic
    /// What each notch place shows now (NotchContent.effective): the saved choice, or the When
    /// nothing is playing choice while a place on Now playing has nothing to show.
    var notchShows = NotchShowsDebug()
    var widgetVisible = false
    /// When the widget shows on its own (WidgetVisibility raw value).
    var widgetVisibility = WidgetVisibility.always
    /// What the menu bar percent follows (MenuBarMode raw value).
    var menuBar = MenuBarMode.higher
    var menuBarItemHidden = false
    var settingsOpen = false
    var settingsSection: SettingsSection?
    /// Where on the page Settings was opened (SettingsAnchor), nil for the top or closed.
    var settingsAnchor: String?
    /// Slice 3: the anchor is on screen, inside the page's scrolling area; nil without one.
    var settingsAnchorVisible: Bool?
    /// Slice 3: the page's preview is folded to its strip (a window under 600 pt); nil without one.
    var settingsPreviewFolded: Bool?
    /// The preview card the open Settings section shows (item 68), nil for none or closed.
    var settingsPreview: SettingsPreviewKind?
    /// The Claude Usage page (item 48) shows, and its tab. Never a label, project or number.
    var usagePageOpen = false
    var usageTab = UsageTab.overview
    /// Claude Usage, Meters (item 37): its choices and what it draws, counts only.
    var meterHistory = MeterHistoryDebug()
    /// The lock screen line (#137): its switch and the line as composed now.
    var lockLine = LockLineDebug()
    /// Just the Desk, as Set up Sanduhr has it: a setup is stored with Track my AI usage off.
    var justTheDesk = false
    /// Demo mode (slice 4): on, and what each surface shows, counts and flags only.
    var demo = DemoDebug()
    /// Drawers (docs/mac-drawers-setup-spec.md, section 9): counts and flags only.
    var drawers = DrawersDebug()
    /// Set up Sanduhr (2.41.0): the three ticks, whether the migration ran, whether the screen is due.
    var setup = SetupDebug()
    /// Agent sources (2.46.0): the Sources group's switches, colors, Primary and consents; what the Codex
    /// service holds; the widget's source layout; the menu bar's text and tooltip; the footer line; the Vault's
    /// agent roots. Names, counts, percents, colors and times only.
    var sources = SourcesDebug()
    var codex = CodexDebug()
    var widgetSources = WidgetSourcesDebug()
    var menuBarDisplay = MenuBarDisplayDebug()
    var footer = ""
    var vaultAgents: [VaultAgentDebug] = []
    /// Agent notifications (2.47.0): the settings the rules read and the last decision, the agent turn cards on
    /// the Desk, and what the activity watcher follows. Flags, counts, names and times only, never a path.
    var agentNotifications = AgentNotificationsDebug()
    var turnCards: [TurnCardDebug] = []
    var agentWatch: [AgentWatchDebug] = []
    /// The last `reset --dry-run` (Settings v2, slice 5): the plan in run order, kinds and counts
    /// only, never a path, a folder, a label or a domain's contents. Nil until one ran.
    var resetDryRun: Reset.Report?
    var meters: [DeskMeterRow] = []
    /// The widget's tiers drawing red with a glow (MeterWarning), in display order.
    var widgetWarnings: [Tier] = []
    /// The limits switched off in Settings, Alerts, Each limit (MeterVisibility), in display order.
    var hiddenLimits: [Tier] = []
    /// The reported limits believed temporary (LimitLifetime), the ones that can be hidden, in
    /// display order.
    var temporaryLimits: [Tier] = []
    /// The limits whose "Warn when nearly full" is off (LimitMenu.silenced), in display order.
    var silencedLimits: [Tier] = []
    var meetingsCount = 0
    /// Every interactive Desk element with its frame (DeskElements), empty while Desk is off.
    var deskFrames: [DeskElement] = []
    /// DeskFrameCheck's answer for `deskFrames`: nil when the geometry holds.
    var deskFramesProblem: String?
    /// "Clock and message take clicks" (DeskPieceClicks), Settings, Desk, Look.
    var deskPieceClicks = DeskPieceClicks.defaultOn
    /// "Plate behind the text" (DeskPlate, desk suite key "plate"), Settings, Desk Look: off when
    /// the key is absent, on for a new install.
    var deskPlate = DeskPlate.defaultOn
    /// "Keep the Desk under desktop icons" (DeskLayer, desk suite key "underIcons"), Settings,
    /// Desk, Clicks: off when the key is absent.
    var deskUnderIcons = DeskLayer.defaultOn
    /// `desk:` (2.49): the neon glow, its strength, and the ready-made look the Desk is untouched in.
    var deskLook = DeskLookDebug()
    /// "OLED care" (OledCare, desk suite key "deskOledCare"), Settings, Desk: off when the key is absent.
    var oledCare = OledCare.defaultOn
    /// The Dock as the Desk sees it (item 56): its side, auto-hide, and the inset applied now.
    var dock = DockDebug()
    var alerts = AlertSettings()
    var lastFetch: Date?
    /// "deep-work", "snake" or nil.
    var activeTool: String?
    var pacingPinned = false
    var pulseCount = 0
    /// Notch glows fired so far, and the Glow switches.
    var glowCount = 0
    /// What the last glow outlined: island, plain (the hardware notch alone) or none yet.
    var glowShape = NotchGlowShape.none
    var glowSwitches = NotchGlowSwitches()
    /// The widget theme's id.
    var theme = ""
    /// Where credentials live this launch (KeychainStore.kind); never a value.
    var credentialsStore = CredentialStoreKind.file
    /// The active account as snapshot.json names it (AccountRef), never its label.
    var accountRef: String?
    var accountsCount = 0
    /// The active account's plan name (demo mode: the sample's), or nil. Never a riff or a tier.
    var plan: String?
    /// The active account's Meter history: 30 days, or 0 when off (MeterHistory). No label.
    var historyDays = MeterHistory.days
    /// The active account's data choices (AccountData): values and whether a folder is linked,
    /// never the folder's path or the label.
    var accountData = AccountDataChoices.defaults
    /// Live Claude Code activity (item 45): whether the shown account's folder is read, and the
    /// events counted since the last refresh. Never a path, a project or a model.
    var localActivityReading = false
    var localActivityEvents = 0
    /// The vault (item 46) for the active account: recording, months kept, whether the last
    /// cycle completed. Never a path, a project, an id or the label.
    var vault = VaultState()
    /// Claude Code folders holding Sanduhr's MCP server, statusline (item 49) and meters mod
    /// (item 50) entries. Counts only, never a path.
    var mcpInstalled = 0
    var statuslineInstalled = 0
    var metersInstalled = 0
    /// …and the Claude Code hooks for the notch glow (item 51).
    var hooksInstalled = 0
    /// Follow the account I'm using, and whether a manual switch is pausing it. Never labels.
    var follow = false
    var followPaused = false
    /// Per-seat meters (item 74): the `snapshot.<ref>.json` files and the rows of seats.json.
    /// Counts only, never a folder, a ref or a label.
    var seatSnapshots = 0
    var seats = 0
    /// Claude's suggestions waiting for the user (items 54, 55): flags only, never their content.
    var pendingMessages = false
    var pendingTheme = false
    var pendingWidget = false
    var pendingDeskDesign = false
    var menu: [MenuGroup] = []
    /// The submenus every Sanduhr menu shows after Show or Hide Widget, by title (Accounts, Menu Bar
    /// Shows; Settings v2, slice 1). Titles only: the Accounts submenu's labels never appear.
    var menuSubmenus: [String] = []
    /// What's New (item 57): the last version seen, the cards the next launch would show, the
    /// window, and Don't show after updates.
    var whatsNew = WhatsNewDebug()
    /// The welcome tour (item 61): the window, its step, how many steps show, and its state.
    var tour = TourDebug()
    /// Watchers (item 66): counts, states and places, never a title or a note.
    var watchers = WatchersDebug()
    /// The camera and mic indicators (item 67): in-use booleans and where they show, never an app.
    var avIndicators = AVIndicatorsDebug()
    /// The Mods page (item 64): open, read, and counts only, never a name or a path.
    var modsPage = ModsPageDebug()
    var modsConfig = ModsConfigDebug()
    /// Settings, Message's editor (item 69): counts and flags, never a line of the user's.
    var messageEditor = MessageEditorDebug()
    /// The two shortcuts (slice 2): each switch, whether registered now, and its keys.
    var hotKeys = HotKeysDebug()
    var version = ""
    var build = ""
}

/// state.yaml's `desk:` (2.49): the saved neon glow (`inkGlow`, `inkGlowStrength`), the id of the ready-made look
/// the Desk is untouched in (null when none), and the status line the last `look` hook answered (null until one ran).
/// Read from the saved settings, never a preview.
struct DeskLookDebug: Equatable {
    var glow = false
    var glowStrength = DeskGlow.defaultStrength
    var look: String?
    var lookLine: String?
    /// How many saved designs the library holds (Settings, Desk, Designs).
    var designsCount = 0

    static func yaml(_ d: DeskLookDebug) -> YAMLNode {
        .map([YAMLPair("glow", .bool(d.glow)), YAMLPair("glow_strength", .double(d.glowStrength)),
              YAMLPair("look", d.look.map(YAMLNode.string) ?? .null),
              YAMLPair("look_line", d.lookLine.map(YAMLNode.string) ?? .null),
              YAMLPair("designs_count", .int(d.designsCount))])
    }
}

/// state.yaml's `launcher:`: how many buttons, how many sprites roam, whether the guard is on. Counts and on/off
/// only: never a target, a label or an image name. `roaming` is the sprites walking or resting on a roam (Active ones,
/// and runs-away ones while they run); `guard` is the coding guard, on or off and nothing else.
struct LauncherDebug: Equatable {
    var buttons = 0
    var roaming = 0
    var `guard` = false

    init(buttons: Int = 0, roaming: Int = 0, guard on: Bool = false) {
        self.buttons = buttons; self.roaming = roaming; self.guard = on
    }

    init(model: LauncherModel, roaming: Int = 0, guard on: Bool = false) {
        self.init(buttons: model.buttons.count, roaming: roaming, guard: on)
    }

    static func yaml(_ d: LauncherDebug) -> YAMLNode {
        .map([YAMLPair("buttons", .int(d.buttons)), YAMLPair("roaming", .int(d.roaming)),
              YAMLPair("guard", .bool(d.guard))])
    }
}

/// state.yaml's `desk_arrange:` (item 60). `working` is a layout string, never anything typed.
struct DeskArrangeDebug: Equatable {
    var active = false
    var changed = false
    var working: String?
    var clickThrough = "drawn"
    /// The bar's floating panel (Cancel and Done) is on screen.
    var barVisible = false
    /// The working layout's hidden pieces (DeskLayout's keys, in Settings' order): the Hidden
    /// strip's pieces. Empty outside Arrange mode.
    var hidden: [String] = []
}

/// state.yaml's `notch_pill:` (NotchPill, issue #119): the switch (`on`, quoted so Ruby reads a
/// key, not a boolean), the debug override, whether the pill's window is up and visible, and its
/// frame in whole points from the primary screen's top left (null while it is not up).
struct NotchPillDebug: Equatable {
    var on = NotchPill.defaultOn
    var forced = false
    var shown = false
    var frame: CGRect?
}

/// state.yaml's `lock_line:` (#137): the switch (`on`, quoted like `notch_pill`'s), the line as the
/// writer would compose it now (sanitized counts, percents and times only, by construction) and its
/// character count.
struct LockLineDebug: Equatable {
    var on = false
    /// The helper as macOS, its heartbeat and the switch have it (LockLineDaemon.State): off, on,
    /// stalled, needs_approval, missing or unregistered (the switch on, no registration; 2.47.1).
    var helper = "off"
    var text = ""
    var length: Int { text.count }
}

/// state.yaml's `drawers:`: the switch (`on`, quoted like the other `on` keys), how many drawers
/// there are, the files in each as a number in drawer order, the Desktop Folder permission
/// (`unknown` until it is read, then `granted` or `denied`), and two flags. Never a drawer's
/// name, id or path, never a file's name.
struct DrawersDebug: Equatable {
    var on = false
    /// Files in each drawer, in drawer order. The drawer count is its length.
    var files: [Int] = []
    var permission = "unknown"
    /// A sort is waiting for Apply, Edit or Dismiss.
    var reviewPending = false
    /// A run a crash left open is waiting to be undone.
    var journalOpen = false

    /// The service as state.yaml sees it: the drawer list's file counts from what the watcher
    /// holds, and nothing that names anything.
    @MainActor
    static func of(_ service: DrawerService) -> DrawersDebug {
        DrawersDebug(on: service.settings.enabled,
                     files: service.settings.drawers.map { service.contents[$0.id]?.count ?? 0 },
                     permission: service.desktopPermission.rawValue,
                     reviewPending: service.pending != nil, journalOpen: !service.recovered.isEmpty)
    }
}

/// state.yaml's `setup:`: the three ticks as the setup screen would show them, whether the first-launch
/// migration has run, and whether the screen would open. Booleans only: no name, path or number.
struct SetupDebug: Equatable {
    var desktop = false
    var drawers = false
    var usage = false
    var migrated = false
    var pending = false

    static func of(stored: SetupSettings?, drawersOn: Bool, deskEnabled: Bool, migrated: Bool) -> SetupDebug {
        // The same fallback the setup service reads: no stored setup shows a first run's ticks.
        let settings = stored ?? SetupChoices.firstRun.toSettings(before: nil)
        let ticks = SetupChoices.of(settings, drawersOn: drawersOn, deskEnabled: deskEnabled)
        return SetupDebug(desktop: ticks.desktop, drawers: ticks.drawers, usage: ticks.claudeUsage,
                          migrated: migrated, pending: SetupLaunch.opensSetup(stored))
    }
}

/// state.yaml's `dock:` (item 56): the Dock's side and auto-hide (its own settings, read only),
/// and how far the Desk's corners on that side are moved in now, in whole points.
struct DockDebug: Equatable {
    var side = DockSide.bottom
    var autohide = false
    var inset = 0
}

/// state.yaml's `demo:` (item 72, slice 4): demo mode and what it fills. The widget's tier cards,
/// whether the Desk's Claude line and the notch's Claude meters have text, how many accounts the
/// widget and Accounts list, and the Usage page's chart rows as drawn (0 until it has shown under
/// demo mode). Never a label.
struct DemoDebug: Equatable {
    var on = false
    var widgetTiers = 0
    var deskLine = false
    var notchMeters = false
    var accounts = 0
    var usageRows = 0
}

/// state.yaml's `whats_new:`.
struct WhatsNewDebug: Equatable {
    var lastSeen: String?
    var pending = 0
    var open = false
    var hidden = false
}

/// state.yaml's `tour:`.
struct TourDebug: Equatable {
    var open = false
    /// 1-based while open, 0 when closed.
    var step = 0
    var stepsShown = 0
    /// Finished or skipped.
    var done = false
    /// Waiting for a fresh install's first successful fetch.
    var pending = false
}

/// state.yaml's `watchers:` (item 66): how many show, their states most urgent first, where they
/// are placed and the two switches. Never a title, a note, a link or a description.
struct WatchersDebug: Equatable {
    var count = 0
    var states: [WatcherState] = []
    var placements: [String] = []
    var agents = false
    var background = false
    /// The notch plays the top watcher's intro (the full line) rather than resting on the short one.
    var intro = false
}

/// state.yaml's `av_indicators:` (item 67): whether a camera and the microphone are in use (the
/// real signal while Desk runs and that indicator's switch is on, or faked by `av-test`) and where
/// the indicators show (AVIndicatorSpot.name: none, beside_left, beside_right, places, badge).
/// Never which app.
struct AVIndicatorsDebug: Equatable {
    var camera = false
    var mic = false
    var shown = "none"
    /// Notch, Camera and mic, Where they show (AVPlace raw value).
    var place = AVPlace.besideRight.rawValue
}

/// state.yaml's `hot_keys:` (Settings v2, slice 2): General, Shortcuts' two switches and the
/// shortcuts registered now. They register whenever Sanduhr runs, with or without the Desk.
struct HotKeysDebug: Equatable {
    var join = true
    var settings = true
    var registered = 0
    /// Each shortcut's keys as General shows them ("⌥J", "⌃⌥S"; 2026-10-08).
    var joinKeys = "⌥J"
    var settingsKeys = "⌥S"
    /// Its keys are held by another app, so it did not register.
    var joinTaken = false
    var settingsTaken = false
    /// Why the last keys pressed for it were refused ("modifier", "taken", "macos", "app"; item 73).
    var joinRefusal: String?
    var settingsRefusal: String?
    /// The macOS shortcut on the same keys while it is on (SystemShortcuts), else the app menu item
    /// ("Finder: New Folder", AppMenuShortcuts), nil when none.
    var joinClash: String?
    var settingsClash: String?
    /// "Also check other apps' menus" is on (item 73 b), and whether macOS trusts Sanduhr with
    /// Accessibility (asked without a prompt).
    var checkAppMenus = false
    var appMenusTrusted = false
}

/// state.yaml's `mods_page:` (item 64): whether the page shows and has read the folders, the
/// counts across folders, how many Checks have answered and whether `claude` was found. Never a
/// mod's name, a path or a report.
struct ModsPageDebug: Equatable {
    var open = false
    var loaded = false
    var counts = ModCounts()
    var checked = 0
    var cli = false
}

/// state.yaml's `mods_config:` (item 71, slice 1): the tab Mods & Config shows, how many seats
/// it read and the Catalog's counts (cards, available, needing a look, duplicates, work-only,
/// shown after the filters and demo mode). Never a name, a label, a path or a value.
struct ModsConfigDebug: Equatable {
    var tab = ModsTab.catalog.debugName
    var seats = 0
    var counts = ConfigCatalog.Counts()
    var shown = 0
    /// By Seat (slice 1b): the seat shown, from 1 (0 before the seats are read), and each seat's
    /// counts in seat order.
    var selected = 0
    var bySeat: [SeatCounts] = []
    /// Slice 1c: each shown seat's session load, numbers only.
    var loads: [SessionLoad] = []
    /// Slice 1d: Compare's rows per bucket (only in A, only in B, differ, same), empty with
    /// fewer than two seats.
    var compare: [Int] = []
}

/// state.yaml's `notch_shows:`: each place's effective content, never its text.
struct NotchShowsDebug: Equatable {
    var left = NotchContent.Place.left.fallback
    var right = NotchContent.Place.right.fallback
    var strip = NotchContent.Place.strip.fallback
}

/// state.yaml's `now_playing:`.
struct NowPlayingDebug: Equatable {
    /// Running: placed somewhere and Desk on.
    var enabled = false
    /// Where it is placed (item 53b), never what plays.
    var placed: [NowPlayingPlacement.Place] = []
    var source = NowPlayingSource.off
    /// Why it is on the fallback; null otherwise.
    var fallbackReason: NowPlayingFallbackReason?
    var state = NowPlayingState.none
}

enum DebugState {
    /// `now_playing:` (items 53, 53b): flags and places only, never what plays.
    static func nowPlayingYAML(_ n: NowPlayingDebug) -> YAMLNode {
        .map([YAMLPair("enabled", .bool(n.enabled)),
              YAMLPair("placed", .list(n.placed.map { .string($0.rawValue) })),
              YAMLPair("source", .string(n.source.rawValue)),
              YAMLPair("fallback_reason", n.fallbackReason.map { .string($0.rawValue) } ?? .null),
              YAMLPair("state", .string(n.state.rawValue))])
    }

    /// `notch_shows:`: what each notch place shows now, as a NotchContent raw value.
    static func notchShowsYAML(_ n: NotchShowsDebug) -> YAMLNode {
        .map([YAMLPair("left", .string(n.left.rawValue)), YAMLPair("right", .string(n.right.rawValue)),
              YAMLPair("strip", .string(n.strip.rawValue))])
    }

    /// `desk_pieces:` (item 59): each drawn piece's widget word, anchor, place in its anchor's
    /// stack (0 at the top) and size.
    static func deskPiecesYAML(_ pieces: [DeskPlacement]) -> YAMLNode {
        var order: [DeskAnchor: Int] = [:]
        let items: [YAMLNode] = pieces.map { p in
            let n = order[p.anchor, default: 0]
            order[p.anchor] = n + 1
            return .map([YAMLPair("piece", .string(p.widget)), YAMLPair("anchor", .string(p.anchor.rawValue)),
                         YAMLPair("order", .int(n)), YAMLPair("scale", .double(p.scale))])
        }
        return .list(items)
    }

    /// `desk_arrange:` (item 60): active, changed, the working layout string (null outside Arrange
    /// mode), click_through (`whole` or `drawn`), bar_visible (the floating bar is on screen) and
    /// hidden (the working layout's hidden piece keys, the Hidden strip; `[]` outside Arrange mode).
    static func deskArrangeYAML(_ a: DeskArrangeDebug) -> YAMLNode {
        .map([YAMLPair("active", .bool(a.active)), YAMLPair("changed", .bool(a.changed)),
              YAMLPair("working", a.working.map(YAMLNode.string) ?? .null),
              YAMLPair("click_through", .string(a.clickThrough)),
              YAMLPair("bar_visible", .bool(a.barVisible)),
              YAMLPair("hidden", .list(a.hidden.map(YAMLNode.string)))])
    }

    /// `notch_pill:` (issue #119): the switch, the override, shown, and the frame as `[x, y, w, h]`
    /// in whole points, top-left origin like `desk_frames`, or null.
    static func notchPillYAML(_ p: NotchPillDebug) -> YAMLNode {
        let frame: YAMLNode = p.frame.map { f in
            let rounded: [YAMLNode] = [f.minX, f.minY, f.width, f.height].map { .int(Int($0.rounded())) }
            return .list(rounded)
        } ?? .null
        return .map([YAMLPair("on", .bool(p.on)), YAMLPair("forced", .bool(p.forced)),
                     YAMLPair("shown", .bool(p.shown)), YAMLPair("frame", frame)])
    }

    /// `lock_line:` (#137): the switch, the composed line and its length.
    static func lockLineYAML(_ l: LockLineDebug) -> YAMLNode {
        .map([YAMLPair("on", .bool(l.on)), YAMLPair("helper", .string(l.helper)), YAMLPair("text", .string(l.text)),
              YAMLPair("length", .int(l.length))])
    }

    /// `drawers:`: the switch, the drawer count, files per drawer, the permission and two flags.
    static func drawersYAML(_ d: DrawersDebug) -> YAMLNode {
        .map([YAMLPair("on", .bool(d.on)), YAMLPair("drawers", .int(d.files.count)),
              YAMLPair("files", .list(d.files.map { YAMLNode.int($0) })),
              YAMLPair("permission", .string(d.permission)),
              YAMLPair("review_pending", .bool(d.reviewPending)), YAMLPair("journal_open", .bool(d.journalOpen))])
    }

    /// `setup:`: the ticks, the migration flag and whether the setup screen would open.
    static func setupYAML(_ d: SetupDebug) -> YAMLNode {
        .map([YAMLPair("desktop", .bool(d.desktop)), YAMLPair("drawers", .bool(d.drawers)),
              YAMLPair("usage", .bool(d.usage)), YAMLPair("migrated", .bool(d.migrated)),
              YAMLPair("pending", .bool(d.pending))])
    }

    /// `dock:` (item 56): side, auto-hide and the inset applied now.
    static func dockYAML(_ d: DockDebug) -> YAMLNode {
        .map([YAMLPair("side", .string(d.side.rawValue)), YAMLPair("autohide", .bool(d.autohide)),
              YAMLPair("inset", .int(d.inset))])
    }

    /// `data:` (item 44): the active account's choices, and `folder_linked` instead of the path.
    static func accountDataYAML(_ c: AccountDataChoices) -> YAMLNode {
        .map([YAMLPair("activity", .string(c.activity.rawValue)),
              YAMLPair("names", .string(c.names.rawValue)),
              YAMLPair("share", .string(c.share.rawValue)),
              YAMLPair("folder_linked", .bool(c.folder != nil))])
    }

    /// `local_activity:` (item 45): counts only.
    static func localActivityYAML(reading: Bool, events: Int) -> YAMLNode {
        .map([YAMLPair("reading", .bool(reading)), YAMLPair("events", .int(events))])
    }

    /// `usage_page:` (item 48): open and the tab, nothing it shows.
    static func usagePageYAML(open: Bool, tab: UsageTab) -> YAMLNode {
        .map([YAMLPair("open", .bool(open)), YAMLPair("tab", .string(tab.rawValue))])
    }

    /// `meter_history:` (item 37): the Meters tab's window, whether it overlays every account, and
    /// how many limit charts and lines it draws. Never a label or a reading.
    static func meterHistoryYAML(_ m: MeterHistoryDebug) -> YAMLNode {
        .map([YAMLPair("all", .bool(m.all)), YAMLPair("window", .string(m.window)),
              YAMLPair("rows", .int(m.rows)), YAMLPair("series", .int(m.series))])
    }

    /// `integrations:` (items 49 to 51): counts of folders, never a path.
    static func integrationsYAML(mcp: Int, statusline: Int, meters: Int = 0, hooks: Int = 0) -> YAMLNode {
        .map([YAMLPair("mcp_installed", .int(mcp)), YAMLPair("statusline_installed", .int(statusline)),
              YAMLPair("meters_installed", .int(meters)), YAMLPair("hooks_installed", .int(hooks))])
    }

    /// `pending_suggestions:` (items 54, 55, 2.36.0, 2.37.0): whether a suggestion from Claude waits, no content.
    static func pendingSuggestionsYAML(messages: Bool, theme: Bool, widget: Bool = false, desk: Bool = false) -> YAMLNode {
        .map([YAMLPair("messages", .bool(messages)), YAMLPair("theme", .bool(theme)), YAMLPair("widget", .bool(widget)),
              YAMLPair("desk", .bool(desk))])
    }

    /// `whats_new:` (item 57): versions, a count and two flags.
    static func whatsNewYAML(_ w: WhatsNewDebug) -> YAMLNode {
        .map([YAMLPair("last_seen", w.lastSeen.map(YAMLNode.string) ?? .null),
              YAMLPair("pending", .int(w.pending)), YAMLPair("open", .bool(w.open)),
              YAMLPair("hide_after_updates", .bool(w.hidden))])
    }

    /// `tour:` (item 61): flags and counts.
    static func tourYAML(_ t: TourDebug) -> YAMLNode {
        .map([YAMLPair("open", .bool(t.open)), YAMLPair("step", .int(t.step)),
              YAMLPair("steps_shown", .int(t.stepsShown)), YAMLPair("done", .bool(t.done)),
              YAMLPair("pending", .bool(t.pending))])
    }

    /// `watchers:` (item 66): a count, states, places and switches only.
    static func watchersYAML(_ w: WatchersDebug) -> YAMLNode {
        .map([YAMLPair("count", .int(w.count)),
              YAMLPair("states", .list(w.states.map { .string($0.rawValue) })),
              YAMLPair("placements", .list(w.placements.map(YAMLNode.string))),
              YAMLPair("agents", .bool(w.agents)), YAMLPair("background", .bool(w.background)),
              YAMLPair("intro", .bool(w.intro))])
    }

    /// `av_indicators:` (item 67): two booleans and a place.
    static func avIndicatorsYAML(_ a: AVIndicatorsDebug) -> YAMLNode {
        .map([YAMLPair("camera", .bool(a.camera)), YAMLPair("mic", .bool(a.mic)),
              YAMLPair("shown", .string(a.shown)), YAMLPair("place", .string(a.place))])
    }

    /// `hot_keys:` (slice 2): two switches and a count, then each one's keys, whether another
    /// app holds them, why its last keys were refused and the macOS shortcut (else the app menu
    /// item) on its keys, then the app menu check's switch and whether it is allowed (item 73).
    static func hotKeysYAML(_ h: HotKeysDebug) -> YAMLNode {
        .map([YAMLPair("join", .bool(h.join)), YAMLPair("settings", .bool(h.settings)),
              YAMLPair("registered", .int(h.registered)),
              YAMLPair("join_keys", .string(h.joinKeys)), YAMLPair("settings_keys", .string(h.settingsKeys)),
              YAMLPair("join_taken", .bool(h.joinTaken)), YAMLPair("settings_taken", .bool(h.settingsTaken)),
              YAMLPair("join_refusal", h.joinRefusal.map(YAMLNode.string) ?? .null),
              YAMLPair("settings_refusal", h.settingsRefusal.map(YAMLNode.string) ?? .null),
              YAMLPair("join_clash", h.joinClash.map(YAMLNode.string) ?? .null),
              YAMLPair("settings_clash", h.settingsClash.map(YAMLNode.string) ?? .null),
              YAMLPair("check_app_menus", .bool(h.checkAppMenus)), YAMLPair("app_menus_trusted", .bool(h.appMenusTrusted))])
    }

    /// `message_editor:` (item 69): the view, row counts and flags; `added` is only the smoke's own
    /// line from `message-editor add`.
    static func messageEditorYAML(_ m: MessageEditorDebug) -> YAMLNode {
        .map([YAMLPair("open", .bool(m.open)), YAMLPair("mode", .string(m.mode)), YAMLPair("rows", .int(m.rows)),
              YAMLPair("styled", .int(m.styled)), YAMLPair("raw", .int(m.raw)), YAMLPair("notes", .int(m.notes)),
              YAMLPair("unsaved", .bool(m.unsaved)), YAMLPair("today_special", .int(m.todaySpecial)), YAMLPair("added", m.added.map(YAMLNode.string) ?? .null)])
    }

    /// `mods_page:` (item 64): flags and counts only.
    static func modsPageYAML(_ m: ModsPageDebug) -> YAMLNode {
        .map([YAMLPair("open", .bool(m.open)), YAMLPair("loaded", .bool(m.loaded)),
              YAMLPair("folders", .int(m.counts.folders)), YAMLPair("mods", .int(m.counts.mods)),
              YAMLPair("plugins", .int(m.counts.plugins)), YAMLPair("enabled", .int(m.counts.on)),
              YAMLPair("missing", .int(m.counts.missing)), YAMLPair("checked", .int(m.checked)),
              YAMLPair("cli", .bool(m.cli))])
    }

    /// `mods_config:` (item 71, slice 1): the tab and counts only.
    static func modsConfigYAML(_ m: ModsConfigDebug) -> YAMLNode {
        .map([YAMLPair("tab", .string(m.tab)), YAMLPair("seats", .int(m.seats)),
              YAMLPair("cards", .int(m.counts.cards)), YAMLPair("available", .int(m.counts.available)),
              YAMLPair("needs_look", .int(m.counts.needsLook)), YAMLPair("duplicates", .int(m.counts.duplicates)),
              YAMLPair("work_only", .int(m.counts.workOnly)), YAMLPair("shown", .int(m.shown)),
              YAMLPair("selected", .int(m.selected)), YAMLPair("by_seat", .list(m.bySeat.map(seatCountsYAML))),
              YAMLPair("groups", .map(zip(CatalogGroup.allCases, m.counts.groups + Array(repeating: 0, count: CatalogGroup.allCases.count)).map {
                  YAMLPair($0.0.rawValue, .int($0.1))
              })),
              YAMLPair("loads", .list(m.loads.map(sessionLoadYAML))),
              YAMLPair("compare", .list(m.compare.map { .int($0) }))])
    }

    /// One seat's session load (slice 1c): counts and estimates, never a name.
    static func sessionLoadYAML(_ l: SessionLoad) -> YAMLNode {
        .map([YAMLPair("listed", .int(l.listed)), YAMLPair("name_only", .int(l.nameOnly)), YAMLPair("hidden", .int(l.hidden)),
              YAMLPair("agents", .int(l.agents)), YAMLPair("mcp", .int(l.mcpServers)),
              YAMLPair("listing_tokens", .int(l.listingTokens)), YAMLPair("agent_tokens", .int(l.agentTokens)),
              YAMLPair("over_budget", .bool(l.overBudget)), YAMLPair("sources", .int(l.sources.count))])
    }

    /// One seat's counts on By Seat (slice 1b): numbers and flags, never a name or a value.
    static func seatCountsYAML(_ c: SeatCounts) -> YAMLNode {
        .map([YAMLPair("settings", .int(c.settings)), YAMLPair("warnings", .int(c.warnings)),
              YAMLPair("unreadable", .bool(c.unreadable)), YAMLPair("instructions", .int(c.instructions)),
              YAMLPair("extensions", .int(c.extensions)), YAMLPair("parity", .int(c.parity)), YAMLPair("hooks", .int(c.hooks)),
              YAMLPair("mcp", .int(c.mcp)), YAMLPair("history_warning", .bool(c.historyWarning)),
              YAMLPair("leftovers", .int(c.leftovers)), YAMLPair("drift", .int(c.drift)), YAMLPair("running", .bool(c.running))])
    }

    /// `reset_dry_run:` (slice 5): what Reset would remove, step kinds and counts in run order;
    /// `touched` is always false, since the dry run runs no step.
    static func resetDryRunYAML(_ r: Reset.Report) -> YAMLNode {
        let steps: [YAMLNode] = r.rows.map { row in
            .object([("part", .string(row.part)), ("kind", .string(row.kind)), ("count", .int(row.count))])
        }
        return .object([("touched", .bool(false)), ("folders", .int(r.folders)), ("steps", .list(steps))])
    }

    /// `vault:` (item 46): flags and a count only.
    static func vaultYAML(_ v: VaultState) -> YAMLNode {
        .map([YAMLPair("recording", .bool(v.recording)), YAMLPair("months", .int(v.months)),
              YAMLPair("last_ingest_ok", .bool(v.lastIngestOK))])
    }

    /// `demo:` (slice 4): whether demo mode is on and what it fills, never a label or a number.
    static func demoYAML(_ d: DemoDebug) -> YAMLNode {
        .map([YAMLPair("active", .bool(d.on)), YAMLPair("widget_tiers", .int(d.widgetTiers)),
              YAMLPair("desk_line", .bool(d.deskLine)), YAMLPair("notch_meters", .bool(d.notchMeters)),
              YAMLPair("accounts", .int(d.accounts)), YAMLPair("usage_rows", .int(d.usageRows))])
    }

    static func yaml(_ s: DebugStateInput) -> YAMLNode {
        // Built in typed steps: one literal holding the whole map is more than Swift 6.0 and 6.1
        // will type-check in reasonable time.
        let meters: [YAMLNode] = s.meters.map(meter)
        let menu: [YAMLNode] = s.menu.map(menuGroup)
        var pairs: [(String, YAMLNode?)] = []
        pairs.append(("desk_enabled", .bool(s.deskEnabled)))
        pairs.append(("desk_running", .bool(s.deskRunning)))
        pairs.append(("layout", s.layout.map(YAMLNode.string) ?? .null))
        pairs.append(("desk_pieces", deskPiecesYAML(s.deskPieces)))
        pairs.append(("companion", CompanionDebug.yaml(s.companion)))
        pairs.append(("widgets", WidgetsDebug.yaml(s.widgets)))
        pairs.append(("launcher", LauncherDebug.yaml(s.launcher)))
        pairs.append(("desk_arrange", deskArrangeYAML(s.deskArrange)))
        pairs.append(("desk", DeskLookDebug.yaml(s.deskLook)))
        pairs.append(("notch", .bool(s.notch)))
        pairs.append(("has_notch", .bool(s.hasNotch)))
        pairs.append(("notch_pill", notchPillYAML(s.notchPill)))
        pairs.append(("notch_left", .string(s.notchLeft.rawValue)))
        pairs.append(("notch_right", .string(s.notchRight.rawValue)))
        pairs.append(("notch_strip", .string(s.notchStrip.rawValue)))
        pairs.append(("camera_in_use", .bool(s.cameraInUse)))
        pairs.append(("camera_light", .bool(s.cameraLight)))
        pairs.append(("now_playing", nowPlayingYAML(s.nowPlaying)))
        pairs.append(("now_playing_idle", .string(s.nowPlayingIdle.rawValue)))
        pairs.append(("notch_shows", notchShowsYAML(s.notchShows)))
        pairs.append(("widget_visible", .bool(s.widgetVisible)))
        pairs.append(("widget_visibility", .string(s.widgetVisibility.rawValue)))
        pairs.append(("menu_bar", .string(s.menuBar.rawValue)))
        pairs.append(("menu_bar_item", .string(s.menuBarItemHidden ? "hidden" : "shown")))
        pairs.append(("settings_open", .bool(s.settingsOpen)))
        let section: YAMLNode = s.settingsSection.map { .string($0.rawValue) } ?? .null
        pairs.append(("settings_section", section))
        pairs.append(("settings_anchor", s.settingsAnchor.map(YAMLNode.string) ?? .null))
        pairs.append(("settings_anchor_visible", s.settingsAnchorVisible.map(YAMLNode.bool) ?? .null))
        pairs.append(("usage_page", usagePageYAML(open: s.usagePageOpen, tab: s.usageTab)))
        pairs.append(("meters", .list(meters)))
        let widgetWarnings: [YAMLNode] = s.widgetWarnings.map { .string($0.rawValue) }
        pairs.append(("widget_warnings", .list(widgetWarnings)))
        let hiddenLimits: [YAMLNode] = s.hiddenLimits.map { .string($0.rawValue) }
        pairs.append(("hidden_limits", .list(hiddenLimits)))
        let temporaryLimits: [YAMLNode] = s.temporaryLimits.map { .string($0.rawValue) }
        pairs.append(("temporary_limits", .list(temporaryLimits)))
        let silencedLimits: [YAMLNode] = s.silencedLimits.map { .string($0.rawValue) }
        pairs.append(("silenced_limits", .list(silencedLimits)))
        pairs.append(("meetings_count", .int(s.meetingsCount)))
        let frames: [YAMLNode] = s.deskFrames.map(deskFrame)
        pairs.append(("desk_frames", .list(frames)))
        pairs.append(("desk_frames_ok", .bool(s.deskFramesProblem == nil)))
        pairs.append(("desk_frames_problem", s.deskFramesProblem.map(YAMLNode.string) ?? .null))
        pairs.append(("desk_piece_clicks", .bool(s.deskPieceClicks)))
        pairs.append(("desk_plate", .bool(s.deskPlate)))
        pairs.append(("desk_under_icons", .bool(s.deskUnderIcons)))
        pairs.append(("oled_care", .bool(s.oledCare)))
        pairs.append(("dock", dockYAML(s.dock)))
        pairs.append(("alerts", alerts(s.alerts)))
        let fetched: YAMLNode = s.lastFetch.map { .string(ISO8601.stamp($0, fractional: false)) } ?? .null
        pairs.append(("last_fetch", fetched))
        pairs.append(("active_tool", s.activeTool.map(YAMLNode.string) ?? .null))
        pairs.append(("pacing_pinned", .bool(s.pacingPinned)))
        pairs.append(("pulse_count", .int(s.pulseCount)))
        pairs.append(("glow_count", .int(s.glowCount)))
        pairs.append(("glow_shape", .string(s.glowShape.rawValue)))
        pairs.append(("glow_alerts", .bool(s.glowSwitches.alerts)))
        pairs.append(("glow_meetings", .bool(s.glowSwitches.meetings)))
        pairs.append(("glow_camera", .bool(s.glowSwitches.camera)))
        pairs.append(("glow_claude_waiting", .bool(s.glowSwitches.claudeWaiting)))
        pairs.append(("glow_claude_done", .bool(s.glowSwitches.claudeDone)))
        pairs.append(("theme", .string(s.theme)))
        pairs.append(("menu", .list(menu)))
        pairs.append(("menu_submenus", .list(s.menuSubmenus.map(YAMLNode.string))))
        pairs.append(("credentials_store", .string(s.credentialsStore.rawValue)))
        pairs.append(("account_ref", s.accountRef.map(YAMLNode.string) ?? .null))
        pairs.append(("accounts_count", .int(s.accountsCount)))
        pairs.append(("plan", s.plan.map(YAMLNode.string) ?? .null))
        pairs.append(("history_days", .int(s.historyDays)))
        pairs.append(("data", accountDataYAML(s.accountData)))
        pairs.append(("local_activity", localActivityYAML(reading: s.localActivityReading,
                                                          events: s.localActivityEvents)))
        pairs.append(("vault", vaultYAML(s.vault)))
        pairs.append(("integrations", integrationsYAML(mcp: s.mcpInstalled, statusline: s.statuslineInstalled,
                                                                meters: s.metersInstalled, hooks: s.hooksInstalled)))
        pairs.append(("pending_suggestions", pendingSuggestionsYAML(messages: s.pendingMessages, theme: s.pendingTheme, widget: s.pendingWidget, desk: s.pendingDeskDesign)))
        pairs.append(("follow", .bool(s.follow)))
        pairs.append(("follow_paused", .bool(s.followPaused)))
        pairs.append(("snapshots", .int(s.seatSnapshots)))
        pairs.append(("seats", .int(s.seats)))
        pairs.append(("version", .string(s.version)))
        pairs.append(("build", .string(s.build)))
        pairs.append(("whats_new", whatsNewYAML(s.whatsNew)))
        pairs.append(("tour", tourYAML(s.tour)))
        pairs.append(("watchers", watchersYAML(s.watchers)))
        pairs.append(("av_indicators", avIndicatorsYAML(s.avIndicators)))
        // Item 68: which preview card the open Settings section shows (SettingsPreviewKind).
        pairs.append(("settings_preview", s.settingsPreview.map { .string($0.rawValue) } ?? .null))
        pairs.append(("settings_preview_folded", s.settingsPreviewFolded.map(YAMLNode.bool) ?? .null))
        pairs.append(("mods_page", modsPageYAML(s.modsPage)))
        pairs.append(("mods_config", modsConfigYAML(s.modsConfig)))
        pairs.append(("message_editor", messageEditorYAML(s.messageEditor)))
        pairs.append(("hot_keys", hotKeysYAML(s.hotKeys)))
        pairs.append(("meter_history", meterHistoryYAML(s.meterHistory)))
        pairs.append(("lock_line", lockLineYAML(s.lockLine)))
        pairs.append(("just_the_desk", .bool(s.justTheDesk)))
        pairs.append(("demo", demoYAML(s.demo)))
        pairs.append(("drawers", drawersYAML(s.drawers)))
        pairs.append(("setup", setupYAML(s.setup)))
        pairs.append(("reset_dry_run", s.resetDryRun.map(resetDryRunYAML) ?? .null))
        pairs.append(("sources", sourcesYAML(s.sources)))
        pairs.append(("codex", codexYAML(s.codex)))
        pairs.append(("widget_sources", widgetSourcesYAML(s.widgetSources)))
        pairs.append(("menu_bar_display", menuBarDisplayYAML(s.menuBarDisplay)))
        pairs.append(("footer", .string(s.footer)))
        pairs.append(("vault_agents", vaultAgentsYAML(s.vaultAgents)))
        pairs.append(("agent_notifications", agentNotificationsYAML(s.agentNotifications)))
        pairs.append(("turn_cards", turnCardsYAML(s.turnCards)))
        pairs.append(("agent_watch", agentWatchYAML(s.agentWatch)))
        return .object(pairs)
    }
    
    private static func meter(_ m: DeskMeterRow) -> YAMLNode {
        let pace: YAMLNode = m.pace.map(YAMLNode.double) ?? .null
        return .object([
            ("tier", .string(m.tier.rawValue)),
            ("label", .string(m.label)),
            ("percent", .int(m.percent)),
            ("fill", .double(m.fill)),
            ("pace", pace),
            ("reset", .string(m.reset)),
            ("warning", .bool(m.warning)),
        ])
    }
    
    /// One Desk element: kind, key (a tier or a row index, never a title or a label), whether it
    /// takes clicks, and its frame in whole points, `[x, y, w, h]` from the Desk window's top left.
    private static func deskFrame(_ e: DeskElement) -> YAMLNode {
        let f = e.frame
        let rounded: [YAMLNode] = [f.minX, f.minY, f.width, f.height].map { .int(Int($0.rounded())) }
        return .object([
            ("kind", .string(e.kind.rawValue)),
            ("key", e.key.map(YAMLNode.string)),
            ("clickable", .bool(e.clickable)),
            ("frame", .list(rounded)),
        ])
    }

    private static func menuGroup(_ group: MenuGroup) -> YAMLNode {
        let items: [YAMLNode] = group.entries.map { e in
            .object([("title", .string(e.title)), ("checked", .bool(e.checked))])
        }
        return .object([("header", group.header.map(YAMLNode.string)), ("items", .list(items))])
    }
    
    static func alerts(_ a: AlertSettings) -> YAMLNode {
        .object([
            ("enabled", .bool(a.enabled)),
            ("session_line", .double(a.sessionLine)),
            ("weekly_line", .double(a.weeklyLine)),
            ("session_full", .bool(a.sessionFull)),
            ("session_reset", .bool(a.sessionReset)),
            ("weekly_reset", .bool(a.weeklyReset)),
            ("pace", .bool(a.pace)),
            ("delivery", .string(a.delivery.rawValue)),
            ("quiet_enabled", .bool(a.quietEnabled)),
            ("quiet_start", .int(a.quietStart)),
            ("quiet_end", .int(a.quietEnd)),
            ("sound", .string(a.sound)),
        ])
    }
}

/// One accessibility element as tree.yaml lists it.
struct DebugTreeNode: Equatable {
    var role: String?
    var subrole: String?
    var label: String?
    var value: YAMLNode?
    var enabled = true
    /// Screen points, top-left origin.
    var frame: CGRect = .zero
    var children: [DebugTreeNode] = []

    var yaml: YAMLNode {
        .object([
            ("role", .text(role)),
            ("subrole", .text(subrole)),
            ("label", .text(label)),
            ("value", value),
            ("enabled", .bool(enabled)),
            ("frame", .rect(frame)),
            ("children", children.isEmpty ? nil : .list(children.map(\.yaml))),
        ])
    }
}

/// One window in tree.yaml.
struct DebugWindowEntry: Equatable {
    /// widget, desk, notch, camera, settings, sheet or window, made unique ("sheet-2").
    var name: String
    /// The window number, which is also its CGWindowID: `screencapture -l` takes it.
    var windowID: Int
    var title: String?
    var frame: CGRect
    var visible: Bool
    var tree: [DebugTreeNode]

    var yaml: YAMLNode {
        .object([
            ("window", .string(name)),
            ("window_id", .int(windowID)),
            ("title", .text(title)),
            ("frame", .rect(frame)),
            ("visible", .bool(visible)),
            ("tree", .list(tree.map(\.yaml))),
        ])
    }
}

enum DebugTree {
    /// Hard limits on the walk, so a runaway hierarchy cannot stall the app.
    static let maxDepth = 40
    static let maxNodes = 4000

    /// AppKit screen coordinates (bottom-left origin on the primary screen) to top-left ones.
    /// A Vision bounding box (normalized, bottom-left origin) inside a content area given in
    /// screen points with a top-left origin, as a screen rect with a top-left origin.
    static func screenRect(normalized box: CGRect, in area: CGRect) -> CGRect {
        CGRect(x: area.minX + box.minX * area.width,
               y: area.minY + (1 - box.maxY) * area.height,
               width: box.width * area.width,
               height: box.height * area.height)
    }

    static func topLeft(_ r: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    /// Window kinds made unique in order: the first keeps its name, later ones get -2, -3.
    static func uniqueNames(_ kinds: [String]) -> [String] {
        var seen: [String: Int] = [:]
        return kinds.map { kind in
            seen[kind, default: 0] += 1
            let n = seen[kind]!
            return n == 1 ? kind : "\(kind)-\(n)"
        }
    }

    /// An accessibility value as YAML: booleans and numbers as numbers (a switch reads 1 or 0),
    /// text as a string, nil for nothing or anything else.
    static func value(_ any: Any?) -> YAMLNode? {
        switch any {
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return .int(n.boolValue ? 1 : 0) }
            let d = n.doubleValue
            return d == d.rounded() && abs(d) < 1e15 ? .int(n.intValue) : .double(d)
        case let s as String: return .text(s)
        case let a as NSAttributedString: return .text(a.string)
        default: return nil
        }
    }
}

/// state.yaml's `meter_history:` (item 37).
struct MeterHistoryDebug: Equatable {
    var all = false
    var window = MeterHistoryChart.Window.week.rawValue
    var rows = 0
    var series = 0
}

/// state.yaml's `widgets:` (spec 20): the installed packs as ids, kinds and sources, the companion's saved pick and the
/// pack it draws, and the last "Install widget from file..." sentence. The sentence carries the pack's name, which
/// is the user's own for a real file: read it, never paste a snapshot of a real Mac.
struct WidgetsDebug: Equatable {
    struct Pack: Equatable {
        var id: String
        var kind: String
        /// `catalog`, `local` or `claude` (WidgetSource).
        var source: String
    }

    var installed: [Pack] = []
    /// The saved pick (`deskCompanionPack`), nil when never chosen.
    var companionPick: String?
    /// The sprite the companion draws now, nil with no sprite installed.
    var companionActive: String?
    /// WidgetsModel.fileInstallStatus, nil before one and after the panel opens.
    var fileInstall: String?

    @MainActor
    static func make(_ model: WidgetsModel) -> WidgetsDebug {
        let kinds = Dictionary(model.installed.map { ($0.id, $0.kind) }, uniquingKeysWith: { a, _ in a })
        let packs = model.store.load().packs.map { Pack(id: $0.id, kind: kinds[$0.id] ?? "unknown", source: $0.source.rawValue) }
        return WidgetsDebug(installed: packs, companionPick: model.companion.pack,
                            companionActive: model.activeCompanion, fileInstall: model.fileInstallStatus)
    }

    static func yaml(_ w: WidgetsDebug) -> YAMLNode {
        func opt(_ s: String?) -> YAMLNode { s.map(YAMLNode.string) ?? .null }
        let packs: [YAMLNode] = w.installed.map {
            .map([YAMLPair("id", .string($0.id)), YAMLPair("kind", .string($0.kind)), YAMLPair("source", .string($0.source))])
        }
        return .map([YAMLPair("installed", .list(packs)), YAMLPair("companion_pick", opt(w.companionPick)),
                     YAMLPair("companion_active", opt(w.companionActive)), YAMLPair("file_install", opt(w.fileInstall))])
    }
}
