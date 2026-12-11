import Foundation
import Testing
@testable import Sanduhr

/// Streamer mode on Usage, Mods and the Claude Code folder cards: a project reads its codename, a
/// working path vanishes, the exports keep real names and say so. Every name is made up.
@Suite("StreamerUsage")
struct StreamerUsageTests {
    let sentinel = "qxSentinel"

    func onMask() -> StreamerMask {
        StreamerMask(on: true, book: CodenameBook(salt: Data(0..<32), withDefaults: false),
                     home: "/Users/demo", userName: "demo")
    }

    func session(name: String, cwd: String? = nil) -> VaultSessionInfo {
        UsagePageTests.session("s1", key: "\(name)~11111111", name: name,
                               first: "2026-07-11T10:00:00Z", last: "2026-07-11T11:00:00Z",
                               days: [("2026-07-11", 800_000)], cwd: cwd)
    }

    @Test func namesModeRowShowsTheLeafCodename() {
        let mask = onMask()
        let shown = StreamerUsage.project(sentinel, mask: mask)
        #expect(shown != sentinel)
        #expect(shown == mask.folderName(sentinel))
        // the same directory in another case reads the same codename
        #expect(StreamerUsage.project(sentinel.uppercased(), mask: mask) == shown)
        #expect(StreamerUsage.project(sentinel, mask: .off) == sentinel)
    }

    @Test func fullModeRowShowsTheFolderCodename() {
        let mask = onMask()
        let path = "/Users/demo/code/\(sentinel)"
        let shown = StreamerUsage.project(path, mask: mask)
        #expect(shown == mask.folder(path))
        #expect(!shown.contains(sentinel))
        // and it is the codename the leaf has everywhere else
        #expect(shown == mask.folderName(sentinel))
        #expect(StreamerUsage.project(path, mask: .off) == path)
    }

    @Test func hiddenCodeAndNoneAreNotNames() {
        let mask = onMask()
        #expect(StreamerUsage.project("p-0123456789", mask: mask) == "p-0123456789")
        #expect(StreamerUsage.project(UsageProjectNames.none, mask: mask) == UsageProjectNames.none)
        #expect(StreamerUsage.project("", mask: mask) == "")
    }

    @Test func ambiguousSuffixSurvivesAndTheNameDoesNot() {
        let mask = onMask()
        let shown = StreamerUsage.project("\(sentinel) ~ab12cd34", mask: mask)
        #expect(!shown.contains(sentinel))
        #expect(shown.hasSuffix(" ~ab12cd34"))
        #expect(shown == mask.folderName(sentinel) + " ~ab12cd34")
    }

    @Test func ledgerRowsAreMaskedWhileTheSessionsKeepRealNames() {
        let mask = onMask()
        let rows = UsageLedger.rows([session(name: sentinel)], scope: .all, today: CCLocalDay(year: 2026, month: 7, day: 12))
        let shown = StreamerUsage.rows(rows, mask: mask)
        #expect(!shown[0].projectText.contains(sentinel))
        #expect(!UsageLedger.spoken(shown[0], now: Date(), showsAgent: false).contains(sentinel))
        #expect(shown[0].session.projectName == sentinel)
        #expect(StreamerUsage.rows(rows, mask: .off) == rows)
    }

    @Test func rankedListsAreMasked() {
        let mask = onMask()
        let items = [UsageRanked(name: sentinel, total: 5), UsageRanked(name: "p-0123456789", total: 4)]
        let shown = StreamerUsage.ranked(items, mask: mask)
        #expect(!shown[0].name.contains(sentinel))
        #expect(shown[0].total == 5)
        #expect(shown[1].name == "p-0123456789")
        #expect(StreamerUsage.ranked(items, mask: .off) == items)
    }

    @Test func workingPathIsOmittedWhileOn() {
        let s = session(name: sentinel, cwd: "/Users/demo/code/\(sentinel)")
        let on = UsageLedger.detail(s, recordTitle: "Rec", mask: onMask())
        #expect(!on.joined().contains(sentinel))
        #expect(!on.contains { $0.hasPrefix("Folder:") })
        let off = UsageLedger.detail(s, recordTitle: "Rec")
        #expect(off.contains("Folder: /Users/demo/code/\(sentinel)"))
        #expect(UsageLedger.detail(s, recordTitle: "Rec", mask: .off) == off)
        #expect(onMask().omit("/x") == nil)
    }

    @Test func sessionsCsvKeepsRealNamesWhileOn() {
        _ = onMask()
        let rows = UsageLedger.rows([session(name: sentinel, cwd: "/Users/demo/code/\(sentinel)")], scope: .all,
                                    today: CCLocalDay(year: 2026, month: 7, day: 12))
        let built = UsageLedger.csv(rows, recordTitle: "Rec")
        #expect(built.text.contains(sentinel))
    }

    @Test func metersCsvKeepsRealNamesWhileOn() {
        let point = HistoryStore.Point(t: "2026-10-10T11:00:00Z", v: 42)
        let built = MeterHistoryChart.csv(histories: [sentinel: ["five_hour": [point]]], accounts: [sentinel], account: nil)
        #expect(built.text.contains(sentinel))
    }

    @Test func exportCaptionShowsOnlyWhileOn() {
        #expect(StreamerUsage.exportCaption == "Exports keep real names.")
        #expect(StreamerUsage.exportNote(mask: onMask()) == "Exports keep real names.")
        #expect(StreamerUsage.exportNote(mask: .off) == nil)
    }

    @Test func largestProjectsAndSeatNamesAreMasked() {
        let mask = onMask()
        #expect(!StreamerUsage.encodedProject("-Users-demo-code-\(sentinel)", mask: mask).contains(sentinel))
        #expect(StreamerUsage.encodedProject("-Users-demo-code-\(sentinel)", mask: .off) == "-Users-demo-code-\(sentinel)")
        #expect(!AccountDisplay.label(sentinel, mask: mask).contains(sentinel))
        #expect(StreamerUsage.leaf("/Users/demo/code/\(sentinel)", mask: mask) == mask.folderName(sentinel))
        #expect(StreamerUsage.leaf("/Users/demo/code/\(sentinel)", mask: .off) == sentinel)
    }

    @Test func folderCardsShowTheFolderCodename() {
        let mask = onMask()
        let folder = ClaudeCodeFolders.Folder(path: "/Users/demo/.claude-\(sentinel)")
        #expect(folder.display(home: "/Users/demo") == "~/.claude-\(sentinel)")
        #expect(folder.display(home: "/Users/demo", mask: .off) == "~/.claude-\(sentinel)")
        let on = folder.display(home: "/Users/demo", mask: mask)
        #expect(!on.contains(sentinel))
        #expect(on == mask.folder(folder.path))
    }

    // MARK: skills

    @Test func skillsInARankedListReadCodenames() {
        let mask = onMask()
        let items = [UsageRanked(name: "qxSkill", total: 9), UsageRanked(name: "qxOther", total: 4)]
        let shown = StreamerUsage.skills(items, mask: mask)
        #expect(shown.map(\.name) == [mask.name(.skill, "qxSkill"), mask.name(.skill, "qxOther")])
        #expect(!shown.map(\.name).joined().contains("qx"))
        #expect(shown.map(\.total) == [9, 4])
        #expect(StreamerUsage.skills(items, mask: .off) == items)
        // a skill is not a project: its codename comes from its own category
        #expect(shown[0].name != StreamerUsage.ranked(items, mask: mask)[0].name)
    }

    @Test func theSessionExpansionNamesSkillsByCodename() {
        let mask = onMask()
        let base = session(name: "plain")
        let s = VaultSessionInfo(uuid: base.uuid, root: base.root, projectKey: base.projectKey, projectName: base.projectName,
                                 cwd: nil, firstTs: base.firstTs, lastTs: base.lastTs, total: base.total, byModel: base.byModel,
                                 bySkill: ["qxSkill": 500, "qxOther": 300], byDay: base.byDay, cache: nil, agentCount: 0, agentTokens: 0)
        let on = UsageLedger.detail(s, recordTitle: "Rec", mask: mask)
        let line = on.first { $0.hasPrefix("Skills:") }
        #expect(line != nil)
        #expect(line?.contains("qx") == false)
        #expect(line?.contains(mask.name(.skill, "qxSkill")) == true)
        let off = UsageLedger.detail(s, recordTitle: "Rec")
        #expect(off.contains { $0.hasPrefix("Skills:") && $0.contains("qxSkill") })
        #expect(line?.contains("500") == true)   // the numbers stay
    }
}
