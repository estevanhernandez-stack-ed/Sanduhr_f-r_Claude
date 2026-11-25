import AppKit
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Sanduhr

/// Reading the wallpaper's brightness for the Desk looks (2.49, spec 4). Every picture and plist is made in a temp
/// folder; "home" is a made-up folder, so no real Desktop, Documents or Downloads file is ever named.
@Suite("Desk wallpaper reader")
struct DeskWallpaperReaderTests {
    static let mainID = "3C1A9E52-7B44-4F0D-A6E2-11D8B0C4F9A7"
    static let sideID = "9B2E6D10-55AF-4C3B-8E71-D04A2F6C8B35"

    // MARK: - Fixtures

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("wallpaper-reader-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A picture of `width` x `height` pixels: black on the left `blackFraction` of its width, white after it.
    private func image(width: Int = 60, height: Int = 30, blackFraction: Double = 0.5) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: Double(width) * blackFraction, height: Double(height)))
        return context.makeImage()!
    }

    @discardableResult
    private func writePNG(_ image: CGImage, to url: URL) throws -> URL {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    private func screens(_ ids: [String?]) -> [DeskScreenInfo] {
        DeskScreens.named(ids.enumerated().map { i, id in
            DeskScreenInfo(id: id, frame: CGRect(x: i * 1600, y: 0, width: 1512, height: 982), primary: i == 0)
        })
    }

    private func mean(_ cells: [DeskAnchor: Double], _ anchors: [DeskAnchor]) -> Double {
        anchors.map { cells[$0] ?? -1 }.reduce(0, +) / Double(anchors.count)
    }

    // MARK: - Cells

    @Test("a picture black on the left and white on the right reads dark on the left, bright on the right")
    func cellsOfSplitImage() {
        let cells = DeskWallpaperReader.cells(of: image())
        #expect(cells.count == 8)
        for anchor in [DeskAnchor.tl, .ml, .bl] { #expect(abs(cells[anchor]! - 0) < 0.02) }
        for anchor in [DeskAnchor.tr, .mr, .br] { #expect(abs(cells[anchor]! - 1) < 0.02) }
        for anchor in [DeskAnchor.tc, .bc] { #expect(abs(cells[anchor]! - 0.5) < 0.05) }
    }

    @Test("the rows read their own thirds: a picture bright on top and dark below")
    func cellsSplitTopFromBottom() {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: 30, height: 60, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 30, height: 60))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 30, height: 30))   // CoreGraphics y is up: the bottom half is black
        let cells = DeskWallpaperReader.cells(of: context.makeImage()!)
        #expect(mean(cells, [.tl, .tc, .tr]) > 0.95)
        #expect(mean(cells, [.bl, .bc, .br]) < 0.05)
        #expect(abs(mean(cells, [.ml, .mr]) - 0.5) < 0.05)
    }

    @Test("a mid grey weighs as WCAG luminance, not as its raw value")
    func greyIsLinearized() {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: 30, height: 30, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 30, height: 30))
        let cells = DeskWallpaperReader.cells(of: context.makeImage()!)
        let expected = DeskLookFit.relativeLuminance(hex: "#808080")
        for anchor in DeskAnchor.allCases { #expect(abs(cells[anchor]! - expected) < 0.01) }
    }

    // MARK: - Resolving

    @Test("a .madesktop plist resolves to its thumbnailPath")
    func madesktopReadsThumbnail() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let thumb = try writePNG(image(), to: dir.appendingPathComponent("thumb.png"))
        let plist = dir.appendingPathComponent("Aerial.madesktop")
        let xml = try PropertyListSerialization.data(fromPropertyList: ["thumbnailPath": thumb.path, "other": 1],
                                                     format: .xml, options: 0)
        try xml.write(to: plist)
        #expect(DeskWallpaperReader.resolve(plist)?.path == thumb.path)

        let found = DeskWallpaperReader.reading(screens: screens([Self.mainID]), url: { _ in plist }, home: dir)
        let left = try #require(found?.luminance[Self.mainID]?[.ml])
        #expect(left < 0.05)
    }

    @Test("a .madesktop with no thumbnailPath, or one that is not a plist, resolves to nothing")
    func madesktopWithoutThumbnail() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let bare = dir.appendingPathComponent("Bare.madesktop")
        try PropertyListSerialization.data(fromPropertyList: ["x": 1], format: .xml, options: 0).write(to: bare)
        let junk = dir.appendingPathComponent("Junk.madesktop")
        try Data("not a plist".utf8).write(to: junk)
        #expect(DeskWallpaperReader.resolve(bare) == nil)
        #expect(DeskWallpaperReader.resolve(junk) == nil)
    }

    @Test("a plain picture resolves to itself")
    func plainPictureResolvesToItself() {
        let url = URL(fileURLWithPath: "/System/Library/Desktop Pictures/Example.heic")
        #expect(DeskWallpaperReader.resolve(url) == url)
    }

    @Test("a HEIC holding two images reads the first")
    func heicPrimaryImage() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Dynamic.heic")
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.heic.identifier as CFString, 2, nil))
        CGImageDestinationAddImage(destination, image(width: 128, height: 64, blackFraction: 1), nil)   // all black
        CGImageDestinationAddImage(destination, image(width: 128, height: 64, blackFraction: 0), nil)   // all white
        try #require(CGImageDestinationFinalize(destination))

        let found = DeskWallpaperReader.reading(screens: screens([Self.mainID]), url: { _ in url }, home: dir)
        let cells = try #require(found?.luminance[Self.mainID])
        for anchor in DeskAnchor.allCases { #expect(cells[anchor]! < 0.1) }
    }

    // MARK: - Protected folders

    @Test("Desktop, Documents, Downloads and iCloud Drive are protected, and Pictures and the system are not")
    func protectedFolders() {
        let home = URL(fileURLWithPath: "/Users/someone")
        func protected(_ path: String) -> Bool { DeskWallpaperReader.isProtected(URL(fileURLWithPath: path), home: home) }
        #expect(protected("/Users/someone/Desktop/x.jpg"))
        #expect(protected("/Users/someone/Documents/Backgrounds/x.jpg"))
        #expect(protected("/Users/someone/Downloads/x.jpg"))
        #expect(protected("/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/x.jpg"))
        #expect(protected("/Users/someone/desktop/x.jpg"))
        #expect(protected("/Users/someone/Desktop/../Desktop/x.jpg"))
        #expect(protected("/private/Users/someone/Desktop/x.jpg"))
        #expect(!protected("/Users/someone/Pictures/x.jpg"))
        #expect(!protected("/Users/someone/DesktopPictures/x.jpg"))
        #expect(!protected("/Users/someone/Library/Application Support/x.jpg"))
        #expect(!protected("/System/Library/Desktop Pictures/x.heic"))
        #expect(!protected("/Users/other/Desktop/x.jpg"))
    }

    @Test("a wallpaper in a protected folder is not read, even when the file is a good picture")
    func protectedFoldersNotRead() throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        for name in ["Desktop", "Documents", "Downloads", "Library/Mobile Documents/com~apple~CloudDocs"] {
            let real = try writePNG(image(), to: home.appendingPathComponent(name).appendingPathComponent("real.png"))
            let absent = home.appendingPathComponent(name).appendingPathComponent("absent.jpg")
            for file in [real, absent] {
                #expect(DeskWallpaperReader.isProtected(file, home: home))
                #expect(DeskWallpaperReader.reading(screens: screens([Self.mainID]), url: { _ in file }, home: home) == nil)
            }
        }
    }

    @Test("a .madesktop whose thumbnail sits in a protected folder is not read")
    func protectedThumbnailNotRead() throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let thumb = try writePNG(image(), to: home.appendingPathComponent("Downloads/thumb.png"))
        let plist = home.appendingPathComponent("Pictures/Aerial.madesktop")
        try FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["thumbnailPath": thumb.path], format: .xml, options: 0).write(to: plist)
        #expect(DeskWallpaperReader.reading(screens: screens([Self.mainID]), url: { _ in plist }, home: home) == nil)
    }

    @Test("a picture in Pictures is read")
    func picturesFolderRead() throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = try writePNG(image(), to: home.appendingPathComponent("Pictures/wall.png"))
        #expect(!DeskWallpaperReader.isProtected(file, home: home))
        let found = DeskWallpaperReader.reading(screens: screens([Self.mainID]), url: { _ in file }, home: home)
        let cells = try #require(found?.luminance[Self.mainID])
        #expect(cells[.tl]! < 0.05)
        #expect(cells[.br]! > 0.95)
    }

    // MARK: - Failures and displays

    @Test("a missing file, a folder and a non-picture give no reading")
    func missingFileNoReading() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let text = dir.appendingPathComponent("note.png")
        try Data("not a picture".utf8).write(to: text)
        for file in [dir.appendingPathComponent("missing.png"), dir, text] {
            #expect(DeskWallpaperReader.reading(screens: screens([Self.mainID]), url: { _ in file }, home: dir) == nil)
        }
    }

    @Test("a display with no wallpaper URL is left out of the reading")
    func aDisplayWithNoURLIsAbsent() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = try writePNG(image(), to: dir.appendingPathComponent("a.png"))
        let found = DeskWallpaperReader.reading(screens: screens([Self.mainID, Self.sideID]),
                                                url: { $0 == Self.mainID ? file : nil }, home: dir)
        #expect(found?.luminance.keys.sorted() == [Self.mainID])
    }

    @Test("two displays are read on their own pictures")
    func eachDisplayReadOnItsOwn() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dark = try writePNG(image(blackFraction: 1), to: dir.appendingPathComponent("dark.png"))
        let light = try writePNG(image(blackFraction: 0), to: dir.appendingPathComponent("light.png"))
        let found = DeskWallpaperReader.reading(screens: screens([Self.mainID, Self.sideID]),
                                                url: { $0 == Self.mainID ? dark : light }, home: dir)
        #expect(try #require(found?.luminance[Self.mainID]?[.tl]) < 0.05)
        #expect(try #require(found?.luminance[Self.sideID]?[.tl]) > 0.95)
    }

    @Test("the primary display with no id is read under main, and asked for by that key")
    func idlessPrimaryReadsAsMain() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = try writePNG(image(), to: dir.appendingPathComponent("a.png"))
        var asked: [String] = []
        let found = DeskWallpaperReader.reading(screens: screens([nil]), url: { asked.append($0); return file }, home: dir)
        #expect(asked == ["main"])
        #expect(found?.luminance.keys.sorted() == ["main"])
    }

    @Test("no displays, no reading")
    func noScreensNoReading() {
        #expect(DeskWallpaperReader.reading(screens: [], url: { _ in nil }) == nil)
    }

    // MARK: - Cache

    @MainActor
    @Test("the cache reads once, then holds the reading until it is invalidated")
    func cacheHoldsUntilInvalidated() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = try writePNG(image(), to: dir.appendingPathComponent("Pictures/a.png"))
        var asks = 0
        let cache = DeskWallpaperCache(url: { _ in asks += 1; return file }, center: NotificationCenter())
        let displays = screens([Self.mainID])
        let first = try #require(cache.reading(screens: displays))
        #expect(cache.reading(screens: displays) == first)
        #expect(asks == 1)
        cache.invalidate()
        #expect(cache.reading(screens: displays) == first)
        #expect(asks == 2)
    }

    @MainActor
    @Test("the cache drops its reading when the displays change")
    func cacheDropsOnScreenChange() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = try writePNG(image(), to: dir.appendingPathComponent("Pictures/a.png"))
        var asks = 0
        let center = NotificationCenter()
        let cache = DeskWallpaperCache(url: { _ in asks += 1; return file }, center: center)
        let displays = screens([Self.mainID])
        _ = cache.reading(screens: displays)
        center.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        _ = cache.reading(screens: displays)
        #expect(asks == 2)
    }

    @MainActor
    @Test("the cache reads again for a different set of displays")
    func cacheKeyedByDisplays() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = try writePNG(image(), to: dir.appendingPathComponent("Pictures/a.png"))
        let cache = DeskWallpaperCache(url: { _ in file }, center: NotificationCenter())
        let one = try #require(cache.reading(screens: screens([Self.mainID])))
        let two = try #require(cache.reading(screens: screens([Self.mainID, Self.sideID])))
        #expect(one.luminance.count == 1)
        #expect(two.luminance.count == 2)
    }
}
