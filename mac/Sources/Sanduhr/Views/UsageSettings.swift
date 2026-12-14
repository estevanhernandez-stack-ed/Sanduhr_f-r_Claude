import AppKit
import SwiftUI

/// The Claude Usage page's state (item 48), one per Settings window so a reopened page keeps its
/// tab, range, scope, sort and expanded rows. Reads run off the main thread through
/// `UsagePageLoader`; a newer read for the same tab drops an older one's answer.
@MainActor
@Observable
final class UsagePageModel {
    /// The account picked in the page's picker; nil follows the active account.
    var picked: String?
    private(set) var overview: UsageOverview?
    private(set) var trends: UsageTrends?
    /// Trends was read and found nothing to show (no record and no agent root): the tab then asks
    /// for a record, as it did before agents.
    private(set) var trendsEmpty = false
    var trendsWeeks = UsageTrends.defaultWeeks
    private(set) var rows: [LedgerRow] = []
    private(set) var sessionsLoaded = false
    private(set) var loadedAt = Date()
    var scope: LedgerScope = .default
    /// The Sessions tab's agent filter; nil shows every agent. Reset when its agent has no session.
    var agentFilter: AgentSource?
    private(set) var sortColumn: LedgerColumn = .tokens
    private(set) var descending = true
    var expanded: Set<String> = []
    private(set) var records: [VaultRecordInfo] = []
    private(set) var recordsLoaded = false
    var note: (text: String, isError: Bool)?
    /// Meters (item 37): the window, all accounts or the picked one, and the charts.
    var metersWindow: MeterHistoryChart.Window = .week
    var metersAll = false
    private(set) var meterRows: [MeterHistoryChart.Row] = []
    private(set) var metersLoaded = false
    /// The files the charts came from, for Export CSV (every reading, not only the window's).
    private(set) var meterHistories: [String: HistoryStore.History] = [:]
    private(set) var meterAccounts: [String] = []

    /// All accounts applies only while there are two or more; with one left it reads as off.
    func metersOverlay(_ vm: UsageViewModel) -> Bool { metersAll && vm.accountLabels.count > 1 }

    /// Whether Export CSV has a reading to write.
    var metersExportable: Bool { meterHistories.values.contains { $0.values.contains { !$0.isEmpty } } }

    @ObservationIgnored private var reader: CCLogReader?
    @ObservationIgnored private var generations: [String: Int] = [:]
    /// The day a hot-day pass was last asked for, so it is asked once.
    @ObservationIgnored private var rolloverAsked: CCLocalDay?

    /// The account the page shows: the pick while it exists, else the active account.
    func label(_ vm: UsageViewModel) -> String? {
        if let picked, vm.accountLabels.contains(picked) { return picked }
        return vm.activeAccount ?? vm.accountLabels.first
    }

    /// One live reader, kept while the folder stays the same (its per-file cache makes the next
    /// read cheap); dropped when the page goes away.
    private func liveReader(_ folder: String?) -> CCLogReader? {
        guard let folder else {
            reader = nil
            return nil
        }
        if let r = reader, r.root == folder { return r }
        let r = CCLogReader(root: folder)
        reader = r
        return r
    }

    func dropReader() { reader = nil }

    private func begin(_ key: String) -> Int {
        let g = (generations[key] ?? 0) + 1
        generations[key] = g
        return g
    }

    private func current(_ key: String, _ g: Int) -> Bool { generations[key] == g && !Task.isCancelled }

    // MARK: Loads

    /// Meters: each shown account's history file, read after the writes queued before it.
    func loadMeters(_ vm: UsageViewModel, label: String) async {
        let accounts = metersOverlay(vm) ? vm.accountLabels : [label]
        let window = metersWindow
        let hidden = Set(vm.hiddenTiers.map(\.rawValue))
        let g = begin("meters")
        let loaded = await Task.detached(priority: .userInitiated) {
            let histories = Dictionary(uniqueKeysWithValues: accounts.map { ($0, HistoryStore.load(account: $0)) })
            return (histories, MeterHistoryChart.rows(histories: histories, accounts: accounts, window: window,
                                                      now: Date(), hidden: hidden))
        }.value
        guard current("meters", g) else { return }
        meterHistories = loaded.0
        meterAccounts = accounts
        meterRows = loaded.1
        metersLoaded = true
    }

    /// Meters under demo mode (slice 4): the sample accounts' made-up history, never a file.
    func loadDemoMeters(_ vm: UsageViewModel, label: String, now: Date = Date()) {
        _ = begin("meters")    // a real read still running is dropped
        let accounts = metersOverlay(vm) ? vm.accountLabels : [label]
        let histories = DemoMode.histories(now: now).filter { accounts.contains($0.key) }
        meterHistories = histories
        meterAccounts = accounts
        meterRows = MeterHistoryChart.rows(histories: histories, accounts: accounts, window: metersWindow,
                                           now: now, hidden: Set(vm.hiddenTiers.map(\.rawValue)))
        metersLoaded = true
    }

    func loadOverview(_ vm: UsageViewModel, label: String) async {
        let choices = vm.dataChoices(for: label)
        let source = UsageSource.of(choices)
        let live = liveReader(source.folder)
        let vault = vm.vault.reader
        let names = choices.names
        let g = begin("overview")
        let result = await Task.detached(priority: .userInitiated) {
            UsagePageLoader.overview(source, names: names, live: live, vault: vault)
        }.value
        guard current("overview", g) else { return }
        overview = result
        // Just after midnight yesterday is still hot: ask for the pass that closes it, once.
        let today = CCLocalDay(Date(), calendar: .current)
        if let result, result.mode == .record, result.strip.filter(\.live).count > 1, rolloverAsked != today {
            rolloverAsked = today
            vm.vault.trigger()
        }
    }

    /// Trends: the account's record and every agent root that has one. With neither, nothing.
    func loadTrends(_ vm: UsageViewModel, label: String) async {
        let id = UsageSource.of(vm.dataChoices(for: label)).recordID
        let vault = vm.vault.reader
        let weeks = trendsWeeks
        let g = begin("trends")
        let result = await Task.detached(priority: .userInitiated) { () -> UsageTrends? in
            guard id != nil || !vault.agentRoots().isEmpty else { return nil }
            return UsagePageLoader.trends(recordID: id, weeks: weeks, vault: vault,
                                          today: CCLocalDay(Date(), calendar: .current))
        }.value
        guard current("trends", g) else { return }
        trends = result
        trendsEmpty = result == nil
    }

    /// The rows the list shows: all of them, or one agent's.
    var shownRows: [LedgerRow] { UsageLedger.filtered(rows, agent: agentFilter) }

    /// Sessions: the account's record and every agent root that has one. With neither, nothing.
    func loadSessions(_ vm: UsageViewModel, label: String) async {
        let id = UsageSource.of(vm.dataChoices(for: label)).recordID
        let vault = vm.vault.reader
        let scope = self.scope
        let column = sortColumn
        let descending = self.descending
        let g = begin("sessions")
        let result = await Task.detached(priority: .userInitiated) { () -> [LedgerRow] in
            let today = CCLocalDay(Date(), calendar: .current)
            let rows = UsageLedger.rows(UsagePageLoader.sessions(recordID: id, vault: vault), scope: scope, today: today)
            return UsageLedger.sorted(rows, by: column, descending: descending)
        }.value
        guard current("sessions", g) else { return }
        // A chip or a sort during the read: apply it to the fresh rows.
        let fresh = scope == self.scope ? result : UsageLedger.rescoped(result, scope: self.scope, today: today())
        rows = column == sortColumn && descending == self.descending && scope == self.scope
            ? fresh : UsageLedger.sorted(fresh, by: sortColumn, descending: self.descending)
        let ids = Set(rows.map(\.id))
        expanded.formIntersection(ids)
        if let f = agentFilter, !UsageLedger.agentsPresent(rows).contains(f) { agentFilter = nil }
        loadedAt = Date()
        sessionsLoaded = true
    }

    func loadRecords(_ vm: UsageViewModel) async {
        let vault = vm.vault
        let choices = vm.accountDataChoices
        let g = begin("records")
        let result = await Task.detached(priority: .utility) { vault.records(choices) }.value
        guard current("records", g) else { return }
        records = result
        recordsLoaded = true
    }

    // MARK: Ledger

    private func today() -> CCLocalDay { CCLocalDay(Date(), calendar: .current) }

    func setScope(_ s: LedgerScope) {
        guard s != scope else { return }
        scope = s
        rows = UsageLedger.sorted(UsageLedger.rescoped(rows, scope: s, today: today()),
                                  by: sortColumn, descending: descending)
    }

    func sort(by column: LedgerColumn) {
        if column == sortColumn {
            descending.toggle()
        } else {
            sortColumn = column
            descending = column.startsDescending
        }
        rows = UsageLedger.sorted(rows, by: sortColumn, descending: descending)
    }

    func toggle(_ id: String) {
        if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
    }
}

/// Settings, Claude Usage (item 48): an account's Claude Code activity as Sanduhr reads it live
/// and keeps it in the record, with Overview, Trends and Sessions, the meter history as Meters
/// (item 37), and every record on this Mac
/// with its erase button.
///
/// **Why a Settings section.** Everything about an account's data already lives in Settings:
/// the choices that decide what this page can show are in Accounts, Data, one row up, and the
/// page sends people there when a choice is missing. Settings is the one window every menu,
/// The Settings shortcut and the notch already open, it resizes, and it keeps its state while open. A
/// separate window would be a second place to look for the same account's data. The widget's
/// Tools menu, Desk's menus and the menu bar menu reach it with Claude Usage….
struct UsageSettings: View {
    @Bindable var vm: UsageViewModel
    @Bindable var navigation: SettingsNavigation
    let theme: Theme.Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SourcesSettingsView(vm: vm, t: theme)
            switch SignedOut.usageState(label: navigation.usagePage.label(vm), demo: vm.demo,
                                        usageOff: vm.status == .usageOff) {
            case .account(let label):
                UsageHeader(vm: vm, page: navigation.usagePage, navigation: navigation, label: label)
                UsageTabContent(vm: vm, page: navigation.usagePage, navigation: navigation,
                                label: label, accent: theme.accent)
            case .demo:
                UsageDemo(vm: vm, page: navigation.usagePage, accent: theme.accent)
            case .signedOut:
                UsageSignedOut()
            case .usageOff:
                UsageOffNote()
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onDisappear { navigation.usagePage.dropReader() }
    }
}

/// No account yet (slice 4): what will show here and the way to Accounts, never empty charts.
private struct UsageSignedOut: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(SignedOut.usageLine)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(SettingsSection.credentials.linkTitle) { SettingsWindowController.shared.show(.credentials) }
            Spacer(minLength: 0)
        }
    }
}

/// Claude usage is off (Set up Sanduhr): the one line, in place of the sign-in line. The account,
/// its history and its settings are kept.
private struct UsageOffNote: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "pause.circle")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(SetupCopy.usageOffSettingsLine)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// Demo mode (slice 4): the Meters charts from the sample accounts' made-up history. The other
/// tabs read Claude Code folders, which demo mode never shows.
private struct UsageDemo: View {
    var vm: UsageViewModel
    @Bindable var page: UsagePageModel
    let accent: Color

    private var label: String { vm.activeAccount ?? DemoMode.active }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            UsageCaption("Demo mode: made-up meter history for the sample accounts. Your own usage is back when demo mode is off.")
            UsageMetersTab(vm: vm, page: page, label: label, accent: accent)
                .task(id: [label, page.metersWindow.rawValue, String(page.metersOverlay(vm))].joined(separator: "|")) {
                    page.loadDemoMeters(vm, label: label)
                }
        }
    }
}

/// The shown account has no usable key on this Mac (signed out, or a dev build's file store without
/// it): what the page shows is saved, and Accounts is where to sign in again.
private struct UsageNoKeyNote: View {
    let label: String
    let navigation: SettingsNavigation

    var body: some View {
        // A callout, not a caption (2026-10-11: the owner missed the line): an orange tint, an
        // icon and the headline in bold, so a signed-out account never reads as live.
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.title2)
                .foregroundStyle(Color.hex("fb923c"))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(SignedOut.savedHistoryTitle).font(.headline)
                Text(SignedOut.savedHistoryDetail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            SettingsLinkButton(.credentials) { navigation.accountToShow = label }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.hex("fb923c").opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(Color.hex("fb923c").opacity(0.5), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// The account picker (two or more accounts), the tabs and what the page reads for the account.
private struct UsageHeader: View {
    var vm: UsageViewModel
    @Bindable var page: UsagePageModel
    @Bindable var navigation: SettingsNavigation
    let label: String
    @ObservedObject private var streamer = StreamerMode.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                if vm.accountLabels.count > 1 {
                    Picker("Account", selection: Binding(
                        get: { label },
                        set: { page.picked = $0 })) {
                        ForEach(vm.accountLabels, id: \.self) { Text(AccountDisplay.label($0, mask: streamer.mask)).tag($0) } // streamer: masked — account picker
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                    // Meters with All accounts draws every account: the pick doesn't apply.
                    .disabled(navigation.usageTab == .meters && page.metersOverlay(vm))
                }
                Spacer(minLength: 0)
                Picker("Tab", selection: $navigation.usageTab) {
                    ForEach(UsageTab.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            UsageCaption(navigation.usageTab == .meters ? metersLine : sourceLine)
            if !vm.hasUsableKey(label) {
                UsageNoKeyNote(label: label, navigation: navigation)
            }
        }
    }

    /// The picked account as it reads on screen (its codename on stream).
    private var shownLabel: String { AccountDisplay.label(label, mask: streamer.mask) } // streamer: masked — account named in captions

    private var metersLine: String {
        page.metersOverlay(vm) ? "Every account's meter history, one color each." : "\(shownLabel)'s meter history."
    }

    private var sourceLine: String {
        let c = vm.dataChoices(for: label)
        switch UsageSource.of(c) {
        case .notTracked: return "Claude Code activity isn't tracked for \(shownLabel)."
        case .noFolder: return "No Claude Code folder is linked to \(shownLabel)."
        case .live(let folder):
            return "Live only, from \(ClaudeCodeFolders.Folder(path: folder).display(home: NSHomeDirectory(), mask: streamer.mask)). Nothing is kept on this Mac." // streamer: masked — a Claude Code folder path
        case .record(let folder, _):
            return "Kept as a record of \(ClaudeCodeFolders.Folder(path: folder).display(home: NSHomeDirectory(), mask: streamer.mask)), on this Mac only." // streamer: masked — a Claude Code folder path
        }
    }
}

/// The selected tab, with the reloads each one needs.
private struct UsageTabContent: View {
    var vm: UsageViewModel
    @Bindable var page: UsagePageModel
    @Bindable var navigation: SettingsNavigation
    let label: String
    let accent: Color

    private var choices: AccountDataChoices { vm.dataChoices(for: label) }

    /// What a reload depends on: the account, its choices, a finished ingest or erase, a refresh.
    private var key: String {
        let c = choices
        return [label, c.activity.rawValue, c.names.rawValue, c.folder ?? "", String(vm.vaultCycles),
                String(vm.lastUpdated?.timeIntervalSince1970 ?? 0)].joined(separator: "|")
    }

    var body: some View {
        switch navigation.usageTab {
        case .overview:
            UsageOverviewTab(vm: vm, page: page, navigation: navigation, label: label, accent: accent)
                .task(id: key) {
                    // Today moves while the page is open: read again every minute.
                    while !Task.isCancelled {
                        await page.loadOverview(vm, label: label)
                        try? await Task.sleep(for: .seconds(60))
                    }
                }
        case .trends:
            UsageTrendsTab(vm: vm, page: page, navigation: navigation, label: label, accent: accent)
                .task(id: key + "|\(page.trendsWeeks)") { await page.loadTrends(vm, label: label) }
        case .sessions:
            UsageSessionsTab(vm: vm, page: page, navigation: navigation, label: label, accent: accent)
                .task(id: key) { await page.loadSessions(vm, label: label) }
        case .meters:
            // Meter history needs no Claude Code folder: it is the meters' own readings.
            UsageMetersTab(vm: vm, page: page, label: label, accent: accent)
                .task(id: metersKey) {
                    // A fetch adds a reading every few minutes: read again while the tab shows.
                    while !Task.isCancelled {
                        await page.loadMeters(vm, label: label)
                        try? await Task.sleep(for: .seconds(60))
                    }
                }
        }
    }

    /// The Meters tab's reload: the account, the accounts, the window, the overlay, hidden limits.
    private var metersKey: String {
        [label, vm.accountLabels.joined(separator: ","), page.metersWindow.rawValue, String(page.metersOverlay(vm)), // streamer: key — a reload key, never drawn
         vm.hiddenTiers.map(\.rawValue).sorted().joined(separator: ",")].joined(separator: "|")
    }
}

// MARK: - Overview

private struct UsageOverviewTab: View {
    var vm: UsageViewModel
    @Bindable var page: UsagePageModel
    @Bindable var navigation: SettingsNavigation
    let label: String
    let accent: Color

    private var source: UsageSource { UsageSource.of(vm.dataChoices(for: label)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch source {
                case .notTracked, .noFolder:
                    UsageNeedsSetup(text: "Link \(label)'s Claude Code folder on Accounts, then choose Live only or Keep a record under Data, to see its activity here.",
                                    label: label, navigation: navigation)
                    // An agent's activity needs no Claude Code folder.
                    if let o = page.overview {
                        UsageOverviewBody(overview: o, accent: accent, hidden: false)
                    }
                case .live, .record:
                    if let o = page.overview {
                        UsageOverviewBody(overview: o, accent: accent, hidden: vm.dataChoices(for: label).names == .hidden)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                Divider()
                UsageRecordsSection(vm: vm, page: page)
            }
            .padding(.trailing, 12)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

private struct UsageOverviewBody: View {
    let overview: UsageOverview
    let accent: Color
    let hidden: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let status = overview.status {
                Label(status, systemImage: overview.mode == .live ? "dot.radiowaves.left.and.right" : "pause.circle")
                    .font(.caption)
                    .foregroundStyle(overview.mode == .live ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 24) {
                UsageStat(title: "Today", value: overview.today > 0 ? "\(TokenFormat.compact(overview.today)) tokens" : "No activity yet",
                          detail: overview.today > 0
                              ? "↑ \(TokenFormat.compact(overview.todayInput)) sent · ↓ \(TokenFormat.compact(overview.todayOutput)) received" : nil)
                UsageStat(title: "Last 30 days", value: overview.windowTotal > 0 ? "\(TokenFormat.compact(overview.windowTotal)) tokens" : "No activity",
                          detail: nil)
            }
            VStack(alignment: .leading, spacing: 4) {
                UsageStripChart(days: overview.strip, accent: accent, stack: AgentStripStack(overview))
                    .frame(height: 64)
                HStack {
                    Text(overview.strip.first.map { UsageDates.short($0.day) } ?? "")
                    Spacer()
                    Text("Today")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                UsageLegend(noRecord: overview.strip.contains(where: \.noRecord), current: false)
                if overview.stacked { UsageAgentLegend(stack: AgentStripStack(overview)) }
            }
            HStack(alignment: .top, spacing: 24) {
                UsageRankedList(title: "Projects", items: overview.projects, namesProjects: true)
                UsageRankedList(title: "Skills", items: overview.skills, namesSkills: true) // streamer: masked — namesSkills draws the codenames
            }
            if hidden || UsageProjectNames.anyHidden(overview.projects.map(\.name)) {
                UsageCaption(UsageProjectNames.hiddenCaption)
            }
        }
    }
}

private struct UsageStat: View {
    let title: String
    let value: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.monospacedDigit()).fontWeight(.semibold)
            if let detail { Text(detail).font(.caption2.monospacedDigit()).foregroundStyle(.secondary) }
        }
    }
}

/// A titled list of names and tokens.
struct UsageRankedList: View {
    let title: String
    let items: [UsageRanked]
    /// The names are projects: streamer mode swaps them for codenames.
    var namesProjects = false
    /// The names are skills: streamer mode swaps them for codenames, in a category of their own.
    var namesSkills = false
    @ObservedObject private var streamer = StreamerMode.shared

    private var shownItems: [UsageRanked] {
        if namesSkills { return StreamerUsage.skills(items, mask: streamer.mask) } // streamer: masked — skill names in a ranked list
        return namesProjects ? StreamerUsage.ranked(items, mask: streamer.mask) : items // streamer: masked — project names in a ranked list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            if items.isEmpty {
                Text("Nothing yet").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(shownItems) { item in
                HStack {
                    Text(item.name).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(item.valueText).monospacedDigit().foregroundStyle(.secondary)
                }
                .font(.callout)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

// MARK: - Records on this Mac

/// Every record on this Mac (all `vault/<id>` folders), linked or not, with size, oldest day,
/// the account it belongs to, Erase (a confirmation naming it) and Open in Finder.
private struct UsageRecordsSection: View {
    var vm: UsageViewModel
    @Bindable var page: UsagePageModel
    @State private var pendingErase: VaultRecordInfo?
    @ObservedObject private var streamer = StreamerMode.shared

    private func shown(_ account: String) -> String { AccountDisplay.label(account, mask: streamer.mask) } // streamer: masked — account named on a record

    private var key: String {
        let links = vm.accountDataChoices.map { "\($0.key)=\($0.value.activity.rawValue):\($0.value.folder ?? "")" }.sorted()
        return "\(vm.vaultCycles)|" + links.joined(separator: ",")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Records on this Mac").font(.headline)
                Spacer()
                Button("Open Vault Folder") { openVault() }
                    .disabled(!FileManager.default.fileExists(atPath: vm.vault.store.vaultDir))
            }
            UsageCaption("Each record is a summary of one Claude Code folder's sessions (tokens by day, model and project, never what was written), kept until you erase it. A record whose folder is no longer linked stays until erased here.")
            if page.recordsLoaded && page.records.isEmpty {
                Text("No records on this Mac.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(page.records) { r in
                UsageRecordRow(record: r, home: NSHomeDirectory(),
                               erase: { pendingErase = r },
                               reveal: { reveal(r) })
            }
            if let note = page.note {
                Text(note.text)
                    .font(.caption)
                    .foregroundStyle(Color.hex(note.isError ? "f87171" : "4ade80"))
            }
        }
        .task(id: key) { await page.loadRecords(vm) }
        .confirmationDialog(pendingErase.map(eraseTitle) ?? "Erase this record?",
                            isPresented: Binding(get: { pendingErase != nil }, set: { if !$0 { pendingErase = nil } }),
                            titleVisibility: .visible, presenting: pendingErase) { r in
            Button("Erase Record", role: .destructive) {
                pendingErase = nil
                vm.eraseRecord(id: r.id) { ok in
                    page.note = ok ? ("Record erased.", false) : ("The record is being kept again, so it wasn't erased.", true)
                }
            }
            Button("Cancel", role: .cancel) { pendingErase = nil }
        } message: { r in
            Text(eraseMessage(r))
        }
    }

    private func eraseTitle(_ r: VaultRecordInfo) -> String {
        if let agent = r.agent { return UsageRecordCopy.eraseTitle(agent) }
        if let account = r.account { return "Erase \(shown(account))'s Claude Code record?" }
        return "Erase the record \(r.shortID), not linked to an account?"
    }

    private func eraseMessage(_ r: VaultRecordInfo) -> String {
        if let agent = r.agent { return UsageRecordCopy.eraseMessage(agent, bytes: r.bytes, oldest: r.oldestDay) }
        var text = "Deletes \(VaultStewardship.sizeText(r.bytes)) of session summaries"
        if let day = r.oldestDay { text += " going back to \(UsageDates.long(day))" }
        if let folder = r.folder {
            text += ", the record of \(ClaudeCodeFolders.Folder(path: folder).display(home: NSHomeDirectory(), mask: streamer.mask))" // streamer: masked — a Claude Code folder path
        }
        text += ". Claude Code's own logs stay as they are."
        if r.recording, let account = r.account {
            text += " \(shown(account)) switches from Keep a record to Live only first, so nothing is recorded again until you choose it."
        }
        return text
    }

    private func reveal(_ r: VaultRecordInfo) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: vm.vault.store.rootDir(r.id))])
    }

    private func openVault() {
        // network: local (reveals the vault folder)
        NSWorkspace.shared.open(URL(fileURLWithPath: vm.vault.store.vaultDir, isDirectory: true))
    }
}

private struct UsageRecordRow: View {
    let record: VaultRecordInfo
    let home: String
    let erase: () -> Void
    let reveal: () -> Void
    @ObservedObject private var streamer = StreamerMode.shared

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1)
                Text(details).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button("Show in Finder", action: reveal)
            Button("Erase…", role: .destructive, action: erase)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.08)))
    }

    private var title: String {
        if let agent = record.agent { return UsageRecordCopy.title(agent) }
        guard let account = record.account else { return "Not linked to an account (\(record.shortID))" }
        let folder = record.folder.map { ClaudeCodeFolders.Folder(path: $0).display(home: home, mask: streamer.mask) } ?? "" // streamer: masked — a Claude Code folder path
        return "\(AccountDisplay.label(account, mask: streamer.mask)) · \(folder)" // streamer: masked — account named on a record row
    }

    private var details: String {
        var parts = [VaultStewardship.sizeText(record.bytes)]
        if let day = record.oldestDay { parts.append("since \(UsageDates.long(day))") }
        if record.isLinked || record.isAgent { parts.append(record.recording ? "recording" : "not recording") }
        return parts.joined(separator: " · ")
    }
}

/// The words for an agent's record (`vault/codex`) in Records on this Mac.
enum UsageRecordCopy {
    static func title(_ agent: AgentSource) -> String { "\(agent.displayName) · local activity" }

    static func eraseTitle(_ agent: AgentSource) -> String { "Erase \(agent.displayName)'s record?" }

    static func eraseMessage(_ agent: AgentSource, bytes: Int64, oldest: CCLocalDay?) -> String {
        var text = "Deletes \(VaultStewardship.sizeText(bytes)) of session summaries"
        if let oldest { text += " going back to \(UsageDates.long(oldest))" }
        text += ". \(agent.displayName)'s own logs stay as they are."
        text += " Nothing more is recorded until you switch \(agent.displayName) on again in Sources."
        return text
    }
}

// MARK: - Shared pieces

/// "Trends come from the record" and friends, with the way to the account's Data settings.
struct UsageNeedsSetup: View {
    let text: String
    let label: String
    @Bindable var navigation: SettingsNavigation
    @ObservedObject private var streamer = StreamerMode.shared

    /// The caption with the account's label, wherever it is spelled out, read as its codename on stream.
    private var shownText: String {
        guard streamer.mask.on, !label.isEmpty else { return text }
        return text.replacingOccurrences(of: label, with: AccountDisplay.label(label, mask: streamer.mask)) // streamer: masked — account named in a caption
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(shownText)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            // Accounts, scrolled to this account's Data.
            SettingsLinkButton(.credentials) { navigation.accountToShow = label }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }
}

struct UsageCaption: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The key to the textures: "no record" dots and the hatched week in progress.
struct UsageLegend: View {
    let noRecord: Bool
    let current: Bool

    var body: some View {
        HStack(spacing: 14) {
            if current {
                legendItem("Week in progress") { ctx, rect in UsageTexture.hatch(ctx, rect, color: .accentColor) }
            }
            if noRecord {
                legendItem("No record") { ctx, rect in UsageTexture.dots(ctx, rect, color: .secondary) }
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private func legendItem(_ title: String, draw: @escaping (GraphicsContext, CGRect) -> Void) -> some View {
        HStack(spacing: 4) {
            Canvas { ctx, size in draw(ctx, CGRect(origin: .zero, size: size)) }
                .frame(width: 14, height: 10)
            Text(title)
        }
    }
}

/// The textures the charts share.
enum UsageTexture {
    /// "No record": a grid of small dots, never a bar.
    static func dots(_ ctx: GraphicsContext, _ rect: CGRect, color: Color) {
        let step: CGFloat = 4
        var y = rect.minY + 1
        while y < rect.maxY {
            var x = rect.minX + 1
            while x < rect.maxX {
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)), with: .color(color.opacity(0.7)))
                x += step
            }
            y += step
        }
    }

    /// The week in progress: a pale fill with diagonal strokes.
    static func hatch(_ ctx: GraphicsContext, _ rect: CGRect, color: Color) {
        ctx.fill(Path(rect), with: .color(color.opacity(0.25)))
        var clipped = ctx
        clipped.clip(to: Path(rect))
        var lines = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            lines.move(to: CGPoint(x: x, y: rect.maxY))
            lines.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += 5
        }
        clipped.stroke(lines, with: .color(color), lineWidth: 1.2)
    }
}

/// How the strip stacks by agent: the source colors and the accessible name. `nil` (Claude Code
/// alone) draws the one accent color under the old name, as 2.45.0 did.
struct AgentStripStack: Equatable {
    let name: String
    let colors: [AgentSource: String]

    init?(_ overview: UsageOverview, settings: AgentSourceSettings = .load()) {
        guard overview.stacked else { return nil }
        name = overview.stripName
        colors = Self.colors(settings)
    }

    /// The Trends bars' stack: nil with Claude Code alone, as in 2.47.1.
    init?(trends: UsageTrends, settings: AgentSourceSettings = .load()) {
        guard trends.stacked else { return nil }
        name = trends.chartName
        colors = Self.colors(settings)
    }

    private static func colors(_ settings: AgentSourceSettings) -> [AgentSource: String] {
        Dictionary(uniqueKeysWithValues: AgentSource.burn.map { ($0, settings.color(of: $0)) })
    }

    func color(_ agent: AgentSource) -> Color { Color.hex(colors[agent] ?? agent.defaultColor) }
}

/// The key to the stacked strip: each agent with a 30-day figure, in its color.
struct UsageAgentLegend: View {
    let stack: AgentStripStack?

    var body: some View {
        if let stack {
            HStack(spacing: 12) {
                ForEach(AgentSource.burn) { agent in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(stack.color(agent)).frame(width: 10, height: 10)
                        Text(agent.burnName)
                    }
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
    }
}

extension AgentSource: Identifiable {
    var id: String { rawValue }
}

/// The Overview's 30 days: a bar per day, today brightest, "no record" days textured. With an
/// agent other than Claude Code in the window each bar stacks by agent in the source colors.
struct UsageStripChart: View {
    let days: [UsageOverview.Day]
    let accent: Color
    var stack: AgentStripStack?

    static let gap: CGFloat = 2

    var body: some View {
        Canvas { ctx, size in draw(ctx, size) }
            .overlay { tips }
            .accessibilityElement()
            .accessibilityLabel(stack?.name ?? "Claude Code tokens, last 30 days")
            .accessibilityValue(days.last.map { "Today \(TokenFormat.compact($0.total))" } ?? "")
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize) {
        let n = CGFloat(days.count)
        guard n > 0 else { return }
        let width = max(2, (size.width - Self.gap * (n - 1)) / n)
        let peak = CGFloat(max(1, days.map(\.total).max() ?? 1))
        for (i, d) in days.enumerated() {
            let x = CGFloat(i) * (width + Self.gap)
            if d.noRecord {
                UsageTexture.dots(ctx, CGRect(x: x, y: size.height - 14, width: width, height: 14), color: .secondary)
            } else if d.total == 0 {
                ctx.fill(Path(CGRect(x: x, y: size.height - 1, width: width, height: 1)), with: .color(.secondary.opacity(0.35)))
            } else {
                let h = max(3, CGFloat(d.total) / peak * (size.height - 2))
                let opacity: Double = i == days.count - 1 ? 1 : 0.7
                drawBar(ctx, d, x: x, width: width, height: h, bottom: size.height, opacity: opacity)
            }
        }
    }

    /// One bar: a single accent fill, or the day's segments stacked bottom up.
    private func drawBar(_ ctx: GraphicsContext, _ d: UsageOverview.Day, x: CGFloat, width: CGFloat,
                         height: CGFloat, bottom: CGFloat, opacity: Double) {
        guard let stack else {
            let rect = CGRect(x: x, y: bottom - height, width: width, height: height)
            ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(accent.opacity(opacity)))
            return
        }
        var clipped = ctx
        clipped.clip(to: Path(roundedRect: CGRect(x: x, y: bottom - height, width: width, height: height), cornerRadius: 1.5))
        var y = bottom
        for seg in d.segments {
            let h = height * CGFloat(seg.tokens) / CGFloat(d.total)
            clipped.fill(Path(CGRect(x: x, y: y - h, width: width, height: h)),
                         with: .color(stack.color(seg.agent).opacity(opacity)))
            y -= h
        }
    }

    private var tips: some View {
        HStack(spacing: Self.gap) {
            ForEach(days) { d in
                Color.clear
                    .contentShape(Rectangle())
                    .help("\(UsageDates.short(d.day)): \(d.noRecord ? "no record" : TokenFormat.compact(d.total))")
            }
        }
    }
}
