import Foundation
import Testing
@testable import Sanduhr

/// Streamer mode, the codename book (port of Windows' `CodenamesTests`): the pool, the draw, the
/// rename rules, the allowlist, shuffle, and the file, including a damaged or foreign one.

@Suite("Codenames")
struct CodenamesTests {
    let salt = Data(0..<32)
    let userNames = ["demouser", "Demo Person"]

    func fill(_ byte: UInt8) -> Data { Data(repeating: byte, count: Codenames.saltBytes) }

    func book(_ salt: Data? = nil, defaults: Bool = true) -> CodenameBook {
        let b = CodenameBook(salt: salt ?? self.salt, withDefaults: defaults)
        b.userNames = userNames
        return b
    }

    func tempFile() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("sanduhr.tests.codenames.\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent(Codenames.fileName)
    }

    func cleanup(_ url: URL) { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    func squash(_ s: String) -> String { String(s.filter(\.isLetter)).lowercased() }

    @Test func poolMatchesWindows() {
        #expect(Codenames.firstWords.count == 14 && Codenames.secondWords.count == 14)
        #expect(Codenames.pool.count == 196 && Codenames.pool.first == "Dune Fox")
        #expect(Set(Codenames.pool.map { $0.lowercased() }).count == 196)
        #expect(Codenames.pool.contains("Quartz Heron") && Codenames.pool.contains("Saffron Moth"))
        #expect(!Codenames.denyPairs.isEmpty)
        let deny = Set(Codenames.denyPairs.map(squash))
        #expect(Codenames.pool.filter { deny.contains(squash($0)) }.isEmpty)
        #expect(!Codenames.firstWords.contains("Desert") && !Codenames.secondWords.contains("Eagle"))
    }

    // Vectors computed from Windows' algorithm with salt 0x00...0x1f; the two platforms must agree.
    @Test func startIndexMatchesWindows() {
        #expect(Codenames.startIndex(salt: salt, category: .folder, real: "/users/demo/code/alpha") == 148)
        #expect(Codenames.startIndex(salt: salt, category: .project, real: "alpha") == 140)
        #expect(Codenames.startIndex(salt: salt, category: .account, real: "Work") == 37)
        #expect(CodenameBook(salt: salt, withDefaults: false).assign(.account, "Work") == "Mesa Owl")
    }

    @Test func assignIsStableAndAgreesAcrossBooks() {
        let a = book(fill(7))
        let first = a.assign(.account, "Work")
        #expect(a.assign(.account, "Work") == first)
        #expect(a.codename(.account, "Work") == first)
        #expect(Codenames.isCodename(first))
        #expect(book(fill(7)).assign(.account, "Work") == first)
        #expect(a.codename(.account, "Never seen") == nil)
    }

    @Test func anotherSaltGivesAnotherCodenameForMostNames() {
        let a = book(fill(1)), b = book(fill(2))
        let names = (0..<20).map { "project-\($0)" }
        let same = names.filter { a.assign(.project, $0) == b.assign(.project, $0) }.count
        #expect(same < 5)
    }

    @Test func noCodenameIsSharedAcrossCategories() {
        let b = book(fill(3))
        var all: [String] = []
        for c in CodenameCategory.allCases { for i in 0..<10 { all.append(b.assign(c, "same-name-\(i)")) } }
        #expect(Set(all).count == all.count)
    }

    @Test func aRealNameThatLooksLikeACodenameStillGetsAnother() {
        let b = book(fill(4))
        for name in Codenames.pool {
            #expect(b.assign(.account, name).lowercased() != name.lowercased())
            #expect(b.assign(.repo, name.lowercased()).lowercased() != name.lowercased())
        }
    }

    @Test func pastTheFullPoolANumeralIsAdded() {
        let b = book(fill(5))
        let names = (0..<200).map { b.assign(.project, "p\($0)") }
        #expect(Set(names).count == 200)
        #expect(names.prefix(196).allSatisfy { Codenames.pool.contains($0) })
        #expect(names.dropFirst(196).allSatisfy { $0.hasSuffix(" 2") && Codenames.isCodename($0) })
        #expect(names.allSatisfy { Codenames.isCodename($0) })
    }

    @Test func caseAndSpacingKeys() {
        // The book keys on exactly what it is given: the mask trims, and lower-cases a folder path.
        let b = book(defaults: false)
        let work = b.assign(.account, "Work")
        let lower = b.assign(.account, "work ")
        #expect(work != lower)
        #expect(b.assign(.account, "Work") == work)
        let one = b.assign(.folder, "/users/demo/code/alpha")
        #expect(b.assign(.folder, "/users/demo/code/alpha") == one)
        #expect(b.count == 3)
    }

    @Test func renameRules() {
        let b = book(defaults: false)
        _ = b.assign(.folder, "/users/demo/.claude-work"); _ = b.assign(.project, "alpha")
        #expect(b.rename(.project, "alpha", to: String(repeating: "x", count: 33)) == .tooLong)
        #expect(b.rename(.folder, "/users/demo/.claude-work", to: String(repeating: "x", count: 25)) == .tooLongForFolder)
        #expect(b.rename(.project, "alpha", to: String(repeating: "x", count: 32)) == .ok)
        #expect(b.rename(.project, "alpha", to: "a\u{200B}b") == .badCharacter)
        #expect(b.rename(.project, "alpha", to: "claude-work") == .realName)   // a folder leaf without its dot
        #expect(b.rename(.project, "alpha", to: ".CLAUDE-work") == .realName)  // with it, any case
        #expect(b.rename(.project, "alpha", to: "work") == .realName)          // the statusline's label for it
        #expect(b.rename(.project, "alpha", to: "ALPHA") == .realName)
        #expect(b.rename(.project, "alpha", to: " Demo Person ") == .realName) // the Mac full name
        #expect(b.rename(.project, "alpha", to: "DEMOUSER") == .realName)      // the Mac user name
        #expect(b.rename(.project, "alpha", to: "  ") == .cleared)
        #expect(b.rename(.project, "alpha", to: "Quiet Lake") == .ok && b.isChosen(.project, "alpha"))
        #expect(b.codename(.project, "alpha") == "Quiet Lake")
    }

    @Test func renameRefusesACodenameInUseInAnyCase() {
        let b = book(defaults: false)
        let taken = b.assign(.account, "Work")
        _ = b.assign(.project, "alpha")
        #expect(b.rename(.project, "alpha", to: taken.lowercased()) == .taken)
        #expect(b.rename(.project, "alpha", to: taken.uppercased()) == .taken)
        // Its own codename is not taken from itself.
        #expect(b.rename(.account, "Work", to: taken.lowercased()) == .ok)
    }

    @Test func renameBlankRedrawsOnlyAPickedName() {
        let b = book(defaults: false)
        let drawn = b.assign(.project, "alpha")
        #expect(b.rename(.project, "alpha", to: nil) == .cleared)
        #expect(b.codename(.project, "alpha") == drawn)                        // untouched: nothing was picked
        #expect(b.rename(.project, "alpha", to: "Quiet Lake") == .ok)
        #expect(b.rename(.project, "alpha", to: "") == .cleared)
        #expect(!b.isChosen(.project, "alpha"))
        #expect(b.codename(.project, "alpha") != nil && b.codename(.project, "alpha") != "Quiet Lake")
        #expect(b.rename(.project, "never seen", to: "") == .cleared && b.codename(.project, "never seen") == nil)
    }

    @Test func aRefusedRenameLeavesTheBookAlone() {
        let b = book(defaults: false)
        let before = b.assign(.project, "alpha")
        #expect(b.rename(.project, "alpha", to: "alpha") == .realName)
        #expect(b.codename(.project, "alpha") == before && !b.isChosen(.project, "alpha"))
    }

    @Test func aRealNameThatArrivesLaterDemotesAMatchingPickedCodename() {
        let b = book(defaults: false)
        var demoted: [CodenameCategory] = []
        b.demoted = { demoted.append($0) }
        _ = b.assign(.project, "alpha")
        #expect(b.rename(.project, "alpha", to: "Meadow") == .ok)
        _ = b.assign(.account, "meadow")                                       // a real name equal to it, in another category
        #expect(!b.isChosen(.project, "alpha"))
        #expect(b.codename(.project, "alpha") != "Meadow" && b.codename(.project, "alpha") != nil)
        #expect(demoted == [.project])
    }

    @Test func checkChosenShapes() {
        #expect(Codenames.checkChosen("Quiet Lake") == .ok)
        #expect(Codenames.checkChosen("Café Noir") == .ok)
        #expect(Codenames.checkChosen("e\u{0301}clair") == .ok)                // a decomposed accent is fine
        #expect(Codenames.checkChosen("") == .badCharacter)
        #expect(Codenames.checkChosen(" lead") == .badCharacter)
        #expect(Codenames.checkChosen("tab\there") == .badCharacter)
        #expect(Codenames.checkChosen("nb\u{00A0}sp") == .badCharacter)        // not a plain space
        #expect(Codenames.checkChosen("rtl\u{202E}x") == .badCharacter)        // bidi override
        #expect(Codenames.checkChosen("a\u{FE0F}b") == .badCharacter)          // variation selector
        #expect(Codenames.checkChosen("a\u{2800}b") == .badCharacter)          // braille blank
        #expect(Codenames.checkChosen("a\u{E0041}b") == .badCharacter)         // a tag character
        #expect(Codenames.checkChosen("a\u{E000}b") == .badCharacter)          // private use
        #expect(Codenames.checkChosen(String(repeating: "x", count: 25), category: .folder) == .tooLongForFolder)
        #expect(Codenames.checkChosen(String(repeating: "x", count: 25), category: .project) == .ok)
    }

    @Test func statuslineLabelFollowsTheScript() {
        #expect(Codenames.statuslineLabel(leaf: ".claude-work") == "work")
        #expect(Codenames.statuslineLabel(leaf: ".CLAUDE-Work ") == "Work")
        #expect(Codenames.statuslineLabel(leaf: ".claude") == "")
        #expect(Codenames.statuslineLabel(leaf: "..hidden") == "hidden")
        #expect(Codenames.statuslineLabel(leaf: "plain") == "plain")
    }

    @Test func matchesRealRules() {
        #expect(Codenames.matchesReal("work", category: .account, real: " Work ", userNames: []))
        #expect(!Codenames.matchesReal("work", category: .account, real: "", userNames: []))
        #expect(Codenames.matchesReal("Demo Person", category: .account, real: "Other", userNames: userNames))
        #expect(Codenames.matchesReal("alpha", category: .folder, real: "/users/demo/code/alpha/", userNames: []))
        #expect(Codenames.matchesReal("code", category: .email, real: "code@example.com", userNames: []) == true)
        #expect(!Codenames.matchesReal("code", category: .project, real: "code@example.com", userNames: []))
    }

    @Test func defaultsAreShownAndNothingElseIs() {
        let b = book()
        #expect(b.isShown(.addon, "sanduhr-meters") && b.isShown(.addon, "sanduhr") && b.isShown(.addon, "inline"))
        #expect(b.isShown(.project, "sanduhr-meters") == false)                // the defaults are AddOn names
        #expect(!b.isShown(.addon, "someone-elses-plugin") && !b.isShown(.account, "Personal"))
        #expect(!book(defaults: false).isShown(.addon, "sanduhr-meters"))
        #expect(Codenames.defaultShown.count == 3)
    }

    @Test func shuffleKeepsChosenAndShownAndRedrawsTheRest() {
        let b = book(fill(6))
        let before = (0..<12).map { b.assign(.folder, "f\($0)") }
        b.setShown(.account, "Personal", true)
        _ = b.assign(.project, "named")
        #expect(b.rename(.project, "named", to: "Quiet Lake") == .ok)
        b.shuffle(salt: fill(9))
        #expect(b.salt == fill(9))
        #expect(b.count == 1)                                                  // only the picked codename is in use
        #expect(b.codename(.folder, "f0") == nil)
        #expect(b.isShown(.account, "Personal") && b.isShown(.addon, "sanduhr"))
        #expect(b.isChosen(.project, "named") && b.codename(.project, "named") == "Quiet Lake")
        let after = (0..<12).map { b.assign(.folder, "f\($0)") }
        #expect(zip(before, after).filter { $0 == $1 }.count < 4)
    }

    @Test func entriesListMappedAndShownNamesByCategory() {
        let b = book(fill(10), defaults: false)
        let code = b.assign(.project, "alpha")
        b.setShown(.account, "Personal", true)
        #expect(b.entries() == [
            CodenameEntry(category: .account, real: "Personal", codename: nil, shown: true, chosen: false),
            CodenameEntry(category: .project, real: "alpha", codename: code, shown: false, chosen: false),
        ])
    }

    @Test func aBookRoundTripsThroughItsFile() throws {
        let url = tempFile(); defer { cleanup(url) }
        let b = book(fill(11))
        let work = b.assign(.account, "Work")
        let folder = b.assign(.folder, "/users/demo/.claude-work")
        _ = b.assign(.project, "named")
        #expect(b.rename(.project, "named", to: "Quiet Lake") == .ok)
        b.setShown(.addon, "sanduhr", false)
        #expect(Codenames.save(b, to: url))
        #expect(!FileManager.default.fileExists(atPath: url.path + ".tmp"))
        let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber
        #expect(mode?.intValue == 0o600)

        let back = try #require(Codenames.load(from: url))
        back.userNames = userNames
        #expect(back.salt == b.salt)
        #expect(back.codename(.account, "Work") == work)
        #expect(back.codename(.folder, "/users/demo/.claude-work") == folder)
        #expect(back.isChosen(.project, "named") && back.codename(.project, "named") == "Quiet Lake")
        #expect(!back.isShown(.addon, "sanduhr"))                              // the file's allowlist wins over the defaults
        #expect(back.isShown(.addon, "sanduhr-meters"))
        #expect([work, folder, "Quiet Lake"].contains(back.assign(.project, "new")) == false)
        #expect(back.entries().count >= 4)
    }

    @Test func savingOverAnExistingFileReplacesItAndKeepsTheMode() throws {
        let url = tempFile(); defer { cleanup(url) }
        #expect(Codenames.save(book(fill(1)), to: url))
        let second = book(fill(2))
        #expect(Codenames.save(second, to: url))
        #expect(Codenames.load(from: url)?.salt == second.salt)
        let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber
        #expect(mode?.intValue == 0o600)
    }

    @Test func aMissingFileLoadsAsNothing() {
        let url = tempFile(); defer { cleanup(url) }
        #expect(Codenames.load(from: url) == nil)
    }

    @Test func aFileTooLargeOrNotJSONLoadsAsNothing() throws {
        let url = tempFile(); defer { cleanup(url) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: url)
        #expect(Codenames.load(from: url) == nil)
        try Data(repeating: 0x20, count: Codenames.maxFileBytes + 1).write(to: url)
        #expect(Codenames.load(from: url) == nil)
        try Data("[]".utf8).write(to: url)
        #expect(Codenames.load(from: url) == nil)
    }

    func parse(_ text: String) -> Any? { try? JSONSerialization.jsonObject(with: Data(text.utf8)) }

    /// Review Focus 1: a hand-edited or broken file is cleaned or replaced, never trusted.
    @Test func aTamperedBookIsCleanedOrReplacedNeverTrusted() {
        #expect(CodenameBook.from(json: parse(#"{"schema_version":1,"salt":"c2hvcnQ=","maps":{}}"#)) == nil)   // salt too short
        #expect(CodenameBook.from(json: parse(#"{"schema_version":2,"salt":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=","maps":{}}"#)) == nil)
        #expect(CodenameBook.from(json: parse(#"{"schema_version":true,"salt":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="}"#)) == nil)
        #expect(CodenameBook.from(json: parse(#"{"schema_version":1}"#)) == nil)                                // no salt
        #expect(CodenameBook.from(json: parse(#"{"schema_version":1,"salt":"!!not base64!!"}"#)) == nil)
        #expect(CodenameBook.from(json: parse("[]")) == nil)
        #expect(CodenameBook.from(json: nil) == nil)
        let saltText = fill(12).base64EncodedString()
        let text = """
            {"schema_version":1,"salt":"\(saltText)",
             "maps":{"account":{"Work":"Work","Home":"Dune Fox","Side":"Dune Fox","Odd":"Mesa Owl 3","Bad":"Desert Eagle","One":"Opal Hare 1"},
                     "nonsense":{"x":"Amber Wren"},"project":"not an object"},
             "shown":{"project":["kept"],"nonsense":["y"],"account":[7,""]}}
            """
        let b = CodenameBook.from(json: parse(text), userNames: userNames)!
        #expect(b.codename(.account, "Work") == nil)                           // a real name as its own codename
        #expect(b.codename(.account, "Home") == "Dune Fox")
        #expect(b.codename(.account, "Side") == nil)                           // a second holder of one codename
        #expect(b.codename(.account, "Odd") == "Mesa Owl 3")
        #expect(b.codename(.account, "Bad") == nil)                            // not a pool name
        #expect(b.codename(.account, "One") == nil)                            // a numeral starts at 2
        #expect(b.isShown(.project, "kept") && !b.isShown(.addon, "sanduhr"))  // a present allowlist replaces the defaults
        #expect(b.count == 2)
    }

    @Test func aClashBetweenTwoHoldersKeepsTheSameWinnerEveryLoad() {
        let text = """
            {"schema_version":1,"salt":"\(fill(12).base64EncodedString())",
             "maps":{"account":{"A":"Dune Fox","B":"Dune Fox","C":"Dune Fox"}}}
            """
        let winners = (0..<6).map { _ in
            ["A", "B", "C"].filter { CodenameBook.from(json: parse(text), userNames: userNames)!.codename(.account, $0) != nil }
        }
        #expect(winners.allSatisfy { $0 == ["A"] })
    }

    @Test func aPickedCodenameInAFileMustStillPassTheRules() {
        let text = """
            {"schema_version":1,"salt":"\(fill(13).base64EncodedString())",
             "maps":{"project":{"beta":"Dune Fox"}},
             "chosen":{"project":{"alpha":"Quiet Lake","gamma":"gamma","delta":"Dune Fox","eps":"a\\u200Bb","zeta":"demouser"},
                       "folder":{"/users/demo/.claude-work":"work"}},
             "shown":{}}
            """
        let b = CodenameBook.from(json: parse(text), userNames: userNames)!
        #expect(b.isChosen(.project, "alpha") && b.codename(.project, "alpha") == "Quiet Lake")
        #expect(b.codename(.project, "gamma") == nil)                          // equals its own real name
        #expect(b.isChosen(.project, "delta") && b.codename(.project, "beta") == nil)   // a picked codename wins a clash with a drawn one
        #expect(b.codename(.project, "eps") == nil)                            // a hidden character
        #expect(b.codename(.project, "zeta") == nil)                           // the Mac user name
        #expect(b.codename(.folder, "/users/demo/.claude-work") == nil)        // the statusline's label for the folder
    }

    @Test func onlyPoolNamesAndTheirNumberedFormsAreCodenames() {
        let cases: [(String, Bool)] = [("Dune Fox", true), ("Zenith Plover 12", true), ("Mesa Owl 2", true), ("Dune Fox 1", false),
                                       ("Dune Fox 02", false), ("Dune Fox 0", false), ("dune fox", false), ("Desert Eagle", false),
                                       ("Dune  Fox", false), ("Dune Fox 2 3", false), ("Dune Fox x", false), ("", false)]
        for (text, expected) in cases { #expect(Codenames.isCodename(text) == expected, "\(text)") }
    }

    @Test func categoryRawValuesAreWindowsIds() {
        #expect(CodenameCategory.allCases.map(\.rawValue)
                == ["account", "email", "folder", "project", "skill", "repo", "runner", "host", "city", "addon"])
        #expect(CodenameCategory(rawValue: "nonsense") == nil)
    }

    @Test func aNewBookHasARandomSalt() {
        let a = CodenameBook.new(), b = CodenameBook.new()
        #expect(a.salt.count == Codenames.saltBytes && a.salt != b.salt)
        #expect(a.isShown(.addon, "sanduhr"))
    }
}
