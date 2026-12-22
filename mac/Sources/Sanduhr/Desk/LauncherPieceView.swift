import AppKit
import SwiftUI

/// What a button draws as its picture, in the order the spec gives (§4): a picked image, else the app's own icon,
/// else a link's glyph. An app that is not installed here has nothing of its own to draw, so it gets the generic app
/// glyph and draws dimmed. A button whose sprite draws (its role in `roles`) is `.sprite`; the sprite layer is the
/// picture. A sprite whose pack is not installed draws the other art.
enum LauncherArt: Equatable {
    case sprite(String)
    case image(URL)
    case appIcon(URL)
    case linkGlyph
    case appGlyph

    static func art(for button: LauncherButton, images: LauncherImages, resolver: AppResolving,
                    roles: [Int: SpriteRole] = [:], index: Int = 0, roots: [URL] = LauncherApps.roots) -> LauncherArt {
        if let id = button.sprite, roles[index]?.drawsSprite == true { return .sprite(id) }
        if let name = button.image, let url = images.url(for: name) { return .image(url) }
        switch button.kind {
        case .link: return .linkGlyph
        case .app:
            if let id = button.macTarget, let url = LauncherApps.resolve(id, with: resolver, roots: roots) { return .appIcon(url) }
            return .appGlyph
        }
    }
}

/// A click on a button (DeskController hands it the live resolver and workspace; tests hand it fakes). Every click
/// re-resolves the app (LauncherApps.open); a button with no Mac app here opens Settings, Launcher at that button
/// instead of launching, and a launch that fails says so with the standard banner.
enum LauncherClick {
    /// The index a Launcher element stands for.
    static func index(of element: DeskElement?) -> Int? {
        guard element?.kind == .launcherButton else { return nil }
        return element?.key.flatMap(Int.init)
    }

    /// The app buttons with nothing to open on this Mac: no Mac target (a design from Windows), or an id that
    /// does not resolve under the three roots. They draw dimmed.
    static func missing(_ model: LauncherModel, resolver: AppResolving, roots: [URL] = LauncherApps.roots) -> Set<Int> {
        var out = Set<Int>()
        for (i, b) in model.buttons.enumerated() where b.kind == .app {
            if let id = b.macTarget, LauncherApps.resolve(id, with: resolver, roots: roots) != nil { continue }
            out.insert(i)
        }
        return out
    }

    /// The banner's words: the button's name, or "that button" while streamer mode masks names.
    static func failure(_ button: LauncherButton, masked: Bool) -> String {
        "Couldn't open \(masked ? "that button" : button.displayName(appName: nil))."
    }

    static func perform(index: Int, model: LauncherModel, resolver: AppResolving, workspace: Workspacing,
                        roots: [URL] = LauncherApps.roots, masked: Bool = false,
                        openSettings: @escaping (Int) -> Void, toast: @escaping (String) -> Void) {
        guard model.buttons.indices.contains(index) else { return }
        let button = model.buttons[index]
        let outcome = LauncherApps.open(button, resolver: resolver, workspace: workspace, roots: roots) { later in
            if case .failed = later { toast(failure(button, masked: masked)) }
        }
        switch outcome {
        case .opened: break
        case .missing: openSettings(index)
        case .failed: toast(failure(button, masked: masked))
        }
    }
}

/// The piece's buttons laid out (LauncherLayout): each button is its picture over an optional label, hover glows in
/// the button's glow (else the ink), a press dips. Dimmed for the buttons in `missing`. No tilt and no style: this
/// piece has neither. Each button reports its frame (`report`) so it is its own click area; the gaps are not.
struct LauncherPieceView: View {
    let model: LauncherModel
    let geometry: LauncherGeometry
    let ink: String
    let font: String
    let missing: Set<Int>
    var arts: [LauncherArt] = []
    var names: [String] = []
    var pressed: Int?
    var report: ((Int, CGRect) -> Void)?
    /// What each button's sprite does (LauncherSprites.roles). An Active button's slot is left empty and takes
    /// no click: its sprite, wherever it walks, is the click area.
    var roles: [Int: SpriteRole] = [:]
    /// The runs-away buttons whose sprite is out of its slot (LauncherSprites.away): the slot is vacant.
    var away: Set<Int> = []
    /// Reduce Motion with the guard on: the buttons at half opacity wearing the running-shoe badge.
    var shoes: Set<Int> = []
    /// The line under a button for a few seconds (Reduce Motion's ask).
    var lines: [Int: String] = [:]
    /// The sprites to draw over the buttons; nil for a preview or a piece with no sprite button.
    var sprites: LauncherSprites?
    /// Where the sprites may roam: the Desk window's area, y down.
    var roamArea: CGRect = .zero

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(model.buttons.enumerated()), id: \.offset) { i, button in
                if geometry.slots.indices.contains(i) {
                    buttonView(i, button)
                }
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        .overlay(alignment: .topLeading) {
            if let sprites {
                LauncherSpriteHost(sprites: sprites, slots: imageSlots, area: roamArea)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Each button's picture rectangle in the piece (y down).
    private var imageSlots: [Int: CGRect] {
        var out: [Int: CGRect] = [:]
        for (i, slot) in geometry.slots.enumerated() { out[i] = slot.image }
        return out
    }

    private func buttonView(_ i: Int, _ button: LauncherButton) -> some View {
        let active = roles[i]?.isActive == true || away.contains(i)
        return LauncherButtonView(button: button, slot: geometry.slots[i], labelSize: geometry.labelSize,
                                  art: arts.indices.contains(i) ? arts[i] : .appGlyph, ink: ink, font: font,
                                  dimmed: missing.contains(i), pressed: pressed == i,
                                  name: names.indices.contains(i) ? names[i] : "", vacant: active,
                                  shoe: shoes.contains(i), line: lines[i], onHover: { sprites?.hover(i) })
            .modifier(LauncherFrameReport(index: i, report: active ? nil : report))
            .offset(x: geometry.slots[i].frame.minX, y: geometry.slots[i].frame.minY)
    }
}

/// Reports one button's frame while the piece is a Desk piece (not a preview, which passes no `report`).
private struct LauncherFrameReport: ViewModifier {
    let index: Int
    let report: ((Int, CGRect) -> Void)?
    @Environment(\.isSurfacePreview) private var preview
    @Environment(\.deskFrameReporting) private var reporting

    func body(content: Content) -> some View {
        if let report, SurfacePreview.reportsFrames(preview: preview), reporting.on {
            let r = reporting, i = index
            content.background(GeometryReader { geo in
                Color.clear
                    .onAppear { report(i, r.shifted(geo.frame(in: .global))) }
                    .onChange(of: geo.frame(in: .global)) { _, frame in report(i, r.shifted(frame)) }
            })
        } else {
            content
        }
    }
}

/// One button: positioned by its slot, drawn at its picture's size, the label under it.
private struct LauncherButtonView: View {
    let button: LauncherButton
    let slot: LauncherSlot
    let labelSize: CGFloat
    let art: LauncherArt
    let ink: String
    let font: String
    let dimmed: Bool
    let pressed: Bool
    let name: String
    /// An Active button's slot while its sprite is out walking: reserved, nothing drawn.
    var vacant = false
    /// Reduce Motion with the guard on: half opacity and the running-shoe badge (a missing target is dimmed, no badge).
    var shoe = false
    var line: String?
    var onHover: (() -> Void)?
    @State private var hovering = false

    private var glow: Color {
        Color.inkStops(button.glow ?? ink, fallback: "ffffff")[0]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            LauncherArtView(art: art, side: slot.image.width, ink: ink)
                .frame(width: slot.image.width, height: slot.image.height)
                .shadow(color: glow.opacity(hovering ? 0.9 : 0), radius: hovering ? slot.image.width * 0.12 : 0)
                .offset(x: slot.image.minX - slot.frame.minX, y: slot.image.minY - slot.frame.minY)
            if let text = button.label, !text.isEmpty, !slot.label.isEmpty {
                Text(text)
                    .font(.custom(font, size: labelSize))
                    .foregroundStyle(LinearGradient.ink(ink))
                    .multilineTextAlignment(.center)
                    .lineLimit(LauncherLayout.maxLabelLines)
                    .frame(width: slot.label.width, height: slot.label.height, alignment: .top)
                    .offset(x: slot.label.minX - slot.frame.minX, y: slot.label.minY - slot.frame.minY)
            }
        }
        .frame(width: slot.frame.width, height: slot.frame.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .scaleEffect(pressed ? 0.94 : 1)
        .animation(.easeOut(duration: 0.1), value: pressed)
        .opacity(vacant ? 0 : (dimmed ? 0.4 : (shoe ? 0.5 : 1)))
        .overlay(alignment: .topTrailing) {
            if shoe { LauncherShoeBadge(side: slot.image.width).offset(x: slot.image.maxX - slot.frame.maxX) }
        }
        .overlay(alignment: .top) {
            if let line { LauncherChaseLine(text: line).offset(y: slot.frame.height + 2) }
        }
        .onHover { hovering = $0; if $0 { onHover?() } }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isButton)
    }
}

/// Reduce Motion's mark of a button that would be running: a small running shoe, drawn at full strength over the
/// half-opacity button.
struct LauncherShoeBadge: View {
    /// "shoe" where this system has it, else the running figure.
    static let symbol: String = NSImage(systemSymbolName: "shoe", accessibilityDescription: nil) != nil ? "shoe" : "figure.run"
    let side: CGFloat

    var body: some View {
        Image(systemName: Self.symbol)
            .font(.system(size: max(10, side * 0.2), weight: .semibold))
            .foregroundStyle(.white)
            .padding(4)
            .background(Circle().fill(Color.black.opacity(0.7)))
            .accessibilityHidden(true)
    }
}

/// The line Reduce Motion says under a button ("Ship first? Click again to open.").
struct LauncherChaseLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.white)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.black.opacity(0.7)))
            .accessibilityLabel(text)
    }
}

/// A picture: loads its file or icon once per change of art, never on a redraw.
private struct LauncherArtView: View {
    let art: LauncherArt
    let side: CGFloat
    let ink: String
    @State private var loaded: NSImage?

    var body: some View {
        Group {
            switch art {
            case .image, .appIcon:
                if let loaded { Image(nsImage: loaded).resizable().interpolation(.high).aspectRatio(contentMode: .fit) } else { Color.clear }
            case .linkGlyph: glyph("link.circle")
            case .appGlyph: glyph("app.dashed")
            case .sprite: Color.clear
            }
        }
        .task(id: art) { loaded = Self.load(art, side: side) }
    }

    private func glyph(_ name: String) -> some View {
        Image(systemName: name).resizable().aspectRatio(contentMode: .fit)
            .foregroundStyle(LinearGradient.ink(ink)).opacity(0.85).padding(side * 0.12)
    }

    private static func load(_ art: LauncherArt, side: CGFloat) -> NSImage? {
        switch art {
        case .image(let url): return NSImage(contentsOf: url)
        case .appIcon(let url): return LauncherApps.icon(for: url, pixels: Int((side * 2).rounded()))
        default: return nil
        }
    }
}

/// The piece as DeskPiece draws it: the saved buttons laid out for this window's Desk area, art resolved through
/// Launch Services, frames reported into the window it is drawn on. Sprite buttons (part 2) are drawn by this
/// piece's own `LauncherSprites`, which exists only while a button wants a sprite.
struct LauncherDeskPiece: View {
    var model: DeskModel
    var scale: Double
    let ink: String
    let font: String
    var store: LauncherStore = .shared
    @State private var sprites = LauncherSprites()
    @Environment(\.deskScreenGeometry) private var room
    @AppStorage("left", store: .desk) private var left = 52.0
    @AppStorage("right", store: .desk) private var right = 52.0
    @AppStorage("top", store: .desk) private var top = 40.0
    @AppStorage("bottom", store: .desk) private var bottom = 60.0

    /// The Desk area of the piece's own window: its size less the margins.
    private var available: CGSize {
        let desk = room?.deskSize ?? model.deskSize
        return CGSize(width: max(0, desk.width - CGFloat(left + right)), height: max(0, desk.height - CGFloat(top + bottom)))
    }

    private var launcher: LauncherModel { DeskDesignPreview.shared.launcher ?? store.model }

    var body: some View {
        Group {
            if !launcher.isEmpty { piece(launcher) }
        }
        .onAppear { syncSprites() }
        .onChange(of: launcher) { _, _ in syncSprites() }
        .onChange(of: model.motionPaused) { _, paused in sprites.setPaused(paused) }
        .onChange(of: LauncherGuardMonitor.shared.isOn) { _, on in sprites.guardChanged(on) }
        .onChange(of: store.pressed) { _, index in if let index { sprites.clicked(index) } }
        .onDisappear {
            sprites.stop()
            model.liveLauncherFrames[reporting] = nil
        }
    }

    private func piece(_ launcher: LauncherModel) -> some View {
        let resolver = LaunchServicesResolver()
        let images = LauncherImages(dir: LauncherImages.defaultDir)
        let geometry = LauncherLayout.layout(launcher, scale: scale, labelled: launcher.buttons.map { $0.label?.isEmpty == false },
                                             available: available)
        let wants = !LauncherSprites.wantedPacks(launcher).isEmpty
        return LauncherPieceView(model: launcher, geometry: geometry, ink: ink, font: font,
                                 missing: LauncherClick.missing(launcher, resolver: resolver),
                                 arts: launcher.buttons.enumerated().map { i, b in
                                     LauncherArt.art(for: b, images: images, resolver: resolver, roles: sprites.roles, index: i)
                                 },
                                 names: launcher.buttons.map { $0.displayName(appName: nil) },
                                 pressed: store.pressed,
                                 report: { i, frame in model.setFrames(in: reporting) { $0.launcherFrames[i] = frame } },
                                 roles: sprites.roles, away: sprites.away, shoes: sprites.shoes, lines: sprites.lines,
                                 sprites: wants ? sprites : nil, roamArea: roamArea)
    }

    /// The window's roam area (the companion's: the Desk less the menu bar and the Dock).
    private var roamArea: CGRect {
        CompanionRoom.area(room, mainSize: model.deskSize, mainTopInset: model.topInset, mainDock: model.dockInsets)
    }

    /// Hands the sprites the buttons and the companion's mood while it runs, and the Desk their click areas to read
    /// where they stand (DeskModel.liveLauncherFrames).
    private func syncSprites() {
        let shifted = frameReporting, window = reporting, desk = model, live = sprites
        desk.liveLauncherFrames[window] = { [weak live] in (live?.clickFrames ?? [:]).mapValues(shifted.shifted) }
        sprites.poke = { [weak desk] in desk?.onHitAreasChange?() }
        sprites.pointer = {
            MainActor.assumeIsolated {
                DeskController.shared.pointer(on: window).map { CGPoint(x: $0.x - shifted.offset.x, y: $0.y - shifted.offset.y) }
            }
        }
        sprites.moodSource = { desk.companion.runningMood }
        sprites.guardChanged(LauncherGuardMonitor.shared.isOn)
        sprites.update(model: launcher, mood: desk.companion.runningMood,
                       reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        sprites.setPaused(desk.motionPaused)
    }

    @Environment(\.deskFrameReporting) private var frameReporting
    private var reporting: DeskDisplay { frameReporting.window }
}
