import SwiftUI

/// The neon glow's look (2.49): how strength turns into a blur and an opacity. Strength runs over
/// `DeskGlow.range` (0.2 to 1.0); the radius goes 6 to 22 points and the opacity 0.45 to 0.9, both
/// linear, so the default 0.6 is a 14 point blur. Pure.
enum DeskGlowStyle {
    static let radiusRange: ClosedRange<CGFloat> = 6...22
    static let opacityRange: ClosedRange<Double> = 0.45...0.9
    /// Room past a piece the blur needs so nothing clips: the radius plus four points (the Windows answer).
    static let marginBeyondRadius: CGFloat = 4

    /// 0 at the weakest strength and 1 at the strongest; a value outside the range (a hand-edited
    /// default) is held to it.
    static func fraction(_ strength: Double) -> Double {
        let r = DeskGlow.range
        let held = min(max(strength, r.lowerBound), r.upperBound)
        return (held - r.lowerBound) / (r.upperBound - r.lowerBound)
    }

    static func radius(strength: Double) -> CGFloat {
        radiusRange.lowerBound + CGFloat(fraction(strength)) * (radiusRange.upperBound - radiusRange.lowerBound)
    }

    static func opacity(strength: Double) -> Double {
        opacityRange.lowerBound + fraction(strength) * (opacityRange.upperBound - opacityRange.lowerBound)
    }

    /// The room the glow needs around a piece: its radius plus four.
    static func extraPadding(strength: Double) -> CGFloat {
        radius(strength: strength) + marginBeyondRadius
    }

    /// Whether the message draws its own glow: while Neon glow is on the message glows as if its switch
    /// were on. The stored switch is never written by this; it comes back when Neon glow goes off.
    static func messageGlows(stored: Bool, neonOn: Bool) -> Bool { stored || neonOn }
}

/// The Neon glow and Drop shadow switches in Settings, Desk Look: one or the other (turning one on
/// turns the other off), and the message's own glow switch showing covered while Neon glow is on.
/// Kept out of the views so the rule is tested; the views call it.
enum DeskGlowSwitches {
    static let title = DeskDesignApply.glowTitle
    static let strengthTitle = "Glow strength"
    static let caption = "A soft glow in the ink around every piece but the message, which has its own."
    static let messageCovered = "Covered by Neon glow."

    static func isOn(in store: DefaultsStore) -> Bool {
        store.object(forKey: DeskLook.glowKey) as? Bool ?? false
    }

    static func strength(in store: DefaultsStore) -> Double {
        store.object(forKey: DeskLook.glowStrengthKey) as? Double ?? DeskGlow.defaultStrength
    }

    static func shadowIsOn(in store: DefaultsStore) -> Bool {
        store.object(forKey: DeskLook.shadowKey) as? Bool ?? true
    }

    /// Neon glow on turns the drop shadow off; off leaves the shadow as it is.
    static func setGlow(_ on: Bool, in store: DefaultsStore) {
        store.set(on, forKey: DeskLook.glowKey)
        if on { store.set(false, forKey: DeskLook.shadowKey) }
    }

    /// The drop shadow on turns Neon glow off; off leaves the glow as it is.
    static func setShadow(_ on: Bool, in store: DefaultsStore) {
        store.set(on, forKey: DeskLook.shadowKey)
        if on { store.set(false, forKey: DeskLook.glowKey) }
    }

    /// The accessibility value of the strength slider.
    static func percent(_ strength: Double) -> String {
        "\(Int((min(max(strength, DeskGlow.range.lowerBound), DeskGlow.range.upperBound) * 100).rounded())) percent"
    }

    /// What Desk Message's glow switch shows: while Neon glow is on, on and disabled with the covered caption;
    /// otherwise the stored value, enabled, no caption. `messageGlow` is never written here.
    static func messageSwitch(stored: Bool, neonOn: Bool) -> (isOn: Bool, disabled: Bool, caption: String?) {
        neonOn ? (true, true, messageCovered) : (stored, false, nil)
    }
}

extension View {
    /// The neon glow behind a view that is already inked (DeskInk): a copy of it, blurred, in the
    /// ink's own colors, so a gradient glows as its gradient. Draw-only: the copy sits in a background,
    /// takes no hits, is hidden from accessibility and reports no frames, so the view's size, its
    /// click areas and its layout are what they were with the glow off. Off, nothing is added.
    func deskGlowBehind(on: Bool, strength: Double) -> some View {
        modifier(DeskGlowBackdrop(on: on, strength: strength))
    }
}

/// See `View.deskGlowBehind`. The glow layer is a flattened group (`compositingGroup`) under a layer
/// blur, which Core Animation renders offscreen and holds until the content changes, so a still
/// Desk redraws nothing and a clock tick re-blurs only the piece that ticked. It is not a
/// `drawingGroup`: that clips the blur to the piece's own bounds and shows a placeholder for the
/// audio bars' layer view.
private struct DeskGlowBackdrop: ViewModifier {
    let on: Bool
    let strength: Double

    func body(content: Content) -> some View {
        content.background {
            if on {
                content
                    .compositingGroup()
                    .blur(radius: DeskGlowStyle.radius(strength: strength))
                    .opacity(DeskGlowStyle.opacity(strength: strength))
                    .environment(\.deskFrameReporting, DeskFrameReporting(on: false))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
