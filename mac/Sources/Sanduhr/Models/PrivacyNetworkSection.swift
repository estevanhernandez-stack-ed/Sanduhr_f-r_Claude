import Foundation

/// Settings, Privacy, What leaves this Mac: the section's words and the rows it shows, from
/// `NetworkDisclosure.all` in its order. Windows' "What leaves this PC", with the Mac's own words.
/// Pure, so a test reads what the page shows without drawing it.
enum PrivacyNetworkSection {
    static let title = "What leaves this Mac"
    static let whenLabel = "When:"
    static let carriesLabel = "Carries:"
    static let offLabel = "Off:"
    static let nothingElse = "Nothing else leaves this Mac from Sanduhr. Sanduhr has no analytics."
    static let signInNote = "The sign-in window is a browser you drive: claude.ai's own code runs in it as it does in your browser, "
        + "and macOS's web engine can contact Apple, as Safari does."
    static let yourBrowserNote = "A link you click, such as Open-Meteo's credit, a Launcher link or a font's download page, opens in your own browser. "
        + "That is your browser visiting the page; Sanduhr sends nothing with it."
    static let policyTitle = "Read the privacy policy"

    /// One row as the page shows it.
    struct Line: Identifiable, Equatable {
        let id: String
        let destination: String
        let hosts: String
        let hostsAreNames: Bool
        let when: String
        let carries: String
        let off: String
        /// The link's title, "<Section> Settings…".
        let linkTitle: String
        /// The link as VoiceOver reads it, with its destination so two links read apart.
        let linkName: String
        let section: SettingsSection
        let anchor: String?
    }

    /// The rows, one per `NetworkDisclosure.all` row, in its order.
    static var lines: [Line] { lines(of: NetworkDisclosure.all) }

    static func lines(of rows: [NetworkRow]) -> [Line] {
        rows.map { r in
            Line(id: r.id, destination: r.destination, hosts: r.hosts, hostsAreNames: r.hostsAreNames,
                 when: r.when, carries: r.carries, off: r.off,
                 linkTitle: r.offLinkTitle, linkName: r.offLinkName, section: r.section, anchor: r.anchor)
        }
    }

    static var policyURL: URL { NetworkDisclosure.privacyPolicyURL }
}
