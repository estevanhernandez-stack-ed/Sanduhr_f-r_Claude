import Foundation
import Testing
@testable import Sanduhr

/// The five ready-made Desk looks (2.49, spec 3): the data, the Must carry and Must not carry lists, and the values of
/// the table as auditioned.
@Suite("Desk ready-made looks")
struct DeskReadyLooksTests {
    static let pieces = ["message", "clock", "claude", "meters", "nowPlaying", "telemetry", "weather", "watchers",
                         "meetings", "companion"]

    private struct Placed {
        let piece: String, anchor: DeskAnchor, size: Double, tilt: Double, style: DeskMeterStyle?
        init(_ piece: String, _ anchor: DeskAnchor, _ size: Double, _ tilt: Double, _ style: DeskMeterStyle? = nil) {
            self.piece = piece; self.anchor = anchor; self.size = size; self.tilt = tilt; self.style = style
        }
    }

    private struct Expected {
        let id: String, font: String, ink: [String], lightInk: [String], shadow: Bool, glow: DeskGlow, placed: [Placed]
    }

    private static let table: [Expected] = [
        Expected(id: "fold", font: "Avenir Next Condensed", ink: ["#ff4fd8", "#7b5cff", "#33e0ff"],
                 lightInk: ["#9b1f86", "#3b2a9e", "#0b6f8a"], shadow: true, glow: .off, placed: [
                    Placed("message", .ml, 1.0, -16), Placed("clock", .ml, 1.4, -16), Placed("meetings", .ml, 0.9, -16),
                    Placed("meters", .mr, 1.1, 16, .ring), Placed("claude", .mr, 1.0, 16, .slim), Placed("nowPlaying", .mr, 0.9, 16)]),
        Expected(id: "terminal", font: "Menlo", ink: ["#7cfc9a"], lightInk: ["#0b5d2a"], shadow: true, glow: .off, placed: [
            Placed("message", .tl, 0.9, -6), Placed("clock", .tl, 1.2, -6), Placed("claude", .tl, 1.0, -6, .slim),
            Placed("meters", .tl, 1.0, -6, .ticks), Placed("telemetry", .tl, 0.9, -6, .ticks),
            Placed("nowPlaying", .tl, 0.9, -6), Placed("meetings", .tl, 0.9, -6)]),
        Expected(id: "editorial", font: "Didot", ink: ["#f4ecd8"], lightInk: ["#2b2620"], shadow: true, glow: .off, placed: [
            Placed("clock", .tl, 1.6, 0), Placed("message", .tc, 1.1, 0), Placed("claude", .bl, 0.9, 0, .slim),
            Placed("meetings", .bl, 0.9, 0), Placed("nowPlaying", .bl, 0.9, 0)]),
        Expected(id: "marquee", font: "DIN Condensed", ink: ["#ffb347", "#ffd08a"], lightInk: ["#8a4b00", "#a8650f"],
                 shadow: false, glow: .strength(0.6), placed: [
                    Placed("message", .tc, 1.0, 0), Placed("clock", .tc, 1.6, 0), Placed("nowPlaying", .bc, 1.0, 0),
                    Placed("claude", .bc, 0.9, 0, .slim), Placed("meetings", .bc, 0.9, 0)]),
        Expected(id: "quiet-corner", font: "Avenir Next", ink: ["#eef2f7"], lightInk: ["#1e2530"], shadow: true, glow: .off, placed: [
            Placed("message", .bl, 0.8, 0), Placed("clock", .bl, 0.8, 0), Placed("claude", .bl, 0.8, 0, .slim),
            Placed("nowPlaying", .bl, 0.8, 0), Placed("meetings", .bl, 0.8, 0)]),
    ]

    @Test func idsAreTheFiveInOrder() {
        #expect(DeskReadyLooks.all.map(\.id) == ["fold", "terminal", "editorial", "marquee", "quiet-corner"])
        #expect(DeskReadyLooks.all.map(\.name) == ["Fold", "Terminal", "Editorial", "Marquee", "Quiet corner"])
        #expect(DeskReadyLooks.look("marquee")?.name == "Marquee")
        #expect(DeskReadyLooks.look("nope") == nil)
        #expect(DeskReadyLooks.all.allSatisfy { $0.blurb.hasSuffix(".") && !$0.blurb.isEmpty })
        #expect(DeskReadyLooks.look("terminal")?.blurb == "One green column, leaning.")
    }

    @Test func everyLookParses() {
        for look in DeskReadyLooks.all {
            let parsed = DeskDesign.parse(.object(look.design.toJson()))
            #expect(parsed.reasons.isEmpty, "\(look.id): \(parsed.reasons)")
            #expect(parsed.design == look.design, "\(look.id) round-trips")
        }
    }

    @Test func everyLookNamesEveryPiece() {
        for look in DeskReadyLooks.all {
            let named = (look.design.layout ?? []).map(\.piece)
            #expect(Set(named) == Set(Self.pieces) && named.count == Self.pieces.count, "\(look.id)")
            #expect(Set(Self.pieces) == Set(DeskArrangement.known))
        }
    }

    @Test func noMustNots() {
        for look in DeskReadyLooks.all {
            #expect(look.design.name == nil && look.design.note == nil, "\(look.id)")
            #expect(look.design.weatherNickname == nil, "\(look.id)")
            for p in look.design.layout ?? [] {
                #expect(p.monitor == nil && p.source == nil, "\(look.id) \(p.piece)")
                if p.hidden == true {
                    #expect(p.anchor == nil && p.size == nil && p.tilt == nil && p.style == nil, "\(look.id) \(p.piece)")
                }
            }
            #expect(look.design.font != nil && look.design.ink != nil && look.design.plate == false)
            #expect(look.design.shadow != nil && look.design.glow != nil)
        }
    }

    @Test func valuesMatchDesign() throws {
        #expect(Self.table.map(\.id) == DeskReadyLooks.all.map(\.id))
        for e in Self.table {
            let look = try #require(DeskReadyLooks.look(e.id))
            let d = look.design
            #expect(d.font?.family == e.font, "\(e.id) font")
            #expect(d.font?.link == nil)
            #expect(d.ink == e.ink, "\(e.id) ink")
            #expect(look.lightInk == e.lightInk, "\(e.id) light ink")
            #expect(d.shadow == e.shadow, "\(e.id) shadow")
            #expect(d.glow == e.glow, "\(e.id) glow")
            #expect(look.fontFallback == "")
            let layout = d.layout ?? []
            for p in e.placed {
                let got = layout.first { $0.piece == p.piece }
                #expect(got?.hidden != true, "\(e.id) \(p.piece) shown")
                #expect(got?.anchor == p.anchor, "\(e.id) \(p.piece) anchor")
                #expect(got?.size == p.size, "\(e.id) \(p.piece) size")
                #expect(got?.tilt == p.tilt, "\(e.id) \(p.piece) tilt")
                #expect(got?.style == p.style, "\(e.id) \(p.piece) style")
            }
            let hidden = layout.filter { $0.hidden == true }.map(\.piece)
            #expect(Set(hidden) == Set(Self.pieces).subtracting(e.placed.map(\.piece)), "\(e.id) hidden")
        }
    }

    @Test func marqueeShipsGlowAndNoShadow() throws {
        let m = try #require(DeskReadyLooks.look("marquee")).design
        #expect(m.glow == .strength(0.6) && m.shadow == false)
        for id in ["fold", "terminal", "editorial", "quiet-corner"] {
            let d = try #require(DeskReadyLooks.look(id)).design
            #expect(d.shadow == true && d.glow == DeskGlow.off, "\(id)")
        }
    }

    @Test func fontsShipOnMacOS14() {
        for look in DeskReadyLooks.all {
            let family = look.design.font?.family ?? ""
            #expect(DeskFont.isAvailable(family), "\(look.id): \(family)")
        }
    }
}
