import AppKit
import Foundation
import CoreGraphics

/// One interactive piece of the Desk as the clicks and state.yaml's `desk_frames` see it: its
/// kind, a key (a limit's raw value, a meeting row's index; never a title or a label) and its
/// frame in the Desk window's coordinates (top-left origin, as `pointerInWindow()` gives them).
struct DeskElement: Equatable {
    enum Kind: String, CaseIterable {
        case meetingRow = "meeting_row"
        case note
        case account
        case meterRow = "meter_row"
        case meters
        /// The meeting list as a whole: it holds the rows and the note, and takes no click itself.
        case meetings
        /// Now playing (item 53): the Desk line (key "desk") or the strip under the camera (key
        /// "strip"). A click plays or pauses, a two-finger click opens its menu.
        case nowPlaying = "now_playing"
        /// The Next button beside the strip's now playing while paused (item 53b, key "strip"):
        /// a click skips, a two-finger click opens now playing's menu.
        case nowPlayingNext = "now_playing_next"
        /// A watcher (item 66): a Desk row (key: its index, "0" to "3") or the strip under the camera
        /// (key "strip"). A click opens its link, a two-finger click opens the watcher menu.
        case watcher
        /// The camera and mic indicators in the strip under the camera (item 67, key "strip"). A click
        /// or a two-finger click opens their read-only menu.
        case avIndicators = "av_indicators"
        /// The clock, time and date. Only while "Clock and message take clicks" is on
        /// (DeskPieceClicks): a plain click does nothing, a two-finger click opens the shared menu
        /// with Desk Look Settings….
        case clock
        /// The message piece as a whole: the usual line, a special day's stack, or the line taking
        /// its turn. Only while the switch is on: a plain click does nothing, a two-finger click
        /// opens the shared menu with Edit Messages….
        case message
        /// The claude line, the account name inside it keeping its own click. Only while the
        /// switch is on: a plain click does nothing, a two-finger click opens the shared menu.
        case claudeLine = "claude_line"
        /// One button of the Launcher (key: its index, "0" to "7"). Always takes clicks, whatever
        /// DeskPieceClicks says, like now playing: a click opens its app or link, a two-finger click
        /// opens the shared menu with Launcher Settings…. The space between buttons passes clicks on.
        case launcherButton = "launcher_button"
    }

    var kind: Kind
    /// The tier's raw value for a meter row, the row's index ("0", "1") for a meeting row, nil
    /// for the rest.
    var key: String?
    var frame: CGRect
    /// Takes a click. A meeting row without a join link is drawn but takes none, and the
    /// meetings block never does.
    var clickable = true
    /// The slant of the stack the element sits in (the fold), nil when the stack stands upright.
    /// `frame` stays the unslanted layout frame; the click area is its slanted quad (`DeskHitTest.quad`).
    var fold: DeskFold?

    /// The element's frame as drawn: the box around its slanted quad, or `frame` when upright.
    var drawnFrame: CGRect {
        guard let fold, !frame.isEmpty else { return frame }
        return fold.quad(of: frame).bounds
    }
}

/// Which Desk element is under a point (item 41). One pure answer for the mouse-through switch,
/// left clicks and two-finger clicks, so they can never disagree about what the pointer is over.
enum DeskHitTest {
    /// First match wins, in this order: the small targets sit inside or beside the big ones.
    /// The clock, the message and the claude line come last: the account name sits inside the line.
    static let priority: [DeskElement.Kind] = [.meetingRow, .note, .account, .meterRow, .meters, .watcher, .avIndicators, .nowPlayingNext, .nowPlaying,
                                               .launcherButton, .clock, .message, .claudeLine]

    /// How far past its frame each kind still takes the click, in points (horizontal, vertical):
    /// a little slack, so the gaps between letters and the line above or below still count.
    static func slack(_ kind: DeskElement.Kind) -> CGSize {
        switch kind {
        case .meetingRow, .note, .meterRow, .nowPlaying, .watcher, .avIndicators, .clock, .message:
            return CGSize(width: 8, height: 4)
        case .account: return CGSize(width: 4, height: 2)
        // The line sits one column gap (10) above the meters, whose slack is 6.
        case .claudeLine: return CGSize(width: 8, height: 2)
        case .nowPlayingNext: return CGSize(width: 4, height: 4)
        // No slack: the gap between buttons is the desktop's (LauncherLayout.button(at:) does the same).
        case .launcherButton: return .zero
        case .meters, .meetings: return CGSize(width: 8, height: 6)
        }
    }

    /// The element's click area: its frame and the slack. Empty for an empty frame (not drawn,
    /// or its frame never arrived), so it never takes a click.
    static func area(_ element: DeskElement) -> CGRect {
        guard !element.frame.isEmpty else { return .null }
        let s = slack(element.kind)
        return element.frame.insetBy(dx: -s.width, dy: -s.height)
    }

    /// The element's click area as drawn: `area` sheared with its stack (the fold), so a click
    /// follows the slant. An upright element's quad is `area`. nil for an empty frame.
    static func quad(_ element: DeskElement) -> DeskQuad? {
        let a = area(element)
        guard !a.isNull, !a.isEmpty else { return nil }
        guard let fold = element.fold else { return DeskQuad.of(a) }
        return fold.quad(of: a)
    }

    /// True when `point` is inside the element's click area, slanted with its stack.
    static func contains(_ element: DeskElement, _ point: CGPoint) -> Bool {
        guard let fold = element.fold else { return area(element).contains(point) }
        let a = area(element)
        guard !a.isNull, !a.isEmpty else { return false }
        return DeskFold.contains(fold.quad(of: a), point)
    }

    /// The clickable element under `point`, by `priority`; nil where Desk lets the mouse through.
    static func element(at point: CGPoint, in elements: [DeskElement]) -> DeskElement? {
        for kind in priority {
            if let hit = elements.first(where: { $0.kind == kind && $0.clickable && contains($0, point) }) {
                return hit
            }
        }
        return nil
    }

    /// True when the hit is the meters or one of their rows: the two-finger limit menu.
    static func isMeters(_ element: DeskElement?) -> Bool {
        element?.kind == .meters || element?.kind == .meterRow
    }

    /// True when a two-finger click on the hit opens a Desk menu: the meters' limit menu, now
    /// playing's, a watcher's, the indicators', or the shared menu (hasSharedMenu).
    static func hasMenu(_ element: DeskElement?) -> Bool {
        isMeters(element) || element?.kind == .nowPlaying || element?.kind == .nowPlayingNext
            || element?.kind == .watcher || element?.kind == .avIndicators || hasSharedMenu(element)
    }

    /// True when a two-finger click on the hit opens the shared menu (SanduhrMenu, with Arrange
    /// Desk…): a meeting row, the calendar note and the claude line's account name (item 60), and
    /// the clock, the message and the claude line while they take clicks.
    static func hasSharedMenu(_ element: DeskElement?) -> Bool {
        switch element?.kind {
        case .meetingRow, .note, .account, .clock, .message, .claudeLine, .launcherButton: return true
        default: return false
        }
    }

    /// The watcher a hit on a watcher element stands for: the strip's is the most urgent, a Desk
    /// row's is the one at its index. `shown` is the model's ordered list.
    static func watcher(_ element: DeskElement?, in shown: [Watcher]) -> Watcher? {
        guard let element, element.kind == .watcher, let key = element.key else { return nil }
        if key == "strip" { return shown.first }
        guard let i = Int(key), shown.indices.contains(i) else { return nil }
        return shown[i]
    }
}

/// What DeskView draws, worked out from the same settings and model state it reads, so a piece
/// that is drawn but never reported its frame shows up as an empty frame instead of not at all.
enum DeskElements {
    /// One meeting row as the elements need it: its id (to find its frame) and whether it has a
    /// join link. Never its title.
    struct Row: Equatable {
        var id: String
        var hasLink: Bool
    }

    /// The model's side: what there is to draw, and the frames the view reported.
    struct Input {
        /// The widgets the layout places (DeskLayout.placed).
        var placed: Set<String> = []
        var meterTiers: [Tier] = []
        var signInNeeded = false
        var switchNote = false
        /// Two or more accounts: the claude line draws the label as its own element.
        var hasAccount = false
        var calendarNote = false
        var rows: [Row] = []
        var metersFrame: CGRect = .zero
        var meterRowFrames: [Tier: CGRect] = [:]
        var accountFrame: CGRect = .zero
        var noteFrame: CGRect = .zero
        var meetingsFrame: CGRect = .zero
        var rowFrames: [String: CGRect] = [:]
        /// The Desk's now playing element is drawn: the layout places it and a track shows.
        var nowPlayingLine = false
        var nowPlayingFrame: CGRect = .zero
        /// The strip under the camera shows now playing (Desk's notch strip).
        var nowPlayingStrip = false
        var stripFrame: CGRect = .zero
        /// The strip's Next button shows (now playing there, paused).
        var nowPlayingStripNext = false
        var stripNextFrame: CGRect = .zero
        /// The Desk's watcher rows that draw, by watcher id in order (item 66; up to four).
        var watcherRows: [String] = []
        var watcherRowFrames: [String: CGRect] = [:]
        /// The strip under the camera shows the watcher line.
        var watcherStrip = false
        var stripWatcherFrame: CGRect = .zero
        /// The strip under the camera shows the camera and mic indicators (item 67).
        var avStrip = false
        var stripAVFrame: CGRect = .zero
        /// "Clock and message take clicks" (DeskPieceClicks): off, none of the three below is an
        /// element and they let every click through, as before.
        var piecesTakeClicks = false
        var clockFrame: CGRect = .zero
        /// The message piece draws something: a usual line, a special day's lines, or turns.
        var messageDrawn = false
        var messageFrame: CGRect = .zero
        /// The claude line draws something: the line, or a switch's note on its own.
        var claudeLineDrawn = false
        var claudeLineFrame: CGRect = .zero
        /// How many Launcher buttons draw (the piece is placed and has buttons), and each one's
        /// frame by index. Always click areas: DeskPieceClicks does not gate them.
        var launcherCount = 0
        var launcherFrames: [Int: CGRect] = [:]
    }

    /// Every element DeskView draws, block before its rows, frames as reported (.zero when none
    /// arrived). Meter rows are keyed by tier, meeting rows by index.
    static func build(_ input: Input) -> [DeskElement] {
        var out: [DeskElement] = []
        if input.placed.contains("claude"), input.hasAccount {
            out.append(DeskElement(kind: .account, frame: input.accountFrame))
        }
        // The meters block draws for rows, the sign-in line, or a switch's note that has no
        // claude line to sit on (DeskView.meters).
        let noteOnMeters = input.switchNote && !input.placed.contains("claude")
        if input.placed.contains("meters"), !input.meterTiers.isEmpty || input.signInNeeded || noteOnMeters {
            out.append(DeskElement(kind: .meters, frame: input.metersFrame))
            for tier in input.meterTiers {
                out.append(DeskElement(kind: .meterRow, key: tier.rawValue,
                                       frame: input.meterRowFrames[tier] ?? .zero))
            }
        }
        if input.placed.contains("meetings") {
            out.append(DeskElement(kind: .meetings, frame: input.meetingsFrame, clickable: false))
            if input.calendarNote {
                out.append(DeskElement(kind: .note, frame: input.noteFrame))
            } else {
                for (i, row) in input.rows.enumerated() {
                    out.append(DeskElement(kind: .meetingRow, key: String(i),
                                           frame: input.rowFrames[row.id] ?? .zero, clickable: row.hasLink))
                }
            }
        }
        if input.nowPlayingLine {
            out.append(DeskElement(kind: .nowPlaying, key: "desk", frame: input.nowPlayingFrame))
        }
        if input.nowPlayingStrip {
            out.append(DeskElement(kind: .nowPlaying, key: "strip", frame: input.stripFrame))
            if input.nowPlayingStripNext {
                out.append(DeskElement(kind: .nowPlayingNext, key: "strip", frame: input.stripNextFrame))
            }
        }
        for (i, id) in input.watcherRows.enumerated() {
            out.append(DeskElement(kind: .watcher, key: String(i), frame: input.watcherRowFrames[id] ?? .zero))
        }
        if input.watcherStrip {
            out.append(DeskElement(kind: .watcher, key: "strip", frame: input.stripWatcherFrame))
        }
        if input.avStrip {
            out.append(DeskElement(kind: .avIndicators, key: "strip", frame: input.stripAVFrame))
        }
        if input.placed.contains(LauncherModel.widget) {
            for i in 0..<input.launcherCount {
                out.append(DeskElement(kind: .launcherButton, key: String(i), frame: input.launcherFrames[i] ?? .zero))
            }
        }
        if input.piecesTakeClicks {
            if input.placed.contains("clock") {
                out.append(DeskElement(kind: .clock, frame: input.clockFrame))
            }
            if input.placed.contains("message"), input.messageDrawn {
                out.append(DeskElement(kind: .message, frame: input.messageFrame))
            }
            if input.placed.contains("claude"), input.claudeLineDrawn {
                out.append(DeskElement(kind: .claudeLine, frame: input.claudeLineFrame))
            }
        }
        return out
    }
}

/// Checks the Desk's reported geometry (state.yaml's `desk_frames_ok`): every drawn element has
/// a non-empty frame inside the Desk window, the rows lie within their block, and no two click
/// areas of different kinds overlap. The first problem found is the answer, worded with kinds
/// and keys only.
enum DeskFrameCheck {
    /// Rounding room, in points: SwiftUI frames land on fractions.
    static let tolerance: CGFloat = 0.5

    /// The block a row must lie within.
    static func parent(_ kind: DeskElement.Kind) -> DeskElement.Kind? {
        switch kind {
        case .meterRow: return .meters
        case .meetingRow, .note: return .meetings
        // The account name is part of the claude line, when the line is an element at all.
        case .account: return .claudeLine
        default: return nil
        }
    }

    /// nil when the geometry holds, else the first problem ("meters frame empty").
    static func problem(_ elements: [DeskElement], window: CGSize) -> String? {
        let bounds = CGRect(origin: .zero, size: window).insetBy(dx: -tolerance, dy: -tolerance)
        for e in elements {
            if e.frame.isEmpty { return "\(name(e)) frame empty" }
            if !bounds.contains(e.drawnFrame) { return "\(name(e)) off the Desk window" }
        }
        for e in elements {
            guard let p = parent(e.kind), let block = elements.first(where: { $0.kind == p }) else { continue }
            if !block.frame.insetBy(dx: -tolerance, dy: -tolerance).contains(e.frame) {
                return "\(name(e)) outside \(p.rawValue)"
            }
        }
        let clickable = elements.filter(\.clickable)
        for (i, a) in clickable.enumerated() {
            for b in clickable[(i + 1)...] where a.kind != b.kind && !nested(a.kind, b.kind) {
                if overlapping(a, b) {
                    return "\(name(a)) overlaps \(name(b))"
                }
            }
        }
        return nil
    }

    /// A row and its own block share their area by design.
    private static func nested(_ a: DeskElement.Kind, _ b: DeskElement.Kind) -> Bool {
        parent(a) == b || parent(b) == a
    }

    /// Click areas of two elements overlap. Within one stack the slant moves both alike, so the
    /// unslanted areas decide; across stacks, the boxes around the slanted areas do.
    static func overlapping(_ a: DeskElement, _ b: DeskElement) -> Bool {
        if a.fold == b.fold { return overlaps(DeskHitTest.area(a), DeskHitTest.area(b)) }
        func box(_ e: DeskElement) -> CGRect {
            DeskHitTest.quad(e)?.bounds ?? .null
        }
        return overlaps(box(a), box(b))
    }

    /// More than the tolerance in both directions: click areas that only touch do not overlap.
    static func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let both = a.intersection(b)
        return !both.isNull && both.width > tolerance && both.height > tolerance
    }

    /// "meters", "meter_row five_hour", "meeting_row 0".
    static func name(_ e: DeskElement) -> String {
        e.key.map { "\(e.kind.rawValue) \($0)" } ?? e.kind.rawValue
    }
}

/// When Desk watches the pointer closely (item 42). The window takes the mouse only over a click
/// area (DeskHitTest), and normally learns where the pointer is from mouse-moved events. Those
/// can miss the moment the pointer arrives (the last event fell just short, the layout moved
/// under a still pointer, the frames arrived after launch), and a two-finger click then reaches
/// the Finder. So while the pointer is within `reach` of a Desk block, Desk also checks it on a
/// short timer; anywhere else nothing polls.
enum DeskPointerWatch {
    /// How far around each block the close watch starts, in points.
    static let reach: CGFloat = 48
    /// The close watch's tick: well under the time from arriving to clicking.
    static let interval: TimeInterval = 0.05

    /// True when `point` is within `reach` of any of `frames` (the Desk blocks as reported:
    /// meters, the account name, the calendar note, the meeting list). Empty frames never count.
    static func near(_ point: CGPoint, frames: [CGRect]) -> Bool {
        frames.contains { !$0.isEmpty && $0.insetBy(dx: -reach, dy: -reach).contains(point) }
    }

    /// The moving click areas (walking Launcher sprites) within `reach` of `point`: the close watch re-runs the
    /// mouse-through pass when these change, not when a sprite moves anywhere on the Desk. None without a pointer.
    static func liveNear(_ live: [Int: CGRect], pointer point: CGPoint?) -> [Int: CGRect] {
        guard let point else { return [:] }
        return live.filter { !$0.value.isEmpty && $0.value.insetBy(dx: -reach, dy: -reach).contains(point) }
    }
}

/// "Clock and message take clicks" (Settings, Desk, Look). On, the clock, the message and the
/// claude line draw the faint hit plate (DeskPointerMenu) and become click areas, so a two-finger
/// click there opens Sanduhr's menu instead of the Finder's. The price is the desktop icons right
/// beneath them, which the window covers while the pointer is there. Off, all three let every
/// click through, exactly as before. An absent key reads on, so a Desk from before the switch
/// keeps its clicks; DeskFirstRun writes it off for a new install.
/// Where the Desk window sits (Settings, Desk, Clicks's "Keep the Desk under desktop icons"):
/// just below normal windows, as it always has, or in the desktop layer under Finder's icons,
/// so files on the desktop sit on top of the Desk's text instead of under it. Under the icons
/// the Desk window itself takes no clicks: Finder's icon window covers the whole screen above
/// it, and on recent macOS a click there counts as clicking the wallpaper. The click layer
/// (DeskClickLayer) stays at the old level with the small pieces' click areas, so those keep
/// working; the big pieces' menus wait until the Desk is back above the icons.
enum DeskLayer {
    /// Desk suite key (com.626labs.sanduhr.desk).
    static let key = "underIcons"
    static let defaultOn = false

    static let title = "Keep the Desk under desktop icons"
    static let caption = "Files on the desktop sit on top of the Desk's text. Meeting rows, watchers, now playing and the account name still take their clicks, a file over one of them included. The clock, the message and the meters let every click through to the files, so their menus wait until this is off."

    static func isOn(in store: DefaultsStore) -> Bool {
        store.object(forKey: key) as? Bool ?? defaultOn
    }

    static func set(_ on: Bool, in store: DefaultsStore) {
        store.set(on, forKey: key)
    }

    /// The window level for the choice: one above the desktop (under Finder's icons, which sit
    /// twenty above it) when under the icons, else one below normal windows.
    static func level(underIcons: Bool) -> NSWindow.Level {
        underIcons
            ? NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            : NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue - 1)
    }
}

enum DeskPieceClicks {
    /// Desk suite key (com.626labs.sanduhr.desk).
    static let key = "piecesTakeClicks"
    static let defaultOn = true

    static let title = "Clock and message take clicks"
    static let caption = "Desktop icons under the clock or message can't be clicked while this is on. On: two-finger click them for Sanduhr's menu."

    static func isOn(in store: DefaultsStore) -> Bool {
        store.object(forKey: key) as? Bool ?? defaultOn
    }

    static func set(_ on: Bool, in store: DefaultsStore) {
        store.set(on, forKey: key)
    }

    /// The item a piece's two-finger menu has above the shared items, and the Settings page it opens.
    static func menuItem(_ kind: DeskElement.Kind) -> (title: String, section: SettingsSection)? {
        switch kind {
        case .clock: return (SettingsSection.deskLook.linkTitle, .deskLook)
        case .message: return ("Edit Messages…", .message)
        case .launcherButton: return ("Launcher Settings…", .launcher)
        default: return nil
        }
    }
}

/// File drags across the Desk. A drag that started somewhere else (a file picked up on the
/// desktop) must reach whatever lies under the plates when it is dropped, so while a mouse button
/// is down the window keeps whatever it was doing when the button went down: ignoring the mouse
/// stays ignoring, and the plates never become a drop target mid-drag. A press on a piece itself
/// keeps the window taking the mouse until the button comes up.
enum DeskPointerDrag {
    /// Whether the window takes the mouse now: `wanted` (over a click area) when no button is
    /// down, else what it was already doing.
    static func takesMouse(wanted: Bool, buttonDown: Bool, takingNow: Bool) -> Bool {
        buttonDown ? takingNow : wanted
    }
}
