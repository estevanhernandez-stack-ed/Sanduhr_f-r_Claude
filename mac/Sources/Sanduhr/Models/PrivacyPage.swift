import Foundation

/// Settings, Privacy: the words of the page, the rows of Show the real name, and what the page does for
/// the switch, Rename… and Shuffle codenames…. Windows' copy where it fits, with the Mac's own words
/// (menu bar, Finder, Keychain) and the app's voice: short, plain, second person, sentence case, periods.

enum PrivacyCopy {
    static let pageTitle = "Privacy"

    // The switch
    static let switchTitle = "Streamer mode: hide accounts, folders and projects"
    static let switchCaption = "Live numbers stay. Names become codenames and meeting titles read Meeting, on the widget, the Desk, the notch, notifications, the statusline and these Settings."
    static let switchName = "Streamer mode"

    // What it cannot hide: the design's non-goals, in the app's voice.
    static let cannotHideTitle = "What streamer mode cannot hide"
    static let cannotHide: [String] = [
        "Claude Code's own screen. It shows your paths and project names, so check it before you share it.",
        "What you type yourself: Desk messages, a weather place's Show it as name and a new account's name.",
        "macOS's own windows, such as the Save panel and Finder. They show your home folder.",
        "What Claude proposes for the Desk. It shows as Claude wrote it.",
        "claude.ai's own pages in the sign-in window.",
        "What Sanduhr's MCP server tells Claude. It keeps full paths and folder names, and becomes part of your conversation.",
        "Songs and artists in Now playing.",
        "Exports. CSV files keep real names.",
        "A notification already delivered. It stays in Notification Center as it was.",
        "Stored data. Your history, the vault and the codename book keep real names, on this Mac only.",
    ]

    // Show the real name
    static let showRealNameTitle = "Show the real name"
    static let showRealNameOnStream = "Show the real name on stream"
    static let listCaptionOn = "While streamer mode is on, this list shows codenames only."
    static let listCaptionOff = "Each name with its codename. A ticked name shows as it is while streamer mode is on."
    static let listEmpty = "Nothing has a codename yet. A name gets one the first time streamer mode hides it."
    static func listCaption(on: Bool) -> String { on ? listCaptionOn : listCaptionOff }
    static func rowName(_ shown: String) -> String { "\(showRealNameOnStream), \(shown)" }
    static func rowOff(codename: String, real: String) -> String { "\(codename) · \(real)" }

    // Rename…
    static let renameButton = "Rename…"
    static func renameName(_ shown: String) -> String { "Rename the codename, \(shown)" }
    static let renameField = "New codename"
    static let renameCaption = "Up to 32 characters, unique, and never a real name. Shuffle keeps the codenames you name. Leave it blank to draw one again."
    static let renameSave = "Save"
    static let renameCancel = "Cancel"
    static let namedByYou = "named by you"
    static let renameTooLong = "That's longer than 32 characters."
    static let renameTooLongForFolder = "A Claude Code folder's codename can be up to 24 characters, the most the statusline shows."
    static let renameBadCharacter = "That has a character that can't show on stream, such as a tab or an invisible mark."
    static let renameTaken = "Another name already has that codename."
    static let renameRealName = "That's a real name Sanduhr hides, so it can't be a codename."

    /// The line that says why a Rename was refused; nil for a rename that took (or cleared).
    static func renameLine(_ verdict: CodenameRename) -> String? {
        switch verdict {
        case .ok, .cleared: nil
        case .tooLong: renameTooLong
        case .tooLongForFolder: renameTooLongForFolder
        case .badCharacter: renameBadCharacter
        case .taken: renameTaken
        case .realName: renameRealName
        }
    }

    // Shuffle codenames…
    static let shuffleButton = "Shuffle codenames…"
    static let shuffleCaption = "Draws new codenames for everything except the ones you named. Names you chose to show stay shown."
    static let shuffleQuestion = "Shuffle codenames?"
    static let shuffleDetail = "Every codename you didn't name changes. Viewers following one will lose it."
    static let shuffleConfirm = "Shuffle"
    static let shuffleCancel = "Cancel"
    static let shuffleDone = "New codenames drawn."

    /// The list's headings, as Windows titles its categories.
    static func categoryTitle(_ category: CodenameCategory) -> String {
        switch category {
        case .account: "Accounts"
        case .email: "Emails"
        case .folder: "Claude Code folders"
        case .project: "Projects"
        case .skill: "Skills"
        case .repo: "Repos"
        case .runner: "CI runners"
        case .host: "Hosts"
        case .city: "Places"
        case .addon: "Plugins, marketplaces and packs"
        }
    }
}

/// One row of Show the real name, as the list may show it now.
struct PrivacyRow: Equatable, Identifiable {
    let category: CodenameCategory
    /// The book's key: a label, a folder's lower-cased full path, a project's name.
    let real: String
    let codename: String
    /// What the row draws: the codename alone while on; "codename · real name" while off, or the real name
    /// alone for a name that never had a codename.
    let text: String
    /// The checkbox's spoken name: "Show the real name on stream, Dune Fox".
    let accessibilityName: String
    /// The Rename… button's spoken name: "Rename the codename, Dune Fox".
    let renameName: String
    let shown: Bool
    /// You named this codename: the row says so and Shuffle keeps it.
    let chosen: Bool
    /// The first row of its category: its heading shows above it.
    let startsCategory: Bool
    let categoryTitle: String

    var id: String { "\(category.rawValue)\u{1}\(real)" }
}

enum PrivacyList {
    /// The book's entries as rows. While on, a row shows its codename only and its spoken names say no real
    /// name; off, the real name shows beside it (a folder as its `~` path).
    static func rows(_ entries: [CodenameEntry], on: Bool, home: String = NSHomeDirectory()) -> [PrivacyRow] {
        // A folder's key is its lower-cased full path, so the home folder matches lower-cased too.
        let paths = StreamerMask(on: false, book: nil, home: home.lowercased(), userName: "")
        var last: CodenameCategory?
        return entries.map { e in
            // streamer: key — the real name shows only while the mode is off; while on the row is the codename
            let real = e.category == .folder ? paths.folder(e.real) : e.real
            let code = e.codename ?? ""
            let text = on ? code : (e.codename == nil ? real : PrivacyCopy.rowOff(codename: code, real: real))
            let row = PrivacyRow(
                category: e.category, real: e.real, codename: code, text: text,
                accessibilityName: PrivacyCopy.rowName(on ? code : text),
                renameName: PrivacyCopy.renameName(on ? code : text),
                shown: e.shown, chosen: e.chosen && e.codename != nil,
                startsCategory: last != e.category, categoryTitle: PrivacyCopy.categoryTitle(e.category))
            last = e.category
            return row
        }
    }
}

/// What a Save on a row's rename box did.
enum PrivacyRename: Equatable {
    /// The codename is set (or drawn again): the box closes.
    case saved
    /// Nothing to save: the draft is the codename as it stands, or blank on a row with no named codename.
    case unchanged
    /// The box stays open with this line.
    case refused(String)
}

/// The Privacy page's state over the shared `StreamerMode`: the list's rows, Rename's verdicts and Shuffle's
/// question. A view reloads it when the switch or the book changes (`reload`).
@MainActor
@Observable
final class PrivacyPageModel {
    let streamer: StreamerMode
    private(set) var rows: [PrivacyRow] = []
    /// Shuffle's question is showing.
    var confirmingShuffle = false
    /// Bumped by each confirmed Shuffle: the page says "New codenames drawn." once per bump.
    private(set) var shuffleDone = 0

    init(streamer: StreamerMode = .shared) {
        self.streamer = streamer
        reload()
    }

    /// The list from the book as it stands now.
    func reload() {
        rows = PrivacyList.rows(streamer.entries(), on: streamer.isOn, home: streamer.home)
    }

    func setOn(_ on: Bool) {
        streamer.setOn(on)
        reload()
    }

    func setShown(_ row: PrivacyRow, _ shown: Bool) {
        streamer.setShown(row.category, row.real, shown)
        reload()
    }

    /// Saves a row's rename box: a blank box draws a codename again. An unchanged draft saves nothing, so a
    /// drawn name is never marked as named.
    func rename(_ row: PrivacyRow, draft: String) -> PrivacyRename {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if text == row.codename || (text.isEmpty && (row.codename.isEmpty || !row.chosen)) { return .unchanged }
        let verdict = streamer.rename(row.category, row.real, to: draft)
        reload()
        return PrivacyCopy.renameLine(verdict).map(PrivacyRename.refused) ?? .saved
    }

    func askShuffle() { confirmingShuffle = true }

    func cancelShuffle() { confirmingShuffle = false }

    func confirmShuffle() {
        confirmingShuffle = false
        streamer.shuffle()
        shuffleDone += 1
        reload()
    }
}

/// The widget's indicator while streamer mode is on.
enum StreamerIndicator {
    static let symbol = "eye.slash"
    static let label = SettingsNames.streamerIndicatorName

    /// The account chip as spoken: the shown name, then the indicator while on.
    static func chipLabel(shown: String, on: Bool) -> String {
        on ? "Account \(shown), \(label)" : "Account \(shown)"
    }
}
