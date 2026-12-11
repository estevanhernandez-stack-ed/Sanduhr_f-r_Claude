import Foundation

/// How Usage and Mods draw a project, a folder or a seat while streamer mode may be on. Pure: the
/// views call these with `StreamerMode.shared.mask`; the vault, the ledger rows and every export
/// keep the real names.
enum StreamerUsage {
    /// What the export controls say while streamer mode is on.
    static let exportCaption = "Exports keep real names."

    /// The caption, or nil while off.
    static func exportNote(mask: StreamerMask) -> String? { mask.on ? exportCaption : nil }

    /// A project as a Usage row shows it. A `names` row is a directory's leaf, so its codename is
    /// `folderName(leaf)`; a `full` row is a path, so `folder(path)`; a `p-` code and `(none)` are
    /// not names. An ambiguity suffix (` ~ab12cd34`, the key's tail) is not a name either.
    static func project(_ text: String, mask: StreamerMask) -> String {
        guard mask.on, !text.isEmpty, text != UsageProjectNames.none else { return text }
        var name = text
        var suffix = ""
        if let range = text.range(of: #" ~[0-9a-fA-F]{8}$"#, options: .regularExpression) {
            name = String(text[..<range.lowerBound])
            suffix = String(text[range.lowerBound...])
        }
        if VaultHiddenName.isHidden(name) { return text }
        if name.contains("/") {
            return mask.folder(name) + suffix // streamer: masked — a full-path row names its folder
        }
        return mask.folderName(name) + suffix // streamer: masked — a names row is a directory's leaf
    }

    /// The ledger's rows as the list draws them. The sessions inside keep their real names.
    static func rows(_ rows: [LedgerRow], mask: StreamerMask) -> [LedgerRow] {
        guard mask.on else { return rows }
        return rows.map {
            LedgerRow(id: $0.id, session: $0.session, projectText: project($0.projectText, mask: mask), // streamer: masked — the Project column
                      scoped: $0.scoped, badge: $0.badge)
        }
    }

    /// A ranked list of projects (Overview, Trends) as it is drawn.
    static func ranked(_ items: [UsageRanked], mask: StreamerMask) -> [UsageRanked] {
        guard mask.on else { return items }
        return items.map {
            UsageRanked(name: project($0.name, mask: mask), total: $0.total, byAgent: $0.byAgent) // streamer: masked — a project in a ranked list
        }
    }

    /// A ranked list of skills (Overview) as it is drawn: each skill reads its own codename.
    static func skills(_ items: [UsageRanked], mask: StreamerMask) -> [UsageRanked] {
        guard mask.on else { return items }
        return items.map {
            UsageRanked(name: mask.name(.skill, $0.name), total: $0.total, byAgent: $0.byAgent) // streamer: masked — a skill name in a ranked list
        }
    }

    /// A folder name in Claude Code's `projects` directory (`-Users-me-code-alpha`: the path with
    /// its separators turned to dashes). It is not a directory's leaf, so it is a project name
    /// of its own.
    static func encodedProject(_ name: String, mask: StreamerMask) -> String {
        mask.name(.project, name) // streamer: masked — Claude Code's encoded project folder
    }

    /// A record's title (its Claude Code folder's name) as the expansion shows it.
    static func recordTitle(_ title: String, mask: StreamerMask) -> String {
        mask.folderName(title) // streamer: masked — the linked folder's name
    }

    /// The last segment of a path that names a project: its directory codename.
    static func leaf(_ path: String, mask: StreamerMask) -> String {
        mask.folderName((path as NSString).lastPathComponent) // streamer: masked — a project's directory leaf
    }
}
