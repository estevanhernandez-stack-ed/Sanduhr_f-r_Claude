import CoreGraphics
import Foundation
import Testing
@testable import Sanduhr

/// Fitting a ready-made look to the wallpaper (2.49, spec 4) and telling an untouched look (spec 5). Made-up display ids.
@Suite("Desk look fit")
struct DeskLookFitTests {
    static let mainID = "3C1A9E52-7B44-4F0D-A6E2-11D8B0C4F9A7"
    static let sideID = "9B2E6D10-55AF-4C3B-8E71-D04A2F6C8B35"
    static let twoScreens = DeskScreens.named([
        DeskScreenInfo(id: mainID, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), primary: true),
        DeskScreenInfo(id: sideID, frame: CGRect(x: -1024, y: 214, width: 1024, height: 768), primary: false),
    ])
    /// One primary display macOS gave no id.
    static let idless = [DeskScreenInfo(id: nil, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), primary: true)]

    static let everyInstalled: (String) -> Bool = { _ in true }

    private func look(_ id: String) -> DeskReadyLook { DeskReadyLooks.look(id)! }

    private var base: DeskDesignLook {
        DeskDesignLook(arrangement: DeskArrangement(DeskLayout.standard), font: nil, ink: "ffffff", plate: false, shadow: true)
    }

    /// A reading with one luminance for every anchor of each named display.
    private func reading(_ l: Double, _ keys: [String] = ["main"], overrides: [String: [DeskAnchor: Double]] = [:]) -> DeskWallpaperReading {
        var out: [String: [DeskAnchor: Double]] = [:]
        for k in keys { out[k] = Dictionary(uniqueKeysWithValues: DeskAnchor.allCases.map { ($0, l) }) }
        for (k, cells) in overrides { out[k, default: [:]].merge(cells) { _, new in new } }
        return DeskWallpaperReading(luminance: out)
    }

    private func fit(_ l: DeskReadyLook, _ reading: DeskWallpaperReading?, current: DeskDesignLook? = nil,
                     screens: [DeskScreenInfo] = DeskLookFitTests.idless,
                     installed: @escaping (String) -> Bool = DeskLookFitTests.everyInstalled) -> DeskLookFit.Result {
        DeskLookFit.fit(l, current: current ?? base, reading: reading, screens: screens, installed: installed)
    }

    /// The Desk after applying a fit over `current`: what Apply writes.
    private func applied(_ r: DeskLookFit.Result, over current: DeskDesignLook? = nil,
                         screens: [DeskScreenInfo] = DeskLookFitTests.idless) -> DeskDesignLook {
        DeskDesignApply.merged(current ?? base, r.design, screens: screens)
    }

    // MARK: - Contrast

    @Test func wcagMath() {
        #expect(DeskLookFit.relativeLuminance(hex: "#ffffff") == 1)
        #expect(DeskLookFit.relativeLuminance(hex: "#000000") == 0)
        #expect(abs(DeskLookFit.relativeLuminance(hex: "#ff0000") - 0.2126) < 1e-6)
        #expect(abs(DeskLookFit.relativeLuminance(hex: "00ff00") - 0.7152) < 1e-6)
        #expect(abs(DeskLookFit.contrast(1, 0) - 21) < 1e-9)
        #expect(DeskLookFit.contrast(0, 1) == DeskLookFit.contrast(1, 0))
        #expect(DeskLookFit.contrast(0.3, 0.3) == 1)
    }

    // MARK: - The fit

    @Test func darkWallpaperKeepsDesign() {
        for l in DeskReadyLooks.all {
            let r = fit(l, reading(0.02))
            #expect(r.step == .asDesigned, "\(l.id)")
            #expect(r.design.withoutDisplays() == l.design, "\(l.id)")
            #expect(r.notes.isEmpty, "\(l.id)")
        }
    }

    @Test func whiteWallpaperEditorialTakesLightInk() {
        let e = look("editorial")
        let r = fit(e, reading(1.0))
        #expect(r.step == .lightInk)
        #expect(r.design.ink == e.lightInk)
        #expect(r.design.plate == false)
        #expect(r.notes == ["Uses its dark ink on your wallpaper."])
    }

    @Test func midGrayTakesPlate() {
        let t = look("terminal")
        let r = fit(t, reading(0.3))
        #expect(DeskLookFit.contrast(DeskLookFit.relativeLuminance(hex: t.design.ink![0]), 0.3) < 3)
        #expect(DeskLookFit.contrast(DeskLookFit.relativeLuminance(hex: t.lightInk[0]), 0.3) < 3)
        #expect(r.step == .plate)
        #expect(r.design.plate == true)
        #expect(r.design.ink == t.design.ink)
        #expect(r.notes == ["Uses its plate on your wallpaper."])
    }

    @Test func oneLightCellDecidesWholeLook() {
        let e = look("editorial")
        // Editorial stacks at tl, tc and bl. Mid-gray everywhere is fine for its ink and its dark ink; the tc cell alone is white.
        let r = fit(e, reading(0.2, overrides: ["main": [.tc: 1.0]]))
        #expect(r.step == .lightInk)
        #expect(r.design.ink == e.lightInk)
        #expect(fit(e, reading(0.2)).step == .asDesigned)
        // A cell no look piece sits in does not count.
        #expect(fit(e, reading(0.2, overrides: ["main": [.br: 1.0]])).step == .asDesigned)
    }

    @Test func gradientJudgedByWorst() {
        let f = look("fold")
        let pink = DeskLookFit.relativeLuminance(hex: "#ff4fd8")
        let violet = DeskLookFit.relativeLuminance(hex: "#7b5cff")
        #expect(DeskLookFit.contrast(pink, 0.04) >= 3)
        #expect(DeskLookFit.contrast(violet, 0.04) < 3)
        let r = fit(f, reading(0.04))
        #expect(r.step != .asDesigned)
        #expect(fit(f, reading(0.0)).step == .asDesigned)
    }

    @Test func noReadingAsDesigned() {
        for l in DeskReadyLooks.all {
            let r = fit(l, nil)
            #expect(r.step == .noReading, "\(l.id)")
            #expect(r.notes.isEmpty, "\(l.id)")
            #expect(r.design.ink == l.design.ink && r.design.plate == l.design.plate, "\(l.id)")
        }
        // A reading with nothing under the look's stacks is no reading either.
        #expect(fit(look("terminal"), DeskWallpaperReading(luminance: [:])).step == .noReading)
        #expect(fit(look("terminal"), DeskWallpaperReading(luminance: ["elsewhere": [.tl: 1.0]])).step == .noReading)
    }

    @Test func secondDisplayJudgedOnItsOwn() {
        let t = look("terminal")
        // Main is white, the side display dark.
        let readingMainID = DeskWallpaperReading(luminance: ["\(Self.mainID)": reading(1.0).luminance["main"]!,
                                                              Self.sideID: reading(0.02).luminance["main"]!])
        // Every piece on the main display: judged on white.
        #expect(fit(t, readingMainID, screens: Self.twoScreens).step == .lightInk)
        // Every piece on the side display: judged on its dark reading, whatever the main display shows.
        var onSide = DeskDesignApply.merged(base, t.design)
        for p in DeskArrangement.known where onSide.arrangement.placement(p) != nil { onSide.arrangement.setDisplay(p, .id(Self.sideID)) }
        #expect(fit(t, readingMainID, current: onSide, screens: Self.twoScreens).step == .asDesigned)
        // One piece on the main display's white is enough to change the whole look; with dark cells left on the side
        // display the dark ink fails there, so it takes the plate.
        var split = onSide
        split.arrangement.setDisplay("clock", .main)
        #expect(fit(t, readingMainID, current: split, screens: Self.twoScreens).step == .plate)
        // A piece on all displays counts every display's cell.
        var everywhere = onSide
        everywhere.arrangement.setDisplay("message", .all)
        #expect(fit(t, readingMainID, current: everywhere, screens: Self.twoScreens).step == .plate)
        // The opposite: main dark, side white. Pieces on main are fine.
        let flipped = DeskWallpaperReading(luminance: [Self.mainID: reading(0.02).luminance["main"]!,
                                                       Self.sideID: reading(1.0).luminance["main"]!])
        #expect(fit(t, flipped, screens: Self.twoScreens).step == .asDesigned)
        #expect(fit(t, flipped, current: onSide, screens: Self.twoScreens).step == .lightInk)
        // Both displays white: the dark ink serves every cell, wherever the pieces sit.
        let bothWhite = DeskWallpaperReading(luminance: [Self.mainID: reading(1.0).luminance["main"]!,
                                                         Self.sideID: reading(1.0).luminance["main"]!])
        #expect(fit(t, bothWhite, current: split, screens: Self.twoScreens).step == .lightInk)
    }

    @Test func primaryWithoutIdIsKeyedMain() {
        let t = look("terminal")
        #expect(fit(t, reading(1.0, ["main"]), screens: Self.idless).step == .lightInk)
        #expect(fit(t, reading(0.02, ["main"]), screens: Self.idless).step == .asDesigned)
        // No displays known: the main key still answers.
        #expect(fit(t, reading(1.0, ["main"]), screens: []).step == .lightInk)
    }

    @Test func missingFontTakesFallback() {
        let t = look("terminal")
        let r = fit(t, nil, installed: { _ in false })
        #expect(r.design.font == DeskFontChoice(family: ""))
        #expect(r.notes == ["Uses the system font on this Mac."])
        // A named fallback is named.
        let custom = DeskReadyLook(id: "x", name: "X", blurb: "x.", fontFallback: "Helvetica", lightInk: t.lightInk, design: t.design)
        let c = fit(custom, nil, installed: { $0 != "Menlo" })
        #expect(c.design.font?.family == "Helvetica")
        #expect(c.notes == ["Uses Helvetica on this Mac."])
        // An installed font stays, with no note; the font note comes before the ink note.
        let kept = fit(t, reading(1.0), installed: { $0 == "Menlo" })
        #expect(kept.design.font?.family == "Menlo")
        let both = fit(t, reading(1.0), installed: { _ in false })
        #expect(both.notes == ["Uses the system font on this Mac.", "Uses its dark ink on your wallpaper."])
    }

    @Test func fitKeepsDisplaysAndSources() throws {
        let t = look("terminal")
        let current = DeskDesignLook(
            arrangement: DeskArrangement("message:tl@\(Self.sideID) clock:bl claude:bl:1:0:bar:src=codex@all meters:tr:1:0:bar:src=claude"),
            font: nil, ink: "ffffff", plate: false, shadow: true)
        let r = fit(t, nil, current: current, screens: Self.twoScreens)
        let layout = try #require(r.design.layout)
        func piece(_ name: String) -> DeskPieceLayout { layout.first { $0.piece == name }! }
        #expect(piece("message").monitor == .id(Self.sideID))
        #expect(piece("clock").monitor == .main)
        #expect(piece("claude").monitor == .all && piece("claude").source == .codex)
        #expect(piece("meters").monitor == .main && piece("meters").source == .claude)
        #expect(piece("clock").source == nil)
        // A piece the Desk does not show yet carries neither: it joins the main display.
        #expect(piece("telemetry").monitor == nil && piece("telemetry").source == nil)
        // The look's own layout is otherwise untouched.
        #expect(piece("message").anchor == .tl && piece("message").size == 0.9 && piece("message").tilt == -6)
        // And the Desk it makes keeps them.
        let desk = applied(r, over: current, screens: Self.twoScreens)
        #expect(desk.arrangement.placement("message")?.monitor == .id(Self.sideID))
        #expect(desk.arrangement.placement("claude")?.monitor == .all)
        #expect(desk.arrangement.source(of: "claude") == .codex)
    }

    @Test func fittedInkIsMessageColor() {
        let f = look("fold")
        let dark = fit(f, reading(0.0))
        #expect(dark.messageColor == "ff4fd8,7b5cff,33e0ff")
        #expect(applied(dark).messageColor == dark.messageColor)
        #expect(applied(dark).ink == dark.messageColor)
        let light = fit(look("editorial"), reading(1.0))
        #expect(light.messageColor == "2b2620")
        #expect(applied(light).messageColor == "2b2620" && applied(light).ink == "2b2620")
        let none = fit(look("terminal"), nil)
        #expect(none.messageColor == "7cfc9a")
    }

    // MARK: - Untouched

    private func scenarios() -> [Double] { [0.0, 0.02, 0.2, 0.3, 0.6, 1.0] }

    @Test func eachFitStepCounts() {
        var steps = Set<String>()
        for l in DeskReadyLooks.all {
            for lum in scenarios() {
                let r = fit(l, reading(lum))
                steps.insert("\(r.step)")
                #expect(DeskLookFit.isUntouched(applied(r), look: l), "\(l.id) at \(lum) (\(r.step))")
            }
            let none = fit(l, nil)
            #expect(DeskLookFit.isUntouched(applied(none), look: l), "\(l.id) no reading")
            // Both plate states count.
            var plated = applied(none)
            plated.plate = true
            #expect(DeskLookFit.isUntouched(plated, look: l), "\(l.id) plate")
        }
        #expect(steps.isSuperset(of: ["asDesigned", "lightInk", "plate"]))
        // A Desk nobody has applied a look to is untouched by none of them.
        for l in DeskReadyLooks.all { #expect(!DeskLookFit.isUntouched(base, look: l), "\(l.id)") }
    }

    @Test func untouchedIgnoresButtons() {
        let link = LauncherButton(kind: .link, target: "https://example.com/a")
        let model = LauncherModel(orientation: .row, buttons: [link])
        for l in DeskReadyLooks.all {
            var desk = applied(fit(l, nil))
            desk.launcher = model
            #expect(DeskLookFit.isUntouched(desk, look: l), "\(l.id) with buttons")
            // Adding a first button places the piece in a corner; a look that does not name it still reads untouched.
            if l.id != "dashboard" {
                desk.arrangement.place(LauncherModel.widget, at: .bl)
                #expect(DeskLookFit.isUntouched(desk, look: l), "\(l.id) with the piece placed")
            }
        }
    }

    @Test func dashboardReadsChangedWhenItsLauncherMoves() throws {
        let l = try #require(DeskReadyLooks.look("dashboard"))
        var desk = applied(fit(l, nil))
        #expect(DeskLookFit.isUntouched(desk, look: l))
        desk.arrangement.place(LauncherModel.widget, at: .tl)
        #expect(!DeskLookFit.isUntouched(desk, look: l))
    }

    @Test func emptyLauncherHidesWithTheSentence() throws {
        let dash = try #require(DeskReadyLooks.look("dashboard"))
        #expect(DeskLookFit.needs(dash, launcherHasButtons: false) == ["The Launcher needs buttons."])
        #expect(DeskLookFit.needs(dash, launcherHasButtons: true).isEmpty)
        for l in DeskReadyLooks.all where l.id != "dashboard" {
            #expect(DeskLookFit.needs(l, launcherHasButtons: false).isEmpty, "\(l.id)")
        }
    }

    @Test func movedResizedTiltedInkFontDiffer() {
        let t = look("terminal")
        let ok = applied(fit(t, reading(0.02)))
        #expect(DeskLookFit.isUntouched(ok, look: t))
        func differs(_ name: String, _ change: (inout DeskDesignLook) -> Void) {
            var d = ok
            change(&d)
            #expect(!DeskLookFit.isUntouched(d, look: t), Comment(rawValue: name))
        }
        differs("moved") { $0.arrangement.place("clock", at: .br) }
        differs("resized") { $0.arrangement.setScale("clock", 1.5) }
        differs("tilted") { $0.arrangement.setTilt("clock", 3) }
        differs("restyled") { $0.arrangement.setStyle("claude", .bar) }
        differs("shown") { $0.arrangement.show("weather") }
        differs("hidden") { $0.arrangement.hide("meetings") }
        differs("ink") { $0.ink = "ff0000" }
        differs("message color") { $0.messageColor = "ff0000" }
        differs("message color default") { $0.messageColor = DeskDesignLook.defaultMessageColor }
        differs("font") { $0.font = "Helvetica" }
        differs("no font") { $0.font = nil }
        differs("shadow") { $0.shadow = false }
        differs("glow") { $0.glow = true }
        let m = look("marquee")
        let marquee = applied(fit(m, reading(0.02)))
        #expect(DeskLookFit.isUntouched(marquee, look: m))
        var noGlow = marquee
        noGlow.glow = false
        #expect(!DeskLookFit.isUntouched(noGlow, look: m))
        var shadowed = marquee
        shadowed.shadow = true
        #expect(!DeskLookFit.isUntouched(shadowed, look: m))
        var stronger = marquee
        stronger.glowStrength = 0.9
        #expect(!DeskLookFit.isUntouched(stronger, look: m))
        // Another look's Desk is not this one's.
        #expect(!DeskLookFit.isUntouched(ok, look: m))
    }

    @Test func sourceAndDisplayDontCount() {
        let t = look("terminal")
        var d = applied(fit(t, reading(0.02)))
        d.arrangement.setSource("claude", .codex)
        d.arrangement.setSource("meters", .claude)
        d.arrangement.setDisplay("clock", .all)
        d.arrangement.setDisplay("message", .id(Self.sideID))
        #expect(DeskLookFit.isUntouched(d, look: t))
    }

    @Test func uninstalledFontStillUntouched() {
        let e = look("editorial")
        let withDidot = applied(fit(e, reading(0.02)))
        #expect(withDidot.font == "Didot")
        // Didot is removed later: the saved name stays, the Desk draws the fallback, and it is still that look.
        #expect(DeskLookFit.isUntouched(withDidot, look: e))
        #expect(withDidot.family(available: { $0 != "Didot" }) == DeskFont.defaultFamily)
        // Applied while Didot was already gone: the fallback is saved and counts too.
        let gone = applied(fit(e, reading(0.02), installed: { $0 != "Didot" }))
        #expect(gone.font == "")
        #expect(DeskLookFit.isUntouched(gone, look: e))
    }

    @Test func wallpaperChangeStillUntouched() {
        for l in DeskReadyLooks.all {
            let onDark = applied(fit(l, reading(0.02)))
            let onWhite = applied(fit(l, reading(1.0)))
            // The wallpaper changes after the look was applied: either fit is still the look.
            #expect(DeskLookFit.isUntouched(onDark, look: l), "\(l.id)")
            #expect(DeskLookFit.isUntouched(onWhite, look: l), "\(l.id)")
        }
        // Editorial's light ink is not its designed ink, and the Desk applied with one is still untouched under the other fit.
        let e = look("editorial")
        let light = applied(fit(e, reading(1.0)))
        #expect(light.ink == "2b2620" && DeskLookFit.isUntouched(light, look: e))
        #expect(fit(e, reading(0.02)).step == .asDesigned)
    }
}

private extension DeskDesign {
    /// The design with every piece's display and source dropped: the look's own layout.
    func withoutDisplays() -> DeskDesign {
        var d = self
        d.layout = layout?.map { var p = $0; p.monitor = nil; p.source = nil; return p }
        return d
    }
}
