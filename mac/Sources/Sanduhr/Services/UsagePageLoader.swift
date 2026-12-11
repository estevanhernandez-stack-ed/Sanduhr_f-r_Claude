import Foundation

/// The Claude Usage page's reads (item 48), synchronous and off the main thread: the live
/// reader for the account's linked folder and the vault reader for its record, turned into the
/// pure models in `UsagePage.swift`. Only the folder and record the account's choices name are
/// read; Not tracked or no folder reads nothing.
enum UsagePageLoader {
    /// The Overview: the live reader for the 30-day window, and with Keep a record the record's
    /// closed days per the hot-day rule (none at all when degraded).
    static func overview(_ source: UsageSource, names: ProjectNamesChoice, live: CCLogReader?,
                         vault: VaultReader, now: Date = Date(), calendar: Calendar = .current,
                         displayName: @escaping (String) -> String = CCProjectName.displayName) -> UsageOverview? { // streamer: key — builds the stored project names; the views mask them
        let today = CCLocalDay(now, calendar: calendar)
        let agents = agentWindows(vault: vault, today: today)
        guard source.folder != nil, let live else {
            // No Claude Code folder to read: only an agent's rows, when it has any.
            guard !agents.isEmpty else { return nil }
            var o = UsageOverview.build(today: today, now: now, calendar: calendar, live: [:], record: nil,
                                        agents: agents, name: { $0 })
            o.mode = .agentsOnly
            return o
        }
        let start = UsageOverview.windowStart(today)
        let liveDays = live.days(from: start, calendar: calendar)
        var facts: UsageRecordFacts?
        if let id = source.recordID {
            var f = UsageRecordFacts(lastIngest: vault.lastSuccessfulIngest([id]))
            if let r = UsageOverview.closedRange(lastIngest: f.lastIngest, today: today, now: now, calendar: calendar) {
                f.window = vault.readWindow([id], from: r.from, toExclusive: r.toExclusive)
                f.covered = vault.coveredSet([id], from: r.from, through: r.toExclusive.adding(days: -1))
            }
            facts = f
        }
        var named: [String: String] = [:]
        return UsageOverview.build(today: today, now: now, calendar: calendar, live: liveDays, record: facts,
                                   agents: agents) { cwd in
            if let hit = named[cwd] { return hit }
            let n = UsageProjectNames.name(cwd, choice: names, displayName: displayName)
            named[cwd] = n
            return n
        }
    }

    /// Trends: `weeks` weeks ending with this one, and the top projects since the first. The
    /// account's record (none without one) and every agent root with tokens in the span, as the
    /// Overview combines them.
    static func trends(recordID id: String?, weeks: Int, vault: VaultReader, today: CCLocalDay) -> UsageTrends {
        let list = id.map { vault.readWeeks([$0], weeks: weeks, today: today) } ?? []
        var agentWeeks: [AgentSource: [VaultWeek]] = [:]
        for agent in vault.agentRoots() {
            let w = vault.readWeeks([agent.rawValue], weeks: weeks, today: today)
            if w.contains(where: { $0.total > 0 }) { agentWeeks[agent] = w }
        }
        let from = (list.first ?? agentWeeks.values.first?.first)?.weekStart ?? today
        let to = today.adding(days: 1)
        let claude = id.map { vault.readWindow([$0], from: from, toExclusive: to).byProjectName } ?? [:]
        let windows = agentWeeks.keys.reduce(into: [AgentSource: VaultWindow]()) {
            $0[$1] = vault.readWindow([$1.rawValue], from: from, toExclusive: to)
        }
        let roots = (id.map { [$0] } ?? []) + agentWeeks.keys.map(\.rawValue)
        return UsageTrends.build(weeks: list, agents: agentWeeks,
                                 ranked: UsageOverview.rankedProjects(claude, agents: windows, top: UsageTrends.topCount),
                                 birth: vault.birthDate(roots), today: today)
    }

    /// The 30-day window of each agent root that has a record and tokens in it. Agents belong to
    /// no account, so they join every account's view (Windows combines them in the totals).
    static func agentWindows(vault: VaultReader, today: CCLocalDay) -> [AgentSource: VaultWindow] {
        var out: [AgentSource: VaultWindow] = [:]
        for agent in vault.agentRoots() {
            let w = vault.readWindow([agent.rawValue], from: UsageOverview.windowStart(today),
                                     toExclusive: today.adding(days: 1))
            if w.total > 0 { out[agent] = w }
        }
        return out
    }

    /// Every logical session in the record, and in every agent root that has one.
    static func sessions(recordID id: String?, vault: VaultReader) -> [VaultSessionInfo] {
        vault.readSessions((id.map { [$0] } ?? []) + vault.agentRoots().map(\.rawValue))
    }

    /// What the CSV's `root` column and the expansion call the record: the linked folder's name
    /// (`.claude-work`), as Windows names a root by its folder.
    static func recordTitle(folder: String) -> String {
        (folder as NSString).lastPathComponent
    }
}
