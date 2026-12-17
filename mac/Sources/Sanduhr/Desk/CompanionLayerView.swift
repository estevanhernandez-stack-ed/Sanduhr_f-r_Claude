import AppKit
import SwiftUI
import QuartzCore

/// The companion's layers (spec 4), the BreathLayerView pattern: the render server steps the frames
/// and moves the sprite (SpriteActor), so no timer or timeline view drives a frame on the main
/// thread. The view only hosts the actor's layers and takes no clicks.
struct CompanionLayerView: NSViewRepresentable {
    let driver: CompanionDriver
    let size: CGSize

    func makeNSView(context: Context) -> CompanionNSView {
        let v = CompanionNSView()
        driver.attach(v)
        return v
    }

    func updateNSView(_ view: CompanionNSView, context: Context) {
        view.cell = size
    }

    static func dismantleNSView(_ view: CompanionNSView, coordinator: ()) {
        view.clear()
    }
}

/// Hosts the companion's `SpriteActor` layers. The view takes no clicks.
final class CompanionNSView: NSView {
    /// The size the sprite draws at: cell x pack scale x piece scale.
    var cell = CGSize(width: 1, height: 1) {
        didSet {
            if cell != oldValue { needsLayout = true }
            actor?.fit(to: cell)
        }
    }
    private(set) weak var actor: SpriteActor?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    required init?(coder: NSCoder) { nil }

    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Takes the actor's layers into this view, fresh: at the anchor with nothing playing.
    func install(_ actor: SpriteActor) {
        self.actor = actor
        actor.rehome()
        layer?.addSublayer(actor.layer)
        actor.geometry = { [weak self] in self?.spriteSpace() }
        actor.fit(to: cell)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        if let actor, actor.layer.superlayer === layer { actor.layout(in: bounds) }
    }

    /// The view in window base coordinates (y-up) and the window's height, nil off screen.
    private func spriteSpace() -> SpriteSpace? {
        guard let window else { return nil }
        return SpriteSpace(viewFrame: convert(bounds, to: nil), windowHeight: Double(window.frame.height))
    }

    /// The view went away: its layers leave it, unless a newer view already took them.
    func clear() {
        if let actor, actor.layer.superlayer === layer { actor.layer.removeFromSuperlayer() }
        actor = nil
    }
}

/// The Desk piece: the sprite at the stage's cell size times the pack's scale times the piece's
/// size, bottom-centre in its anchor. It takes no clicks. With no sprite picked it draws nothing
/// and the driver runs nothing.
struct CompanionPiece: View {
    var model: DeskModel
    var scale: Double = 1
    /// The window it draws in: nil on the main one, another display's geometry there (2.45).
    @Environment(\.deskScreenGeometry) private var room

    var body: some View {
        let driver = model.companion
        // A zero-size anchor is always in the tree, so the driver hears the piece appear even while
        // no sprite is picked (an empty group would never fire onAppear).
        ZStack(alignment: .bottom) {
            Color.clear.frame(width: 0, height: 0)
            if driver.pick != nil {
                let size = CGSize(width: max(1, driver.cell.width * scale), height: max(1, driver.cell.height * scale))
                CompanionLayerView(driver: driver, size: size)
                    .frame(width: size.width, height: size.height)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onAppear { driver.setRoom(room); driver.show(model) }
        .onChange(of: room) { _, now in driver.setRoom(now) }
        .onDisappear { driver.pieceDisappeared() }
    }
}
