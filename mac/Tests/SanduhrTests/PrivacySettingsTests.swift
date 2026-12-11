import Foundation
import Testing
@testable import Sanduhr

/// Settings, Privacy and the streamer mode switches: the page's place in Settings, its search words, the menu's
/// toggle and status line, the Show the real name list, Rename's reasons, Shuffle's question, the banner and the
/// widget's indicator. Every name is made up; `qxSentinel` stands for any real name.
@Suite("PrivacySettings")
@MainActor
struct PrivacySettingsTests {
    let sentinel = "qxSentinel"

    /// A streamer mode over a temp folder and a throwaway defaults suite, never the real ones.
    final class Rig {
        let dir: URL
        let suite: String
        let defaults: UserDefaults

        init() {
            dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("sanduhr.tests.privacy.\(UUID().uuidString)", isDirectory: true)
            suite = "sanduhr.tests.privacy.\(UUID().uuidString)"
            defaults = UserDefaults(suiteName: suite)!
        }

        deinit {
            try? FileManager.default.removeItem(at: dir)
            defaults.removePersistentDomain(forName: suite)
        }

        @MainActor func mode() -> StreamerMode {
            StreamerMode(supportDir: dir, defaults: defaults, home: "/Users/demo", userNames: ["demo"], saveDelay: .milliseconds(30))
        }
    }

    // MARK: The page in Settings

    @Test func privacyIsAPageAfterNotifications() {
        #expect(SettingsSection.privacy.rawValue == "privacy")
        #expect(SettingsSection.privacy.title == "Privacy")
        #expect(SettingsSection.privacy.symbol == "eye.slash")
        #expect(SettingsSection.privacy.linkTitle == "Privacy Settings…")
        #expect(SettingsSection.linked("Privacy Settings…") == .privacy)
        let all = SettingsSection.allCases
        #expect(all.firstIndex(of: .privacy) == all.firstIndex(of: .notifications)! + 1)
        #expect(SettingsSection.resolve("privacy")?.section == .privacy)
        #expect(SettingsSection.groups[0].sections.last == .privacy)
        #expect(SettingsPreviewKind.of(.privacy) == nil)
    }

    @Test func searchFindsPrivacyByEachWord() {
        for word in ["streamer", "privacy", "codename", "obs", "stream"] {
            let hits = SettingsSearch.hits(word)
            #expect(hits.contains { $0.entry.page == .privacy }, "\(word) does not find Privacy")
            #expect(hits.first?.entry.page == .privacy, "\(word): Privacy is not the first page")
        }
        let streamer = SettingsSearch.hits("streamer").first?.entry
        #expect(streamer?.anchor == nil || streamer?.anchor == SettingsAnchor.streamer)
        #expect(SettingsSearch.hits("codename").contains { $0.entry.page == .privacy && $0.entry.anchor == SettingsAnchor.showRealName })
        #expect(SettingsSearch.hits("shuffle").contains { $0.entry.page == .privacy && $0.entry.anchor == SettingsAnchor.shuffle })
        #expect(SettingsSearch.hits("screen share").contains { $0.entry.page == .privacy })
    }

    @Test func everyPrivacyAnchorExists() {
        for anchor in [SettingsAnchor.streamer, SettingsAnchor.cannotHide, SettingsAnchor.showRealName, SettingsAnchor.shuffle] {
            #expect(SettingsAnchor.exists(anchor, on: .privacy), "\(anchor)")
        }
    }

    // MARK: The menu

    @Test func theMenuHasTheToggleAndItsStatusLine() throws {
        func entry(_ on: Bool) throws -> MenuEntry {
            let groups = SanduhrMenu.groups(widgetVisible: true, deepWork: false, pacing: false, snake: false, streamer: on)
            return try #require(groups.flatMap(\.entries).first { $0.command == .streamer })
        }
        let off = try entry(false)
        #expect(off.title == "Streamer mode" && off.title == SettingsNames.streamerMode)
        #expect(!off.checked && off.note == nil && off.enabled)
        let on = try entry(true)
        #expect(on.checked && on.enabled)
        #expect(on.note == "Streamer mode on" && on.note == SettingsNames.streamerIndicatorName)
    }

    @Test func theToggleIsInEveryMenuTheSharedItemsAreIn() {
        let groups = SanduhrMenu.groups(widgetVisible: true, deepWork: false, pacing: false, snake: false)
        #expect(SanduhrMenu.without(.showHide, in: groups).flatMap(\.entries).contains { $0.command == .streamer })
        // Streamer mode is not a tool: it carries no checkmark among them and only its own is ever checked.
        let on = SanduhrMenu.groups(widgetVisible: true, deepWork: false, pacing: false, snake: false, streamer: true)
        #expect(on.flatMap(\.entries).filter(\.checked).map(\.command) == [.streamer])
    }

    // MARK: Show the real name

    func rows(_ mode: StreamerMode) -> [PrivacyRow] { PrivacyList.rows(mode.entries(), on: mode.isOn, home: mode.home) }

    /// The rows a test made, without the book's own default allowlist (Sanduhr's mod, its folder label).
    func mine(_ mode: StreamerMode) -> [PrivacyRow] { rows(mode).filter { $0.category != .addon } }

    @Test func theListWhileOnShowsCodenamesOnly() {
        let rig = Rig()
        let mode = rig.mode()
        mode.setOn(true)
        let account = mode.mask.name(.account, sentinel)
        let folder = mode.mask.name(.folder, "/users/demo/code/\(sentinel)")
        _ = mode.mask.name(.project, "\(sentinel)-app")
        mode.setShown(.project, "shown-\(sentinel)", true)
        let listed = rows(mode)
        #expect(mine(mode).count == 4)
        #expect(listed.count == 4 + Codenames.defaultShown.count)
        for row in listed {
            #expect(!row.text.contains(sentinel), "\(row.category): \(row.text)")
            #expect(!row.accessibilityName.contains(sentinel) && !row.renameName.contains(sentinel))
            #expect(row.text == row.codename)
        }
        #expect(listed.contains { $0.text == account } && listed.contains { $0.text == folder })
        #expect(listed.first { $0.real == "shown-\(sentinel)" }?.shown == true)
        #expect(listed.first?.accessibilityName == "Show the real name on stream, \(listed.first!.codename)")
        #expect(listed.first?.renameName == "Rename the codename, \(listed.first!.codename)")
    }

    @Test func theListWhileOffPairsEachCodenameWithItsName() {
        let rig = Rig()
        let mode = rig.mode()
        mode.setOn(true)
        let code = mode.mask.name(.account, sentinel)
        mode.setOn(false)
        let listed = mine(mode)
        #expect(listed.map(\.text) == ["\(code) · \(sentinel)"])
        #expect(listed.first?.startsCategory == true)
    }

    @Test func aFolderShowsAsItsPathWhileOffAndAHeadingStartsEachCategory() {
        let rig = Rig()
        let mode = rig.mode()
        mode.setOn(true)
        _ = mode.mask.name(.account, "alpha")
        _ = mode.mask.name(.account, "beta")
        _ = mode.mask.name(.folder, "/users/demo/.claude-work")
        mode.setOn(false)
        let listed = mine(mode)
        #expect(listed.map(\.startsCategory) == [true, false, true])
        #expect(listed.map(\.categoryTitle) == ["Accounts", "Accounts", "Claude Code folders"])
        #expect(listed.last?.text.hasSuffix(" · ~/.claude-work") == true)
    }

    @Test func aBookWithNothingMappedListsOnlyItsDefaults() {
        let rig = Rig()
        let mode = rig.mode()
        #expect(mine(mode).isEmpty)
        #expect(rows(mode).count == Codenames.defaultShown.count)
        mode.setOn(true)
        #expect(mine(mode).isEmpty)
        #expect(rows(mode).map(\.category) == Array(repeating: .addon, count: Codenames.defaultShown.count))
        #expect(rows(mode).allSatisfy { $0.shown })
    }

    // MARK: Rename

    @Test func eachRefusalHasItsLineOfCopy() {
        #expect(PrivacyCopy.renameLine(.tooLong) == "That's longer than 32 characters.")
        #expect(PrivacyCopy.renameLine(.tooLongForFolder)
                == "A Claude Code folder's codename can be up to 24 characters, the most the statusline shows.")
        #expect(PrivacyCopy.renameLine(.badCharacter) == "That has a character that can't show on stream, such as a tab or an invisible mark.")
        #expect(PrivacyCopy.renameLine(.taken) == "Another name already has that codename.")
        #expect(PrivacyCopy.renameLine(.realName) == "That's a real name Sanduhr hides, so it can't be a codename.")
        #expect(PrivacyCopy.renameLine(.ok) == nil)
        #expect(PrivacyCopy.renameLine(.cleared) == nil)
    }

    @Test func renameSurfacesTheReasonTheBookGave() throws {
        let rig = Rig()
        let mode = rig.mode()
        mode.setOn(true)
        _ = mode.mask.name(.account, "alpha")
        _ = mode.mask.name(.account, "beta")
        _ = mode.mask.name(.folder, "/users/demo/code/gamma")
        let model = PrivacyPageModel(streamer: mode)
        let alpha = try #require(model.rows.first { $0.real == "alpha" })
        let beta = try #require(model.rows.first { $0.real == "beta" })
        let folder = try #require(model.rows.first { $0.category == .folder })

        func refused(_ r: PrivacyRename) -> String? { if case .refused(let line) = r { line } else { nil } }
        #expect(refused(model.rename(alpha, draft: String(repeating: "x", count: 33))) == PrivacyCopy.renameLine(.tooLong))
        #expect(refused(model.rename(alpha, draft: "A\u{200B}B")) == PrivacyCopy.renameLine(.badCharacter))
        #expect(refused(model.rename(alpha, draft: "alpha")) == PrivacyCopy.renameLine(.realName))
        #expect(refused(model.rename(alpha, draft: beta.codename.uppercased())) == PrivacyCopy.renameLine(.taken))
        #expect(refused(model.rename(folder, draft: String(repeating: "y", count: 25))) == PrivacyCopy.renameLine(.tooLongForFolder))
        // Nothing the person typed was kept.
        #expect(model.rows.first { $0.real == "alpha" }?.chosen == false)
    }

    @Test func aRenameThatTakesIsSavedAndBlankDrawsAgain() throws {
        let rig = Rig()
        let mode = rig.mode()
        mode.setOn(true)
        _ = mode.mask.name(.account, "alpha")
        let model = PrivacyPageModel(streamer: mode)
        let drawn = try #require(model.rows.first).codename
        // The draft as it stands: nothing to save, and a drawn name is not marked as named.
        #expect(model.rename(model.rows[0], draft: drawn) == .unchanged)
        #expect(model.rows[0].chosen == false)
        #expect(model.rename(model.rows[0], draft: "") == .unchanged)

        #expect(model.rename(model.rows[0], draft: "  Night Owl ") == .saved)
        #expect(model.rows[0].codename == "Night Owl" && model.rows[0].chosen)
        #expect(mode.mask.name(.account, "alpha") == "Night Owl")
        #expect(model.rename(model.rows[0], draft: "") == .saved)
        #expect(!model.rows[0].chosen)
    }

    // MARK: Shuffle

    @Test func shuffleAsksFirstAndCancelChangesNothing() throws {
        let rig = Rig()
        let mode = rig.mode()
        mode.setOn(true)
        let before = mode.mask.name(.account, "alpha")
        let salt = try #require(mode.book).salt
        let model = PrivacyPageModel(streamer: mode)

        model.askShuffle()
        #expect(model.confirmingShuffle)
        #expect(try #require(mode.book).salt == salt, "asking redrew the codenames")
        model.cancelShuffle()
        #expect(!model.confirmingShuffle)
        #expect(try #require(mode.book).salt == salt)
        #expect(mode.mask.name(.account, "alpha") == before)
        #expect(model.shuffleDone == 0)
    }

    @Test func aConfirmedShuffleDrawsAgainAndKeepsWhatYouNamed() throws {
        let rig = Rig()
        let mode = rig.mode()
        mode.setOn(true)
        _ = mode.mask.name(.account, "alpha")
        _ = mode.mask.name(.account, "beta")
        let model = PrivacyPageModel(streamer: mode)
        #expect(model.rename(try #require(model.rows.first { $0.real == "alpha" }), draft: "Night Owl") == .saved)
        let salt = try #require(mode.book).salt

        model.askShuffle()
        model.confirmShuffle()
        #expect(!model.confirmingShuffle)
        #expect(try #require(mode.book).salt != salt)
        #expect(mode.mask.name(.account, "alpha") == "Night Owl")
        #expect(model.shuffleDone == 1)
        #expect(PrivacyCopy.shuffleDone == "New codenames drawn.")
    }

    @Test func theShuffleQuestionIsWindowsWords() {
        #expect(PrivacyCopy.shuffleQuestion == "Shuffle codenames?")
        #expect(PrivacyCopy.shuffleDetail == "Every codename you didn't name changes. Viewers following one will lose it.")
        #expect(PrivacyCopy.shuffleConfirm == "Shuffle" && PrivacyCopy.shuffleCancel == "Cancel")
        #expect(PrivacyCopy.shuffleButton == "Shuffle codenames…")
    }

    // MARK: The switch

    @Test func theModelSwitchesTheSharedMode() {
        let rig = Rig()
        let mode = rig.mode()
        let model = PrivacyPageModel(streamer: mode)
        model.setOn(true)
        #expect(mode.isOn)
        model.setOn(false)
        #expect(!mode.isOn)
    }

    @Test func theSwitchLineAndTheCannotHideListAreInTheAppsVoice() {
        #expect(PrivacyCopy.switchTitle == "Streamer mode: hide accounts, folders and projects")
        #expect(PrivacyCopy.cannotHideTitle == "What streamer mode cannot hide")
        #expect(PrivacyCopy.cannotHide.count >= 8)
        for line in PrivacyCopy.cannotHide + [PrivacyCopy.switchCaption] {
            #expect(line.hasSuffix("."), Comment(rawValue: line))
            #expect(!line.contains("—") && !line.contains("Explorer") && !line.contains("Credential Manager") && !line.contains("tray"), Comment(rawValue: line))
        }
        let all = PrivacyCopy.cannotHide.joined(separator: " ")
        for needle in ["Claude Code's own screen", "Desk messages", "Finder", "MCP", "claude.ai", "Now playing", "Exports", "Notification Center"] {
            #expect(all.contains(needle), "the list never says \(needle)")
        }
    }

    // MARK: The banner

    @Test func theBannerShowsOnEveryPageThatMasksSomethingAndOnlyWhileOn() {
        let masking: [SettingsSection] = [.credentials, .usage, .notifications, .deskLayout, .notch, .widgets, .weather,
                                          .watchers, .integrations, .mods]
        #expect(Set(StreamerBanner.pages) == Set(masking))
        for page in SettingsSection.allCases {
            let on = StreamerBanner.line(for: page, on: true)
            #expect(StreamerBanner.line(for: page, on: false) == nil, "\(page) shows a banner while off")
            if masking.contains(page) {
                #expect(on?.hasPrefix("Streamer mode is on") == true, "\(page) has no banner")
                #expect(on?.hasSuffix(".") == true)
            } else {
                #expect(on == nil, "\(page) has a banner and masks nothing")
            }
        }
        #expect(StreamerBanner.linkTitle == "Privacy Settings…")
        #expect(StreamerBanner.linkTitle == SettingsSection.privacy.linkTitle)
    }

    // MARK: The widget's indicator

    @Test func theChipIsSpokenWithTheIndicatorWhileOn() {
        #expect(StreamerIndicator.chipLabel(shown: "Dune Fox", on: true) == "Account Dune Fox, Streamer mode on")
        #expect(StreamerIndicator.chipLabel(shown: "Work", on: false) == "Account Work")
        #expect(StreamerIndicator.symbol == "eye.slash")
        #expect(StreamerIndicator.label == "Streamer mode on")
    }
}
