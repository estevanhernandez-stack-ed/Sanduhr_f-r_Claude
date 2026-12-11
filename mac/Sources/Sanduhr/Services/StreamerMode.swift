import Combine
import Foundation

/// Streamer mode's state: the switch (UserDefaults key `streamerMode`, off by default), the codename
/// book in `codenames.json` and the mask the app reads. Ported from Windows' `StreamerService`.
///
/// - The book is created and saved the first time the switch turns on. A book that can't be read
///   (damaged, too large, another schema, a short salt) is moved to `codenames.json.bad` and a fresh
///   one started, so masking never fails open.
/// - A name that gets its codename (or a picked one demoted) is saved by a debounced write; a
///   rename, a shown change and a shuffle save at once. `flush()` saves now (quit, tests).
/// - After Reset Sanduhr… (`ResetGate`) nothing is written.
/// - It publishes: `isOn` for the switch, and `objectWillChange` for a shuffle, a rename or a shown
///   change, so a view that observes it builds again with the new mask. The mask is replaced before
///   `isOn` changes, so a subscriber that reads `mask` in its sink sees the new one.
///
/// `supportDir` and the defaults are injected so tests never touch the real Application Support
/// folder or settings.
@MainActor
final class StreamerMode: ObservableObject {
    static let shared = StreamerMode()

    static let defaultsKey = "streamerMode"

    @Published private(set) var isOn: Bool
    /// Bumped by every change a view must redraw for besides the switch.
    @Published private(set) var revision = 0

    /// What every surface reads. Off, or on with the book in hand.
    private(set) var mask: StreamerMask = .off
    /// The codename book: nil until streamer mode has been on once (this launch, or an earlier one).
    private(set) var book: CodenameBook?

    let supportDir: URL
    private let defaults: UserDefaults
    private let home: String
    private let userNames: [String]
    private let saveDelay: Duration
    private var dirty = false
    /// The linked seats as `seats.json` lists them, nil until the first sync tells us.
    private var seats: [SeatSnapshots.Seat]?
    private var writingStreamerFile = false
    private var saveTask: Task<Void, Never>?

    init(supportDir: URL = HandoffFiles.support, defaults: UserDefaults = .standard, home: String = NSHomeDirectory(),
         userNames: [String] = Codenames.currentUserNames(), saveDelay: Duration = .milliseconds(500)) {
        self.supportDir = supportDir
        self.defaults = defaults
        self.home = home
        self.userNames = userNames
        self.saveDelay = saveDelay
        self.isOn = defaults.bool(forKey: Self.defaultsKey)
        if isOn {
            ensureBook()
            mask = makeMask(on: true)
        }
    }

    /// `~/Library/Application Support/Sanduhr/codenames.json`.
    var bookFile: URL { supportDir.appendingPathComponent(Codenames.fileName) }
    /// `streamer.json`, beside `seats.json`: what the statusline reads. Holds no real name.
    var streamerFile: URL { supportDir.appendingPathComponent(StreamerFile.fileName) }

    /// The seat list changed (`SeatMeters` just rewrote `seats.json`): `streamer.json` follows.
    func setSeats(_ seats: [SeatSnapshots.Seat]) {
        guard seats != self.seats else { return }
        self.seats = seats
        writeStreamerFile()
    }

    /// Rewrites `streamer.json`: only once streamer mode has been on (while on, or when the file is
    /// there to be turned off), and not before the first seat sync. Nothing after Reset.
    private func writeStreamerFile() {
        guard !writingStreamerFile, !ResetGate.isOn, let seats else { return }
        guard isOn || FileManager.default.fileExists(atPath: streamerFile.path) else { return }
        writingStreamerFile = true
        defer { writingStreamerFile = false }
        StreamerFile.write(StreamerFile.payload(on: isOn, seats: seats, mask: mask), to: streamerFile)
    }

    func setOn(_ on: Bool) {
        guard on != isOn else { return }
        defaults.set(on, forKey: Self.defaultsKey)
        if on {
            ensureBook()
            // The first time on creates the file, even before a name has been drawn.
            if !FileManager.default.fileExists(atPath: bookFile.path) { dirty = true }
            flush()
        }
        mask = makeMask(on: on)
        isOn = on
        writeStreamerFile()
    }

    /// Shuffle codenames: a new salt and an empty map. The allowlist and the picked names are kept.
    func shuffle() {
        guard let book = ensureBook() else { return }
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<Codenames.saltBytes).map { _ in UInt8.random(in: 0...255, using: &generator) }
        StreamerMask.bookLock.withLock { book.shuffle(salt: Data(bytes)) }
        changed()
    }

    /// Rename… on a row of Show the real name. Saved at once when it took; the verdict says why not.
    func rename(_ category: CodenameCategory, _ real: String, to name: String?) -> CodenameRename {
        guard let book = ensureBook() else { return .realName }
        let verdict = StreamerMask.bookLock.withLock { book.rename(category, real, to: name) }
        if verdict == .ok || verdict == .cleared { changed() }
        return verdict
    }

    /// Show the real name on stream: ticked, the name shows as it is while streamer mode is on.
    func setShown(_ category: CodenameCategory, _ real: String, _ shown: Bool) {
        guard let book = ensureBook() else { return }
        StreamerMask.bookLock.withLock { book.setShown(category, real, shown) }
        changed()
    }

    /// Every mapped or shown name, for the allowlist list. While on, the list shows codenames only: a
    /// shown name that never needed one gets one now.
    func entries() -> [CodenameEntry] {
        guard let book = ensureBook() else { return [] }
        return StreamerMask.bookLock.withLock {
            if isOn {
                for e in book.entries() where e.codename == nil {
                    book.assign(e.category, e.real)
                    dirty = true
                }
                scheduleSave()
            }
            return book.entries()
        }
    }

    /// Saves the book now when it changed. Nothing after Reset.
    func flush() {
        saveTask?.cancel()
        saveTask = nil
        guard dirty, let book, !ResetGate.isOn else { return }
        let saved = StreamerMask.bookLock.withLock { Codenames.save(book, to: bookFile) }
        if saved { dirty = false }
    }

    // MARK: internals

    /// A name got its codename, or a picked one went back to a drawn one: save soon.
    private func noteAssigned(_ category: CodenameCategory) {
        dirty = true
        scheduleSave()
        if category == .account { writeStreamerFile() }
    }

    private func scheduleSave() {
        guard saveTask == nil else { return }
        saveTask = Task { [weak self, saveDelay] in
            try? await Task.sleep(for: saveDelay)
            guard !Task.isCancelled else { return }
            self?.saveTask = nil
            self?.flush()
        }
    }

    /// A shuffle, rename or shown change: saved at once, and every masked view builds again.
    private func changed() {
        dirty = true
        flush()
        writeStreamerFile()
        revision += 1
    }

    private func makeMask(on: Bool) -> StreamerMask {
        StreamerMask(on: on, book: book, home: home, userName: userNames.first ?? "") { [weak self] category in
            self?.assignedFromAnywhere(category)
        }
    }

    /// The mask's callback: it may arrive from a background caller, and the owner is main-actor.
    private nonisolated func assignedFromAnywhere(_ category: CodenameCategory) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { noteAssigned(category) }
        } else {
            Task { @MainActor [weak self] in self?.noteAssigned(category) }
        }
    }

    /// The book from disk, a fresh one when there is none, and a fresh one with the damaged file moved
    /// aside to `codenames.json.bad` when it can't be read.
    @discardableResult
    private func ensureBook() -> CodenameBook? {
        if let book { return book }
        let fm = FileManager.default
        var loaded: CodenameBook?
        if fm.fileExists(atPath: bookFile.path) {
            loaded = Codenames.load(from: bookFile)
            if loaded == nil { moveAside() }
        }
        let book = loaded ?? CodenameBook.new()
        book.userNames = userNames
        book.demoted = { [weak self] category in self?.assignedFromAnywhere(category) }
        self.book = book
        if loaded == nil { dirty = true }
        return book
    }

    private func moveAside() {
        let fm = FileManager.default
        let bad = bookFile.appendingPathExtension("bad")
        try? fm.removeItem(at: bad)
        do {
            try fm.moveItem(at: bookFile, to: bad)
        } catch {
            try? fm.removeItem(at: bookFile)
        }
    }
}
