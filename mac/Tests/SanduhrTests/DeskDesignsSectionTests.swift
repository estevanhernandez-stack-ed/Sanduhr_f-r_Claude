import Foundation
import Testing
@testable import Sanduhr

/// Settings, Desk, Designs: the list model over the saved-designs store, the exact copy, the search entry and the
/// debug count. Scratch folders and an isolated defaults suite only.
@MainActor
@Suite("Designs section")
struct DeskDesignsSectionTests {
    typealias Bed = DeskDesignLibraryTests.Bed

    static func model(_ bed: Bed, _ ids: [String]) throws -> DeskDesignsModel {
        for (i, id) in ids.enumerated() { try bed.store.save(DeskDesignLibraryTests.design(id, at: TimeInterval(i * 10))) }
        return DeskDesignsModel(store: bed.store)
    }

    @Test func copyIsExact() {
        #expect(DeskDesignsCopy.intro == "Every design Claude applies is kept here, with the Desk it replaced, and any Desk you save yourself. Ten are kept; the oldest goes first, and a pinned design is never dropped.")
        #expect(DeskDesignsCopy.empty == "No designs yet. Save this Desk, or the first one is kept when Claude changes your Desk.")
        #expect(DeskDesignsCopy.countLine(0) == "")
        #expect(DeskDesignsCopy.countLine(1) == "1 design kept.")
        #expect(DeskDesignsCopy.countLine(3) == "3 designs kept.")
        #expect(DeskDesignsCopy.saveButton == "Save this Desk" && DeskDesignsCopy.saveTitle == "Save this Desk" && DeskDesignsCopy.saveField == "Name")
        #expect(DeskDesignsCopy.renameTitle == "Rename design")
        #expect(DeskDesignsCopy.renameField == "New name")
    }

    @Test func rowsListNewestFirstWithCountAndLabels() throws {
        let bed = Bed()
        let m = try Self.model(bed, ["alpha", "beta"])
        #expect(m.rows.map(\.name) == ["beta", "alpha"])
        #expect(m.countLine == "2 designs kept.")
        #expect(m.isEmpty == false)
        let r = m.rows[0]
        #expect(r.switchLabel == "Switch to beta" && r.renameLabel == "Rename beta")
        #expect(r.pinLabel == "Pin beta" && r.deleteLabel == "Delete beta")
        #expect(r.pinTitle == "Pin")
        #expect(r.appliedText(timeZone: TimeZone(identifier: "UTC")!, locale: Locale(identifier: "en_US")).hasPrefix("Applied "))
    }

    @Test func emptyStoreShowsTheEmptyState() {
        let bed = Bed()
        let m = DeskDesignsModel(store: bed.store)
        #expect(m.isEmpty && m.countLine == "" && m.status == "")
    }

    @Test func pinUnpinDeleteSayWhatTheyDid() throws {
        let bed = Bed()
        let m = try Self.model(bed, ["alpha"])
        m.togglePin(m.rows[0].id)
        #expect(m.status == "alpha is pinned. It is never dropped.")
        #expect(m.rows[0].pinned && m.rows[0].pinTitle == "Unpin" && m.rows[0].pinLabel == "Unpin alpha")
        m.togglePin(m.rows[0].id)
        #expect(m.status == "alpha is not pinned.")
        m.delete(m.rows[0].id)
        #expect(m.status == "Deleted alpha." && m.isEmpty)
    }

    @Test func aGoneDesignSaysSo() throws {
        let bed = Bed()
        let m = try Self.model(bed, ["alpha"])
        let id = m.rows[0].id
        _ = bed.store.delete(id)
        m.delete(id)
        #expect(m.status == "That design is gone.")
        #expect(m.isEmpty)
    }

    @Test func renameCleansAndRefusesEmpty() throws {
        let bed = Bed()
        let m = try Self.model(bed, ["alpha"])
        let id = m.rows[0].id
        m.rename(id, to: "  Orbital\u{7}  ")
        #expect(m.status == "Renamed to Orbital." && m.rows[0].name == "Orbital")
        m.rename(id, to: "   ")
        #expect(m.status == "A design needs a name." && m.rows[0].name == "Orbital")
        m.status = ""
        m.rename(id, to: "Orbital")
        #expect(m.status == "")
    }

    @Test func switchToAppliesAndReports() throws {
        let bed = Bed()
        let m = try Self.model(bed, ["alpha"])
        m.switchTo(m.rows[0].id)
        #expect(m.status.hasPrefix("Switched to alpha.") || m.status == "alpha is your Desk already.")
    }

    @Test func searchFindsTheSection() {
        for word in ["designs", "saved designs", "pin", "rename design"] {
            let hit = SettingsSearch.hits(word).first { $0.entry.anchor == SettingsAnchor.deskDesigns }
            #expect(hit?.entry.page == .deskLayout, "\(word)")
        }
        #expect(SettingsAnchor.exists(SettingsAnchor.deskDesigns, on: .deskLayout))
    }

    @Test func saveCurrentRefreshesTheListAndSaysSo() {
        let bed = Bed()
        let m = DeskDesignsModel(store: bed.store)
        m.saveCurrent(name: "Mine")
        #expect(m.status == "Saved Mine." && m.rows.map(\.name) == ["Mine"] && m.countLine == "1 design kept.")
        m.saveCurrent(name: "Again")
        #expect(m.status == "This Desk is already saved as Mine." && m.rows.count == 1)
        m.saveCurrent(name: " ")
        #expect(m.status == "A design needs a name.")
    }

    @Test func theSaveSheetNeedsATrimmedName() {
        #expect(DeskDesignsCopy.canSave("  ") == false && DeskDesignsCopy.canSave("\u{7}") == false)
        #expect(DeskDesignsCopy.canSave(" Mine ") == true)
    }

    @Test func searchFindsSaveThisDesk() {
        #expect(SettingsSearch.hits("save this desk").contains { $0.entry.anchor == SettingsAnchor.deskDesigns })
    }

}
