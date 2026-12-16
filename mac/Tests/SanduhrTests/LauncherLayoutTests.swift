import Foundation
import Testing
@testable import Sanduhr

@Suite("Launcher layout") struct LauncherLayoutTests {
    static func model(_ n: Int, _ o: LauncherOrientation = .row) -> LauncherModel {
        LauncherModel(orientation: o, buttons: (0..<n).map { LauncherButton(kind: .app, macTarget: "com.x.app\($0)") })
    }
    static let roomy = CGSize(width: 10_000, height: 10_000)

    @Test func imageIs96AtScaleOne() {
        let g = LauncherLayout.layout(Self.model(3), scale: 1, labelled: [false, false, false], available: Self.roomy)
        #expect(g.imageSize == 96)
        #expect(g.fit == 1)
        #expect(g.slots.count == 3)
        #expect(g.slots[0].image.width == 96)
    }

    @Test func scaleEnds() {
        let lo = LauncherLayout.layout(Self.model(2), scale: 0.6, labelled: [false, false], available: Self.roomy)
        let hi = LauncherLayout.layout(Self.model(2), scale: 1.6, labelled: [false, false], available: Self.roomy)
        #expect(abs(lo.imageSize - 57.6) < 0.001)
        #expect(abs(hi.imageSize - 153.6) < 0.001)
    }

    @Test func eightLabelledShrinkToFit() {
        let g = LauncherLayout.layout(Self.model(8), scale: 1.6, labelled: Array(repeating: true, count: 8), available: CGSize(width: 1512, height: 900))
        #expect(g.size.width <= 1512)
        #expect(g.fit < 1)
        #expect(g.imageSize > LauncherLayout.minImage)
        let rows = Set(g.slots.map { $0.frame.minY })
        #expect(rows.count == 1)
    }

    @Test func wrapsBelowTheFloor() {
        let g = LauncherLayout.layout(Self.model(8), scale: 1, labelled: Array(repeating: true, count: 8), available: CGSize(width: 400, height: 900))
        #expect(g.imageSize == 40)
        #expect(Set(g.slots.map { $0.frame.minY }).count == 2)
        #expect(g.size.width <= 400)
    }

    @Test func columnMirrorsRow() {
        let lab = Array(repeating: true, count: 4)
        let row = LauncherLayout.layout(Self.model(4), scale: 1, labelled: lab, available: Self.roomy)
        let col = LauncherLayout.layout(Self.model(4, .column), scale: 1, labelled: lab, available: Self.roomy)
        #expect(col.imageSize == row.imageSize)
        #expect(Set(col.slots.map { $0.frame.minX }).count == 1)
        #expect(col.slots[1].frame.minY > col.slots[0].frame.maxY)
        #expect(col.slots[0].frame.size == row.slots[0].frame.size)
        let tight = LauncherLayout.layout(Self.model(8, .column), scale: 1, labelled: Array(repeating: true, count: 8), available: CGSize(width: 900, height: 400))
        #expect(tight.imageSize == 40)
        #expect(tight.size.height <= 400)
        #expect(Set(tight.slots.map { $0.frame.minX }).count == 2)
    }

    @Test func gapsPassThrough() {
        let g = LauncherLayout.layout(Self.model(4), scale: 1, labelled: Array(repeating: false, count: 4), available: Self.roomy)
        let gapX = (g.slots[0].frame.maxX + g.slots[1].frame.minX) / 2
        #expect(LauncherLayout.button(at: CGPoint(x: gapX, y: 10), in: g) == nil)
        let c = CGPoint(x: g.slots[3].frame.midX, y: g.slots[3].frame.midY)
        #expect(LauncherLayout.button(at: c, in: g) == 3)
        #expect(LauncherLayout.button(at: CGPoint(x: -1, y: 5), in: g) == nil)
    }

    @Test func labelsAddARowAndEmptyIsEmpty() {
        let g = LauncherLayout.layout(Self.model(2), scale: 1, labelled: [true, false], available: Self.roomy)
        #expect(g.slots[0].label.height > 0 && g.slots[1].label.height == g.slots[0].label.height)
        #expect(g.labelSize >= 11)
        let e = LauncherLayout.layout(.empty, scale: 1, labelled: [], available: Self.roomy)
        #expect(e.slots.isEmpty && e.size == .zero)
    }
}
