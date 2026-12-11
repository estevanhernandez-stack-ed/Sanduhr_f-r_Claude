import Darwin
import Foundation

/// `~/Library/Application Support/Sanduhr/streamer.json`, beside `seats.json`: what the statusline
/// reads to show the account codename on stream. `{schema_version: 1, on, accounts: {ref: codename},
/// shown: [ref]}` where a ref is the first 8 lowercase hex digits of the SHA-256 of a seat's
/// `account_ref`. No real name, label or path goes in; a shown account is listed under `shown` and
/// not under `accounts`. Mode `0644` like the other files a script reads (the book is `0600`).
/// `integrations/sanduhr_statusline.py` computes the same ref (a test pins the two together).
enum StreamerFile {
    static let fileName = "streamer.json"
    static let schemaVersion = 1

    /// 8 lowercase hex digits of the SHA-256 of the seat's `account_ref` string.
    static func ref(_ accountRef: String) -> String {
        Digest.sha256Hex(Data(accountRef.utf8), prefix: 8)
    }

    /// The file's bytes. Off lists nothing. Reading a codename may assign one (the book changes), so
    /// this is only called with the mask the owner built.
    static func payload(on: Bool, seats: [SeatSnapshots.Seat], mask: StreamerMask) -> Data {
        var accounts: [String: String] = [:]
        var shown: [String] = []
        if on {
            for seat in seats where !seat.label.isEmpty {
                let key = ref(seat.accountRef)
                let isShown = mask.book.map { book in
                    StreamerMask.bookLock.withLock { book.isShown(.account, Codenames.trimmed(seat.label)) }
                } ?? false
                if isShown {
                    if !shown.contains(key) { shown.append(key) }
                } else if mask.on {
                    let code = mask.name(.account, seat.label)
                    if code != seat.label { accounts[key] = code }
                }
            }
        }
        let root: [String: Any] = ["schema_version": schemaVersion, "on": on, "accounts": accounts,
                                   "shown": shown.sorted()]
        let data = (try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
        return data + Data("\n".utf8)
    }

    /// Written whole through a temp file and a rename, `0644`. False when it can't, and after
    /// Reset Sanduhr… ran (nothing goes back into the emptied folder).
    @discardableResult
    static func write(_ data: Data, to url: URL) -> Bool {
        guard !ResetGate.isOn else { return false }
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        do { try fm.createDirectory(at: dir, withIntermediateDirectories: true) } catch { return false }
        let tmp = dir.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        guard fm.createFile(atPath: tmp.path, contents: data, attributes: [.posixPermissions: 0o644]) else { return false }
        guard Darwin.rename(tmp.path, url.path) == 0 else {
            unlink(tmp.path)
            return false
        }
        return true
    }
}
