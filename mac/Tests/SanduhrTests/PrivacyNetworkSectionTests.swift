import Foundation
import Testing
@testable import Sanduhr

/// Settings, Privacy, What leaves this Mac: the rows the page shows are `NetworkDisclosure.all` in order,
/// each link opens its row's Settings page at its anchor, and two links never read the same.
@Suite("PrivacyNetworkSection")
struct PrivacyNetworkSectionTests {
    @Test func theRowsShownAreTheDisclosureInOrder() {
        let shown = PrivacyNetworkSection.lines
        #expect(shown.count == NetworkDisclosure.all.count)
        #expect(shown.map(\.id) == NetworkDisclosure.all.map(\.id))
        for (line, row) in zip(shown, NetworkDisclosure.all) {
            #expect(line.destination == row.destination)
            #expect(line.hosts == row.hosts)
            #expect(line.hostsAreNames == row.hostsAreNames)
            #expect(line.when == row.when)
            #expect(line.carries == row.carries)
            #expect(line.off == row.off)
        }
    }

    @Test func eachLinkTargetsItsRowsSectionAndAnchor() {
        for (line, row) in zip(PrivacyNetworkSection.lines, NetworkDisclosure.all) {
            #expect(line.section == row.section, "\(row.id)")
            #expect(line.anchor == row.anchor, "\(row.id)")
            #expect(line.linkTitle == row.section.linkTitle)
            #expect(SettingsSection.linked(line.linkTitle) == row.section)
            if let anchor = row.anchor {
                #expect(SettingsAnchor.exists(anchor, on: row.section), "\(row.id): \(anchor) is not on \(row.section)")
            }
        }
    }

    @Test func linkLabelsAreUniqueAndNameTheDestination() {
        let names = PrivacyNetworkSection.lines.map(\.linkName)
        #expect(Set(names).count == names.count)
        for line in PrivacyNetworkSection.lines {
            #expect(line.linkName.contains(line.destination))
            #expect(line.linkName.hasPrefix(line.linkTitle))
        }
    }

    @Test func destinationsAreUniqueAndEveryRowSaysHowToStopIt() {
        let destinations = PrivacyNetworkSection.lines.map(\.destination)
        #expect(Set(destinations).count == destinations.count)
        for line in PrivacyNetworkSection.lines {
            #expect(!line.when.isEmpty && !line.carries.isEmpty && !line.off.isEmpty && !line.hosts.isEmpty, "\(line.id)")
        }
    }

    @Test func theCopyIsPlain() {
        let words = [PrivacyNetworkSection.title, PrivacyNetworkSection.nothingElse, PrivacyNetworkSection.signInNote,
                     PrivacyNetworkSection.yourBrowserNote, PrivacyNetworkSection.policyTitle]
            + PrivacyNetworkSection.lines.flatMap { [$0.when, $0.carries, $0.off] }
        for w in words { #expect(!w.contains("\u{2014}"), "an em-dash in: \(w)") }
        #expect(PrivacyNetworkSection.title == "What leaves this Mac")
        #expect(PrivacyNetworkSection.policyURL == NetworkDisclosure.privacyPolicyURL)
    }

    @Test func theSectionIsFoundInSearch() {
        let hit = SettingsSearch.hits("what leaves").first { $0.entry.page == .privacy }
        #expect(hit?.entry.anchor == SettingsAnchor.network)
    }
}
