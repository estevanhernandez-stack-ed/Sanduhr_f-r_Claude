import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Sanduhr

/// The Looks section in Settings, Desk Layout (2.49, spec 6): the card models, their spoken labels, the refit when
/// the section appears, the wallpaper crop and the search words. Made-up displays and a made-up wallpaper in a temp
/// folder; no real home path is named.
@MainActor
@Suite("Desk looks section")
struct DeskLooksSectionTests {
    static let screens = DeskLookFitTests.twoScreens

    /// An applier over `defaults` with a wallpaper of one flat brightness a test can change and fonts it can remove.
    @MainActor
    final class Rig {
        let defaults = MemoryDefaults()
        var luminance = 0.02
        /// Anchors brighter or darker than the rest of the wallpaper.
        var overrides: [DeskAnchor: Double] = [:]
        var installed = true
        lazy var applier = DeskLookApplier(
            defaults: defaults, screens: { DeskLooksSectionTests.screens }, reading: { [unowned self] in reading() },
            installed: { [unowned self] _ in installed }, deskBusy: { false }, resetting: { false },
            dismissPendingDesign: {}, switchDeskOn: { false })

        func reading() -> DeskWallpaperReading {
            let cells = Dictionary(uniqueKeysWithValues: DeskAnchor.allCases.map { ($0, overrides[$0] ?? luminance) })
            return DeskWallpaperReading(luminance: Dictionary(uniqueKeysWithValues: DeskLooksSectionTests.screens.map { ($0.id ?? "main", cells) }))
        }

        var launcherHasButtons = false
        func cards() -> [DeskLookCardModel] {
            DeskLookCardModel.cards(applier: applier, launcherHasButtons: launcherHasButtons, fit: applier.fit)
        }
        func card(_ id: String) throws -> DeskLookCardModel { try #require(cards().first { $0.id == id }) }
    }

    // MARK: - The cards

    @Test func sevenCardsInOrder() {
        let cards = Rig().cards()
        #expect(cards.map(\.id) == ["fold", "ice", "terminal", "editorial", "marquee", "quiet-corner", "dashboard"])
        #expect(cards.map(\.name) == ["Fold", "Ice", "Terminal", "Editorial", "Marquee", "Quiet corner", "Dashboard"])
    }

    @Test func labelReadsNameBlurbNote() throws {
        let r = Rig()
        r.luminance = 0.9
        let card = try r.card("editorial")
        #expect(card.note == "Uses its dark ink on your wallpaper.")
        #expect(card.accessibilityLabel == "Editorial look. A big serif clock, the rest kept small. Uses its dark ink on your wallpaper.")
    }

    @Test func dashboardCardSaysTheLauncherNeedsButtons() throws {
        let r = Rig()
        let empty = try r.card("dashboard")
        #expect(empty.needs == ["The Launcher needs buttons."])
        #expect(empty.accessibilityLabel.contains("The Launcher needs buttons."))
        #expect(try r.card("fold").needs.isEmpty)
        r.launcherHasButtons = true
        #expect(try r.card("dashboard").needs.isEmpty)
    }

    @Test func labelWithNoNoteHasNoTrailingSpace() throws {
        let card = try Rig().card("editorial")
        #expect(card.note == nil)
        #expect(card.accessibilityLabel == "Editorial look. A big serif clock, the rest kept small.")
    }

    @Test func noteIsAtMostOne() throws {
        // A missing font and a light wallpaper make two fit notes; the card keeps the first (the font) and the label
        // reads that one only.
        let r = Rig()
        r.luminance = 0.9
        r.installed = false
        let fit = r.applier.fit(try #require(DeskReadyLooks.look("editorial")))
        #expect(fit.notes.count == 2)
        let card = try r.card("editorial")
        #expect(card.note == fit.notes.first)
        #expect(!card.accessibilityLabel.contains("dark ink"))
        for c in r.cards() { #expect(c.note == nil || !c.note!.isEmpty) }
    }

    @Test func currentCardMarked() throws {
        let r = Rig()
        #expect(r.cards().allSatisfy { !$0.isCurrent })
        #expect(r.applier.apply(id: "editorial") == "Editorial is on your Desk.")
        let cards = r.cards()
        #expect(cards.filter(\.isCurrent).map(\.id) == ["editorial"])
        let editorial = try #require(cards.first { $0.id == "editorial" })
        #expect(editorial.accessibilityLabel == "Editorial look. A big serif clock, the rest kept small. On your Desk.")
        let others = cards.filter { $0.id != "editorial" }
        #expect(others.allSatisfy { !$0.accessibilityLabel.hasSuffix("On your Desk.") })
    }

    @Test func currentCardWithNoteReadsNoteThenOnYourDesk() throws {
        let r = Rig()
        r.luminance = 0.9
        _ = r.applier.apply(id: "editorial")
        let card = try r.card("editorial")
        #expect(card.isCurrent)
        #expect(card.accessibilityLabel.hasSuffix("Uses its dark ink on your wallpaper. On your Desk."))
    }

    // MARK: - The map on a card

    @Test func mapIsTheLooksOwnLayoutInTheFittedInk() throws {
        let r = Rig()
        r.luminance = 0.9
        let marquee = try #require(DeskReadyLooks.look("marquee"))
        let fitted = DeskLayoutMap.Fitted(look: marquee, fit: r.applier.fit(marquee))
        let stacks = DeskLayoutMap.anchors(layout: fitted.layout, showMeetings: true, showClaude: true)
        let names = Dictionary(uniqueKeysWithValues: DeskLayout.widgets.map { ($0.key, $0.name) })
        #expect(stacks[.tc]?.map(\.name) == [names["message"]!, names["clock"]!])
        #expect(stacks[.bc]?.count == 3)
        #expect(stacks[.tl] == nil)
        #expect(fitted.name == "Marquee")
        #expect(fitted.family == "DIN Condensed")
        #expect(fitted.glow != nil)
        #expect(!fitted.plate)
    }

    @Test func plateShowsWhenTheFitTakesIt() throws {
        let r = Rig()
        // Fold stands on both sides: a dark left and a bright right, so neither its ink nor its dark ink reads on both.
        r.overrides = [.ml: 0.02, .mr: 0.9]
        let fold = try #require(DeskReadyLooks.look("fold"))
        let fit = r.applier.fit(fold)
        #expect(fit.step == .plate)
        #expect(DeskLayoutMap.Fitted(look: fold, fit: fit).plate)
    }

    // MARK: - Refit

    @Test func refitOnAppear() throws {
        let r = Rig()
        let before = try r.card("editorial")
        r.luminance = 0.9
        let after = try r.card("editorial")
        #expect(before.note == nil)
        #expect(after.note == "Uses its dark ink on your wallpaper.")
        #expect(before != after)
    }

    @Test func appearingDropsTheHeldReading() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("looks-section-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("wall.png")
        try Self.writePNG(gray: 0, to: file)
        let cache = DeskWallpaperCache(url: { _ in file }, center: NotificationCenter())
        let defaults = MemoryDefaults()
        let applier = DeskLookApplier(
            defaults: defaults, screens: { Self.screens }, reading: { cache.reading(screens: Self.screens) },
            installed: { _ in true }, deskBusy: { false }, resetting: { false },
            dismissPendingDesign: {}, switchDeskOn: { false })
        let editorial = { DeskLookCardModel.cards(applier: applier, fit: applier.fit).first { $0.id == "editorial" }! }
        #expect(editorial().note == nil)
        // The wallpaper turns white. The cache still holds the dark reading until the section appears.
        try Self.writePNG(gray: 255, to: file)
        #expect(editorial().note == nil)
        let appeared = DeskLooksSection.refreshed(applier: applier, cache: cache)
        #expect(appeared.first { $0.id == "editorial" }?.note == "Uses its dark ink on your wallpaper.")
    }

    // MARK: - The wallpaper crop

    @Test func cropReadsAPicture() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("looks-crop-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("wall.png")
        try Self.writePNG(gray: 128, to: file, width: 400, height: 250)
        let image = try #require(DeskLookCrop.image(url: file, home: URL(fileURLWithPath: "/Users/someone")))
        #expect(max(image.width, image.height) <= DeskLookCrop.maxPixels)
        #expect(max(image.width, image.height) > 48)
    }

    @Test func cropNeverOpensAProtectedFolder() throws {
        let home = URL(fileURLWithPath: "/Users/someone")
        for folder in ["Desktop", "Documents", "Downloads", "Library/Mobile Documents"] {
            let file = home.appendingPathComponent(folder).appendingPathComponent("wall.png")
            #expect(DeskLookCrop.image(url: file, home: home) == nil)
        }
    }

    @Test func noPictureIsNoCrop() {
        let home = URL(fileURLWithPath: "/Users/someone")
        #expect(DeskLookCrop.image(url: nil, home: home) == nil)
        #expect(DeskLookCrop.image(url: URL(fileURLWithPath: "/nonexistent/wall.png"), home: home) == nil)
    }

    // MARK: - Search

    @Test func searchFindsLooks() throws {
        for word in ["looks", "presets", "styles", "gallery"] {
            let hit = SettingsSearch.hits(word).first { $0.entry.anchor == SettingsAnchor.deskLooks }
            #expect(hit?.entry.page == .deskLayout, "\(word)")
        }
        #expect(SettingsAnchor.exists(SettingsAnchor.deskLooks, on: .deskLayout))
        #expect(SettingsAnchor.entries(on: .deskLayout).first?.anchor == SettingsAnchor.deskLooks)
    }

    // MARK: - Fixtures

    static func writePNG(gray: UInt8, to url: URL, width: Int = 60, height: Int = 40) throws {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let v = Double(gray) / 255
        context.setFillColor(CGColor(red: v, green: v, blue: v, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = context.makeImage()!
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
    }

    // The look's name is the card's title, never a box on the map (owner, 2026-11-25: "the names being in the list
    // of text is a bit confusing").
    @Test func clockBoxShowsATimeNotTheLooksName() {
        let clock = DeskLayoutMap.Piece(name: DeskLayout.widgets.first { $0.key == "clock" }!.name, scale: 1.6)
        #expect(DeskLayoutMapFittedPiece.text(for: clock) == DeskLayoutMap.sampleTime)
        let message = DeskLayoutMap.Piece(name: DeskLayout.widgets.first { $0.key == "message" }!.name, scale: 1)
        #expect(DeskLayoutMapFittedPiece.text(for: message) == message.name)
        for look in DeskReadyLooks.all {
            #expect(DeskLayoutMapFittedPiece.text(for: clock) != look.name)
        }
    }

    // The Fold card shows its fold: each stack carries the tilt the Desk draws it with.
    @Test func cardStacksSlantAsTheDeskDoes() throws {
        let fold = try #require(DeskReadyLooks.look("fold"))
        let r = Rig()
        let layout = DeskLayoutMap.Fitted(look: fold, fit: r.applier.fit(fold)).layout
        #expect(DeskLayoutMap.tilts(layout: layout) == [.ml: -16, .mr: 16])
        let editorial = try #require(DeskReadyLooks.look("editorial"))
        #expect(DeskLayoutMap.tilts(layout: DeskLayoutMap.Fitted(look: editorial, fit: r.applier.fit(editorial)).layout).isEmpty)
    }
}
