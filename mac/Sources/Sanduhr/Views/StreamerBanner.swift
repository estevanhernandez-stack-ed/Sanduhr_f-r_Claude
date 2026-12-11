import SwiftUI

/// The one line at the top of every Settings page that masks something, while streamer mode is on:
/// "Streamer mode is on: account names show as codenames. Privacy Settings…". Each page says what it
/// covers, so no page reads as half masked with nothing said. Drawn once by the Settings window above
/// the page, not by each page, so a new page that masks something is one line in `pages`.
struct StreamerBanner: View {
    let page: SettingsSection
    @ObservedObject private var streamer = StreamerMode.shared

    /// Pages that mask something, in sidebar order (Windows' `StreamerPages`, by the Mac's pages).
    static let pages: [SettingsSection] = [
        .credentials, .usage, .notifications, .deskLayout, .notch, .widgets, .weather, .watchers, .integrations, .mods,
    ]

    /// The link's title: the page the banner points at.
    static let linkTitle = SettingsSection.privacy.linkTitle

    /// What `page` says while on; nil off, or for a page that masks nothing.
    static func line(for page: SettingsSection, on: Bool) -> String? {
        guard on, pages.contains(page) else { return nil }
        let covers: String = switch page {
        case .credentials: "account names and emails show as codenames."
        case .usage: "accounts, projects and skills show as codenames. Exports keep real names."
        case .notifications: "project names in a notification show as codenames."
        case .deskLayout: "meeting titles read Meeting and the weather place shows as a codename."
        case .notch: "meeting titles read Meeting and watcher names show as codenames."
        case .widgets: "packs made on this Mac show as codenames."
        case .weather: "places show as region and country, or a codename."
        case .watchers: "folders and CI runners show as codenames."
        case .integrations: "Claude Code folders show as codenames."
        case .mods: "folders, plugins and packs show as codenames."
        default: "names are codenames."
        }
        return "Streamer mode is on: \(covers)"
    }

    var body: some View {
        if let line = Self.line(for: page, on: streamer.isOn) {
            StreamerBannerRow(line: line)
        }
    }
}

private struct StreamerBannerRow: View {
    let line: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: StreamerIndicator.symbol)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(line)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            SettingsLinkButton(.privacy, anchor: SettingsAnchor.streamer)
                .buttonStyle(.link)
                .font(.caption)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.accentColor.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.accentColor.opacity(0.35)))
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .accessibilityElement(children: .contain)
    }
}
