import Foundation

/// Whether the debug hooks answer. Off unless `defaults write com.626labs.sanduhr debugHooks
/// -bool true` is set or Sanduhr was started with SANDUHR_DEBUG_HOOKS=1, so a shipped build
/// ignores every sanduhr://debug/... link.
enum DebugGate {
    static let defaultsKey = "debugHooks"
    static let environmentKey = "SANDUHR_DEBUG_HOOKS"

    static func isOn(defaultsFlag: Bool, environment: [String: String]) -> Bool {
        if defaultsFlag { return true }
        guard let value = environment[environmentKey]?.lowercased() else { return false }
        return ["1", "true", "yes"].contains(value)
    }
}

/// What a hook action does, checked and parsed from the link.
enum DebugAction: Equatable {
    case showWidget, hideWidget
    /// Open Settings at a section, or where it was left (nil). A retired raw value (`deskMeters`,
    /// `pacing`) opens the page it merged into, at its anchor (Settings v2, slice 2).
    case settings(SettingsSection?, anchor: String? = nil)
    /// Settings at the page a "<Page> Settings…" button names (Settings v2, slice 1), opened the
    /// way SettingsLinkButton opens it. `settings-names.yaml` checks each button lands where it says.
    case settingsLink(SettingsSection)
    /// Settings v2, slice 3: the sidebar search's Return, the best match for these words opened,
    /// scrolled into view and lit, as a person typing them would get.
    case settingsSearch(String)
    case closeSettings
    case refresh
    case testAlert
    case pulse(Tier)
    /// One of the Tools items: .deepWork, .pacing or .snake, done as the menus do it.
    case tool(MenuCommand)
    case desk(Bool)
    case notch(Bool)
    /// The top-center pill (NotchPill, issue #119): `on` and `off` write its switch (off clears
    /// the debug override too); `force` writes the switch and the override, so a notched Mac
    /// draws the pill for the smoke tools. Applied live.
    case notchPill(NotchPillMode)
    /// Just the Desk, as Set up Sanduhr has it since 2.41.0 (desktop on, Track my AI usage off): `on`
    /// applies that the way Continue does; `off` ticks usage again. Applied live.
    case justTheDesk(on: Bool)
    /// Set up Sanduhr's ticks, applied through the setup service as Continue applies them: desktop
    /// and Track my AI usage, plus Codex's tick (2.46.0), any of them (nil leaves it as it is). Drawers are
    /// never touched here.
    case setup(desktop: Bool?, usage: Bool?, codex: Bool? = nil)
    /// Settings, Usage, Sources (2.46.0): the words in order, each applied through `SourcesSettingsModel` as
    /// the Sources group applies it. A refusal the group shows is the action's error.
    case sources([SourcesStep])
    /// Agent notifications (2.47.0): a made-up turn event through `AgentNotifier.handle`, so the real rules decide,
    /// or a Claude Code post routed as a Darwin post is, without posting one. See `DebugNotify`.
    case notify(DebugNotify)

    enum SourcesStep: Equatable {
        /// Antigravity's activity-only switch.
        case antigravity(Bool)
        /// Primary, among the sources with limits that are on (Claude or Codex).
        case primary(AgentSource)
        /// A source's color as `#RRGGBB`, or nil for Reset.
        case color(AgentSource, String?)
        /// Claude's consent to read an agent's project totals (Codex or Antigravity).
        case mcp(AgentSource, Bool)
    }

    /// Drawers (docs/mac-drawers-setup-spec.md, section 9): `on` turns it on (and the Desk), `sort`
    /// reads the Desktop and holds the review, `apply` applies the pending review, `off` puts every
    /// file back and turns it off. The smoke scenario points the Desktop at a temp folder with
    /// SANDUHR_DRAWERS_DESKTOP, so a hook never reads a real one.
    case drawers(DrawersStep)

    enum DrawersStep: String, CaseIterable {
        case on, sort, apply, off
    }

    enum NotchPillMode: String, CaseIterable {
        case on, off, force
    }
    /// The camera light shown or hidden by hand, as Tools, Camera Light does.
    case cameraLight(Bool)
    /// The notch glow for one kind of event, whatever its switch says.
    case glow(NotchGlowEvent.Kind)
    /// A ready-made Desk look (2.49) applied by id as its card applies it, through `DeskLookApplier.shared`; the
    /// status line it answers is state.yaml `desk.look_line`. An id that is no look is the action's error.
    case look(String)
    /// Put my Desk back, as Settings, Desk Layout's button: the snapshot written back and cleared. None: nothing.
    case lookPutBack
    /// The widget's theme by id, picked as the Theme menu and the gallery pick it.
    case theme(String)
    /// Demo data for screenshots (DemoMode): made-up meetings and a pinned message on the Desk,
    /// and since slice 4 two sample accounts with made-up numbers on the widget, both Claude meters
    /// pieces, the notch, Usage and Accounts. Held in memory only (the calendar, the Keychain and
    /// every file are never touched). Off puts the real ones back.
    case demo(Bool)
    /// The next account, as the widget's chip cycles it. Safe: nothing is added, signed out or
    /// removed, and no hook can do those.
    case cycleAccount
    /// Settings at the Claude Usage page (item 48), on a tab. Reads only; erases nothing.
    case usage(UsageTab)
    /// The What's New window (item 57) with every card up to this version, as About opens it, or
    /// closed. Records nothing: the last-seen version is left as it was.
    case whatsNew(Bool)
    /// The welcome tour (item 61) at a step (1-based), as Take the Tour… opens it, or closed.
    /// Records nothing: the tour's state and What's New's last-seen version stay as they were.
    case tour(step: Int)
    case closeTour
    /// A made-up watcher (item 66), whatever the Watchers switches say: start puts one up, wait
    /// sets it waiting on you, pass and fail end it, clear dismisses every watcher.
    case watchTest(WatchTest)

    enum WatchTest: String, CaseIterable {
        case start, wait, pass, fail, clear
    }
    /// A made-up Launcher button (Launcher part 1), through the store as Settings saves it: add-app puts in the
    /// system's TextEdit, add-link an https link to example.com, clear removes every button. Held in the Desk suite
    /// like a real one, so a run that adds one clears it again.
    case launcherTest(LauncherTest)

    enum LauncherTest: String, CaseIterable {
        case addApp = "add-app", addLink = "add-link", clear
    }
    /// A faked camera or microphone signal (item 67), shown through the indicators' own switches;
    /// off hands the indicator back to the real signal. Held in memory only.
    case avTest(AVTest, on: Bool)

    enum AVTest: String, CaseIterable {
        case camera, mic
    }
    /// Settings, Message's editor (item 69): add puts in the smoke's own line (Fridays, "ship it.",
    /// a sunset gradient in script with a sweep), held unsaved; revert drops unsaved edits. Neither
    /// saves: messages.txt is never written by a hook.
    case messageEditor(MessageEditorStep)

    enum MessageEditorStep: String, CaseIterable {
        case add, revert
    }
    /// Arrange mode on the Desk (item 60): start enters it as Arrange Desk… does, test makes the
    /// smoke's own edit (the clock to Top right at 120%, unsaved), hide takes the working layout's
    /// first placed piece off as its Hide button does, show puts the Hidden strip's first piece
    /// back as its Show button does (both unsaved, no-ops outside Arrange mode), done ends it
    /// writing the layout once when it changed, cancel ends it writing nothing.
    case deskArrange(DeskArrangeStep)

    enum DeskArrangeStep: String, CaseIterable {
        case start, test, hide, show, done, cancel
    }

    /// A shortcut's keys set as General's recorder sets them (2026-10-08), with its rules: nil is
    /// the default. Refused (an error, nothing saved) without ⌘, ⌃ or ⌥ or when the other
    /// shortcut uses them; keys macOS uses are refused in state.yaml unless `anyway` (item 73). Writes the two desk keys; Restore puts the keys back after a run.
    case hotKey(SanduhrHotKeys.Shortcut, HotKeyCombo?, anyway: Bool = false)
    /// Reset Sanduhr… (Settings v2, slice 5) as a dry run only: the ordered plan for every part,
    /// kinds and counts into state.yaml, nothing touched. No hook resets for real; any other arg
    /// is refused.
    case resetDryRun
    /// Settings, Mods & Config on a tab (item 71, slice 1): `catalog`, or `seat` with the seat
    /// picker on the nth seat (from 1; the first when left out). Reads only.
    case modsConfig(ModsTab, seat: Int?)
    /// Settings, Mods & Config with a sheet open for a screenshot: `export` is the Export Config
    /// sheet of the shown seat, `export-sample` the same sheet over invented rows, `import-sample` is
    /// Compare on import over an invented pack into one invented folder. A sample's Export and
    /// Import close the sheet and write nothing.
    case modsSheet(ModsSheet)

    enum ModsSheet: Equatable { case export, exportSample, importSample }

    /// Settings, Widgets, "Install widget from file..." (spec 20) with the zip at an absolute path: the file is
    /// read here and handed to `WidgetsModel.installFromFile`, the panel's own path. The sentence it leaves is
    /// state.yaml `widgets.file_install`. A file that can't be read is the model's "couldn't be read" line, not an error.
    case widgetFromFile(path: String)
    /// Takes a made-here pack back out through `WidgetsModel.uninstall`, so a run can clean up what it installed.
    /// Refused for a pack from the catalog, and for an id that isn't installed.
    case widgetRemove(id: String)

    static let names = ["show-widget", "hide-widget", "settings", "settings-link", "settings-search", "close-settings", "refresh",
                        "test-alert", "pulse", "tool", "desk", "notch", "notch-pill", "just-the-desk", "setup", "sources", "notify", "drawers", "camera-light", "glow",
                        "look", "theme", "account", "usage", "whats-new", "close-whats-new",
                        "tour", "tour-step", "close-tour", "watch-test", "launcher-test", "av-test", "message-editor",
                        "desk-arrange", "hot-key", "reset", "mods-config", "widget-from-file", "widget-remove"]
}

enum DebugCommand: Equatable {
    case snapshot(dir: String)
    case action(DebugAction, dir: String?)
}

/// A parsed sanduhr://debug/... link: the command, or why there is none. `dir` is kept either
/// way, so the error can be written where the caller is waiting.
struct DebugRequest: Equatable {
    var command: DebugCommand?
    var error: String?
    var dir: String?
}

enum DebugLink {
    /// sanduhr://debug/<command>?…
    static func isDebug(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "sanduhr" && url.host?.lowercased() == "debug"
    }

    static func parse(_ url: URL) -> DebugRequest {
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        var query: [String: String] = [:]
        for item in parts?.queryItems ?? [] where query[item.name] == nil {
            query[item.name] = item.value ?? ""
        }
        let dir = query["dir"].flatMap { $0.isEmpty ? nil : $0 }
        let name = url.path.split(separator: "/").first.map(String.init)?.lowercased() ?? ""
        var request = DebugRequest(dir: dir)
        switch name {
        case "snapshot":
            if let dir { request.command = .snapshot(dir: dir) } else { request.error = "snapshot needs dir=<path>" }
        case "action":
            switch action(query["name"] ?? "", arg: query["arg"].flatMap { $0.isEmpty ? nil : $0 }) {
            case .success(let a): request.command = .action(a, dir: dir)
            case .failure(let e): request.error = e.message
            }
        default:
            request.error = name.isEmpty ? "no debug command" : "unknown debug command: \(name)"
        }
        return request
    }

    struct Failure: Error { let message: String }

    static func action(_ name: String, arg: String?) -> Result<DebugAction, Failure> {
        func bad(_ why: String) -> Result<DebugAction, Failure> { .failure(Failure(message: why)) }
        func onOff(_ make: (Bool) -> DebugAction) -> Result<DebugAction, Failure> {
            switch arg?.lowercased() {
            case "on", "true", "1": return .success(make(true))
            case "off", "false", "0": return .success(make(false))
            default: return bad("\(name) needs arg=on or arg=off")
            }
        }
        switch name.lowercased() {
        case "show-widget": return .success(.showWidget)
        case "hide-widget": return .success(.hideWidget)
        case "settings":
            guard let arg else { return .success(.settings(nil)) }
            // "notch", "notch glow" or "notch#glow" (slice 3: an anchor on the page).
            switch SettingsLink.parse(arg) {
            case .success(let page): return .success(.settings(page.section, anchor: page.anchor))
            case .failure(let e): return .failure(e)
            }
        case "settings-search":
            guard let arg, !SettingsSearch.hits(arg).isEmpty else {
                return bad("settings-search needs arg=<words> that find something in Settings")
            }
            return .success(.settingsSearch(arg))
        case "settings-link":
            // "Notch Settings…", or with three dots for a terminal.
            let title = (arg ?? "").replacingOccurrences(of: "...", with: "…")
            guard let section = SettingsSection.linked(title) else {
                return bad("settings-link needs arg=<Page> Settings… (one of \(SettingsSection.allCases.map(\.linkTitle).joined(separator: ", ")))")
            }
            return .success(.settingsLink(section))
        case "close-settings": return .success(.closeSettings)
        case "refresh": return .success(.refresh)
        case "test-alert": return .success(.testAlert)
        case "pulse":
            guard let arg else { return .success(.pulse(.fiveHour)) }
            guard let tier = Tier(rawValue: arg.lowercased()) else { return bad("unknown tier: \(arg)") }
            return .success(.pulse(tier))
        case "tool":
            switch arg?.lowercased() {
            case "deep-work": return .success(.tool(.deepWork))
            case "pacing": return .success(.tool(.pacing))
            case "snake": return .success(.tool(.snake))
            default: return bad("tool needs arg=deep-work, pacing or snake")
            }
        case "desk": return onOff(DebugAction.desk)
        case "notch": return onOff(DebugAction.notch)
        case "notch-pill":
            guard let mode = arg.flatMap({ DebugAction.NotchPillMode(rawValue: $0.lowercased()) }) else {
                return bad("notch-pill needs arg=on, off or force")
            }
            return .success(.notchPill(mode))
        case "just-the-desk":
            switch arg?.lowercased() {
            case "on": return .success(.justTheDesk(on: true))
            case "off": return .success(.justTheDesk(on: false))
            default: return bad("just-the-desk needs arg=on or off")
            }
        case "setup":
            return setupAction(arg)
        case "sources":
            return sourcesAction(arg)
        case "notify":
            return notifyAction(arg)
        case "drawers":
            guard let step = arg.flatMap({ DebugAction.DrawersStep(rawValue: $0.lowercased()) }) else {
                return bad("drawers needs arg=on, sort, apply or off")
            }
            return .success(.drawers(step))
        case "camera-light": return onOff(DebugAction.cameraLight)
        case "demo": return onOff(DebugAction.demo)
        case "glow":
            guard let arg else { return .success(.glow(.alert)) }
            guard let kind = NotchGlowEvent.Kind(rawValue: arg.lowercased()) else {
                return bad("glow needs arg=alert, meeting, camera, claude-waiting or claude-done")
            }
            return .success(.glow(kind))
        case "look":
            guard let arg, !arg.isEmpty, arg.count <= 40,
                  arg.allSatisfy({ ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "-" }) else {
                return bad("look needs arg=<look id> (one of \(DeskReadyLooks.all.map(\.id).joined(separator: ", "))) or put-back")
            }
            return .success(arg.lowercased() == "put-back" ? .lookPutBack : .look(arg.lowercased()))
        case "theme":
            guard let arg else { return bad("theme needs arg=<theme id>") }
            return .success(.theme(arg.lowercased()))
        case "account":
            guard arg?.lowercased() == "next" else { return bad("account needs arg=next") }
            return .success(.cycleAccount)
        case "usage":
            guard let arg else { return .success(.usage(.overview)) }
            guard let tab = UsageTab(rawValue: arg.lowercased()) else {
                return bad("usage needs arg=overview, trends, sessions or meters")
            }
            return .success(.usage(tab))
        case "whats-new": return .success(.whatsNew(true))
        case "close-whats-new": return .success(.whatsNew(false))
        case "tour": return .success(.tour(step: 1))
        case "tour-step":
            guard let arg, let n = Int(arg), n >= 1 else { return bad("tour-step needs arg=<step number from 1>") }
            return .success(.tour(step: n))
        case "close-tour": return .success(.closeTour)
        case "watch-test":
            guard let test = arg.flatMap({ DebugAction.WatchTest(rawValue: $0.lowercased()) }) else {
                return bad("watch-test needs arg=start, wait, pass, fail or clear")
            }
            return .success(.watchTest(test))
        case "launcher-test":
            guard let test = arg.flatMap({ DebugAction.LauncherTest(rawValue: $0.lowercased()) }) else {
                return bad("launcher-test needs arg=add-app, add-link or clear")
            }
            return .success(.launcherTest(test))
        case "av-test":
            // "camera on", "mic off" (also "camera-on", "mic:off").
            let words = (arg ?? "").lowercased().split(whereSeparator: { " +-:_".contains($0) }).map(String.init)
            guard words.count == 2, let which = DebugAction.AVTest(rawValue: words[0]),
                  let on = ["on": true, "off": false][words[1]] else {
                return bad("av-test needs arg=camera on, camera off, mic on or mic off")
            }
            return .success(.avTest(which, on: on))
        case "message-editor":
            guard let step = arg.flatMap({ DebugAction.MessageEditorStep(rawValue: $0.lowercased()) }) else {
                return bad("message-editor needs arg=add or revert")
            }
            return .success(.messageEditor(step))
        case "desk-arrange":
            guard let step = arg.flatMap({ DebugAction.DeskArrangeStep(rawValue: $0.lowercased()) }) else {
                return bad("desk-arrange needs arg=start, test, hide, show, done or cancel")
            }
            return .success(.deskArrange(step))
        case "hot-key":
            // "settings ctrl-opt-s", "join ⌃⌥J", "settings default"; "anyway" after the keys saves
            // keys macOS also uses (Use Anyway, item 73).
            let parts = (arg ?? "").split(separator: " ", maxSplits: 1).map(String.init)
            let which: [String: SanduhrHotKeys.Shortcut] = ["settings": .settings, "join": .join]
            guard parts.count == 2, let s = which[parts[0].lowercased()] else {
                return bad("hot-key needs arg=settings|join <keys> [anyway] (ctrl-opt-s, ⌃⌥S) or default")
            }
            if parts[1].lowercased() == "default" { return .success(.hotKey(s, nil)) }
            let anyway = parts[1].lowercased().hasSuffix(" anyway")
            let keys = anyway ? String(parts[1].dropLast(" anyway".count)) : parts[1]
            guard let combo = HotKeyCombo.parse(keys) else { return bad("hot-key: unknown keys \(keys)") }
            return .success(.hotKey(s, combo, anyway: anyway))
        case "reset":
            guard let arg, ["--dry-run", "dry-run"].contains(arg.lowercased()) else {
                return bad("reset needs arg=--dry-run; a real reset starts only from About's Reset Sanduhr… sheet")
            }
            return .success(.resetDryRun)
        case "mods-config":
            let words = (arg ?? "").lowercased().split(separator: " ").map(String.init)
            switch words.first {
            case "catalog" where words.count == 1: return .success(.modsConfig(.catalog, seat: nil))
            case "seat" where words.count == 1: return .success(.modsConfig(.bySeat, seat: nil))
            case "compare" where words.count == 1: return .success(.modsConfig(.compare, seat: nil))
            case "seat" where words.count == 2 && (Int(words[1]) ?? 0) >= 1: return .success(.modsConfig(.bySeat, seat: Int(words[1])))
            case "export" where words.count == 1: return .success(.modsSheet(.export))
            case "export-sample" where words.count == 1: return .success(.modsSheet(.exportSample))
            case "import-sample" where words.count == 1: return .success(.modsSheet(.importSample))
            default: return bad("mods-config needs arg=catalog, compare, export, export-sample, import-sample, seat or seat <n> (from 1)")
            }
        case "widget-from-file":
            // The harness expands a scenario's relative path before it gets here; the app takes only an absolute .zip.
            guard let arg, arg.hasPrefix("/"), arg.lowercased().hasSuffix(".zip") else {
                return bad("widget-from-file needs arg=<absolute path to a .zip>")
            }
            return .success(.widgetFromFile(path: arg))
        case "widget-remove":
            guard let arg, !arg.isEmpty, arg.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else {
                return bad("widget-remove needs arg=<pack id>")
            }
            return .success(.widgetRemove(id: arg))
        case "": return bad("action needs name=<action>")
        default: return bad("unknown action: \(name) (one of \(DebugAction.names.joined(separator: ", ")))")
        }
    }

    /// `setup desktop=on usage=off codex=on`: words of key=value, each key once. Only desktop, usage and
    /// codex can be set; drawers has its own action and its own guard, and any other word is refused.
    static func setupAction(_ arg: String?) -> Result<DebugAction, Failure> {
        func bad(_ why: String) -> Result<DebugAction, Failure> { .failure(Failure(message: why)) }
        let usage = "setup needs arg=desktop=on|off, usage=on|off and/or codex=on|off"
        let words = (arg ?? "").lowercased().split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        guard !words.isEmpty else { return bad(usage) }
        var desktop: Bool?
        var usageOn: Bool?
        var codex: Bool?
        for word in words {
            let parts = word.split(separator: "=", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2 else { return bad(usage) }
            if parts[0] == "drawers" { return bad("setup does not set drawers; use the drawers action") }
            guard let on = ["on": true, "off": false][parts[1]] else { return bad(usage) }
            switch parts[0] {
            case "desktop" where desktop == nil: desktop = on
            case "usage" where usageOn == nil: usageOn = on
            case "codex" where codex == nil: codex = on
            default: return bad(usage)
            }
        }
        return .success(.setup(desktop: desktop, usage: usageOn, codex: codex))
    }

    /// `sources antigravity=on primary=codex color=codex:#2255CC color=codex:reset mcp=codex:on`: words
    /// of key=value, in order, a key may repeat (two colors). A color is a source and `#RRGGBB` or
    /// `reset`, an mcp word names an agent (not Claude Code) and on or off. The words are matched
    /// ignoring case; a color's hex is kept as typed, and `SourcesSettingsModel` refuses one that is not hex.
    static func sourcesAction(_ arg: String?) -> Result<DebugAction, Failure> {
        func bad(_ why: String) -> Result<DebugAction, Failure> { .failure(Failure(message: why)) }
        let usage = "sources needs words: antigravity=on|off, primary=claude|codex, color=<source>:<#RRGGBB|reset>, mcp=<codex|antigravity>:on|off"
        let words = (arg ?? "").split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        guard !words.isEmpty else { return bad(usage) }
        func source(_ name: String) -> AgentSource? { AgentSource(rawValue: name.lowercased()) }
        var steps: [DebugAction.SourcesStep] = []
        for word in words {
            let parts = word.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2 else { return bad(usage) }
            let value = parts[1]
            switch parts[0].lowercased() {
            case "antigravity":
                guard let on = ["on": true, "off": false][value.lowercased()] else { return bad(usage) }
                steps.append(.antigravity(on))
            case "primary":
                guard let s = source(value), s.hasLimits else { return bad("primary needs claude or codex: Antigravity has no limits") }
                steps.append(.primary(s))
            case "color":
                let pair = value.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
                guard pair.count == 2, let s = source(pair[0]), !pair[1].isEmpty else { return bad(usage) }
                steps.append(.color(s, pair[1].lowercased() == "reset" ? nil : pair[1]))
            case "mcp":
                let pair = value.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
                guard pair.count == 2, let s = source(pair[0]), s != .claude,
                      let on = ["on": true, "off": false][pair[1].lowercased()] else {
                    return bad("mcp needs <codex|antigravity>:on|off: Claude Code is consented per folder")
                }
                steps.append(.mcp(s, on))
            default: return bad(usage)
            }
        }
        return .success(.sources(steps))
    }

    /// A section by its raw value, ignoring case and dashes ("desk-layout" is deskLayout).
    static func section(_ s: String) -> SettingsSection? {
        let key = s.lowercased().replacingOccurrences(of: "-", with: "")
        return SettingsSection.allCases.first { $0.rawValue.lowercased() == key }
    }

    /// A raw value or a retired one (SettingsSection.aliases), ignoring case and dashes, as the
    /// page and anchor it opens.
    static func page(_ s: String) -> (section: SettingsSection, anchor: String?)? {
        if let section = section(s) { return (section, nil) }
        let key = s.lowercased().replacingOccurrences(of: "-", with: "")
        guard let raw = SettingsSection.aliases.keys.first(where: { $0.lowercased() == key }) else { return nil }
        return SettingsSection.resolve(raw)
    }
}
