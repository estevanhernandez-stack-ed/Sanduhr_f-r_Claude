import Foundation
import Testing
@testable import Sanduhr

/// Streamer mode's reach inventory, ported in spirit from Windows' `StreamerReachTests`: every line
/// in `mac/Sources` that reads an identifying name (an account label, a project, a folder path, a
/// meeting or watcher title, a skill, a weather place, the text of a notification) carries a
/// `// streamer: <id> — <why>` marker saying what becomes of it, so a new reader fails CI until it
/// is masked or marked.
///
/// The marker is on the line, or on a comment-only line within the four lines above it. Ids:
/// `masked` (goes through the mask, or reads text already masked upstream), `key` (a name used as
/// a key, count, write or comparison, never shown), `notname` (not an identifying value, or text
/// the person is typing), `export` (a file the person asked for keeps real names), `demo` (demo
/// mode's made-up samples).
///
/// It cannot pass vacuously: a floor on the scan, a pinned count per id, and synthetic sources for
/// every shape run through the same code.
///
/// A second test pins the other half of Review Focus 2: a builder that takes `mask:` with a default
/// of `.off` (so its own tests need no main actor) is only correct when every real caller passes
/// the shared mask, so each caller is read for it.
@Suite("StreamerReach")
struct StreamerReachTests {
    // MARK: the scan

    /// Account labels and seats, as read at a call site.
    static let accounts =
        #"(?<!AccountDisplay\.label\()(?<![\w.])(?:seat|s|state|record|item|owner|account)\??\.label\b"#
        + #"|ForEach\([^\n]*accountLabels|\baccountLabels\.joined|\bSeatPreferences\.label\b"#
    /// Projects and folders: the project readers, a working directory, a Claude Code folder's display.
    static let projects =
        #"CCProjectName\.displayName|\.projectName\b|\.projectText\b|\.cwd\b|\.display\(home:(?![^\n]*\bmask:)"#
    /// Meetings, watchers, weather places. A weather nickname is the person's own words and stays real.
    static let titles =
        #"(?<![\w])(?:meeting|watcher|w)\.title\b|\bplace\??\.label\b"#
    /// Skills, as the usage readers hold them.
    static let skills = #"\bbySkill\b|\boverview\.skills\b"#
    /// A notification's content, the text a banner shows.
    static let notifications = #"UNMutableNotificationContent\(\)"#
    /// The Mac user's own name.
    static let people = #"\bNSUserName\(\)|\bNSFullUserName\(\)"#

    static let shapes = [accounts, projects, titles, skills, notifications, people]

    static let producer = try! NSRegularExpression(pattern: shapes.map { "(?:" + $0 + ")" }.joined(separator: "|"))
    static let marker = try! NSRegularExpression(
        pattern: #"//\s*streamer:\s*(masked|key|notname|export|demo)(?:\s+(?:—|-)\s+(\S.*?))?\s*$"#)

    static let ids = ["masked", "key", "notname", "export", "demo"]

    /// Files that are the mask itself or its storage: they call the name readers because that is
    /// what they are. Their own suites pin them.
    static let maskFiles: Set<String> = ["StreamerMask.swift", "StreamerMode.swift", "StreamerFile.swift", "Codenames.swift"]

    /// The usage pipeline: it reads Claude Code's logs and writes the vault with real names, and
    /// streamer mode never changes what is stored (display-time masking only). It draws nothing:
    /// `theUsagePipelineDrawsNothing` pins that, so a name it reads reaches a screen only through
    /// a view, and a view's reader is in the scan.
    static let pipelineFiles: Set<String> = ["VaultIngester.swift", "VaultModels.swift", "VaultReader.swift", "CCLogReader.swift"]

    struct Site: Equatable {
        var file: String
        var line: Int
        var id: String?
        var reason: String?
        var text: String
    }

    static var sourcesRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/Sanduhr")
    }

    /// Every Swift file under `Sources/Sanduhr` with its path relative to it. `Debug/` is the smoke
    /// harness: its snapshots go to a file the developer reads, never to a screen.
    static func sourceFiles() -> [(rel: String, url: URL)] {
        let root = sourcesRoot
        let urls = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        return urls.compactMap { url in
            let rel = String(url.path.dropFirst(root.path.count + 1))
            if rel.hasPrefix("Debug/") || maskFiles.contains(url.lastPathComponent)
                || pipelineFiles.contains(url.lastPathComponent) { return nil }
            return (rel, url)
        }.sorted { $0.rel < $1.rel }
    }

    static func lines(_ url: URL) -> [String] {
        ((try? String(contentsOf: url, encoding: .utf8)) ?? "")
            .components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
    }

    static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    static func markerIn(_ line: String) -> (id: String, reason: String?)? {
        guard let at = line.range(of: "// streamer:") else { return nil }
        let tail = String(line[at.lowerBound...])
        let ns = tail as NSString
        guard let m = marker.firstMatch(in: tail, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let reason = m.range(at: 2).location == NSNotFound ? nil : ns.substring(with: m.range(at: 2))
        return (ns.substring(with: m.range(at: 1)), reason)
    }

    /// The marker for line `i`: on the line itself, or on a comment-only line within four lines above.
    static func markerFor(_ lines: [String], _ i: Int) -> (id: String, reason: String?)? {
        if let own = markerIn(lines[i]) { return own }
        var j = i - 1
        while j >= 0, i - j <= 4, lines[j].trimmingCharacters(in: .whitespaces).hasPrefix("//") {
            if let m = markerIn(lines[j]) { return m }
            j -= 1
        }
        return nil
    }

    /// The scan of one file's lines; split out so a synthetic file runs through the same code. A
    /// line's own marker is cut before the shapes look, so a reason that quotes a shape is no site.
    static func scanLines(_ rel: String, _ lines: [String]) -> [Site] {
        var sites: [Site] = []
        for (i, raw) in lines.enumerated() {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("//") || trimmed.hasPrefix("*") { continue }
            let body = raw.range(of: "// streamer:").map { String(raw[..<$0.lowerBound]) } ?? raw
            guard matches(producer, body) else { continue }
            let found = markerFor(lines, i)
            sites.append(Site(file: rel, line: i + 1, id: found?.id, reason: found?.reason, text: trimmed))
        }
        return sites
    }

    static func scan() -> [Site] {
        sourceFiles().flatMap { scanLines($0.rel, lines($0.url)) }
    }

    static func unmarked(_ sites: [Site]) -> [String] {
        sites.filter { $0.id == nil }.map { "\($0.file):\($0.line)  \($0.text.prefix(140))" }
    }

    // MARK: the tests

    @Test func everyNameReaderIsMaskedOrMarked() {
        let sites = Self.scan()
        #expect(Self.sourceFiles().count > 100)
        #expect(sites.count >= 60, "the scan found \(sites.count) sites: a shape stopped matching")
        let open = Self.unmarked(sites)
        #expect(open.isEmpty, Comment(rawValue: "Mask it, or add `// streamer: masked|key|notname|export|demo — <why>`:\n" + open.joined(separator: "\n")))
    }

    @Test func everyMarkerGivesAReasonAReviewerCanCheck() {
        let bare = Self.scan().filter { $0.id != nil && ($0.reason?.count ?? 0) < 8 }
        #expect(bare.isEmpty, "\(bare.map { "\($0.file):\($0.line)" })")
    }

    @Test func everyKindOfMarkerIsInUse() {
        let used = Set(Self.scan().compactMap(\.id))
        // `export` and `demo` sit on lines no shape reaches, so count them over the files themselves.
        var all = used
        for f in Self.sourceFiles() {
            for l in Self.lines(f.url) { if let m = Self.markerIn(l) { all.insert(m.id) } }
        }
        #expect(all == Set(Self.ids), "ids in use: \(all.sorted())")
    }

    // MARK: the scan finds what it claims to

    @Test func theShapesFindEachKindOfReader() {
        let samples: [(String, String)] = [
            ("account label", "Text(seat.label)"),
            ("account list", "ForEach(vm.accountLabels, id: \\.self) { Text($0) }"),
            ("project name", "let name = CCProjectName.displayName(cwd)"),
            ("session project", "Text(row.projectText)"),
            ("working directory", "if let c = s.cwd { lines.append(c) }"),
            ("folder display", "let t = folder.display(home: home)"),
            ("meeting title", "Text(meeting.title)"),
            ("watcher title", "Text(watcher.title)"),
            ("weather place", "let p = saved.place?.label"),
            ("skills", "for (s, v) in day.bySkill { }"),
            ("notification", "let content = UNMutableNotificationContent()"),
            ("user name", "let u = NSUserName()"),
        ]
        for (what, code) in samples {
            let sites = Self.scanLines("Synthetic.swift", [code])
            #expect(sites.count == 1 && sites[0].id == nil, "\(what) should be one unmarked site: \(code)")
        }
    }

    @Test func aMarkerOnTheLineOrOnTheCommentsAboveCoversIt() {
        let own = Self.scanLines("S.swift", ["Text(seat.label) // streamer: masked — the account row goes through the mask"])
        #expect(own.first?.id == "masked")
        let above = Self.scanLines("S.swift", ["    // streamer: notname — a made-up demo name", "    // second comment line", "    Text(seat.label)"])
        #expect(above.first?.id == "notname")
        let far = Self.scanLines("S.swift", ["// streamer: key — x is far above", "let a = 1", "Text(seat.label)"])
        #expect(far.first?.id == nil)
        let code = Self.scanLines("S.swift", ["let a = foo() // streamer: key — belongs to the line above", "Text(seat.label)"])
        #expect(code.first?.id == nil)
    }

    @Test func aReasonThatQuotesAShapeIsNoSiteAndCommentsAreSkipped() {
        let sites = Self.scanLines("S.swift", [
            "let n = 1 // streamer: key — reads seat.label only to count",
            "/// seat.label is shown through the mask",
            "// activeAccount",
        ])
        #expect(sites.isEmpty)
    }

    @Test func aMarkerNeedsAKnownIdAndAReason() {
        #expect(Self.markerIn("x // streamer: masked — why") != nil)
        #expect(Self.markerIn("x // streamer: whatever — why") == nil)
        #expect(Self.markerIn("x // streamer: key")?.reason == nil)
    }

    @Test func theUsagePipelineDrawsNothing() throws {
        for name in Self.pipelineFiles.sorted() {
            let url = try #require(FileManager.default.enumerator(at: Self.sourcesRoot, includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL }.first { $0.lastPathComponent == name })
            let text = Self.lines(url).joined(separator: "\n")
            #expect(!text.contains("import SwiftUI") && !text.contains("import AppKit") && !text.contains("UserNotifications"),
                    "\(name) reads real names, so it must draw nothing")
        }
    }

    // MARK: callers pass the shared mask

    /// A builder that takes the mask with a default of `.off`, and how its callers read.
    struct Builder {
        var name: String
        /// The call, as the scan finds it at a call site.
        var call: NSRegularExpression
    }

    /// Every builder with a `mask: StreamerMask = .off` parameter in `Sources`. A new one fails
    /// `everyDefaultOffBuilderIsListed` until it is added here.
    static let builders: [Builder] = [
        Builder(name: "ExpiredAccountNotice.title", call: re(#"ExpiredAccountNotice\.title\("#)),
        Builder(name: "Notifier.accountExpired", call: re(#"\.accountExpired\("#)),
        Builder(name: "SanduhrMenu.accounts", call: re(#"SanduhrMenu\.accounts\("#)),
        Builder(name: "UsageLedger.detail", call: re(#"UsageLedger\.detail\("#)),
        Builder(name: "BandFile.carried", call: re(#"BandFile\.carried\("#)),
        Builder(name: "Folder.display", call: re(#"\.display\(home:"#)),
    ]

    static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }

    /// The text of a call from its opening parenthesis to the matching one (or the file's end).
    static func callText(_ lines: [String], from i: Int, at column: Int) -> String {
        var depth = 0
        var out = ""
        var started = false
        var row = i
        var col = column
        while row < lines.count {
            let chars = Array(lines[row])
            while col < chars.count {
                let c = chars[col]
                out.append(c)
                if c == "(" { depth += 1; started = true }
                if c == ")" { depth -= 1 }
                if started && depth == 0 { return out }
                col += 1
            }
            out.append("\n")
            row += 1
            col = 0
        }
        return out
    }

    /// Whether a call hands over a mask that is not the default: `mask: <something>` where the
    /// something is not `.off`.
    static func passesAMask(_ call: String) -> Bool {
        call.range(of: #"\bmask:\s*(?!\.off\b)\S"#, options: .regularExpression) != nil
    }

    /// Every call to a default-off builder in the sources: file, line and the call text. The
    /// builder's own `func` line is not a call.
    static func calls(of builder: Builder) -> [(site: String, text: String, id: String?)] {
        var out: [(String, String, String?)] = []
        for f in sourceFiles() {
            let ls = lines(f.url)
            for (i, line) in ls.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                let ns = line as NSString
                for m in builder.call.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                    let open = m.range.location + (ns.substring(with: m.range) as NSString).range(of: "(").location
                    out.append(("\(f.rel):\(i + 1)", callText(ls, from: i, at: open), markerFor(ls, i)?.id))
                }
            }
        }
        return out
    }

    @Test func everyRealCallerOfADefaultOffBuilderPassesAMask() {
        var failures: [String] = []
        var total = 0
        for b in Self.builders {
            let found = Self.calls(of: b)
            total += found.count
            #expect(!found.isEmpty, "\(b.name) has no caller: is the call shape stale?")
            // A `key` marker says the text this call builds is stored or passed on, and masked where it is drawn.
            for c in found where !Self.passesAMask(c.text) && c.id != "key" {
                failures.append("\(c.site): \(b.name) leaves the mask at its default")
            }
        }
        #expect(total >= 6)
        #expect(failures.isEmpty, Comment(rawValue: "Pass StreamerMode.shared.mask (or the view's observed streamer.mask), or mark the call `// streamer: key — <where it is masked>`:\n" + failures.joined(separator: "\n")))
    }

    @Test func theRealCallersPassTheSharedMaskNotAnInventedOne() {
        // `.off` and a hand-built `StreamerMask(` hide the switch from the person who flipped it.
        var failures: [String] = []
        for b in Self.builders {
            for c in Self.calls(of: b) where c.text.contains("mask: .off") || c.text.contains("StreamerMask(") {
                failures.append("\(c.site): \(b.name)")
            }
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    @Test func everyDefaultOffBuilderIsListed() {
        var declared = 0
        for f in Self.sourceFiles() {
            for l in Self.lines(f.url) where l.contains(" mask: StreamerMask = .off") { declared += 1 }
        }
        #expect(declared == Self.builders.count, "\(declared) default-off builders in Sources, \(Self.builders.count) listed")
    }

    @Test func theCallScanTellsADefaultFromAPassedMask() {
        #expect(Self.passesAMask("title(label, mask: streamer.mask)"))
        #expect(Self.passesAMask("title(label, mask: StreamerMode.shared.mask)"))
        #expect(!Self.passesAMask("title(label)"))
        #expect(!Self.passesAMask("title(label, mask: .off)"))
        let text = Self.callText(["foo(a,", "    mask: m)", "bar()"], from: 0, at: 3)
        #expect(Self.passesAMask(text) && !text.contains("bar"))
    }

    // MARK: quit

    @Test func theAppSavesTheCodenameBookAtQuit() throws {
        let file = Self.sourcesRoot.appendingPathComponent("AppDelegate.swift")
        let text = Self.lines(file).joined(separator: "\n")
        let start = try #require(text.range(of: "func applicationWillTerminate"))
        let body = String(text[start.lowerBound...].prefix(700))
        #expect(body.contains("StreamerMode.shared.flush()"), "applicationWillTerminate must flush the codename book")
    }
}
