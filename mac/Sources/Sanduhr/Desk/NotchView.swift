import SwiftUI
import AppKit

/// What a click on the island itself does: Settings at the Notch page (Settings v2, slice 1),
/// not wherever Settings was left. Its tooltip names the page. With Settings already on screen,
/// the click only brings it forward, on the page it shows (2026-10-14, the owner).
enum NotchIsland {
    static let clickOpens = SettingsSection.notch

    /// The page a click opens: the Notch page, or none (stay where Settings is) while it's open.
    static func clickSection(settingsOpen: Bool) -> SettingsSection? {
        settingsOpen ? nil : clickOpens
    }
}

/// The notch, extended. On a Mac with a camera notch, Desk draws pure black that continues the
/// cutout a little wider and a little lower, with soft rounded corners, so it reads as one
/// bigger island. Inside the extra strip under the hardware notch it prints one short line,
/// by default the next meeting when one starts within the hour, otherwise the Claude meters
/// (Settings, Desk, Notch picks another; see `NotchContent`).
/// Nothing in the menu bar lives there (the menu bar never draws behind the notch, and Ice's
/// split bar leaves the middle clear), so it is free space.
///
///   defaults write com.626labs.sanduhr.desk notch -bool true         (turn it on; off by default)
///   defaults write com.626labs.sanduhr.desk notchWings -float 36     (extra width on each side)
///   defaults write com.626labs.sanduhr.desk notchChin -float 26      (extra height below the notch; 0 = none)
/// On a screen without a notch (an external display) nothing is drawn.
struct NotchView: View {
    var model: DeskModel

    @AppStorage(DeskController.notchKey, store: .desk) private var enabled = false
    @AppStorage("notchWings", store: .desk) private var wings = 36.0
    @AppStorage("notchChin", store: .desk) private var chin = 26.0
    @AppStorage("font", store: .desk) private var savedFont: String?
    /// The Desk font as drawn: EsteFont Pro unless a font was picked (DeskFont, item 58).
    private var font: String { DeskFont.resolve(saved: DeskDesignPreview.shared.font ?? savedFont) }
    @AppStorage("notchChinText", store: .desk) private var showChinText = false
    @AppStorage("notchTextColor", store: .desk) private var savedTextColor = "ffffff"
    /// The saved notch color, or the palette a widget proposal is previewing with (DeskInkPreview, while the notch follows it).
    private var textColor: String { DeskInkPreview.shared.notchResolved(saved: savedTextColor) }
    @AppStorage("notchText", store: .desk) private var wingText = true
    @AppStorage(NotchContent.Place.left.key, store: .desk) private var leftContent = NotchContent.Place.left.fallback
    @AppStorage(NotchContent.Place.right.key, store: .desk) private var rightContent = NotchContent.Place.right.fallback
    @AppStorage(NotchContent.Place.strip.key, store: .desk) private var stripContent = NotchContent.Place.strip.fallback
    @AppStorage(NowPlayingIdle.key, store: .desk) private var idle = NowPlayingIdle.automatic
    /// Settings, Now Playing's "Style what's playing" (item 65c).
    @AppStorage(NowPlayingLooks.styleKey, store: .desk) private var styleSongs = false
    /// Notch, Camera and mic, Where they show (slice 2). Read through AVPlace.saved so a value
    /// 2.10.0 saved still draws where it drew; the stored key redraws the island on a change.
    @AppStorage(AVPlace.key, store: .desk) private var avPlaceRaw: String?
    private var avPlace: AVPlace { avPlaceRaw.flatMap(AVPlace.init(rawValue:)) ?? AVPlace.saved(in: UserDefaults.desk) }

    var body: some View {
        // Extra height 0 means no strip under the camera at all: just the wings.
        if enabled, chin > 0, let notch = model.notchRect {
            let height = notch.height + chin
            // Read here so a track change (or a watcher) redraws at once, not at the next 15-second tick.
            let _ = model.nowPlaying
            let _ = model.watchers
            let _ = model.watcherIntroUntil
            let _ = model.avIndicators
            let _ = model.avSpot
            TimelineView(.periodic(from: .now, by: 15)) { context in
                // Same widths as the wings above, so the strip and the wings stay one shape
                // even when a wing grows to fit its text.
                let w = NotchWingsView.layout(model: model, now: context.date, wings: wings,
                                              showText: wingText, left: leftContent, right: rightContent,
                                              idle: idle, font: font, notchHeight: notch.height,
                                              styleSongs: styleSongs, avPlace: avPlace)
                // Now playing with nothing to show stands aside for the When nothing is playing choice.
                let strip = NotchContent.effective(stripContent, at: .strip, nowPlaying: model.nowPlaying, idle: idle,
                                                   watchers: model.watchers, indicators: model.avIndicators,
                                                   avPlace: avPlace)
                let width = notch.width + w.totalLeft + w.totalRight
                ZStack(alignment: .bottom) {
                    IslandShape(flare: 8, radius: min(16, chin * 0.7))
                        .fill(Color.black)
                    if showChinText, strip == .avIndicators {
                        stripIndicators
                    } else if showChinText, let line = strip.text(
                        at: .strip, meetings: model.meetings, meters: model.claudeCompact,
                        message: model.oneLineMessage, nowPlaying: model.nowPlaying, watchers: model.watchers,
                        watcherIntro: model.watcherIntroUntil != nil, now: context.date) {
                        if strip == .nowPlaying {
                            stripNowPlaying(line, width: width)
                        } else if strip == .watchers {
                            stripWatcher(line, width: width)
                        } else {
                            styledLine(line, content: strip, size: stripSize)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .minimumScaleFactor(0.7)
                                .foregroundStyle(LinearGradient.ink(textColor))
                                .opacity(0.85)
                                .padding(.horizontal, 18)
                                .frame(height: chin)
                        }
                    }
                }
                .frame(width: width, height: height)
                .offset(x: (w.totalRight - w.totalLeft) / 2)
            }
            .position(x: notch.midX, y: height / 2)
            .allowsHitTesting(false)
        }
    }

    private var stripSize: CGFloat { max(11, chin * 0.55) }

    private func styledLine(_ line: String, content: NotchContent, size: CGFloat) -> some View {
        NotchMessageText.line(line, content: content, message: model.oneLineMessage, font: font, size: size)
    }

    /// The camera and mic indicators under the camera (item 67), centered. Their clicks come
    /// through DeskHitTest by the frame they report: a click or a two-finger click opens their menu.
    private var stripIndicators: some View {
        AVIndicatorView(shown: model.avIndicators, size: stripSize * 0.8)
            .padding(.horizontal, 8)
            .frame(height: chin)
            .background(Color.black.opacity(DeskPointerMenu.hitPlateOpacity))
            .onDeskFrame(model) { $0.stripAVFrame = $1 }
    }

    /// During the watcher intro, the full line scrolls once in `room` (WatcherIntro); nil at rest.
    private func introScroll(_ line: String, size: CGFloat, room: CGFloat) -> WatcherScroll? {
        model.watcherIntroUntil.map { until in
            WatcherScroll(key: "\(until.timeIntervalSince1970)", room: max(0, room),
                          textWidth: NotchWingsView.textWidth(line, size, font))
        }
    }

    /// The most urgent watcher under the camera (item 66). Its clicks come through DeskHitTest by
    /// the frame it reports: a click opens the link, a two-finger click the watcher menu.
    private func stripWatcher(_ line: String, width: CGFloat) -> some View {
        let room = width - NowPlayingWingLayout.stripPadding * 2 - WatcherLook.dotRoom(stripSize)
        return NotchWatcherLine(text: line, state: model.watchers.first?.state ?? .running, size: stripSize,
                                font: font, ink: textColor,
                                scroll: introScroll(line, size: stripSize, room: room))
            .frame(height: chin)
            .background(Color.black.opacity(DeskPointerMenu.hitPlateOpacity))
            .onDeskFrame(model) { $0.stripWatcherFrame = $1 }
            .padding(.horizontal, 18)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.watchers.first.map { WatcherText.spoken($0, now: Date()) } ?? line)
    }

    /// Now playing under the camera: the whole line, scrolling once when it doesn't fit, and while
    /// paused a Next button at its trailing end (item 53b). Both take clicks like the Desk line
    /// (DeskController: the text plays or pauses, the button skips, a two-finger click opens the
    /// menu), found by the frames they report.
    private func stripNowPlaying(_ line: String, width: CGFloat) -> some View {
        let state = model.nowPlaying?.state
        let room = NowPlayingWingLayout.textRoom(.strip, width: width, state: state, size: stripSize)
        let look = NowPlayingStyled.look(model.nowPlaying, on: styleSongs)
        return HStack(spacing: NowPlayingWingLayout.stripSpacing) {
            ScrollOnceText(text: line, trackKey: NowPlayingScroll.trackKey(model.nowPlaying),
                           scrolls: NowPlayingScroll.scrolls(model.nowPlaying),
                           textWidth: NowPlayingStyled.width(line, size: stripSize, font: font, look: look), room: room,
                           font: .custom(font, size: stripSize),
                           plan: NowPlayingStyled.plan(line, look: look, family: font), size: stripSize)
                .foregroundStyle(LinearGradient.ink(NowPlayingStyled.ink(look, fallback: textColor)))
                .opacity(0.85)
                .frame(height: chin)
                .background(Color.black.opacity(DeskPointerMenu.hitPlateOpacity))
                .onDeskFrame(model) { $0.stripFrame = $1 }
            if NowPlayingWingLayout.nextSide(.strip, state: state) != nil {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: stripSize * 0.8, weight: .semibold))
                    .foregroundStyle(LinearGradient.ink(textColor))
                    .opacity(0.85)
                    .frame(width: NowPlayingWingLayout.nextWidth(stripSize), height: chin)
                    .background(Color.black.opacity(DeskPointerMenu.hitPlateOpacity))
                    .onDeskFrame(model) { $0.stripNextFrame = $1 }
                    .accessibilityLabel("Next")
            }
        }
        .frame(width: max(0, width - NowPlayingWingLayout.stripPadding * 2))
    }
}

/// A rectangle hanging from the top edge with rounded bottom corners and small outward flares
/// at the top, the same silhouette as the hardware notch, so the two blend.
struct IslandShape: Shape {
    let flare: CGFloat
    let radius: CGFloat

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX - flare, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY + flare), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: r.minX + radius, y: r.maxY), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY - radius), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + flare))
        p.addQuadCurve(to: CGPoint(x: r.maxX + flare, y: r.minY), control: CGPoint(x: r.maxX, y: r.minY))
        p.closeSubpath()
        return p
    }
}

/// The wings: the part of the island level with the menu bar, beside the hardware notch.
/// The desktop window sits below the menu bar layer, so this lives in its own small window
/// above the menu bar instead, where it always shows, like the notch itself. It is only
/// menu-bar tall, so it never covers an app's content.
///
/// Text rides in the wings, since they are visible over every app. By default (Settings, Desk,
/// Notch picks each wing's content; see `NotchContent`):
///   left wing   the next meeting when one starts within the hour ("standup 12m", "now standup"),
///               otherwise the time (so the macOS clock can go analog or hide)
///   right wing  the Claude meters ("5h 7%  wk 63%") while Sanduhr's numbers are fresh
/// A wing grows past the Wings setting when its text needs the room.
/// Click the island to open Desk's settings.
struct NotchWingsView: View {
    var model: DeskModel
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    /// How far down the black reaches: the notch or the menu bar, whichever is taller.
    let barHeight: CGFloat
    @AppStorage(DeskController.notchKey, store: .desk) private var enabled = false
    @AppStorage("notchWings", store: .desk) private var wings = 36.0
    @AppStorage("notchText", store: .desk) private var showText = true
    @AppStorage("notchTextColor", store: .desk) private var savedTextColor = "ffffff"
    /// The saved notch color, or the palette a widget proposal is previewing with (DeskInkPreview, while the notch follows it).
    private var textColor: String { DeskInkPreview.shared.notchResolved(saved: savedTextColor) }
    @AppStorage("font", store: .desk) private var savedFont: String?
    /// The Desk font as drawn: EsteFont Pro unless a font was picked (DeskFont, item 58).
    private var font: String { DeskFont.resolve(saved: DeskDesignPreview.shared.font ?? savedFont) }
    @AppStorage(NotchContent.Place.left.key, store: .desk) private var leftContent = NotchContent.Place.left.fallback
    @AppStorage(NotchContent.Place.right.key, store: .desk) private var rightContent = NotchContent.Place.right.fallback
    @AppStorage(NowPlayingIdle.key, store: .desk) private var idle = NowPlayingIdle.automatic
    /// Settings, Now Playing's "Style what's playing" (item 65c).
    @AppStorage(NowPlayingLooks.styleKey, store: .desk) private var styleSongs = false
    /// Notch, Camera and mic, Where they show (slice 2). Read through AVPlace.saved so a value
    /// 2.10.0 saved still draws where it drew; the stored key redraws the island on a change.
    @AppStorage(AVPlace.key, store: .desk) private var avPlaceRaw: String?
    private var avPlace: AVPlace { avPlaceRaw.flatMap(AVPlace.init(rawValue:)) ?? AVPlace.saved(in: UserDefaults.desk) }
    /// Settings, Now Playing's preview (item 68): the wings drawn with the island on, text on and
    /// these contents, whatever the Notch page says; nil everywhere else.
    var showing: Showing? = nil
    /// The top-center pill (NotchPill, issue #119): the two wings joined into one capsule with no
    /// camera gap and no top flares, centered in its window, for a screen without a notch. The
    /// content, the click to Settings and every wing's two-finger menu are the island's.
    var pill = false
    /// With `pill`, the width the capsule wants (`pillWidth`), reported whenever it changes and
    /// once on appear, 0 while nothing draws: the window sizes itself to it (DeskController).
    var onPillWidth: ((CGFloat) -> Void)? = nil

    /// What a preview draws in each wing.
    struct Showing: Equatable {
        var left: NotchContent
        var right: NotchContent
    }

    var body: some View {
        if enabled || showing != nil {
            // Read here so a track change (or a watcher) redraws at once, not at the next 15-second tick.
            let _ = model.nowPlaying
            let _ = model.watchers
            let _ = model.watcherIntroUntil
            let _ = model.avIndicators
            let _ = model.avSpot
            TimelineView(.periodic(from: .now, by: 15)) { context in
                let w = Self.layout(model: model, now: context.date, wings: wings, showText: showText || showing != nil,
                                    left: showing?.left ?? leftContent, right: showing?.right ?? rightContent, idle: idle,
                                    font: font, notchHeight: notchHeight, styleSongs: styleSongs,
                                    avPlace: avPlace)
                island(w)
                    .onChange(of: pill ? Self.pillWidth(w) : 0, initial: true) { _, width in
                        if pill { onPillWidth?(width) }
                    }
            }
        } else if pill {
            // The island switch is off: the pill has nothing to draw, and its window hides.
            Color.clear.onAppear { onPillWidth?(0) }
        }
    }

    /// The black island with its wings, or nothing while both wings are empty.
    @ViewBuilder
    private func island(_ w: Layout) -> some View {
        let left = w.leftText, right = w.rightText, size = w.size
        let wingL = w.left, wingR = w.right
        if w.totalLeft > 0 || w.totalRight > 0 {
            ZStack {
                IslandShape(flare: pill ? 0 : 8, radius: min(10, barHeight * 0.3))
                    .fill(Color.black)
                HStack(spacing: 0) {
                    wing(left, size, w.leftContent, place: .left, width: wingL).frame(width: max(0, wingL - 10), alignment: .trailing)
                    // Always in the row, 0 wide when empty: never inserted or removed (AVBesideSlot).
                    AVBesideSlot(model: model, side: .left, size: size, width: w.besideLeft)
                    Color.clear.frame(width: pill ? Self.pillGap : notchWidth + 20)
                    AVBesideSlot(model: model, side: .right, size: size, width: w.besideRight)
                    wing(right, size, w.rightContent, place: .right, width: wingR).frame(width: max(0, wingR - 10), alignment: .leading)
                }
            }
            .frame(width: pill ? Self.pillWidth(w) : notchWidth + w.totalLeft + w.totalRight, height: barHeight)
            .contentShape(Rectangle())
            .onTapGesture {
                DeskController.shared.showSettings(NotchIsland.clickSection(settingsOpen: SettingsWindowController.shared.isOpen))
            }
            .help(NotchIsland.clickOpens.linkTitle)
            // Last, so the island's click area moves with its drawing: an offset before
            // contentShape left the click area at the unshifted place, so the far end of
            // the wider wing (a paused Next button) drew where nothing took the click.
            // The pill has no camera to stay centered on: it sits in the middle of its window.
            .offset(x: pill ? 0 : (w.totalRight - w.totalLeft) / 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    /// The room between the pill's two wings, where the camera gap would be.
    static let pillGap: CGFloat = 12

    /// The pill's width for a layout: both wings and the gap between them, 0 when both wings are
    /// empty so the window hides instead of drawing a dot.
    static func pillWidth(_ w: Layout) -> CGFloat {
        let wings = w.totalLeft + w.totalRight
        return wings > 0 ? wings + pillGap : 0
    }

    /// One wing's text. Now playing takes its own clicks: a click plays or pauses, a two-finger
    /// click opens Previous, Play/Pause, Next and Now Playing Settings…; the rest of the island
    /// still opens Settings. A title too long for the wing scrolls through once (item 53b).
    @ViewBuilder
    private func wing(_ text: String?, _ size: CGFloat, _ content: NotchContent, place: NotchContent.Place,
                      width: CGFloat) -> some View {
        if content == .avIndicators, text != nil {
            avWing(size, place: place)
        } else if content == .nowPlaying, let text {
            nowPlayingWing(text, size, place: place, width: width)
        } else if content == .watchers, let text {
            watcherWing(text, size, place: place, width: width)
        } else {
            label(text, size, content: content)
        }
    }

    /// Now playing in a wing: the title, scrolling once when it doesn't fit (item 53b), and while
    /// paused a Next button at the wing's outer edge (item 53b). The title keeps its beginning
    /// visible; a click on it plays or pauses, a click on the button skips. Both carry the
    /// two-finger menu.
    private func nowPlayingWing(_ text: String, _ size: CGFloat, place: NotchContent.Place, width: CGFloat) -> some View {
        let state = model.nowPlaying?.state
        let side = NowPlayingWingLayout.nextSide(place, state: state)
        let room = NowPlayingWingLayout.textRoom(place, width: width, state: state, size: size)
        let parts = NowPlayingText.splitGlyph(text)
        let glyphGap = size * 0.3
        let glyphWidth = parts.glyph.map { Self.textWidth($0, size, font) + glyphGap } ?? 0
        let titleRoom = max(0, room - glyphWidth)
        let look = NowPlayingStyled.look(model.nowPlaying, on: styleSongs)
        return HStack(spacing: 0) {
            if side == .leading {
                nextButton(size)
                Spacer(minLength: NowPlayingWingLayout.wingSpacing)
            } else if place == .left {
                Spacer(minLength: 0)
            }
            // The play-state glyph stays put at the wing's inner end; only the title scrolls.
            HStack(spacing: glyphGap) {
                if let glyph = parts.glyph {
                    Text(glyph).font(.custom(font, size: size)).fixedSize()
                }
                ScrollOnceText(text: parts.rest, trackKey: NowPlayingScroll.trackKey(model.nowPlaying),
                               scrolls: NowPlayingScroll.scrolls(model.nowPlaying),
                               textWidth: NowPlayingStyled.width(parts.rest, size: size, font: font, look: look),
                               room: titleRoom, font: .custom(font, size: size),
                               plan: NowPlayingStyled.plan(parts.rest, look: look, family: font), size: size)
            }
                .foregroundStyle(LinearGradient.ink(NowPlayingStyled.ink(look, fallback: textColor)))
                .opacity(0.88)
                .frame(maxHeight: .infinity)
                .background(Color.black.opacity(DeskPointerMenu.hitPlateOpacity))
                .contentShape(Rectangle())
                .onTapGesture { NowPlayingController.shared.togglePlayPause() }
                .help(state == .paused ? "Play. Two-finger click for more." : "Play or pause. Two-finger click for more.")
            if side == .trailing {
                Spacer(minLength: NowPlayingWingLayout.wingSpacing)
                nextButton(size)
            } else if place == .right {
                Spacer(minLength: 0)
            }
        }
        .frame(width: max(0, width - NowPlayingWingLayout.wingInsets))
        .padding(place == .left ? .leading : .trailing, NowPlayingWingLayout.outerInset)
        // The whole wing is now playing's: a click in the gaps beside the title or Next lands here
        // and does nothing, instead of reaching the island's tap that opens Settings.
        .background(Color.black.opacity(DeskPointerMenu.hitPlateOpacity))
        .contentShape(Rectangle())
        .onTapGesture {}
        .contextMenu { NowPlayingMenuItems() }
    }

    /// The most urgent watcher in a wing (item 66): a click opens its link (https only), a
    /// two-finger click opens Dismiss, Dismiss All and Watchers Settings…. The whole wing takes the
    /// click, so a watcher without a link never opens Settings by accident.
    private func watcherWing(_ text: String, _ size: CGFloat, place: NotchContent.Place, width: CGFloat) -> some View {
        let top = model.watchers.first
        let room = width - NowPlayingWingLayout.wingInsets - WatcherLook.dotRoom(size)
        let scroll = model.watcherIntroUntil.map { until in
            WatcherScroll(key: "\(until.timeIntervalSince1970)", room: max(0, room),
                          textWidth: Self.textWidth(text, size, font))
        }
        return HStack(spacing: 0) {
            if place == .left { Spacer(minLength: 0) }
            NotchWatcherLine(text: text, state: top?.state ?? .running, size: size, font: font, ink: textColor,
                             scroll: scroll)
            if place == .right { Spacer(minLength: 0) }
        }
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(DeskPointerMenu.hitPlateOpacity))
        .contentShape(Rectangle())
        .onTapGesture { WatcherMenu.open(top) }
        .contextMenu { WatcherMenuItems(id: top?.id) }
        .help(top?.link != nil ? "Open. Two-finger click for more." : "Two-finger click for more.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(top.map { WatcherText.spoken($0, now: Date()) } ?? text)
    }

    /// The camera and mic indicators as a wing's content (item 67), at the wing's inner end by the
    /// camera. The whole wing takes the click (their menu), so it never opens Settings by accident.
    private func avWing(_ size: CGFloat, place: NotchContent.Place) -> some View {
        HStack(spacing: 0) {
            if place == .left { Spacer(minLength: 0) }
            AVIndicatorView(shown: model.avIndicators, size: size)
            if place == .right { Spacer(minLength: 0) }
        }
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(DeskPointerMenu.hitPlateOpacity))
        .contentShape(Rectangle())
        .onTapGesture { AVIndicatorMenu.popUpAtPointer(model.avIndicators) }
        .contextMenu { AVIndicatorMenuItems(shown: model.avIndicators) }
        .help("Camera and microphone in use. Click for more.")
    }

    /// The paused wing's Next button: its own click area, the wing's height.
    private func nextButton(_ size: CGFloat) -> some View {
        Image(systemName: "forward.end.fill")
            .font(.system(size: size * 0.8, weight: .semibold))
            .foregroundStyle(LinearGradient.ink(textColor))
            .opacity(0.88)
            .frame(width: NowPlayingWingLayout.nextWidth(size))
            .frame(maxHeight: .infinity)
            // contentShape only routes clicks inside SwiftUI; the window server gives this
            // transparent window a click only where a pixel is drawn, so a click between the
            // glyph's strokes (or beside it, past the island's black) fell through to the menu
            // bar. The faint plate draws a pixel under the whole button (DeskPointerMenu).
            .background(Color.black.opacity(DeskPointerMenu.hitPlateOpacity))
            .contentShape(Rectangle())
            .onTapGesture { NowPlayingController.shared.next() }
            .help("Next")
            .accessibilityElement()
            .accessibilityLabel("Next")
            .accessibilityAddTraits(.isButton)
    }

    private func styledLine(_ line: String, content: NotchContent, size: CGFloat) -> some View {
        NotchMessageText.line(line, content: content, message: model.oneLineMessage, font: font, size: size)
    }

    private func label(_ text: String?, _ size: CGFloat, content: NotchContent) -> some View {
        styledLine(text ?? "", content: content, size: size)
            .foregroundStyle(LinearGradient.ink(textColor))
            .opacity(0.88)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    /// Wing widths and texts, shared with the strip under the notch so both draw one shape. The
    /// contents are what each wing actually shows (NotchContent.effective): a wing on Now playing
    /// with nothing to show draws, sizes and clicks as its When nothing is playing choice.
    /// `left` and `right` are the wings; `besideLeft` and `besideRight` the room the camera and mic
    /// indicators add beside the camera (item 67), 0 when they aren't there.
    struct Layout: Equatable {
        let left: CGFloat; let right: CGFloat; let leftText: String?; let rightText: String?; let size: CGFloat
        var leftContent: NotchContent = NotchContent.Place.left.fallback
        var rightContent: NotchContent = NotchContent.Place.right.fallback
        var besideLeft: CGFloat = 0
        var besideRight: CGFloat = 0
        /// Everything left and right of the notch: the island is the notch plus both.
        var totalLeft: CGFloat { left + besideLeft }
        var totalRight: CGFloat { right + besideRight }
    }

    /// The notch text size for a notch this tall.
    static func textSize(_ notchHeight: CGFloat) -> CGFloat { max(10, notchHeight * 0.42) }

    /// Empty wings collapse (item 72, slice 4, F25; open question 3 decided 2026-10-11): with Text
    /// beside the camera on, a wing whose content has nothing to show (Claude meters with no fresh
    /// numbers and the sign-in line off, Message with no line, a meeting-or-meters wing with
    /// neither) is 0 wide and draws nothing, so the island shrinks to the camera on that side. The
    /// chosen width (Extra width each side) comes back with the content. Two choices keep their
    /// width: Nothing, picked on purpose as a plain black wing, and Text beside the camera off,
    /// the island without text.
    ///
    /// A wing showing the Claude meters holds its width while their emptiness is only a moment:
    /// during an account switch's fade (`metersPending`, the old numbers veiled) and before a key's
    /// first fetch. Only a wing empty by its content folds.
    static func collapses(_ text: String?, _ content: NotchContent, showText: Bool,
                          metersPending: Bool = false) -> Bool {
        guard showText, text == nil, content != .nothing else { return false }
        if metersPending, content == .meters || content == .meetingOrMeters { return false }
        return true
    }

    static func layout(model: DeskModel, now: Date, wings: Double, showText: Bool,
                       left savedLeft: NotchContent, right savedRight: NotchContent, idle: NowPlayingIdle,
                       font: String, notchHeight: CGFloat,
                       styleSongs: Bool = NowPlayingStyled.savedOn,
                       avPlace: AVPlace = AVPlace.saved(in: UserDefaults.desk)) -> Layout {
        let leftContent = NotchContent.effective(savedLeft, at: .left, nowPlaying: model.nowPlaying, idle: idle,
                                                 watchers: model.watchers, indicators: model.avIndicators,
                                                 avPlace: avPlace)
        let rightContent = NotchContent.effective(savedRight, at: .right, nowPlaying: model.nowPlaying, idle: idle,
                                                  watchers: model.watchers, indicators: model.avIndicators,
                                                  avPlace: avPlace)
        // Camera and mic draws no text: "" marks a wing that shows them (sized below).
        let left = showText ? (leftContent == .avIndicators ? "" : text(leftContent, at: .left, model: model, now: now)) : nil
        let right = showText ? (rightContent == .avIndicators ? "" : text(rightContent, at: .right, model: model, now: now)) : nil
        let size = textSize(notchHeight)
        let state = model.nowPlaying?.state
        // A styled song (item 65c) is measured as drawn: the glyph plain, the title in its style.
        let look = NowPlayingStyled.look(model.nowPlaying, on: styleSongs)
        func measure(_ text: String?, _ content: NotchContent) -> CGFloat {
            guard content == .nowPlaying, look != nil, let text else { return textWidth(text, size, font) }
            let parts = NowPlayingText.splitGlyph(text)
            let glyph = parts.glyph.map { textWidth($0, size, font) + size * 0.3 } ?? 0
            return glyph + NowPlayingStyled.width(parts.rest, size: size, font: font, look: look)
        }
        func wingWidth(_ text: String?, _ content: NotchContent, _ place: NotchContent.Place) -> CGFloat {
            // Nothing to show: no black slab, the island gives the room back (slice 4, F25).
            if collapses(text, content, showText: showText, metersPending: model.metersPending(now: now)) { return 0 }
            // A paused now playing also makes room for its Next button (item 53b).
            // A watcher also makes room for its dot (item 66).
            // The camera and mic indicators are their own width (item 67).
            let dot = content == .watchers && text != nil ? WatcherLook.dotRoom(size)
                : content == .avIndicators && text != nil ? AVIndicatorLayout.contentWidth(model.avIndicators, size: size) : 0
            return NowPlayingWingLayout.wingWidth(
                textWidth: measure(text, content) + dot, place: place,
                state: NowPlayingWingLayout.sizingState(content, hasText: text != nil, state: state),
                size: size, minimum: wings, maximum: maxWings)
        }
        let beside = AVIndicatorLayout.besideRoom(model.avIndicators, size: size)
        return Layout(left: wingWidth(left, leftContent, .left),
                      right: wingWidth(right, rightContent, .right),
                      leftText: left, rightText: right, size: size,
                      leftContent: leftContent, rightContent: rightContent,
                      besideLeft: model.avSpot == .beside(.left) ? beside : 0,
                      besideRight: model.avSpot == .beside(.right) ? beside : 0)
    }

    private static func text(_ content: NotchContent, at place: NotchContent.Place,
                             model: DeskModel, now: Date) -> String? {
        content.text(at: place, meetings: model.meetings, meters: model.claudeCompact,
                     message: model.oneLineMessage, nowPlaying: model.nowPlaying, watchers: model.watchers,
                     watcherIntro: model.watcherIntroUntil != nil, now: now)
    }

    /// The text's width in the notch font: what the wings grow by and what a now playing title
    /// scrolls against.
    static func textWidth(_ text: String?, _ size: CGFloat, _ font: String) -> CGFloat {
        guard let text, !text.isEmpty else { return 0 }
        // The setting holds a family name; measure with that family's regular face.
        let nsFont = NSFontManager.shared.font(withFamily: font, traits: [], weight: 5, size: size)
            ?? NSFont(name: font, size: size) ?? NSFont.systemFont(ofSize: size)
        return ceil((text as NSString).size(withAttributes: [.font: nsFont]).width)
    }

    /// Widest a wing can get, so the window never needs resizing.
    static let maxWings: CGFloat = 180

    /// How far the wings' window reaches past the notch on each side: the widest wing, the camera
    /// and mic indicators beside the camera (item 67) and the flare. The window (DeskController)
    /// and Settings, Notch's preview (item 68) are this wide.
    static func windowPad(notchHeight: CGFloat) -> CGFloat {
        maxWings + AVIndicatorLayout.maxRoom(textSize(notchHeight)) + 12
    }
}

/// The now playing menu as SwiftUI items, for the notch wings' context menu (the Desk uses
/// NowPlayingController.menu(), an NSMenu, from its event monitors).
struct NowPlayingMenuItems: View {
    var body: some View {
        let controller = NowPlayingController.shared
        Button("Previous") { controller.previous() }
        Button(controller.state == .playing ? "Pause" : "Play") { controller.togglePlayPause() }
        Button("Next") { controller.next() }
        Divider()
        SettingsLinkButton(.nowPlaying)
    }
}
