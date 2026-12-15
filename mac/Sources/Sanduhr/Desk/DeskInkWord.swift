import AppKit
import SwiftUI
import Foundation

/// What the ink words auto and theme read from the Mac: the wallpaper under the Desk and the widget theme's text
/// color. Injected, so the resolver stays pure and tests bring their own.
struct DeskInkContext: Equatable {
    /// The wallpaper reading (nil when it could not be read: auto is then light).
    var reading: DeskWallpaperReading?
    /// The active widget theme's text color as `rrggbb` or `#rrggbb` (nil or invalid: theme is then light).
    var themeTextHex: String?

    static let none = DeskInkContext(reading: nil, themeTextHex: nil)
}

/// The ink words a design may carry in place of a color (Windows' `DeskInkKind` Auto, Light, Dark and Theme). The Mac
/// stores ink only as hex, so a word is resolved once, when the design is previewed and again when it is applied
/// (`DeskDesignApply.merged`), and the saved ink is the hex it became. Pure, no IO.
enum DeskInkWord {
    static let lightHex = "ffffff"
    static let darkHex = "1b1f27"
    /// Auto is dark on a wallpaper brighter than this relative luminance; the line itself is light.
    static let autoThreshold = 0.55
    /// The message colors a light and a dark ink default to (Windows' `MessageColor`).
    static let lightMessageHex = "9ad7ff"
    static let darkMessageHex = "1f4f86"

    /// The word a design's ink is, lowercase, or nil when the ink is colors (or absent).
    static func word(of ink: [String]?) -> String? {
        guard let ink, ink.count == 1 else { return nil }
        let w = ink[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return DeskDesign.inkWords.contains(w) ? w : nil
    }

    /// The ink, as `rrggbb` stops, for `word`. `luminance` is the wallpaper's (auto; nil or NaN is unknown, so
    /// light); `themeTextHex` is the widget theme's text color (theme; nil or invalid is light). An unknown word is light.
    static func resolve(word: String, luminance: Double?, themeTextHex: String?) -> [String] {
        switch word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "dark":
            return [darkHex]
        case "theme":
            if let h = DeskDesign.hex(themeTextHex) { return [h] }
            return [lightHex]
        case "auto":
            if let l = luminance, !l.isNaN, l > autoThreshold { return [darkHex] }
            return [lightHex]
        default:
            return [lightHex]
        }
    }

    /// The `messageColor` a word-inked design saves: the default for the ink's brightness (dark ink flips the blue
    /// darker), or the theme's own text color for theme when it has one.
    static func messageColor(word: String, resolved: [String], themeTextHex: String?) -> String {
        if word == "theme", let h = DeskDesign.hex(themeTextHex) { return h }
        return resolved == [darkHex] ? darkMessageHex : lightMessageHex
    }

    /// The mean luminance of the wallpaper cell under every shown piece of `arrangement`, on every display it draws
    /// on; nil when nothing could be read.
    static func wallpaperLuminance(arrangement: DeskArrangement, reading: DeskWallpaperReading?,
                                   screens: [DeskScreenInfo]) -> Double? {
        guard let reading else { return nil }
        let layout = arrangement.shown().map { DeskPieceLayout(piece: $0.widget, anchor: $0.anchor) }
        let look = DeskDesignLook(arrangement: arrangement, font: nil, ink: DeskDesignLook.defaultInk, plate: false, shadow: true)
        let cells = DeskLookFit.cellLuminances(of: DeskDesign(layout: layout), current: look, reading: reading, screens: screens)
        return cells.isEmpty ? nil : cells.reduce(0, +) / Double(cells.count)
    }

    /// The Ink line of the what-changed list for a word: "auto, dark for this wallpaper", or the word and the color it became.
    static func reviewLine(word: String, resolved: [String]) -> String {
        let colors = resolved.map { "#" + $0 }.joined(separator: ", ")
        guard word == "auto" else { return "\(word), \(colors)" }
        return "auto, \(resolved == [darkHex] ? "dark" : "light") for this wallpaper"
    }
}

extension DeskInkContext {
    /// The Mac as it is now: the held wallpaper reading, and the text color of the theme the widget draws in.
    @MainActor
    static func live(screens: [DeskScreenInfo], defaults: UserDefaults = .standard, desk: DefaultsStore = UserDefaults.desk) -> DeskInkContext {
        let id = defaults.string(forKey: "theme") ?? ThemeRegistry.default.id
        let theme = UsageViewModel.resolve(id, desk: desk) ?? ThemeRegistry.default
        return DeskInkContext(reading: DeskWallpaperCache.shared.reading(screens: screens),
                              themeTextHex: DeskInkWord.hex(of: theme.palette.text))
    }
}

extension DeskInkWord {
    /// `rrggbb` of a SwiftUI color in sRGB; nil when it has no RGB form.
    static func hex(of color: Color) -> String? {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
        return String(format: "%02x%02x%02x", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }
}
