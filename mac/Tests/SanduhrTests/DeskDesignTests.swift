import Foundation
import Testing
@testable import Sanduhr

/// get_desk and propose_desk, the app's half (spec 8): the design model and its validator, the request
/// handoff, and desk-state.json. The shared fixtures (`Fixtures/desk-designs/`) are the same files the Python
/// MCP's `design_validate` is held to in `integrations/tests/test_propose_desk.py`.
@Suite("Desk design fixtures")
struct DeskDesignFixtureTests {
    static var root: String {
        Bundle.module.resourceURL!.appendingPathComponent("Fixtures/desk-designs").path
    }

    static func expected() -> [String: Any] {
        let data = FileManager.default.contents(atPath: root + "/expected.json")!
        return try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    }

    static func design(_ file: String) -> PackValue {
        TJ.parse(String(decoding: FileManager.default.contents(atPath: root + "/" + file)!, as: UTF8.self))
    }

    /// The fixture's displays as the app sees them: get_desk's shape, read back into screens (top-left origin to y up).
    static func monitors(_ all: [String: Any]) -> [DeskScreenInfo] {
        let list = all["monitors"] as! [[String: Any]]
        let mainHeight = Double(list.first { $0["primary"] as? Bool == true }?["height"] as? Int ?? 0)
        return list.map { m in
            let w = Double(m["width"] as! Int), h = Double(m["height"] as! Int)
            let left = Double(m["left"] as! Int), top = Double(m["top"] as! Int)
            return DeskScreenInfo(id: m["id"] as? String, frame: CGRect(x: left, y: mainHeight - top - h, width: w, height: h),
                                  primary: m["primary"] as? Bool ?? false, name: m["name"] as? String ?? "")
        }
    }

    @Test func theFixtureDisplaysRoundTripThroughTheExport() {
        let all = Self.expected()
        let back = DeskStateExport.monitorsJson(Self.monitors(all))
        let want = all["monitors"] as! [[String: Any]]
        #expect((back as NSArray).isEqual(to: want))
    }

    @Test func theCorpusIsAllThere() {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: Self.root)) ?? []).filter { $0 != "expected.json" }
        #expect(Set(names) == Set((Self.expected()["cases"] as! [String: Any]).keys))
        #expect(names.count >= 12)
    }

    @Test func everyDesignIsJudgedAsExpected() throws {
        let all = Self.expected()
        let installed = all["installed_fonts"] as! [String]
        let monitors = Self.monitors(all)
        let images = Set(all["launcher_images"] as? [String] ?? [])
        let cases = all["cases"] as! [String: [String: Any]]
        for (file, want) in cases.sorted(by: { $0.key < $1.key }) {
            let v = DeskDesign.validate(Self.design(file), context: DeskDesignContext(installedFonts: installed, monitors: monitors,
                                                                                  launcherImages: images))
            let detail = v.reasons.map(\.description).joined(separator: " | ")
            #expect(v.status.word == (want["status"] as! String), "\(file): status \(v.status.word): \(detail)")
            let wantReasons = (want["reasons"] as! [[String: String]]).map { DeskReason($0["field"]!, $0["message"]!) }
            #expect(v.reasons == wantReasons, "\(file): reasons \(detail)")
            let wantFonts = (want["fonts"] as! [[String: Any]]).map { MissingFont(family: $0["family"] as! String, link: $0["link"] as? String) }
            #expect(v.fonts == wantFonts, "\(file): fonts")
            if let wantDesign = want["design"] {
                let json = WidgetJson.compact(.object(try #require(v.design).toJson()))
                let got = try JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed])
                #expect((got as AnyObject).isEqual(wantDesign), "\(file): design \(json)")
            } else {
                #expect(v.design == nil, "\(file): a refusal made a design")
            }
        }
    }
}

@Suite("Desk design")
struct DeskDesignTests {
    static let now = Date(timeIntervalSince1970: 1_792_692_000)   // 2026-10-22T18:00:00Z

    private func request(id: String = "abc", at: String = "2026-10-22T18:00:00.000Z", schema: String = "1", design: String = #"{"plate":true}"#) -> Data {
        Data(#"{"schema_version":\#(schema),"id":"\#(id)","requested_at":"\#(at)","design":\#(design)}"#.utf8)
    }

    @Test func theHandoffNamesAndLimitsMatchTheServer() {
        #expect(DeskDesignHandoff.requestFile == "desk-request.json")
        #expect(DeskDesignHandoff.resultFile == "desk-result.json")
        #expect(DeskDesignHandoff.stateFile == "desk-state.json")
        #expect(DeskDesignHandoff.maxAge == 600)
        #expect(DeskDesign.maxJsonBytes == 128 * 1024)
        #expect(DeskAnswer.statuses == ["previewing", "applied", "rejected", "needs_font"])
        #expect(DeskDesign.fields == ["name", "note", "layout", "weather", "font", "ink", "plate", "shadow", "glow", "launcher"])
    }

    @Test func aGoodRequestIsAProposal() {
        let r = DeskDesignHandoff.decode(request(), now: Self.now)
        #expect(r.kind == .proposal)
        #expect(r.id == "abc")
        #expect(r.validation?.design?.plate == true)
    }

    @Test func aRequestOlderThanTenMinutesOrUnreadableIsDropped() {
        let old = request(at: "2026-10-22T17:49:00.000Z")
        #expect(DeskDesignHandoff.decode(old, now: Self.now).kind == .discard)
        #expect(DeskDesignHandoff.decode(Data("nope".utf8), now: Self.now).kind == .discard)
        #expect(DeskDesignHandoff.decode(Data(#"{"requested_at":"2026-10-22T18:00:00Z"}"#.utf8), now: Self.now).kind == .discard)
        #expect(DeskDesignHandoff.decode(Data(count: DeskDesignHandoff.maxRequestBytes + 1), now: Self.now).kind == .discard)
    }

    @Test func aRequestWithABadStampOrSchemaIsRefusedWithItsId() {
        let noDate = DeskDesignHandoff.decode(request(at: "yesterday"), now: Self.now)
        #expect(noDate.kind == .refused)
        #expect(noDate.reasons.first?.field == "requested_at")
        let schema = DeskDesignHandoff.decode(request(schema: "2"), now: Self.now)
        #expect(schema.kind == .refused)
        #expect(schema.id == "abc")
        #expect(schema.reasons.first?.field == "schema_version")
    }

    @Test func aDesignThatBreaksARuleIsRefusedAgainWithItsReasons() {
        let r = DeskDesignHandoff.decode(request(design: #"{"layout":{"clock":{"anchor":"ml","tilt":-10},"claude":{"anchor":"ml","tilt":12}}}"#), now: Self.now)
        #expect(r.kind == .refused)
        #expect(r.reasons.first?.message == "the pieces at ml share one slant; give clock and claude the same tilt")
        let windows = DeskDesignHandoff.decode(request(design: #"{"messages":{"lines":["Hi."]},"layout":{"system":{"anchor":"tr"}}}"#), now: Self.now)
        #expect(windows.kind == .refused)
        #expect(Set(windows.reasons.map(\.field)) == ["messages", "layout.system"])
    }

    @Test func aFontTheMacLacksWaitsForIt() {
        let context = DeskDesignContext(installedFonts: ["Caveat"])
        let r = DeskDesignHandoff.decode(request(design: #"{"font":{"family":"Pacifico","link":"https://example.com/p"}}"#), now: Self.now, context: context)
        #expect(r.kind == .proposal)
        #expect(r.validation?.status == .needsFont)
        #expect(r.validation?.fonts == [MissingFont(family: "Pacifico", link: "https://example.com/p")])
        let known = DeskDesignHandoff.decode(request(design: #"{"font":"caveat"}"#), now: Self.now, context: context)
        #expect(known.validation?.status == .ok)
        let unknownList = DeskDesignHandoff.decode(request(design: #"{"font":"Anything"}"#), now: Self.now)
        #expect(unknownList.validation?.status == .ok)   // the list is unknown: the rule is skipped
    }

    @Test func theResultJsonCarriesTheStatusAndItsDetailsAndNothingElse() throws {
        let answer = DeskAnswer("needs_font", reasons: [DeskReason("ink", "no")],
                                fonts: [MissingFont(family: "Caveat", link: nil)], changes: ["Ink: white to #ffaa00"])
        let data = DeskDesignHandoff.resultJson(id: "abc", answer: answer, now: Self.now)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["id"] as? String == "abc")
        #expect(root["completed_at"] as? String == "2026-10-22T18:00:00.000Z")
        let result = try #require(root["result"] as? [String: Any])
        #expect(result["status"] as? String == "needs_font")
        #expect((result["reasons"] as? [[String: String]])?.first == ["field": "ink", "message": "no"])
        #expect((result["fonts"] as? [[String: Any]])?.first?["family"] as? String == "Caveat")
        #expect(result["changes"] as? [String] == ["Ink: white to #ffaa00"])
        #expect(Set(result.keys) == ["status", "reasons", "fonts", "changes"])
        let notReady = DeskDesignHandoff.resultJson(id: "x", answer: .notReady, now: Self.now)
        let nr = try #require((try JSONSerialization.jsonObject(with: notReady) as? [String: Any])?["result"] as? [String: Any])
        #expect(nr["reason"] as? String == "not_ready")
    }

    @Test func theDesignRoundTripsThroughItsOwnJson() throws {
        let node = TJ.parse(##"{"name":"  Dusk ","ink":["#9AD7FF","fff"],"layout":{"claude":{"anchor":"tl","size":1.23,"tilt":-4,"style":"RING"}}}"##)
        let first = try #require(DeskDesign.validate(node).design)
        let again = try #require(DeskDesign.validate(.object(first.toJson())).design)
        #expect(again == first)
        #expect(first.layout?.first?.size == 1.2)
        #expect(first.layout?.first?.style == .ring)
        #expect(first.ink == ["#9ad7ff", "#ffffff"])
    }

    // MARK: - glow (2.49.0)

    private func glowDesign(_ json: String) -> (design: DeskDesign?, reasons: [DeskReason]) {
        DeskDesign.parse(TJ.parse(json))
    }

    private func glowSuite() -> UserDefaults {
        let name = "sanduhr.tests.deskglow.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    private func look(shadow: Bool = true, glow: Bool = false, strength: Double = 0.6) -> DeskDesignLook {
        DeskDesignLook(arrangement: DeskArrangement(DeskLayout.standard), font: nil, ink: "ffffff", plate: false,
                       shadow: shadow, glow: glow, glowStrength: strength)
    }

    @Test func glowParsesEachForm() {
        #expect(glowDesign(#"{"glow":false}"#).design?.glow == DeskGlow.off)
        #expect(glowDesign(#"{"glow":true}"#).design?.glow == DeskGlow.on)
        #expect(glowDesign(#"{"glow":0.8}"#).design?.glow == DeskGlow.strength(0.8))
        #expect(glowDesign(#"{"glow":0.2}"#).design?.glow == DeskGlow.strength(0.2))
        #expect(glowDesign(#"{"glow":1}"#).design?.glow == DeskGlow.strength(1))
        #expect(glowDesign(#"{}"#).design?.glow == nil)
        #expect(DeskGlow.range == 0.2...1.0)
        #expect(DeskGlow.defaultStrength == 0.6)
    }

    @Test func glowRefusesOutOfRangeAndWrongType() {
        for bad in ["0.1", "1.2", "0", "-1", #""on""#, "[]", #"{"a":1}"#] {
            let r = glowDesign(#"{"glow":\#(bad)}"#)
            #expect(r.design == nil, "glow \(bad)")
            #expect(r.reasons.map(\.field) == ["glow"], "glow \(bad)")
        }
    }

    @Test func glowWithShadowIsRefused() {
        let r = glowDesign(#"{"glow":true,"shadow":true}"#)
        #expect(r.design == nil)
        #expect(r.reasons.count == 1)
        #expect(r.reasons[0].field == "glow")
        #expect(r.reasons[0].message.contains("shadow"))
        #expect(glowDesign(#"{"glow":0.5,"shadow":true}"#).design == nil)
        // Not a clash: glow off with a shadow, glow on with the shadow off.
        #expect(glowDesign(#"{"glow":false,"shadow":true}"#).design != nil)
        #expect(glowDesign(#"{"glow":true,"shadow":false}"#).design != nil)
    }

    @Test func glowMergeTurnsShadowOff() throws {
        let on = try #require(glowDesign(#"{"glow":true}"#).design)
        let merged = DeskDesignApply.merged(look(shadow: true), on)
        #expect(merged.glow == true)
        #expect(merged.shadow == false)
        let shadowOn = try #require(glowDesign(#"{"shadow":true}"#).design)
        let back = DeskDesignApply.merged(look(shadow: false, glow: true), shadowOn)
        #expect(back.glow == false)
        #expect(back.shadow == true)
        // Off with no word about the shadow leaves the shadow alone; a design without glow changes neither.
        let off = try #require(glowDesign(#"{"glow":false}"#).design)
        let offMerged = DeskDesignApply.merged(look(shadow: false, glow: true), off)
        #expect(offMerged.glow == false)
        #expect(offMerged.shadow == false)
        let plain = try #require(glowDesign(#"{"plate":true}"#).design)
        #expect(DeskDesignApply.merged(look(shadow: false, glow: true), plain).glow == true)
        #expect(DeskDesignApply.merged(look(shadow: true), plain).shadow == true)
    }

    @Test func glowStrengthMergeKeepsStrengthForTrue() throws {
        let on = try #require(glowDesign(#"{"glow":true}"#).design)
        #expect(DeskDesignApply.merged(look(strength: 0.45), on).glowStrength == 0.45)
        let strong = try #require(glowDesign(#"{"glow":0.8}"#).design)
        let m = DeskDesignApply.merged(look(strength: 0.45), strong)
        #expect(m.glow == true)
        #expect(m.glowStrength == 0.8)
        let off = try #require(glowDesign(#"{"glow":false}"#).design)
        #expect(DeskDesignApply.merged(look(glow: true, strength: 0.45), off).glowStrength == 0.45)
    }

    @Test func glowChangeLines() {
        let a = look(shadow: false)
        #expect(DeskDesignApply.changes(from: a, to: look(shadow: false, glow: true)) == ["Neon glow: off to on"])
        #expect(DeskDesignApply.changes(from: look(shadow: false, glow: true), to: a) == ["Neon glow: on to off"])
        #expect(DeskDesignApply.changes(from: look(shadow: false, glow: true), to: look(shadow: false, glow: true, strength: 0.8))
                == ["Glow strength: 60% to 80%"])
        // The glow arriving at a new strength says both; a strength nobody can see (glow off) says nothing.
        #expect(DeskDesignApply.changes(from: a, to: look(shadow: false, glow: true, strength: 0.8))
                == ["Neon glow: off to on", "Glow strength: 60% to 80%"])
        #expect(DeskDesignApply.changes(from: a, to: look(shadow: false, strength: 0.8)).isEmpty)
        // Glow on from a shadowed Desk: the shadow line follows from the merge.
        #expect(DeskDesignApply.changes(from: look(shadow: true), to: look(shadow: false, glow: true))
                == ["Drop shadow under the text: off", "Neon glow: off to on"])
    }

    @Test func glowWritesAndPutsBack() {
        let d = glowSuite()
        let before = look(shadow: true)
        let after = look(shadow: false, glow: true, strength: 0.8)
        #expect(DeskDesignLook.read(d).glow == false)
        #expect(DeskDesignLook.read(d).glowStrength == 0.6)
        #expect(DeskDesignApply.changedKeys(after, over: before) == [DeskLook.shadowKey, DeskLook.glowKey, DeskLook.glowStrengthKey])
        #expect(DeskDesignApply.changedKeys(before, over: before).isEmpty)
        DeskDesignApply.recordBefore(after, over: before, name: "Neon", now: Self.now, in: d)
        DeskDesignApply.write(after, over: before, to: d)
        #expect(d.object(forKey: "inkGlow") as? Bool == true)
        #expect(d.object(forKey: "inkGlowStrength") as? Double == 0.8)
        #expect(DeskDesignLook.read(d).glow == true)
        #expect(DeskDesignLook.read(d).glowStrength == 0.8)
        #expect(DeskLook.keys.contains("inkGlow") && DeskLook.keys.contains("inkGlowStrength"))
        let undo = DeskDesignApply.Undo.read(d)
        #expect(undo != nil)
        undo?.putBack(in: d)
        #expect(d.object(forKey: "inkGlow") == nil)
        #expect(d.object(forKey: "inkGlowStrength") == nil)
        #expect(DeskDesignLook.read(d).glow == false)
    }

    // MARK: - The message color follows the ink (2.49)

    private func messageLook(ink: String = "ffffff", message: String = "9ad7ff") -> DeskDesignLook {
        var l = look()
        l.ink = ink
        l.messageColor = message
        return l
    }

    @Test func inkDesignSetsMessageColor() throws {
        let design = try #require(glowDesign(##"{"ink":["#7cfc9a"]}"##).design)
        let next = DeskDesignApply.merged(messageLook(), design)
        #expect(next.ink == "7cfc9a")
        #expect(next.messageColor == "7cfc9a")
        let gradient = try #require(glowDesign(##"{"ink":["#ff7e5f","#ffd08a"]}"##).design)
        #expect(DeskDesignApply.merged(messageLook(), gradient).messageColor == "ff7e5f,ffd08a")
        let noInk = try #require(glowDesign(#"{"plate":true}"#).design)
        #expect(DeskDesignApply.merged(messageLook(message: "ffd08a"), noInk).messageColor == "ffd08a")
    }

    @Test func messageColorChangeLine() throws {
        let design = try #require(glowDesign(##"{"ink":["#7cfc9a"]}"##).design)
        let lines = DeskDesignApply.changes(from: messageLook(), to: DeskDesignApply.merged(messageLook(), design))
        #expect(lines == ["Ink: #ffffff to #7cfc9a", "Message color: #9ad7ff to #7cfc9a"])
        let two = try #require(glowDesign(##"{"ink":["#ff7e5f","#ffd08a"]}"##).design)
        let gradient = DeskDesignApply.changes(from: messageLook(), to: DeskDesignApply.merged(messageLook(), two))
        #expect(gradient.last == "Message color: #9ad7ff to #ff7e5f, #ffd08a")
        // A message already in that color has nothing to say.
        let same = DeskDesignApply.changes(from: messageLook(message: "7cfc9a"), to: DeskDesignApply.merged(messageLook(message: "7cfc9a"), design))
        #expect(same == ["Ink: #ffffff to #7cfc9a"])
    }

    @Test func messageColorInSnapshot() throws {
        let d = glowSuite()
        let before = DeskDesignLook.read(d)
        #expect(before.messageColor == "9ad7ff", "absent reads as the default")
        let design = try #require(glowDesign(##"{"ink":["#7cfc9a"]}"##).design)
        let after = DeskDesignApply.merged(before, design)
        #expect(DeskDesignApply.changedKeys(after, over: before) == [DeskLook.inkKey, DeskLook.messageColorKey])
        DeskDesignApply.recordBefore(after, over: before, name: "Mint", now: Self.now, in: d)
        DeskDesignApply.write(after, over: before, to: d)
        #expect(d.object(forKey: "messageColor") as? String == "7cfc9a")
        try #require(DeskDesignApply.Undo.read(d)).putBack(in: d)
        #expect(d.object(forKey: "messageColor") == nil, "absent stays absent")
        #expect(d.object(forKey: "inkColor") == nil)

        d.set("ffd08a", forKey: "messageColor")
        let was = DeskDesignLook.read(d)
        let next = DeskDesignApply.merged(was, design)
        DeskDesignApply.recordBefore(next, over: was, name: "Mint", now: Self.now, in: d)
        DeskDesignApply.write(next, over: was, to: d)
        #expect(d.object(forKey: "messageColor") as? String == "7cfc9a")
        try #require(DeskDesignApply.Undo.read(d)).putBack(in: d)
        #expect(d.object(forKey: "messageColor") as? String == "ffd08a")
    }

    @Test func noInkNoMessageWrite() throws {
        let d = glowSuite()
        let design = try #require(glowDesign(#"{"plate":true,"layout":{"clock":{"anchor":"tr"}}}"#).design)
        let before = DeskDesignLook.read(d)
        let after = DeskDesignApply.merged(before, design)
        #expect(!DeskDesignApply.changedKeys(after, over: before).contains(DeskLook.messageColorKey))
        DeskDesignApply.write(after, over: before, to: d)
        #expect(d.object(forKey: "messageColor") == nil, "absent stays absent")
        d.set("ffd08a", forKey: "messageColor")
        let was = DeskDesignLook.read(d)
        DeskDesignApply.write(DeskDesignApply.merged(was, design), over: was, to: d)
        #expect(d.object(forKey: "messageColor") as? String == "ffd08a", "byte-identical")
        // An ink that is already the message color writes nothing either, and a default-colored message stays absent.
        let mint = try #require(glowDesign(##"{"ink":["#9ad7ff"]}"##).design)
        let fresh = glowSuite()
        let f = DeskDesignLook.read(fresh)
        DeskDesignApply.write(DeskDesignApply.merged(f, mint), over: f, to: fresh)
        #expect(fresh.object(forKey: "messageColor") == nil)
    }

    @Test func theMessageColorKeyIsTheDeskKeyAndStaysOutOfMatchDesk() {
        #expect(DeskLook.messageColorKey == "messageColor")
        #expect(!DeskLook.keys.contains(DeskLook.messageColorKey))
    }

    @Test func theGlowRoundTripsThroughItsOwnJson() throws {
        for json in [#"{"glow":false}"#, #"{"glow":true}"#, #"{"glow":0.8}"#] {
            let first = try #require(DeskDesign.validate(TJ.parse(json)).design)
            let again = try #require(DeskDesign.validate(.object(first.toJson())).design)
            #expect(again == first)
        }
        let text = WidgetJson.compact(.object(try #require(glowDesign(#"{"shadow":false,"glow":true,"plate":true}"#).design).toJson()))
        #expect(text.range(of: "\"shadow\"")!.lowerBound < text.range(of: "\"glow\"")!.lowerBound)
    }

    @Test(arguments: ["https://example.com", "https://example.com:8443/a?b#c", "HTTPS://Example.com/x"])
    func goodLinksPass(link: String) {
        #expect(DeskDesign.linkProblem(link) == nil)
    }

    @Test(arguments: [
        ("", "Enter a link."), ("http://example.com", "A link must start with https://."),
        ("https://exa mple.com", "A link has no spaces."), ("https://example.com/\"", "A link has no quotes or backslashes."),
        ("https://", "That link has no site name."), ("https://u:p@example.com", "A link has no sign-in part."),
        ("https://example.com:x", "That is not a link."),
    ])
    func badLinksAreRefusedWithWindowsWords(link: String, why: String) {
        #expect(DeskDesign.linkProblem(link) == why)
    }
}

@Suite("Desk state export")
struct DeskStateExportTests {
    private func suite() -> UserDefaults {
        let name = "sanduhr.tests.deskstate.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    private func state(_ d: UserDefaults, fonts: [String] = ["Helvetica Neue", "Caveat"]) throws -> [String: Any] {
        let data = DeskStateExport.stateJson(defaults: d, installedFonts: fonts, writerVersion: "2.37.0", fontAvailable: { _ in true })
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func theStandardDeskIsReadBack() throws {
        let s = try state(suite())
        #expect(s["schema_version"] as? Int == 1)
        #expect(s["writer_version"] as? String == "2.37.0")
        #expect(s["pieces"] as? [String] == DeskArrangement.known)
        #expect(s["anchors"] as? [String] == ["tl", "tc", "tr", "ml", "mr", "bl", "bc", "br"])
        #expect(s["shown"] as? [String] == ["message", "clock", "claude", "meetings"])
        let design = try #require(s["design"] as? [String: Any])
        #expect(design["font"] as? String == "EsteFont Pro")
        #expect(design["ink"] as? String == "#ffffff")
        #expect(design["plate"] as? Bool == false)
        #expect(design["shadow"] as? Bool == true)
        #expect(design["glow"] as? Bool == false)
        #expect(design["glow_strength"] as? Double == 0.6)
        let layout = try #require(design["layout"] as? [String: [String: Any]])
        #expect(layout["clock"]?["anchor"] as? String == "bl")
        #expect(layout["claude"]?["style"] as? String == "bar")
        #expect(layout["meters"]?["hidden"] as? Bool == true)
        #expect(layout["clock"]?["style"] == nil)
        #expect(s["message_color"] as? String == "9ad7ff")
        #expect(s["notch_text_color"] as? String == "ffffff")
    }

    @Test func layoutTiltStyleInkAndFontsFollowTheSettings() throws {
        let d = suite()
        d.set("clock:ml:1.2:-18 claude:ml:1:-18:slim meters:tr:1:0:ring", forKey: "layout")
        d.set("8f5bd6,3a63e0,33FDFF", forKey: "inkColor")
        d.set(true, forKey: "plate")
        d.set(false, forKey: "inkShadow")
        d.set(true, forKey: "inkGlow")
        d.set(0.8, forKey: "inkGlowStrength")
        d.set("Caveat", forKey: "font")
        d.set("Marker Felt", forKey: "messageFont")
        d.set("ffd08a", forKey: "messageColor")
        let s = try state(d)
        let design = try #require(s["design"] as? [String: Any])
        let layout = try #require(design["layout"] as? [String: [String: Any]])
        #expect(layout["clock"]?["tilt"] as? Int == -18)
        #expect(layout["clock"]?["size"] as? Double == 1.2)
        #expect(layout["claude"]?["style"] as? String == "slim")
        #expect(layout["meters"]?["style"] as? String == "ring")
        #expect(layout["message"]?["hidden"] as? Bool == true)
        #expect(design["ink"] as? [String] == ["#8f5bd6", "#3a63e0", "#33fdff"])
        #expect(design["plate"] as? Bool == true)
        #expect(design["shadow"] as? Bool == false)
        #expect(design["glow"] as? Bool == true)
        #expect(design["glow_strength"] as? Double == 0.8)
        #expect(design["font"] as? String == "Caveat")
        let fonts = try #require(s["fonts"] as? [String: Any])
        #expect(fonts["message"] as? String == "Marker Felt")
        #expect(fonts["installed"] as? [String] == ["Helvetica Neue", "Caveat"])
        #expect(fonts["bundled"] as? [String] == ["EsteFont Pro", "EsteFont 26"])
        #expect(s["message_color"] as? String == "ffd08a")
        #expect(s["shown"] as? [String] == ["clock", "claude", "meters"])
    }

    @Test func theLimitsAreWhatTheValidatorEnforces() throws {
        let limits = try #require(try state(suite())["limits"] as? [String: Any])
        #expect((limits["piece_tilt"] as? [String: Int]) == ["min": -20, "max": 20])
        let style = try #require(limits["piece_style"] as? [String: Any])
        #expect(style["pieces"] as? [String] == DeskMeterStyles.pieces)
        #expect(style["values"] as? [String] == ["bar", "slim", "ring", "ticks"])
        #expect(style["default"] as? String == "bar")
        #expect(limits["name_chars"] as? Int == 40)
    }

    @Test func nothingSecretOrWindowsOnlyIsInTheFile() throws {
        let d = suite()
        d.set("a long pinned message line", forKey: "message")
        let data = DeskStateExport.stateJson(defaults: d, installedFonts: [], writerVersion: "2.37.0", fontAvailable: { _ in true })
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("pinned message"))
        let s = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(s.keys) == ["schema_version", "writer_version", "design", "pieces", "anchors", "fonts", "monitors",
                                "shown", "message_color", "notch_text_color", "limits", "sprites", "launcher", "sprite_packs"])
    }

    @Test func installedFamiliesAreValidNamesOnceEachAndCapped() {
        let many = (0..<2500).map { "Family \($0)" }
        #expect(DeskStateExport.installedFamilies(many).count == DeskStateExport.maxInstalledFonts)
        #expect(DeskStateExport.installedFamilies(["Caveat", "caveat", "", "/etc/evil", "Okay Font"]) == ["Caveat", "Okay Font"])
    }

    @MainActor
    @Test func theExporterWritesOwnerOnlyAndOnlyWhenTheBytesChange() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("deskstate-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("desk-state.json")
        let d = suite()
        let exporter = DeskStateExporter(url: url, defaults: d)
        let first = exporter.writeNow()
        let second = exporter.writeNow()
        d.set("clock:tr", forKey: "layout")
        let third = exporter.writeNow()
        #expect(first && !second && third)
        let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        let s = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect((s["shown"] as? [String]) == ["clock"])
    }
}
