import SwiftUI
import AppKit

/// Row of SF Symbol icon buttons living just above the footer —
/// Settings / Compact / Deep Work / Snake / Refresh / Pin. Replaces the
/// emoji-labeled buttons that used to sit in the title bar.
struct ActionIconRow: View {
    @Bindable var vm: UsageViewModel
    var onShowSettings: () -> Void
    var onToggleFocus: () -> Void
    var onToggleSnake: () -> Void
    var onRefresh: () -> Void

    var body: some View {
        let t = vm.theme.palette
        HStack(spacing: 4) {
            iconButton("gearshape", help: "Settings", action: onShowSettings)
            iconButton(vm.compact ? "rectangle.expand.vertical"
                                  : "rectangle.compress.vertical",
                       help: vm.compact ? "Expand" : "Compact Mode") {
                vm.compact.toggle()
            }
            iconButton("hourglass", help: "Deep Work", action: onToggleFocus)
            iconButton("gamecontroller", help: "Cooldown Snake",
                       action: onToggleSnake)
            iconButton("arrow.clockwise", help: "Refresh Now",
                       action: onRefresh)

            Spacer()

            let look = PinButtonLook(pinned: vm.pinned, subtle: DisplaySettings.shared.drawsSubtle)
            iconButton(look.symbol, tint: vm.pinned ? t.accent : nil, help: look.help) {
                vm.pinned.toggle()
                DispatchQueue.main.async { applyPinnedState() }
            }
            // The one strip icon with an on state you need to see (Windows' Keep on top chip): a
            // soft accent fill and ring behind the glyph while pinned, and On or Off spoken.
            .background { if vm.pinned { PinChip(accent: t.accent) } }
            .accessibilityLabel(look.label)
            .accessibilityValue(look.value)
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        // Match FooterView's background exactly so the icon row and
        // the "Updated …" footer read as a single continuous dark band
        // instead of two stacked strips with a visible seam between.
        .background(
            LinearGradient(
                colors: [t.footerBg.opacity(0.95), t.footerBg],
                startPoint: .top, endPoint: .bottom))
    }

    @ViewBuilder
    private func iconButton(_ name: String, tint: Color? = nil, help: String,
                            action: @escaping () -> Void) -> some View {
        let t = vm.theme.palette
        Button(action: action) {
            Image(systemName: name)
                .font(.app(size: 13, weight: .medium))
                .foregroundStyle(tint ?? t.textSecondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    /// Mirrors `vm.pinned` onto the NSPanel level/floating state so the
    /// window actually un-floats when the user toggles Pin.
    private func applyPinnedState() {
        guard let panel = NSApp.windows.compactMap({ $0 as? FloatingPanel }).first
        else { return }
        _ = panel
        FloatingPanel.refreshLevel(pinned: vm.pinned)
    }
}

/// What the widget's pin button says and shows. Outside subtle mode Pin keeps the widget on top
/// of other windows; in subtle mode it sets the widget on the desktop instead.
struct PinButtonLook: Equatable {
    let pinned: Bool
    let subtle: Bool

    var symbol: String { pinned ? "pin.fill" : "pin.slash" }
    var label: String { subtle ? "Pin to desktop" : "Keep the widget on top" }
    var value: String { pinned ? "On" : "Off" }
    var help: String {
        pinned ? "\(label) (on, click to turn off)" : "\(label) (off, click to turn on)"
    }
}

/// The accent chip behind the pin while it is on: a soft fill and a ring, as on Windows.
private struct PinChip: View {
    let accent: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(accent.opacity(0.28))
            RoundedRectangle(cornerRadius: 6).strokeBorder(accent, lineWidth: 1.5)
        }
        .frame(width: 30, height: 24)
        .allowsHitTesting(false)
    }
}
