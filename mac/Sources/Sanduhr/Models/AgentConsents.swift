import Foundation

/// How a person decides what an agent may do through one row of Sanduhr's MCP server tools.
enum AgentConsentKind: Equatable, Sendable {
    /// One switch in the app's defaults, off by default. The server (or the app, for a direct change) reads it.
    case `switch`
    /// One choice per account (Settings, Accounts, Data, Share with your agents), off by default. The Mac
    /// has no per-folder switch: a folder is read only through the account it is linked to.
    case perAccount
    /// No switch: everything the agent proposes waits for the person's Apply or Dismiss.
    case asksFirst
    /// No switch: the tool answers whenever the MCP server is installed.
    case noSwitch
}

/// Which defaults suite a row's key lives in.
enum AgentConsentStore: Equatable, Sendable {
    case standard
    /// The Desk's own suite (`UserDefaults.desk`).
    case desk
}

/// One row of Settings, Privacy, What agents can change: the tools it covers, how it is decided, and
/// where its home is. The Mac half of Windows' `AgentConsent`, with the Mac's own gates.
struct AgentConsent: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let caption: String
    let kind: AgentConsentKind
    /// The defaults key the app reads for this row, when it has one.
    let key: String?
    let store: AgentConsentStore
    /// The Settings section where the row is decided, and the anchor in it when there is one.
    let section: SettingsSection
    let anchor: String?
    let tools: [String]

    init(_ id: String, name: String, caption: String, kind: AgentConsentKind, key: String? = nil,
         store: AgentConsentStore = .standard, section: SettingsSection, anchor: String? = nil, tools: [String]) {
        self.id = id
        self.name = name
        self.caption = caption
        self.kind = kind
        self.key = key
        self.store = store
        self.section = section
        self.anchor = anchor
        self.tools = tools
    }

    /// The link's title: "<Section> Settings…".
    var linkTitle: String { section.linkTitle }

    /// The link spoken with its row, so two "Claude Code Settings…" links read apart.
    var linkName: String { "\(section.linkTitle), \(name)" }
}

/// What agents can change (roadmap Now 2): every tool of Sanduhr's MCP server (`integrations/sanduhr_mcp.py`),
/// in exactly one row, with how a person decides it and where. `test_agent_consents.py` holds the tool names
/// to the server's tool list, and `AgentConsentsTests` holds the keys to what the app reads. A new tool fails
/// CI until it has a row here. Pure; the keys are the same constants the app reads.
enum AgentConsents {
    static let watchers = "watchers"
    static let messages = "messages"
    static let themes = "themes"
    static let songs = "songs"
    static let mods = "mods"
    static let deskDesigns = "desk-designs"
    static let widgetPacks = "widget-packs"
    static let usage = "usage"
    static let reads = "reads"

    static let all: [AgentConsent] = [
        AgentConsent(
            watchers, name: "Show watchers",
            caption: "Live cards on the notch or the Desk for work an agent is watching. Off: the MCP server refuses these tools and no card shows.",
            kind: .switch, key: WatcherStore.agentsKey, section: .watchers, anchor: SettingsAnchor.switches,
            tools: ["watch_start", "watch_update", "watch_end"]),
        AgentConsent(
            messages, name: "Change the Desk messages",
            caption: "On: lines Claude suggests go into the list at once, and the list before each change is kept. Off: each waits on Message for you to add or dismiss.",
            kind: .switch, key: DeskMessageHandoff.directKey, store: .desk, section: .message, anchor: SettingsAnchor.askClaude,
            tools: ["propose_desk_messages"]),
        AgentConsent(
            themes, name: "Give the widget a theme",
            caption: "On: a theme Claude suggests is saved beside yours and applied at once. Off: it waits for you to choose.",
            kind: .switch, key: ThemeProposalHandoff.directKey, section: .themes, anchor: SettingsAnchor.claudeThemes,
            tools: ["propose_theme"]),
        AgentConsent(
            songs, name: "Style songs on Now Playing",
            caption: "On: a look Claude suggests for a song is saved at once. Off: each waits as a card on Now Playing.",
            kind: .switch, key: NowPlayingLooks.directKey, store: .desk, section: .nowPlaying, anchor: SettingsAnchor.looks,
            tools: ["propose_now_playing_looks"]),
        AgentConsent(
            mods, name: "Propose mods and config",
            caption: "On: Claude can hand you a mod or Claude Code config to review, list your kept mods and ask to turn one on in a folder. Each waits for your approval. Off: the MCP server refuses all five tools.",
            kind: .switch, key: ModProposalStore.switchKey, section: .mods, anchor: SettingsAnchor.inventory,
            tools: ["propose_mod", "propose_install", "propose_config", "list_catalog", "get_mod_status"]),
        AgentConsent(
            deskDesigns, name: "Design the Desk",
            caption: "A whole Desk design Claude suggests waits on Desk for your Apply or Dismiss. No switch lets it skip that.",
            kind: .asksFirst, section: .deskLayout,
            tools: ["propose_desk"]),
        AgentConsent(
            widgetPacks, name: "Make a widget pack",
            caption: "A sprite, palette or effects pack, or a new motion for a sprite, waits on Widgets for your Apply or Dismiss. No switch lets it skip that.",
            kind: .asksFirst, section: .widgets,
            tools: ["propose_widget", "propose_sprite_motion"]),
        AgentConsent(
            usage, name: "Read your usage",
            caption: "Per account: Off, Meters, or Meters and activity. Activity adds token counts by project and by model, and the record's days, from the folder linked to that account. "
                + "Codex and Antigravity project totals each have their own switch on Usage.",
            kind: .perAccount, key: AccountData.key, section: .credentials, anchor: SettingsAnchor.data,
            tools: ["get_usage", "get_local_burn_by_project", "get_model_usage", "get_usage_history"]),
        AgentConsent(
            reads, name: "Read your Desk and the server's health",
            caption: "The Desk's design and limits, your Desk messages, and a health check that names the tools on this Mac. Nothing here changes anything, and there is no switch: it answers while the MCP server is installed.",
            kind: .noSwitch, section: .integrations, anchor: SettingsAnchor.folders,
            tools: ["ping", "get_desk", "get_desk_messages"]),
    ]

    /// Every tool in the rows, in row order.
    static var allTools: [String] { all.flatMap(\.tools) }

    // MARK: Live state

    static let on = "On"
    static let off = "Off"
    static let asksFirst = "Asks first"
    static let noSwitch = "No switch"
    static let noAccounts = "No accounts"

    /// "2 of 3 accounts", "1 of 1 account".
    static func accountCount(_ shared: Int, of total: Int) -> String {
        "\(shared) of \(total) account\(total == 1 ? "" : "s")"
    }

    /// Where a row's state is read: the app's own defaults, and the Desk's suite.
    struct Reader {
        var standard: DefaultsStore
        var desk: DefaultsStore

        /// The app's real stores.
        static var live: Reader { Reader(standard: UserDefaults.standard, desk: UserDefaults.desk) }

        func store(_ s: AgentConsentStore) -> DefaultsStore { s == .desk ? desk : standard }
    }

    /// A row's state as the page shows it, read from the same stores the app reads. "On" and "Off"
    /// for a switch; "Asks first" and "No switch" for the rows with none; "2 of 3 accounts" for the
    /// accounts whose Share with your agents choice is not Off.
    static func state(of c: AgentConsent, reader: Reader = .live) -> String {
        switch c.kind {
        case .switch:
            guard let key = c.key else { return off }
            return reader.store(c.store).bool(forKey: key) ? on : off
        case .perAccount:
            let labels = AccountRegistry.savedLabels(in: reader.standard)
            guard !labels.isEmpty else { return noAccounts }
            let shared = labels.filter { AccountData.choices(for: $0, in: reader.standard).share != .off }.count
            return accountCount(shared, of: labels.count)
        case .asksFirst:
            return asksFirst
        case .noSwitch:
            return noSwitch
        }
    }
}
