import Foundation

/// The Desk Launcher's core (spec §4 and §5): the model, the target rules and the shared button format.
/// Pure and Foundation-only. The same JSON object as Windows' `desk_launcher`; the Mac adds `mac_target`,
/// `sprite`, `behavior`, `runs_away` and `catch` (spec §5).

enum LauncherKind: String { case app, link }
enum LauncherOrientation: String { case row, column }
enum LauncherBehavior: String { case still, alive, active }

struct LauncherButton: Equatable {
    var kind: LauncherKind
    /// Windows' app id (an AUMID or path form) or the https URL of a link.
    var target: String?
    /// The Mac's app: a bundle identifier. Never on a link.
    var macTarget: String?
    var image: String?
    var label: String?
    var glow: String?
    var sprite: String?
    var behavior: LauncherBehavior = .still
    var runsAway: Bool = false
    var catchLevel: Int = 3

    static let maxLabel = 24
    static let defaultCatch = 3

    /// A stored image file name: lowercase hex of the content hash and `.png`, never a path.
    static func isImageName(_ name: String?) -> Bool {
        guard let name, name.hasSuffix(".png") else { return false }
        let stem = name.dropLast(4)
        guard (16...64).contains(stem.utf8.count) else { return false }
        return stem.utf8.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }
    }

    /// Control characters dropped, trimmed, cut to `maxLabel` without splitting a character; nil when nothing is left.
    static func normalizeLabel(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var kept = String.UnicodeScalarView()
        for s in raw.unicodeScalars where s.properties.generalCategory != .control { kept.append(s) }
        let clean = String(kept).trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return nil }
        let cut = String(clean.prefix(maxLabel)).trimmingCharacters(in: .whitespacesAndNewlines)
        return cut.isEmpty ? nil : cut
    }

    /// `#rrggbb` lowercase from a 3 or 6 digit hex color (with or without `#`); nil for anything else.
    static func normalizeGlow(_ raw: String?) -> String? {
        guard var s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) || ($0 >= 0x41 && $0 <= 0x46) }) else { return nil }
        let lower = s.lowercased()
        if lower.count == 3 { return "#" + lower.map { "\($0)\($0)" }.joined() }
        return lower.count == 6 ? "#" + lower : nil
    }

    /// What a screen reader and the Settings list call the button: its label, else the app's name, else the
    /// site of a link, else the id.
    func displayName(appName: String?) -> String {
        if let label, !label.isEmpty { return label }
        if let name = appName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty { return name }
        if kind == .link { return LauncherTarget.linkHost(target) }
        return macTarget ?? target ?? ""
    }

    /// The button as the shared format stores it: default members are left out.
    func json() -> [String: Any] {
        var o: [String: Any] = ["kind": kind.rawValue]
        if let target { o["target"] = target }
        if let macTarget { o["mac_target"] = macTarget }
        if let image { o["image"] = image }
        if let label { o["label"] = label }
        if let glow { o["glow"] = glow }
        if let sprite { o["sprite"] = sprite }
        if behavior != .still { o["behavior"] = behavior.rawValue }
        if runsAway {
            o["runs_away"] = true
            if catchLevel != Self.defaultCatch { o["catch"] = catchLevel }
        }
        return o
    }
}

enum LauncherTarget {
    static let maxBundleID = 255
    static let maxAppTarget = 260

    /// Bundle id shape (spec §5): ASCII letters, digits, `-` and `.`, two or more segments, none empty, at most 255
    /// characters. Nil is ok; otherwise the reason. Membership (Launch Services, the three roots) is the second gate.
    static func validateBundleID(_ id: String?) -> String? {
        guard let id, !id.isEmpty else { return "Choose an app." }
        if id.utf8.count > maxBundleID { return "That app ID is too long." }
        let ok = id.utf8.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x61 && $0 <= 0x7A) || $0 == 0x2D || $0 == 0x2E }
        if !ok { return "An app ID has letters, digits, - and . only." }
        let segments = id.split(separator: ".", omittingEmptySubsequences: false)
        if segments.count < 2 { return "An app ID has at least two parts, like com.example.app." }
        if segments.contains(where: { $0.isEmpty }) { return "An app ID has no empty part." }
        return nil
    }

    /// The Windows `target` of an app button: a non-empty string without control characters, at most 260.
    /// Windows owns the AUMID shape, so the Mac does not re-check it.
    static func validateWindowsTarget(_ target: String?) -> String? {
        guard let target, !target.isEmpty else { return "Choose an app." }
        if target.utf16.count > maxAppTarget { return "That app ID is too long." }
        if target.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) { return "An app ID has no control characters." }
        return nil
    }

    /// The existing `DeskDesign` link rule (Windows' `LauncherTarget.Validate` for a link): nil is ok.
    static func validateLink(_ link: String?) -> String? { DeskDesign.linkProblem(link) }

    /// The site of a link for a button with no label (`www.` dropped); empty when the link is refused.
    static func linkHost(_ link: String?) -> String {
        guard validateLink(link) == nil, let link, let host = URL(string: link)?.host, !host.isEmpty else { return "" }
        return host.lowercased().hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// The shared-format rules of spec §5 that both renderers keep.
enum LauncherFormat {
    static let members: Set<String> = ["kind", "target", "mac_target", "image", "label", "glow", "sprite", "behavior", "runs_away", "catch"]
    static let maxSprite = 64
    /// The members a button may have, as the shape reasons say them.
    static let buttonMembers = "kind, target, mac_target, image, label, glow, sprite, behavior, runs_away and catch"

    /// Check one stored button. Returns the button when there are no reasons, else nil and every reason, with
    /// field paths like Windows (`<field>.kind`, `<field>.target`, ...).
    static func check(button o: [String: Any], field: String, images: Set<String>? = nil) -> (LauncherButton?, [DeskReason]) {
        var r: [DeskReason] = []
        for bad in o.keys.filter({ !members.contains($0) }).sorted().prefix(3) {
            r.append(DeskReason(field, "unknown member '\(String(bad.prefix(20)))'; a button has kind, target, mac_target, image, label, glow, sprite, behavior, runs_away and catch"))
        }
        var kind: LauncherKind?
        if let w = string(o["kind"]), let k = LauncherKind(rawValue: w) { kind = k } else { r.append(DeskReason(field + ".kind", "must be app or link")) }

        let target = optionalString(o["target"], field + ".target", &r)
        let macTarget = optionalString(o["mac_target"], field + ".mac_target", &r)
        if kind == .link {
            if o["target"] != nil, !(o["target"] is NSNull), let why = LauncherTarget.validateLink(target) { r.append(DeskReason(field + ".target", why)) }
            else if target == nil, o["target"] == nil || o["target"] is NSNull { r.append(DeskReason(field + ".target", "a link needs a target")) }
            if macTarget != nil { r.append(DeskReason(field + ".mac_target", "a link has no mac_target")) }
        } else if kind == .app {
            if target == nil && macTarget == nil, o["target"] == nil || o["target"] is NSNull, o["mac_target"] == nil || o["mac_target"] is NSNull {
                r.append(DeskReason(field + ".target", "an app needs a target, a mac_target or both"))
            }
            if target != nil, let why = LauncherTarget.validateWindowsTarget(target) { r.append(DeskReason(field + ".target", why)) }
            if macTarget != nil, let why = LauncherTarget.validateBundleID(macTarget) { r.append(DeskReason(field + ".mac_target", why)) }
        }

        var image: String?
        if let raw = o["image"], !(raw is NSNull) {
            if let n = string(raw), LauncherButton.isImageName(n), images?.contains(n) ?? true { image = n }
            else { r.append(DeskReason(field + ".image", "must be the stored image name from get_desk, or null; Claude cannot supply a new image")) }
        }
        var label: String?
        if let raw = o["label"], !(raw is NSNull) {
            if let s = string(raw) {
                if s.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) { r.append(DeskReason(field + ".label", "must be one line, with no control characters")) }
                else if s.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count > LauncherButton.maxLabel { r.append(DeskReason(field + ".label", "must be at most \(LauncherButton.maxLabel) characters")) }
                else { label = LauncherButton.normalizeLabel(s) }
            } else { r.append(DeskReason(field + ".label", "must be a string")) }
        }
        var glow: String?
        if let raw = o["glow"], !(raw is NSNull) {
            if let g = LauncherButton.normalizeGlow(string(raw)) { glow = g } else { r.append(DeskReason(field + ".glow", "must be a #rrggbb color, or null")) }
        }

        var sprite: String?
        if let raw = o["sprite"], !(raw is NSNull) {
            if let s = string(raw), spriteIDOK(s) { sprite = s } else { r.append(DeskReason(field + ".sprite", "must be an installed sprite pack id, or null")) }
        }
        var behavior = LauncherBehavior.still
        if let raw = o["behavior"], !(raw is NSNull) {
            if let s = string(raw), let b = LauncherBehavior(rawValue: s) { behavior = b } else { r.append(DeskReason(field + ".behavior", "must be still, alive or active")) }
        }
        var runsAway = false
        if let raw = o["runs_away"], !(raw is NSNull) {
            if let b = bool(raw) { runsAway = b } else { r.append(DeskReason(field + ".runs_away", "must be true or false")) }
        }
        var catchLevel = LauncherButton.defaultCatch
        if let raw = o["catch"], !(raw is NSNull) {
            if let n = int(raw), (1...5).contains(n) { catchLevel = n } else { r.append(DeskReason(field + ".catch", "must be a whole number from 1 to 5")) }
            if !runsAway { r.append(DeskReason(field + ".catch", "needs runs_away")) }
        }
        if sprite == nil {
            if behavior != .still { r.append(DeskReason(field + ".behavior", "needs a sprite")) }
            if runsAway { r.append(DeskReason(field + ".runs_away", "needs a sprite")) }
        }
        guard r.isEmpty, let kind else { return (nil, r) }
        return (LauncherButton(kind: kind, target: target, macTarget: macTarget, image: image, label: label, glow: glow,
                               sprite: sprite, behavior: behavior, runsAway: runsAway, catchLevel: catchLevel), r)
    }

    private static func spriteIDOK(_ s: String) -> Bool {
        !s.isEmpty && s.utf8.count <= maxSprite
            && s.utf8.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x61 && $0 <= 0x7A) || $0 == 0x2D || $0 == 0x5F || $0 == 0x2E }
    }

    private static func isBoolean(_ v: Any) -> Bool { (v as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false }
    private static func string(_ v: Any?) -> String? { v as? String }
    private static func bool(_ v: Any?) -> Bool? { v.flatMap { isBoolean($0) ? ($0 as? NSNumber)?.boolValue : nil } }
    private static func int(_ v: Any?) -> Int? {
        guard let v, !isBoolean(v), let n = v as? NSNumber else { return nil }
        let d = n.doubleValue
        return d == d.rounded() && abs(d) < 1e9 ? n.intValue : nil
    }
    /// A string member that may be absent or null; a non-string records a reason.
    private static func optionalString(_ v: Any?, _ field: String, _ r: inout [DeskReason]) -> String? {
        guard let v, !(v is NSNull) else { return nil }
        if let s = v as? String { return s }
        r.append(DeskReason(field, "must be a string"))
        return nil
    }
}

struct LauncherModel: Equatable {
    var orientation: LauncherOrientation
    var buttons: [LauncherButton]

    static let key = "deskLauncher"
    static let widget = "launcher"
    static let maxButtons = 8
    static let empty = LauncherModel(orientation: .row, buttons: [])

    var isEmpty: Bool { buttons.isEmpty }
    var canAdd: Bool { buttons.count < Self.maxButtons }

    /// The model for a stored value. Anything that is not an object reads as empty; a bad entry is dropped and
    /// the rest kept, up to eight. A label that is too long, or an unusable glow or image, is repaired, not a drop.
    static func parse(_ json: Any?) -> LauncherModel {
        guard let o = json as? [String: Any] else { return .empty }
        let orientation = (o["orientation"] as? String) == "column" ? LauncherOrientation.column : .row
        var buttons: [LauncherButton] = []
        for item in (o["buttons"] as? [Any]) ?? [] {
            if buttons.count >= maxButtons { break }
            guard var b = item as? [String: Any] else { continue }
            if let l = b["label"] as? String { b["label"] = LauncherButton.normalizeLabel(l) ?? NSNull() }
            if let g = b["glow"] as? String { b["glow"] = LauncherButton.normalizeGlow(g) ?? NSNull() }
            if let i = b["image"] as? String, !LauncherButton.isImageName(i) { b["image"] = NSNull() }
            if let button = LauncherFormat.check(button: b, field: "button").0 { buttons.append(button) }
        }
        return LauncherModel(orientation: orientation, buttons: buttons)
    }

    func json() -> [String: Any] {
        ["orientation": orientation.rawValue, "buttons": buttons.map { $0.json() }]
    }

    private static func passes(_ b: LauncherButton) -> Bool { LauncherFormat.check(button: b.json(), field: "button").0 != nil }

    /// Added at the end; unchanged when full or the button does not pass.
    func add(_ button: LauncherButton) -> LauncherModel {
        guard canAdd, Self.passes(button) else { return self }
        var m = self
        m.buttons.append(button)
        return m
    }

    func remove(at index: Int) -> LauncherModel {
        guard buttons.indices.contains(index) else { return self }
        var m = self
        m.buttons.remove(at: index)
        return m
    }

    func replace(at index: Int, with button: LauncherButton) -> LauncherModel {
        guard buttons.indices.contains(index), Self.passes(button) else { return self }
        var m = self
        m.buttons[index] = button
        return m
    }

    /// Moved so it ends at `to` (clamped); unchanged when it cannot move.
    func move(from: Int, to: Int) -> LauncherModel {
        guard buttons.indices.contains(from) else { return self }
        let dest = min(max(to, 0), buttons.count - 1)
        guard dest != from else { return self }
        var m = self
        let b = m.buttons.remove(at: from)
        m.buttons.insert(b, at: dest)
        return m
    }

    /// The stored image files this model uses.
    var images: Set<String> { Set(buttons.compactMap(\.image)) }
}
