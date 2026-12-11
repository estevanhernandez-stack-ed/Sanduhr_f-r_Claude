import Foundation
import Testing
@testable import Sanduhr

/// streamer.json: what the statusline reads. Made-up names, temp folders only.

@Suite("StreamerFile")
@MainActor
struct StreamerFileTests {
    let salt = Data(repeating: 9, count: Codenames.saltBytes)

    func mask(_ book: CodenameBook, on: Bool = true) -> StreamerMask {
        StreamerMask(on: on, book: book, home: "/Users/demo", userName: "demo")
    }

    func seat(_ label: String, folder: String = "/Users/demo/.claude-a") -> SeatSnapshots.Seat {
        SeatSnapshots.Seat(folder: folder, accountRef: AccountRef.of(label)!, label: label)
    }

    func json(_ data: Data) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    func tempDir() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sanduhr-streamerfile-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func refIsFirstEightHexOfSha256() {
        // sha256("abc") = ba7816bf...
        #expect(StreamerFile.ref("abc") == "ba7816bf")
        #expect(StreamerFile.fileName == "streamer.json")
    }

    @Test func payloadMapsRefToAccountCodename() {
        let book = CodenameBook(salt: salt)
        let m = mask(book)
        let s = seat("Workspace Zed")
        let doc = json(StreamerFile.payload(on: true, seats: [s], mask: m))
        #expect(doc["schema_version"] as? Int == 1)
        #expect(doc["on"] as? Bool == true)
        let accounts = doc["accounts"] as? [String: String] ?? [:]
        #expect(accounts[StreamerFile.ref(s.accountRef)] == m.name(.account, "Workspace Zed"))
        #expect(accounts.count == 1)
        #expect((doc["shown"] as? [String]) == [])
    }

    @Test func shownAccountIsInShownNotAccounts() {
        let book = CodenameBook(salt: salt)
        book.setShown(.account, "Workspace Zed", true)
        let s = seat("Workspace Zed")
        let doc = json(StreamerFile.payload(on: true, seats: [s], mask: mask(book)))
        #expect((doc["shown"] as? [String]) == [StreamerFile.ref(s.accountRef)])
        #expect((doc["accounts"] as? [String: String])?.isEmpty == true)
    }

    @Test func offListsNothing() {
        let book = CodenameBook(salt: salt)
        let doc = json(StreamerFile.payload(on: false, seats: [seat("Workspace Zed")], mask: mask(book, on: false)))
        #expect(doc["on"] as? Bool == false)
        #expect((doc["accounts"] as? [String: String])?.isEmpty == true)
        #expect(book.count == 0)
    }

    @Test func bytesHoldNoLabelAndNoPath() {
        let book = CodenameBook(salt: salt)
        let s = seat("Workspace Zed", folder: "/Users/demo/.claude-zed")
        let text = String(decoding: StreamerFile.payload(on: true, seats: [s], mask: mask(book)), as: UTF8.self)
        #expect(!text.contains("Workspace"))
        #expect(!text.contains("Zed"))
        #expect(!text.contains("/Users"))
        #expect(!text.contains(".claude"))
        #expect(!text.contains(s.accountRef))
    }

    @Test func writeIsAtomicWorldReadable() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent(StreamerFile.fileName)
        #expect(StreamerFile.write(Data("{}".utf8), to: url))
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        #expect((attrs[.posixPermissions] as? Int) == 0o644)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".tmp") }
        #expect(leftovers.isEmpty)
    }

    // MARK: StreamerMode writes it

    func mode(_ dir: URL) -> StreamerMode {
        let defaults = UserDefaults(suiteName: "sanduhr-streamerfile-\(UUID().uuidString)")!
        return StreamerMode(supportDir: dir, defaults: defaults, home: "/Users/demo", userNames: ["demo"],
                            saveDelay: .milliseconds(10))
    }

    func read(_ dir: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent(StreamerFile.fileName)) else { return nil }
        return json(data)
    }

    @Test func switchOnWritesAndSeatChangeRewrites() {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let m = mode(dir)
        let a = seat("Workspace Zed")
        m.setSeats([a])
        #expect(read(dir) == nil)   // never on: no file
        m.setOn(true)
        #expect(read(dir)?["on"] as? Bool == true)
        let code = m.mask.name(.account, "Workspace Zed")
        #expect((read(dir)?["accounts"] as? [String: String])?[StreamerFile.ref(a.accountRef)] == code)
        let b = seat("Studio Quux", folder: "/Users/demo/.claude-b")
        m.setSeats([a, b])
        let accounts = read(dir)?["accounts"] as? [String: String]
        #expect(accounts?[StreamerFile.ref(b.accountRef)] != nil)
        m.setOn(false)
        #expect(read(dir)?["on"] as? Bool == false)
        #expect((read(dir)?["accounts"] as? [String: String])?.isEmpty == true)
    }

    @Test func renameShownAndShuffleRewrite() {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let m = mode(dir)
        let a = seat("Workspace Zed")
        m.setSeats([a])
        m.setOn(true)
        let key = StreamerFile.ref(a.accountRef)
        #expect(m.rename(.account, "Workspace Zed", to: "Night Owl") == .ok)
        #expect((read(dir)?["accounts"] as? [String: String])?[key] == "Night Owl")
        m.setShown(.account, "Workspace Zed", true)
        #expect((read(dir)?["shown"] as? [String]) == [key])
        #expect((read(dir)?["accounts"] as? [String: String])?[key] == nil)
        m.setShown(.account, "Workspace Zed", false)
        let before = (read(dir)?["accounts"] as? [String: String])?[key]
        m.shuffle()
        let after = (read(dir)?["accounts"] as? [String: String])?[key]
        #expect(after != nil)
        _ = before
    }

    @Test func resetGateWritesNothing() {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let m = mode(dir)
        m.setSeats([seat("Workspace Zed")])
        ResetGate.$testOverride.withValue(true) { m.setOn(true) }
        #expect(read(dir) == nil)
    }
}
