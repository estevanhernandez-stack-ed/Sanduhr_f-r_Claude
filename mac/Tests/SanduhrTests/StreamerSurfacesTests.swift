import Foundation
import Testing
@testable import Sanduhr

/// Streamer mode on notifications, watchers, the band file, meetings, the weather piece and the packs made here.
/// Every name is made up; `qxSentinel` stands for any real name.
@Suite("StreamerSurfaces")
struct StreamerSurfacesTests {
    let sentinel = "qxSentinel"
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func onMask() -> StreamerMask {
        StreamerMask(on: true, book: CodenameBook(salt: Data(0..<32), withDefaults: false),
                     home: "/Users/demo", userName: "demo")
    }

    // MARK: Notifications and turn cards

    @Test func finishedBannerNamesTheCodenameAndKeepsTheDuration() {
        let mask = onMask()
        let e = AgentTurnEvent(agent: .claude, kind: .finished, project: sentinel, session: "s1", at: t0, duration: 252)
        let banner = AgentBanner(e.masked(mask))
        #expect(banner.body == "\(mask.folderName(sentinel)), 4m 12s")
        #expect(!banner.body.contains(sentinel))
        #expect(AgentBanner(e.masked(.off)).body == "\(sentinel), 4m 12s")
    }

    @Test func turnCardTitleUsesTheCodename() {
        let mask = onMask()
        let e = AgentTurnEvent(agent: .codex, kind: .waiting, project: sentinel, session: "s1", at: t0, duration: nil)
        let title = AgentBanner.cardTitle(.codex, project: e.masked(mask).project)
        #expect(title == "Codex · \(mask.folderName(sentinel))")
    }

    @Test func aTurnWithNoProjectStaysWithout() {
        let e = AgentTurnEvent(agent: .claude, kind: .finished, project: nil, session: "s1", at: t0, duration: 5)
        #expect(e.masked(onMask()) == e)
    }

    // MARK: Watchers and band.json

    func agentWatcher(_ title: String) -> Watcher {
        Watcher(id: "a:1", source: .agent, title: title, short: "", link: nil, total: nil, done: nil, note: nil,
                state: .running, started: t0, touched: t0)
    }

    func runnerWatcher() -> Watcher {
        Watcher(id: "r:1", source: .runner, title: "x", short: "build", link: nil, total: nil, done: nil, note: nil,
                state: .running, started: t0, touched: t0, runner: sentinel, runnerKey: "k", job: "build")
    }

    @Test func bandFileCarriesMaskedTitlesWhileOn() throws {
        let mask = onMask()
        let w = agentWatcher("Ship /Users/demo/code/\(sentinel)")
        let carried = BandFile.carried([w, runnerWatcher()], mask: mask)
        let json = String(decoding: BandFile.json(watchers: carried, styles: [:], reduceMotion: false, now: t0), as: UTF8.self)
        #expect(!json.contains(sentinel))
        #expect(json.contains(mask.folderName(sentinel)))
        let off = String(decoding: BandFile.json(watchers: BandFile.carried([w]), styles: [:], reduceMotion: false, now: t0),
                         as: UTF8.self)
        #expect(off.contains(sentinel))
    }

    @MainActor @Test func deskWatcherCardsGetTheRunnerCodename() {
        let model = DeskModel()
        model.streamerMask = onMask()
        model.setWatchers([runnerWatcher(), agentWatcher("Ship /Users/demo/code/\(sentinel)")])
        let titles = model.watchers.map(\.title).joined(separator: "|")
        #expect(!titles.contains(sentinel))
        #expect(titles.contains(onMask().name(.runner, sentinel)))
        model.streamerMask = .off
        #expect(model.watchers.map(\.title).joined().contains(sentinel))
    }

    // MARK: Meetings

    func meeting(_ title: String, start: Date, minutes: Double = 30) -> Meeting {
        Meeting(id: "m", time: "10:30", title: title, start: start, end: start.addingTimeInterval(minutes * 60),
                link: nil, service: nil)
    }

    @MainActor @Test func deskMeetingsReadMeetingWithTheTimeKept() {
        let model = DeskModel()
        model.streamerMask = onMask()
        model.setMeetings([meeting(sentinel, start: t0)])
        #expect(model.meetings.map(\.title) == ["Meeting"])
        #expect(model.meetings.map(\.time) == ["10:30"])
        // switching off shows the real title again without a refresh
        model.streamerMask = .off
        #expect(model.meetings.map(\.title) == [sentinel])
    }

    @Test func notchMeetingLineReadsMeeting() {
        let mask = onMask()
        let soon = meeting(sentinel, start: t0.addingTimeInterval(12 * 60 + 5))
        let masked = [soon.masked(mask)]
        for place in [NotchContent.Place.left, .right, .strip] {
            let line = NotchContent.meetingOrTime.text(at: place, meetings: masked, meters: nil, message: nil, now: t0)
            #expect(line?.contains("Meeting") == true)
            #expect(line?.contains(sentinel) == false)
            #expect(line?.contains("12") == true)
        }
        #expect(soon.masked(.off).title == sentinel)
    }

    // MARK: Weather

    @Test func weatherPieceShowsNicknameElseCityCodename() {
        let mask = onMask()
        let place = WeatherPlace.create(sentinel, admin: "Illinois", country: "United States", lat: 1, lon: 2)
        let plain = DeskWeatherShown(place: place, nickname: "", reading: nil, stale: false)
        let code = plain.masked(mask).nickname
        #expect(code == mask.name(.city, place.label))
        #expect(!code.contains(sentinel) && !code.isEmpty)
        #expect(plain.masked(.off).nickname == "")
        var nicked = plain
        nicked.nickname = "Home"
        #expect(nicked.masked(mask).nickname == "Home")
        #expect(DeskWeatherShown().masked(mask).nickname == "")
    }

    @MainActor @Test func weatherPageNamesTheCityByCodenameWhileOn() {
        let mask = onMask()
        let suite = UserDefaults(suiteName: "sanduhr.tests.streamersurfaces." + UUID().uuidString)!
        var settings = DeskWeatherSettings.load(suite)
        settings.place = WeatherPlace.create(sentinel, admin: nil, country: nil, lat: 1, lon: 2)
        settings.save(suite)
        let page = WeatherPageModel(defaults: suite)
        let shown = page.placeText(mask: mask)
        #expect(!shown.contains(sentinel) && shown != "No city set")
        #expect(page.placeText(mask: .off).contains(sentinel))
    }

    // MARK: Packs made here

    @Test func aPackMadeHereReadsAsItsAddOnCodename() {
        let mask = onMask()
        let mine = WidgetsModel.InstalledRow(id: "my-pack", name: sentinel, kind: "sprite", version: "1.0.0", madeHere: true)
        let theirs = WidgetsModel.InstalledRow(id: "cat", name: "Moonlit", kind: "sprite", version: "1.0.0", madeHere: false)
        #expect(mine.shownName(mask) == mask.name(.addon, sentinel))
        #expect(mine.shownName(mask) != sentinel)
        #expect(mine.shownName(.off) == sentinel)
        #expect(theirs.shownName(mask) == "Moonlit")
    }

    @Test func fileInstallLineUsesTheShownName() {
        let manifest = PackManifest(id: "p", name: sentinel, version: "1.0.0", author: "a", license: "MIT", kind: "theme",
                                     sanduhrMin: "1", description: "d", files: [], preview: nil)
        let line = WidgetFileInstall.line(for: manifest, wasUpdate: false, isSprite: false, deskOn: true,
                                          companionShown: true, showName: { _ in "Codename" })
        #expect(line.hasPrefix("Codename is installed"))
        #expect(!line.contains(sentinel))
    }

    @MainActor @Test func theStatusAfterMakingASpriteNamesItsCodename() {
        let mask = onMask()
        let root = WidgetTestRoot()
        let w = WidgetsModel(store: root.store(), defaults: WidgetScratchDefaults().defaults,
                             makeClient: { WidgetCatalogClient(fetch: { _, _ in nil }, marker: $0) }, changed: {})
        w.mask = { mask }
        let input = WidgetNewSprite.Input(png: WidgetOwnArtTests.sheet(32, 16), cellWidth: 8, cellHeight: 8, name: sentinel,
                                          scale: nil, tags: ["walk": [0, 1, 2], "sit": [4]])
        #expect(w.installNewSprite(input).isEmpty)
        let status = w.ownArtStatus ?? ""
        #expect(!status.contains(sentinel) && status.contains("stays on this Mac"))
        let row = w.installed.first { $0.madeHere }
        #expect(row.map { $0.shownName(mask) != sentinel } == true)
        #expect(w.shownName(row?.id ?? "") == row?.shownName(mask))
    }
}
