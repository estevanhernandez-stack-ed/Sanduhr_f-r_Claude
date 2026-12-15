import Foundation

// Saved designs: the library of Desk designs Claude applied, each kept with the Desk it replaced (Windows' 5.0
// `DeskDesignLibrary` / `DesignStore`, as a Mac port; the Settings list is item 4, `get_desk`'s list item 5).
//
// Where: one JSON file per design, `~/Library/Application Support/Sanduhr/designs/<id>.json`, owner-only, written
// atomically. Reset's records part removes it with the rest of the folder. The file, exactly Windows' shape:
//
//     {"schema_version":1,"id":"<32 lowercase hex>","name":"...","pinned":false,
//      "applied_at":"yyyy-MM-ddTHH:mm:ssZ","design":{ ...DeskDesignLook, see its Codable form... }}
//
// `design` is the resolved look (hex ink, never an ink word): layout (the arrangement's layout string), font (absent
// is the default family), ink, plate, shadow, weather_nickname, glow, glow_strength, message_color.
//
// API (`SavedDesignStore`, plain class; call from the main actor):
//   list() -> [SavedDesign]                newest first by applied_at; unreadable files are skipped
//   switchTo(_ id) -> SavedDesignResult    records the existing undo snapshot (Put my Desk back still works), saves the
//                                          current Desk first ("Before <name>", unless a saved design already is that
//                                          look), applies the look, and moves the design to the top of the list
//   save(current:name:) -> SavedDesignResult   Save this Desk: the Desk as it is, by hand, under a name (refused when empty
//                                          or when a saved design already is this Desk)
//   rename(_ id, _ name) / setPinned(_ id, _ pinned) / delete(_ id) -> SavedDesignResult (`ok`, `message`: the status line)
// Ten are kept (`DeskDesignLibrary.keep`): the oldest unpinned goes first, a pinned one never, and the design just added
// never (a design saved by hand included). Only agent design Applies and Switch to save designs; a built-in look takes no slot.
//
// Additive (decision D3): the single-snapshot Put my Desk back / Keep it unchanged are untouched, and a failure to save
// here never stops an Apply. Saved designs are never written after Reset Sanduhr… ran (`HandoffFiles`' gate).

/// A design the Desk has kept: the look with a name, an id, when it was applied and whether the user pinned it.
struct SavedDesign: Equatable, Identifiable {
    static let schemaVersion = 1

    var id: String
    var name: String
    var pinned: Bool
    /// Whole seconds: the file spells it `yyyy-MM-ddTHH:mm:ssZ`.
    var appliedAt: Date
    var design: DeskDesignLook

    /// A design id names its file, so it is a short lowercase file-safe key, never a path.
    static func isValidId(_ id: String?) -> Bool {
        guard let id, !id.isEmpty, id.utf8.count <= 40, let first = id.utf8.first else { return false }
        func ok(_ c: UInt8, dash: Bool) -> Bool { (c >= 97 && c <= 122) || (c >= 48 && c <= 57) || (dash && c == 45) }
        return ok(first, dash: false) && id.utf8.allSatisfy { ok($0, dash: true) }
    }

    /// A new id: 32 lowercase hex digits.
    static func newId() -> String { UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() }

    /// The document as stored: sorted keys, one design per file.
    func json() -> Data {
        let root: [String: Any] = [
            "schema_version": Self.schemaVersion, "id": id, "name": name, "pinned": pinned,
            "applied_at": ISO8601.stamp(appliedAt, fractional: false), "design": design.jsonObject(),
        ]
        return (try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .prettyPrinted])) ?? Data()
    }

    /// The row `get_desk` lists: `{id, name, pinned, applied_at}`, never the design.
    var summary: [String: Any] {
        ["id": id, "name": name, "pinned": pinned, "applied_at": ISO8601.stamp(appliedAt, fractional: false)]
    }

    /// A stored design, nil when the document is not one (wrong schema, a bad id or name or stamp, a design that no longer reads).
    static func parse(_ data: Data) -> SavedDesign? {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              (o["schema_version"] as? Int) == schemaVersion,
              let id = o["id"] as? String, isValidId(id),
              let name = o["name"] as? String, !name.isEmpty, name.count <= DeskDesign.nameMax * 4,
              let stamp = o["applied_at"] as? String, let at = ISO8601.parse(stamp),
              let design = (o["design"] as? [String: Any]).flatMap(DeskDesignLook.init(jsonObject:)) else { return nil }
        return SavedDesign(id: id, name: name, pinned: (o["pinned"] as? Bool) ?? false, appliedAt: at, design: design)
    }
}

/// What a library action did: whether it worked, and the status line to show (Windows' `DesignActionResult`).
struct SavedDesignResult: Equatable {
    var ok: Bool
    var message: String
}

/// The rules around the library. Pure.
enum DeskDesignLibrary {
    /// Ten designs are kept.
    static let keep = 10
    static let nameMax = DeskDesign.nameMax

    /// The designs newest first (the id breaks a tie).
    static func newestFirst(_ designs: [SavedDesign]) -> [SavedDesign] {
        designs.sorted { $0.appliedAt != $1.appliedAt ? $0.appliedAt > $1.appliedAt : $0.id < $1.id }
    }

    /// While there are more than `keep`, the oldest unpinned design goes (by `appliedAt`; the id breaks a tie). A pinned
    /// design is never pruned, so a library of pins may hold more than `keep`. `protecting` is never dropped (the design
    /// just added). Kept come back newest first.
    static func prune(_ designs: [SavedDesign], keep: Int = keep, protecting: String? = nil)
        -> (kept: [SavedDesign], removed: [SavedDesign]) {
        var all = newestFirst(designs)
        var removed: [SavedDesign] = []
        while all.count > keep, let i = all.lastIndex(where: { !$0.pinned && $0.id != protecting }) {
            removed.append(all.remove(at: i))
        }
        return (all, removed)
    }

    /// The library with `added` in it (replacing a design of the same id), pruned; `added` itself is never the one dropped.
    static func add(_ existing: [SavedDesign], _ added: SavedDesign, keep: Int = keep)
        -> (kept: [SavedDesign], removed: [SavedDesign]) {
        prune(existing.filter { $0.id != added.id } + [added], keep: keep, protecting: added.id)
    }

    /// A name as stored: control characters dropped, trimmed, cut to 40 characters; nil when nothing is left.
    static func normalizeName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var clean = String(String.UnicodeScalarView(raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.count > nameMax { clean = String(clean.prefix(nameMax)).trimmingCharacters(in: .whitespacesAndNewlines) }
        return clean.isEmpty ? nil : clean
    }

    /// The name for the Desk a change replaces: "Before <the incoming design's name>", or "Before a change".
    static func beforeName(_ incoming: String?) -> String {
        normalizeName("Before " + (normalizeName(incoming) ?? "a change")) ?? "Before a change"
    }

    /// A look as one comparable string, so the same look is never saved twice (the name is not part of it): the
    /// default font spelled out, colors lowercase, and the glow's strength only while the glow is on.
    static func canonical(_ look: DeskDesignLook) -> String {
        var o = look.jsonObject()
        o["font"] = look.font ?? DeskFont.defaultFamily
        o["ink"] = look.inkWords.joined(separator: ",")
        o["message_color"] = look.messageColorWords.joined(separator: ",")
        if !look.glow { o.removeValue(forKey: "glow_strength") }
        // No buttons and no launcher member are the same Desk.
        if look.launcherNow.isEmpty { o.removeValue(forKey: "launcher") }
        let data = (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// The Launcher images to delete once `gone` designs are removed: those they used that no remaining design and not
    /// the Launcher now uses (Windows' `ImagesToDelete`).
    static func imagesToDelete(gone: [SavedDesign], remaining: [SavedDesign], current: LauncherModel) -> Set<String> {
        func used(_ designs: [SavedDesign]) -> Set<String> { designs.reduce(into: Set<String>()) { $0.formUnion($1.design.launcherNow.images) } }
        return used(gone).subtracting(used(remaining)).subtracting(current.images)
    }

    /// The saved design that is this look, if one is (newest first).
    static func findSame(_ designs: [SavedDesign], _ look: DeskDesignLook) -> SavedDesign? {
        let key = canonical(look)
        return newestFirst(designs).first { canonical($0.design) == key }
    }
}

/// The library on disk, and the actions on it. The folder is injected (tests use a temp folder); `defaults` is the Desk
/// suite `switchTo` writes.
final class SavedDesignStore {
    let dir: URL
    private let defaults: DefaultsStore
    private let now: () -> Date
    private let log: (String) -> Void
    /// The launcher's stored images, next to `designs/` (a test's temp folder has its own).
    private let images: LauncherImages

    static let maxFileBytes = 256 * 1024

    /// `~/Library/Application Support/Sanduhr/designs`.
    static var standardDir: URL { HandoffFiles.support.appendingPathComponent("designs", isDirectory: true) }

    init(dir: URL = SavedDesignStore.standardDir, defaults: DefaultsStore = UserDefaults.desk, now: @escaping () -> Date = Date.init,
         log: @escaping (String) -> Void = { NSLog("%@", $0) }, images: LauncherImages? = nil) {
        self.images = images ?? LauncherImages(dir: dir.deletingLastPathComponent().appendingPathComponent("launcher", isDirectory: true))
        self.dir = dir
        self.defaults = defaults
        self.now = now
        self.log = log
    }

    // MARK: - Files

    private func url(_ id: String) -> URL { dir.appendingPathComponent(id + ".json") }

    /// The saved designs, newest first. A file that is not a design is skipped.
    func list() -> [SavedDesign] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        let designs: [SavedDesign] = names.sorted().compactMap { name in
            guard name.hasSuffix(".json") else { return nil }
            let id = String(name.dropLast(5))
            guard SavedDesign.isValidId(id) else { return nil }
            return load(id)
        }
        return DeskDesignLibrary.newestFirst(designs)
    }

    func load(_ id: String) -> SavedDesign? {
        guard SavedDesign.isValidId(id) else { return nil }
        let u = url(id)
        let size = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0
        guard size > 0, size <= Self.maxFileBytes, let data = try? Data(contentsOf: u),
              let d = SavedDesign.parse(data), d.id == id else { return nil }
        return d
    }

    /// Writes `design` as it is (no pruning).
    func save(_ design: SavedDesign) throws {
        try HandoffFiles.writeOwnerOnlyOrThrow(design.json(), to: url(design.id))
    }

    /// Adds `design` (replacing one of the same id) and deletes the designs pruning drops.
    func add(_ design: SavedDesign) throws {
        let result = DeskDesignLibrary.add(list(), design)
        try save(design)
        for gone in result.removed { try? FileManager.default.removeItem(at: url(gone.id)) }
        deleteImages(of: result.removed)
    }

    /// Every launcher image a saved design or the Launcher itself still names.
    func launcherImagesInUse() -> Set<String> {
        list().reduce(into: LauncherStore.read(defaults).images) { $0.formUnion($1.design.launcherNow.images) }
    }

    /// Deletes the launcher images only `gone` designs used (no remaining design and no current button uses them).
    private func deleteImages(of gone: [SavedDesign]) {
        guard !gone.isEmpty else { return }
        let names = DeskDesignLibrary.imagesToDelete(gone: gone, remaining: list(), current: LauncherStore.read(defaults))
        if !names.isEmpty { images.delete(names) }
    }

    // MARK: - The Apply path

    /// Saves the Desk as it is before a change, as "Before <name>", unless a saved design already is that look. The
    /// Desk on an untouched built-in look is never saved (a look takes no slot). False when it could not be saved.
    @discardableResult
    func keepBefore(_ current: DeskDesignLook, incomingName: String?) -> Bool {
        if DeskReadyLooks.all.contains(where: { DeskLookFit.isUntouched(current, look: $0) }) { return true }
        do {
            let existing = list()
            if DeskDesignLibrary.findSame(existing, current) != nil { return true }
            let name = DeskDesignLibrary.beforeName(incomingName)
            // A second earlier, so the design that replaces it lists above it.
            try add(SavedDesign(id: SavedDesign.newId(), name: name, pinned: false, appliedAt: Self.whole(now()).addingTimeInterval(-1),
                                design: current))
            return true
        } catch {
            log("Sanduhr could not save the Desk before a design (\(type(of: error)))")
            return false
        }
    }

    /// Keeps the look just written: the saved design that already is it (now the newest), or a new one named `name`
    /// ("Claude's design" when unnamed). False when it could not be saved.
    @discardableResult
    func keepApplied(_ look: DeskDesignLook, name: String?) -> Bool {
        do {
            if var same = DeskDesignLibrary.findSame(list(), look) {
                same.appliedAt = Self.whole(now())
                try add(same)
                return true
            }
            let title = DeskDesignLibrary.normalizeName(name) ?? "Claude's design"
            try add(SavedDesign(id: SavedDesign.newId(), name: title, pinned: false, appliedAt: Self.whole(now()), design: look))
            return true
        } catch {
            log("Sanduhr could not keep the applied design (\(type(of: error)))")
            return false
        }
    }

    // MARK: - The actions

    /// Switches the Desk to a saved design, as an agent Apply would: the undo snapshot is recorded (Put my Desk back
    /// returns), the Desk it replaces is saved first, the look is written, and the design becomes the newest. A save
    /// that fails is logged and the switch still goes ahead, the snapshot protecting it.
    func switchTo(_ id: String) -> SavedDesignResult {
        guard let target = load(id) else { return Self.gone }
        let current = DeskDesignLook.read(defaults)
        let next = Self.fitted(target.design)
        if DeskDesignLibrary.canonical(current) == DeskDesignLibrary.canonical(next) {
            return SavedDesignResult(ok: true, message: "\(target.name) is your Desk already.")
        }
        keepBefore(current, incomingName: target.name)
        DeskDesignApply.recordBefore(next, over: current, name: target.name, now: now(), in: defaults)
        DeskDesignApply.write(next, over: current, to: defaults)
        var moved = target
        moved.appliedAt = Self.whole(now())
        do { try add(moved) } catch { log("Sanduhr could not move a saved design to the top (\(type(of: error)))") }
        return SavedDesignResult(ok: true, message: "Switched to \(target.name).")
    }

    /// Saves the Desk as it is now under `name` (Save this Desk): normalized like every name, added as a new unpinned design
    /// stamped now and pruned by the library's rules (never the one just added). A Desk a saved design already is is not
    /// saved twice, whatever the name. `current` is for tests; nil reads the Desk.
    func save(current: DeskDesignLook? = nil, name: String?) -> SavedDesignResult {
        guard let clean = DeskDesignLibrary.normalizeName(name) else { return SavedDesignResult(ok: false, message: "A design needs a name.") }
        let look = current ?? DeskDesignLook.read(defaults)
        if let same = DeskDesignLibrary.findSame(list(), look) {
            return SavedDesignResult(ok: false, message: "This Desk is already saved as \(same.name).")
        }
        do { try add(SavedDesign(id: SavedDesign.newId(), name: clean, pinned: false, appliedAt: Self.whole(now()), design: look)) } catch {
            return SavedDesignResult(ok: false, message: "That did not work (\(type(of: error))).")
        }
        return SavedDesignResult(ok: true, message: "Saved \(clean).")
    }

    func rename(_ id: String, _ name: String?) -> SavedDesignResult {
        guard var d = load(id) else { return Self.gone }
        guard let clean = DeskDesignLibrary.normalizeName(name) else { return SavedDesignResult(ok: false, message: "A design needs a name.") }
        d.name = clean
        return write(d, "Renamed to \(clean).")
    }

    func setPinned(_ id: String, _ pinned: Bool) -> SavedDesignResult {
        guard var d = load(id) else { return Self.gone }
        d.pinned = pinned
        return write(d, pinned ? "\(d.name) is pinned. It is never dropped." : "\(d.name) is not pinned.")
    }

    func delete(_ id: String) -> SavedDesignResult {
        guard let d = load(id) else { return Self.gone }
        do { try FileManager.default.removeItem(at: url(id)) } catch {
            return SavedDesignResult(ok: false, message: "That did not work (\(type(of: error))).")
        }
        deleteImages(of: [d])
        return SavedDesignResult(ok: true, message: "Deleted \(d.name).")
    }

    private func write(_ d: SavedDesign, _ message: String) -> SavedDesignResult {
        do { try save(d) } catch { return SavedDesignResult(ok: false, message: "That did not work (\(type(of: error))).") }
        return SavedDesignResult(ok: true, message: message)
    }

    private static let gone = SavedDesignResult(ok: false, message: "That design is gone.")

    /// The look a saved design writes: a saved look is whole, so its font is always written (a Desk on the default
    /// family returns to it) and the colors are the stored hex.
    private static func fitted(_ look: DeskDesignLook) -> DeskDesignLook {
        var l = look
        if l.font == nil { l.font = DeskFont.defaultFamily }
        return l
    }

    private static func whole(_ date: Date) -> Date { Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down)) }
}

// MARK: - The look as JSON

extension DeskDesignLook {
    /// The look's stored form: `layout` (the arrangement's layout string), `font` (absent: the default family), `ink`,
    /// `plate`, `shadow`, `weather_nickname`, `glow`, `glow_strength`, `message_color`.
    func jsonObject() -> [String: Any] {
        var o: [String: Any] = ["layout": arrangement.string, "ink": ink, "plate": plate, "shadow": shadow,
                                "weather_nickname": weatherNickname, "glow": glow, "glow_strength": glowStrength,
                                "message_color": messageColor]
        if let font { o["font"] = font }
        if let launcher { o["launcher"] = launcher.json() }
        return o
    }

    /// A look from its stored form; nil without a layout string. Absent members take the Desk's defaults.
    init?(jsonObject o: [String: Any]) {
        guard let layout = o["layout"] as? String else { return nil }
        self.init(arrangement: DeskArrangement(layout), font: o["font"] as? String, ink: o["ink"] as? String ?? Self.defaultInk,
                  plate: o["plate"] as? Bool ?? DeskPlate.defaultOn, shadow: o["shadow"] as? Bool ?? true,
                  weatherNickname: o["weather_nickname"] as? String ?? "", glow: o["glow"] as? Bool ?? false,
                  glowStrength: o["glow_strength"] as? Double ?? DeskGlow.defaultStrength,
                  messageColor: o["message_color"] as? String ?? Self.defaultMessageColor,
                  launcher: (o["launcher"] as? [String: Any]).map { LauncherModel.parse($0) })
    }
}

extension DeskDesignLook: Codable {
    private enum Key: String, CodingKey {
        case layout, font, ink, plate, shadow, glow, launcher
        case weatherNickname = "weather_nickname", glowStrength = "glow_strength", messageColor = "message_color"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        self.init(arrangement: DeskArrangement(try c.decode(String.self, forKey: .layout)),
                  font: try c.decodeIfPresent(String.self, forKey: .font),
                  ink: try c.decodeIfPresent(String.self, forKey: .ink) ?? Self.defaultInk,
                  plate: try c.decodeIfPresent(Bool.self, forKey: .plate) ?? DeskPlate.defaultOn,
                  shadow: try c.decodeIfPresent(Bool.self, forKey: .shadow) ?? true,
                  weatherNickname: try c.decodeIfPresent(String.self, forKey: .weatherNickname) ?? "",
                  glow: try c.decodeIfPresent(Bool.self, forKey: .glow) ?? false,
                  glowStrength: try c.decodeIfPresent(Double.self, forKey: .glowStrength) ?? DeskGlow.defaultStrength,
                  messageColor: try c.decodeIfPresent(String.self, forKey: .messageColor) ?? Self.defaultMessageColor,
                  launcher: Self.decodeLauncher(c))
    }

    /// The launcher as the Codable form keeps it (the model's JSON text), nil when absent. The saved file itself is
    /// written by `jsonObject`, with the launcher as an object.
    private static func decodeLauncher(_ c: KeyedDecodingContainer<Key>) -> LauncherModel? {
        guard let text = try? c.decodeIfPresent(String.self, forKey: .launcher), let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return LauncherModel.parse(object)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(arrangement.string, forKey: .layout)
        try c.encodeIfPresent(font, forKey: .font)
        try c.encode(ink, forKey: .ink)
        try c.encode(plate, forKey: .plate)
        try c.encode(shadow, forKey: .shadow)
        try c.encode(weatherNickname, forKey: .weatherNickname)
        try c.encode(glow, forKey: .glow)
        try c.encode(glowStrength, forKey: .glowStrength)
        try c.encode(messageColor, forKey: .messageColor)
        if let launcher, let text = LauncherStore.text(launcher) { try c.encode(text, forKey: .launcher) }
    }
}
