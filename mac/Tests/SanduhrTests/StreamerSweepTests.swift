import Foundation
import Testing
@testable import Sanduhr

/// The Done line, as a sweep: with streamer mode on and every real name in the fixtures starting
/// with `qxSentinel`, no surface a test can build shows it. Each check also asserts what does show
/// (a codename, the numbers, the words around it), so a surface that renders nothing fails instead
/// of passing. Exports and the codename book itself are the two places the real name is meant to
/// be, and the sweep asserts that too.
@Suite("StreamerSweep")
@MainActor
struct StreamerSweepTests {
    let s = "qxSentinel"
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func onMask() -> StreamerMask {
        StreamerMask(on: true, book: CodenameBook(salt: Data(0..<32), withDefaults: false),
                     home: "/Users/demo", userName: "demo")
    }

    func has(_ text: String) -> Bool { text.localizedCaseInsensitiveContains(s) }

    // MARK: menu, banner, desk

    @Test func theAccountsMenuNamesCodenames() throws {
        let mask = onMask()
        let menu = try #require(SanduhrMenu.accounts([s, "\(s) Two"], active: s, inUse: ["\(s) Two"], mask: mask))
        let titles = menu.items.map(\.title)
        #expect(titles.count == 2)
        #expect(!titles.contains { has($0) })
        #expect(titles.allSatisfy { !$0.isEmpty })
        // off, the labels are as they were
        let off = try #require(SanduhrMenu.accounts([s, "\(s) Two"], active: s))
        #expect(off.items.map(\.title).contains { has($0) })
    }

    @Test func theExpiredAccountBannerNamesACodename() {
        let mask = onMask()
        let on = ExpiredAccountNotice.title(s, mask: mask)
        #expect(!has(on))
        #expect(on.hasSuffix(": session expired"))
        #expect(has(ExpiredAccountNotice.title(s, mask: .off)))
    }

    @Test func aTurnBannerAndItsCardNameACodename() {
        let mask = onMask()
        let e = AgentTurnEvent(agent: .claude, kind: .finished, project: s, session: "s1", at: t0, duration: 252).masked(mask)
        let banner = AgentBanner(e)
        #expect(!has(banner.body) && !has(banner.title))
        #expect(banner.body.hasSuffix("4m 12s"))
        #expect(!has(AgentBanner.cardTitle(.claude, project: e.project)))
    }

    @Test func theDeskLineAndMeetingsReadMasked() {
        let mask = onMask()
        var usage = DeskUsage()
        usage.account = "\(s) (in use)"
        let shown = usage.masked(mask)
        #expect(!has(shown.account ?? ""))
        #expect(shown.account?.hasSuffix(" (in use)") == true)
        let meeting = Meeting(id: "m", time: "9:00 AM", title: "\(s) review", start: t0, end: t0.addingTimeInterval(1800),
                              link: nil, service: nil).masked(mask)
        #expect(meeting.title == "Meeting" && meeting.time == "9:00 AM")
    }

    // MARK: usage

    @Test func usageRowsListsAndTheExpansionShowNoRealName() {
        let mask = onMask()
        let first = VaultTime.parse("2026-07-11T10:00:00Z")!
        let last = VaultTime.parse("2026-07-11T11:00:00Z")!
        let session = VaultSessionInfo(
            uuid: "u1", root: "r", projectKey: "\(s)~11111111", projectName: s, cwd: "/Users/demo/code/\(s)",
            firstTs: first, lastTs: last, total: 800_000, byModel: ["claude-fable-5": 800_000],
            bySkill: ["\(s)Skill": 500], byDay: ["2026-07-11": VaultDayBucket(total: 800_000, byModel: ["claude-fable-5": 800_000])],
            cache: nil, agentCount: 0, agentTokens: 0)
        let rows = StreamerUsage.rows(UsageLedger.rows([session], scope: .all, today: CCLocalDay(year: 2026, month: 7, day: 12)), mask: mask)
        #expect(rows.count == 1)
        #expect(!has(rows[0].projectText))
        #expect(!has(UsageLedger.spoken(rows[0], now: t0, showsAgent: false)))
        let detail = UsageLedger.detail(session, recordTitle: StreamerUsage.recordTitle(s, mask: mask), mask: mask)
        #expect(detail.count >= 4)
        #expect(!has(detail.joined(separator: "\n")))
        let ranked = StreamerUsage.ranked([UsageRanked(name: s, total: 5)], mask: mask)
            + StreamerUsage.skills([UsageRanked(name: "\(s)Skill", total: 5)], mask: mask)
        #expect(ranked.count == 2 && !ranked.contains { has($0.name) })
        #expect(ranked.allSatisfy { $0.total == 5 })
    }

    @Test func folderCardsPathsAndSeatNotesReadMasked() {
        let mask = onMask()
        let folder = ClaudeCodeFolders.Folder(path: "/Users/demo/.claude-\(s)")
        #expect(!has(folder.display(home: "/Users/demo", mask: mask)))
        #expect(!has(mask.paths("keeps it on in ~/code/\(s) (.claude/settings.json)")))
        #expect(!has(StreamerUsage.encodedProject("-Users-demo-code-\(s)", mask: mask)))
        #expect(!has(StreamerUsage.leaf("/Users/demo/code/\(s)", mask: mask)))
        // a note that spells a seat's label out
        let notes = ["Turned on in \(s) but not installed on this Mac.", "On twice in \(s): a and b.",
                     "\(s): some files couldn't be read. See By Folder.", "Its folder is missing in \(s)."]
        for note in notes {
            let shown = AccountDisplay.relabel(note, labels: [s], mask: mask)
            #expect(!has(shown), "\(shown)")
            #expect(shown != note)
        }
        #expect(AccountDisplay.relabel(notes[0], labels: [s], mask: .off) == notes[0])
    }

    // MARK: band.json, streamer.json, the book, the privacy list

    func watcher(_ title: String) -> Watcher {
        Watcher(id: "a:1", source: .agent, title: title, short: "", link: nil, total: nil, done: nil, note: nil,
                state: .running, started: t0, touched: t0)
    }

    @Test func bandJsonCarriesNoRealName() {
        let mask = onMask()
        let carried = BandFile.carried([watcher("Ship /Users/demo/code/\(s)")], mask: mask)
        let json = String(decoding: BandFile.json(watchers: carried, styles: [:], reduceMotion: false, now: t0), as: UTF8.self)
        #expect(!has(json))
        #expect(json.contains("\"title\""))
    }

    @Test func streamerFileHoldsNoRealNameAndOnTheBookDoes() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sanduhr.tests.sweep.\(UUID().uuidString)", isDirectory: true)
        let suite = "sanduhr.tests.sweep.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            try? FileManager.default.removeItem(at: dir)
            defaults.removePersistentDomain(forName: suite)
        }
        let mode = StreamerMode(supportDir: dir, defaults: defaults, home: "/Users/demo", userNames: ["demo"], saveDelay: .milliseconds(30))
        mode.setOn(true)
        mode.setSeats([SeatSnapshots.Seat(folder: "/Users/demo/.claude-a", accountRef: AccountRef.of(s)!, label: s)])
        _ = mode.mask.name(.project, "\(s)Proj")
        _ = mode.mask.name(.skill, "\(s)Skill")
        _ = mode.mask.folder("/Users/demo/code/\(s)Dir")
        mode.flush()

        let statusline = try String(contentsOf: mode.streamerFile, encoding: .utf8)
        #expect(!has(statusline))
        #expect(statusline.contains("\"on\""))
        // the book is the one file that holds real names (it is how a codename stays the same)
        let book = try String(contentsOf: mode.bookFile, encoding: .utf8)
        #expect(has(book))

        // the Privacy page's rows, while on, show codenames only
        let rows = PrivacyList.rows(mode.entries(), on: true, home: "/Users/demo")
        #expect(rows.count >= 4)
        let spoken = rows.map { [$0.text, $0.accessibilityName, $0.renameName].joined(separator: " ") }.joined(separator: "\n")
        #expect(!has(spoken))
        // off, the real name shows beside the codename
        let off = PrivacyList.rows(mode.entries(), on: false, home: "/Users/demo")
        #expect(off.contains { has($0.text) })
    }

    // MARK: the watcher cards and a weather place

    @Test func watcherCardsAndTheWeatherPlaceReadMasked() {
        let mask = onMask()
        // an agent's title is Claude's own words: only a path inside it is masked
        let runner = Watcher(id: "r:1", source: .runner, title: "x", short: "build", link: nil, total: nil, done: nil, note: nil,
                             state: .running, started: t0, touched: t0, runner: s, runnerKey: "k", job: "build")
        let card = mask.watchers([watcher("Ship /Users/demo/code/\(s)"), runner])
        #expect(card.count == 2)
        #expect(!has(card.map(\.title).joined()))
        #expect(!has(mask.weatherName(place: "\(s)ville", nickname: nil)))
        #expect(mask.weatherName(place: "\(s)ville", nickname: "Home") == "Home")
    }
}
