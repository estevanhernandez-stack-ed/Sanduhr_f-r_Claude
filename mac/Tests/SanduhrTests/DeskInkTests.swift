import Foundation
import Testing
@testable import Sanduhr

/// The ink words auto, light, dark and theme (Windows' `DeskInkTests`, Mac side): one pure resolver, used by the
/// preview and by Apply, so what is previewed is what is saved.
@Suite("Desk ink words")
struct DeskInkTests {
    private func resolve(_ word: String, _ lum: Double? = nil, theme: String? = nil) -> [String] {
        DeskInkWord.resolve(word: word, luminance: lum, themeTextHex: theme)
    }

    @Test func lightAndDarkAreFixedColors() {
        #expect(resolve("light") == ["ffffff"])
        #expect(resolve("dark") == ["1b1f27"])
    }

    @Test func wordsAreMatchedTrimmedAndCaseInsensitive() {
        #expect(resolve(" Dark ") == ["1b1f27"])
        #expect(resolve("LIGHT") == ["ffffff"])
        #expect(DeskInkWord.word(of: [" Theme "]) == "theme")
        #expect(DeskInkWord.word(of: ["#ffffff"]) == nil)
        #expect(DeskInkWord.word(of: ["auto", "light"]) == nil)
        #expect(DeskInkWord.word(of: nil) == nil)
    }

    @Test func autoSplitsAtPointFiveFiveAndTheLineItselfIsLight() {
        #expect(resolve("auto", 0.55) == ["ffffff"])
        #expect(resolve("auto", 0.56) == ["1b1f27"])
        #expect(resolve("auto", 0.1) == ["ffffff"])
        #expect(resolve("auto", 0.9) == ["1b1f27"])
    }

    @Test func autoWithNoReadingOrNaNIsLight() {
        #expect(resolve("auto", nil) == ["ffffff"])
        #expect(resolve("auto", .nan) == ["ffffff"])
    }

    @Test func themeTakesTheThemesTextColorAndFallsBackToLight() {
        #expect(resolve("theme", theme: "#E8E4DC") == ["e8e4dc"])
        #expect(resolve("theme", theme: "abc") == ["aabbcc"])
        #expect(resolve("theme", theme: nil) == ["ffffff"])
        #expect(resolve("theme", theme: "not a color") == ["ffffff"])
    }

    @Test func anUnknownWordIsLight() {
        #expect(resolve("sepia", 0.9) == ["ffffff"])
    }

    @Test func aDarkResolvedInkFlipsTheMessageColorDefault() {
        #expect(DeskInkWord.messageColor(word: "dark", resolved: ["1b1f27"], themeTextHex: nil) == "1f4f86")
        #expect(DeskInkWord.messageColor(word: "light", resolved: ["ffffff"], themeTextHex: nil) == "9ad7ff")
        #expect(DeskInkWord.messageColor(word: "auto", resolved: ["1b1f27"], themeTextHex: nil) == "1f4f86")
        #expect(DeskInkWord.messageColor(word: "auto", resolved: ["ffffff"], themeTextHex: nil) == "9ad7ff")
        #expect(DeskInkWord.messageColor(word: "theme", resolved: ["e8e4dc"], themeTextHex: "e8e4dc") == "e8e4dc")
        #expect(DeskInkWord.messageColor(word: "theme", resolved: ["ffffff"], themeTextHex: nil) == "9ad7ff")
    }

    // MARK: Through merged

    private var base: DeskDesignLook {
        DeskDesignLook(arrangement: DeskArrangement(DeskLayout.standard), font: nil, ink: "ffffff", plate: false, shadow: true)
    }

    private func reading(_ l: Double) -> DeskWallpaperReading {
        DeskWallpaperReading(luminance: ["main": Dictionary(uniqueKeysWithValues: DeskAnchor.allCases.map { ($0, l) })])
    }

    private func merged(_ word: String, reading r: DeskWallpaperReading? = nil, theme: String? = nil) -> DeskDesignLook {
        DeskDesignApply.merged(base, DeskDesign(ink: [word]), screens: [],
                               inkContext: DeskInkContext(reading: r, themeTextHex: theme))
    }

    @Test func applyStoresTheResolvedHexNeverTheWord() {
        #expect(merged("light").ink == "ffffff")
        #expect(merged("dark").ink == "1b1f27")
        #expect(merged("dark").messageColor == "1f4f86")
        #expect(merged("light").messageColor == "9ad7ff")
        #expect(merged("theme", theme: "e8e4dc").ink == "e8e4dc")
        #expect(merged("theme").ink == "ffffff")
    }

    @Test func autoReadsTheWallpaperUnderTheShownPieces() {
        #expect(merged("auto", reading: reading(0.9)).ink == "1b1f27")
        #expect(merged("auto", reading: reading(0.9)).messageColor == "1f4f86")
        #expect(merged("auto", reading: reading(0.2)).ink == "ffffff")
        #expect(merged("auto", reading: nil).ink == "ffffff")
    }

    @Test func autoIsTheMeanOfTheCellsUnderTheAnchorsTheDesignShows() {
        let design = DeskDesign(layout: [DeskPieceLayout(piece: "clock", anchor: .tl),
                                         DeskPieceLayout(piece: "claude", hidden: true)], ink: ["auto"])
        var cells = Dictionary(uniqueKeysWithValues: DeskAnchor.allCases.map { ($0, 0.1) })
        cells[.tl] = 0.9
        let r = DeskWallpaperReading(luminance: ["main": cells])
        let look = DeskDesignApply.merged(base, design, screens: [], inkContext: DeskInkContext(reading: r, themeTextHex: nil))
        let shown = look.arrangement.shown()
        let mean = shown.map { cells[$0.anchor] ?? 0 }.reduce(0, +) / Double(shown.count)
        #expect(look.ink == (mean > 0.55 ? "1b1f27" : "ffffff"))
        #expect(DeskInkWord.wallpaperLuminance(arrangement: look.arrangement, reading: r, screens: []) == mean)
    }

    @Test func aHexInkIsNotTouchedByTheWordPath() {
        let look = DeskDesignApply.merged(base, DeskDesign(ink: ["#9ad7ff"]), screens: [])
        #expect(look.ink == "9ad7ff")
        #expect(look.messageColor == "9ad7ff")
    }

    @Test func theReviewSaysWhatTheWordBecame() {
        let next = merged("auto", reading: reading(0.9))
        let lines = DeskDesignApply.changes(from: base, to: next, available: { _ in true }, screens: [], inkWord: "auto")
        #expect(lines.contains("Ink: auto, dark for this wallpaper"))
        let theme = DeskDesignApply.changes(from: base, to: merged("theme", theme: "e8e4dc"), available: { _ in true }, screens: [], inkWord: "theme")
        #expect(theme.contains("Ink: theme, #e8e4dc"))
    }
}
