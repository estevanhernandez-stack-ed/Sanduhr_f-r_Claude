import Foundation
import Testing
@testable import Sanduhr

/// Streamer mode, accounts on every surface: the menus, the chip and the Desk's Claude line show a
/// codename while on and never the label. Every name is made up.
@Suite("StreamerAccounts")
struct StreamerAccountsTests {
    let sentinel = "qxSentinel"

    func onMask() -> StreamerMask {
        StreamerMask(on: true, book: CodenameBook(salt: Data(0..<32), withDefaults: false),
                     home: "/Users/demo", userName: "demo")
    }

    @Test func menuListsCodenamesAndNoLabelWhileOn() throws {
        let mask = onMask()
        let menu = try #require(SanduhrMenu.accounts([sentinel, "Other"], active: sentinel, inUse: ["Other"], mask: mask))
        let titles = menu.items.map(\.title)
        #expect(titles.count == 2)
        #expect(!titles.joined().contains(sentinel))
        #expect(!titles.joined().contains("Other"))
        #expect(titles[1].hasSuffix(" · in use"))
        // the switch still targets the real label
        #expect(menu.items.map(\.label) == [sentinel, "Other"])
        #expect(menu.items[0].checked)
    }

    @Test func menuListsLabelsWhileOff() throws {
        let menu = try #require(SanduhrMenu.accounts([sentinel, "Other"], active: sentinel))
        #expect(menu.items.map(\.title) == [sentinel, "Other"])
        let off = try #require(SanduhrMenu.accounts([sentinel, "Other"], active: sentinel, mask: .off))
        #expect(off.items.map(\.title) == [sentinel, "Other"])
    }

    @Test func displayLabelIsStableAndHidesTheLabel() {
        let mask = onMask()
        let a = AccountDisplay.label(sentinel, mask: mask)
        #expect(a != sentinel)
        #expect(a == AccountDisplay.label(sentinel, mask: mask))
        #expect(AccountDisplay.label(sentinel, mask: .off) == sentinel)
    }

    @Test func chipKeepsTheInUseSuffixOutsideTheCodename() {
        let mask = onMask()
        let code = AccountDisplay.label(sentinel, mask: mask)
        #expect(AccountDisplay.chip("\(sentinel) (in use)", mask: mask) == "\(code) (in use)")
        #expect(AccountDisplay.chip(sentinel, mask: mask) == code)
        #expect(AccountDisplay.chip("\(sentinel) (in use)", mask: .off) == "\(sentinel) (in use)")
    }

    @Test func deskClaudeLineUsesTheCodename() {
        let mask = onMask()
        let input = DeskUsage(usage: nil, signInNeeded: true, account: "\(sentinel) (in use)")
        let on = DeskClaudeText.line(input.masked(mask))
        #expect(on != nil)
        #expect(!(on ?? "").contains(sentinel))
        #expect((on ?? "").hasPrefix(AccountDisplay.label(sentinel, mask: mask)))
        let off = DeskClaudeText.line(input.masked(.off))
        #expect((off ?? "").hasPrefix("\(sentinel) (in use)"))
        // one account: no label to mask
        #expect(DeskUsage(signInNeeded: true).masked(mask).account == nil)
    }

    @Test func deskModelFollowsTheMask() {
        let model = DeskModel()
        let input = DeskUsage(usage: nil, signInNeeded: true, account: sentinel)
        model.update(input)
        #expect(model.claudeParts?.account == sentinel)
        model.streamerMask = onMask()
        #expect(model.claudeParts?.account != sentinel)
        #expect(model.claudeParts?.account != nil)
        model.streamerMask = .off
        #expect(model.claudeParts?.account == sentinel)
    }
}

@Suite("StreamerAccounts banner")
struct StreamerAccountsBannerTests {
    @Test func expiredBannerNamesTheCodenameOnStream() {
        let mask = StreamerMask(on: true, book: CodenameBook(salt: Data(0..<32), withDefaults: false),
                                home: "/Users/demo", userName: "demo")
        let on = ExpiredAccountNotice.title("qxSentinel", mask: mask)
        #expect(!on.contains("qxSentinel"))
        #expect(on.hasSuffix(": session expired"))
        #expect(ExpiredAccountNotice.title("qxSentinel") == "qxSentinel: session expired")
    }
}
