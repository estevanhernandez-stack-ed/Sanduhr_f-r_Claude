import Foundation

/// What a wallpaper reading holds: for each display a shown stack may sit on, the mean relative luminance (WCAG,
/// 0 to 1) of the third-by-third cell each anchor sits in. Keyed by `DeskScreenInfo.id`, or "main" for the primary
/// display when its `id` is nil. In memory only.
struct DeskWallpaperReading: Equatable {
    var luminance: [String: [DeskAnchor: Double]]
}

/// Fits a ready-made look to the Mac it lands on (spec 4): the font, then the ink against the wallpaper under the
/// stacks the look shows. Pure, no IO. One look-wide choice: a look keeps one ink on its pieces and its message
/// alike, so a single stack that fails changes the whole look.
enum DeskLookFit {
    /// Which ink step the fit took. `noReading` is as designed because the wallpaper could not be read.
    enum Step: Equatable { case asDesigned, lightInk, plate, noReading }

    struct Result: Equatable {
        /// The look's design with the fitted font, ink and plate, and each piece's display and source from `current`.
        let design: DeskDesign
        /// Plain sentences for the status line, font first.
        let notes: [String]
        let step: Step

        /// The saved `messageColor` to write: the fitted ink, without the `#`, comma separated.
        var messageColor: String {
            (design.ink ?? []).compactMap { DeskDesign.hex($0) }.joined(separator: ",")
        }
    }

    /// The contrast a stack's ink must reach against the wallpaper behind it.
    static let minimumContrast = 3.0

    static func fit(_ look: DeskReadyLook, current: DeskDesignLook, reading: DeskWallpaperReading?,
                    screens: [DeskScreenInfo], installed: (String) -> Bool) -> Result {
        var design = look.design
        var notes: [String] = []

        // 1. Font.
        if let family = design.font?.family, !family.isEmpty, !installed(family) {
            design.font = DeskFontChoice(family: look.fontFallback)
            notes.append("Uses \(look.fontFallback.isEmpty ? "the system font" : look.fontFallback) on this Mac.")
        }

        // Each piece keeps the display and the source it has now.
        design.layout = design.layout?.map { keeping($0, from: current) }

        // 2 to 5. The ink, judged on every shown stack.
        let cells = reading.map { cellLuminances(of: design, current: current, reading: $0, screens: screens) } ?? []
        var step = Step.noReading
        if !cells.isEmpty {
            if reaches(look.design.ink ?? [], on: cells) {
                step = .asDesigned
            } else if !look.lightInk.isEmpty, reaches(look.lightInk, on: cells) {
                step = .lightInk
                design.ink = look.lightInk
                notes.append("Uses its dark ink on your wallpaper.")
            } else {
                step = .plate
                design.plate = true
                notes.append("Uses its plate on your wallpaper.")
            }
        }
        return Result(design: design, notes: notes, step: step)
    }

    /// Whether `current` is one of the look's own fits, as its layout, shadow, glow, font, ink and message color
    /// stand (spec 5). The plate may be either, the display and source of a piece never count, and a font the Mac
    /// lacks counts as the look's font (what is saved is still the name the look gave it).
    static func isUntouched(_ current: DeskDesignLook, look: DeskReadyLook) -> Bool {
        let design = look.design
        guard layoutMatches(current.arrangement, design.layout ?? []) else { return false }
        guard current.shadow == (design.shadow ?? true) else { return false }
        switch design.glow ?? .off {
        case .off: if current.glow { return false }
        case .on: if !current.glow { return false }
        case .strength(let s): if !current.glow || abs(current.glowStrength - s) > 1e-9 { return false }
        }
        let fonts = [design.font?.family, look.fontFallback].compactMap { $0 }
        guard let saved = current.font, fonts.contains(where: { $0.caseInsensitiveCompare(saved) == .orderedSame }) else { return false }
        let ink = words(current.ink)
        guard !ink.isEmpty, words(current.messageColor) == ink else { return false }
        return ink == words(design.ink ?? []) || ink == words(look.lightInk)
    }

    /// The sentences for pieces a look shows that have nothing to draw yet, as Windows words them. Only the Launcher
    /// here (the Mac has no weather or watchers needs line): "The Launcher needs buttons." for a look that places it.
    static func needs(_ look: DeskReadyLook, launcherHasButtons: Bool) -> [String] {
        let shows = look.design.layout?.contains { $0.piece == LauncherModel.widget && $0.hidden != true } ?? false
        return shows && !launcherHasButtons ? ["The Launcher needs buttons."] : []
    }

    // MARK: - Contrast

    /// WCAG relative luminance of `#rrggbb` (or `rrggbb`): sRGB linearized, weighted 0.2126, 0.7152, 0.0722.
    /// An unreadable color is 0.
    static func relativeLuminance(hex: String) -> Double {
        guard let h = DeskDesign.hex(hex), let v = UInt32(h, radix: 16) else { return 0 }
        return relativeLuminance(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255,
                                 blue: Double(v & 0xff) / 255)
    }

    /// WCAG relative luminance of an sRGB color given as 0 to 1 channels: linearized, weighted 0.2126, 0.7152, 0.0722.
    /// The wallpaper reader weighs pixels with the same math.
    static func relativeLuminance(red: Double, green: Double, blue: Double) -> Double {
        0.2126 * linearized(red) + 0.7152 * linearized(green) + 0.0722 * linearized(blue)
    }

    /// One sRGB channel (0 to 1) to linear light.
    static func linearized(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    /// WCAG contrast ratio of two relative luminances, 1 to 21, whichever order they come in.
    static func contrast(_ a: Double, _ b: Double) -> Double {
        (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    // MARK: - Private

    /// Every ink stop reaches the minimum contrast against every cell: a gradient is judged by its worst color.
    private static func reaches(_ ink: [String], on cells: [Double]) -> Bool {
        let inks = ink.map { relativeLuminance(hex: $0) }
        guard !inks.isEmpty else { return false }
        return cells.allSatisfy { cell in inks.allSatisfy { contrast($0, cell) >= minimumContrast - 1e-9 } }
    }

    /// The design's piece with the display and source `current` gives it (a piece not placed there has neither).
    private static func keeping(_ piece: DeskPieceLayout, from current: DeskDesignLook) -> DeskPieceLayout {
        guard piece.hidden != true, let placed = current.arrangement.placement(piece.piece) else { return piece }
        var p = piece
        p.monitor = placed.monitor
        if DeskMeterSources.supports(piece.piece) { p.source = placed.source }
        return p
    }

    /// The reading's cell under every shown stack, on every display it draws on. A display with no reading adds none.
    static func cellLuminances(of design: DeskDesign, current: DeskDesignLook, reading: DeskWallpaperReading,
                                       screens: [DeskScreenInfo]) -> [Double] {
        var cells: [Double] = []
        for p in design.layout ?? [] where p.hidden != true {
            guard let anchor = p.anchor else { continue }
            let display = current.arrangement.placement(p.piece)?.monitor ?? .main
            for key in readingKeys(display, screens: screens) {
                if let l = reading.luminance[key]?[anchor] { cells.append(l) }
            }
        }
        return cells
    }

    /// The reading keys a display stands for: "all" is every display, an id the display with it (the main display's
    /// own id included), and the main display is the primary one, "main" when it has no id.
    private static func readingKeys(_ display: DeskDisplay, screens: [DeskScreenInfo]) -> [String] {
        let main = DeskScreens.main(screens)
        func key(_ s: DeskScreenInfo) -> String? { s.id ?? (s == main ? "main" : nil) }
        switch display {
        case .main:
            guard let main else { return ["main"] }
            return key(main).map { [$0] } ?? []
        case .all:
            guard !screens.isEmpty else { return ["main"] }
            return screens.compactMap(key)
        case .id(let id):
            guard let s = screens.first(where: { $0.id?.caseInsensitiveCompare(id) == .orderedSame }) else { return [] }
            return key(s).map { [$0] } ?? []
        }
    }

    /// Whether the arrangement is the look's layout: the same pieces shown or hidden, each with its anchor, size,
    /// stack tilt and style. Display and source are not looked at.
    private static func layoutMatches(_ arrangement: DeskArrangement, _ layout: [DeskPieceLayout]) -> Bool {
        let named = Set(layout.map(\.piece))
        // A piece the look does not name is none of its business, but one placed that the look hides is not its layout.
        // The Launcher is the user's own: a look that does not name it never minds where it sits.
        for key in DeskArrangement.known where !named.contains(key) && key != LauncherModel.widget && arrangement.placement(key) != nil { return false }
        for p in layout {
            guard let placed = arrangement.placement(p.piece) else {
                if p.hidden == true { continue }
                return false
            }
            if p.hidden == true { return false }
            if p.anchor != placed.anchor { return false }
            if abs((p.size ?? 1) - placed.scale) > 1e-9 { return false }
            if abs((p.tilt ?? 0) - (arrangement.tilt(of: p.piece) ?? 0)) > 1e-9 { return false }
            if (p.style ?? .bar) != arrangement.style(of: p.piece) { return false }
        }
        return true
    }

    /// `#rrggbb` stops, or a saved comma list, as lowercase `rrggbb` words.
    private static func words(_ stops: [String]) -> [String] { stops.compactMap { DeskDesign.hex($0) } }

    private static func words(_ saved: String) -> [String] {
        words(saved.split(separator: ",").map(String.init))
    }
}
