import AppKit
import SwiftUI
import Testing
@testable import Sanduhr

/// The Desk's neon glow (2.49): the strength-to-blur math, the either-or rule between the glow and the
/// drop shadow, the message's forced glow, the preview carrying the glow, and the guarantee that
/// drawing it moves nothing: no frame, no click area grows. In-memory defaults only.
@Suite("Desk glow", .serialized)
@MainActor
struct DeskGlowTests {
    // MARK: - The style

    @Test func radiusEnds() {
        #expect(DeskGlowStyle.radius(strength: 0.2) == 6)
        #expect(DeskGlowStyle.radius(strength: 1.0) == 22)
        #expect(abs(DeskGlowStyle.radius(strength: 0.6) - 14) < 1e-9)
        // Held to the range: a hand-edited value never blurs past the ends.
        #expect(DeskGlowStyle.radius(strength: 0) == 6)
        #expect(DeskGlowStyle.radius(strength: 7) == 22)
    }

    @Test func opacityEnds() {
        #expect(abs(DeskGlowStyle.opacity(strength: 0.2) - 0.45) < 1e-9)
        #expect(abs(DeskGlowStyle.opacity(strength: 1.0) - 0.9) < 1e-9)
        #expect(abs(DeskGlowStyle.opacity(strength: 0.6) - 0.675) < 1e-9)
    }

    @Test func paddingIsRadiusPlusFour() {
        for s in [0.2, 0.4, 0.6, 1.0] {
            #expect(DeskGlowStyle.extraPadding(strength: s) == DeskGlowStyle.radius(strength: s) + 4)
        }
        #expect(DeskGlowStyle.extraPadding(strength: 0.6) == 18)
    }

    // MARK: - Settings: the glow and the shadow exclude each other

    @Test func glowAndShadowExclude() {
        let desk = MemoryDefaults()
        DeskGlowSwitches.setGlow(true, in: desk)
        #expect(desk.object(forKey: "inkGlow") as? Bool == true)
        #expect(desk.object(forKey: "inkShadow") as? Bool == false)
        DeskGlowSwitches.setShadow(true, in: desk)
        #expect(desk.object(forKey: "inkShadow") as? Bool == true)
        #expect(desk.object(forKey: "inkGlow") as? Bool == false)
    }

    @Test func turningOneOffLeavesTheOtherAlone() {
        let desk = MemoryDefaults()
        DeskGlowSwitches.setGlow(true, in: desk)
        DeskGlowSwitches.setGlow(false, in: desk)
        #expect(desk.object(forKey: "inkGlow") as? Bool == false)
        // The shadow stays off until the user turns it on.
        #expect(desk.object(forKey: "inkShadow") as? Bool == false)
        DeskGlowSwitches.setShadow(false, in: desk)
        #expect(desk.object(forKey: "inkGlow") as? Bool == false)
        #expect(desk.object(forKey: "inkShadow") as? Bool == false)
    }

    @Test func theGlowKeysReadAsBefore2_49WhenAbsent() {
        let desk = MemoryDefaults()
        #expect(DeskGlowSwitches.isOn(in: desk) == false)
        #expect(DeskGlowSwitches.shadowIsOn(in: desk) == true)
        #expect(DeskGlowSwitches.strength(in: desk) == 0.6)
    }

    @Test func theSliderSpeaksAPercentage() {
        #expect(DeskGlowSwitches.percent(0.6) == "60 percent")
        #expect(DeskGlowSwitches.percent(0.2) == "20 percent")
        #expect(DeskGlowSwitches.percent(1.0) == "100 percent")
    }

    // MARK: - The message

    @Test func messageGlowForcedNotWritten() {
        let desk = MemoryDefaults()
        desk.set(false, forKey: DeskMessageLook.glowKey)
        DeskGlowSwitches.setGlow(true, in: desk)
        let stored = desk.object(forKey: DeskMessageLook.glowKey) as? Bool ?? true
        // Neon glow on: the message draws glowing, and its own switch shows on, disabled, covered.
        #expect(DeskGlowStyle.messageGlows(stored: stored, neonOn: DeskGlowSwitches.isOn(in: desk)))
        let shown = DeskGlowSwitches.messageSwitch(stored: stored, neonOn: true)
        #expect(shown.isOn && shown.disabled && shown.caption == "Covered by Neon glow.")
        // Nothing wrote the stored value.
        #expect(desk.object(forKey: DeskMessageLook.glowKey) as? Bool == false)
        // Neon glow off: the user's value is back.
        DeskGlowSwitches.setGlow(false, in: desk)
        #expect(DeskGlowStyle.messageGlows(stored: stored, neonOn: false) == false)
        let back = DeskGlowSwitches.messageSwitch(stored: stored, neonOn: false)
        #expect(back.isOn == false && back.disabled == false && back.caption == nil)
    }

    // MARK: - A preview draws the glow

    @Test func aDesignPreviewCarriesTheGlowAndClearsIt() {
        let p = DeskDesignPreview()
        #expect(p.isShowing == false)
        p.glow = true
        p.glowStrength = 0.9
        #expect(p.isShowing)
        p.clear()
        #expect(p.glow == nil && p.glowStrength == nil && p.isShowing == false)
    }

    @Test func theDeskHostPutsAPreviewsGlowOnTheDesk() {
        let preview = DeskDesignPreview()
        let host = DeskDesignDeskHost(preview: preview)
        host.show(DeskDesignPreviewState(layout: nil, font: nil, ink: nil, plate: nil, shadow: nil,
                                         weatherNickname: nil, glow: true, glowStrength: 0.8))
        #expect(preview.glow == true && preview.glowStrength == 0.8)
        host.end()
        #expect(preview.glow == nil && preview.glowStrength == nil)
    }

    // MARK: - Drawing moves nothing

    private final class Frames { var reported: [CGRect] = [] }

    /// A stand-in piece: the inked content with a frame reporter inside it, as the clock's click area is,
    /// hosted at a size. Returns its fitted size and the frames reported.
    private func host(glow: Bool, strength: Double = 1.0) -> (CGSize, [CGRect]) {
        let frames = Frames()
        let piece = Text("12:34").font(.system(size: 80))
            .onGlobalFrame { frame, _ in frames.reported.append(frame) }
            .deskGlowBehind(on: glow, strength: strength)
        let view = NSHostingView(rootView: piece)
        view.frame = CGRect(x: 0, y: 0, width: 600, height: 300)
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let size = view.fittingSize
        window.contentView = nil
        return (size, frames.reported)
    }

    @Test func glowOffDrawsAsBefore() {
        // With the glow off nothing is added: the same size, the same single frame report.
        let plain = host(glow: false)
        let bare = {
            let frames = Frames()
            let view = NSHostingView(rootView: Text("12:34").font(.system(size: 80))
                .onGlobalFrame { f, _ in frames.reported.append(f) })
            view.frame = CGRect(x: 0, y: 0, width: 600, height: 300)
            let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            let size = view.fittingSize
            window.contentView = nil
            return (size, frames.reported)
        }()
        #expect(plain.0 == bare.0)
        #expect(plain.1 == bare.1)
        #expect(!bare.1.isEmpty)
    }

    @Test func clickAreasDontGrow() {
        // The glow's copy reports no frame and adds no size: the hit areas are the ones the glow-off Desk has.
        let off = host(glow: false)
        let on = host(glow: true, strength: 1.0)
        #expect(on.0 == off.0)
        #expect(on.1 == off.1)
        #expect(!on.1.isEmpty)
    }
}
