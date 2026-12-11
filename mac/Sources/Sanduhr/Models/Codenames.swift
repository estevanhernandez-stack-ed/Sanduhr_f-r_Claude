import CryptoKit
import Foundation

/// The codename book for streamer mode, ported rule for rule from Windows' `Codenames.cs`
/// (`windows-dotnet/src/Sanduhr.Core/Codenames.cs`). Pure: no UI, no settings, no network. The word
/// lists, the deny list and the default allowlist are copied verbatim, and `startIndex` is the same
/// HMAC-SHA256 draw, so a salt gives the same codename on both platforms. A book's salt is per
/// install, so two machines still draw different codenames for the same name.

/// What a codename stands in for. Raw values are Windows' `Codenames.Id`. The Mac shows no emails,
/// so `.email` exists for file parity and nothing uses it.
enum CodenameCategory: String, CaseIterable {
    case account, email, folder, project, skill, repo, runner, host, city, addon
}

/// What `CodenameBook.rename` made of a picked codename. Anything but `.ok` and `.cleared` left the
/// book as it was.
enum CodenameRename: Equatable {
    case ok, cleared, tooLong, badCharacter, taken, realName, tooLongForFolder
}

/// One name in the book, for the allowlist list: its codename (nil for a shown name never masked),
/// whether it is shown, and whether the person picked the codename rather than the pool drawing it.
struct CodenameEntry: Equatable {
    var category: CodenameCategory
    var real: String
    var codename: String?
    var shown: Bool
    var chosen: Bool
}

fileprivate struct CodenameKey: Hashable {
    var category: CodenameCategory
    var real: String
}

/// The salt, the map per category (real name to codename) and the allowlist, saved as
/// `codenames.json`. First seen and kept: `assign` picks once and the map keeps it. One used set
/// across every category, so an account and a repo never share a codename. Keys are exactly what
/// the caller passes (it trims; a folder's key is its lower-cased full path). Not thread-safe: the
/// owner serialises access.
final class CodenameBook {
    fileprivate typealias Key = CodenameKey

    private var maps: [CodenameCategory: [String: String]] = [:]
    /// Lower-cased: "dune fox" and "Dune Fox" never both show.
    private var used: Set<String> = []
    private var shownSet: Set<Key> = []
    /// Names whose codename the person picked: kept through `shuffle`, saved under `chosen`.
    private var chosenSet: Set<Key> = []

    private(set) var salt: Data

    /// The Mac user name and full name a codename must never equal. Injectable so tests use made-up ones.
    var userNames: [String]

    /// A picked codename went back to a drawn one because a real name that matches it arrived (the
    /// row's category). The owner saves the book, and rewrites `streamer.json` when it is a folder.
    var demoted: ((CodenameCategory) -> Void)?

    /// `withDefaults` starts the allowlist with `Codenames.defaultShown`. A loaded book takes the
    /// file's list instead. The salt must be at least `Codenames.minSaltBytes` long (a precondition;
    /// `Codenames.load` checks a file's salt before it gets here).
    init(salt: Data, withDefaults: Bool = true) {
        precondition(salt.count >= Codenames.minSaltBytes, "The salt is too short.")
        self.salt = salt
        self.userNames = Codenames.currentUserNames()
        if withDefaults {
            for d in Codenames.defaultShown { shownSet.insert(Key(category: d.category, real: d.real)) }
        }
    }

    /// A book with a fresh random salt: two Macs give different codenames, so none can be reversed
    /// from a public list.
    static func new() -> CodenameBook {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<Codenames.saltBytes).map { _ in UInt8.random(in: 0...255, using: &generator) }
        return CodenameBook(salt: Data(bytes))
    }

    /// How many codenames are in use, across every category.
    var count: Int { used.count }

    /// The codename a name already has, or nil.
    func codename(_ category: CodenameCategory, _ real: String) -> String? {
        maps[category]?[real]
    }

    /// The name's codename: the one it has, else a new one, picked by `Codenames.startIndex` and
    /// stepped past every codename in use; past the pool's 196, the same pairs with " 2", then " 3".
    @discardableResult
    func assign(_ category: CodenameCategory, _ real: String) -> String {
        if let known = codename(category, real) { return known }
        let pool = Codenames.pool
        let start = Codenames.startIndex(salt: salt, category: category, real: real)
        var round = 1
        while true {
            for k in 0..<pool.count {
                let name = pool[(start + k) % pool.count] + (round == 1 ? "" : " \(round)")
                if used.contains(name.lowercased()) || name.lowercased() == real.lowercased() { continue }
                maps[category, default: [:]][real] = name
                used.insert(name.lowercased())
                demoteMatching(category, real)
                return name
            }
            round += 1
        }
    }

    func isShown(_ category: CodenameCategory, _ real: String) -> Bool {
        shownSet.contains(Key(category: category, real: real))
    }

    func isChosen(_ category: CodenameCategory, _ real: String) -> Bool {
        chosenSet.contains(Key(category: category, real: real))
    }

    func setShown(_ category: CodenameCategory, _ real: String, _ shown: Bool) {
        let key = Key(category: category, real: real)
        if shown {
            shownSet.insert(key)
            demoteMatching(category, real)
        } else {
            shownSet.remove(key)
        }
    }

    /// Rename on a row of Show the real name: `name` becomes the name's codename and stays through
    /// `shuffle`. Blank gives the name back to the pool: a name that had a picked codename draws a
    /// new one at once, so its row stays listed; a name with none is left alone. Refused, and
    /// nothing changes, when it is longer than `Codenames.maxChosenLength` (24 for a folder), carries
    /// a control or formatting character, is already another name's codename in any category, or
    /// equals a real name in the book (ignoring case; a folder's leaf counts, as does the label the
    /// statusline prints for it, and so does the Mac user name).
    func rename(_ category: CodenameCategory, _ real: String, to name: String?) -> CodenameRename {
        let text = Codenames.trimmed(name ?? "")
        let current = codename(category, real)
        if text.isEmpty {
            if let current {
                maps[category]?[real] = nil
                used.remove(current.lowercased())
                chosenSet.remove(Key(category: category, real: real))
                assign(category, real)
            }
            return .cleared
        }
        let verdict = Codenames.checkChosen(text, category: category)
        if verdict != .ok { return verdict }
        if used.contains(text.lowercased()), current?.lowercased() != text.lowercased() { return .taken }
        let matchesAny = realNames().contains {
            Codenames.matchesReal(text, category: $0.category, real: $0.real, userNames: userNames)
        }
        if matchesAny || Codenames.matchesReal(text, category: category, real: real, userNames: userNames) {
            return .realName
        }
        if let current { used.remove(current.lowercased()) }
        maps[category, default: [:]][real] = text
        used.insert(text.lowercased())
        chosenSet.insert(Key(category: category, real: real))
        return .ok
    }

    private func realNames() -> [Key] {
        var keys: [Key] = []
        for (category, map) in maps {
            for real in map.keys { keys.append(Key(category: category, real: real)) }
        }
        return keys + Array(shownSet)
    }

    /// A real name just entered the book (drawn for, or shown): a picked codename that equals it
    /// would now stand for two names, so that row goes back to a drawn codename, the same rule
    /// `load` applies.
    private func demoteMatching(_ category: CodenameCategory, _ real: String) {
        let me = Key(category: category, real: real)
        let clashes = chosenSet
            .filter { key in
                guard key != me, let code = maps[key.category]?[key.real] else { return false }
                return Codenames.matchesReal(code, category: category, real: real, userNames: userNames)
            }
            .sorted(by: Codenames.keyOrder)
        for key in clashes {
            if let code = maps[key.category]?[key.real] { used.remove(code.lowercased()) }
            maps[key.category]?[key.real] = nil
            chosenSet.remove(key)
            assign(key.category, key.real)
            demoted?(key.category)
        }
    }

    /// Shuffle codenames: a new salt and an empty map. The allowlist is kept, and so is every
    /// codename the person picked: they named it on purpose.
    func shuffle(salt newSalt: Data) {
        precondition(newSalt.count >= Codenames.minSaltBytes, "The salt is too short.")
        let kept: [(Key, String)] = chosenSet.compactMap { key in
            maps[key.category]?[key.real].map { (key, $0) }
        }
        salt = newSalt
        maps.removeAll()
        used.removeAll()
        for (key, code) in kept {
            maps[key.category, default: [:]][key.real] = code
            used.insert(code.lowercased())
        }
    }

    /// Every mapped or shown name, by category in enum order, then by real name (ignoring case, then ordinal).
    func entries() -> [CodenameEntry] {
        var keys = shownSet
        for (category, map) in maps {
            for real in map.keys { keys.insert(Key(category: category, real: real)) }
        }
        return keys.sorted(by: Codenames.keyOrder).map {
            CodenameEntry(category: $0.category, real: $0.real, codename: codename($0.category, $0.real),
                          shown: shownSet.contains($0), chosen: chosenSet.contains($0))
        }
    }

    // MARK: JSON

    /// The file's object: `{schema_version, salt (base64), maps, chosen, shown}`, laid out as
    /// Windows' `ToJson`. A picked codename goes under `chosen`, never `maps`.
    func jsonObject() -> [String: Any] {
        var mapsOut: [String: [String: String]] = [:]
        var chosenOut: [String: [String: String]] = [:]
        for (category, map) in maps {
            for (real, code) in map {
                if chosenSet.contains(Key(category: category, real: real)) {
                    chosenOut[category.rawValue, default: [:]][real] = code
                } else {
                    mapsOut[category.rawValue, default: [:]][real] = code
                }
            }
        }
        var shownOut: [String: [String]] = [:]
        for key in shownSet { shownOut[key.category.rawValue, default: []].append(key.real) }
        for id in shownOut.keys { shownOut[id]?.sort(by: Codenames.ordinalLess) }
        return [
            "schema_version": Codenames.schemaVersion,
            "salt": salt.base64EncodedString(),
            "maps": mapsOut,
            "chosen": chosenOut,
            "shown": shownOut,
        ]
    }

    /// A book from a parsed `codenames.json`, or nil when the file can't be trusted at all (another
    /// schema, no salt, a salt under 16 bytes). Entries it can't trust are dropped one by one: an
    /// unknown category, a codename that is not a pool name (or its numbered form), a codename equal
    /// to its real name, and every holder of a codename after the first. A picked codename
    /// (`chosen`) is read first, so it wins a clash with a drawn one, and is dropped when it fails
    /// `Codenames.checkChosen` or equals any real name in the file.
    static func from(json: Any?, userNames: [String]? = nil) -> CodenameBook? {
        guard let root = json as? [String: Any] else { return nil }
        guard let version = root["schema_version"] as? NSNumber, !Codenames.isBoolean(version),
              version.doubleValue == Double(Codenames.schemaVersion) else { return nil }
        guard let saltText = root["salt"] as? String, let salt = Data(base64Encoded: saltText),
              salt.count >= Codenames.minSaltBytes else { return nil }

        let shownRoot = root["shown"] as? [String: Any]
        let book = CodenameBook(salt: salt, withDefaults: shownRoot == nil)
        if let userNames { book.userNames = userNames }
        let chosen = pairs(root["chosen"])
        let drawn = pairs(root["maps"])
        if let shownRoot {
            for (id, value) in shownRoot {
                guard let category = CodenameCategory(rawValue: id), let list = value as? [Any] else { continue }
                for item in list {
                    if let real = item as? String, !real.isEmpty {
                        book.shownSet.insert(Key(category: category, real: real))
                    }
                }
            }
        }
        let reals = (chosen + drawn).map { (category: $0.category, real: $0.real) }
            + book.shownSet.map { (category: $0.category, real: $0.real) }
        for p in chosen {
            let clash = reals.contains {
                Codenames.matchesReal(p.code, category: $0.category, real: $0.real, userNames: book.userNames)
            }
            if Codenames.checkChosen(p.code, category: p.category) != .ok || book.used.contains(p.code.lowercased())
                || clash || book.codename(p.category, p.real) != nil { continue }
            book.maps[p.category, default: [:]][p.real] = p.code
            book.used.insert(p.code.lowercased())
            book.chosenSet.insert(Key(category: p.category, real: p.real))
        }
        for p in drawn {
            if !Codenames.isCodename(p.code) || p.code == p.real || book.used.contains(p.code.lowercased())
                || book.codename(p.category, p.real) != nil { continue }
            book.maps[p.category, default: [:]][p.real] = p.code
            book.used.insert(p.code.lowercased())
        }
        return book
    }

    /// The (category, real name, codename) triples of a `maps` or `chosen` object, in a fixed order
    /// so which holder of a clashing codename wins never depends on dictionary order. Unknown
    /// categories and non-strings are left out.
    private static func pairs(_ node: Any?) -> [(category: CodenameCategory, real: String, code: String)] {
        guard let root = node as? [String: Any] else { return [] }
        var list: [(category: CodenameCategory, real: String, code: String)] = []
        for (id, value) in root {
            guard let category = CodenameCategory(rawValue: id), let map = value as? [String: Any] else { continue }
            for (real, codeNode) in map {
                if !real.isEmpty, let code = codeNode as? String { list.append((category, real, code)) }
            }
        }
        return list.sorted {
            Codenames.keyOrder(Key(category: $0.category, real: $0.real), Key(category: $1.category, real: $1.real))
        }
    }
}

/// The codename pool and the file.
enum Codenames {
    static let saltBytes = 32
    static let minSaltBytes = 16
    static let schemaVersion = 1
    static let fileName = "codenames.json"
    static let maxFileBytes = 4 << 20
    /// The longest codename Rename takes: two pool words with a numeral are under 20, and a line on stream has little room.
    static let maxChosenLength = 32
    /// A Claude Code folder's codename reaches the statusline, which cuts a label at this many characters.
    static let maxFolderChosenLength = 24

    static let firstWords: [String] =
        ["Dune", "Amber", "Mesa", "Dusk", "Ember", "Quartz", "Ochre", "Mirage", "Saffron", "Drift", "Tawny", "Opal", "Cinder", "Zenith"]

    static let secondWords: [String] =
        ["Fox", "Wren", "Heron", "Lark", "Moth", "Ibis", "Gecko", "Hare", "Kestrel", "Owl", "Oryx", "Swift", "Finch", "Plover"]

    /// The 196 pairs, first word major.
    static let pool: [String] = firstWords.flatMap { f in secondWords.map { s in f + " " + s } }

    /// Pairs no codename may form: known product, team and character names. Compared by letters
    /// only, ignoring case ("Fire fox" is "Firefox").
    static let denyPairs: [String] = [
        "Desert Eagle", "Firefox", "Fire Fox", "Red Fox", "Night Owl", "Snow Leopard", "Golden Eagle", "Black Widow", "Silver Surfer",
        "Dark Horse", "Sand Cat", "Amber Alert", "Grey Owl", "Blue Heron", "Night Hawk", "Thunderbird", "Firebird", "Mockingbird",
    ]

    /// Allowlisted by default because they identify no one: Sanduhr's own mod, its MCP server entry
    /// and the mod's marketplace in `sanduhr-meters@inline`.
    static let defaultShown: [(category: CodenameCategory, real: String)] =
        [(.addon, "sanduhr-meters"), (.addon, "sanduhr"), (.addon, "inline")]

    private static let poolSet = Set(pool)

    /// The first pick: HMAC-SHA256 of (category, real name) keyed with the per-install salt, the
    /// first four bytes big-endian, as an index into `pool`.
    static func startIndex(salt: Data, category: CodenameCategory, real: String) -> Int {
        let message = Data((category.rawValue + "\u{1F}" + real).utf8)
        let mac = HMAC<SHA256>.authenticationCode(for: message, using: SymmetricKey(data: salt))
        let head = Array(mac.prefix(4))
        let value = head.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        return Int(value % UInt32(pool.count))
    }

    /// A pool pair, or a pool pair with a numeral from 2.
    static func isCodename(_ text: String) -> Bool {
        if poolSet.contains(text) { return true }
        let parts = text.split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, poolSet.contains(parts[0] + " " + parts[1]) else { return false }
        let n = parts[2]
        guard n.allSatisfy({ $0 >= "0" && $0 <= "9" }), let first = n.first, first != "0" else { return false }
        return n.count > 1 || first != "1"
    }

    /// The shape rules for a codename the person picks, before uniqueness and real names: trimmed,
    /// 1 to `maxChosenLength` UTF-16 units (`maxFolderChosenLength` for a folder), and no control,
    /// formatting (bidi overrides, zero-width, tag), separator-line, private-use, unassigned or
    /// invisible filler characters (variation selectors, Hangul fillers, the braille blank), which
    /// would let a codename hide text or reorder a line on stream. Letters of any script, digits,
    /// spaces and punctuation are fine.
    static func checkChosen(_ text: String, category: CodenameCategory? = nil) -> CodenameRename {
        if text.isEmpty || text != trimmed(text) { return .badCharacter }
        let length = text.utf16.count
        if category == .folder, length > maxFolderChosenLength { return .tooLongForFolder }
        if length > maxChosenLength { return .tooLong }
        for scalar in text.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .privateUse, .unassigned:
                return .badCharacter
            default: break
            }
            if isInvisible(scalar.value) { return .badCharacter }
            if scalar.value < 0x10000, scalar.properties.isWhitespace, scalar != " " { return .badCharacter }
        }
        return .ok
    }

    /// A character that draws nothing but is not a control or format character: the default-ignorable
    /// blanks in the letter, mark and symbol categories, and the braille blank. A fixed list on
    /// purpose: refusing every nonspacing mark would refuse a decomposed accented letter.
    private static func isInvisible(_ v: UInt32) -> Bool {
        switch v {
        case 0x034F, 0x115F, 0x1160, 0x17B4, 0x17B5, 0x180B...0x180D, 0x180F, 0x2800, 0x3164,
             0xFE00...0xFE0F, 0xFFA0, 0xE0100...0xE01EF:
            return true
        default:
            return false
        }
    }

    /// The Mac user name and full name, the two a codename must never show.
    static func currentUserNames() -> [String] {
        [NSUserName(), NSFullUserName()].filter { !trimmed($0).isEmpty }
    }

    /// Whether a picked codename would show a real name: equal to it, ignoring case and surrounding
    /// spaces, or equal to a user name. A folder's key is its full lower-cased path, so its last
    /// segment counts too, with and without a leading dot (`.claude-work` and `claude-work`), and so
    /// does the label the statusline prints for it; an email's part before the @ counts as well.
    static func matchesReal(_ codename: String, category: CodenameCategory, real: String,
                            userNames: [String] = currentUserNames()) -> Bool {
        func same(_ a: String, _ b: String) -> Bool {
            !b.isEmpty && trimmed(a).lowercased() == trimmed(b).lowercased()
        }
        if same(codename, real) || userNames.contains(where: { same(codename, $0) }) { return true }
        if category == .folder {
            var leaf = real
            while let last = leaf.last, last == "/" || last == "\\" { leaf.removeLast() }
            if let cut = leaf.lastIndex(where: { $0 == "/" || $0 == "\\" }) { leaf = String(leaf[leaf.index(after: cut)...]) }
            return same(codename, leaf) || same(codename, String(leaf.drop(while: { $0 == "." })))
                || same(codename, statuslineLabel(leaf: leaf))
        }
        if category == .email, let at = real.firstIndex(of: "@"), at != real.startIndex {
            return same(codename, String(real[..<at]))
        }
        return false
    }

    /// The label the statusline prints for a folder whose leaf is `leaf`: it strips a leading
    /// `.claude-` (ignoring case), prints nothing for `.claude` and otherwise drops the leading
    /// dots. One rule here so a codename can't equal what the statusline would show.
    static func statuslineLabel(leaf: String) -> String {
        if leaf.lowercased().hasPrefix(".claude-") { return trimmed(String(leaf.dropFirst(8))) }
        if leaf.lowercased() == ".claude" { return "" }
        return trimmed(String(leaf.drop(while: { $0 == "." })))
    }

    /// The book in `url`; nil when the file is missing, too large, not JSON or not a book.
    static func load(from url: URL) -> CodenameBook? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber, size.intValue <= maxFileBytes,
              let data = try? Data(contentsOf: url), data.count <= maxFileBytes,
              let json = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return CodenameBook.from(json: json)
    }

    /// Writes the book atomically (a `.tmp` beside it, mode 0600, then a rename). It is never sent
    /// anywhere. False when it can't.
    @discardableResult
    static func save(_ book: CodenameBook, to url: URL) -> Bool {
        let fm = FileManager.default
        let tmp = url.path + ".tmp"
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONSerialization.data(
                withJSONObject: book.jsonObject(), options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try? fm.removeItem(atPath: tmp)
            guard fm.createFile(atPath: tmp, contents: data, attributes: [.posixPermissions: 0o600]) else { return false }
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tmp)
            if rename(tmp, url.path) != 0 {
                try? fm.removeItem(atPath: tmp)
                return false
            }
            return true
        } catch {
            try? fm.removeItem(atPath: tmp)
            return false
        }
    }

    // MARK: helpers

    /// Trims every Unicode white-space scalar from both ends.
    static func trimmed(_ s: String) -> String {
        let v = s.unicodeScalars
        guard let start = v.firstIndex(where: { !$0.properties.isWhitespace }),
              let end = v.lastIndex(where: { !$0.properties.isWhitespace }) else { return "" }
        return String(v[start...end])
    }

    /// Category in enum order, then real name ignoring case, then ordinal.
    fileprivate static func keyOrder(_ a: CodenameKey, _ b: CodenameKey) -> Bool {
        let ia = CodenameCategory.allCases.firstIndex(of: a.category)!
        let ib = CodenameCategory.allCases.firstIndex(of: b.category)!
        if ia != ib { return ia < ib }
        let la = a.real.lowercased(), lb = b.real.lowercased()
        if la != lb { return ordinalLess(la, lb) }
        return ordinalLess(a.real, b.real)
    }

    /// Byte-wise (ordinal) order, so a saved file's order doesn't depend on the locale.
    static func ordinalLess(_ a: String, _ b: String) -> Bool {
        a.utf8.lexicographicallyPrecedes(b.utf8)
    }

    fileprivate static func isBoolean(_ n: NSNumber) -> Bool {
        CFGetTypeID(n) == CFBooleanGetTypeID()
    }
}
