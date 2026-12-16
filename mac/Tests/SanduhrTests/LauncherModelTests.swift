import Foundation
import Testing
@testable import Sanduhr

@Suite("Launcher model") struct LauncherModelTests {
    static let img = String(repeating: "ab", count: 16) + ".png"

    @Test func bundleIDShape() {
        #expect(LauncherTarget.validateBundleID("com.google.Chrome") == nil)
        for bad in ["Chrome", "com..x", "/Applications/X.app", "com.x y", "com.x\"", "file://x", ".com.x", String(repeating: "a.", count: 128)] {
            #expect(LauncherTarget.validateBundleID(bad) != nil, "\(bad)")
        }
    }

    @Test func linkRulesMatchWindows() {
        #expect(LauncherTarget.validateLink("http://x.test") != nil)
        #expect(LauncherTarget.validateLink("https://x.test/a") == nil)
        #expect(LauncherTarget.linkHost("https://www.x.test/a") == "x.test")
        #expect(LauncherTarget.linkHost("http://x.test") == "")
    }

    @Test func roundTripKeepsEveryField() {
        let model = LauncherModel(orientation: .column, buttons: [
            LauncherButton(kind: .app, macTarget: "com.x.one"),
            LauncherButton(kind: .app, target: "Vendor.App_abc!App", macTarget: "com.x.two", image: Self.img, label: "Two", glow: "#aabbcc"),
            LauncherButton(kind: .link, target: "https://x.test/a", label: "Site"),
            LauncherButton(kind: .app, macTarget: "com.x.three", sprite: "hourglass", behavior: .alive, runsAway: true, catchLevel: 5),
            LauncherButton(kind: .app, macTarget: "com.x.four", sprite: "hourglass", behavior: .active, runsAway: true),
        ])
        #expect(LauncherModel.parse(model.json()) == model)
        let data = try! JSONSerialization.data(withJSONObject: model.json())
        #expect(LauncherModel.parse(try! JSONSerialization.jsonObject(with: data)) == model)
    }

    @Test func parseDropsBadEntriesAndCapsAtEight() {
        var entries: [[String: Any]] = (0..<10).map { ["kind": "app", "mac_target": "com.x.n\($0)"] }
        entries[2] = ["kind": "app"]
        entries[5] = ["kind": "link", "target": "http://x.test"]
        let m = LauncherModel.parse(["orientation": "row", "buttons": entries])
        #expect(m.buttons.count == 8)
        #expect(m.buttons.map(\.macTarget) == ["com.x.n0", "com.x.n1", "com.x.n3", "com.x.n4", "com.x.n6", "com.x.n7", "com.x.n8", "com.x.n9"])
        #expect(LauncherModel.parse("nope") == .empty)
        #expect(LauncherModel.parse(nil) == .empty)
    }

    @Test func sharedFormatRules() {
        #expect(LauncherFormat.check(button: ["kind": "app"], field: "b").1.count == 1)
        #expect(LauncherFormat.check(button: ["kind": "link", "target": "https://x.test", "mac_target": "com.x.y"], field: "b").1.count == 1)
        #expect(LauncherFormat.check(button: ["kind": "app", "mac_target": "com.x.y", "behavior": "alive"], field: "b").1.count == 1)
        #expect(LauncherFormat.check(button: ["kind": "app", "mac_target": "com.x.y", "sprite": "hourglass", "catch": 4], field: "b").1.count == 1)
        #expect(LauncherFormat.check(button: ["kind": "app", "mac_target": "com.x.y", "sprite": "hourglass", "runs_away": true, "catch": 6], field: "b").1.count == 1)
        #expect(LauncherFormat.check(button: ["kind": "app", "target": "Microsoft.WindowsTerminal_8wekyb3d8bbwe!App"], field: "b").1.isEmpty)
        #expect(LauncherFormat.check(button: ["kind": "app", "mac_target": "com.x.y", "runs_away": true], field: "b").1.count == 1)
    }

    @Test func reasonsCarryFieldPaths() {
        let r = LauncherFormat.check(button: ["kind": "tool", "target": 4, "extra": 1], field: "launcher.buttons[2]").1
        let fields = Set(r.map(\.field))
        #expect(fields.contains("launcher.buttons[2].kind"))
        #expect(fields.contains("launcher.buttons[2].target"))
        #expect(fields.contains("launcher.buttons[2]"))
        #expect(LauncherFormat.check(button: ["kind": "app", "mac_target": "Chrome"], field: "b").1.first?.field == "b.mac_target")
    }

    @Test func labelAndGlowNormalise() {
        #expect(LauncherButton.normalizeLabel(String(repeating: "x", count: 30))?.count == 24)
        #expect(LauncherButton.normalizeLabel("a\u{7}b\nc") == "abc")
        #expect(LauncherButton.normalizeLabel("") == nil)
        #expect(LauncherButton.normalizeLabel(" \u{7} ") == nil)
        #expect(LauncherButton.normalizeGlow("#ABC") == "#aabbcc")
        #expect(LauncherButton.normalizeGlow("#A1B2C3") == "#a1b2c3")
        #expect(LauncherButton.normalizeGlow("red") == nil)
        #expect(LauncherButton.isImageName(Self.img))
        #expect(!LauncherButton.isImageName("../" + Self.img))
        #expect(!LauncherButton.isImageName("ab.png"))
    }

    @Test func editsKeepTheRules() {
        var m = LauncherModel.empty
        for i in 0..<9 { m = m.add(LauncherButton(kind: .app, macTarget: "com.x.n\(i)")) }
        #expect(m.buttons.count == 8)
        #expect(m.add(LauncherButton(kind: .link, target: "http://bad.test")) == m)
        let moved = m.move(from: 0, to: 3)
        #expect(moved.buttons[3].macTarget == "com.x.n0" && moved.buttons[0].macTarget == "com.x.n1")
        #expect(m.remove(at: 99) == m)
        #expect(m.remove(at: 0).buttons.count == 7)
        let swapped = m.replace(at: 1, with: LauncherButton(kind: .link, target: "https://x.test", image: Self.img))
        #expect(swapped.images == [Self.img])
        #expect(m.replace(at: 1, with: LauncherButton(kind: .app)) == m)
    }

    @Test func displayNameFallsBack() {
        #expect(LauncherButton(kind: .app, macTarget: "com.x.y", label: "Mine").displayName(appName: "Other") == "Mine")
        #expect(LauncherButton(kind: .app, macTarget: "com.x.y").displayName(appName: " Other ") == "Other")
        #expect(LauncherButton(kind: .link, target: "https://www.x.test/a").displayName(appName: nil) == "x.test")
    }
}
