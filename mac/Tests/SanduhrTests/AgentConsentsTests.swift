import Foundation
import Testing
@testable import Sanduhr

/// What agents can change, held to the code: ids and tools are unique, every key is one the app reads (found in
/// `Sources/Sanduhr` outside the model, and read through the same store), each state string is right for its
/// kind, and each link's anchor is on its section. The tool list against the MCP server is
/// `integrations/tests/test_agent_consents.py`.
@Suite("AgentConsents")
struct AgentConsentsTests {
    /// A throwaway pair of stores, never the real ones.
    final class Rig {
        let standard: UserDefaults
        let desk: UserDefaults
        let names: [String]

        init() {
            names = ["sanduhr.tests.agents.\(UUID().uuidString)", "sanduhr.tests.agents.desk.\(UUID().uuidString)"]
            standard = UserDefaults(suiteName: names[0])!
            desk = UserDefaults(suiteName: names[1])!
        }

        deinit { names.forEach { UserDefaults().removePersistentDomain(forName: $0) } }

        var reader: AgentConsents.Reader { AgentConsents.Reader(standard: standard, desk: desk) }
    }

    static func row(_ id: String) -> AgentConsent { AgentConsents.all.first { $0.id == id }! }

    // MARK: the rows

    @Test func idsNamesAndLinkNamesAreUnique() {
        let rows = AgentConsents.all
        #expect(Set(rows.map(\.id)).count == rows.count)
        #expect(Set(rows.map(\.name)).count == rows.count)
        #expect(Set(rows.map(\.linkName)).count == rows.count)
        for r in rows {
            #expect(r.linkName.hasPrefix(r.linkTitle), "\(r.id)")
            #expect(r.linkName.contains(r.name), "\(r.id)")
            #expect(!r.tools.isEmpty, "\(r.id)")
        }
    }

    @Test func everyToolSitsInExactlyOneRow() {
        let tools = AgentConsents.allTools
        #expect(Set(tools).count == tools.count, "a tool sits in two rows")
        #expect(tools.count == 21)
    }

    @Test func theRowsAreThePinnedGates() {
        let pinned: [(id: String, kind: AgentConsentKind, key: String?, section: SettingsSection)] = [
            ("watchers", .switch, "watchersAgents", .watchers),
            ("messages", .switch, "messageClaudeDirect", .message),
            ("themes", .switch, "themeClaudeDirect", .themes),
            ("songs", .switch, "nowPlayingLooksClaudeDirect", .nowPlaying),
            ("mods", .switch, "modsAgentsPropose", .mods),
            ("desk-designs", .asksFirst, nil, .deskLayout),
            ("widget-packs", .asksFirst, nil, .widgets),
            ("usage", .perAccount, "accountData", .credentials),
            ("reads", .noSwitch, nil, .integrations),
        ]
        #expect(AgentConsents.all.map(\.id) == pinned.map(\.id))
        for (row, p) in zip(AgentConsents.all, pinned) {
            #expect(row.kind == p.kind, "\(p.id)")
            #expect(row.key == p.key, "\(p.id)")
            #expect(row.section == p.section, "\(p.id)")
        }
    }

    @Test func aRowHasAKeyExactlyWhenItIsDecidedByOne() {
        for r in AgentConsents.all {
            switch r.kind {
            case .switch, .perAccount: #expect(r.key != nil, "\(r.id)")
            case .asksFirst, .noSwitch: #expect(r.key == nil, "\(r.id)")
            }
        }
    }

    // MARK: the keys are real

    @Test func everyKeyIsOneTheAppReads() throws {
        let files = NetworkDisclosureTests.sourceFiles().filter { $0.rel != "Models/AgentConsents.swift" }
        let texts = try files.map { (rel: $0.rel, text: try String(contentsOf: $0.url, encoding: .utf8)) }
        for r in AgentConsents.all {
            guard let key = r.key else { continue }
            let hit = texts.contains { $0.text.contains("\"\(key)\"") }
            #expect(hit, "\(r.id): no source reads \"\(key)\"")
        }
    }

    @Test func aSwitchIsReadFromItsOwnStore() {
        for r in AgentConsents.all where r.kind == .switch {
            let rig = Rig()
            #expect(AgentConsents.state(of: r, reader: rig.reader) == "Off", "\(r.id) starts off")
            let other: UserDefaults = r.store == .desk ? rig.standard : rig.desk
            other.set(true, forKey: r.key!)
            #expect(AgentConsents.state(of: r, reader: rig.reader) == "Off", "\(r.id) ignores the other store")
            (r.store == .desk ? rig.desk : rig.standard).set(true, forKey: r.key!)
            #expect(AgentConsents.state(of: r, reader: rig.reader) == "On", "\(r.id)")
            (r.store == .desk ? rig.desk : rig.standard).set(false, forKey: r.key!)
            #expect(AgentConsents.state(of: r, reader: rig.reader) == "Off", "\(r.id) off again")
        }
    }

    @Test func theDeskRowsLiveInTheDeskSuite() {
        #expect(Self.row("messages").store == .desk)
        #expect(Self.row("songs").store == .desk)
        for id in ["watchers", "themes", "mods", "usage"] { #expect(Self.row(id).store == .standard, "\(id)") }
    }

    // MARK: the state strings

    @Test func theRowsWithNoSwitchSayWhatTheyAre() {
        let rig = Rig()
        for id in ["desk-designs", "widget-packs"] {
            #expect(AgentConsents.state(of: Self.row(id), reader: rig.reader) == "Asks first", "\(id)")
        }
        #expect(AgentConsents.state(of: Self.row("reads"), reader: rig.reader) == "No switch")
    }

    @Test func theUsageRowCountsTheAccountsThatShare() {
        let rig = Rig()
        let usage = Self.row("usage")
        #expect(AgentConsents.state(of: usage, reader: rig.reader) == "No accounts")
        rig.standard.set(["Alpha", "Beta", "Gamma"], forKey: AccountRegistry.listKey)
        #expect(AgentConsents.state(of: usage, reader: rig.reader) == "0 of 3 accounts")
        AccountData.setShare(.meters, for: "Alpha", in: rig.standard)
        AccountData.setShare(.activity, for: "Gamma", in: rig.standard)
        #expect(AgentConsents.state(of: usage, reader: rig.reader) == "2 of 3 accounts")
        AccountData.setShare(.off, for: "Alpha", in: rig.standard)
        #expect(AgentConsents.state(of: usage, reader: rig.reader) == "1 of 3 accounts")
    }

    @Test func oneAccountReadsInTheSingular() {
        let rig = Rig()
        rig.standard.set(["Alpha"], forKey: AccountRegistry.listKey)
        AccountData.setShare(.meters, for: "Alpha", in: rig.standard)
        #expect(AgentConsents.state(of: Self.row("usage"), reader: rig.reader) == "1 of 1 account")
        #expect(AgentConsents.accountCount(0, of: 1) == "0 of 1 account")
    }

    // MARK: the links

    @Test func eachLinkTargetsItsSectionAndAnchor() {
        for r in AgentConsents.all {
            #expect(SettingsSection.linked(r.linkTitle) == r.section, "\(r.id)")
            if let anchor = r.anchor {
                #expect(SettingsAnchor.exists(anchor, on: r.section), "\(r.id): \(anchor) is not on \(r.section)")
            }
        }
    }

    // MARK: the page

    @Test func theRowsShownAreTheConsentsInOrderWithLiveState() {
        let rig = Rig()
        rig.standard.set(true, forKey: "watchersAgents")
        rig.desk.set(true, forKey: "nowPlayingLooksClaudeDirect")
        let shown = PrivacyAgentsSection.lines(reader: rig.reader)
        #expect(shown.map(\.id) == AgentConsents.all.map(\.id))
        for (line, row) in zip(shown, AgentConsents.all) {
            #expect(line.name == row.name)
            #expect(line.caption == row.caption)
            #expect(line.tools == row.tools.joined(separator: ", "))
            #expect(line.linkTitle == row.section.linkTitle)
            #expect(line.section == row.section)
            #expect(line.anchor == row.anchor)
        }
        let states = Dictionary(uniqueKeysWithValues: shown.map { ($0.id, $0.state) })
        #expect(states["watchers"] == "On")
        #expect(states["songs"] == "On")
        #expect(states["messages"] == "Off")
        #expect(states["desk-designs"] == "Asks first")
        let names = shown.map(\.linkName)
        #expect(Set(names).count == names.count)
    }

    @Test func theSectionIsTitledAndSearchableOnPrivacy() {
        #expect(PrivacyAgentsSection.title == "What agents can change")
        #expect(SettingsAnchor.exists(SettingsAnchor.agentsCanChange, on: .privacy))
        #expect(SettingsAnchor.all.contains {
            $0.page == .privacy && $0.anchor == SettingsAnchor.agentsCanChange && $0.title == PrivacyAgentsSection.title
        })
    }

    @Test func theCopyIsPlain() {
        let words = [PrivacyAgentsSection.title, PrivacyAgentsSection.intro] + AgentConsents.all.flatMap { [$0.name, $0.caption] }
        for w in words { #expect(!w.contains("\u{2014}"), "an em-dash in: \(w)") }
        for r in AgentConsents.all { #expect(r.caption.hasSuffix("."), "\(r.id) caption ends with a period") }
        #expect(PrivacyAgentsSection.intro.hasSuffix("."))
    }
}
