import Foundation
import CoreGraphics

/// Settings v2, item 72, slice 3: reach. Every section of every page has an anchor, a page-local
/// id that `sanduhr://settings/<page>#<anchor>`, the smoke hook's `settings <page> <anchor>`, every
/// "<Page> Settings…" button that names a section and the sidebar search open the page at. The
/// views mark each one with `.settingsAnchor(_:)` (SettingsReach.swift).

/// One searchable place in Settings: a page (anchor nil), a section or a control.
struct SettingsEntry: Equatable {
    let title: String
    let page: SettingsSection
    /// The section or control it opens at, nil for the page's top.
    let anchor: String?
    /// Other words a person might type for it ("percent" for Menu Bar Shows).
    var synonyms: [String] = []
    /// Folded under the page's Advanced disclosure: opening it opens the disclosure.
    var advanced = false
}

/// The anchors, page by page. Ids are page-local: "glow" on Notch is not "glow" on Watchers.
enum SettingsAnchor {
    // General
    static let surfaces = "surfaces"
    /// General, the Set up Sanduhr… button at the top.
    static let setup = "setup"
    static let menuBarShows = "menu-bar-shows"
    static let menuBarItem = "menu-bar-item"
    static let meetingsMenu = "meetings-menu"
    static let startup = "startup"
    static let shortcuts = "shortcuts"
    static let quit = "quit"
    // Accounts
    static let accounts = "accounts"
    /// Accounts, the selected account's Data section.
    static let data = "data"
    // Alerts
    static let notifications = "notifications"
    static let quietHours = "quiet-hours"
    static let signInReminder = "sign-in-reminder"
    /// Alerts, Each limit (was the Meters page, raw value `deskMeters`).
    static let eachLimit = "each-limit"
    // Notifications
    static let notifyAgents = "agents"
    static let notifyWhere = "where-it-shows"
    static let notifyWhen = "when"
    static let notifyIdle = "idle-reminder"
    static let notifyTry = "try-it"
    // Privacy
    static let streamer = "streamer"
    static let cannotHide = "cannot-hide"
    static let showRealName = "show-real-name"
    static let shuffle = "shuffle"
    static let network = "network"
    static let agentsCanChange = "agents-can-change"
    // Desk
    static let desk = "desk"
    /// Desk Layout, the Looks gallery at the top of the page (2.49). Now Playing has its own `looks`.
    static let deskLooks = "desk-looks"
    /// Desk Layout, the saved designs list under the Looks gallery.
    static let deskDesigns = "desk-designs"
    static let arrange = "arrange"
    static let pieces = "pieces"
    /// The Companion's row under Where each piece sits (not searchable: Settings, Widgets links to it).
    static let companionPlace = "companion-place"
    static let slant = "slant"
    static let meterStyle = "meter-style"
    static let order = "order"
    static let clicks = "clicks"
    static let oled = "oled"
    static let margins = "margins"
    // Desk Look
    static let fonts = "fonts"
    static let sizes = "sizes"
    static let colors = "colors"
    static let hex = "hex"
    // Message
    static let editor = "editor"
    static let rotation = "rotation"
    static let askClaude = "ask-claude"
    /// The row Add Line just put in, its editor open (not searchable: it exists only after an add).
    static let newLine = "new-line"
    // Notch
    static let notch = "notch"
    static let text = "text"
    static let glow = "glow"
    static let cameraMic = "camera-mic"
    static let cameraLight = "camera-light"
    static let size = "size"
    static let textColor = "text-color"
    // Drawers
    static let drawersSwitch = "drawers-switch"
    static let drawersRules = "drawers-rules"
    static let drawersView = "drawers-view"
    static let drawersLook = "drawers-look"
    static let drawersRuns = "drawers-runs"
    // Lock Screen
    static let lockLine = "lock-line"
    // Widgets
    static let catalog = "catalog"
    static let installedWidgets = "installed"
    static let companion = "companion"
    static let ownArt = "own-art"
    static let newSprite = "new-sprite"
    // Launcher
    static let deskLauncher = "desk-launcher"
    // Now Playing
    static let source = "source"
    static let show = "show"
    static let looks = "looks"
    static let bars = "bars"
    static let idle = "idle"
    static let apps = "apps"
    static let fallback = "fallback"
    // Weather
    static let weatherPlace = "weather-place"
    static let weatherCredit = "weather-credit"
    // Watchers
    static let switches = "switches"
    static let whereTheyShow = "where"
    static let ciRunners = "ci-runners"
    static let abovePrompt = "above-prompt"
    // Claude Code
    static let python = "python"
    static let folders = "folders"
    /// Claude Code, the line under the folders that links to where the notch glow is switched on.
    static let glowHint = "glow-hint"
    // Mods & Config
    /// Sanduhr's own mod, Meters above the prompt, at the top (its one home since 2026-10-08).
    static let metersMod = "meters"
    static let inventory = "inventory"
    /// Mods & Config, the "What a new session starts with" card above the tabs.
    static let sessionLoad = "session-load"
    // Widget
    /// Widget, Pacing calculators (was the Pacing & Focus page, raw value `pacing`).
    static let pacing = "pacing"
    static let font = "font"
    // Themes
    static let gallery = "gallery"
    static let ownThemes = "own"
    static let claudeThemes = "claude"
    // Updates
    static let check = "check"
    static let automatic = "automatic"
    // About
    static let about = "about"
    static let links = "links"
    static let notices = "notices"
    static let reset = "reset"
    /// Every Advanced disclosure's own row.
    static let advanced = "advanced"

    /// Every anchor in sidebar order, page by page, with its title and synonyms.
    static let all: [SettingsEntry] = general + accountsAndAlerts + notificationsPages + privacyPages + deskPages + notchPages + lockScreenPages + drawersPages + widgetsPages + launcherPages + claudeCodePages + widgetAndHelp

    private static let general: [SettingsEntry] = [
        SettingsEntry(title: SetupCopy.menuItem, page: .general, anchor: setup,
                      synonyms: ["Set up Sanduhr", "choose what Sanduhr shows", "first run", "welcome", "A nicer desktop",
                                 "Tidy my files", "Track my AI usage", "usage off", "turn off usage", "just the desk", "without a Claude account"]),
        SettingsEntry(title: "Surfaces", page: .general, anchor: surfaces, synonyms: ["status", "desk on", "notch on"]),
        SettingsEntry(title: "Menu bar", page: .general, anchor: menuBarShows),
        SettingsEntry(title: SettingsNames.menuBarShows, page: .general, anchor: menuBarShows,
                      synonyms: ["percent", "hourglass", "rotate", "session", "weekly"]),
        SettingsEntry(title: SettingsNames.showMenuBarItem, page: .general, anchor: menuBarItem,
                      synonyms: ["hide", "menu bar icon", "status item", "hourglass"]),
        SettingsEntry(title: SettingsNames.meetingsMenu, page: .general, anchor: meetingsMenu, synonyms: ["calendar", "join"]),
        SettingsEntry(title: "Startup", page: .general, anchor: startup, synonyms: ["Open Sanduhr at login", "login", "launch"]),
        SettingsEntry(title: "Shortcuts", page: .general, anchor: shortcuts,
                      synonyms: ["Option+S", "Option+J", "⌥S", "⌥J", "hotkey", "keyboard", "shortcut", "record", "keys",
                                 "Accessibility", "app menus"]),
        SettingsEntry(title: "Quit Sanduhr Desk", page: .general, anchor: quit, synonyms: ["quit", "exit"]),
    ]

    private static let accountsAndAlerts: [SettingsEntry] = [
        SettingsEntry(title: "Accounts", page: .credentials, anchor: accounts,
                      synonyms: ["sign in", "session key", "sessionKey", "cf_clearance", "cookie", "add account", "rename",
                                 "sign out", "remove account", "make active", "follow"]),
        SettingsEntry(title: "Data", page: .credentials, anchor: data,
                      synonyms: ["meter history", "Claude Code activity", "project names", "Share with your agents",
                                 "work account", "erase", "privacy", "Claude Code folder", "link folder",
                                 "per-seat meters", "seat"]),
        SettingsEntry(title: "Notifications", page: .alerts, anchor: notifications,
                      synonyms: ["alert", "banner", "threshold", "Where alerts show", "sound", "Send a Test"]),
        SettingsEntry(title: "Quiet hours", page: .alerts, anchor: quietHours, synonyms: ["do not disturb", "night"]),
        SettingsEntry(title: "Sign-in reminders", page: .alerts, anchor: signInReminder,
                      synonyms: [SignInReminder.title, "sign in", "signed out", "without Claude"]),
        SettingsEntry(title: "Each limit", page: .alerts, anchor: eachLimit,
                      synonyms: ["Warn when nearly full", "red", "temporary limit", "Show this limit", "hide limit", "meters"]),
    ]

    private static let notificationsPages: [SettingsEntry] = [
        SettingsEntry(title: NotificationsPageCopy.agentsHeader, page: .notifications, anchor: notifyAgents,
                      synonyms: ["Claude Code", "Codex", "Antigravity", "hook", "Update", "Sources", "agent"]),
        SettingsEntry(title: NotificationsPageCopy.showHeader, page: .notifications, anchor: notifyWhere,
                      synonyms: [NotificationsPageCopy.banner, NotificationsPageCopy.glowFinished,
                                 NotificationsPageCopy.glowWaiting, NotificationsPageCopy.card, "notification", "banner",
                                 "glow", "card", "Desk", "permission", "System Settings"]),
        SettingsEntry(title: NotificationsPageCopy.threshold, page: .notifications, anchor: notifyWhen,
                      synonyms: ["threshold", "Every turn", "long turn", "minute", NotificationsPageCopy.skipInFront,
                                 "terminal", "in front", "quiet hours"]),
        // Titled short, and without the word "prompt" in its synonyms: a search for "prompt" belongs to Claude Code.
        SettingsEntry(title: "Idle reminder", page: .notifications, anchor: notifyIdle,
                      synonyms: ["Remind me when Claude Code has waited a minute", "idle", "waiting", "reminder"]),
        SettingsEntry(title: NotificationsPageCopy.tryIt, page: .notifications, anchor: notifyTry,
                      synonyms: ["sample", "test", "preview"]),
    ]

    private static let privacyPages: [SettingsEntry] = [
        SettingsEntry(title: SettingsNames.streamerMode, page: .privacy, anchor: streamer,
                      synonyms: ["streamer", "privacy", "obs", "stream", "screen share", "screen sharing", "recording", "hide names",
                                 "codename", "demo", "eye-slash"]),
        // Titled "Not covered": the heading's own word "hide" would outrank General's hourglass for a search of "hide".
        SettingsEntry(title: "Not covered", page: .privacy, anchor: cannotHide,
                      synonyms: [PrivacyCopy.cannotHideTitle, "cannot hide", "leaks", "MCP", "exports", "CSV", "Claude Code screen"]),
        SettingsEntry(title: PrivacyCopy.showRealNameTitle, page: .privacy, anchor: showRealName,
                      synonyms: ["codename", "codenames", "allowlist", "Rename", "Rename…", "named by you", "real name"]),
        SettingsEntry(title: PrivacyCopy.shuffleButton, page: .privacy, anchor: shuffle,
                      synonyms: ["shuffle", "new codenames", "redraw", "draw again"]),
        SettingsEntry(title: PrivacyNetworkSection.title, page: .privacy, anchor: network,
                      synonyms: ["network", "leaves", "sends", "hosts", "internet", "analytics", "privacy policy"]),
        SettingsEntry(title: PrivacyAgentsSection.title, page: .privacy, anchor: agentsCanChange,
                      synonyms: ["agents", "Claude", "MCP", "tools", "propose", "let Claude change", "consent", "switch"]),
    ]

    private static let deskPages: [SettingsEntry] = [
        SettingsEntry(title: "Looks", page: .deskLayout, anchor: deskLooks,
                      synonyms: ["presets", "styles", "gallery", "ready-made", "ready made"]),
        SettingsEntry(title: DeskDesignsCopy.title, page: .deskLayout, anchor: deskDesigns,
                      synonyms: ["saved designs", "design", "Claude design", "switch to", "rename design", "pin", "unpin", "delete design", "library", "save this desk"]),
        SettingsEntry(title: SettingsNames.deskSwitch, page: .deskLayout, anchor: desk, synonyms: ["turn on", "desktop"]),
        SettingsEntry(title: "Arrange Desk…", page: .deskLayout, anchor: arrange, synonyms: ["drag", "move", "arrange"]),
        SettingsEntry(title: "Where each piece sits", page: .deskLayout, anchor: pieces,
                      synonyms: ["corner", "position", "place", "hidden", "clock", "meetings", "Read today's meetings",
                                 "system", "CPU", "RAM", "memory", "disk", "telemetry", "weather",
                                 "display", "displays", "monitor", "screen", "second screen"]),
        SettingsEntry(title: DeskSlant.title, page: .deskLayout, anchor: slant,
                      synonyms: ["tilt", "fold", "lean", "angle", "skew", "degrees", "straight"]),
        SettingsEntry(title: "Meter style", page: .deskLayout, anchor: meterStyle,
                      synonyms: ["style", "slim", "ring", "rings", "gauge", "ticks", "bars", "bar", "meters", "claude line", "compact", "oled", "system"]),
        SettingsEntry(title: "Order", page: .deskLayout, anchor: order, synonyms: ["stack", "reorder"]),
        SettingsEntry(title: "Clicks", page: .deskLayout, anchor: clicks, synonyms: [DeskPieceClicks.title, "click", DeskLayer.title, "under desktop icons", "bottom", "behind files"]),
        SettingsEntry(title: SettingsNames.oledCareSwitch, page: .deskLayout, anchor: oled,
                      synonyms: ["oled", "burn-in", "burn in", "burnin", "drift", "dim", "idle", "away", "screen", "pixels",
                                 "white", "image retention", "off by default"]),
        SettingsEntry(title: "Margins", page: .deskLayout, anchor: margins, synonyms: ["padding", "edge", "inset"], advanced: true),
        SettingsEntry(title: "Fonts", page: .deskLook, anchor: fonts, synonyms: ["Desk font", "Message font", "typeface"]),
        SettingsEntry(title: "Sizes", page: .deskLook, anchor: sizes, synonyms: ["clock size", "message size"]),
        SettingsEntry(title: "Colors", page: .deskLook, anchor: colors,
                      synonyms: ["color", "gradient", "preset", "Glow around the message", DeskInkShadow.title,
                                 DeskPlate.title, DeskGlowSwitches.title, DeskGlowSwitches.strengthTitle, "neon", "glow"]),
        SettingsEntry(title: "Hex colors", page: .deskLook, anchor: hex, synonyms: ["hex", "custom color"], advanced: true),
        SettingsEntry(title: "Add Line", page: .message, anchor: editor,
                      synonyms: ["new line", "List", "Text", "Save", "Revert", "messages.txt"]),
        SettingsEntry(title: "Rotation", page: .message, anchor: rotation,
                      synonyms: ["Change the line", "hourly", "Mix every-day lines", "On special days"]),
        SettingsEntry(title: "Ask Claude", page: .message, anchor: askClaude, synonyms: ["suggest", "Let Claude change the messages"]),
    ]

    private static let lockScreenPages: [SettingsEntry] = [
        SettingsEntry(title: "Show a line on the lock screen", page: .lockScreen, anchor: lockLine,
                      synonyms: ["lock screen", "login window", "loginwindow", "locked", "prefix", "Claude usage",
                                 "Reset time", "Watchers waiting for you"]),
    ]

    private static let drawersPages: [SettingsEntry] = [
        SettingsEntry(title: "Drawers", page: .drawers, anchor: drawersSwitch,
                      synonyms: ["desktop", "sort", "sort my desktop", "folders", "Put files back", "Drawers folder", "uninstall"]),
        SettingsEntry(title: "Sorting rules", page: .drawers, anchor: drawersRules,
                      synonyms: ["rules", "Older files", "days", "custom rule", "name contains", "starts with", "reorder"]),
        SettingsEntry(title: "Folders to look at", page: .drawers, anchor: drawersView,
                      synonyms: ["view drawer", "add a folder", "hidden drawers", "show a drawer", "unhide"]),
        SettingsEntry(title: "How drawers look", page: .drawers, anchor: drawersLook,
                      synonyms: ["Solid", "Glass", "Outline", "Bare", "opacity", "Tidy", "corner", "direction"]),
        SettingsEntry(title: "Recent runs", page: .drawers, anchor: drawersRuns, synonyms: ["undo", "history", "journal"]),
    ]

    private static let widgetsPages: [SettingsEntry] = [
        SettingsEntry(title: "Widget catalog", page: .widgets, anchor: catalog,
                      synonyms: ["install", "update", "download", "sprites", "palettes", "fonts", "packs",
                                 "Check the catalog again"]),
        SettingsEntry(title: "Installed widgets", page: .widgets, anchor: installedWidgets,
                      synonyms: ["uninstall", "remove", "made here", "from the catalog", "effects", "Export", "export a pack", "save a pack", "zip"]),
        SettingsEntry(title: "Use my own art\u{2026}", page: .widgets, anchor: ownArt,
                      synonyms: ["own art", "my art", "png", "sprite sheet", "image", "replace the art", "made here", "stage", "stages", "growth stage", "column"]),
        SettingsEntry(title: "New sprite from an image\u{2026}", page: .widgets, anchor: newSprite,
                      synonyms: ["make a sprite", "sprite sheet", "png", "cells", "tag", "walk", "sit", "nap", "cheer",
                                 "worry", "own art", "my art", "image", "made here", "gif", "animated gif", "aseprite", "json", "frame tags"]),
        SettingsEntry(title: "Companion", page: .widgets, anchor: companion,
                      synonyms: ["roam", "sprite", "pet", "hourglass"]),
    ]

    private static let launcherPages: [SettingsEntry] = [
        SettingsEntry(title: "Launcher", page: .launcher, anchor: deskLauncher,
                      synonyms: ["button", "buttons", "shortcut", "shortcuts", "app", "apps", "link", "sprite", "row", "column", "Add app", "Add link", "image", "label"]),
    ]

    private static let notchPages: [SettingsEntry] = [
        SettingsEntry(title: SettingsNames.notchSwitch, page: .notch, anchor: notch,
                      synonyms: ["island", "camera notch", "no notch", "top-center", "pill", "external display"]),
        SettingsEntry(title: "Text", page: .notch, anchor: text,
                      synonyms: ["wing", "Left wing", "Right wing", "Text beside the camera", "Text under the camera too"]),
        SettingsEntry(title: SettingsNames.notchGlow, page: .notch, anchor: glow,
                      synonyms: ["Test Glow", "Claude Code waiting", "Claude Code finishes"]),
        SettingsEntry(title: "Camera and mic", page: .notch, anchor: cameraMic,
                      synonyms: ["red dot", "microphone", "indicator", AVPlace.pickerTitle]),
        SettingsEntry(title: "Camera fill light", page: .notch, anchor: cameraLight, synonyms: ["light", "brightness"]),
        SettingsEntry(title: "Size", page: .notch, anchor: size,
                      synonyms: ["Extra width each side", "Extra height below", "chin", "height"], advanced: true),
        SettingsEntry(title: "Notch text color", page: .notch, anchor: textColor, synonyms: ["color"], advanced: true),
        SettingsEntry(title: "Now playing", page: .nowPlaying, anchor: source, synonyms: ["source", "place it"]),
        SettingsEntry(title: "Show", page: .nowPlaying, anchor: show, synonyms: ["Hide while paused"]),
        SettingsEntry(title: "Looks", page: .nowPlaying, anchor: looks),
        SettingsEntry(title: "Live audio bars", page: .nowPlaying, anchor: bars,
                      synonyms: ["Gradient bars", "System Audio Recording", "audio", "visualizer", "permission"]),
        SettingsEntry(title: "When nothing is playing", page: .nowPlaying, anchor: idle, synonyms: ["idle", "paused"]),
        SettingsEntry(title: "Apps", page: .nowPlaying, anchor: apps, synonyms: ["Music", "Spotify", "browser"]),
        SettingsEntry(title: "When the system now playing is unavailable", page: .nowPlaying, anchor: fallback,
                      synonyms: ["Ask Music and Spotify directly"]),
        SettingsEntry(title: SettingsNames.weatherLookUp, page: .weather, anchor: weatherPlace,
                      synonyms: ["weather", "city", "forecast", "temperature", "Fahrenheit", "Celsius", "Open-Meteo", "location",
                                 "nickname", "display name", SettingsNames.weatherShowAs]),
        SettingsEntry(title: Weather.credit, page: .weather, anchor: weatherCredit, synonyms: ["Open-Meteo", "credit", "attribution", "GeoNames"]),
        SettingsEntry(title: "Let agents show watchers", page: .watchers, anchor: switches,
                      synonyms: ["agents", "Show Claude Code's background work", "background work"]),
        SettingsEntry(title: "Where they show", page: .watchers, anchor: whereTheyShow,
                      synonyms: [SettingsNames.watchersOnNotch, SettingsNames.watchersOnDesk, "placement"]),
        SettingsEntry(title: SettingsNames.ciRunnersSwitch, page: .watchers, anchor: ciRunners,
                      synonyms: ["CI runners", "runner", "runners", "GitHub Actions", "Docker", "jobs", "CI"]),
        SettingsEntry(title: "Glow when a watcher waits on you", page: .watchers, anchor: glow),
        SettingsEntry(title: "Above the prompt", page: .watchers, anchor: abovePrompt,
                      synonyms: ["Show watchers above the prompt", "band"]),
    ]

    private static let claudeCodePages: [SettingsEntry] = [
        SettingsEntry(title: "Python", page: .integrations, anchor: python, synonyms: ["python3", "Command Line Tools"]),
        SettingsEntry(title: "Folders", page: .integrations, anchor: folders,
                      synonyms: ["Add Folder", "MCP server", "statusline", "prompt", "hooks", "install", "account",
                                 "Meters here show", "per-seat meters", "seat"]),
        SettingsEntry(title: "Turning the glow on", page: .integrations, anchor: glowHint,
                      synonyms: ["Notch Settings…", "Claude Code hook"]),
        SettingsEntry(title: SettingsNames.metersAbovePrompt, page: .mods, anchor: metersMod,
                      synonyms: [IntegrationScripts.modName, "Sanduhr's own mod", "mod", "band", "bars", "animated",
                                 "Update", "Remove", "enabledPlugins"]),
        SettingsEntry(title: "What a new session starts with", page: .mods, anchor: sessionLoad,
                      synonyms: ["session start", "tokens before you type", "skill list", "context", "budget"]),
        SettingsEntry(title: "Mods and plugins", page: .mods, anchor: inventory,
                      synonyms: ["mods", "plugins", "Check", "risk", "Catalog", SettingsNames.byFolder, "seat", "marketplace", "skills", "agents",
                                 "commands", "output styles", "MCP servers", "work", "personal", "label",
                                 "Let agents propose mods", "propose", "From Claude"]),
    ]

    private static let widgetAndHelp: [SettingsEntry] = [
        SettingsEntry(title: SettingsNames.showWidget, page: .widgetLook, anchor: show,
                      synonyms: ["floating window", "Show the widget now", "hide the widget"]),
        SettingsEntry(title: "Font", page: .widgetLook, anchor: font, synonyms: ["Subtle mode", "Font Book", "system font"]),
        SettingsEntry(title: "Pacing calculators", page: .widgetLook, anchor: pacing, synonyms: ["pin", "cool down", "surplus"]),
        SettingsEntry(title: "Themes", page: .themes, anchor: gallery, synonyms: ["theme", "gallery"]),
        SettingsEntry(title: "Your own themes", page: .themes, anchor: ownThemes,
                      synonyms: ["import", "json", SettingsNames.saveAndApply, "Copy Agent Prompt"]),
        SettingsEntry(title: "Let Claude change themes directly", page: .themes, anchor: claudeThemes),
        SettingsEntry(title: SettingsNames.checkForUpdates, page: .updates, anchor: check, synonyms: ["update", "Sparkle", "version"]),
        SettingsEntry(title: "Automatic updates", page: .updates, anchor: automatic, synonyms: ["download", "install"]),
        SettingsEntry(title: "About", page: .about, anchor: about, synonyms: ["version", "What's New", "Take the Tour", "plans"]),
        SettingsEntry(title: "Links", page: .about, anchor: links, synonyms: ["GitHub", "website", "privacy policy"]),
        SettingsEntry(title: "Third-Party Notices", page: .about, anchor: notices, synonyms: ["license", "credits"]),
        SettingsEntry(title: SettingsNames.resetSanduhr, page: .about, anchor: reset,
                      synonyms: ["reset", "start over", "erase", "uninstall", "remove everything"]),
    ]

    /// The anchors of `page`, in page order.
    static func entries(on page: SettingsSection) -> [SettingsEntry] { all.filter { $0.page == page } }

    /// `id` is an anchor on `page`. New line is one on Message, though search never offers it.
    static func exists(_ id: String, on page: SettingsSection) -> Bool {
        (page == .message && id == newLine) || all.contains { $0.page == page && $0.anchor == id }
    }

    /// `id` on `page` sits under the page's Advanced disclosure.
    static func isAdvanced(_ id: String?, on page: SettingsSection) -> Bool {
        guard let id else { return false }
        return id == advanced || all.contains { $0.page == page && $0.anchor == id && $0.advanced }
    }
}

extension SettingsNames {
    /// Where each name in `table` lives on its page: the anchor search and links open it at.
    static let anchors: [String: String] = [
        menuBarShows: SettingsAnchor.menuBarShows, showMenuBarItem: SettingsAnchor.menuBarItem,
        meetingsMenu: SettingsAnchor.meetingsMenu,
        SanduhrHotKeys.Shortcut.settings.name: SettingsAnchor.shortcuts,
        SanduhrHotKeys.Shortcut.join.name: SettingsAnchor.shortcuts,
        checkAppMenus: SettingsAnchor.shortcuts,
        deskSwitch: SettingsAnchor.desk, oledCareSwitch: SettingsAnchor.oled, notchSwitch: SettingsAnchor.notch, notchGlow: SettingsAnchor.glow,
        cameraMicPlace: SettingsAnchor.cameraMic,
        claudeCodeHook: SettingsAnchor.folders, metersAbovePrompt: SettingsAnchor.metersMod,
        byFolder: SettingsAnchor.inventory,
        weatherLookUp: SettingsAnchor.weatherPlace, weatherShowAs: SettingsAnchor.weatherPlace,
        claudeMetersLine: SettingsAnchor.pieces, claudeMetersBars: SettingsAnchor.pieces,
        watchersOnNotch: SettingsAnchor.whereTheyShow, watchersOnDesk: SettingsAnchor.whereTheyShow,
        ciRunnersSwitch: SettingsAnchor.ciRunners,
        showWidget: SettingsAnchor.show, checkForUpdates: SettingsAnchor.check, saveAndApply: SettingsAnchor.ownThemes,
        listMode: SettingsAnchor.editor, textMode: SettingsAnchor.editor,
        linkFolder: SettingsAnchor.data,
        resetSanduhr: SettingsAnchor.reset, streamerMode: SettingsAnchor.streamer,
    ]
}

/// Sidebar search (slice 3): pages, sections and controls by name, prefix and word match only.
enum SettingsSearch {
    /// Words a page goes by besides its title.
    static let pageSynonyms: [SettingsSection: [String]] = [
        .general: ["menu bar", "login"],
        .credentials: ["sign in", "account"],
        .usage: ["history", "tokens", "records", "trends", "sessions", "meter history", "chart", "csv", "export"],
        .alerts: ["notification", "warning"],
        .privacy: ["streamer", "privacy", "codename", "obs", "stream", "screen share"],
        .notifications: ["agent", "banner", "glow", "Claude Code", "Codex", "Antigravity", "turn", "finished", "waiting"],
        .integrations: ["statusline", "prompt", "MCP", "Integrations"],
        .mods: ["mods", "plugins", "config"],
        .widgetLook: ["Widget Look", "Pacing & Focus"],
        .weather: ["forecast", "temperature", "city"],
        .updates: ["update", "Sparkle"],
    ]

    /// Words a table name goes by besides itself: the hook was the "glow hook" until 2.48.0, and
    /// people still look for it by "glow".
    static let nameSynonyms: [String: [String]] = [
        SettingsNames.claudeCodeHook: ["glow hook", "glow", "hook", "hooks", "notification"],
    ]

    /// The whole index: every page, every anchor and every name in `SettingsNames.table`.
    static let index: [SettingsEntry] = {
        var out = SettingsSection.groups.flatMap(\.sections).map {
            SettingsEntry(title: $0.title, page: $0, anchor: nil, synonyms: pageSynonyms[$0] ?? [])
        }
        out += SettingsAnchor.all
        for (name, page) in SettingsNames.table {
            let anchor = SettingsNames.anchors[name]
            if !out.contains(where: { $0.title == name && $0.page == page && $0.anchor == anchor }) {
                out.append(SettingsEntry(title: name, page: page, anchor: anchor,
                                         synonyms: nameSynonyms[name] ?? [],
                                         advanced: SettingsAnchor.isAdvanced(anchor, on: page)))
            }
        }
        return out
    }()

    /// A match: the entry, and 0 when its title matched, 1 when only a synonym did.
    struct Hit: Equatable {
        let entry: SettingsEntry
        let rank: Int
    }

    /// The entries `query` finds, best first: title matches before synonym matches, then in
    /// sidebar order. Empty for an empty query.
    static func hits(_ query: String, in index: [SettingsEntry] = index) -> [Hit] {
        let q = words(query)
        guard !q.isEmpty else { return [] }
        let order = SettingsSection.groups.flatMap(\.sections)
        var out: [(hit: Hit, i: Int)] = []
        for (i, e) in index.enumerated() {
            if matches(q, e.title) {
                out.append((Hit(entry: e, rank: 0), i))
            } else if e.synonyms.contains(where: { matches(q, $0) }) {
                out.append((Hit(entry: e, rank: 1), i))
            }
        }
        out.sort {
            if $0.hit.rank != $1.hit.rank { return $0.hit.rank < $1.hit.rank }
            let a = order.firstIndex(of: $0.hit.entry.page) ?? 0, b = order.firstIndex(of: $1.hit.entry.page) ?? 0
            return a != b ? a < b : $0.i < $1.i
        }
        return out.map(\.hit)
    }

    /// The hits grouped by page, for the sidebar: each page once, in the order of its best hit (so
    /// the top group is what Return opens), its matching sections and controls under it (the
    /// page's own entry is the page row, not a line under it).
    static func grouped(_ hits: [Hit]) -> [(page: SettingsSection, entries: [SettingsEntry])] {
        var pages: [SettingsSection] = []
        for h in hits where !pages.contains(h.entry.page) { pages.append(h.entry.page) }
        return pages.map { page in
            let mine = hits.filter { $0.entry.page == page }
            var seen: [SettingsEntry] = []
            for h in mine where h.entry.anchor != nil && !seen.contains(where: { $0.title == h.entry.title }) {
                seen.append(h.entry)
            }
            return (page, seen)
        }
    }

    /// Each query word is the start of a word in `text` (so "glow" finds Notch glow and "men bar"
    /// finds Menu Bar Shows), or the whole query starts `text`.
    static func matches(_ query: [String], _ text: String) -> Bool {
        let t = words(text)
        let phrase = query.joined(separator: " ")
        if !phrase.isEmpty, t.joined(separator: " ").hasPrefix(phrase) { return true }
        return query.allSatisfy { q in t.contains { $0.hasPrefix(q) } }
    }

    /// Lowercased words, accents folded, split at anything that is not a letter or a digit.
    static func words(_ s: String) -> [String] {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
    }
}

/// `sanduhr://settings/<page>#<anchor>` and `estedesk://` the same (slice 3). The host alone opens
/// Settings where it was left, as before.
enum SettingsLink {
    /// The page and anchor a settings link names: nil page for the host alone or a page this
    /// build does not know; a retired raw value opens the page it merged into at its anchor; an
    /// anchor the page does not have is dropped.
    static func target(_ url: URL) -> (section: SettingsSection?, anchor: String?) {
        let raw = url.path.split(separator: "/").first.map(String.init) ?? ""
        guard !raw.isEmpty, let page = DebugLink.page(raw) else { return (nil, nil) }
        let fragment = url.fragment.flatMap { $0.isEmpty ? nil : $0.lowercased() }
        let anchor = fragment.map { SettingsAnchor.exists($0, on: page.section) ? $0 : nil } ?? page.anchor
        return (page.section, anchor)
    }

    /// "notch glow", "notch#glow" or "notch": the smoke hook's argument as a page and an anchor.
    /// An anchor the page does not have fails, naming the ones it has.
    static func parse(_ arg: String) -> Result<(section: SettingsSection, anchor: String?), DebugLink.Failure> {
        let parts = arg.split(whereSeparator: { $0 == " " || $0 == "#" || $0 == "/" }).map(String.init)
        guard let first = parts.first, let page = DebugLink.page(first) else {
            let names = SettingsSection.allCases.map(\.rawValue) + SettingsSection.aliases.keys.sorted()
            return .failure(.init(message: "unknown settings section: \(arg) (one of \(names.joined(separator: ", ")))"))
        }
        guard parts.count > 1 else { return .success(page) }
        let anchor = parts[1...].joined(separator: "-").lowercased()
        guard SettingsAnchor.exists(anchor, on: page.section) else {
            let ids = SettingsAnchor.entries(on: page.section).compactMap(\.anchor)
            return .failure(.init(message: "\(page.section.rawValue) has no anchor \(anchor) (one of \(ids.joined(separator: ", ")))"))
        }
        return .success((page.section, anchor))
    }
}

/// Whether a marked section or control is on screen: its top inside the page's scrolling area,
/// with at least its first line showing (state.yaml `settings_anchor_visible`).
enum SettingsAnchorVisibility {
    static func isVisible(_ frame: CGRect, in viewport: CGRect) -> Bool {
        guard frame.height > 0, frame.width > 0, viewport.height > 0 else { return false }
        let line = min(frame.height, 20)
        return frame.minY >= viewport.minY - 1 && frame.minY + line <= viewport.maxY + 1
            && frame.maxX > viewport.minX && frame.minX < viewport.maxX
    }
}

/// Below 600 pt of window height a page's preview folds to a 44 pt strip (slice 3; was 720 until
/// 2026-10-08, which folded the default 680 pt window). The default window and anything taller show
/// full previews; a 13-inch screen squeezed small still folds.
enum SettingsPreviewFold {
    static let threshold: CGFloat = 600
    static let stripHeight: CGFloat = 44
    /// The Settings window's height when it first opens, where the screen allows (was 600).
    static let defaultWindowHeight: CGFloat = 680

    static func folds(windowHeight: CGFloat) -> Bool { windowHeight > 0 && windowHeight < threshold }
}
