import Foundation
import Testing

/// Cleanup that can never take the system temp folder with it. A test once removed its temp folder's parent, which
/// was the system temp folder itself, and every suite running beside it lost its files (2dc8ca10): CI then failed a
/// different file test each run. Remove a folder by way of a parent only through `remove`, which refuses the system
/// temp folder, any folder above it and `/`, and records a failure at the caller instead of deleting.
enum TestTemp {
    /// Whether removing `url` would delete the system temp folder: `url` is that folder, a parent of it, or `/`.
    /// Symlinks are resolved on both sides, so `/var/folders/...` and `/private/var/folders/...` compare equal.
    static func isProtected(_ url: URL, temp: URL = FileManager.default.temporaryDirectory) -> Bool {
        let target = canonical(url)
        let root = canonical(temp)
        return target == "/" || target == root || root.hasPrefix(target + "/")
    }

    /// Removes `url`, as `try? FileManager.default.removeItem(at:)` does, unless `isProtected(url, temp:)`: then it
    /// removes nothing and records an issue at the caller's line. `temp` is for this file's own tests, which point it
    /// at a stand-in folder so that no test ever aims a deletion at the real temp folder.
    static func remove(_ url: URL, temp: URL = FileManager.default.temporaryDirectory,
                       sourceLocation: SourceLocation = #_sourceLocation) {
        guard !isProtected(url, temp: temp) else {
            Issue.record("Refused to remove \(url.path): it is the system temp folder or a folder above it. Remove the test's own folder instead.",
                         sourceLocation: sourceLocation)
            return
        }
        try? FileManager.default.removeItem(at: url)
    }

    private static func canonical(_ url: URL) -> String {
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}

@Suite struct TestTempGuardTests {
    @Test func theTempFolderAndEveryFolderAboveItAreProtected() {
        let temp = FileManager.default.temporaryDirectory
        #expect(TestTemp.isProtected(temp))
        #expect(TestTemp.isProtected(temp.deletingLastPathComponent()))
        #expect(TestTemp.isProtected(URL(fileURLWithPath: "/")))
        // The same folder spelled through the /var symlink, as NSTemporaryDirectory and resolved paths differ.
        #expect(TestTemp.isProtected(URL(fileURLWithPath: NSTemporaryDirectory())))
    }

    @Test func aTestsOwnFolderIsNot() {
        let temp = FileManager.default.temporaryDirectory
        let own = temp.appendingPathComponent("guard-\(UUID().uuidString)")
        #expect(!TestTemp.isProtected(own))
        #expect(!TestTemp.isProtected(own.appendingPathComponent("launcher")))
        // A sibling whose name starts like the temp folder's is not above it.
        #expect(!TestTemp.isProtected(URL(fileURLWithPath: temp.path + "-other")))
    }

    /// Deletion is only ever tried inside a stand-in: `box` plays the machine, `box/var/T` the temp folder.
    @Test func removeRefusesTheStandInTempAndItsParentsAndRemovesAFolderBelowIt() throws {
        let box = FileManager.default.temporaryDirectory.appendingPathComponent("guard-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: box) }
        let fakeTemp = box.appendingPathComponent("var/T")
        let own = fakeTemp.appendingPathComponent("test-1/launcher")
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        withKnownIssue { TestTemp.remove(fakeTemp, temp: fakeTemp) }
        withKnownIssue { TestTemp.remove(fakeTemp.deletingLastPathComponent(), temp: fakeTemp) }
        #expect(FileManager.default.fileExists(atPath: own.path))
        TestTemp.remove(own.deletingLastPathComponent(), temp: fakeTemp)
        #expect(!FileManager.default.fileExists(atPath: own.deletingLastPathComponent().path))
        #expect(FileManager.default.fileExists(atPath: fakeTemp.path))
    }

    /// The bug's shape, caught before it runs: a raw `removeItem` given a parent folder or the temp folder itself.
    /// Such a cleanup goes through `TestTemp.remove`, which checks the folder at run time.
    @Test func noTestRemovesAParentOrTheTempFolderDirectly() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let files = try FileManager.default.contentsOfDirectory(at: tests, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "TestTempGuard.swift" }
        #expect(files.count > 100, "the test folder was not found at \(tests.path)")
        let risky = ["deletingLastPathComponent", "NSTemporaryDirectory()", "temporaryDirectory"]
        var hits: [String] = []
        for file in files {
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where line.contains("removeItem(") && risky.contains(where: line.contains) {
                hits.append("\(file.lastPathComponent):\(i + 1)")
            }
        }
        #expect(hits.isEmpty, "Remove a parent or temp folder through TestTemp.remove, not removeItem: \(hits.joined(separator: ", "))")
    }
}
