import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Why a picked image was refused. `reason` is the sentence Settings shows.
enum LauncherImageError: Error, Equatable {
    case empty, tooBig, notPNG, tooLarge, animated, unreadable, writeFailed

    var reason: String {
        switch self {
        case .empty: return "That file is empty."
        case .tooBig: return "That image is over 1 MB."
        case .notPNG: return "Choose a PNG image."
        case .tooLarge: return "That image is too large."
        case .animated: return "Choose a still PNG, not an animated one."
        case .unreadable: return "Sanduhr couldn't read that image."
        case .writeFailed: return "Sanduhr couldn't save that image."
        }
    }
}

/// The Launcher's button images (spec §4, the Mac of Windows' `LauncherImages`). A picked PNG is checked from its
/// bytes (a real PNG, at most 1 MB, a header size within 4096 px, not animated), decoded, drawn aspect-fit into a
/// transparent 512 px square, re-encoded and stored under the SHA-256 of the result: the stored file is always one
/// Sanduhr wrote, never the picked file. The folder is 0700, a file 0600, written atomically. Nothing is fetched.
struct LauncherImages {
    static let maxBytes = 1 << 20
    static let side = 512
    static let maxSourceSide = 4096
    private static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    let dir: URL
    init(dir: URL) { self.dir = dir }

    /// `~/Library/Application Support/Sanduhr/launcher`.
    static var defaultDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Sanduhr/launcher", isDirectory: true)
    }

    /// The stored name on success. On any refusal nothing is written.
    func importPNG(_ data: Data) -> Result<String, LauncherImageError> {
        if let refusal = Self.refuse(data) { return .failure(refusal) }
        guard let encoded = Self.reencode(data) else { return .failure(.unreadable) }
        let name = SHA256.hash(data: encoded).map { String(format: "%02x", $0) }.joined() + ".png"
        return write(encoded, as: name) ? .success(name) : .failure(.writeFailed)
    }

    /// The stored file for a name, or nil when the name is not a stored name or the file is absent.
    func url(for name: String) -> URL? {
        guard LauncherButton.isImageName(name) else { return nil }
        let file = dir.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// Deletes stored images by name; names that are not stored names are ignored. Never throws.
    func delete(_ names: Set<String>) {
        for name in names where LauncherButton.isImageName(name) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
        }
    }

    // MARK: checks from the bytes

    private static func refuse(_ data: Data) -> LauncherImageError? {
        if data.isEmpty { return .empty }
        if data.count > maxBytes { return .tooBig }
        let bytes = [UInt8](data.prefix(33))
        guard bytes.count >= 8, Array(bytes[0..<8]) == signature else { return .notPNG }
        // IHDR: length(4) "IHDR"(4) width(4) height(4) at offset 8.
        guard bytes.count >= 24, Array(bytes[12..<16]) == Array("IHDR".utf8) else { return .unreadable }
        let w = bigEndian(bytes, 16), h = bigEndian(bytes, 20)
        if w == 0 || h == 0 || w > UInt32(maxSourceSide) || h > UInt32(maxSourceSide) { return w == 0 || h == 0 ? .unreadable : .tooLarge }
        if hasChunkBeforeData("acTL", in: data) { return .animated }
        return nil
    }

    private static func bigEndian(_ b: [UInt8], _ at: Int) -> UInt32 {
        (UInt32(b[at]) << 24) | (UInt32(b[at + 1]) << 16) | (UInt32(b[at + 2]) << 8) | UInt32(b[at + 3])
    }

    /// Walks the chunk list up to the first IDAT; an APNG announces itself with `acTL` before it.
    private static func hasChunkBeforeData(_ type: String, in data: Data) -> Bool {
        let b = [UInt8](data)
        var i = 8
        while i + 8 <= b.count {
            let length = Int(bigEndian(b, i))
            let name = String(decoding: b[(i + 4)..<(i + 8)], as: UTF8.self)
            if name == type { return true }
            if name == "IDAT" || name == "IEND" { return false }
            let next = i + 12 + length
            if length < 0 || next <= i || next > b.count { return false }
            i = next
        }
        return false
    }

    // MARK: decode and re-encode

    private static func reencode(_ data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(src) == 1,
              CGImageSourceGetType(src) as String? == UTType.png.identifier,
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil), image.width > 0, image.height > 0 else { return nil }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        let scale = min(CGFloat(side) / CGFloat(image.width), CGFloat(side) / CGFloat(image.height))
        let w = max(1, (CGFloat(image.width) * scale).rounded()), h = max(1, (CGFloat(image.height) * scale).rounded())
        ctx.draw(image, in: CGRect(x: (CGFloat(side) - w) / 2, y: (CGFloat(side) - h) / 2, width: w, height: h))
        guard let out = ctx.makeImage() else { return nil }
        let sink = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(sink, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, out, nil)
        return CGImageDestinationFinalize(dest) ? sink as Data : nil
    }

    // MARK: private storage

    private func write(_ bytes: Data, as name: String) -> Bool {
        let fm = FileManager.default
        do { try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) } catch { return false }
        let target = dir.appendingPathComponent(name)
        if fm.fileExists(atPath: target.path) { return true }
        let temp = dir.appendingPathComponent(".\(UUID().uuidString).tmp")
        let fd = open(temp.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { return false }
        var ok = true
        bytes.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let n = Foundation.write(fd, raw.baseAddress! + offset, raw.count - offset)
                if n <= 0 { ok = false; break }
                offset += n
            }
        }
        if fsync(fd) != 0 { ok = false }
        close(fd)
        if ok, rename(temp.path, target.path) == 0 { return true }
        try? fm.removeItem(at: temp)
        return false
    }
}
