import Combine
import Foundation
import Testing
@testable import Sanduhr

/// Streamer mode, the mask and the switch (port of Windows' `StreamerMaskTests` and
/// `StreamerServiceTests`, with the Mac's POSIX path rules). Every name here is made up and every
/// file lives in a temp folder: nothing touches the real Application Support folder or defaults.

@Suite("StreamerMask")
struct StreamerMaskTests {
    let salt = Data(repeating: 21, count: Codenames.saltBytes)
    let home = "/Users/demo"

    func book() -> CodenameBook {
        let b = CodenameBook(salt: salt)
        b.userNames = ["demo"]
        return b
    }

    func mask(_ book: CodenameBook? = nil, on: Bool = true, assigned: ((CodenameCategory) -> Void)? = nil) -> StreamerMask {
        StreamerMask(on: on, book: book ?? self.book(), home: home, userName: "demo", assigned: assigned)
    }

    // MARK: names

    @Test func offShowsRealNamesAndAssignsNothing() {
        let b = book()
        let off = mask(b, on: false)
        #expect(off.name(.project, "alpha") == "alpha")
        #expect(off.name(.account, "Work") == "Work")
        #expect(off.folderName("alpha") == "alpha")
        #expect(off.folder("/Users/demo/code/alpha") == "~/code/alpha")
        #expect(off.paths("see /Users/demo/code/alpha") == "see /Users/demo/code/alpha")
        #expect(off.meeting("Standup") == "Standup")
        #expect(off.omit("/Users/demo/code/alpha") == "/Users/demo/code/alpha")
        #expect(b.count == 0)
        #expect(!StreamerMask.off.on)
        #expect(StreamerMask.off.name(.project, "alpha") == "alpha")
    }

    @Test func onWithoutABookStaysOff() {
        let m = StreamerMask(on: true, book: nil, home: home, userName: "demo")
        #expect(!m.on)
        #expect(m.name(.project, "alpha") == "alpha")
    }

    @Test func onShowsCodenamesAndShownStaysReal() {
        let b = book()
        let m = mask(b)
        let code = m.name(.project, "alpha")
        #expect(Codenames.isCodename(code))
        #expect(m.name(.project, "alpha") == code)
        #expect(m.name(.project, "  alpha ") == code)
        #expect(m.hides(.project, "alpha"))
        #expect(m.name(.project, "") == "" && m.name(.project, nil) == "" && m.name(.project, "  ") == "  ")
        b.setShown(.project, "alpha", true)
        #expect(m.name(.project, "alpha") == "alpha")
        #expect(!m.hides(.project, "alpha"))
        #expect(m.name(.addon, "sanduhr-meters") == "sanduhr-meters")
    }

    @Test func accountsDifferingOnlyInCaseGetDistinctCodenames() {
        let m = mask()
        #expect(m.name(.account, "Work") != m.name(.account, "work"))
        #expect(m.name(.account, "Work") == m.name(.account, " Work "))
    }

    @Test func anAnnouncementFiresOncePerNewName() {
        var seen: [CodenameCategory] = []
        let m = mask(assigned: { seen.append($0) })
        _ = m.name(.account, "Work")
        _ = m.name(.account, "Work")
        _ = m.name(.project, "alpha")
        #expect(seen == [.account, .project])
        _ = m.name(.addon, "sanduhr")   // shown by default: nothing assigned
        #expect(seen.count == 2)
    }

    @Test func pCodesStayAsTheyAre() {
        let m = mask()
        let hidden = VaultHiddenName.of("alpha")
        #expect(m.name(.project, hidden) == hidden)
        #expect(m.folderName(hidden) == hidden)
        #expect(!m.hides(.project, hidden))
        // Not a hidden-name code: too short, upper-case hex, a different prefix.
        #expect(m.name(.project, "p-0123") != "p-0123")
        #expect(m.name(.project, "p-ABCDEF0123") != "p-ABCDEF0123")
        #expect(m.name(.project, "q-0123456789") != "q-0123456789")
        #expect(m.book!.count == 3)
    }

    // MARK: one directory, one codename

    @Test func folderAndLeafAgree() {
        let m = mask()
        let leaf = m.name(.project, "alpha")
        #expect(m.folderName("alpha") == leaf)
        #expect(m.folderName("Alpha") == leaf)
        let shown = m.folder("/Users/demo/code/alpha")
        #expect(shown == leaf && shown.hasSuffix(leaf))
        #expect(!shown.contains("alpha") && !shown.contains("/"))
    }

    @Test func aFolderHasOneCodenameHoweverItsPathIsWritten() {
        let m = mask()
        let a = m.folder("/Users/demo/Code/Alpha")
        #expect(a == m.folder("/Users/demo/code/alpha"))
        #expect(a == m.folder("/Users/demo/code/alpha/"))
        #expect(a == m.folder("/Users/demo/code/./alpha"))
        #expect(StreamerMask.folderKey("/Users/demo/Code/Alpha/") == StreamerMask.folderKey("/users/demo/code/alpha"))
        #expect(StreamerMask.folderKey("/Users/demo/code/alpha") == "/users/demo/code/alpha")
        #expect(StreamerMask.folderKey("~/code/alpha") == NSString(string: "~/code/alpha").expandingTildeInPath.lowercased())
    }

    @Test func aShownFolderKeepsItsRealPath() {
        let b = book()
        let m = mask(b)
        let key = StreamerMask.folderKey("/Users/demo/code/alpha")
        #expect(m.hidesFolder("/Users/demo/code/alpha"))
        b.setShown(.folder, key, true)
        #expect(!m.hidesFolder("/Users/demo/code/alpha"))
        #expect(m.folder("/Users/demo/code/alpha") == "~/code/alpha")
        #expect(m.folder("/Volumes/Ext/gamma") != "/Volumes/Ext/gamma")
    }

    @Test func aTildePathIsExpandedAgainstTheMasksHome() {
        let m = mask()
        #expect(m.folder("~/code/alpha") == m.folder("/Users/demo/code/alpha"))
        #expect(mask(on: false).folder("/Users/demo") == "~")
        #expect(mask(on: false).folder("/Users/demo/") == "~")
        #expect(mask(on: false).folder("/Users/demox/code") == "/Users/demox/code")
    }

    // MARK: paths

    @Test func pathsRewritesPosixPaths() {
        let m = mask()
        let out = m.paths("see /Users/demo/code/alpha and ~/code/beta and /Volumes/Ext/gamma, user demo")
        #expect(!out.contains("alpha") && !out.contains("beta") && !out.contains("gamma") && !out.contains("demo"))
        #expect(!out.contains("Ext"))
        #expect(out.hasPrefix("see ~/…/"))
        #expect(out.contains("/Volumes/…/"))
        // The leaf reads the same codename as everywhere else.
        #expect(out.contains(m.folderName("alpha")) && out.contains(m.folderName("beta")) && out.contains(m.folderName("gamma")))
    }

    @Test func pathsShapes() {
        let m = mask()
        let alpha = m.folderName("alpha")
        #expect(m.paths("/Users/demo") == "~")
        #expect(m.paths("~/") == "~")
        #expect(m.paths("/Users/demo/alpha") == "~/\(alpha)")
        #expect(m.paths("~/a/b/alpha") == "~/…/\(alpha)")
        #expect(m.paths("/Users/someoneelse/work/alpha") == "~/…/\(alpha)")
        #expect(m.paths("/Volumes/Ext") == "/Volumes/…")
        #expect(m.paths("/Volumes/Ext/alpha") == "/Volumes/…/\(alpha)")
        #expect(m.paths("Failed at /Users/demo/code/alpha.") == "Failed at ~/…/\(alpha).")
        #expect(m.paths("(~/code/alpha), then") == "(~/…/\(alpha)), then")
        #expect(m.paths("'/Users/demo/My Clients/alpha'") == "'~/…/\(alpha)'")
    }

    @Test func pathsKeepsFileNamesAndLeavesProseAlone() {
        let m = mask()
        #expect(m.paths("can't read ~/Library/Application Support/Sanduhr/seats.json: denied")
            == "can't read ~/…/seats.json: denied")
        #expect(m.paths("either/or, and/or 3/4, a Users/ folder, https://example.test/Users/x")
            == "either/or, and/or 3/4, a Users/ folder, https://example.test/Users/x")
        #expect(m.paths("no path here") == "no path here")
        #expect(m.paths(nil) == "" && m.paths("") == "")
    }

    @Test func pathsHasABoundaryOnTheUserName() {
        let m = mask()
        #expect(m.paths("demonstrate the demo") == "demonstrate the $USER")
        #expect(m.paths("/Users/demonstrate/x/alpha") == "~/…/\(m.folderName("alpha"))")
    }

    @Test func pathsUsesTheHomeWhenItIsNotUnderUsers() {
        let m = StreamerMask(on: true, book: book(), home: "/var/work/zed", userName: "zed")
        let out = m.paths("at /var/work/zed/code/alpha now")
        #expect(out == "at ~/…/\(m.folderName("alpha")) now")
        #expect(m.paths("zed") == "$USER")
    }

    // MARK: the rest

    @Test func omitHidesWhileOn() {
        #expect(mask().omit("/Users/demo/x") == nil)
        #expect(mask().omit(nil) == nil)
        #expect(mask(on: false).omit("/x") == "/x")
    }

    @Test func meetingIsGeneric() {
        #expect(mask().meeting("1:1 with someone") == "Meeting")
        #expect(StreamerMask.off.meeting("Standup") == "Standup")
    }

    @Test func weatherPrefersTheNickname() {
        let m = mask()
        #expect(m.weatherName(place: "Springfield", nickname: "Home") == "Home")
        let code = m.weatherName(place: "Springfield", nickname: nil)
        #expect(Codenames.isCodename(code) && code == m.name(.city, "Springfield"))
        #expect(m.weatherName(place: "Springfield", nickname: "  ") == code)
        #expect(m.weatherName(place: nil, nickname: nil) == "")
        #expect(mask(on: false).weatherName(place: "Springfield", nickname: nil) == "Springfield")
        #expect(mask(on: false).weatherName(place: "Springfield", nickname: "Home") == "Home")
    }

    func watcher(_ id: String, _ source: WatcherSource, title: String, runner: String? = nil, job: String? = nil) -> Watcher {
        Watcher(id: id, source: source, title: title, short: title, note: "in /Users/demo/code/alpha",
                state: .running, started: Date(timeIntervalSince1970: 0), touched: Date(timeIntervalSince1970: 0),
                runner: runner, job: job)
    }

    @Test func aRunnerCardNamesItsRunnerByCodenameAndKeepsTheJob() {
        let m = mask()
        let out = m.watchers([watcher("r", .runner, title: "ci-box-7 · build", runner: "ci-box-7", job: "build")])
        #expect(out[0].title == "\(m.name(.runner, "ci-box-7")) · build")
        #expect(!out[0].title.contains("ci-box-7"))
        #expect(out[0].id == "r")
    }

    @Test func otherCardsKeepTheirWordsAndLoseTheirPaths() {
        let m = mask()
        let out = m.watchers([watcher("a", .agent, title: "Review ~/code/alpha/notes.md")])
        #expect(out[0].title == "Review ~/…/notes.md")
        #expect(out[0].note == "in ~/…/\(m.folderName("alpha"))")
        #expect(out[0].short == out[0].title)
        let plain = watcher("b", .automatic, title: "deploy")
        #expect(m.watchers([plain])[0].title == "deploy")
        #expect(mask(on: false).watchers([watcher("a", .agent, title: "x ~/code/alpha")])[0].title == "x ~/code/alpha")
    }
}

@MainActor
@Suite("StreamerMode")
struct StreamerModeTests {
    @MainActor final class Rig {
        let dir: URL
        let suite: String
        let defaults: UserDefaults

        init() {
            dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("sanduhr.tests.streamer.\(UUID().uuidString)", isDirectory: true)
            suite = "sanduhr.tests.streamer.\(UUID().uuidString)"
            defaults = UserDefaults(suiteName: suite)!
        }

        deinit {
            try? FileManager.default.removeItem(at: dir)
            defaults.removePersistentDomain(forName: suite)
        }

        var file: URL { dir.appendingPathComponent(Codenames.fileName) }
        var bad: URL { dir.appendingPathComponent(Codenames.fileName + ".bad") }

        func mode() -> StreamerMode {
            StreamerMode(supportDir: dir, defaults: defaults, home: "/Users/demo", userNames: ["demo"], saveDelay: .milliseconds(30))
        }
    }

    @Test func startsOffAndTouchesNothing() {
        let rig = Rig()
        let m = rig.mode()
        #expect(!m.isOn && !m.mask.on && m.book == nil)
        #expect(m.mask.name(.project, "alpha") == "alpha")
        #expect(!FileManager.default.fileExists(atPath: rig.dir.path))
        #expect(rig.defaults.object(forKey: "streamerMode") == nil)
    }

    @Test func turningOnCreatesAndSavesTheBook() throws {
        let rig = Rig()
        let m = rig.mode()
        m.setOn(true)
        #expect(m.isOn && m.mask.on && m.book != nil)
        #expect(rig.defaults.bool(forKey: "streamerMode"))
        #expect(FileManager.default.fileExists(atPath: rig.file.path))
        let perms = try FileManager.default.attributesOfItem(atPath: rig.file.path)[.posixPermissions] as? NSNumber
        #expect(perms?.intValue == 0o600)
        #expect(Codenames.load(from: rig.file) != nil)
        #expect(Codenames.isCodename(m.mask.name(.project, "alpha")))
    }

    @Test func switchPublishes() {
        let rig = Rig()
        let m = rig.mode()
        var seen: [Bool] = []
        let sub = m.$isOn.dropFirst().sink { seen.append($0) }
        m.setOn(true)
        m.setOn(true)
        m.setOn(false)
        #expect(seen == [true, false])
        #expect(!m.mask.on && m.mask.name(.project, "alpha") == "alpha")
        sub.cancel()
    }

    @Test func aViewModelObservingTheSwitchSeesTheNewMaskWhenItFires() {
        let rig = Rig()
        let m = rig.mode()
        var shown: [String] = []
        // What a view does: re-read the mask when the object changes. The mask is already new when the
        // change is announced.
        let sub = m.$isOn.dropFirst().sink { isOn in shown.append(m.mask.name(.project, "alpha") + (isOn ? "|on" : "|off")) }
        m.setOn(true)
        m.setOn(false)
        #expect(shown.count == 2)
        #expect(shown[0] != "alpha|on" && shown[0].hasSuffix("|on"))
        #expect(shown[1] == "alpha|off")
        sub.cancel()
    }

    @Test func theSwitchSurvivesARestartAndKeepsTheCodenames() {
        let rig = Rig()
        let first = rig.mode()
        first.setOn(true)
        let code = first.mask.name(.project, "alpha")
        first.flush()
        let second = rig.mode()
        #expect(second.isOn && second.mask.on)
        #expect(second.mask.name(.project, "alpha") == code)
    }

    @Test func assignsPersistWithoutAnExplicitSave() async throws {
        let rig = Rig()
        let m = rig.mode()
        m.setOn(true)
        let code = m.mask.name(.account, "Work")
        try await Task.sleep(for: .milliseconds(400))
        let loaded = try #require(Codenames.load(from: rig.file))
        #expect(loaded.codename(.account, "Work") == code)
    }

    @Test func flushSavesAtOnce() throws {
        let rig = Rig()
        let m = rig.mode()
        m.setOn(true)
        let code = m.mask.name(.account, "Work")
        m.flush()
        #expect(try #require(Codenames.load(from: rig.file)).codename(.account, "Work") == code)
    }

    @Test func damagedBookStillMasks() throws {
        let rig = Rig()
        try FileManager.default.createDirectory(at: rig.dir, withIntermediateDirectories: true)
        try Data("{ not json at all".utf8).write(to: rig.file)
        let m = rig.mode()
        m.setOn(true)
        #expect(FileManager.default.fileExists(atPath: rig.bad.path))
        #expect(try String(contentsOf: rig.bad, encoding: .utf8) == "{ not json at all")
        #expect(Codenames.load(from: rig.file) != nil)
        let code = m.mask.name(.project, "alpha")
        #expect(Codenames.isCodename(code))
    }

    @Test func aForeignBookIsMovedAsideToo() throws {
        let rig = Rig()
        try FileManager.default.createDirectory(at: rig.dir, withIntermediateDirectories: true)
        try Data(#"{"schema_version": 2, "salt": "AAAA"}"#.utf8).write(to: rig.file)
        try Data("older".utf8).write(to: rig.bad)
        let m = rig.mode()
        m.setOn(true)
        #expect(Codenames.isCodename(m.mask.name(.project, "alpha")))
        #expect(try String(contentsOf: rig.bad, encoding: .utf8).contains("schema_version"))
    }

    @Test func aTooLargeBookIsMovedAside() throws {
        let rig = Rig()
        try FileManager.default.createDirectory(at: rig.dir, withIntermediateDirectories: true)
        try Data(count: Codenames.maxFileBytes + 1).write(to: rig.file)
        let m = rig.mode()
        m.setOn(true)
        #expect(FileManager.default.fileExists(atPath: rig.bad.path))
        #expect(Codenames.isCodename(m.mask.name(.project, "alpha")))
    }

    @Test func aDamagedBookWithTheSwitchAlreadyOnStillMasksAtLaunch() throws {
        let rig = Rig()
        rig.defaults.set(true, forKey: "streamerMode")
        try FileManager.default.createDirectory(at: rig.dir, withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: rig.file)
        let m = rig.mode()
        #expect(m.isOn && m.mask.on)
        #expect(Codenames.isCodename(m.mask.name(.project, "alpha")))
        #expect(FileManager.default.fileExists(atPath: rig.bad.path))
    }

    @Test func shuffleDrawsAgainAndPublishes() {
        let rig = Rig()
        let m = rig.mode()
        m.setOn(true)
        let before = (0..<12).map { m.mask.name(.project, "p\($0)") }
        var changes = 0
        let sub = m.objectWillChange.sink { changes += 1 }
        m.shuffle()
        #expect(changes >= 1)
        let after = (0..<12).map { m.mask.name(.project, "p\($0)") }
        #expect(before != after)
        #expect(Codenames.load(from: rig.file)?.salt == m.book?.salt)
        sub.cancel()
    }

    @Test func renameAndShownAreSavedAndPublish() throws {
        let rig = Rig()
        let m = rig.mode()
        m.setOn(true)
        _ = m.mask.name(.project, "alpha")
        var changes = 0
        let sub = m.objectWillChange.sink { changes += 1 }
        #expect(m.rename(.project, "alpha", to: "Stage Name") == .ok)
        #expect(m.mask.name(.project, "alpha") == "Stage Name")
        #expect(m.rename(.project, "alpha", to: "alpha") == .realName)
        m.setShown(.project, "beta", true)
        #expect(m.mask.name(.project, "beta") == "beta")
        #expect(changes >= 2)
        let loaded = try #require(Codenames.load(from: rig.file))
        #expect(loaded.codename(.project, "alpha") == "Stage Name" && loaded.isChosen(.project, "alpha"))
        #expect(loaded.isShown(.project, "beta"))
        sub.cancel()
    }

    @Test func entriesAssignsACodenameToEveryShownNameWhileOn() {
        let rig = Rig()
        let m = rig.mode()
        m.setOn(true)
        m.setShown(.project, "beta", true)
        let entry = m.entries().first { $0.real == "beta" }
        #expect(entry?.shown == true)
        #expect(entry?.codename != nil)
    }

    @Test func nothingIsWrittenAfterReset() {
        let rig = Rig()
        let m = rig.mode()
        ResetGate.$testOverride.withValue(true) {
            m.setOn(true)
            m.flush()
        }
        #expect(!FileManager.default.fileExists(atPath: rig.file.path))
    }
}
