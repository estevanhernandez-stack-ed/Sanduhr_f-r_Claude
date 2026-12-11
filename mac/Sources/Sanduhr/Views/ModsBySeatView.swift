import SwiftUI

/// By Seat's eight sections (item 71, slice 1b), each with a one-line summary that shows while
/// it is collapsed, so the page reads as a health report before anything opens.
enum SeatSectionID: String, CaseIterable, Sendable {
    case settings, instructions, extensions, mcp, history, housekeeping, seat, drift

    var title: String {
        switch self {
        case .settings: "Settings"
        case .instructions: "Instructions"
        case .extensions: "Mods and plugins"
        case .mcp: "MCP servers"
        case .history: "History"
        case .housekeeping: "Housekeeping"
        case .seat: "Folder"
        case .drift: "Drift between folders"
        }
    }

    /// The collapsed line, and whether it is a warning. Counts and words only, never a value.
    func summary(_ r: SeatReport, others: Int) -> (text: String, warns: Bool) {
        switch self {
        case .settings: SeatSummary.settings(r.settings)
        case .instructions: SeatSummary.instructions(r.instructions)
        case .extensions: SeatSummary.extensions(r.extensions)
        case .mcp: SeatSummary.mcp(r.mcp)
        case .history: SeatSummary.history(r.history)
        case .housekeeping: SeatSummary.housekeeping(r.housekeeping)
        case .seat: SeatSummary.repo(r.repo)
        case .drift: SeatSummary.drift(r.drift, others: others)
        }
    }
}

/// The sections' one-line summaries.
enum SeatSummary {
    static func plural(_ n: Int, _ one: String, _ many: String? = nil) -> String {
        "\(n) " + (n == 1 ? one : (many ?? one + "s"))
    }

    static func settings(_ p: SeatReport.SettingsPart) -> (text: String, warns: Bool) {
        if let why = p.unreadable { return ("settings.json is unreadable: it \(why).", true) }
        let w: Int = p.warningCount
        let head: String = plural(p.rows.count, "key") + " in effect"
        return (w > 0 ? head + ", \(w) to look at." : head + ".", w > 0)
    }

    static func instructions(_ p: SeatReport.InstructionsPart) -> (text: String, warns: Bool) {
        let bad: Int = p.unresolved
        let over: Int = p.memory.filter(\.overLimit).count
        var parts: [String] = [p.nodes.isEmpty ? "No CLAUDE.md or rules" : plural(p.nodes.count, "file") + " load"]
        if bad > 0 { parts.append(plural(bad, "import") + " don't resolve") }
        if over > 0 { parts.append(plural(over, "memory index", "memory indexes") + " over the limit") }
        if p.leak != nil { parts.append("~/.claude/CLAUDE.md leaks in") }
        return (parts.joined(separator: ", ") + ".", bad > 0 || over > 0 || p.leak != nil)
    }

    static func extensions(_ e: SeatReport.ExtensionsPart) -> (text: String, warns: Bool) {
        func n(_ k: CatalogKind) -> Int { e.rows.filter { $0.kind == k }.count }
        let parts: [String] = [plural(n(.agent), "agent"), plural(n(.skill), "skill"), plural(n(.command), "command"),
                               plural(n(.outputStyle), "output style"), plural(e.plugins.count, "plugin"), plural(e.hooks.count, "hook")]
        let head: String = parts.joined(separator: ", ")
        return (e.parity.isEmpty ? head + "." : head + ", \(e.parity.count) to look at.", !e.parity.isEmpty)
    }

    static func mcp(_ rows: [SeatMCPRow]) -> (text: String, warns: Bool) {
        let shadowed: Int = rows.filter { $0.shadowedBy != nil }.count
        let head: String = plural(rows.count, "server")
        return (shadowed > 0 ? head + ", \(shadowed) shadowed." : head + ".", shadowed > 0)
    }

    static func history(_ h: SeatReport.HistoryPart) -> (text: String, warns: Bool) {
        let size: String = ByteCountFormatter.string(fromByteCount: h.transcriptBytes, countStyle: .file)
        if h.warns { return ("Transcripts older than 30 days are deleted at the next start. \(size) kept.", true) }
        return ("Kept \(h.cleanupDays ?? 30) days. \(size) of transcripts.", false)
    }

    static func housekeeping(_ items: [SeatReport.Leftover]) -> (text: String, warns: Bool) {
        (items.isEmpty ? "Nothing left over." : plural(items.count, "leftover") + ".", !items.isEmpty)
    }

    static func repo(_ r: SeatReport.RepoPart) -> (text: String, warns: Bool) {
        var parts: [String] = [r.model.title]
        if r.killSwitch { parts.append("sync switched off") }
        if case .unknownSchema = r.sync { parts.append("state.json in an unknown schema") }
        if r.remoteMatches == false { parts.append("its origin doesn't match its identity file") }
        return (parts.joined(separator: ", ") + ".", r.remoteMatches == false)
    }

    static func drift(_ d: [SeatReport.Drift], others: Int) -> (text: String, warns: Bool) {
        if others == 0 { return ("No other folder to compare.", false) }
        let n: Int = d.reduce(0) { $0 + $1.count }
        return (n == 0 ? "Same as the other folders." : plural(n, "difference") + " with " + plural(others, "other folder") + ".", false)
    }
}

/// By Seat (item 71, slice 1b): the seat picker, the seat's header and its eight read-only
/// sections. Nothing here writes to a seat; the label and mark are Sanduhr preferences.
struct ModsBySeatView: View {
    var model: ModsPageModel
    let demo: Bool
    let linked: [String]
    @ObservedObject private var streamer = StreamerMode.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // A note with no folder to sit under: a pack from Finder that isn't one Sanduhr
            // opens, or an undo into a folder not listed.
            if let note = model.importNotes.note(for: nil) {
                Text(streamer.mask.paths(note)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !model.loaded {
                Text("Reading your Claude Code folders…").font(.caption).foregroundStyle(.secondary)
            } else if let seat = model.shownSeat(demo: demo) {
                // One folder: its header says what it is; the picker comes with a second.
                if model.controls(demo: demo).picker { SeatPicker(model: model, demo: demo) }
                OtherFolderImports(model: model)
                SeatHeader(seat: seat, model: model, linked: linked)
                    .id(ModsPageModel.seatAnchor(seat.path))
                if let report = model.report(for: seat.path) {
                    SeatSections(seat: seat, report: report, model: model, demo: demo)
                }
                SeatStatuslineBox(folder: seat.path, folderName: model.display(seat.path))
                    .id(seat.path)
                    .sheet(item: Binding(get: { model.configExport }, set: { model.configExport = $0 })) { state in
                        ConfigExportSheet(model: model, state: state, close: { model.configExport = nil })
                    }
            } else {
                Text("No Claude Code folder found (~/.claude or a ~/.claude-name folder).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// One import not undone yet, with its Undo Import, which asks first and spins while it runs.
/// `folder` names the folder when it isn't the seat shown around it.
private struct ImportRecordRow: View {
    let record: ConfigImport.Record
    var model: ModsPageModel
    let folder: String?
    @ObservedObject private var streamer = StreamerMode.shared
    @State private var undoing = false

    private var running: Bool { model.undoingImports.contains(record.id) }

    var body: some View {
        HStack(spacing: 8) {
            // streamer: masked — the pack's label is the account label of the folder it was made from
            Text("Imported \(AccountDisplay.label(record.label, mask: streamer.mask))" + (folder.map { " into \($0)" } ?? "") + " \(record.at.formatted(date: .abbreviated, time: .shortened)), \(record.steps.filter { $0.kind != .folder && $0.kind != .settingsFile && $0.kind != .envObject && $0.kind != .marketplace }.count) items")
                .font(.caption).foregroundStyle(.secondary)
            if running { ProgressView().controlSize(.small) }
            Button("Undo Import…") { undoing = true }
                .disabled(running)
                .controlSize(.small)
                .help("Takes back what that import wrote. A file or setting changed since is left, and named.")
                .confirmationDialog("Undo the import into \(folder ?? model.display(record.seat))?", isPresented: $undoing) {
                    Button("Undo Import", role: .destructive) {
                        Task { model.importNotes.setNote(await model.undoImport(record).note, for: model.importNoteFolder(record.seat)) }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("The files and settings it wrote are taken back; anything changed since is left and named.")
                }
        }
    }
}

/// Config Claude proposed for this folder through `propose_config` (item 76, slice K), waiting:
/// Review opens it in the Open sheet, Dismiss drops it.
private struct ConfigProposalRow: View {
    let record: ConfigProposalRecord
    var model: ModsPageModel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").foregroundStyle(.tint)
            Text("Claude proposes: \(record.summary) (" + [(record.files, "file"), (record.settings, "setting"), (record.servers, "MCP server")]
                    .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }.joined(separator: ", ") + ")")
                .font(.caption).lineLimit(2)
            Button("Review…") { model.reviewConfigProposal(record) }
                .controlSize(.small)
                .help("Opens it like a config pack: you choose what to bring over, and only what this folder lacks can be.")
            Button("Dismiss") { ModProposalStore.shared.decideConfig(record.id, approved: false) }
                .controlSize(.small)
        }
    }
}

/// Imports into a folder chosen by Other Folder… that isn't listed as a seat: their Undo has no
/// seat to sit under, so they sit above the seats.
private struct OtherFolderImports: View {
    var model: ModsPageModel
    @ObservedObject private var streamer = StreamerMode.shared

    var body: some View {
        let listed = Set(model.seats.map { AccountData.normalized($0.path) })
        let others = model.imports.filter { !listed.contains($0.seat) }
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Imports into folders not listed here").font(.callout.weight(.semibold))
                ForEach(others) { ImportRecordRow(record: $0, model: model, folder: model.display($0.seat)) }
            }
        }
    }
}

/// One chip per seat: label, Work or Personal badge, and a dot while Claude Code runs in it.
private struct SeatPicker: View {
    var model: ModsPageModel
    let demo: Bool
    @ObservedObject private var streamer = StreamerMode.shared

    var body: some View {
        let shown = model.shownSeat(demo: demo)?.path
        ChipFlow(spacing: 6) {
            ForEach(model.pickerSeats(demo: demo)) { seat in
                Button { model.selectedSeat = seat.path } label: {
                    SeatPickerChip(seat: seat, selected: seat.path == shown, running: model.running.contains(seat.path))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(AccountDisplay.label(seat.label, mask: streamer.mask)), \(SeatMarkBadge(mark: seat.mark).title)\(model.running.contains(seat.path) ? ", Claude Code running" : "")")
            }
        }
    }
}

private struct SeatPickerChip: View {
    let seat: Seat
    let selected: Bool
    let running: Bool
    @ObservedObject private var streamer = StreamerMode.shared

    var body: some View {
        HStack(spacing: 5) {
            if running {
                Circle().fill(Color.hex("4ade80")).frame(width: 7, height: 7).help("Claude Code is running in this folder.")
            }
            Text(AccountDisplay.label(seat.label, mask: streamer.mask)).font(.callout.weight(selected ? .semibold : .regular)) // streamer: masked — a seat label is an account label
            SeatMarkBadge(mark: seat.mark)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.accentColor.opacity(selected ? 0.22 : 0.0)))
        .overlay(Capsule().strokeBorder(Color.secondary.opacity(selected ? 0 : 0.35)))
        .contentShape(Capsule())
    }
}

/// The seat's folder, account, install model, Claude Code version, whether Sanduhr's own
/// `CLAUDE_CONFIG_DIR` names it, its label and mark, and Forget Folder for one added by hand.
private struct SeatHeader: View {
    let seat: Seat
    var model: ModsPageModel
    let linked: [String]
    @ObservedObject private var streamer = StreamerMode.shared
    @State private var forgetting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(model.display(seat.path)).font(.body.monospaced()).textSelection(.enabled)
                // A seat marked work exports too, its pack stamped as from work (item 76).
                Button("Export Config…") { Task { await model.startConfigExport(seat) } }
                    .controlSize(.small)
                    .help("Writes a .sanduhrpack describing this folder: its agents, skills, plugins, MCP servers and chosen settings. You pick what goes in first.")
                Button("Open Config Pack…") { Task { await model.chooseConfigPack(seat: seat.path) } }
                    .controlSize(.small)
                    .help("Opens a .sanduhrpack into this folder. You choose what to bring over; only what the folder lacks can be.")
                if model.addedFolders.contains(seat.path) {
                    Button("Forget Folder…") { forgetting = true }
                        .controlSize(.small)
                        .help("Stop listing this folder here. Nothing in the folder changes.")
                        .confirmationDialog("Forget \(model.display(seat.path))?", isPresented: $forgetting) {
                            Button("Forget", role: .destructive) { Task { await model.forgetFolder(seat.path, linked: linked) } }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Sanduhr stops listing it. Nothing in the folder changes.")
                        }
                }
            }
            Text(facts).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(ModProposalStore.shared.pendingConfigs.filter { $0.folder == AccountData.normalized(seat.path) }) { r in
                ConfigProposalRow(record: r, model: model)
            }
            ForEach(model.imports.filter { $0.seat == AccountData.normalized(seat.path) }) { record in
                ImportRecordRow(record: record, model: model, folder: nil)
            }
            if let note = model.importNotes.note(for: seat.path) {
                Text(streamer.mask.paths(note)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let note = model.exportNotes.note(for: seat.path) {
                Text(streamer.mask.paths(note)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let note = model.configNotes[seat.path] {
                Text(streamer.mask.paths(note)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            SeatLabelControls(seat: seat, model: model)
        }
    }

    private var facts: String {
        var parts: [String] = []
        parts.append(model.linkedAccount(seat.path).map { "Account \(AccountDisplay.label($0, mask: streamer.mask))" } ?? "No account linked") // streamer: masked — the linked account
        parts.append(model.report(for: seat.path)?.repo.model.title ?? "")
        parts.append(model.claudeVersion.map { "Claude Code \($0) on PATH" } ?? "Claude Code version not known (Sanduhr doesn't run claude to ask)")
        if model.environmentSeat == seat.path { parts.append("CLAUDE_CONFIG_DIR names it for apps Sanduhr starts") }
        if seat.isDefault { parts.append("Claude Code's default folder") }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// The eight sections, each a disclosure with its summary line.
private struct SeatSections: View {
    let seat: Seat
    let report: SeatReport
    var model: ModsPageModel
    let demo: Bool

    var body: some View {
        let others = model.pickerSeats(demo: demo).filter { $0.path != seat.path }.count
        VStack(alignment: .leading, spacing: 8) {
            ForEach(SeatSectionID.allCases, id: \.self) { id in
                SeatSectionBox(id: id, summary: id.summary(model.shownReport(report, demo: demo), others: others), model: model) {
                    SeatSectionBody(id: id, seat: seat, report: report, model: model, demo: demo)
                }
            }
        }
    }
}

private struct SeatSectionBox<Content: View>: View {
    let id: SeatSectionID
    let summary: (text: String, warns: Bool)
    var model: ModsPageModel
    @ViewBuilder let content: () -> Content

    var body: some View {
        DisclosureGroup(isExpanded: expanded) {
            content()
                .padding(.top, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(id.title).font(.body.weight(.semibold))
                Text(summary.text)
                    .font(.caption)
                    .foregroundStyle(summary.warns ? Color.orange : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.secondary.opacity(0.07)))
    }

    private var expanded: Binding<Bool> {
        Binding(get: { model.openSections.contains(id.rawValue) },
                set: { open in
                    if open { model.openSections.insert(id.rawValue) } else { model.openSections.remove(id.rawValue) }
                })
    }
}

/// Which section's content to draw.
private struct SeatSectionBody: View {
    let id: SeatSectionID
    let seat: Seat
    let report: SeatReport
    var model: ModsPageModel
    let demo: Bool

    var body: some View {
        switch id {
        case .settings: SeatSettingsSection(part: report.settings, isWork: seat.isWork, display: model.display)
        case .instructions: SeatInstructionsSection(part: report.instructions, hideNames: seat.isWork)
        case .extensions: SeatExtensionsSection(seat: seat, part: report.extensions, model: model)
        case .mcp: SeatMCPSection(rows: report.mcp, hideNames: seat.isWork, display: model.display)
        case .history: SeatHistorySection(part: report.history, hideNames: seat.isWork)
        case .housekeeping: SeatHousekeepingSection(items: report.housekeeping)
        case .seat: SeatRepoSection(part: report.repo, hideNames: seat.isWork)
        case .drift: SeatDriftSection(seat: seat, report: report, model: model, demo: demo)
        }
    }
}
