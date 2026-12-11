import Foundation

/// The one formatter every name-showing surface calls while streamer mode may be on, ported from
/// Windows' `StreamerMask.cs` with the Mac's POSIX path rules. Off (`StreamerMask.off`, or built
/// with `on: false` or no book), every method returns its input as the page showed it before and
/// nothing is assigned. On, a name that is not allowlisted becomes its codename, assigned the first
/// time a surface asks and kept in the `CodenameBook`; `assigned` tells the owner to save.
///
/// A value the views read: `StreamerMode.shared.mask`. It holds the book by reference, so a shuffle
/// or an allowlist change shows without building a new mask. Calls take one process-wide lock around
/// the book, which is not thread-safe.
///
/// One directory, one codename (the spec's builder call): a surface that shows a project's leaf name
/// masks it as `.project` keyed by the trimmed name (`name`) or, for a name that came from a
/// directory, the lower-cased leaf (`folderName`, which `folder` and `paths` use for the leaf inside
/// a path). A Mac is case-insensitive about directories, so any surface that has a directory's leaf
/// should use `folderName`, never `name(.project, _)`. A `p-<10 hex>` code the vault stores for a
/// hidden project is not a name and stays as it is.
struct StreamerMask {
    /// One lock for every book: masks are rebuilt and copied, the book is shared.
    static let bookLock = NSLock()

    /// Streamer mode off: nothing is masked and nothing is written.
    static let off = StreamerMask(on: false, book: nil, home: "", userName: "")

    /// True only with a book: a mask that cannot assign never claims to be masking.
    let on: Bool
    let book: CodenameBook?
    let home: String
    let userName: String
    /// A name just got its codename (the book changed and needs saving), with the row's category.
    let assigned: ((CodenameCategory) -> Void)?

    private let userNamePattern: NSRegularExpression?
    private let pathPattern: NSRegularExpression?

    init(on: Bool, book: CodenameBook?, home: String, userName: String,
         assigned: ((CodenameCategory) -> Void)? = nil) {
        self.on = on && book != nil
        self.book = book
        self.home = Self.trimSlashes(home)
        self.userName = userName
        self.assigned = assigned
        guard self.on else {
            userNamePattern = nil
            pathPattern = nil
            return
        }
        let homeLeaf = self.home.split(separator: "/").last.map(String.init)
        let names = [userName, homeLeaf ?? ""].map(Codenames.trimmed).filter { $0.count >= 2 }
        var seen = Set<String>()
        let unique = names.filter { seen.insert($0.lowercased()).inserted }
        userNamePattern = unique.isEmpty ? nil : try? NSRegularExpression(
            pattern: #"(?<![\p{L}\p{N}_-])(?:"# + unique.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
                + #")(?![\p{L}\p{N}_-])"#,
            options: [.caseInsensitive])
        // A root the mask rewrites: ~, a home folder, /Users/<anyone> and /Volumes/<volume>. A path
        // segment, and a space that joins two words of one directory name only when a separator
        // follows ("My Clients/x"), so "/Users/a/x.json to /Users/b/y" ends the first path at x.json.
        let seg = #"[^\s/"'<>|*?`]+"#
        let word = seg + "(?: " + seg + "(?=/))*"
        let customHome = (self.home.count > 1 && !self.home.lowercased().hasPrefix("/users/")) ? self.home : nil
        let roots = ["~(?=/)", "/Users/" + word, "/Volumes/" + word]
            + (customHome.map { [NSRegularExpression.escapedPattern(for: $0) + #"(?![\p{L}\p{N}_-])"#] } ?? [])
        let tail = "(?:/+(?:" + word + ")?)*"
        // One pass, quoted form first: a quoted path may hold spaces anywhere, and a masked result is
        // never scanned again.
        pathPattern = try? NSRegularExpression(
            pattern: #"(?<q>['"`])(?<qp>(?:~/|/Users/|/Volumes/)[^\r\n'"`]*?)\k<q>"#
                + #"|(?<![\p{L}\p{N}_.\-~])(?:"# + roots.joined(separator: "|") + ")" + tail,
            options: [.caseInsensitive])
    }

    // MARK: names

    /// The name, or its codename while on and not allowlisted. Blank stays blank.
    func name(_ category: CodenameCategory, _ real: String?) -> String {
        guard on, let real, !Codenames.trimmed(real).isEmpty else { return real ?? "" }
        return code(category, Codenames.trimmed(real)) ?? real
    }

    /// A value with no masked form (a project's full working path): nothing while on, as it is off.
    func omit(_ real: String?) -> String? { on ? nil : real }

    /// Whether `name` hides this name now (on, not blank, not allowlisted, not a hidden-name code).
    /// Assigns nothing.
    func hides(_ category: CodenameCategory, _ real: String?) -> Bool {
        guard on, let real, !Codenames.trimmed(real).isEmpty else { return false }
        let key = Codenames.trimmed(real)
        if Self.isNotAName(category, key) { return false }
        return Self.withBook { !book!.isShown(category, key) }
    }

    /// A folder's key: its full path, `~` expanded, standardized, without a trailing separator,
    /// lower-cased. Empty when there is nothing to key on.
    static func folderKey(_ path: String) -> String {
        let text = Codenames.trimmed(path)
        guard !text.isEmpty else { return "" }
        let expanded = NSString(string: text).expandingTildeInPath
        return trimSlashes(NSString(string: expanded).standardizingPath).lowercased()
    }

    /// A folder as a card shows it. Off or shown (its full path ticked Show the real name), the
    /// `~` path; else the codename of its leaf, the one `folderName` gives, so a directory reads one
    /// codename everywhere.
    func folder(_ path: String) -> String {
        let shown = tildePath(path)
        guard on else { return shown }
        let key = key(for: path)
        guard !key.isEmpty else { return name(.folder, path) }
        if Self.withBook({ book!.isShown(.folder, key) }) { return shown }
        let leaf = (key as NSString).lastPathComponent
        return leaf.isEmpty || leaf == "/" ? name(.folder, key) : folderName(leaf)
    }

    /// A folder named by its leaf (a project's name from a directory): the leaf off or allowlisted,
    /// else the codename of its lower-cased leaf, the same one `folder` gives.
    func folderName(_ leaf: String) -> String {
        guard on, !Codenames.trimmed(leaf).isEmpty else { return leaf }
        return name(.project, Codenames.trimmed(leaf).lowercased())
    }

    /// Whether `folder` hides this path now. Assigns nothing.
    func hidesFolder(_ path: String) -> Bool {
        let key = key(for: path)
        return !key.isEmpty && hides(.folder, key)
    }

    /// The name the weather piece draws: the "Show it as" nickname when set (the person typed it),
    /// else the city's codename while on, else the place as it is.
    func weatherName(place: String?, nickname: String?) -> String {
        if let nickname, !Codenames.trimmed(nickname).isEmpty { return nickname }
        return name(.city, place)
    }

    /// A meeting's title: generic while on (the time stays with the caller).
    func meeting(_ title: String) -> String { on ? "Meeting" : title }

    /// The Desk's watcher cards: a CI runner's card names its runner by codename and keeps the job.
    /// Claude's own cards are its words, which no codename can map; only a path in them is masked.
    func watchers(_ cards: [Watcher]) -> [Watcher] {
        guard on else { return cards }
        return cards.map { w in
            var w = w
            if w.source == .runner, let runner = w.runner, !Codenames.trimmed(runner).isEmpty {
                w.title = WatcherText.clip("\(name(.runner, runner)) · \(w.job ?? w.short)", WatcherLimits.title)
                return w
            }
            w.title = paths(w.title)
            w.short = paths(w.short)
            w.note = w.note.map(paths)
            return w
        }
    }

    // MARK: paths

    /// Text that may hold a path (an error message, a status line). While on, every POSIX path under
    /// a user folder or a volume is masked:
    /// - `~`, the home folder and `/Users/<anyone>` become `~`, the folders between it and the
    ///   leaf hidden: `~/leaf` for one segment below it, `~/…/leaf` for more;
    /// - `/Volumes/<volume>/…` becomes `/Volumes/…/leaf`, and a bare volume `/Volumes/…`;
    /// - the leaf is a directory's codename (`folderName`), so it reads like everywhere else; a
    ///   leaf with a known file extension (`seats.json`) is a file, and stays;
    /// - the Mac user name and the home folder's name, standing alone, become `$USER`.
    /// Quoted paths (with spaces), a path followed by punctuation and doubled slashes are
    /// recognised. Nothing else in the text changes.
    func paths(_ text: String?) -> String {
        guard on, let text, !text.isEmpty else { return text ?? "" }
        var out = text
        if let pathPattern { out = replacePaths(pathPattern, in: out) }
        if let userNamePattern {
            out = userNamePattern.stringByReplacingMatches(
                in: out, range: NSRange(out.startIndex..., in: out), withTemplate: "$USER")
        }
        return out
    }

    // MARK: internals

    /// A pool name for the key, or nil when the name is allowlisted or not a name. Assigns under the
    /// lock and announces outside it.
    private func code(_ category: CodenameCategory, _ key: String) -> String? {
        if Self.isNotAName(category, key) { return nil }
        let result: (code: String?, fresh: Bool) = Self.withBook {
            guard let book, !book.isShown(category, key) else { return (nil, false) }
            if let known = book.codename(category, key) { return (known, false) }
            return (book.assign(category, key), true)
        }
        if result.fresh { assigned?(category) }
        return result.code
    }

    /// A vault `p-<sha10>` code stands for a project the person asked to hide: it is already a code.
    private static func isNotAName(_ category: CodenameCategory, _ key: String) -> Bool {
        (category == .project || category == .folder) && VaultHiddenName.isHidden(key)
    }

    private static func withBook<T>(_ body: () -> T) -> T {
        bookLock.lock()
        defer { bookLock.unlock() }
        return body()
    }

    private static func trimSlashes(_ path: String) -> String {
        var p = path
        while p.count > 1, p.hasSuffix("/") { p.removeLast() }
        return p
    }

    /// The key for a path, with `~` read against this mask's home.
    private func key(for path: String) -> String {
        let text = Codenames.trimmed(path)
        if text == "~" || text.hasPrefix("~/"), !home.isEmpty {
            return Self.folderKey(home + String(text.dropFirst()))
        }
        return Self.folderKey(text)
    }

    /// `~/code/alpha` for a path under this Mac's home; any other path as written.
    private func tildePath(_ path: String) -> String {
        let text = Self.trimSlashes(Codenames.trimmed(path))
        guard home.count > 1 else { return text }
        if text == home { return "~" }
        if text.hasPrefix(home + "/") { return "~" + String(text.dropFirst(home.count)) }
        return text
    }

    private static let trailingPunctuation: Set<Character> = [".", ",", ";", ":", "!", "?", ")", "]", "}", "'", "\"", "`"]

    private static func splitTrailing(_ s: String) -> (core: String, trail: String) {
        var core = s
        var trail = ""
        while let last = core.last, trailingPunctuation.contains(last) {
            trail = String(last) + trail
            core.removeLast()
        }
        return (core, trail)
    }

    private func replacePaths(_ regex: NSRegularExpression, in text: String) -> String {
        let ns = text as NSString
        var out = ""
        var last = 0
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let qRange = m.range(withName: "q")
            if qRange.location != NSNotFound {
                let quote = ns.substring(with: qRange)
                out += quote + maskPath(ns.substring(with: m.range(withName: "qp"))) + quote
            } else {
                let (core, trail) = Self.splitTrailing(ns.substring(with: m.range))
                out += maskPath(core) + trail
            }
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }

    /// One path, already cut from its sentence.
    private func maskPath(_ path: String) -> String {
        let segments = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        let lower = path.lowercased()
        if lower.hasPrefix("/volumes/") || lower == "/volumes" {
            guard segments.count >= 3 else { return "/Volumes/…" }
            return "/Volumes/…/" + leaf(segments[segments.count - 1])
        }
        let below: [String]
        if path.hasPrefix("~") {
            below = segments
        } else if lower.hasPrefix("/users/") {
            below = Array(segments.dropFirst(2))
        } else if home.count > 1, lower.hasPrefix(home.lowercased()) {
            below = path.dropFirst(home.count).split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        } else {
            return path
        }
        // "~" itself comes through as one segment, the root.
        let rest = path.hasPrefix("~") ? Array(below.dropFirst()) : below
        switch rest.count {
        case 0: return "~"
        case 1: return "~/" + leaf(rest[0])
        default: return "~/…/" + leaf(rest[rest.count - 1])
        }
    }

    private static let fileExtensions: Set<String> = [
        "json", "jsonl", "txt", "log", "plist", "md", "yaml", "yml", "toml", "csv", "db", "sqlite", "tmp",
        "bad", "lock", "sh", "py", "swift", "png", "jpg", "pdf", "zip", "dmg", "app",
    ]

    /// The last segment as shown: a file (a known extension) stays, a directory is its codename.
    private func leaf(_ segment: String) -> String {
        if let dot = segment.lastIndex(of: "."), dot != segment.startIndex,
           Self.fileExtensions.contains(segment[segment.index(after: dot)...].lowercased()) {
            return segment
        }
        return folderName(segment)
    }
}
