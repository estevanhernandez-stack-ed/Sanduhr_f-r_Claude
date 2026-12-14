import Foundation

/// Who makes the call a `NetworkRow` discloses.
enum NetworkCaller: Equatable, Sendable {
    /// Sanduhr itself: every such call site in `Sources/Sanduhr` carries a `// network: <id>` marker
    /// (`NetworkDisclosureTests`).
    case sanduhr
    /// Claude Code, sending what Sanduhr's MCP server answered as part of the conversation. Sanduhr
    /// makes no call.
    case claudeCode
}

/// One row of Settings, Privacy, What leaves this Mac: where, when, what, and how to stop it. The
/// Mac half of Windows' `NetworkRow`.
struct NetworkRow: Identifiable, Equatable, Sendable {
    let id: String
    let destination: String
    /// The host names, or a few words when the destination is not one fixed host.
    let hosts: String
    /// True when `hosts` is a list of real host names (set in a code font); false when it reads as words.
    let hostsAreNames: Bool
    let when: String
    let carries: String
    /// How to stop it, or an honest "no switch".
    let off: String
    /// The Settings section where it is turned off, and the anchor in it when there is one.
    let section: SettingsSection
    let anchor: String?
    let caller: NetworkCaller

    init(_ id: String, destination: String, hosts: String, hostsAreNames: Bool = false, when: String,
         carries: String, off: String, section: SettingsSection, anchor: String? = nil,
         caller: NetworkCaller = .sanduhr) {
        self.id = id
        self.destination = destination
        self.hosts = hosts
        self.hostsAreNames = hostsAreNames
        self.when = when
        self.carries = carries
        self.off = off
        self.section = section
        self.anchor = anchor
        self.caller = caller
    }

    /// The link's title: "<Section> Settings…".
    var offLinkTitle: String { section.linkTitle }

    /// The link spoken with its row, so two "Accounts Settings…" links read apart.
    var offLinkName: String { "\(section.linkTitle), \(destination)" }
}

/// Everything that leaves this Mac (roadmap Now 1). One row per destination and purpose, in the
/// page's order. `NetworkDisclosureTests` holds this list to every outbound call in
/// `Sources/Sanduhr`: a new call fails CI until it is disclosed here and marked at its site. A line
/// that hands an address to the person's browser is marked `yourBrowser`, and a line that stays on
/// this Mac `localOnly`; neither is a row. Pure.
enum NetworkDisclosure {
    /// A site that opens an https address in the default browser, or in the app that opens it (a
    /// meeting link): that app's visit, with nothing of Sanduhr's.
    static let yourBrowser = "your-browser"
    /// A site that never leaves this Mac: Docker's socket, a child process, a file, System Settings.
    static let localOnly = "local"

    /// The privacy policy: GitHub's rendering of `docs/PRIVACY.md`.
    static var privacyPolicyURL: URL { AboutLinks.privacy }

    static let all: [NetworkRow] = [
        NetworkRow(
            "claude-usage",
            destination: "claude.ai, your usage",
            hosts: "claude.ai", hostsAreNames: true,
            when: "When Sanduhr starts, after you sign in, every 5 minutes for the account in use, and when you refresh or switch accounts. "
                + "With Follow the account I'm using on, every 15 minutes for each other signed-in account. "
                + "Another signed-in account linked to a Claude Code folder is read up to every 5 minutes too. Never in demo mode.",
            carries: "The account's claude.ai session key (sessionKey, and cf_clearance if you pasted one) in a Cookie header, with a browser-like user agent. "
                + "Sanduhr asks claude.ai for the account's organizations, then for that organization's usage, so the organization's id is in the address.",
            off: "Remove the account. For another account, also turn off Follow the account I'm using and unlink its Claude Code folder.",
            section: .credentials, anchor: SettingsAnchor.accounts),
        NetworkRow(
            "claude-sign-in",
            destination: "claude.ai, sign-in window",
            hosts: "claude.ai, and Google's sign-in if you choose it",
            when: "Only while the sign-in window is open. It opens when you ask to sign in, from Accounts, the widget or Setup.",
            carries: "Nothing of yours. The window shows claude.ai's own login page, so claude.ai's code runs in it as it does in your browser, and the page sets its own cookies. "
                + "When a sessionKey cookie appears, Sanduhr keeps it as the account's key and closes the window.",
            off: "It opens only when you ask for it.",
            section: .credentials, anchor: SettingsAnchor.accounts),
        NetworkRow(
            "open-meteo",
            destination: "Open-Meteo, weather",
            hosts: "geocoding-api.open-meteo.com, api.open-meteo.com", hostsAreNames: true,
            when: "Only while the Desk shows the Weather piece and a place is set: once, then at most every 30 minutes. "
                + "Look up in Settings, Weather asks once each time you press it.",
            carries: "A forecast request carries the place's latitude and longitude, rounded to about 1 km, and the unit. A look-up carries the city name you typed. "
                + "The user agent is just \"Sanduhr\". No key, account, cookie, nickname or machine name.",
            off: "Clear the place, or take the Weather piece off the Desk.",
            section: .weather, anchor: SettingsAnchor.weatherPlace),
        NetworkRow(
            "widget-catalog",
            destination: "GitHub, widget catalog",
            hosts: WidgetCatalog.allowedHosts.joined(separator: ", "), hostsAreNames: true,
            when: "When you open the Widgets page, when you press Check the catalog again, and when you install or update a pack.",
            carries: "Requests for the catalog, its signatures and the packs you choose. No account, cookie or identifier; the user agent is just \"Sanduhr\".",
            off: "No switch: leave the Widgets page closed.",
            section: .widgets, anchor: SettingsAnchor.catalog),
        NetworkRow(
            "sparkle-update",
            destination: "GitHub, updates",
            hosts: "github.io (this project's appcast) and github.com (the update file, on GitHub Releases)",
            when: "Sparkle checks once a day while Sanduhr runs, and whenever you choose Check for Updates…. "
                + "With Download and install updates automatically on, a newer version downloads in the background.",
            carries: "A request for the appcast, the list of Mac releases, and when one is newer, its file. Sparkle names Sanduhr's version in the request. "
                + "No account, usage or file of yours, and Sanduhr does not turn on Sparkle's system profile.",
            off: "Turn off Check for updates automatically. Check for Updates… still asks once when you choose it.",
            section: .updates, anchor: SettingsAnchor.automatic),
        NetworkRow(
            "git-push",
            destination: "Your git remote, Publish a mod",
            hosts: "the origin remote of the clone you chose",
            when: "Only when you publish a kept mod to your own marketplace and confirm. Sanduhr writes into the clone, commits, then asks git to push to origin.",
            carries: "The commit: the mod's files under plugins/, its entry in .claude-plugin/marketplace.json and the README's plugin list. "
                + "git sends it with your own git setup. Sanduhr passes no credentials and git never prompts.",
            off: "Don't confirm the publish. Nothing is pushed otherwise.",
            section: .mods),
        NetworkRow(
            "claude-cli",
            destination: "Claude Code, plugin installs",
            hosts: "the marketplace and plugin sources your imported pack names",
            when: "Only when you import a config pack that lists plugins and confirm. For each plugin Sanduhr runs claude plugin marketplace add, if its marketplace is missing, then claude plugin install.",
            carries: "Sanduhr passes only the marketplace source and the plugin id. The claude command fetches them. No account, usage or file of yours.",
            off: "Don't import a pack that lists plugins.",
            section: .mods),
        NetworkRow(
            "claude-code",
            destination: "Claude's service, through Claude Code",
            hosts: "the service Claude Code sends your conversation to",
            when: "When Claude calls one of Sanduhr's MCP tools. The MCP server makes no network call itself: it answers Claude Code on this Mac, "
                + "and Claude Code sends the answer on with your conversation.",
            carries: "What the tool answers: your meters, limits and plan, and a short code for each account you share; "
                + "your usage history and, for the accounts you share, token counts per day, model and project with project names; "
                + "your Desk's design, with the name you gave your weather place if you set one, its fonts and your sprites; "
                + "your Desk messages; the names of your Claude Code folders and the mods kept in them; and where a proposal stands.",
            off: "Don't install Sanduhr's MCP server, or remove it from a Claude Code folder. What each account shares with Claude has its own switch.",
            section: .integrations, anchor: SettingsAnchor.folders,
            caller: .claudeCode),
    ]

    /// The row with this id, nil when there is none.
    static func find(_ id: String) -> NetworkRow? { all.first { $0.id == id } }
}
