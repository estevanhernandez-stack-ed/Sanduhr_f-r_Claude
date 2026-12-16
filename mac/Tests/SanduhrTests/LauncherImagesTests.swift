import AppKit
import CryptoKit
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Sanduhr

@Suite("Launcher images") struct LauncherImagesTests {
    static func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("launcher-images-\(UUID().uuidString)")
    }

    static func makePNG(width: Int, height: Int) -> Data {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.8, green: 0.2, blue: 0.3, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
        CGImageDestinationFinalize(dest)
        return data as Data
    }

    static func crc32(_ bytes: [UInt8]) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for b in bytes {
            c ^= UInt32(b)
            for _ in 0..<8 { c = (c & 1) != 0 ? (c >> 1) ^ 0xEDB8_8320 : c >> 1 }
        }
        return ~c
    }

    static func chunk(_ type: String, _ body: [UInt8]) -> [UInt8] {
        func be(_ n: UInt32) -> [UInt8] { [UInt8(n >> 24), UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)] }
        let t = Array(type.utf8)
        return be(UInt32(body.count)) + t + body + be(crc32(t + body))
    }

    static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    /// A header-only PNG claiming a size; enough for the size gate, never decoded.
    static func headerOnly(width: UInt32, height: UInt32) -> Data {
        func be(_ n: UInt32) -> [UInt8] { [UInt8(n >> 24), UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)] }
        let ihdr = be(width) + be(height) + [8, 6, 0, 0, 0]
        return Data(signature + chunk("IHDR", ihdr))
    }

    /// A real PNG with an `acTL` chunk spliced in after IHDR: an animated PNG.
    static func animated(_ png: Data) -> Data {
        let bytes = [UInt8](png)
        let ihdrEnd = 8 + 4 + 4 + 13 + 4
        let actl = chunk("acTL", [0, 0, 0, 2, 0, 0, 0, 0])
        return Data(Array(bytes[..<ihdrEnd]) + actl + Array(bytes[ihdrEnd...]))
    }

    static func listing(_ dir: URL) -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] }

    @Test func imageImportRefusals() throws {
        let dir = Self.tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let images = LauncherImages(dir: dir)
        let png = Self.makePNG(width: 32, height: 32)
        let jpeg: Data = {
            let ctxPNG = NSBitmapImageRep(data: png)!
            return ctxPNG.representation(using: .jpeg, properties: [:])!
        }()
        let cases: [(String, Data)] = [
            ("empty", Data()),
            ("over 1 MB", Data(repeating: 0, count: LauncherImages.maxBytes + 1)),
            ("jpeg renamed png", jpeg),
            ("20000 px", Self.headerOnly(width: 20000, height: 20000)),
            ("animated", Self.animated(png)),
            ("garbage with a png signature", Data(Self.signature + [1, 2, 3])),
        ]
        for (name, data) in cases {
            let result = images.importPNG(data)
            if case .success = result { Issue.record("\(name) was accepted") }
        }
        #expect(Self.listing(dir).isEmpty)
        // the over-size case is a size refusal, not a decode failure
        if case .failure(let e) = images.importPNG(Data(repeating: 0, count: LauncherImages.maxBytes + 1)) { #expect(e == .tooBig) }
        if case .failure(let e) = images.importPNG(Self.headerOnly(width: 20000, height: 20000)) { #expect(e == .tooLarge) }
        if case .failure(let e) = images.importPNG(Self.animated(png)) { #expect(e == .animated) }
        if case .failure(let e) = images.importPNG(jpeg) { #expect(e == .notPNG) }
        if case .failure(let e) = images.importPNG(Data()) { #expect(e == .empty) }
        #expect(!LauncherImageError.tooBig.reason.isEmpty)
    }

    @Test func importedImageIs512AndNamedByHash() throws {
        let dir = Self.tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let images = LauncherImages(dir: dir)
        let png = Self.makePNG(width: 100, height: 50)
        guard case .success(let a) = images.importPNG(png), case .success(let b) = images.importPNG(png) else {
            Issue.record("import failed"); return
        }
        #expect(a == b)
        #expect(LauncherButton.isImageName(a))
        let url = try #require(images.url(for: a))
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        #expect(a == digest + ".png")
        let src = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any])
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 512)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == 512)
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        #expect(Self.listing(dir) == [a])   // no temp file left behind
    }

    @Test func folderIsCreatedPrivate() throws {
        let dir = Self.tempDir().appendingPathComponent("launcher"); defer { try? FileManager.default.removeItem(at: dir.deletingLastPathComponent()) }
        let images = LauncherImages(dir: dir)
        guard case .success = images.importPNG(Self.makePNG(width: 8, height: 8)) else { Issue.record("import failed"); return }
        let attrs = try FileManager.default.attributesOfItem(atPath: dir.path)
        #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o700)
    }

    @Test func urlAndDeleteOnlyTouchStoredNames() throws {
        // Removes `dir` itself: its parent is the system temp folder, and deleting that took every running suite's files.
        let dir = Self.tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let images = LauncherImages(dir: dir)
        guard case .success(let name) = images.importPNG(Self.makePNG(width: 8, height: 8)) else { Issue.record("import failed"); return }
        let keep = dir.appendingPathComponent("notes.txt")
        try Data("x".utf8).write(to: keep)
        #expect(images.url(for: "../\(name)") == nil)
        #expect(images.url(for: "notes.txt") == nil)
        #expect(images.url(for: String(repeating: "a", count: 20) + ".png") == nil)   // well-formed but absent
        images.delete(["notes.txt", "../x.png", name])
        #expect(images.url(for: name) == nil)
        #expect(FileManager.default.fileExists(atPath: keep.path))
    }
}
