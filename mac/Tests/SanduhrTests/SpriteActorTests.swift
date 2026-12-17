import CoreGraphics
import Foundation
import QuartzCore
import Testing
@testable import Sanduhr

/// One sprite driver for many sprites (the companion and the Launcher). Packs are the hourglass
/// fixture's sprite.json over a blank in-memory sheet: nothing touches disk.
@MainActor
@Suite("SpriteActor")
struct SpriteActorTests {
    private func sheet(width: Int = 512, height: Int = 256) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }

    /// The hourglass at its first stage (frames 32 x 32, pack scale 2).
    private func pack() -> WidgetPack {
        let sprite = CompanionTestKit.fixture("packs", "hourglass")
        return WidgetPack(packId: "hourglass", sprite: sprite, stage: sprite.stages[0], sheet: sheet())
    }

    private final class Clock {
        var now = Date(timeIntervalSinceReferenceDate: 1_000)
        func advance(_ s: TimeInterval) { now = now.addingTimeInterval(s) }
    }

    private func bottomPath() throws -> CompanionPath {
        try #require(CompanionPath.build(edges: [.bottom], area: CGRect(x: 0, y: 0, width: 800, height: 600),
                                         spriteWidth: 40, spriteHeight: 40))
    }

    @Test func fitsToSlotIgnoringPackScale() {
        let p = pack()
        #expect(p.sprite.scale == 2)
        let actor = SpriteActor(pack: p, fitTo: CGSize(width: 40, height: 40))
        actor.layout(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(actor.presentationFrame.size == CGSize(width: 40, height: 40))
        actor.fit(to: CGSize(width: 96, height: 96))
        #expect(actor.presentationFrame.size == CGSize(width: 96, height: 96))
        // Standing at the anchor: bottom-centre of the host.
        #expect(abs(actor.presentationFrame.midX - 50) < 1e-6)
        #expect(actor.presentationFrame.minY == 0)
        // A slot that is not the frame's shape keeps the frame's shape.
        actor.fit(to: CGSize(width: 80, height: 20))
        #expect(actor.presentationFrame.size == CGSize(width: 20, height: 20))
        actor.tearDown()
    }

    @Test func tearDownLeavesNoTimerOrLayer() throws {
        let parent = CALayer()
        let actor = SpriteActor(pack: pack(), fitTo: CGSize(width: 40, height: 40))
        parent.addSublayer(actor.layer)
        actor.layout(in: CGRect(x: 0, y: 0, width: 800, height: 600))
        actor.play("sit", once: false)
        actor.roam(path: try bottomPath(), startAt: 0, speed: 30)
        actor.onBoundary = {}
        #expect(actor.hasPendingTimer)
        #expect(!actor.isIdle)
        actor.pause()
        actor.tearDown()
        #expect(!actor.hasPendingTimer)
        #expect(actor.isIdle)
        #expect(actor.layer.superlayer == nil)
        #expect(actor.layer.sublayers?.isEmpty ?? true)
        #expect(parent.sublayers?.isEmpty ?? true)
        #expect(actor.layer.speed == 1)
        #expect(actor.onBoundary == nil)
        #expect(!actor.isRoaming)
        // After tearing down nothing starts again.
        actor.roam(path: try bottomPath(), startAt: 0, speed: 30)
        actor.play("sit", once: false)
        #expect(!actor.hasPendingTimer)
        #expect(actor.isIdle)
        actor.tearDown()
    }

    @Test func presentationFrameFollowsTheWalk() throws {
        let clock = Clock()
        let actor = SpriteActor(pack: pack(), fitTo: CGSize(width: 40, height: 40), now: { clock.now })
        actor.layout(in: CGRect(x: 0, y: 0, width: 800, height: 600))
        actor.roam(path: try bottomPath(), startAt: 0, speed: 30)
        #expect(actor.isWalking)
        #expect(abs(actor.presentationFrame.midX - 20) < 1e-6)
        clock.advance(4)
        #expect(abs(actor.presentationFrame.midX - 140) < 1e-6)
        #expect(actor.presentationFrame.minY == 0)
        // Held: the frame stays where the walk stood while paused.
        actor.pause()
        clock.advance(30)
        #expect(abs(actor.presentationFrame.midX - 140) < 1e-6)
        actor.resume()
        clock.advance(2)
        #expect(abs(actor.presentationFrame.midX - 200) < 1e-6)
        // Stopping counts the time it ran and stands there.
        actor.stopRoaming()
        #expect(!actor.isRoaming)
        #expect(abs(actor.presentationFrame.midX - 200) < 1e-6)
        actor.tearDown()
    }

    @Test func twoActorsDoNotShareAnything() throws {
        let a = SpriteActor(pack: pack(), fitTo: CGSize(width: 40, height: 40))
        let b = SpriteActor(pack: pack(), fitTo: CGSize(width: 40, height: 40))
        a.layout(in: CGRect(x: 0, y: 0, width: 800, height: 600))
        b.layout(in: CGRect(x: 0, y: 0, width: 800, height: 600))
        a.roam(path: try bottomPath(), startAt: 0, speed: 30)
        #expect(a.isRoaming && !b.isRoaming)
        a.tearDown()
        #expect(b.layer.sublayers?.count == 1)
        b.tearDown()
    }
}
