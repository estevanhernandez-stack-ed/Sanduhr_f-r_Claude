import Foundation
import Testing
@testable import Sanduhr

/// The smoke tools' in-app hooks: the gate, the link parsing, the YAML writer and the state and
/// tree shapes. AppKit-free; nothing here reads the real defaults or touches a window.

@Suite("Debug gate")
struct DebugGateTests {
    @Test func offByDefault() {
        #expect(!DebugGate.isOn(defaultsFlag: false, environment: [:]))
        #expect(!DebugGate.isOn(defaultsFlag: false, environment: ["SANDUHR_DEBUG_HOOKS": "0"]))
        #expect(!DebugGate.isOn(defaultsFlag: false, environment: ["SANDUHR_DEBUG_HOOKS": ""]))
        #expect(!DebugGate.isOn(defaultsFlag: false, environment: ["OTHER": "1"]))
    }

    @Test func onByDefaultsOrEnvironment() {
        #expect(DebugGate.isOn(defaultsFlag: true, environment: [:]))
        #expect(DebugGate.isOn(defaultsFlag: false, environment: ["SANDUHR_DEBUG_HOOKS": "1"]))
        #expect(DebugGate.isOn(defaultsFlag: false, environment: ["SANDUHR_DEBUG_HOOKS": "TRUE"]))
    }
}

@Suite("Debug links")
struct DebugLinkTests {
    func parse(_ s: String) -> DebugRequest { DebugLink.parse(URL(string: s)!) }

    @Test func modsConfigOpensTheTwoSheetsAndRefusesOtherWords() {
        #expect((try? DebugLink.action("mods-config", arg: "export").get()) == .modsSheet(.export))
        #expect((try? DebugLink.action("mods-config", arg: "export-sample").get()) == .modsSheet(.exportSample))
        #expect((try? DebugLink.action("mods-config", arg: "import-sample").get()) == .modsSheet(.importSample))
        if case .success = DebugLink.action("mods-config", arg: "export-sample now") { Issue.record("export-sample now parsed") }
        if case .success = DebugLink.action("mods-config", arg: "import") { Issue.record("import parsed") }
        if case .success = DebugLink.action("mods-config", arg: "export now") { Issue.record("export now parsed") }
    }

    @Test func theSamplePackIsInventedAndShowsSeveralDifferences() {
        let state = SampleConfigPack.state(seat: SampleConfigPack.seat)
        #expect(state.sample)
        #expect(state.rows.filter { $0.status != .same }.count >= 3)
        #expect(state.chosen.count >= 3)
        let text = state.rows.map { $0.name + $0.detail } + [state.fileName, state.label]
            + (state.pack.manifest["carry"] as? [[String: String]] ?? []).flatMap { $0.values }
        #expect(!text.contains { $0.contains("/Users/") || $0.contains("/home/") })
        // plan() leaves a sample's rows alone.
        var again = state
        again.plan()
        #expect(again.rows.count == state.rows.count)
    }

    @Test func theExportSampleIsInventedAndHasRowsThatCannotTravel() {
        let state = SampleConfigPack.exportState()
        #expect(state.sample)
        #expect(state.label == "Sample")
        #expect(state.items.filter { !$0.canTravel }.count >= 2)
        #expect(state.items.contains { $0.kind == .mcpServer && $0.detail.contains("${") })
        let text = state.items.flatMap { [$0.name, $0.detail, $0.blocked ?? ""] + $0.files.flatMap { [$0.path, $0.text] } }
            + [state.seat, state.label]
        #expect(!text.contains { $0.contains("/Users/") || $0.contains("/home/") })
    }

    @Test func theImportSampleIntoListIsTheInventedFolderOnly() {
        let state = SampleConfigPack.state(seat: SampleConfigPack.seat)
        #expect(state.seat == "~/.claude-sample")
        #expect(SampleConfigPack.seatLabel == "Sample")
        #expect(!state.seat.contains("/Users/") && !state.seat.contains("/home/"))
    }

    @Test func theDemoAccountsPageHasTwoAccountsAndTheFollowSwitch() {
        #expect(DemoAccountsLayout.labels.count == 2)
        #expect(DemoAccountsLayout.showsFollow)
    }

    @Test func onlySanduhrDebugLinks() {
        #expect(DebugLink.isDebug(URL(string: "sanduhr://debug/snapshot?dir=/tmp/x")!))
        #expect(DebugLink.isDebug(URL(string: "SANDUHR://Debug/action?name=refresh")!))
        #expect(!DebugLink.isDebug(URL(string: "sanduhr://settings")!))
        #expect(!DebugLink.isDebug(URL(string: "estedesk://debug/snapshot")!))
        #expect(!DebugLink.isDebug(URL(string: "sanduhr://join-next")!))
    }

    @Test func snapshotNeedsDir() {
        #expect(parse("sanduhr://debug/snapshot?dir=/tmp/a%20b") ==
                DebugRequest(command: .snapshot(dir: "/tmp/a b"), dir: "/tmp/a b"))
        let missing = parse("sanduhr://debug/snapshot")
        #expect(missing.command == nil)
        #expect(missing.error == "snapshot needs dir=<path>")
    }

    @Test func actions() {
        #expect(parse("sanduhr://debug/action?name=show-widget").command == .action(.showWidget, dir: nil))
        #expect(parse("sanduhr://debug/action?name=hide-widget&dir=/tmp/d").command == .action(.hideWidget, dir: "/tmp/d"))
        #expect(parse("sanduhr://debug/action?name=settings&arg=notch").command == .action(.settings(.notch), dir: nil))
        #expect(parse("sanduhr://debug/action?name=settings&arg=desk-layout").command == .action(.settings(.deskLayout), dir: nil))
        #expect(parse("sanduhr://debug/action?name=settings&arg=updates").command == .action(.settings(.updates), dir: nil))
        #expect(parse("sanduhr://debug/action?name=settings&arg=about").command == .action(.settings(.about), dir: nil))
        #expect(parse("sanduhr://debug/action?name=settings").command == .action(.settings(nil), dir: nil))
        #expect(parse("sanduhr://debug/action?name=close-settings").command == .action(.closeSettings, dir: nil))
        #expect(parse("sanduhr://debug/action?name=refresh").command == .action(.refresh, dir: nil))
        #expect(parse("sanduhr://debug/action?name=test-alert").command == .action(.testAlert, dir: nil))
        #expect(parse("sanduhr://debug/action?name=pulse").command == .action(.pulse(.fiveHour), dir: nil))
        #expect(parse("sanduhr://debug/action?name=pulse&arg=seven_day").command == .action(.pulse(.sevenDay), dir: nil))
        #expect(parse("sanduhr://debug/action?name=tool&arg=deep-work").command == .action(.tool(.deepWork), dir: nil))
        #expect(parse("sanduhr://debug/action?name=tool&arg=pacing").command == .action(.tool(.pacing), dir: nil))
        #expect(parse("sanduhr://debug/action?name=tool&arg=snake").command == .action(.tool(.snake), dir: nil))
        #expect(parse("sanduhr://debug/action?name=desk&arg=on").command == .action(.desk(true), dir: nil))
        #expect(parse("sanduhr://debug/action?name=desk&arg=off").command == .action(.desk(false), dir: nil))
        #expect(parse("sanduhr://debug/action?name=notch&arg=on").command == .action(.notch(true), dir: nil))
        // Issue #119: the top-center pill's switch, and the override that draws it on a notched Mac.
        #expect(parse("sanduhr://debug/action?name=notch-pill&arg=on").command == .action(.notchPill(.on), dir: nil))
        #expect(parse("sanduhr://debug/action?name=notch-pill&arg=off").command == .action(.notchPill(.off), dir: nil))
        #expect(parse("sanduhr://debug/action?name=notch-pill&arg=FORCE").command == .action(.notchPill(.force), dir: nil))
        #expect(parse("sanduhr://debug/action?name=notch-pill").error == "notch-pill needs arg=on, off or force")
        #expect(parse("sanduhr://debug/action?name=notch-pill&arg=maybe").error == "notch-pill needs arg=on, off or force")
        #expect(parse("sanduhr://debug/action?name=just-the-desk&arg=on").command == .action(.justTheDesk(on: true), dir: nil))
        #expect(parse("sanduhr://debug/action?name=just-the-desk&arg=OFF").command == .action(.justTheDesk(on: false), dir: nil))
        #expect(parse("sanduhr://debug/action?name=just-the-desk").error == "just-the-desk needs arg=on or off")
        #expect(parse("sanduhr://debug/action?name=just-the-desk&arg=maybe").error == "just-the-desk needs arg=on or off")
        #expect(parse("sanduhr://debug/action?name=camera-light&arg=on").command == .action(.cameraLight(true), dir: nil))
        #expect(parse("sanduhr://debug/action?name=camera-light&arg=off").command == .action(.cameraLight(false), dir: nil))
        #expect(parse("sanduhr://debug/action?name=glow").command == .action(.glow(.alert), dir: nil))
        #expect(parse("sanduhr://debug/action?name=glow&arg=meeting").command == .action(.glow(.meeting), dir: nil))
        #expect(parse("sanduhr://debug/action?name=glow&arg=CAMERA").command == .action(.glow(.camera), dir: nil))
        // 2.49: a ready-made look by id, and Put my Desk back. An unknown id parses; the hook answers it as an error.
        #expect(parse("sanduhr://debug/action?name=look&arg=fold").command == .action(.look("fold"), dir: nil))
        #expect(parse("sanduhr://debug/action?name=look&arg=Quiet-Corner").command == .action(.look("quiet-corner"), dir: nil))
        #expect(parse("sanduhr://debug/action?name=look&arg=put-back").command == .action(.lookPutBack, dir: nil))
        #expect(parse("sanduhr://debug/action?name=look").error?.hasPrefix("look needs arg=<look id> (one of fold, ice, terminal") == true)
        #expect(parse("sanduhr://debug/action?name=look&arg=../x").command == nil)
        #expect(DebugAction.names.contains("look"))
        #expect(parse("sanduhr://debug/action?name=theme&arg=match-desk").command == .action(.theme("match-desk"), dir: nil))
        #expect(parse("sanduhr://debug/action?name=theme&arg=Obsidian").command == .action(.theme("obsidian"), dir: nil))
        #expect(parse("sanduhr://debug/action?name=account&arg=next").command == .action(.cycleAccount, dir: nil))
        #expect(parse("sanduhr://debug/action?name=usage").command == .action(.usage(.overview), dir: nil))
        #expect(parse("sanduhr://debug/action?name=usage&arg=Sessions").command == .action(.usage(.sessions), dir: nil))
        #expect(parse("sanduhr://debug/action?name=usage&arg=trends").command == .action(.usage(.trends), dir: nil))
        #expect(parse("sanduhr://debug/action?name=settings&arg=usage").command == .action(.settings(.usage), dir: nil))
        // Item 57: open or close What's New; nothing is recorded as seen.
        #expect(parse("sanduhr://debug/action?name=whats-new").command == .action(.whatsNew(true), dir: nil))
        #expect(parse("sanduhr://debug/action?name=close-whats-new").command == .action(.whatsNew(false), dir: nil))
        // Item 61: open the tour at step 1 or a given step, or close it; nothing is recorded.
        #expect(parse("sanduhr://debug/action?name=tour").command == .action(.tour(step: 1), dir: nil))
        #expect(parse("sanduhr://debug/action?name=tour-step&arg=3").command == .action(.tour(step: 3), dir: nil))
        #expect(parse("sanduhr://debug/action?name=close-tour").command == .action(.closeTour, dir: nil))
        // Item 60: Arrange mode's steps; hide and show are the piece's Hide and the strip's Show.
        #expect(parse("sanduhr://debug/action?name=desk-arrange&arg=hide").command == .action(.deskArrange(.hide), dir: nil))
        #expect(parse("sanduhr://debug/action?name=desk-arrange&arg=show").command == .action(.deskArrange(.show), dir: nil))
        #expect(parse("sanduhr://debug/action?name=desk-arrange&arg=hidden").error == "desk-arrange needs arg=start, test, hide, show, done or cancel")
        #expect(parse("sanduhr://debug/action?name=tour-step").error == "tour-step needs arg=<step number from 1>")
        #expect(parse("sanduhr://debug/action?name=tour-step&arg=0").error == "tour-step needs arg=<step number from 1>")
    }

    @Test func badActionsKeepTheDirForTheError() {
        let r = parse("sanduhr://debug/action?name=explode&dir=/tmp/d")
        #expect(r.command == nil)
        #expect(r.dir == "/tmp/d")
        #expect(r.error?.hasPrefix("unknown action: explode") == true)
        #expect(parse("sanduhr://debug/action?name=desk").error == "desk needs arg=on or arg=off")
        #expect(parse("sanduhr://debug/action?name=camera-light").error == "camera-light needs arg=on or arg=off")
        #expect(parse("sanduhr://debug/action?name=glow&arg=sound").error == "glow needs arg=alert, meeting, camera, claude-waiting or claude-done")
        #expect(parse("sanduhr://debug/action?name=usage&arg=ledger").error == "usage needs arg=overview, trends, sessions or meters")
        #expect(parse("sanduhr://debug/action?name=theme").error == "theme needs arg=<theme id>")
        // Only cycling: no hook adds, renames, signs out or removes an account.
        #expect(parse("sanduhr://debug/action?name=account").error == "account needs arg=next")
        #expect(parse("sanduhr://debug/action?name=account&arg=remove").error == "account needs arg=next")
        #expect(parse("sanduhr://debug/action?name=tool&arg=hammer").error == "tool needs arg=deep-work, pacing or snake")
        #expect(parse("sanduhr://debug/action?name=settings&arg=nowhere").error?.hasPrefix("unknown settings section") == true)
        #expect(parse("sanduhr://debug/action?name=pulse&arg=hourly").error == "unknown tier: hourly")
        #expect(parse("sanduhr://debug/action").error == "action needs name=<action>")
        #expect(parse("sanduhr://debug/launch").error == "unknown debug command: launch")
        #expect(parse("sanduhr://debug").error == "no debug command")
    }
}

@Suite("Claude Usage page state")
struct UsagePageStateTests {
    @Test func stateYAMLSaysOpenAndTabOnly() {
        let yaml = YAMLEmitter.emit(.object([("usage_page", DebugState.usagePageYAML(open: true, tab: .sessions))]))
        #expect(yaml == "usage_page:\n  open: true\n  tab: sessions\n")
        #expect(UsageTab.allCases.map(\.rawValue) == ["overview", "trends", "sessions", "meters"])
    }

    @Test func stateYAMLCountsIntegrationsWithoutPaths() {
        let yaml = YAMLEmitter.emit(.object([("integrations", DebugState.integrationsYAML(mcp: 2, statusline: 1, meters: 3, hooks: 4))]))
        #expect(yaml == "integrations:\n  mcp_installed: 2\n  statusline_installed: 1\n  meters_installed: 3\n  hooks_installed: 4\n")
    }
}

@Suite("YAML emitter")
struct YAMLEmitterTests {
    func emit(_ n: YAMLNode) -> String { YAMLEmitter.emit(n) }

    @Test func plainStringsStayPlain() {
        for s in ["Sanduhr Settings", "AXToggle", "Weekly — All Models", "Settings…", "hello world", "a-b", "x.y"] {
            #expect(YAMLEmitter.scalar(s) == s, "\(s)")
        }
    }

    @Test func stringsThatNeedQuotes() {
        #expect(YAMLEmitter.scalar("") == "\"\"")
        #expect(YAMLEmitter.scalar("Resets: today") == "\"Resets: today\"")
        #expect(YAMLEmitter.scalar("ends with:") == "\"ends with:\"")
        #expect(YAMLEmitter.scalar("a # comment") == "\"a # comment\"")
        #expect(YAMLEmitter.scalar("- dash") == "\"- dash\"")
        #expect(YAMLEmitter.scalar("*star") == "\"*star\"")
        #expect(YAMLEmitter.scalar("@at") == "\"@at\"")
        #expect(YAMLEmitter.scalar("'single'") == "\"'single'\"")
        #expect(YAMLEmitter.scalar("say \"hi\"") == "say \"hi\"")   // inner quotes are fine plain
        #expect(YAMLEmitter.scalar("\"lead") == "\"\\\"lead\"")
        #expect(YAMLEmitter.scalar(" padded") == "\" padded\"")
        #expect(YAMLEmitter.scalar("two\nlines") == "\"two\\nlines\"")
        #expect(YAMLEmitter.scalar("tab\there") == "\"tab\\there\"")
        #expect(YAMLEmitter.scalar("back\\slash: x") == "\"back\\\\slash: x\"")
        #expect(YAMLEmitter.scalar("bell\u{07}") == "\"bell\\u0007\"")
        #expect(YAMLEmitter.scalar("a, b") == "\"a, b\"")
        #expect(YAMLEmitter.scalar("[x]") == "\"[x]\"")
    }

    @Test func wordsAndNumbersThatWouldChangeType() {
        for s in ["true", "False", "yes", "No", "on", "OFF", "y", "n", "null", "~", ".inf", ".nan", "<<"] {
            #expect(YAMLEmitter.scalar(s) == "\"\(s)\"", "\(s)")
        }
        for s in ["1", "42", "3.5", "-1", "+2", ".5", "2026-10-02", "0x1F", "1e3", "10:30"] {
            #expect(YAMLEmitter.scalar(s) == "\"\(s)\"", "\(s)")
        }
    }

    @Test func numbers() {
        #expect(YAMLEmitter.number(12) == "12")
        #expect(YAMLEmitter.number(-3) == "-3")
        #expect(YAMLEmitter.number(0.5) == "0.5")
        #expect(YAMLEmitter.number(0.123456) == "0.1235")
        #expect(YAMLEmitter.number(-0.00001) == "0")
        #expect(YAMLEmitter.number(.nan) == ".nan")
        #expect(YAMLEmitter.number(.infinity) == ".inf")
        #expect(YAMLEmitter.number(-.infinity) == "-.inf")
    }

    @Test func scalarsAtTheTop() {
        #expect(emit(.string("x")) == "x\n")
        #expect(emit(.int(3)) == "3\n")
        #expect(emit(.bool(true)) == "true\n")
        #expect(emit(.null) == "null\n")
        #expect(emit(.list([])) == "[]\n")
        #expect(emit(.map([])) == "{}\n")
    }

    @Test func nestedMapsAndLists() {
        let node: YAMLNode = .list([
            .object([
                ("window", .string("settings")),
                ("title", .string("Sanduhr Settings")),
                ("frame", .rect(CGRect(x: 10, y: 20, width: 760, height: 600.5))),
                ("visible", .bool(true)),
                ("tree", .list([
                    .object([
                        ("role", .string("AXCheckBox")),
                        ("label", .string("Extend the camera notch")),
                        ("value", .int(1)),
                        ("children", .list([.object([("role", .string("AXStaticText"))])])),
                    ]),
                ])),
                ("empty", .list([])),
            ]),
        ])
        #expect(emit(node) == """
        - window: settings
          title: Sanduhr Settings
          frame: [10, 20, 760, 600.5]
          visible: true
          tree:
            - role: AXCheckBox
              label: Extend the camera notch
              value: 1
              children:
                - role: AXStaticText
          empty: []

        """)
    }

    @Test func mapsOfMapsAndListsOfStringsAndLists() {
        let node: YAMLNode = .object([
            ("alerts", .object([("enabled", .bool(false)), ("sound", .string("default"))])),
            ("names", .list([.string("a: b"), .string("plain")])),
            ("grid", .list([.list([.int(1), .int(2)]), .list([.string("x")])])),
            ("nothing", .null),
            ("dropped", nil),
        ])
        #expect(emit(node) == """
        alerts:
          enabled: false
          sound: default
        names:
          - "a: b"
          - plain
        grid:
          - [1, 2]
          -
            - x
        nothing: null

        """)
    }

    @Test func emptyTextIsLeftOut() {
        #expect(YAMLNode.text(nil) == nil)
        #expect(YAMLNode.text("") == nil)
        #expect(YAMLNode.text("x") == .string("x"))
    }
}

@Suite("Debug state and tree")
struct DebugStateTests {
    func meter(_ tier: Tier, _ pct: Int, pace: Double?) -> DeskMeterRow {
        DeskMeterRow(tier: tier, label: tier.label, percent: pct, fill: Double(pct) / 100, pace: pace, reset: "Today 5:00 PM")
    }

    @Test func stateKeysInOrder() {
        var s = DebugStateInput()
        s.deskEnabled = true
        s.deskRunning = true
        s.layout = "message:tl clock:bl meters:bl meetings:bl"
        s.widgetVisible = true
        s.widgetVisibility = .whileDeskOff
        s.settingsOpen = true
        s.settingsSection = .notch
        s.settingsPreview = SettingsPreviewKind.of(.notch)
        s.meters = [meter(.fiveHour, 7, pace: 0.25), meter(.sevenDay, 63, pace: nil)]
        s.meetingsCount = 2
        s.lastFetch = Date(timeIntervalSince1970: 0)
        s.activeTool = "snake"
        s.pulseCount = 3
        s.glowCount = 2
        s.glowShape = .plain
        s.glowSwitches = NotchGlowSwitches(alerts: true, meetings: false, camera: true)
        s.theme = "aurora"
        s.menuBar = .rotate
        s.notchRight = .message
        s.cameraLight = true
        s.menu = SanduhrMenu.groups(widgetVisible: true, deepWork: false, pacing: true, snake: false)
        s.version = "2.1.0"
        s.build = "3"
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        let keys = yaml.split(separator: "\n").filter { !$0.hasPrefix(" ") && !$0.hasPrefix("-") }
            .map { String($0.split(separator: ":")[0]) }
        #expect(keys == ["desk_enabled", "desk_running", "layout", "desk_pieces", "companion", "widgets", "launcher", "desk_arrange", "desk", "notch", "has_notch",
                         "notch_pill", "notch_left", "notch_right", "notch_strip", "camera_in_use", "camera_light", "now_playing", "now_playing_idle", "notch_shows", "widget_visible", "widget_visibility",
                         "menu_bar", "menu_bar_item", "settings_open", "settings_section", "settings_anchor", "settings_anchor_visible", "usage_page", "meters", "widget_warnings", "hidden_limits",
                         "temporary_limits", "silenced_limits", "meetings_count", "desk_frames", "desk_frames_ok", "desk_frames_problem", "desk_piece_clicks", "desk_plate", "desk_under_icons", "oled_care", "dock", "alerts",
                         "last_fetch", "active_tool", "pacing_pinned", "pulse_count", "glow_count", "glow_shape", "glow_alerts", "glow_meetings",
                         "glow_camera", "glow_claude_waiting", "glow_claude_done", "theme", "menu", "menu_submenus", "credentials_store", "account_ref", "accounts_count", "plan", "history_days", "data",
                         "local_activity", "vault", "integrations", "pending_suggestions", "follow", "follow_paused", "snapshots", "seats", "version", "build", "whats_new", "tour", "watchers", "av_indicators", "settings_preview", "settings_preview_folded", "mods_page", "mods_config", "message_editor", "hot_keys", "meter_history", "lock_line", "just_the_desk", "demo", "drawers", "setup", "reset_dry_run", "sources", "codex", "widget_sources", "menu_bar_display", "footer", "vault_agents", "agent_notifications", "turn_cards", "agent_watch"])
        #expect(yaml.contains("just_the_desk: false\ndemo:\n"))
        #expect(yaml.contains("\nreset_dry_run: null\nsources:\n"))
        #expect(yaml.contains("settings_section: notch\nsettings_anchor: null\nsettings_anchor_visible: null\nusage_page:\n  open: false\n  tab: overview\nmeters:"))
        #expect(yaml.contains("hot_keys:\n  join: true\n  settings: true\n  registered: 0\n  join_keys: ⌥J\n  settings_keys: ⌥S\n  join_taken: false\n  settings_taken: false\n"))
        #expect(yaml.contains("  settings_clash: null\n  check_app_menus: false\n  app_menus_trusted: false\nmeter_history:"))
        #expect(yaml.contains("  shown: none\n  place: besideRight\n"))
        #expect(yaml.contains("settings_preview: notch"))
        // Slice 4: demo mode, flags and counts only ("active", since Ruby's YAML reads a bare "on" as true).
        #expect(yaml.contains("demo:\n  active: false\n  widget_tiers: 0\n  desk_line: false\n  notch_meters: false\n  accounts: 0\n  usage_rows: 0"))
        #expect(yaml.contains("widget_visible: true\nwidget_visibility: whileDeskOff\nmenu_bar: rotate\nmenu_bar_item: shown\nsettings_open: true\n"))
        #expect(yaml.contains("notch_left: meetingOrTime\nnotch_right: message\nnotch_strip: meetingOrMeters\ncamera_in_use: false\ncamera_light: true\nnow_playing:\n"))
        #expect(yaml.contains("pulse_count: 3\nglow_count: 2\nglow_shape: plain\nglow_alerts: true\nglow_meetings: false\nglow_camera: true\nglow_claude_waiting: false\nglow_claude_done: false\ntheme: aurora\nmenu:\n"))
        #expect(yaml.contains("layout: message:tl") == false)   // the colons force quotes
        #expect(yaml.contains("layout: \"message:tl clock:bl meters:bl meetings:bl\"\n"))
        #expect(yaml.contains("""
        meters:
          - tier: five_hour
            label: Session (5hr)
            percent: 7
            fill: 0.07
            pace: 0.25
            reset: "Today 5:00 PM"
            warning: false
          - tier: seven_day
        """))
        #expect(yaml.contains("    pace: null\n"))
        #expect(yaml.contains("last_fetch: \"1970-01-01T00:00:00Z\"\n"))
        #expect(yaml.contains("credentials_store: file\naccount_ref: null\naccounts_count: 0\nplan: null\nhistory_days: 30\ndata:\n  activity: \"off\"\n  names: names\n  share: \"off\"\n  folder_linked: false\nlocal_activity:\n  reading: false\n  events: 0\nvault:\n  recording: false\n  months: 0\n  last_ingest_ok: false\nintegrations:\n  mcp_installed: 0\n  statusline_installed: 0\n  meters_installed: 0\n  hooks_installed: 0\npending_suggestions:\n  messages: false\n  theme: false\n  widget: false\n  desk: false\nfollow: false\nfollow_paused: false\nsnapshots: 0\nseats: 0\nversion: \"2.1.0\"\n"))
        #expect(yaml.contains("version: \"2.1.0\"\nbuild: \"3\"\nwhats_new:\n  last_seen: null\n  pending: 0\n  open: false\n  hide_after_updates: false\n"))
        #expect(yaml.contains("tour:\n  open: false\n  step: 0\n  steps_shown: 0\n  done: false\n  pending: false\n"))
        #expect(yaml.contains("""
          - header: Tools
            items:
              - title: Deep Work
                checked: false
              - title: Pacing Calculators
                checked: true
        """))
    }

    @Test func warningRowShowsInMeters() {
        var s = DebugStateInput()
        var row = meter(.sevenDay, 92, pace: nil)
        row.warning = true
        s.meters = [row]
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("    reset: \"Today 5:00 PM\"\n    warning: true\n"))
    }

    @Test func widgetWarningsListTheTiers() {
        var s = DebugStateInput()
        s.widgetWarnings = [.sevenDay, .sevenDayOpus]
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("widget_warnings:\n  - seven_day\n  - seven_day_opus\nhidden_limits: []\ntemporary_limits: []\nsilenced_limits: []\nmeetings_count: 0\n"))
        #expect(YAMLEmitter.emit(DebugState.yaml(DebugStateInput())).contains("widget_warnings: []\n"))
        var hidden = DebugStateInput()
        hidden.hiddenLimits = [.iguanaNecktie]
        #expect(YAMLEmitter.emit(DebugState.yaml(hidden)).contains("hidden_limits:\n  - iguana_necktie\ntemporary_limits: []\n"))
        var temporary = DebugStateInput()
        temporary.temporaryLimits = [.sevenDayOpus, .iguanaNecktie]
        #expect(YAMLEmitter.emit(DebugState.yaml(temporary))
            .contains("temporary_limits:\n  - seven_day_opus\n  - iguana_necktie\nsilenced_limits: []\n"))
        var silenced = DebugStateInput()
        silenced.silencedLimits = [.fiveHour, .sevenDay]
        #expect(YAMLEmitter.emit(DebugState.yaml(silenced)).contains("silenced_limits:\n  - five_hour\n  - seven_day\nmeetings_count: 0\n"))
    }

    @Test func deskFramesListKindsKeysAndRoundedFrames() {
        var s = DebugStateInput()
        s.deskFrames = [
            DeskElement(kind: .meters, frame: CGRect(x: 52.4, y: 880.6, width: 358.5, height: 120)),
            DeskElement(kind: .meterRow, key: "five_hour", frame: CGRect(x: 52, y: 881, width: 358, height: 50)),
            DeskElement(kind: .meetingRow, key: "0", frame: CGRect(x: 52, y: 1010, width: 300, height: 25), clickable: false),
        ]
        s.deskFramesProblem = "meters frame empty"
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("""
        desk_frames:
          - kind: meters
            clickable: true
            frame: [52, 881, 359, 120]
          - kind: meter_row
            key: five_hour
            clickable: true
            frame: [52, 881, 358, 50]
          - kind: meeting_row
            key: "0"
            clickable: false
            frame: [52, 1010, 300, 25]
        desk_frames_ok: false
        desk_frames_problem: meters frame empty
        """))
        let empty = YAMLEmitter.emit(DebugState.yaml(DebugStateInput()))
        #expect(empty.contains("desk_frames: []\ndesk_frames_ok: true\ndesk_frames_problem: null\n"))
    }

    /// Issue #119: the top-center pill's switch, override, whether it shows and its frame, as a
    /// four-number list from the primary screen's top left; null while it is not up. The `on` key
    /// is quoted: bare, Ruby's YAML would read it as true.
    @Test func theNotchPillReportsItsSwitchOverrideAndFrame() {
        var s = DebugStateInput()
        s.notchPill = NotchPillDebug(on: true, forced: true, shown: true,
                                     frame: CGRect(x: 760.4, y: 0, width: 400, height: 24.6))
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("has_notch: false\nnotch_pill:\n  \"on\": true\n  forced: true\n  shown: true\n  frame: [760, 0, 400, 25]\nnotch_left:"))
        let rest = YAMLEmitter.emit(DebugState.yaml(DebugStateInput()))
        #expect(rest.contains("notch_pill:\n  \"on\": false\n  forced: false\n  shown: false\n  frame: null\n"))
    }

    /// #137: the lock screen line's switch, the composed text and its length. The `on` key is quoted.
    @Test func theLockLineReportsItsSwitchTextAndLength() {
        var s = DebugStateInput()
        s.lockLine = LockLineDebug(on: true, text: "Claude 42% · 1 waiting for you")
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("lock_line:\n  \"on\": true\n  helper: \"off\"\n  text: Claude 42% · 1 waiting for you\n  length: 30\njust_the_desk:"))
        let rest = YAMLEmitter.emit(DebugState.yaml(DebugStateInput()))
        #expect(rest.contains("lock_line:\n  \"on\": false\n  helper: \"off\"\n  text: \"\"\n  length: 0\n"))
    }

    /// Drawers: the switch (quoted), the count, files per drawer as numbers, the permission
    /// and the two flags, in this order.
    @Test func drawersReportCountsAndFlags() {
        var s = DebugStateInput()
        s.drawers = DrawersDebug(on: true, files: [3, 0, 12], permission: "unknown", reviewPending: true, journalOpen: false)
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("demo:\n"))
        #expect(yaml.contains("drawers:\n  \"on\": true\n  drawers: 3\n  files: [3, 0, 12]\n  permission: unknown\n  review_pending: true\n  journal_open: false\nsetup:"))
        let rest = YAMLEmitter.emit(DebugState.yaml(DebugStateInput()))
        #expect(rest.contains("drawers:\n  \"on\": false\n  drawers: 0\n  files: []\n  permission: unknown\n  review_pending: false\n  journal_open: false\n"))
    }

    /// A drawer and a file named like a secret never reach state.yaml: a real service holds an owned
    /// drawer and a view drawer with those names, and the emitted document carries only counts.
    @MainActor
    @Test func drawersNeverLeakANameOrAPath() {
        let fx = DrawerFixture(), scratch = DrawerScratchDefaults(), probe = ServiceProbe()
        fx.write("Home/Desktop/sk-ant-api03-SECRET.pdf")
        fx.write("Home/Private Stuff/sk-ant-api03-SECRET.txt")
        let service = DrawerService(defaults: scratch.defaults, desktop: fx.desktop, home: fx.home, store: fx.store,
                                    turnDeskOn: { probe.on() })
        service.turnOn()
        #expect(service.addViewDrawer(folder: fx.home + "/Private Stuff", name: "Private Stuff") == nil)
        service.sort()
        var s = DebugStateInput()
        s.drawers = DrawersDebug.of(service)
        var yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("drawers:\n  \"on\": true\n  drawers: 1\n  files: [1]\n  permission: granted\n  review_pending: true\n  journal_open: false\n"))
        service.apply()
        s.drawers = DrawersDebug.of(service)
        yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("  drawers: 2\n  files: [1, 1]\n  permission: granted\n  review_pending: false\n"))
        for word in ["sk-ant", "SECRET", "Private", "Stuff", ".pdf", ".txt", "Documents", "documents", "Drawers", fx.base.path, fx.home] {
            #expect(!yaml.contains(word), "leaked \(word)")
        }
    }

    /// The `drawers` action takes on, sort, apply and off, and refuses anything else.
    @Test func theDrawersActionParses() {
        for (arg, step) in [("on", DebugAction.DrawersStep.on), ("sort", .sort), ("apply", .apply), ("off", .off)] {
            guard case .success(let a) = DebugLink.action("drawers", arg: arg) else { Issue.record("refused \(arg)"); continue }
            #expect(a == .drawers(step))
        }
        for arg in [nil, "", "now", "Private Stuff"] {
            if case .success = DebugLink.action("drawers", arg: arg) { Issue.record("accepted \(arg ?? "nil")") }
        }
        #expect(DebugAction.names.contains("drawers"))
    }

    /// Set up Sanduhr: five booleans, in this order, from the stored setup and the live switches.
    @Test func setupReportsFiveBooleans() {
        var s = DebugStateInput()
        s.setup = SetupDebug(desktop: true, drawers: false, usage: true, migrated: true, pending: false)
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("setup:\n  desktop: true\n  drawers: false\n  usage: true\n  migrated: true\n  pending: false\nreset_dry_run:"))
        let rest = YAMLEmitter.emit(DebugState.yaml(DebugStateInput()))
        #expect(rest.contains("setup:\n  desktop: false\n  drawers: false\n  usage: false\n  migrated: false\n  pending: false\n"))
    }

    @Test func setupDebugReadsTheStoredSetup() {
        // No stored setup: a first run's ticks (desktop and drawers, no usage), and the screen is due.
        #expect(SetupDebug.of(stored: nil, drawersOn: false, deskEnabled: true, migrated: false)
                == SetupDebug(desktop: true, drawers: false, usage: false, migrated: false, pending: true))
        // Desktop reads ticked only while the Desk runs; usage follows the stored Claude entry.
        let stored = SetupSettings(desktop: true, usage: [SetupSettings.claude: true])
        #expect(SetupDebug.of(stored: stored, drawersOn: true, deskEnabled: false, migrated: true)
                == SetupDebug(desktop: false, drawers: true, usage: true, migrated: true, pending: false))
        #expect(SetupDebug.of(stored: stored.withClaude(false), drawersOn: false, deskEnabled: true, migrated: true).usage == false)
    }

    /// The `setup` action takes desktop and usage, on or off, and refuses drawers and anything else.
    @Test func theSetupActionParses() {
        func parsed(_ arg: String?) -> DebugAction? {
            if case .success(let a) = DebugLink.action("setup", arg: arg) { return a }
            return nil
        }
        #expect(parsed("desktop=on usage=off") == .setup(desktop: true, usage: false))
        #expect(parsed("usage=on") == .setup(desktop: nil, usage: true))
        #expect(parsed("DESKTOP=OFF") == .setup(desktop: false, usage: nil))
        #expect(parsed("codex=on") == .setup(desktop: nil, usage: nil, codex: true))
        #expect(parsed("usage=on codex=off desktop=on") == .setup(desktop: true, usage: true, codex: false))
        for arg in [nil, "", "drawers=on", "desktop=on drawers=off", "desktop", "desktop=maybe", "usage=on usage=off",
                    "claude=on", "desktop=true", "on", "Private Stuff", "codex=on codex=off", "codex=maybe"] {
            #expect(parsed(arg) == nil, "accepted \(arg ?? "nil")")
        }
        if case .failure(let e) = DebugLink.action("setup", arg: "drawers=on") {
            #expect(e.message == "setup does not set drawers; use the drawers action")
        } else { Issue.record("drawers accepted") }
        #expect(DebugAction.names.contains("setup"))
    }

    /// Item 56: the Dock's side and auto-hide, and the inset the Desk applies now.
    @Test func dockFollowsTheDeskFrames() {
        var s = DebugStateInput()
        s.dock = DockDebug(side: .left, autohide: true, inset: 73)
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("desk_frames_problem: null\ndesk_piece_clicks: true\ndesk_plate: false\ndesk_under_icons: false\noled_care: false\ndock:\n  side: left\n  autohide: true\n  inset: 73\nalerts:\n"))
        let rest = YAMLEmitter.emit(DebugState.yaml(DebugStateInput()))
        #expect(rest.contains("dock:\n  side: bottom\n  autohide: false\n  inset: 0\n"))
    }

    /// 2.49: `desk:` holds the saved glow, its strength, the untouched look and the last look hook's line.
    @Test func deskLookState() {
        let rest = YAMLEmitter.emit(DebugState.yaml(DebugStateInput()))
        #expect(rest.contains("desk_arrange:\n"))
        #expect(rest.contains("\ndesk:\n  glow: false\n  glow_strength: 0.6\n  look: null\n  look_line: null\n  designs_count: 0\nnotch:"))
        var s = DebugStateInput()
        s.deskLook = DeskLookDebug(glow: true, glowStrength: 0.8, look: "marquee", lookLine: "Marquee is on your Desk.", designsCount: 3)
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("\ndesk:\n  glow: true\n  glow_strength: 0.8\n  look: marquee\n  look_line: Marquee is on your Desk.\n  designs_count: 3\n"))
    }

    /// Part 1 of the Launcher: `launcher:` is counts and on/off only, never a target or a label.
    @Test func snapshotCountsOnly() {
        let rest = YAMLEmitter.emit(DebugState.yaml(DebugStateInput()))
        #expect(rest.contains("\nlauncher:\n  buttons: 0\n  roaming: 0\n  guard: false\n"))
        let model = LauncherModel(orientation: .row, buttons: [
            LauncherButton(kind: .link, target: "https://example.com/private-path", label: "Secret label"),
            LauncherButton(kind: .app, macTarget: "com.example.Hidden"),
        ])
        var s = DebugStateInput()
        s.launcher = LauncherDebug(model: model)
        #expect(s.launcher == LauncherDebug(buttons: 2, roaming: 0, guard: false))
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("\nlauncher:\n  buttons: 2\n  roaming: 0\n  guard: false\n"))
        for secret in ["private-path", "Secret label", "com.example.Hidden", "example.com"] {
            #expect(!yaml.contains(secret), "\(secret)")
        }
    }

    @Test func launcherTestHookParses() {
        #expect(DebugAction.names.contains("launcher-test"))
        for (word, want) in [("add-app", DebugAction.LauncherTest.addApp), ("ADD-LINK", .addLink), ("clear", .clear)] {
            guard case .success(.launcherTest(let got)) = DebugLink.action("launcher-test", arg: word) else {
                Issue.record("launcher-test arg=\(word) should parse"); continue
            }
            #expect(got == want)
        }
        guard case .failure = DebugLink.action("launcher-test", arg: nil) else { Issue.record("no arg should fail"); return }
        guard case .failure = DebugLink.action("launcher-test", arg: "add-folder") else { Issue.record("bad arg should fail"); return }
    }

    @Test func emptyState() {
        let yaml = YAMLEmitter.emit(DebugState.yaml(DebugStateInput()))
        #expect(yaml.contains("layout: null\n"))
        #expect(yaml.contains("settings_section: null\n"))
        #expect(yaml.contains("settings_preview: null"))
        #expect(yaml.contains("meters: []\n"))
        #expect(yaml.contains("last_fetch: null\n"))
        #expect(yaml.contains("active_tool: null\n"))
        #expect(yaml.contains("""
        alerts:
          enabled: false
          session_line: 80
          weekly_line: 80
        """))
        #expect(yaml.contains("  delivery: banner\n  quiet_enabled: false\n  quiet_start: 1320\n  quiet_end: 420\n  sound: default\n"))
    }

    @Test func recognizedTextLandsOnScreen() {
        // A box in the top-left quarter of a 400 x 200 window at (100, 50): Vision measures from
        // the bottom-left, the tree from the top-left.
        let area = CGRect(x: 100, y: 50, width: 400, height: 200)
        #expect(DebugTree.screenRect(normalized: CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5), in: area)
                == CGRect(x: 100, y: 50, width: 200, height: 100))
        #expect(DebugTree.screenRect(normalized: CGRect(x: 0.25, y: 0, width: 0.5, height: 0.1), in: area)
                == CGRect(x: 200, y: 230, width: 200, height: 20))
    }

    @Test func topLeftFrames() {
        // A 1000-point-tall primary screen: a window 100 tall at y 50 (bottom-left) sits 850 down.
        #expect(DebugTree.topLeft(CGRect(x: 10, y: 50, width: 200, height: 100), primaryHeight: 1000)
                == CGRect(x: 10, y: 850, width: 200, height: 100))
    }

    @Test func uniqueWindowNames() {
        #expect(DebugTree.uniqueNames(["widget", "sheet", "desk", "sheet", "sheet"])
                == ["widget", "sheet", "desk", "sheet-2", "sheet-3"])
        #expect(DebugTree.uniqueNames([]) == [])
    }

    @Test func accessibilityValues() {
        #expect(DebugTree.value(NSNumber(value: true)) == .int(1))
        #expect(DebugTree.value(NSNumber(value: false)) == .int(0))
        #expect(DebugTree.value(NSNumber(value: 42)) == .int(42))
        #expect(DebugTree.value(NSNumber(value: 0.25)) == .double(0.25))
        #expect(DebugTree.value("text") == .string("text"))
        #expect(DebugTree.value("") == nil)
        #expect(DebugTree.value(NSAttributedString(string: "rich")) == .string("rich"))
        #expect(DebugTree.value(nil) == nil)
        #expect(DebugTree.value(CGRect.zero) == nil)
    }

    @Test func nodesLeaveOutWhatIsEmpty() {
        let leaf = DebugTreeNode(role: "AXStaticText", label: nil, value: .string("7%"),
                                 frame: CGRect(x: 1, y: 2, width: 3, height: 4))
        let window = DebugWindowEntry(name: "widget", windowID: 42, title: "", frame: .zero,
                                      visible: true, tree: [DebugTreeNode(role: "AXGroup", label: "Cards", children: [leaf])])
        #expect(YAMLEmitter.emit(.list([window.yaml])) == """
        - window: widget
          window_id: 42
          frame: [0, 0, 0, 0]
          visible: true
          tree:
            - role: AXGroup
              label: Cards
              enabled: true
              frame: [0, 0, 0, 0]
              children:
                - role: AXStaticText
                  value: "7%"
                  enabled: true
                  frame: [1, 2, 3, 4]

        """)
    }
}

@Suite("Drawers debug action guard")
struct DebugDrawersGuardTests {
    /// Without a stand-in Desktop the action would sort the real one: it is refused.
    @Test func theActionNeedsTheStandInDesktop() {
        #expect(!DebugDrawersGuard.allowed(environment: [:]))
        #expect(!DebugDrawersGuard.allowed(environment: [DrawerDesktop.overrideVariable: "relative/path"]))
        #expect(DebugDrawersGuard.allowed(environment: [DrawerDesktop.overrideVariable: "/tmp/stand-in-desktop"], debugBuild: true))
        // A release build ignores the override, so the action would reach the real Desktop.
        #expect(!DebugDrawersGuard.allowed(environment: [DrawerDesktop.overrideVariable: "/tmp/stand-in-desktop"], debugBuild: false))
    }
}

@Suite("Widget file install debug hooks")
struct DebugWidgetFromFileTests {
    @Test func widgetFromFileTakesAnAbsoluteZipPath() {
        guard case .success(let a) = DebugLink.action("widget-from-file", arg: "/tmp/pack.zip") else { Issue.record("refused"); return }
        #expect(a == .widgetFromFile(path: "/tmp/pack.zip"))
        for arg in [nil, "", "pack.zip", "/tmp/pack.png", "fixtures/pack.zip"] {
            if case .success = DebugLink.action("widget-from-file", arg: arg) { Issue.record("accepted \(arg ?? "nil")") }
        }
        #expect(DebugAction.names.contains("widget-from-file"))
    }

    @Test func widgetRemoveTakesAPackId() {
        guard case .success(let a) = DebugLink.action("widget-remove", arg: "good-sprite") else { Issue.record("refused"); return }
        #expect(a == .widgetRemove(id: "good-sprite"))
        for arg in [nil, "", "../escape", "a/b", "two words"] {
            if case .success = DebugLink.action("widget-remove", arg: arg) { Issue.record("accepted \(arg ?? "nil")") }
        }
        #expect(DebugAction.names.contains("widget-remove"))
    }

    @Test func theWidgetsSectionWritesPacksPickAndSentence() {
        let w = WidgetsDebug(installed: [.init(id: "good-sprite", kind: "sprite", source: "local")],
                             companionPick: "good-sprite", companionActive: "good-sprite", fileInstall: "Fixture sprite is on your Desk now.")
        #expect(YAMLEmitter.emit(WidgetsDebug.yaml(w)) == """
        installed:
          - id: good-sprite
            kind: sprite
            source: local
        companion_pick: good-sprite
        companion_active: good-sprite
        file_install: Fixture sprite is on your Desk now.

        """)
        #expect(YAMLEmitter.emit(WidgetsDebug.yaml(WidgetsDebug())).contains("installed: []\ncompanion_pick: null\ncompanion_active: null\nfile_install: null"))
    }
}

@Suite("Smoke fixture zips")
struct DebugSmokeFixtureZipTests {
    private static func zip(_ name: String) -> Data? {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../smoke/fixtures/widget-packs").standardized
        return try? Data(contentsOf: dir.appendingPathComponent(name + ".zip"))
    }

    /// scenarios/widget-from-file.yaml installs these two committed zips: the good one is a sprite the store takes as
    /// made here, the other is refused with the sentence the scenario matches. A rebuild with build.py keeps both true.
    @Test func theCommittedZipsDoWhatTheScenarioExpects() {
        guard let good = Self.zip("good-sprite"), let bad = Self.zip("bad-no-license") else { Issue.record("zips missing"); return }
        #expect(good.count < 8192 && bad.count < 8192)
        let root = WidgetTestRoot(), store = root.store()
        guard case .refused(let why) = WidgetFileInstall.install(zip: bad, store: store) else { Issue.record("bad zip installed"); return }
        #expect(why.contains("LICENSE is missing; every pack carries its own license text"))
        #expect(store.load().packs.isEmpty)
        guard case .installed(let m, _) = WidgetFileInstall.install(zip: good, store: store) else { Issue.record("good zip refused"); return }
        #expect(m.id == "good-sprite" && m.name == "Fixture sprite")
        #expect(store.load().find("good-sprite")?.source == .local)
    }
}

/// The smoke hooks for agent notifications (2.47.0): the `notify` action's words and refusals, and the three
/// state.yaml blocks (`agent_notifications`, `turn_cards`, `agent_watch`). Counts, names and times only.
@Suite("Agent notification debug hooks")
struct DebugAgentNotificationsTests {
    private func notify(_ arg: String?) -> DebugNotify? {
        if case .success(.notify(let n)) = DebugLink.action("notify", arg: arg) { return n }
        return nil
    }

    // MARK: Parsing

    @Test func aTurnEventParsesWithItsWords() {
        #expect(notify("agent=codex kind=finished session=s1 project=alpha duration=252")
                == .turn(agent: .codex, kind: .finished, session: "s1", project: "alpha", duration: 252))
        #expect(notify("AGENT=Claude Kind=Waiting")
                == .turn(agent: .claude, kind: .waiting, session: DebugNotify.defaultSession, project: nil, duration: nil))
        #expect(notify("agent=antigravity,kind=stopped,duration=0.5")
                == .turn(agent: .antigravity, kind: .stopped, session: DebugNotify.defaultSession, project: nil, duration: 0.5))
        for (word, kind) in [("started", AgentTurnEvent.Kind.started), ("finished", .finished), ("stopped", .stopped),
                             ("waiting", .waiting), ("idle", .idle)] {
            #expect(notify("agent=claude kind=\(word)")
                    == .turn(agent: .claude, kind: kind, session: DebugNotify.defaultSession, project: nil, duration: nil))
        }
        // A duration the board would not believe (negative, past a day) still parses: the smoke checks the card's clamp.
        #expect(notify("agent=codex kind=finished duration=-5")
                == .turn(agent: .codex, kind: .finished, session: DebugNotify.defaultSession, project: nil, duration: -5))
        #expect(notify("agent=codex kind=finished duration=999999")
                == .turn(agent: .codex, kind: .finished, session: DebugNotify.defaultSession, project: nil, duration: 999999))
        // A project and a session keep their case; every word may come in any order.
        #expect(notify("project=MyApp session=Run-2 kind=started agent=codex")
                == .turn(agent: .codex, kind: .started, session: "Run-2", project: "MyApp", duration: nil))
    }

    @Test func aPostParsesAsTheDarwinRoutingWouldRunIt() {
        #expect(notify("kind=post event=prompt") == .post(.prompt))
        #expect(notify("kind=POST event=Waiting") == .post(.waiting))
        #expect(notify("event=done kind=post") == .post(.done))
    }

    @Test func theNotifyActionRefusesWhatItCannotRead() {
        for arg in [nil, "", "agent=codex", "kind=finished", "agent=gemini kind=finished", "agent=codex kind=done",
                    "agent=codex kind=maybe", "agent=codex kind=finished duration=abc", "agent=codex kind=finished duration=",
                    "agent=codex kind=finished duration=inf", "agent=codex kind=finished duration=nan",
                    "agent=codex kind=finished agent=claude",
                    "agent=codex kind=finished color=red", "agent=codex kind=finished private",
                    "agent=codex kind=finished session=", "agent=codex kind=finished project=",
                    "kind=post", "kind=post event=idle", "kind=post event=finished",
                    "kind=post event=done agent=claude", "kind=post event=done session=s", "kind=post event=done duration=3",
                    "agent=claude kind=finished event=done"] {
            if case .success = DebugLink.action("notify", arg: arg) { Issue.record("accepted \(arg ?? "nil")") }
        }
        if case .failure(let e) = DebugLink.action("notify", arg: nil) {
            #expect(e.message.contains("agent=claude|codex|antigravity"))
            #expect(e.message.contains("kind=post"))
        } else { Issue.record("empty notify accepted") }
    }

    @Test func aNotifyLinkReachesTheAction() {
        let url = URL(string: "sanduhr://debug/action?name=notify&arg=agent%3Dcodex%20kind%3Dfinished%20project%3Dalpha%20duration%3D90&dir=/tmp/x")!
        let request = DebugLink.parse(url)
        #expect(request.error == nil)
        #expect(request.command == .action(.notify(.turn(agent: .codex, kind: .finished, session: DebugNotify.defaultSession,
                                                         project: "alpha", duration: 90)), dir: "/tmp/x"))
        #expect(DebugAction.names.contains("notify"))
    }

    @Test func aTurnBecomesTheEventTheNotifierSees() {
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        let n = DebugNotify.turn(agent: .codex, kind: .finished, session: "s1", project: "alpha", duration: 252)
        #expect(n.event(at: at) == AgentTurnEvent(agent: .codex, kind: .finished, project: "alpha", session: "s1", at: at, duration: 252))
        #expect(DebugNotify.post(.done).event(at: at) == nil)
    }

    // MARK: agent_notifications

    @Test func theLastDecisionCarriesTheFlagsAndTheWordsOfAPostedBanner() {
        let e = AgentTurnEvent(agent: .codex, kind: .finished, project: "alpha", session: "s1",
                               at: Date(timeIntervalSince1970: 0), duration: 252)
        let last = AgentNotificationsDebug.Last.of(
            e, NotificationDecision(banner: true, glow: true, card: true, glowColorHex: "#2FB5A3"))
        #expect(last == .init(agent: "codex", kind: "finished", banner: true, glow: true, card: true,
                              glowColor: "#2FB5A3", title: "Codex finished", body: "alpha, 4m 12s"))
        // No banner posted: no words, as nothing was said.
        let quiet = AgentNotificationsDebug.Last.of(e, .none)
        #expect(quiet.banner == false && quiet.title == nil && quiet.body == nil && quiet.glowColor == nil)
        // Claude Code is named as a person knows it; waiting carries the project alone.
        let waiting = AgentTurnEvent(agent: .claude, kind: .waiting, project: "beta", session: "s", at: Date(timeIntervalSince1970: 0), duration: 9)
        let w = AgentNotificationsDebug.Last.of(waiting, NotificationDecision(banner: true, glow: false, card: true, glowColorHex: nil))
        #expect(w.agent == "claude" && w.kind == "waiting" && w.title == "Claude Code is waiting on you" && w.body == "beta")
    }

    @Test func theAgentNotificationsBlockReadsTheSettingsAndTheLastDecision() {
        var settings = NotificationSettings()
        settings.threshold = 120
        settings.idle = true
        settings.glowFinished = true
        settings.quiet = (true, 22, 7)
        let last = AgentNotificationsDebug.Last(agent: "codex", kind: "finished", banner: true, glow: false, card: true,
                                                glowColor: nil, title: "Codex finished", body: "alpha, 4m 12s")
        let block = AgentNotificationsDebug.of(settings: settings, events: 3, last: last)
        #expect(YAMLEmitter.emit(DebugState.agentNotificationsYAML(block)) == """
        banner: true
        card: true
        glow_finished: true
        glow_waiting: false
        skip_in_front: true
        idle: true
        threshold: 120
        quiet_hours: true
        events: 3
        last:
          agent: codex
          kind: finished
          banner: true
          glow: false
          card: true
          glow_color: null
          title: Codex finished
          body: "alpha, 4m 12s"

        """)
        // Before any event: the defaults and no last decision.
        let fresh = YAMLEmitter.emit(DebugState.agentNotificationsYAML(.of(settings: NotificationSettings(), events: 0, last: nil)))
        #expect(fresh == "banner: true\ncard: true\nglow_finished: false\nglow_waiting: false\nskip_in_front: true\nidle: false\nthreshold: 60\nquiet_hours: false\nevents: 0\nlast: null\n")
    }

    // MARK: turn_cards

    @Test func turnCardsListAgentProjectStateAndSeconds() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var board = WatcherBoard()
        board.applyTurn(AgentTurnEvent(agent: .codex, kind: .started, project: "alpha", session: "s1", at: now.addingTimeInterval(-65), duration: nil), now: now)
        board.applyTurn(AgentTurnEvent(agent: .claude, kind: .waiting, project: nil, session: "s2", at: now, duration: nil), now: now)
        board.apply(.start(id: "other", title: "Smoke watcher", link: nil, total: nil, work: false, short: nil), now: now)
        let rows = TurnCardDebug.rows(board.watchers, now: now)
        #expect(rows == [TurnCardDebug(agent: "codex", project: "alpha", state: "running", seconds: 65),
                         TurnCardDebug(agent: "claude", project: nil, state: "waiting", seconds: 0)])
        #expect(YAMLEmitter.emit(DebugState.turnCardsYAML(rows)) == """
        - agent: codex
          project: alpha
          state: running
          seconds: 65
        - agent: claude
          project: null
          state: waiting
          seconds: 0

        """)
        #expect(YAMLEmitter.emit(DebugState.turnCardsYAML([])) == "[]\n")
    }

    // MARK: agent_watch

    @Test func agentWatchNamesTheFolderWithALabelAndNeverAPath() {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("agent-watch-\(UUID().uuidString)", isDirectory: true)
        let followed: [AgentActivityWatcher.FollowedFolder] = [
            .init(agent: .codex, folder: home.appendingPathComponent("codex-a"), polling: false),
            .init(agent: .codex, folder: home.appendingPathComponent("codex-b"), polling: true),
            .init(agent: .antigravity, folder: home.appendingPathComponent("agy"), polling: true),
        ]
        let rows = AgentWatchDebug.rows(followed: followed, claudeSignals: true)
        #expect(rows == [AgentWatchDebug(agent: "codex", folder: "codex home", mode: "fsevents"),
                         AgentWatchDebug(agent: "codex", folder: "codex home 2", mode: "polling"),
                         AgentWatchDebug(agent: "antigravity", folder: "antigravity cli", mode: "polling"),
                         AgentWatchDebug(agent: "claude", folder: "signals", mode: "post")])
        let yaml = YAMLEmitter.emit(DebugState.agentWatchYAML(rows))
        #expect(yaml.hasPrefix("- agent: codex\n  folder: codex home\n  mode: fsevents\n"))
        #expect(!yaml.contains("/") && !yaml.contains(home.lastPathComponent))
        #expect(AgentWatchDebug.rows(followed: [], claudeSignals: false).isEmpty)
        #expect(YAMLEmitter.emit(DebugState.agentWatchYAML([])) == "[]\n")
    }

    @Test func theThreeBlocksSitAfterTheVaultAgentsAndHoldNoPath() {
        var s = DebugStateInput()
        s.agentNotifications = .of(settings: NotificationSettings(), events: 0, last: nil)
        let yaml = YAMLEmitter.emit(DebugState.yaml(s))
        #expect(yaml.contains("\nvault_agents: []\nagent_notifications:\n  banner: true\n"))
        #expect(yaml.hasSuffix("turn_cards: []\nagent_watch: []\n"))
        let tail = yaml.components(separatedBy: "\nagent_notifications:\n").last ?? ""
        #expect(!tail.contains("/Users/") && !tail.contains("~/"))
    }
}
