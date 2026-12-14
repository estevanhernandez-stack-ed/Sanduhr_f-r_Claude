import Foundation

/// Settings, Privacy, What agents can change: the section's words and the rows it shows, from
/// `AgentConsents.all` in its order, each with its state as read on this visit. Windows' "What agents can
/// change", with the Mac's own gates. Pure, so a test reads what the page shows without drawing it.
enum PrivacyAgentsSection {
    static let title = "What agents can change"
    static let intro = "The switches below say Claude. They cover any agent that uses Sanduhr's MCP server, and each needs it installed."
    static let toolsLabel = "Tools:"

    /// One row as the page shows it.
    struct Line: Identifiable, Equatable {
        let id: String
        let name: String
        let state: String
        let caption: String
        let tools: String
        /// The link's title, "<Section> Settings…".
        let linkTitle: String
        /// The link as VoiceOver reads it, with the row's name so two links read apart.
        let linkName: String
        let section: SettingsSection
        let anchor: String?
    }

    /// The rows, one per `AgentConsents.all` row, in its order, with state read from the app's stores.
    static func lines(reader: AgentConsents.Reader = .live) -> [Line] {
        lines(of: AgentConsents.all, reader: reader)
    }

    static func lines(of rows: [AgentConsent], reader: AgentConsents.Reader = .live) -> [Line] {
        rows.map { r in
            Line(id: r.id, name: r.name, state: AgentConsents.state(of: r, reader: reader), caption: r.caption,
                 tools: r.tools.joined(separator: ", "), linkTitle: r.linkTitle, linkName: r.linkName,
                 section: r.section, anchor: r.anchor)
        }
    }
}
