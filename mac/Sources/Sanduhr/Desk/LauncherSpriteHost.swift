import AppKit
import SwiftUI

/// Hosts the Launcher's sprite layers over the piece (the CompanionLayerView pattern): it takes no clicks, so
/// hover and click reach the buttons under it, and it tells `LauncherSprites` where its slots are in the window.
struct LauncherSpriteHost: NSViewRepresentable {
    let sprites: LauncherSprites
    /// Each button's picture rectangle in the piece, y down.
    let slots: [Int: CGRect]
    /// The roam area of the window the piece is in, y down.
    let area: CGRect

    func makeNSView(context: Context) -> LauncherSpriteHostView {
        LauncherSpriteHostView(sprites: sprites)
    }

    func updateNSView(_ view: LauncherSpriteHostView, context: Context) {
        view.slots = slots
        view.area = area
    }

    static func dismantleNSView(_ view: LauncherSpriteHostView, coordinator: ()) {
        view.leave()
    }
}

final class LauncherSpriteHostView: NSView {
    private weak var sprites: LauncherSprites?
    var slots: [Int: CGRect] = [:] { didSet { if slots != oldValue { needsLayout = true } } }
    var area: CGRect = .zero { didSet { if area != oldValue { needsLayout = true } } }

    init(sprites: LauncherSprites) {
        self.sprites = sprites
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.masksToBounds = false
        layer?.addSublayer(sprites.container)
    }

    required init?(coder: NSCoder) { nil }

    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsLayout = true
        if window == nil { sprites?.surface = nil }
    }

    override func layout() {
        super.layout()
        guard let sprites else { return }
        sprites.container.frame = bounds
        sprites.surface = surface()
    }

    /// The slots as the window sees them (y up); nil off screen.
    private func surface() -> LauncherSprites.Surface? {
        guard let window else { return nil }
        let origin = convert(bounds, to: nil).origin
        var out: [Int: CGRect] = [:]
        for (i, r) in slots {
            let local = CGRect(x: r.minX, y: bounds.height - r.maxY, width: r.width, height: r.height)
            out[i] = convert(local, to: nil)
        }
        return LauncherSprites.Surface(area: area, windowHeight: Double(window.frame.height), viewOrigin: origin, slots: out)
    }

    /// The view went away: its layer leaves with it.
    func leave() {
        sprites?.container.removeFromSuperlayer()
        sprites?.surface = nil
    }
}
