import CoreGraphics
import Foundation

/// One button's rectangles, in the Launcher piece's own coordinates (top-left origin, y down).
struct LauncherSlot: Equatable {
    /// The whole button: the hit region (its image and its label row).
    var frame: CGRect
    /// Where the image draws, a square centered at the top of the frame.
    var image: CGRect
    /// The label row under the image; zero height when no button has a label.
    var label: CGRect
}

/// The Launcher piece laid out (spec §4).
struct LauncherGeometry {
    var slots: [LauncherSlot]
    /// The piece's whole area.
    var size: CGSize
    /// The image side after the fit, in points.
    var imageSize: CGFloat
    /// The label type size after the fit.
    var labelSize: CGFloat
    /// The shrink factor applied to the stored scale: 1 when the piece fits as stored.
    var fit: CGFloat
}

/// Where the buttons sit and which one a point is on. Pure arithmetic over points, so the Desk draws from it
/// and the click rule can be tested without a window. The shares are Windows' `LauncherLayout`; the Mac keys
/// every size to the image (96 pt at scale 1) instead of Windows' type size (spec §4).
enum LauncherLayout {
    static let baseImage: CGFloat = 96
    static let minImage: CGFloat = 40
    static let minScale: Double = 0.6
    static let maxScale: Double = 1.6
    /// Windows' `ImageShare` 0.55 against `LabelShare` 0.15: a label's type is this share of the image.
    static let labelShare: CGFloat = 0.15 / 0.55
    static let minLabelSize: CGFloat = 11
    static let gapShare: CGFloat = 0.28
    static let labelGapShare: CGFloat = 0.08
    /// With labels a button is this many images wide.
    static let labelledWidthShare: CGFloat = 1.7
    /// Windows widens a slot to this when a measured label needs it; the Mac draws labels over two lines in
    /// the 1.7 slot and does not measure text here, so this stays the ceiling for the view.
    static let maxLabelledWidthShare: CGFloat = 2.6
    static let maxLabelLines = 2

    static func labelLineHeight(_ labelSize: CGFloat) -> CGFloat { (labelSize * 1.35).rounded(.up) }

    /// The layout of the model's buttons for a stored `scale` (0.6 to 1.6) inside `available`. `labelled[i]` is
    /// whether button i has a label; any label gives every button a label row, so images line up. The stored
    /// scale is shrunk by one factor until the piece fits, down to a 40 pt image, then buttons wrap into as few
    /// rows (columns, for a column) as fit at 40 pt.
    static func layout(_ model: LauncherModel, scale: Double, labelled: [Bool], available: CGSize) -> LauncherGeometry {
        let count = min(model.buttons.count, LauncherModel.maxButtons)
        let anyLabel = labelled.prefix(count).contains(true)
        let base = baseImage * CGFloat(min(max(scale.isFinite ? scale : 1, minScale), maxScale))
        let floorImage = min(minImage, base)
        let isRow = model.orientation == .row
        let avail = CGSize(width: max(0, available.width), height: max(0, available.height))

        func cell(_ image: CGFloat) -> CGSize {
            let m = metrics(image, anyLabel)
            return CGSize(width: m.width, height: m.height)
        }
        func oneLine(_ image: CGFloat) -> CGSize {
            guard count > 0 else { return .zero }
            let c = cell(image), gap = image * gapShare, n = CGFloat(count)
            return isRow ? CGSize(width: n * c.width + (n - 1) * gap, height: c.height)
                         : CGSize(width: c.width, height: n * c.height + (n - 1) * gap)
        }
        func fits(_ image: CGFloat) -> Bool {
            let s = oneLine(image)
            return s.width <= avail.width && s.height <= avail.height
        }

        var image = base
        var wrap = false
        if !fits(base) {
            if fits(floorImage) {
                var lo = floorImage, hi = base
                for _ in 0..<40 {
                    let mid = (lo + hi) / 2
                    if fits(mid) { lo = mid } else { hi = mid }
                }
                image = lo
            } else {
                image = floorImage
                wrap = true
            }
        }
        return build(count: count, isRow: isRow, image: image, anyLabel: anyLabel, wrap: wrap, available: avail, base: base)
    }

    /// The button the point is on, by its frame; nil in the gaps between buttons and outside the piece.
    static func button(at point: CGPoint, in g: LauncherGeometry) -> Int? {
        g.slots.firstIndex { $0.frame.contains(point) }
    }

    // MARK: - Private

    private struct Metrics { var width, height, gap, labelSize, labelGap, labelHeight: CGFloat }

    private static func metrics(_ image: CGFloat, _ anyLabel: Bool) -> Metrics {
        let labelSize = max(minLabelSize, image * labelShare)
        let labelGap = anyLabel ? image * labelGapShare : 0
        let labelHeight = anyLabel ? labelLineHeight(labelSize) * CGFloat(maxLabelLines) : 0
        let width = anyLabel ? image * labelledWidthShare : image
        return Metrics(width: width, height: image + labelGap + labelHeight, gap: image * gapShare,
                       labelSize: labelSize, labelGap: labelGap, labelHeight: labelHeight)
    }

    private static func build(count: Int, isRow: Bool, image: CGFloat, anyLabel: Bool, wrap: Bool, available: CGSize, base: CGFloat) -> LauncherGeometry {
        let m = metrics(image, anyLabel)
        let fit = base > 0 ? image / base : 1
        guard count > 0 else { return LauncherGeometry(slots: [], size: .zero, imageSize: image, labelSize: m.labelSize, fit: fit) }
        let along = isRow ? m.width : m.height
        let room = isRow ? available.width : available.height
        let perLine = wrap ? max(1, Int(((room + m.gap) / (along + m.gap)).rounded(.down))) : count
        var slots: [LauncherSlot] = []
        var maxX: CGFloat = 0, maxY: CGFloat = 0
        for i in 0..<count {
            let line = i / perLine, pos = i % perLine
            let a = CGFloat(pos) * (along + m.gap)
            let b = CGFloat(line) * ((isRow ? m.height : m.width) + m.gap)
            let x = isRow ? a : b, y = isRow ? b : a
            let frame = CGRect(x: x, y: y, width: m.width, height: m.height)
            let img = CGRect(x: x + (m.width - image) / 2, y: y, width: image, height: image)
            let label = CGRect(x: x, y: y + image + m.labelGap, width: m.width, height: m.labelHeight)
            slots.append(LauncherSlot(frame: frame, image: img, label: label))
            maxX = max(maxX, frame.maxX)
            maxY = max(maxY, frame.maxY)
        }
        return LauncherGeometry(slots: slots, size: CGSize(width: maxX, height: maxY), imageSize: image, labelSize: m.labelSize, fit: fit)
    }
}
