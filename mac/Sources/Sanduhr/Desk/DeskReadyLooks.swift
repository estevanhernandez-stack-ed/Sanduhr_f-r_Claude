import Foundation

/// A ready-made Desk look (2.49): a name, a blurb, a design in exactly the format `propose_desk` accepts, and two
/// Mac-only extras. `fontFallback` is the family used when the design's font is missing ("" is the system font), and
/// `lightInk` the ink used on a wallpaper too light for the look's own (`#rrggbb` stops, one or a gradient).
/// The design carries no name, note, weather nickname, and no piece `monitor` or `source`: those stay the user's.
struct DeskReadyLook: Equatable, Identifiable {
    let id: String
    let name: String
    let blurb: String
    let fontFallback: String
    let lightInk: [String]
    let design: DeskDesign
}

/// The seven looks: five as auditioned on the owner's Desk (spec 3), then Ice and Dashboard, ported from Windows. Pieces a look does not name shown are hidden, and
/// every look names all ten pieces the Mac draws (Dashboard also places the Launcher). Sizes multiply the user's own clock and message sizes.
enum DeskReadyLooks {
    static let all: [DeskReadyLook] = [fold, ice, terminal, editorial, marquee, quietCorner, dashboard]

    static func look(_ id: String) -> DeskReadyLook? { all.first { $0.id == id } }

    /// The ten pieces, in Settings' order: the order a look's layout names them in.
    private static let pieces = ["message", "clock", "claude", "meters", "nowPlaying", "telemetry", "weather", "watchers",
                                 "meetings", "companion"]

    /// One shown piece: anchor, size and tilt always, a style where the piece takes one.
    private static func shown(_ piece: String, _ anchor: DeskAnchor, _ size: Double, tilt: Double,
                              style: DeskMeterStyle? = nil) -> DeskPieceLayout {
        DeskPieceLayout(piece: piece, anchor: anchor, size: size, tilt: tilt, style: style)
    }

    /// A layout naming all ten pieces: the ones given, in Settings' order, and the rest hidden. A look that places the
    /// Launcher names it last; every other look leaves it alone.
    private static func layout(_ placed: [DeskPieceLayout]) -> [DeskPieceLayout] {
        let named = pieces.map { name in placed.first { $0.piece == name } ?? DeskPieceLayout(piece: name, hidden: true) }
        return named + placed.filter { $0.piece == LauncherModel.widget }
    }

    private static let fold = DeskReadyLook(
        id: "fold", name: "Fold", blurb: "Two slanted stacks in pink and violet.",
        fontFallback: "", lightInk: ["#9b1f86", "#3b2a9e", "#0b6f8a"],
        design: DeskDesign(
            layout: layout([
                shown("message", .ml, 1.0, tilt: -16), shown("clock", .ml, 1.4, tilt: -16), shown("meetings", .ml, 0.9, tilt: -16),
                shown("meters", .mr, 1.1, tilt: 16, style: .ring), shown("claude", .mr, 1.0, tilt: 16, style: .slim),
                shown("nowPlaying", .mr, 0.9, tilt: 16),
            ]),
            font: DeskFontChoice(family: "Avenir Next Condensed"), ink: ["#ff4fd8", "#7b5cff", "#33e0ff"],
            plate: false, shadow: true, glow: .off))

    /// Ported from Windows: handwriting in a cold gradient, the message and clock low left, the weather top right.
    /// Its first two stops sit a step lighter than Windows' (8f5bd6, 3a63e0) so the ink clears the fit's 3:1 floor on
    /// a near-black wallpaper; at the Windows values the fit put Ice on a plate there.
    private static let ice = DeskReadyLook(
        id: "ice", name: "Ice", blurb: "Handwriting in a cold gradient.",
        fontFallback: "", lightInk: ["#5b2a9e", "#1f3fa8", "#0b6f8a"],
        design: DeskDesign(
            layout: layout([
                shown("message", .bl, 1.0, tilt: 0), shown("clock", .bl, 1.3, tilt: 0), shown("weather", .tr, 1.0, tilt: 0),
            ]),
            font: DeskFontChoice(family: BundledFonts.family), ink: ["#9d6ef0", "#5f86ff", "#33fdff"],
            plate: false, shadow: true, glow: .off))

    private static let terminal = DeskReadyLook(
        id: "terminal", name: "Terminal", blurb: "One green column, leaning.",
        fontFallback: "", lightInk: ["#0b5d2a"],
        design: DeskDesign(
            layout: layout([
                shown("message", .tl, 0.9, tilt: -6), shown("clock", .tl, 1.2, tilt: -6),
                shown("claude", .tl, 1.0, tilt: -6, style: .slim), shown("meters", .tl, 1.0, tilt: -6, style: .ticks),
                shown("telemetry", .tl, 0.9, tilt: -6, style: .ticks), shown("nowPlaying", .tl, 0.9, tilt: -6),
                shown("meetings", .tl, 0.9, tilt: -6),
            ]),
            font: DeskFontChoice(family: "Menlo"), ink: ["#7cfc9a"], plate: false, shadow: true, glow: .off))

    private static let editorial = DeskReadyLook(
        id: "editorial", name: "Editorial", blurb: "A big serif clock, the rest kept small.",
        fontFallback: "", lightInk: ["#2b2620"],
        design: DeskDesign(
            layout: layout([
                shown("clock", .tl, 1.6, tilt: 0), shown("message", .tc, 1.1, tilt: 0),
                shown("claude", .bl, 0.9, tilt: 0, style: .slim), shown("meetings", .bl, 0.9, tilt: 0),
                shown("nowPlaying", .bl, 0.9, tilt: 0),
            ]),
            font: DeskFontChoice(family: "Didot"), ink: ["#f4ecd8"], plate: false, shadow: true, glow: .off))

    private static let marquee = DeskReadyLook(
        id: "marquee", name: "Marquee", blurb: "Amber lights across the top and bottom.",
        fontFallback: "", lightInk: ["#8a4b00", "#a8650f"],
        design: DeskDesign(
            layout: layout([
                shown("message", .tc, 1.0, tilt: 0), shown("clock", .tc, 1.6, tilt: 0),
                shown("nowPlaying", .bc, 1.0, tilt: 0), shown("claude", .bc, 0.9, tilt: 0, style: .slim),
                shown("meetings", .bc, 0.9, tilt: 0),
            ]),
            font: DeskFontChoice(family: "DIN Condensed"), ink: ["#ffb347", "#ffd08a"], plate: false, shadow: false,
            glow: .strength(0.6)))

    /// Ported from Windows: rings, watchers and the Launcher on plates. Windows takes its ink from the wallpaper; the Mac
    /// look has no auto ink, so this one is light with a dark `lightInk`, on a plate, in the system font. The Launcher
    /// sits at bottom center as on Windows. Windows' Dashboard shows no meetings, so this one hides them. It is the
    /// one look that places the Launcher; the buttons in it stay the user's own.
    private static let dashboard = DeskReadyLook(
        id: "dashboard", name: "Dashboard", blurb: "Rings, watchers and a launcher on plates.",
        fontFallback: "", lightInk: ["#1e2530"],
        design: DeskDesign(
            layout: layout([
                shown("clock", .tr, 1.0, tilt: 0), shown("meters", .mr, 1.0, tilt: 0, style: .ring),
                shown("telemetry", .mr, 1.0, tilt: 0, style: .ring), shown("watchers", .br, 1.0, tilt: 0),
                shown(LauncherModel.widget, .bc, 1.0, tilt: 0),
            ]),
            font: DeskFontChoice(family: ""), ink: ["#eef2f7"], plate: true, shadow: true, glow: .off))

    private static let quietCorner = DeskReadyLook(
        id: "quiet-corner", name: "Quiet corner", blurb: "Everything small, low in one corner.",
        fontFallback: "", lightInk: ["#1e2530"],
        design: DeskDesign(
            layout: layout([
                shown("message", .bl, 0.8, tilt: 0), shown("clock", .bl, 0.8, tilt: 0),
                shown("claude", .bl, 0.8, tilt: 0, style: .slim), shown("nowPlaying", .bl, 0.8, tilt: 0),
                shown("meetings", .bl, 0.8, tilt: 0),
            ]),
            font: DeskFontChoice(family: "Avenir Next"), ink: ["#eef2f7"], plate: false, shadow: true, glow: .off))
}
