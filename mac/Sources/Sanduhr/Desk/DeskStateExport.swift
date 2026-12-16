import AppKit
import Foundation

/// `desk-state.json` (spec 8, ledger D2): what `get_desk` reads. The Desk's settings live in the
/// `com.626labs.sanduhr.desk` defaults suite, which the MCP server cannot read without racing cfprefsd, so the
/// app keeps this small owner-only file current instead. It holds only the schema version, the layout words
/// (anchor, size, tilt, style and display per piece), the connected displays (id, name and geometry), the Desk ink, plate, shadow and glow, the font names, the weather nickname, which pieces show,
/// the message and notch text colors, the limits a design must keep, and each sprite made here (id, name, frame size and
/// cell count, for `propose_sprite_motion`; never an image). No usage numbers, no message text,
/// no paths, no account names.
enum DeskStateExport {
    static let schemaVersion = 1
    /// The installed families listed, as Windows caps them.
    static let maxInstalledFonts = 2000

    /// The ink as `#rrggbb` stops: one string for one color, a list for a gradient (the design's own shape).
    /// An unreadable value is white, as the Desk draws it.
    static func inkJson(_ stored: String) -> Any {
        let stops = stored.split(separator: ",", omittingEmptySubsequences: false).compactMap { DeskDesign.hex(String($0)) }.prefix(4)
        let colors = stops.isEmpty ? ["ffffff"] : stops.map { $0 }
        return colors.count == 1 ? "#" + colors[0] : colors.map { "#" + $0 }
    }

    /// The families Claude may name: valid names only, no duplicates, in the picker's order, capped.
    static func installedFamilies(_ families: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for f in families where !f.isEmpty && DeskDesign.fontFamilyProblem(f) == nil && seen.insert(f.lowercased()).inserted {
            out.append(f)
            if out.count == maxInstalledFonts { break }
        }
        return out
    }

    /// get_desk's `monitors`, with Windows' keys: each connected display with an id, its name (`DeskScreens.named`),
    /// its size in points and its top-left corner in top-left-origin points from the main display's (main is 0,0).
    static func monitorsJson(_ screens: [DeskScreenInfo]) -> [[String: Any]] {
        guard let main = DeskScreens.main(screens) else { return [] }
        let mainFrame = main.frame
        return DeskScreens.named(screens).compactMap { s -> [String: Any]? in
            guard let id = s.id else { return nil }
            return ["id": id, "name": s.name,
                    "width": Int(s.frame.width.rounded()), "height": Int(s.frame.height.rounded()),
                    "primary": s.id == main.id && s.frame == mainFrame,
                    "left": Int((s.frame.minX - mainFrame.minX).rounded()),
                    "top": Int((mainFrame.maxY - s.frame.maxY).rounded())]
        }
    }

    /// get_desk's `launcher`: the orientation and each button as the shared format names it, with the stored image names
    /// (which a design may reuse) and the defaults spelled out (behavior, catch). No path and no image bytes.
    static func launcherJson(_ model: LauncherModel) -> [String: Any] {
        let buttons = model.buttons.map { b -> [String: Any] in
            var o: [String: Any] = ["kind": b.kind.rawValue, "behavior": b.behavior.rawValue, "runs_away": b.runsAway, "catch": b.catchLevel]
            if let v = b.target { o["target"] = v }
            if let v = b.macTarget { o["mac_target"] = v }
            if let v = b.image { o["image"] = v }
            if let v = b.label { o["label"] = v }
            if let v = b.glow { o["glow"] = v }
            if let v = b.sprite { o["sprite"] = v }
            return o
        }
        return ["orientation": model.orientation.rawValue, "buttons": buttons]
    }

    /// The state file's bytes for the Desk settings in `defaults`, with the displays connected now.
    static func stateJson(defaults d: UserDefaults, installedFonts: [String], writerVersion: String,
                          sprites: [SpriteMotionSprite] = [], spritePacks: [(id: String, name: String)] = [],
                          screens: [DeskScreenInfo] = [],
                          fontAvailable: (String) -> Bool = DeskFont.isAvailable) -> Data {
        let arrangement = DeskArrangement(d.string(forKey: "layout") ?? DeskLayout.standard)
        var layout: [String: Any] = [:]
        for widget in DeskArrangement.known {
            guard let p = arrangement.placement(widget) else { layout[widget] = ["hidden": true]; continue }
            var piece: [String: Any] = ["anchor": p.anchor.rawValue, "size": p.scale, "hidden": false,
                                        "tilt": Int(arrangement.tilt(of: widget) ?? 0),
                                        "monitor": DeskDesign.monitorJson(p.monitor)]
            if DeskMeterStyles.supports(widget) { piece["style"] = DeskMeterStyles.word(arrangement.style(of: widget)) }
            if DeskMeterSources.supports(widget) { piece["source"] = arrangement.source(of: widget).rawValue }
            layout[widget] = piece
        }
        let desk = DeskFont.resolve(saved: d.string(forKey: "font"), available: fontAvailable)
        let design: [String: Any] = [
            "layout": layout,
            "font": desk,
            "ink": inkJson(d.string(forKey: "inkColor") ?? "ffffff"),
            "plate": d.object(forKey: DeskPlate.key) as? Bool ?? DeskPlate.defaultOn,
            "shadow": d.object(forKey: "inkShadow") as? Bool ?? true,
            "glow": d.object(forKey: DeskLook.glowKey) as? Bool ?? false,
            "glow_strength": d.object(forKey: DeskLook.glowStrengthKey) as? Double ?? DeskGlow.defaultStrength,
            // The weather piece's nickname ("" is the place's own name); the place and unit stay on this Mac.
            "weather": ["nickname": DeskWeatherSettings.load(d).nickname],
        ]
        let showMeetings = d.object(forKey: "showMeetings") as? Bool ?? true
        let root: [String: Any] = [
            "launcher": launcherJson(LauncherStore.read(d)),
            "sprite_packs": spritePacks.map { ["id": $0.id, "name": $0.name] },
            "schema_version": schemaVersion,
            "writer_version": writerVersion,
            "design": design,
            "pieces": DeskArrangement.known,
            "anchors": DeskAnchor.allCases.map(\.rawValue),
            "monitors": monitorsJson(screens),
            "fonts": ["desk": desk, "message": d.string(forKey: "messageFont") ?? "",
                      "bundled": BundledFonts.families.map(\.name), "installed": installedFamilies(installedFonts)],
            "shown": arrangement.shown(showMeetings: showMeetings).map(\.widget),
            "message_color": d.string(forKey: "messageColor") ?? "9ad7ff",
            "notch_text_color": d.string(forKey: "notchTextColor") ?? "ffffff",
            // Each sprite made here, for propose_sprite_motion: id, name, frame size and cell count. Never an image.
            "sprites": sprites.map(\.json),
            "limits": [
                "name_chars": DeskDesign.nameMax,
                "note_chars": DeskDesign.noteMax,
                "piece_size": ["min": DeskArrangement.scaleRange.lowerBound, "max": DeskArrangement.scaleRange.upperBound],
                "piece_tilt": ["min": Int(DeskArrangement.tiltRange.lowerBound), "max": Int(DeskArrangement.tiltRange.upperBound)],
                "piece_style": ["pieces": DeskMeterStyles.pieces, "values": DeskMeterStyle.allCases.map(\.rawValue),
                                "default": DeskMeterStyles.word(.bar)],
                "piece_source": ["pieces": DeskMeterSources.pieces, "values": DeskMeterSource.allCases.map(\.rawValue),
                                 "default": DeskMeterSource.combined.rawValue],
            ] as [String: Any],
        ]
        return (try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])) ?? Data()
    }
}

/// Keeps `desk-state.json` current: written at launch and, a moment after, whenever a Desk setting, the
/// installed fonts, a font pack or the displays change (debounced, and only when the bytes differ, so a change elsewhere
/// writes nothing and nothing writes per frame). Owner-only and atomic (`HandoffFiles.writeOwnerOnly`).
@MainActor
final class DeskStateExporter {
    static let shared = DeskStateExporter()

    private let url: URL
    private let defaults: UserDefaults
    private let delay: TimeInterval
    private var lastData: Data?
    private var pending: DispatchWorkItem?
    private var started = false

    init(url: URL = HandoffFiles.support.appendingPathComponent(DeskDesignHandoff.stateFile),
         defaults: UserDefaults = .desk, delay: TimeInterval = 0.5) {
        self.url = url
        self.defaults = defaults
        self.delay = delay
    }

    func startForApp() {
        guard !started else { return }
        started = true
        let nc = NotificationCenter.default
        for name in [UserDefaults.didChangeNotification, .widgetPacksDidChange, NSFont.fontSetChangedNotification,
                     NSApplication.didChangeScreenParametersNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.schedule() }
            }
        }
        // A `defaults write` from outside the process fires no notification: Sanduhr's folder watch catches it.
        HandoffWatch.shared.add { [weak self] in self?.schedule() }
        writeNow()
    }

    func schedule() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { _ = self?.writeNow() } }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Writes the file when its bytes changed since the last write here.
    @discardableResult
    func writeNow() -> Bool {
        pending = nil
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let families = DeskFont.pickerFamilies(installed: NSFontManager.shared.availableFontFamilies)
        let sprites = SpriteMotionState.sprites(store: .shared)
        let data = DeskStateExport.stateJson(defaults: defaults, installedFonts: families, writerVersion: version, sprites: sprites,
                                             spritePacks: SpriteMotionState.installedPacks(store: .shared),
                                             screens: DeskScreens.current())
        guard !data.isEmpty, data != lastData else { return false }
        lastData = data
        HandoffFiles.writeOwnerOnly(data, to: url)
        return true
    }
}
