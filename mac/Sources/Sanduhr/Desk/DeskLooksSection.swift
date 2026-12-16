import AppKit
import ImageIO
import SwiftUI

// The Looks gallery (2.49, spec 6): five cards in Settings, Desk Layout, and the same card, small, in setup.
// A card is a button that only calls `DeskLookApplier`; nothing here writes a Desk key.

extension DeskLookCopy {
    /// The mark on the card of the look the Desk is now.
    static let onYourDesk = "On your Desk"
}

// MARK: - The card's words

/// What a card says, apart from how it looks: the look's name and blurb, at most one fit note, whether it is the Desk
/// now, and the label VoiceOver speaks. Pure data, so the words are tested without a view.
struct DeskLookCardModel: Equatable {
    let id: String
    let name: String
    let blurb: String
    let accessibilityLabel: String
    /// The first of the fit's notes (the font before the ink), nil when the look fits as designed.
    let note: String?
    /// What the look shows that has nothing to draw yet ("The Launcher needs buttons."), after the note.
    var needs: [String] = []
    let isCurrent: Bool

    /// The five cards, in the catalog's order, each fitted by `fit` (the applier's own fit, so a card says what a click
    /// does). The card for the look the Desk is untouched in is current.
    @MainActor
    static func cards(applier: DeskLookApplier, launcherHasButtons: Bool = !LauncherStore.shared.model.isEmpty,
                      fit: (DeskReadyLook) -> DeskLookFit.Result) -> [DeskLookCardModel] {
        let current = applier.currentLookID()
        return DeskReadyLooks.all.map { look in
            let note = fit(look).notes.first
            let isCurrent = look.id == current
            var label = "\(look.name) look. \(look.blurb)"
            if let note { label += " \(note)" }
            let needs = DeskLookFit.needs(look, launcherHasButtons: launcherHasButtons)
            for need in needs { label += " \(need)" }
            if isCurrent { label += " \(DeskLookCopy.onYourDesk)." }
            return DeskLookCardModel(id: look.id, name: look.name, blurb: look.blurb, accessibilityLabel: label,
                                     note: note, needs: needs, isCurrent: isCurrent)
        }
    }
}

// MARK: - The wallpaper crop

/// The picture behind a card: the main display's wallpaper, decoded small and held in memory only. It follows the
/// reader's rule (never a file under Desktop, Documents, Downloads or iCloud Drive, decided on the path string, so
/// no folder prompt) and its `.madesktop` resolution. No readable picture is nil, and the card shows flat dark gray.
enum DeskLookCrop {
    /// The longest side of the decoded picture, in pixels: enough for a card on a Retina display.
    static let maxPixels = 320

    static func image(url: URL?, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> CGImage? {
        guard let url, !DeskWallpaperReader.isProtected(url, home: home),
              let picture = DeskWallpaperReader.resolve(url), !DeskWallpaperReader.isProtected(picture, home: home),
              let source = CGImageSourceCreateWithURL(picture as CFURL, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// The menu bar display's wallpaper, the display the Desk's main window sits on.
    @MainActor
    static func mainDisplay() -> CGImage? {
        image(url: NSScreen.screens.first.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) })
    }
}

// MARK: - The screen a card draws

/// The main display as a card's piece map needs it: its size, the menu bar, the Dock and the notch, the way the
/// Settings preview reads them.
struct DeskLookScreen {
    var size: CGSize
    var menuBar: CGFloat
    var dock: DockPrefs
    var dockReach: CGFloat
    var notch: CGRect?

    @MainActor
    static func current() -> DeskLookScreen {
        let screen = NSScreen.screens.first
        let live = DeskController.shared.model
        let prefs = DockFollower.readPrefs()
        return DeskLookScreen(
            size: screen?.frame.size ?? CGSize(width: 1512, height: 982),
            menuBar: screen.map { $0.frame.maxY - $0.visibleFrame.maxY } ?? 24,
            dock: prefs, dockReach: prefs.autohide ? 0 : live.dockInsets.amount(on: prefs.side), notch: live.notchRect)
    }
}

extension DeskLayoutMap.Fitted {
    /// A fit as a card draws it. The look's layout string comes from the same merge an apply uses, over a blank Desk,
    /// so the card shows the pieces the click would place and nothing of the Desk as it is.
    @MainActor
    init(look: DeskReadyLook, fit: DeskLookFit.Result) {
        let blank = DeskDesignLook(arrangement: DeskArrangement(), font: nil, ink: DeskDesignLook.defaultInk,
                                   plate: false, shadow: true)
        let design = fit.design
        self.init(layout: DeskLookApplier.applied(fit, over: blank).arrangement.string,
                  ink: Color.inkStops(fit.messageColor, fallback: DeskDesignLook.defaultInk), name: look.name,
                  family: design.font?.family ?? "", plate: design.plate == true, glow: Self.glowStrength(design.glow))
    }

    /// The glow on a card, as a strength: a card is a few dozen points wide, so the Desk's blur radius (6 to 22
    /// points) would swallow the type. The strength is held to 40 percent of the look's, never under the weakest.
    private static func glowStrength(_ glow: DeskGlow?) -> Double? {
        switch glow ?? .off {
        case .off: return nil
        case .on: return max(DeskGlow.range.lowerBound, DeskGlow.defaultStrength * 0.4)
        case .strength(let s): return max(DeskGlow.range.lowerBound, s * 0.4)
        }
    }
}

// MARK: - The card

/// One look as a button: the wallpaper crop with the piece map, then the look's name as the title, the
/// blurb and at most one fit note, and "On your Desk" with a check on the look the Desk is now. `compact` (setup)
/// is the name over the crop and nothing else. Return, Space, a click and VoiceOver's press all run `action`; focus
/// alone never does.
struct DeskLookCard: View {
    let look: DeskReadyLook
    let model: DeskLookCardModel
    let fit: DeskLookFit.Result
    let crop: CGImage?
    let screen: DeskLookScreen
    var compact = false
    let action: () -> Void

    /// The width of a compact card in setup's strip.
    static let compactWidth: CGFloat = 128

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                DeskLookPicture(look: look, model: model, fit: fit, crop: crop, screen: screen, compact: compact)
                if !compact { DeskLookCaption(model: model, family: fit.design.font?.family ?? "") }
            }
            .padding(compact ? 4 : 8)
            .frame(width: compact ? Self.compactWidth : nil, alignment: .topLeading)
            .frame(maxWidth: compact ? nil : .infinity, alignment: .topLeading)
        }
        .buttonStyle(DeskLookCardButtonStyle(isCurrent: model.isCurrent))
        .accessibilityLabel(model.accessibilityLabel)
    }
}

/// The crop, and over it the name (compact) or the piece map (full).
private struct DeskLookPicture: View {
    let look: DeskReadyLook
    let model: DeskLookCardModel
    let fit: DeskLookFit.Result
    let crop: CGImage?
    let screen: DeskLookScreen
    let compact: Bool

    var body: some View {
        DeskLookBackdrop(crop: crop)
            .aspectRatio(screen.size.width / max(1, screen.size.height), contentMode: .fit)
            .overlay { content }
            .overlay(alignment: .topTrailing) { if compact && model.isCurrent { DeskLookCheck() } }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        let fitted = DeskLayoutMap.Fitted(look: look, fit: fit)
        if compact {
            DeskLookName(fitted: fitted)
        } else {
            GeometryReader { geo in
                DeskLayoutMap(screen: screen.size, menuBar: screen.menuBar, dock: screen.dock, dockReach: screen.dockReach,
                              notch: screen.notch, fitted: fitted, mapHeight: geo.size.height)
            }
        }
    }
}

/// The wallpaper crop, or flat dark gray when there is no readable picture.
private struct DeskLookBackdrop: View {
    let crop: CGImage?

    var body: some View {
        Color(white: 0.16).overlay {
            if let crop { Image(decorative: crop, scale: 1).resizable().scaledToFill() }
        }
        .clipped()
    }
}

/// A compact card's name: the look's name in its fitted font and ink, with the plate and the glow when it has them.
private struct DeskLookName: View {
    let fitted: DeskLayoutMap.Fitted

    var body: some View {
        Text(fitted.name)
            .font(font)
            .foregroundStyle(LinearGradient(colors: fitted.ink.count == 1 ? fitted.ink + fitted.ink : fitted.ink,
                                            startPoint: .leading, endPoint: .trailing))
            .deskGlowBehind(on: fitted.glow != nil, strength: fitted.glow ?? 0)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background { if fitted.plate { RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.35)) } }
    }

    private var font: Font {
        fitted.family.isEmpty
            ? .system(size: 16, weight: .bold)
            : .custom(BundledFonts.face(fitted.family, bold: true), size: 16)
    }
}

/// The look's name as the card's title, in the look's font, then the blurb, at most one note and the current mark
/// under a full card's picture.
private struct DeskLookCaption: View {
    let model: DeskLookCardModel
    /// The look's fitted family; "" is the system font.
    let family: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.name).font(title)
            Text(model.blurb).font(.caption)
            if let note = model.note {
                Text(note).font(.caption2).foregroundStyle(.secondary)
            }
            ForEach(model.needs, id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary) }
            if model.isCurrent {
                Label(DeskLookCopy.onYourDesk, systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityHidden(true)
    }

    private var title: Font {
        family.isEmpty ? .system(size: 15, weight: .semibold) : .custom(BundledFonts.face(family, bold: true), size: 15)
    }
}

/// The current mark on a compact card, which has no caption to carry it.
private struct DeskLookCheck: View {
    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 14))
            .foregroundStyle(Color.white, Color.accentColor)
            .padding(4)
    }
}

/// The card's frame: a rounded border, accent colored on the current look, dimmed while pressed.
private struct DeskLookCardButtonStyle: ButtonStyle {
    let isCurrent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isCurrent ? Color.accentColor : Color.primary.opacity(0.15), lineWidth: isCurrent ? 2 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

// MARK: - The section

/// The Looks section at the top of Settings, Desk Layout: the cards in a wrapping grid, then the status line (the
/// applier's last answer, spoken by VoiceOver). The cards refit every time the section appears, since the wallpaper
/// may have changed since; Put my Desk back below it reads the same saved snapshot an apply writes, so it shows up
/// without any signal from here.
struct DeskLooksSection: View {
    @State private var models: [DeskLookCardModel] = []
    @State private var fits: [String: DeskLookFit.Result] = [:]
    @State private var crop: CGImage?
    @State private var screen = DeskLookScreen.current()
    @State private var status = ""
    // The card marks follow these: an agent design, Put my Desk back or a hand edit moves the current look.
    @AppStorage(DeskArrangeMode.layoutKey, store: .desk) private var layout = DeskLayout.standard
    @AppStorage(DeskLook.inkKey, store: .desk) private var ink = DeskDesignLook.defaultInk
    @AppStorage(DeskLook.messageColorKey, store: .desk) private var messageColor = DeskDesignLook.defaultMessageColor

    var body: some View {
        Section("Looks") {
            grid.settingsAnchor(SettingsAnchor.deskLooks)
            if !status.isEmpty {
                Text(status)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .onAppear { appear() }
        .onChange(of: layout) { _, _ in refresh() }
        .onChange(of: ink) { _, _ in refresh() }
        .onChange(of: messageColor) { _, _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            appear()
        }
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: 12, alignment: .top)], spacing: 12) {
            ForEach(models, id: \.id) { model in
                if let look = DeskReadyLooks.look(model.id), let fit = fits[model.id] {
                    DeskLookCard(look: look, model: model, fit: fit, crop: crop, screen: screen) { pick(model.id) }
                }
            }
        }
        .padding(.vertical, 4)
    }

    /// The cards for the Desk as it stands, after the cache forgets its reading so the wallpaper is read again.
    /// What the section calls when it appears.
    @MainActor
    static func refreshed(applier: DeskLookApplier, cache: DeskWallpaperCache) -> [DeskLookCardModel] {
        cache.invalidate()
        return DeskLookCardModel.cards(applier: applier, fit: applier.fit)
    }

    private func appear() {
        _ = Self.refreshed(applier: .shared, cache: .shared)
        crop = DeskLookCrop.mainDisplay()
        screen = DeskLookScreen.current()
        refresh()
    }

    private func refresh() {
        let applier = DeskLookApplier.shared
        var fitted: [String: DeskLookFit.Result] = [:]
        for look in DeskReadyLooks.all { fitted[look.id] = applier.fit(look) }
        fits = fitted
        models = DeskLookCardModel.cards(applier: applier) { fitted[$0.id] ?? applier.fit($0) }
    }

    private func pick(_ id: String) {
        // nil is Reset running: nothing happens at all, and the line stays as it was.
        guard let answer = DeskLookApplier.shared.apply(id: id) else { return }
        status = answer
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested,
                             userInfo: [.announcement: answer, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        refresh()
    }
}
