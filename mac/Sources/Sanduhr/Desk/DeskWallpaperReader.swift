import AppKit
import CoreGraphics
import Foundation
import ImageIO

/// Reads how bright the wallpaper is under each Desk anchor (spec 4), so a ready-made look can pick an ink that
/// reads. In memory only: the picture is decoded at about 48 pixels and never written anywhere.
///
/// A picture under Desktop, Documents, Downloads or iCloud Drive is never opened, because opening it can raise a
/// macOS folder-access prompt, and a prompt in the first minute is worse than a plain card. The check is on the
/// path string alone.
enum DeskWallpaperReader {
    /// The longest side of the decoded thumbnail, in pixels.
    static let thumbnailSize = 48

    /// The most pixels on a side `cells(of:)` weighs; a larger image is scaled down to this first.
    private static let cellSideLimit = 96

    /// The reading for the given displays. `url` maps a reading key (a display's id, or "main" for the primary
    /// display when it has none) to its wallpaper file. A display with no file, a protected one or one that will
    /// not decode is left out; nil when no display could be read. `home` is whose protected folders to avoid.
    static func reading(screens: [DeskScreenInfo], url: (String) -> URL?,
                        home: URL = FileManager.default.homeDirectoryForCurrentUser) -> DeskWallpaperReading? {
        let main = DeskScreens.main(screens)
        var luminance: [String: [DeskAnchor: Double]] = [:]
        for screen in screens {
            guard let key = screen.id ?? (screen == main ? "main" : nil), luminance[key] == nil,
                  let file = url(key), !isProtected(file, home: home),
                  let picture = resolve(file), !isProtected(picture, home: home),
                  let image = thumbnail(of: picture) else { continue }
            luminance[key] = cells(of: image)
        }
        return luminance.isEmpty ? nil : DeskWallpaperReading(luminance: luminance)
    }

    /// The mean relative luminance (WCAG, 0 to 1) of the third-by-third cell each anchor sits in: the picture is
    /// split in thirds both ways; the middle row gives `ml` and `mr` their side cells, the center column gives
    /// `tc` and `bc` their top and bottom ones. Every anchor is present.
    static func cells(of image: CGImage) -> [DeskAnchor: Double] {
        guard let (width, height, pixels) = pixels(of: image) else { return Dictionary(uniqueKeysWithValues: DeskAnchor.allCases.map { ($0, 0) }) }
        var sum = [Double](repeating: 0, count: 9)
        var count = [Double](repeating: 0, count: 9)
        for y in 0..<height {
            let row = min(2, y * 3 / height)
            for x in 0..<width {
                let column = min(2, x * 3 / width)
                let i = (y * width + x) * 4
                let l = DeskLookFit.relativeLuminance(red: Double(pixels[i]) / 255, green: Double(pixels[i + 1]) / 255,
                                                      blue: Double(pixels[i + 2]) / 255)
                sum[row * 3 + column] += l
                count[row * 3 + column] += 1
            }
        }
        func mean(_ row: Int, _ column: Int) -> Double {
            let n = count[row * 3 + column]
            return n > 0 ? sum[row * 3 + column] / n : 0
        }
        var cells: [DeskAnchor: Double] = [:]
        for anchor in DeskAnchor.allCases {
            let row: Int, column: Int
            switch anchor {
            case .tl: (row, column) = (0, 0)
            case .tc: (row, column) = (0, 1)
            case .tr: (row, column) = (0, 2)
            case .ml: (row, column) = (1, 0)
            case .mr: (row, column) = (1, 2)
            case .bl: (row, column) = (2, 0)
            case .bc: (row, column) = (2, 1)
            case .br: (row, column) = (2, 2)
            }
            cells[anchor] = mean(row, column)
        }
        return cells
    }

    /// The picture a wallpaper URL stands for. A `.madesktop` (macOS's dynamic and aerial wallpapers) is a plist
    /// whose `thumbnailPath` names the picture to read; anything else is itself. Nil for an unreadable plist, one
    /// with no thumbnail path, or a path that is not a file URL.
    static func resolve(_ url: URL) -> URL? {
        guard url.isFileURL else { return nil }
        guard url.pathExtension.lowercased() == "madesktop" else { return url }
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let path = plist["thumbnailPath"] as? String, !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path)
    }

    /// Whether `url` sits under one of the folders macOS guards with a prompt: Desktop, Documents, Downloads and
    /// iCloud Drive (`Library/Mobile Documents`) in `home`. Decided on the path string alone, case-insensitively
    /// (the usual volume is), with a leading `/private` ignored; the file is never touched.
    static func isProtected(_ url: URL, home: URL) -> Bool {
        let path = comparable(url)
        let base = comparable(home)
        return ["Desktop", "Documents", "Downloads", "Library/Mobile Documents"].contains { folder in
            let guarded = base + "/" + folder.lowercased()
            return path == guarded || path.hasPrefix(guarded + "/")
        }
    }

    // MARK: - Private

    private static func comparable(_ url: URL) -> String {
        var path = url.standardizedFileURL.path.lowercased()
        if path.hasPrefix("/private/") { path = String(path.dropFirst("/private".count)) }
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }

    /// The first image of the file at about `thumbnailSize` pixels, created even when the file holds a thumbnail.
    private static func thumbnail(of url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// The image as opaque sRGB RGBA bytes, scaled down when a side passes `cellSideLimit`.
    private static func pixels(of image: CGImage) -> (width: Int, height: Int, bytes: [UInt8])? {
        let scale = min(1, Double(cellSideLimit) / Double(max(image.width, image.height, 1)))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? (width, height, bytes) : nil
    }
}

/// Holds the last wallpaper reading so a card or a look being fitted does not decode the picture again. Drops it
/// when the displays change; Settings drops it too when the Desk Layout page appears (the wallpaper may have
/// changed since). In memory only.
@MainActor
final class DeskWallpaperCache {
    static let shared = DeskWallpaperCache()

    private let url: (String) -> URL?
    private var held: (screens: [DeskScreenInfo], reading: DeskWallpaperReading)?
    private var observer: NSObjectProtocol?

    /// The app's cache: `NSWorkspace.shared.desktopImageURL(for:)` for the screen a reading key stands for, and a
    /// drop on `NSApplication.didChangeScreenParametersNotification`.
    convenience init() {
        self.init(url: DeskWallpaperCache.workspaceURL, center: .default)
    }

    init(url: @escaping (String) -> URL?, center: NotificationCenter) {
        self.url = url
        observer = center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                      queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.invalidate() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// The reading for these displays: the held one when it was made for the same displays, else a fresh read
    /// (held when it found something). Nil when no display could be read.
    func reading(screens: [DeskScreenInfo]) -> DeskWallpaperReading? {
        if let held, held.screens == screens { return held.reading }
        guard let reading = DeskWallpaperReader.reading(screens: screens, url: url) else {
            held = nil
            return nil
        }
        held = (screens, reading)
        return reading
    }

    /// Forget the held reading; the next ask reads the wallpaper again.
    func invalidate() {
        held = nil
    }

    /// The wallpaper file of the display a reading key names: "main" is the menu bar display.
    private static func workspaceURL(_ key: String) -> URL? {
        let screen = key == "main"
            ? NSScreen.screens.first
            : NSScreen.screens.first { DeskScreens.id(of: $0)?.caseInsensitiveCompare(key) == .orderedSame }
        return screen.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
    }
}
