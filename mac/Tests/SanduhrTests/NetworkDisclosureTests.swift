import Foundation
import Testing
@testable import Sanduhr

/// What leaves this Mac, held to the code (the Mac half of Windows' `NetworkDisclosureTests`). Every
/// line in `Sources/Sanduhr` that can reach the network, or hands an address to something that can,
/// carries `// network: <id>` on the line or on a comment line within the three above it. The id is
/// a row of `NetworkDisclosure.all`, `your-browser` (an https address handed to the default browser
/// or to the app that opens it) or `local` (never leaves the Mac: Docker's socket, a child process,
/// a file, System Settings). The inventory is pinned per file and id, per file by line, and in
/// total, so:
/// - a new call fails here until it is marked and counted;
/// - a call that stops matching (a rename, a refactor) fails too;
/// - a scan that finds nothing cannot pass, and synthetic sources prove each shape and the marker
///   rule catch what they should.
@Suite("NetworkDisclosure")
struct NetworkDisclosureTests {
    // MARK: the scan

    /// The call shapes. A type named in a declaration is no call: each shape needs its `(`, its
    /// `.shared` or its label.
    static let shapes = [
        // URLSession: a session built, the shared one, and the requests it sends.
        #"\bURLSession\s*\("#,
        #"\bURLSession\.shared\b"#,
        #"\.(?:data|bytes|download|upload)\(\s*(?:from|for|fromFile)\s*:"#,
        #"\.(?:dataTask|downloadTask|uploadTask|webSocketTask|streamTask)\s*\("#,
        #"\b(?:NS)?URLRequest\s*\("#,
        // WebKit: a web view built, and what is loaded into one.
        #"\bWKWebView\s*\("#,
        #"\.load(?:Request|HTMLString|FileURL|Data|SimulatedRequest)\s*\("#,
        #"\.load\(\s*URLRequest"#,
        // An address handed to the default browser or an app: NSWorkspace, SwiftUI's Link, openURL.
        #"\bNSWorkspace\.shared\.open\w*\("#,
        #"\bopenURL\s*\("#,
        #"\bLink\s*\("#,
        // Sparkle: the updater built, and a check asked for.
        #"\bSPU(?:StandardUpdaterController|Updater)\s*\("#,
        #"\.checkForUpdate\w*\s*\("#,
        // A child process, and Sanduhr's one runner for them.
        #"\bProcess\s*\(\s*\)"#,
        #"\bProcessRunner\.run\s*\("#,
        // Sockets and connections.
        #"\bNW(?:Connection|Listener|Browser|PathMonitor)\s*\("#,
        #"\bDarwin\.(?:socket|connect|bind|getaddrinfo)\s*\("#,
        #"\bCF(?:StreamCreatePairWithSocket|SocketCreate\w*)\s*\("#,
        // A remote picture or file read straight from an address.
        #"\bAsyncImage\s*\("#,
        #"\b(?:Data|String|NSImage|NSData)\s*\(\s*contentsOf:\s*(?:NS)?URL\s*\(\s*string:"#,
    ]

    static let call = try! NSRegularExpression(pattern: shapes.map { "(?:" + $0 + ")" }.joined(separator: "|"))
    static let marker = try! NSRegularExpression(
        pattern: #"//\s*network:\s*([a-z0-9-]+(?:\s*,\s*[a-z0-9-]+)*)"#)

    struct Site: Equatable {
        var file: String
        var line: Int
        var ids: [String]
        var text: String
    }

    static var sourcesRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/Sanduhr")
    }

    /// Every Swift file under `Sources/Sanduhr`, path relative to it, in a fixed order.
    static func sourceFiles() -> [(rel: String, url: URL)] {
        let root = sourcesRoot
        let urls = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        return urls.map { (String($0.path.dropFirst(root.path.count + 1)), $0) }.sorted { $0.rel < $1.rel }
    }

    static func lines(_ url: URL) -> [String] {
        ((try? String(contentsOf: url, encoding: .utf8)) ?? "")
            .components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
    }

    static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    /// A line that is only a comment (`//`, `///`, or the inside of a block comment).
    static func isComment(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return t.hasPrefix("//") || t.hasPrefix("*") || t.hasPrefix("/*")
    }

    /// The ids of the marker in `line`, empty when it has none.
    static func ids(in line: String) -> [String] {
        guard let at = line.range(of: "// network:") ?? line.range(of: "//network:") else { return [] }
        let tail = String(line[at.lowerBound...])
        let ns = tail as NSString
        guard let m = marker.firstMatch(in: tail, range: NSRange(location: 0, length: ns.length)) else { return [] }
        return ns.substring(with: m.range(at: 1)).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// The code of a line with its own marker cut off, so a marker's wording is no call.
    static func code(_ line: String) -> String {
        line.range(of: "// network:").map { String(line[..<$0.lowerBound]) } ?? line
    }

    static func isSite(_ line: String) -> Bool {
        !isComment(line) && matches(call, code(line))
    }

    /// The marker for line `i`: on the line itself, or on a comment-only line within the three
    /// above it. Another call site between them ends the search: its marker is its own.
    static func markerFor(_ lines: [String], _ i: Int) -> [String] {
        let own = ids(in: lines[i])
        if !own.isEmpty { return own }
        var j = i - 1
        while j >= 0, i - j <= 3 {
            if isSite(lines[j]) { return [] }
            if isComment(lines[j]) {
                let found = ids(in: lines[j])
                if !found.isEmpty { return found }
            }
            j -= 1
        }
        return []
    }

    /// The scan of one file's lines; split out so a synthetic file runs through the same code.
    static func scanLines(_ rel: String, _ lines: [String]) -> [Site] {
        lines.enumerated().compactMap { i, raw in
            isSite(raw) ? Site(file: rel, line: i + 1, ids: markerFor(lines, i),
                               text: raw.trimmingCharacters(in: .whitespaces)) : nil
        }
    }

    static func scan() -> [Site] {
        sourceFiles().flatMap { scanLines($0.rel, lines($0.url)) }
    }

    static func unmarked(_ sites: [Site]) -> [String] {
        sites.filter { $0.ids.isEmpty }.map { "\($0.file):\($0.line)  \($0.text.prefix(140))" }
    }

    // MARK: the inventory at the base of this item

    /// Every marked site, per file and id. A site with two ids counts once under each.
    static let known: [(file: String, id: String, count: Int)] = [
        ("AppDelegate.swift", "sparkle-update", 2),
        ("Desk/DeskController.swift", "your-browser", 3),
        ("Desk/DeskModel.swift", "local", 1),
        ("Desk/Drawers/DrawerPanelController.swift", "local", 1),
        ("Desk/Drawers/DrawersSettingsModel.swift", "local", 2),
        ("Desk/NowPlayingSettings.swift", "local", 2),
        ("Desk/NowPlayingSettings.swift", "your-browser", 1),
        ("Desk/SettingsView.swift", "your-browser", 4),
        ("Desk/WatcherViews.swift", "your-browser", 1),
        ("Desk/WeatherService.swift", "open-meteo", 3),
        ("Desk/WeatherSettings.swift", "your-browser", 2),
        ("Services/ClaudeAPI.swift", "claude-usage", 3),
        ("Services/ClaudeCLI.swift", "claude-cli", 1),
        ("Services/ConfigPack.swift", "local", 1),
        ("Services/DockerUnixConnection.swift", "local", 1),
        ("Services/KeptMods.swift", "local", 2),
        ("Services/LauncherApps.swift", "local", 1),
        ("Services/LauncherApps.swift", "your-browser", 1),
        ("Services/McpLaunchProbe.swift", "local", 1),
        ("Services/ModCheck.swift", "local", 1),
        ("Services/ModMarketplace.swift", "git-push", 1),
        ("Services/ModPack.swift", "local", 1),
        ("Services/ModPackReader.swift", "local", 1),
        ("Services/NowPlayingController.swift", "local", 4),
        ("Services/ProcessRunner.swift", "local", 1),
        ("Services/PythonFinder.swift", "local", 2),
        ("Services/StatuslineCombine.swift", "local", 1),
        ("Services/UpdaterSettings.swift", "sparkle-update", 1),
        ("Views/FooterView.swift", "your-browser", 1),
        ("Views/NotificationsSettingsView.swift", "local", 1),
        ("Views/PrivacySettings.swift", "your-browser", 1),
        ("Views/SignInWindow.swift", "claude-sign-in", 4),
        ("Views/SignInWindow.swift", "your-browser", 3),
        ("Views/UpdatesAboutSettings.swift", "local", 1),
        ("Views/UpdatesAboutSettings.swift", "your-browser", 4),
        ("Views/UsageSettings.swift", "local", 1),
        ("Views/WidgetSettings.swift", "local", 3),
        ("Widgets/WidgetCatalogClient.swift", "widget-catalog", 3),
    ]

    /// The same inventory counted by line, so an unmarked line cannot hide by having no id.
    static let knownLines: [(file: String, lines: Int)] = [
        ("AppDelegate.swift", 2),
        ("Desk/DeskController.swift", 3),
        ("Desk/DeskModel.swift", 1),
        ("Desk/Drawers/DrawerPanelController.swift", 1),
        ("Desk/Drawers/DrawersSettingsModel.swift", 2),
        ("Desk/NowPlayingSettings.swift", 3),
        ("Desk/SettingsView.swift", 4),
        ("Desk/WatcherViews.swift", 1),
        ("Desk/WeatherService.swift", 3),
        ("Desk/WeatherSettings.swift", 2),
        ("Services/ClaudeAPI.swift", 3),
        ("Services/ClaudeCLI.swift", 1),
        ("Services/ConfigPack.swift", 1),
        ("Services/DockerUnixConnection.swift", 1),
        ("Services/KeptMods.swift", 2),
        ("Services/LauncherApps.swift", 2),
        ("Services/McpLaunchProbe.swift", 1),
        ("Services/ModCheck.swift", 1),
        ("Services/ModMarketplace.swift", 1),
        ("Services/ModPack.swift", 1),
        ("Services/ModPackReader.swift", 1),
        ("Services/NowPlayingController.swift", 4),
        ("Services/ProcessRunner.swift", 1),
        ("Services/PythonFinder.swift", 2),
        ("Services/StatuslineCombine.swift", 1),
        ("Services/UpdaterSettings.swift", 1),
        ("Views/FooterView.swift", 1),
        ("Views/NotificationsSettingsView.swift", 1),
        ("Views/PrivacySettings.swift", 1),
        ("Views/SignInWindow.swift", 7),
        ("Views/UpdatesAboutSettings.swift", 5),
        ("Views/UsageSettings.swift", 1),
        ("Views/WidgetSettings.swift", 3),
        ("Widgets/WidgetCatalogClient.swift", 3),
    ]

    /// Lines the scan must find: 18 calls Sanduhr makes, 21 browser hand-offs, 29 local.
    static let knownSites = 68
    static let knownOutboundSites = 18

    static func allowed() -> Set<String> {
        Set(NetworkDisclosure.all.filter { $0.caller == .sanduhr }.map(\.id))
            .union([NetworkDisclosure.yourBrowser, NetworkDisclosure.localOnly])
    }

    // MARK: the claims

    @Test func everyCallSiteCarriesAMarker() {
        let sites = Self.scan()
        #expect(Self.sourceFiles().count > 100)
        #expect(sites.count >= 40, "the scan found \(sites.count) sites: a shape stopped matching")
        let open = Self.unmarked(sites)
        #expect(open.isEmpty, Comment(rawValue: "Add a row to NetworkDisclosure.all and `// network: <id>`, or mark `your-browser` or `local`:\n" + open.joined(separator: "\n")))
    }

    @Test func everyMarkerNamesARowOrSaysYourBrowserOrLocal() {
        let allowed = Self.allowed()
        let bad = Self.scan().flatMap { s in s.ids.filter { !allowed.contains($0) }.map { "\(s.file):\(s.line) names \"\($0)\"" } }
        #expect(bad.isEmpty, Comment(rawValue: bad.joined(separator: "\n")))
    }

    @Test func theInventoryIsWhatThisItemFound() {
        let sites = Self.scan()
        #expect(sites.count == Self.knownSites)
        let outbound = sites.filter { $0.ids.contains { $0 != NetworkDisclosure.yourBrowser && $0 != NetworkDisclosure.localOnly } }
        #expect(outbound.count == Self.knownOutboundSites)
        var tally: [String: Int] = [:]
        for s in sites { for id in s.ids { tally["\(s.file)\t\(id)", default: 0] += 1 } }
        let found = tally.map { (key, n) -> String in
            let parts = key.split(separator: "\t").map(String.init)
            return "\(parts[0]) | \(parts[1]) | \(n)"
        }.sorted()
        let expected = Self.known.map { "\($0.file) | \($0.id) | \($0.count)" }.sorted()
        #expect(found == expected, Comment(rawValue: "found:\n" + found.joined(separator: "\n") + "\nexpected:\n" + expected.joined(separator: "\n")))
        #expect(Self.known.map(\.count).reduce(0, +) == Self.knownSites)
    }

    @Test func theScanFindsEachFilesLines() {
        var perFile: [String: Int] = [:]
        for s in Self.scan() { perFile[s.file, default: 0] += 1 }
        let found = perFile.map { "\($0.key) | \($0.value)" }.sorted()
        let expected = Self.knownLines.map { "\($0.file) | \($0.lines)" }.sorted()
        #expect(found == expected, Comment(rawValue: "found:\n" + found.joined(separator: "\n") + "\nexpected:\n" + expected.joined(separator: "\n")))
        #expect(Self.knownLines.map(\.lines).reduce(0, +) == Self.knownSites)
    }

    @Test func everyRowSanduhrMakesHasASiteAndTheClaudeCodeRowHasNone() {
        let named = Set(Self.scan().flatMap(\.ids))
        for row in NetworkDisclosure.all {
            switch row.caller {
            case .sanduhr: #expect(named.contains(row.id), "\(row.id) has no call site")
            case .claudeCode: #expect(!named.contains(row.id), "\(row.id) is Claude Code's call, so no site names it")
            }
        }
        #expect(NetworkDisclosure.all.contains { $0.caller == .claudeCode })
    }

    // MARK: the scan finds what it claims to

    @Test(arguments: [
        ("let s = URLSession(configuration: cfg)", true),
        ("let (data, response) = try await URLSession.shared.data(for: req)", true),
        ("let (data, response) = try await session.data(for: request)", true),
        ("let (data, _) = try await session.data(from: url)", true),
        ("let (bytes, response) = try await session.bytes(for: request, delegate: refuser)", true),
        ("let task = session.dataTask(with: url) { _, _, _ in }", true),
        ("let task = session.downloadTask(with: url)", true),
        ("var req = URLRequest(url: url)", true),
        ("let web = WKWebView(frame: .zero, configuration: config)", true),
        ("webView?.load(URLRequest(url: ClaudeSignIn.loginURL))", true),
        ("view.loadHTMLString(html, baseURL: nil)", true),
        ("NSWorkspace.shared.open(link)", true),
        ("NSWorkspace.shared.open([link], withApplicationAt: app, configuration: config) { _, _ in }", true),
        ("NSWorkspace.shared.openApplication(at: url, configuration: .init())", true),
        ("func openFilesAndFolders() { openURL(DesktopPermission.settingsURL) }", true),
        ("Link(\"Learn more\", destination: AboutLinks.deskGuide)", true),
        ("private let updaterController = SPUStandardUpdaterController(", true),
        ("case .checkForUpdates: updaterController.checkForUpdates(nil)", true),
        ("let p = Process()", true),
        ("let r = ProcessRunner.run(claude, command.arguments, timeout: 30)", true),
        ("let connection = NWConnection(to: .unix(path: path), using: .tcp)", true),
        ("let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)", true),
        ("AsyncImage(url: art)", true),
        ("let d = try Data(contentsOf: URL(string: remote)!)", true),
        // Not calls: a declaration, a file read, a lookup, a word that holds a shape's letters.
        ("private let session: URLSession", false),
        ("let cfg = URLSessionConfiguration.ephemeral", false),
        ("func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {", false),
        ("private var webView: WKWebView?", false),
        ("NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)", false),
        ("let p = Process", false),
        ("static func isLink(_ st: stat) -> Bool { true }", false),
        ("case hasLink(String)", false),
        ("let link = Self.joinLink(event)", false),
        ("let data = try Data(contentsOf: URL(fileURLWithPath: path))", false),
        ("let text = try String(contentsOf: fileURL, encoding: .utf8)", false),
        ("settings = AgentSourceSettings.load()", false),
        ("private let openURL: (URL) -> Void", false),
        ("self.openURL = openURL", false),
        ("static let sparkle = URL(string: \"https://sparkle-project.org\")!", false),
        ("var canCheck = updater.canCheckForUpdates", false),
        ("updater.automaticallyChecksForUpdates = on", false),
    ])
    func theCallShapesMatchCallsAndOnlyCalls(line: String, isCall: Bool) {
        #expect(Self.isSite(line) == isCall, "\(line)")
    }

    /// The scan cannot pass vacuously: one unmarked call, in each shape, is found and fails.
    @Test(arguments: [
        "let s = URLSession(configuration: cfg)",
        "let (d, r) = try await session.data(for: request)",
        "let (d, r) = try await session.data(from: url)",
        "let (b, r) = try await session.bytes(for: request)",
        "let t = session.dataTask(with: url)",
        "var req = URLRequest(url: url)",
        "let web = WKWebView(frame: .zero, configuration: config)",
        "web.load(URLRequest(url: url))",
        "NSWorkspace.shared.open(url)",
        "NSWorkspace.shared.openApplication(at: app, configuration: cfg)",
        "openURL(url)",
        "Link(\"Docs\", destination: url)",
        "let c = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)",
        "controller.checkForUpdates(nil)",
        "let p = Process()",
        "let r = ProcessRunner.run(tool, args, timeout: 5)",
        "let c = NWConnection(host: host, port: port, using: .tcp)",
        "AsyncImage(url: url)",
    ])
    func aNewUnmarkedCallInAnyShapeFailsTheCheck(call: String) {
        let sites = Self.scanLines("Fake.swift", ["struct Fake {", "    func m() {", "        " + call, "    }", "}"])
        #expect(sites.count == 1)
        #expect(sites.first?.line == 3)
        #expect(sites.first?.ids == [])
        #expect(Self.unmarked(sites).count == 1)
    }

    @Test func aMarkerCoversItsLineAndTheThreeLinesBelowItAndNoFurther() {
        let call = "NSWorkspace.shared.open(url)"
        // On the line itself.
        let own = Self.scanLines("F.swift", [call + " // network: your-browser"])
        #expect(own.first?.ids == ["your-browser"])
        // On a comment line above, with a gap of two more lines.
        let covered = Self.scanLines("F.swift", ["// network: local", "// a second comment line", "let x = 1", call])
        #expect(covered.first?.ids == ["local"])
        // Four lines above is too far.
        let far = Self.scanLines("F.swift", ["// network: local", "let a = 1", "let b = 2", "let c = 3", call])
        #expect(far.first?.ids == [])
        // A marker at the end of an earlier code line is that line's own, never the next call's.
        let code = Self.scanLines("F.swift", ["let a = 1 // network: local", call])
        #expect(code.first?.ids == [])
        // Two ids on one marker are both read.
        let two = Self.scanLines("F.swift", ["// network: open-meteo, claude-usage", call])
        #expect(two.first?.ids == ["open-meteo", "claude-usage"])
        // An earlier call between the marker and this one keeps its own marker: this one is bare.
        let between = Self.scanLines("F.swift", ["// network: local", call, call])
        #expect(between.map(\.ids) == [["local"], []])
        // A marker that is not a comment (inside a string) is no marker.
        let word = Self.scanLines("F.swift", ["let s = \"network: local\"", call])
        #expect(word.first?.ids == [])
    }

    @Test func aMarkersOwnWordingIsNoCallAndCommentsAreNeverSites() {
        let sites = Self.scanLines("F.swift", [
            "let n = 1 // network: local (the line URLSession( opens nothing)",
            "/// NSWorkspace.shared.open(url) hands the address to the browser",
            "// URLSession(configuration: cfg)",
            "   * URLRequest(url: url)",
            "/* WKWebView(frame: .zero) */",
        ])
        #expect(sites.isEmpty)
    }

    // MARK: the rows

    @Test func everyRowSaysWhereWhenWhatAndHowToStopIt() {
        let rows = NetworkDisclosure.all
        #expect(rows.count == 8)
        #expect(Set(rows.map(\.id)).count == rows.count, "ids repeat")
        #expect(Set(rows.map(\.destination)).count == rows.count, "destinations repeat")
        #expect(!rows.map(\.id).contains(NetworkDisclosure.yourBrowser) && !rows.map(\.id).contains(NetworkDisclosure.localOnly))
        for row in rows {
            for text in [row.destination, row.hosts, row.when, row.carries, row.off] {
                #expect(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(row.id) has an empty field")
                #expect(SettingsNames.retiredNames(in: text).isEmpty, "\(row.id) uses a retired name: \(SettingsNames.retiredNames(in: text))")
                #expect(!text.contains("\u{2014}") && !text.contains("\u{2013}"), "\(row.id) has a dash: \(text)")
            }
            for sentence in [row.when, row.carries, row.off] {
                #expect(sentence.hasSuffix("."), "\(row.id): \(sentence.suffix(30)) is not a finished sentence")
            }
            // The link lands on a real section and, when it names one, a real anchor on it.
            if let anchor = row.anchor { #expect(SettingsAnchor.exists(anchor, on: row.section), "\(row.id): \(anchor) is not on \(row.section)") }
            #expect(row.offLinkTitle == row.section.linkTitle)
            #expect(row.offLinkName == "\(row.section.linkTitle), \(row.destination)")
        }
        #expect(Set(rows.map(\.offLinkName)).count == rows.count, "two links read the same")
    }

    @Test func theRowsNameTheHostsTheCodeAsks() throws {
        let usage = try #require(NetworkDisclosure.find("claude-usage"))
        let meteo = try #require(NetworkDisclosure.find("open-meteo"))
        let catalog = try #require(NetworkDisclosure.find("widget-catalog"))
        let sparkle = try #require(NetworkDisclosure.find("sparkle-update"))
        #expect(usage.hosts == "claude.ai")
        #expect(meteo.hosts == "geocoding-api.open-meteo.com, api.open-meteo.com")
        for host in WidgetCatalog.allowedHosts { #expect(catalog.hosts.contains(host)) }
        // The geocoding and forecast addresses are built in `Weather`: their hosts are the row's.
        let geocode = try #require(Weather.geocodeURL("x")?.host)
        let place = WeatherPlace.create("x", admin: nil, country: nil, lat: 1, lon: 2)
        let forecast = try #require(Weather.forecastURL(place, unit: .celsius).host)
        #expect(meteo.hosts.contains(geocode) && meteo.hosts.contains(forecast))
        // Sparkle's feed is on GitHub Pages and checks once a day, as the row says.
        let plist = Self.sourcesRoot.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Info.plist")
        let info = try #require(NSDictionary(contentsOf: plist) as? [String: Any])
        let feedHost = try #require((info["SUFeedURL"] as? String).flatMap(URL.init(string:))?.host)
        #expect(feedHost.hasSuffix("github.io") && sparkle.hosts.contains("github.io"))
        #expect(sparkle.hosts.contains("github.com"))
        #expect(info["SUScheduledCheckInterval"] as? Int == 86400 && sparkle.when.contains("once a day"))
        #expect(info["SUEnableSystemProfiling"] == nil, "Sparkle's system profile is on, so the row must say what it sends")
        #expect(NetworkDisclosure.privacyPolicyURL.absoluteString.hasPrefix("https://"))
        #expect(NetworkDisclosure.privacyPolicyURL.absoluteString.hasSuffix("/docs/PRIVACY.md"))
    }

    @Test func hostsAreSetInCodeTypeOnlyWhenTheyAreHostNames() {
        let host = try! NSRegularExpression(pattern: #"^[a-z0-9-]+(\.[a-z0-9-]+)+(, [a-z0-9-]+(\.[a-z0-9-]+)+)*$"#)
        for row in NetworkDisclosure.all {
            #expect(row.hostsAreNames == Self.matches(host, row.hosts), "\(row.id): \(row.hosts)")
        }
        #expect(NetworkDisclosure.all.filter(\.hostsAreNames).map(\.id) == ["claude-usage", "open-meteo", "widget-catalog"])
    }

    @Test func theClaudeCodeRowIsClaudeCodesCallAndAnswersOnThisMac() throws {
        let row = try #require(NetworkDisclosure.find("claude-code"))
        #expect(row.caller == .claudeCode)
        #expect(row.when.contains("makes no network call"))
        #expect(NetworkDisclosure.all.filter { $0.caller == .claudeCode }.count == 1)
    }
}
