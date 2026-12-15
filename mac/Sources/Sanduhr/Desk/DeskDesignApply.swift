import Foundation
import Observation

/// The Desk settings a design can change (spec 8), read from and written to the `.desk` defaults suite: the layout
/// (anchors, sizes, tilt, style, display), the font, the ink, the plate and the shadow. The Mac subset of Windows'
/// `DeskDesignSettings`: no Launcher, no theme. The weather nickname rides along (saved in `desk_weather`). Margins, sizes of the clock and
/// whether the Desk is on are not part of a design and are never touched.
struct DeskDesignLook: Equatable {
    var arrangement: DeskArrangement
    /// The saved `font` value: nil is the default family, "" the system font, anything else a family name.
    var font: String?
    /// The saved `inkColor`: one to four colors without the `#`, comma separated.
    var ink: String
    var plate: Bool
    var shadow: Bool
    /// The weather piece's nickname ("" is the place's own name), kept in the `desk_weather` member of the suite.
    var weatherNickname = ""
    /// The neon glow (2.49) and its strength, 0.2 to 1.0. The strength is kept while the glow is off.
    var glow = false
    var glowStrength = DeskGlow.defaultStrength
    /// The saved `messageColor` (Desk suite): one to four colors without the `#`, comma separated. A design that
    /// carries `ink` sets it to that ink, as its preview paints the message; absent in the suite reads as the default.
    var messageColor = defaultMessageColor
    /// The Launcher (the `deskLauncher` suite key). `read` always has one; nil is a look from a saved design written
    /// before designs carried it, and leaves the user's alone.
    var launcher: LauncherModel? = nil

    /// The launcher to compare and draw: none is no buttons.
    var launcherNow: LauncherModel { launcher ?? .empty }

    static let defaultInk = "ffffff"
    static let defaultMessageColor = "9ad7ff"

    /// The look the Desk has in `defaults` (the values it draws from when nothing is previewed).
    static func read(_ defaults: DefaultsStore) -> DeskDesignLook {
        DeskDesignLook(arrangement: DeskArrangement(defaults.object(forKey: DeskArrangeMode.layoutKey) as? String ?? DeskLayout.standard),
                 font: defaults.object(forKey: DeskFont.key) as? String,
                 ink: defaults.object(forKey: DeskLook.inkKey) as? String ?? defaultInk,
                 plate: defaults.object(forKey: DeskPlate.key) as? Bool ?? DeskPlate.defaultOn,
                 shadow: defaults.object(forKey: DeskLook.shadowKey) as? Bool ?? true,
                 weatherNickname: DeskWeatherSettings.decode(defaults.object(forKey: DeskWeatherSettings.key) as? [String: Any]).nickname,
                 glow: defaults.object(forKey: DeskLook.glowKey) as? Bool ?? false,
                 glowStrength: defaults.object(forKey: DeskLook.glowStrengthKey) as? Double ?? DeskGlow.defaultStrength,
                 messageColor: defaults.object(forKey: DeskLook.messageColorKey) as? String ?? defaultMessageColor,
                 launcher: LauncherStore.read(defaults))
    }

    /// The family the Desk draws in for this look (EsteFont Pro for a font never chosen or no longer installed).
    func family(available: (String) -> Bool = DeskFont.isAvailable) -> String {
        DeskFont.resolve(saved: font, available: available)
    }

    /// The ink as stops with `#`, for the review's lines and the state file's shape: unreadable is white.
    var inkWords: [String] { Self.words(ink, fallback: Self.defaultInk) }

    /// The message color as stops with `#`, the way the Ink line shows a gradient: unreadable is the default.
    var messageColorWords: [String] { Self.words(messageColor, fallback: Self.defaultMessageColor) }

    private static func words(_ spec: String, fallback: String) -> [String] {
        let stops = spec.split(separator: ",").compactMap { DeskDesign.hex(String($0)) }.prefix(4)
        return (stops.isEmpty ? [fallback] : Array(stops)).map { "#" + $0 }
    }
}

/// Turns a design into the Desk's settings, and says what it changes. Pure: the preview and Apply both go through
/// `merged`, so what is previewed is what is applied (Windows' `DeskDesignApply` and `DeskDesign.Merge/Diff`).
enum DeskDesignApply {
    /// The look a design asks for, over `current`. A field the design leaves nil keeps its current value.
    static func merged(_ current: DeskDesignLook, _ design: DeskDesign, screens: [DeskScreenInfo] = [],
                       inkContext: DeskInkContext = .none) -> DeskDesignLook {
        var next = current
        if let layout = design.layout { next.arrangement = mergeLayout(current.arrangement, layout, screens: screens) }
        if let font = design.font { next.font = fontSetting(font) }
        if let word = DeskInkWord.word(of: design.ink) {
            // An ink word becomes a color here, once: the preview and Apply both come through, so they agree. The
            // wallpaper is read under the pieces the merged layout shows.
            let lum = word == "auto" ? DeskInkWord.wallpaperLuminance(arrangement: next.arrangement, reading: inkContext.reading, screens: screens) : nil
            let hex = DeskInkWord.resolve(word: word, luminance: lum, themeTextHex: inkContext.themeTextHex)
            next.ink = hex.joined(separator: ",")
            next.messageColor = DeskInkWord.messageColor(word: word, resolved: hex, themeTextHex: inkContext.themeTextHex)
        } else if let ink = design.ink, !ink.isEmpty {
            next.ink = ink.compactMap { DeskDesign.hex($0) }.prefix(4).joined(separator: ",")
            // The preview paints the message in the design's ink, so Apply saves it as the message color too.
            if !next.ink.isEmpty { next.messageColor = next.ink }
        }
        if let plate = design.plate { next.plate = plate }
        if let shadow = design.shadow {
            next.shadow = shadow
            if shadow { next.glow = false }
        }
        mergeGlow(design.glow, into: &next)
        if let nick = design.weatherNickname { next.weatherNickname = Weather.normalizeNickname(nick) }
        // Windows' `design.Launcher ?? launcher`: a design that carries one replaces the whole Launcher.
        if let launcher = design.launcher { next.launcher = launcher }
        return next
    }

    /// The glow over `look`: on turns the shadow off (they are one or the other), a number sets the strength, `true`
    /// keeps the strength already set, off keeps it too so the user's value returns.
    private static func mergeGlow(_ glow: DeskGlow?, into look: inout DeskDesignLook) {
        switch glow {
        case nil: return
        case .off?: look.glow = false
        case .on?: look.glow = true; look.shadow = false
        case .strength(let s)?: look.glow = true; look.shadow = false; look.glowStrength = s
        }
    }

    /// The layout merged piece by piece (Windows' `MergeLayout`): a hidden piece goes; an anchor places the piece
    /// (a moved piece keeps its size and display); a piece shown with no anchor takes its standard one; the display
    /// (through `setDisplay`: it joins that display's stack at its anchor), size, tilt (the stack's slant) and style follow.
    static func mergeLayout(_ current: DeskArrangement, _ pieces: [DeskPieceLayout], screens: [DeskScreenInfo] = []) -> DeskArrangement {
        var arr = current
        for p in pieces {
            guard DeskArrangement.known.contains(p.piece) else { continue }
            if p.hidden == true { arr.hide(p.piece); continue }
            if let a = p.anchor { arr.place(p.piece, at: a) } else if p.hidden == false, arr.placement(p.piece) == nil { arr.show(p.piece) }
            if let m = p.monitor, arr.placement(p.piece) != nil { arr.setDisplay(p.piece, display(m, screens: screens)) }
            if let s = p.size { arr.setScale(p.piece, s) }
            if let t = p.tilt { arr.setTilt(p.piece, t) }
            if let st = p.style { arr.setStyle(p.piece, st) }
            if let src = p.source { arr.setSource(p.piece, src) }
        }
        return arr
    }

    /// The display a design's monitor word writes: the main display's own id is `.main`, and an id takes the
    /// connected display's spelling (ids compare without regard to case).
    static func display(_ word: DeskDisplay, screens: [DeskScreenInfo]) -> DeskDisplay {
        guard case .id(let id) = word else { return word }
        if let m = DeskScreens.main(screens), m.id?.caseInsensitiveCompare(id) == .orderedSame { return .main }
        if let s = screens.first(where: { $0.id?.caseInsensitiveCompare(id) == .orderedSame }), let sid = s.id { return .id(sid) }
        return word
    }

    /// How the what-changed lines name a display: "the main display", "all displays", a connected display's name
    /// ("1920×1080, right of main") or "a display that is not connected".
    static func displayName(_ display: DeskDisplay, screens: [DeskScreenInfo]) -> String {
        switch display {
        case .main: return "the main display"
        case .all: return "all displays"
        case .id(let id):
            if let m = DeskScreens.main(screens), m.id?.caseInsensitiveCompare(id) == .orderedSame { return "the main display" }
            let named = DeskScreens.named(screens)
            return named.first { $0.id?.caseInsensitiveCompare(id) == .orderedSame }?.name ?? "a display that is not connected"
        }
    }

    /// Whether two displays are the same place (the main display's own id is main; ids ignore case).
    private static func sameDisplay(_ a: DeskDisplay, _ b: DeskDisplay, screens: [DeskScreenInfo]) -> Bool {
        DeskDesign.stackDisplay(a, screens) == DeskDesign.stackDisplay(b, screens)
    }

    /// The `font` value for a design's font: "" stays the system font, anything else the family name.
    static func fontSetting(_ font: DeskFontChoice) -> String { font.family }

    /// Writes what differs between `current` and `next` into `defaults`: only the settings a design changed, so
    /// nothing else in the suite is touched.
    static func write(_ next: DeskDesignLook, over current: DeskDesignLook, to defaults: DefaultsStore) {
        if next.arrangement.string != current.arrangement.string {
            defaults.set(next.arrangement.string, forKey: DeskArrangeMode.layoutKey)
        }
        if next.font != current.font, let font = next.font { defaults.set(font, forKey: DeskFont.key) }
        if next.ink != current.ink { defaults.set(next.ink, forKey: DeskLook.inkKey) }
        if next.plate != current.plate { defaults.set(next.plate, forKey: DeskPlate.key) }
        if next.shadow != current.shadow { defaults.set(next.shadow, forKey: DeskLook.shadowKey) }
        if next.glow != current.glow { defaults.set(next.glow, forKey: DeskLook.glowKey) }
        if next.glowStrength != current.glowStrength { defaults.set(next.glowStrength, forKey: DeskLook.glowStrengthKey) }
        if next.messageColor != current.messageColor { defaults.set(next.messageColor, forKey: DeskLook.messageColorKey) }
        if next.weatherNickname != current.weatherNickname { writeNickname(next.weatherNickname, to: defaults) }
        if next.launcherNow != current.launcherNow {
            defaults.set(LauncherStore.text(next.launcherNow), forKey: LauncherModel.key)
            LauncherStore.shared.reload()
        }
    }

    /// Sets the nickname inside `desk_weather`, keeping the place and unit; an emptied suite value is removed.
    private static func writeNickname(_ nickname: String, to defaults: DefaultsStore) {
        var settings = DeskWeatherSettings.decode(defaults.object(forKey: DeskWeatherSettings.key) as? [String: Any])
        settings.nickname = nickname
        let encoded = settings.encode()
        defaults.set(encoded.isEmpty ? nil : encoded, forKey: DeskWeatherSettings.key)
    }

    // MARK: - Put my Desk back

    /// The Desk suite key holding the values the last applied design replaced (JSON text).
    static let beforeKey = "deskDesignBefore"

    /// The suite keys a design writes, in the order `write` checks them.
    static func changedKeys(_ next: DeskDesignLook, over current: DeskDesignLook) -> [String] {
        var keys: [String] = []
        if next.arrangement.string != current.arrangement.string { keys.append(DeskArrangeMode.layoutKey) }
        if next.font != current.font, next.font != nil { keys.append(DeskFont.key) }
        if next.ink != current.ink { keys.append(DeskLook.inkKey) }
        if next.plate != current.plate { keys.append(DeskPlate.key) }
        if next.shadow != current.shadow { keys.append(DeskLook.shadowKey) }
        if next.glow != current.glow { keys.append(DeskLook.glowKey) }
        if next.glowStrength != current.glowStrength { keys.append(DeskLook.glowStrengthKey) }
        if next.messageColor != current.messageColor { keys.append(DeskLook.messageColorKey) }
        if next.weatherNickname != current.weatherNickname { keys.append(DeskWeatherSettings.key) }
        if next.launcherNow != current.launcherNow { keys.append(LauncherModel.key) }
        return keys
    }

    /// The snapshot's `from` value when a ready-made look (2.49) took it; an agent design's snapshot has no `from`.
    static let fromLookWord = "look"

    /// Saves the stored values of the keys a design is about to change (an absent key is recorded as absent), with the
    /// design's name and the time. Replaces an earlier snapshot; a design that changes nothing leaves it alone.
    /// `fromLook` marks a snapshot a ready-made look took (`from: "look"`), so its caption names the look.
    static func recordBefore(_ next: DeskDesignLook, over current: DeskDesignLook, name: String?, now: Date, in store: DefaultsStore,
                             fromLook: Bool = false) {
        let keys = changedKeys(next, over: current)
        guard !keys.isEmpty else { return }
        var values: [String: Any] = [:]
        for k in keys { values[k] = store.object(forKey: k) ?? NSNull() }
        var root: [String: Any] = ["name": name ?? "", "at": ISO8601.stamp(now), "keys": values]
        if fromLook { root["from"] = fromLookWord }
        writeBefore(root, to: store)
    }

    /// Adds to the snapshot in `store` every key `next` changes over `current` that it does not hold yet, with the
    /// value stored now (absent recorded as absent); keys it holds keep their value, and its name, time and `from`
    /// stay. Used while the Desk is an untouched look, whose stored values are still the user's for any key no look
    /// wrote. With no readable snapshot nothing is written and the answer is false.
    @discardableResult
    static func extendBefore(_ next: DeskDesignLook, over current: DeskDesignLook, in store: DefaultsStore) -> Bool {
        guard var root = beforeRoot(store), var values = root["keys"] as? [String: Any] else { return false }
        let missing = changedKeys(next, over: current).filter { values[$0] == nil }
        guard !missing.isEmpty else { return true }
        for k in missing { values[k] = store.object(forKey: k) ?? NSNull() }
        root["keys"] = values
        writeBefore(root, to: store)
        return true
    }

    /// The snapshot's JSON object, nil with none or one that cannot be read.
    private static func beforeRoot(_ store: DefaultsStore) -> [String: Any]? {
        guard let text = store.object(forKey: beforeKey) as? String,
              let obj = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
              obj["keys"] is [String: Any] else { return nil }
        return obj
    }

    private static func writeBefore(_ root: [String: Any], to store: DefaultsStore) {
        guard let data = try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]) else { return }
        store.set(String(decoding: data, as: UTF8.self), forKey: beforeKey)
    }

    /// What `Put my Desk back` would restore.
    struct Undo {
        let name: String?
        let at: Date?
        /// A ready-made look took the snapshot (`from: "look"`): its name is the first look applied since.
        var fromLook = false
        fileprivate let values: [String: Any]

        /// The snapshot in `store`, nil with none (or one that cannot be read).
        static func read(_ store: DefaultsStore) -> Undo? {
            guard let obj = DeskDesignApply.beforeRoot(store), let keys = obj["keys"] as? [String: Any] else { return nil }
            let name = (obj["name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return Undo(name: name, at: (obj["at"] as? String).flatMap(ISO8601.parse),
                        fromLook: obj["from"] as? String == DeskDesignApply.fromLookWord, values: keys)
        }

        /// The keys the snapshot holds (a test seam: what Put my Desk back would write).
        var keys: Set<String> { Set(values.keys) }

        /// Writes the saved values back (removing keys that were absent) and clears the snapshot; nothing else.
        func putBack(in store: DefaultsStore) {
            let known = [DeskArrangeMode.layoutKey, DeskFont.key, DeskLook.inkKey, DeskPlate.key, DeskLook.shadowKey,
                         DeskLook.glowKey, DeskLook.glowStrengthKey, DeskLook.messageColorKey, DeskWeatherSettings.key,
                         LauncherModel.key]
            for (k, v) in values where known.contains(k) { store.set(v is NSNull ? nil : v, forKey: k) }
            if values[LauncherModel.key] != nil { LauncherStore.shared.reload() }
            store.set(nil, forKey: DeskDesignApply.beforeKey)
        }

        /// The caption under the button.
        func caption(now: Date = Date()) -> String {
            if fromLook { return "Put back your Desk from before \(name ?? "the look")." }
            let f = RelativeDateTimeFormatter()
            f.unitsStyle = .full
            let when = at.map { f.localizedString(for: $0, relativeTo: now) } ?? "earlier"
            return "Undo \"\(name ?? "a design")\" from Claude, applied \(when)."
        }
    }

    /// Keep it: drops the snapshot and changes nothing else.
    static func keepIt(in store: DefaultsStore) { store.set(nil, forKey: beforeKey) }

    // MARK: - What changes

    /// The "what changed" lines for the banner: one plain sentence per difference, pieces first (in the Desk's
    /// order), then the font, ink, plate and shadow. Windows' `Diff`, with this Mac's own names.
    static func changes(from a: DeskDesignLook, to b: DeskDesignLook, available: (String) -> Bool = DeskFont.isAvailable,
                        screens: [DeskScreenInfo] = [], inkWord: String? = nil, launcherResolver: AppResolving? = nil) -> [String] {
        var lines: [String] = []
        for key in DeskArrangement.known {
            let name = DeskLayout.widgets.first { $0.key == key }?.name ?? key
            let was = a.arrangement.placement(key)
            guard let now = b.arrangement.placement(key) else {
                if was != nil { lines.append("\(name): hidden") }
                continue
            }
            let tilt = b.arrangement.tilt(of: key) ?? 0
            let style = b.arrangement.style(of: key)
            if let was {
                if was.anchor != now.anchor {
                    lines.append("\(name): moved from \(was.anchor.name.lowercased()) to \(now.anchor.name.lowercased())")
                }
                if abs(was.scale - now.scale) > 1e-9 { lines.append("\(name): size \(percent(was.scale)) to \(percent(now.scale))") }
                if !sameDisplay(was.monitor, now.monitor, screens: screens) {
                    lines.append(now.monitor == .all ? "\(name): now on all displays"
                                 : "\(name): moved to \(displayName(now.monitor, screens: screens))")
                }
                let wasTilt = a.arrangement.tilt(of: key) ?? 0
                if abs(wasTilt - tilt) > 1e-9 { lines.append("\(name): slant \(degrees(wasTilt)) to \(degrees(tilt))") }
                if DeskMeterStyles.supports(key), style != a.arrangement.style(of: key) {
                    lines.append("\(name): \(DeskMeterStyles.word(style))")
                }
                if DeskMeterSources.supports(key), now.source != was.source {
                    lines.append("\(name): shows \(DeskMeterSources.name(now.source))")
                }
            } else {
                var line = "\(name): shown at \(now.anchor.name.lowercased())"
                if abs(now.scale - 1) > 1e-9 { line += ", size \(percent(now.scale))" }
                if !sameDisplay(now.monitor, .main, screens: screens) { line += ", on \(displayName(now.monitor, screens: screens))" }
                if tilt != 0 { line += ", slanted \(degrees(tilt))" }
                if DeskMeterStyles.supports(key), style != .bar { line += ", \(DeskMeterStyles.word(style))" }
                if DeskMeterSources.supports(key), now.source != .combined { line += ", shows \(DeskMeterSources.name(now.source))" }
                lines.append(line)
            }
        }
        if a.weatherNickname != b.weatherNickname {
            lines.append(b.weatherNickname.isEmpty ? "Weather: shows the place's own name" : "Weather: shown as \u{201C}\(b.weatherNickname)\u{201D}")
        }
        let fa = a.family(available: available)
        // A design that names no font carries the saved value over, which may be a family no longer installed
        // (it draws as EsteFont Pro): only a change in the saved value is a change.
        if let asked = b.font, asked != a.font, asked.lowercased() != fa.lowercased() {
            lines.append("Font: \(fontName(fa)) to \(fontName(asked))")
        }
        if a.inkWords != b.inkWords {
            if let inkWord {
                lines.append("Ink: " + DeskInkWord.reviewLine(word: inkWord, resolved: b.inkWords.map { String($0.dropFirst()) }))
            } else {
                lines.append("Ink: \(a.inkWords.joined(separator: ", ")) to \(b.inkWords.joined(separator: ", "))")
            }
        }
        if a.messageColorWords != b.messageColorWords {
            lines.append("Message color: \(a.messageColorWords.joined(separator: ", ")) to \(b.messageColorWords.joined(separator: ", "))")
        }
        if a.plate != b.plate { lines.append("\(DeskPlate.title): \(b.plate ? "on" : "off")") }
        if a.shadow != b.shadow { lines.append("\(DeskInkShadow.title): \(b.shadow ? "on" : "off")") }
        lines.append(contentsOf: launcherLines(from: a.launcherNow, to: b.launcherNow, resolver: launcherResolver))
        if a.glow != b.glow { lines.append("\(glowTitle): \(a.glow ? "on" : "off") to \(b.glow ? "on" : "off")") }
        // A strength nobody can see (the glow is off after the change) is not a change worth a line.
        if b.glow, abs(a.glowStrength - b.glowStrength) > 1e-9 {
            lines.append("Glow strength: \(percent(a.glowStrength)) to \(percent(b.glowStrength))")
        }
        return lines
    }

    static let notInstalled = "Not installed on this Mac"

    /// The Launcher's lines: what it becomes, then each app button this Mac cannot open ("Not installed on this Mac":
    /// a Windows-only button has no Mac app, and an id that does not resolve is an app that is not here). Never a
    /// refusal: the button is kept and draws dimmed. Buttons are named by position, so a label never shows here.
    static func launcherLines(from a: LauncherModel, to b: LauncherModel, resolver: AppResolving?) -> [String] {
        guard a != b else { return [] }
        var lines: [String] = []
        if b.isEmpty {
            lines.append("Launcher: cleared")
        } else {
            lines.append("Launcher: \(b.buttons.count) button\(b.buttons.count == 1 ? "" : "s"), in a \(b.orientation.rawValue)")
        }
        if let resolver {
            for i in LauncherClick.missing(b, resolver: resolver).sorted() { lines.append("Launcher, button \(i + 1): \(notInstalled)") }
        }
        return lines
    }

    /// The Neon glow switch's name, as the what-changed lines say it.
    static let glowTitle = "Neon glow"

    private static func percent(_ scale: Double) -> String { "\(Int((scale * 100).rounded()))%" }

    private static func degrees(_ tilt: Double) -> String { "\(Int(tilt.rounded()))\u{00B0}" }

    private static func fontName(_ family: String) -> String { family.isEmpty ? "the system font" : family }

    // MARK: - The font a preview draws in

    /// The family to draw a preview in when the design's font is not on this Mac: the nearest look that is, so the
    /// preview still reads. The design keeps the family it asked for; only the preview substitutes.
    static func previewFont(_ family: String, installed: (String) -> Bool) -> String {
        if family.isEmpty || BundledFonts.bundled(family) != nil || installed(family) { return family }
        let lower = family.lowercased()
        let want: [String]
        if ["mono", "code", "consol", "courier", "typewriter"].contains(where: lower.contains) {
            want = ["Menlo", "Monaco", "Courier New"]
        } else if ["script", "hand", "brush", "marker", "pen"].contains(where: lower.contains) {
            want = [DeskFont.defaultFamily]
        } else if (lower.contains("serif") && !lower.contains("sans")) || ["times", "georgia", "garamond", "playfair", "book"].contains(where: lower.contains) {
            want = ["Georgia", "Times New Roman", "Times"]
        } else {
            want = ["Helvetica Neue", "Helvetica"]
        }
        return want.first { BundledFonts.bundled($0) != nil || installed($0) } ?? DeskFont.defaultFamily
    }
}

/// What the Desk draws while a Desk design is previewed: the layout, the font, the plate and the shadow, read before
/// the saved values (the ink goes through `DeskInkPreview`, which the notch and the message already follow). The
/// saved settings are never written; each field is nil at rest. In memory only.
@MainActor
@Observable
final class DeskDesignPreview {
    static let shared = DeskDesignPreview()

    var layout: DeskArrangement?
    /// The `font` value to draw (a stand-in family when the design's is not installed).
    var font: String?
    var plate: Bool?
    var shadow: Bool?
    /// The neon glow and its strength to draw (2.49).
    var glow: Bool?
    var glowStrength: Double?
    /// The weather nickname to draw ("" is the place's own name).
    var weatherNickname: String?
    /// The whole Launcher a design under review would leave: drawn from memory, never saved.
    var launcher: LauncherModel?

    var isShowing: Bool {
        layout != nil || font != nil || plate != nil || shadow != nil || glow != nil || glowStrength != nil
            || weatherNickname != nil || launcher != nil
    }

    /// The layout string to draw from: the preview's, else `saved`.
    func layoutString(saved: String) -> String { layout?.string ?? saved }

    func clear() {
        if layout != nil { layout = nil }
        if font != nil { font = nil }
        if plate != nil { plate = nil }
        if shadow != nil { shadow = nil }
        if glow != nil { glow = nil }
        if glowStrength != nil { glowStrength = nil }
        if weatherNickname != nil { weatherNickname = nil }
        if launcher != nil { launcher = nil }
    }
}
