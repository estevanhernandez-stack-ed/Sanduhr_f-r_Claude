import AppKit
import SwiftUI

/// One Claude Code folder's box on the Claude Code page.
struct IntegrationFolderState: Identifiable, Equatable {
    let path: String
    var mcp: IntegrationStatus
    var statusline: IntegrationStatus
    var meters: IntegrationStatus
    var hooks: IntegrationStatus = .notInstalled
    /// The statusline is Sanduhr's combined with the user's own (item 63).
    var statuslineCombined = false
    /// The `.claude.json` the placement rule picks, worked out in the load (it may read a large
    /// file), never in a view's body.
    var mcpConfigFile: String?
    var id: String { path }

    func status(_ kind: IntegrationKind) -> IntegrationStatus {
        switch kind {
        case .mcp: mcp
        case .statusline: statusline
        case .meters: meters
        case .hooks: hooks
        }
    }
}

/// The Integrations page's state (item 49): the folders, what each has, the python3 found.
/// Reads and writes run off the main thread; the folders' paths stay on this page.
@MainActor
@Observable
final class IntegrationsModel {
    private(set) var folders: [IntegrationFolderState] = []
    private(set) var python: PythonFinder.Result?
    private(set) var loaded = false
    /// A folder or action in progress.
    private(set) var busy: String?
    var note: (text: String, isError: Bool)?
    /// The folder `note` is about: it shows inside that folder's box, beside the button that was clicked, not under the
    /// whole list, where a second folder pushes it out of sight (2.42.3). Nil shows it under the list.
    private(set) var noteFolder: String?
    /// Folders picked with Choose… this time Settings is open.
    private var chosen: [String] = []

    let home = NSHomeDirectory()

    /// The folders to list: found ones, the accounts' linked ones, ones installed into, chosen.
    func load(linked: [String]) async {
        let home = self.home
        // Folders added on Mods & Config (item 71, slice 0) list here too.
        let extra = SeatPreferences.added(in: KeychainStore.accounts.defaults) + chosen
        let result = await Task.detached(priority: .userInitiated) { () -> ([IntegrationFolderState], PythonFinder.Result) in
            let installer = IntegrationInstaller.standard
            var paths = ClaudeCodeFolders.discover(home: home, environment: ProcessInfo.processInfo.environment).map(\.path)
            for p in linked + installer.installedFolders() + extra {
                let n = AccountData.normalized(p)
                if !paths.contains(n) { paths.append(n) }
            }
            let states = paths.map {
                IntegrationFolderState(path: $0, mcp: installer.status(.mcp, folder: $0),
                                       statusline: installer.status(.statusline, folder: $0),
                                       meters: installer.status(.meters, folder: $0),
                                       hooks: installer.status(.hooks, folder: $0),
                                       statuslineCombined: installer.isCombined(folder: $0),
                                       mcpConfigFile: installer.configFile(.mcp, folder: $0))
            }
            return (states, PythonFinder.find())
        }.value
        folders = result.0
        python = result.1
        loaded = true
    }

    var pythonPath: String? {
        if case .found(let path, _) = python { return path }
        return nil
    }

    func display(_ path: String) -> String { ClaudeCodeFolders.Folder(path: path).display(home: home, mask: StreamerMode.shared.mask) } // streamer: masked — a Claude Code folder path

    /// A row's buttons work: nothing in progress, and python3 found where the kind runs on it.
    func canRun(_ kind: IntegrationKind) -> Bool { busy == nil && (pythonPath != nil || !kind.needsPython) }

    /// The file `kind` is written to, from the load for `.claude.json`; settings.json is a path
    /// join only.
    func configDisplay(_ kind: IntegrationKind, folder: String) -> String {
        if kind == .mcp, let file = folders.first(where: { $0.path == folder })?.mcpConfigFile { return display(file) }
        if kind == .mcp { return display(folder) + "/.claude.json" }
        return display(IntegrationInstaller.standard.configFile(kind, folder: folder))
    }

    /// The user's statusline run once against sample statusline JSON and split into segments,
    /// with Sanduhr's, for the sheet's chips (item 63b). Nil when it couldn't run (no python3,
    /// a build without the scripts).
    func inspectStatusline(chain: String, input: Data? = nil, configDir: String? = nil) async -> StatuslineInspection? {
        guard let python = pythonPath else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> StatuslineInspection? in
            guard let args = IntegrationInstaller.standard.inspectArguments(chain: chain),
                  let text = StatuslinePreview.run(python: python, arguments: args, input: input,
                                                   configDir: configDir) else { return nil }
            return StatuslineInspection.decode(text)
        }.value
    }

    /// What the combined line prints with these picks, from the user's output (their command
    /// doesn't run again), for the sheet's live preview. Nil when it couldn't run.
    func composeStatusline(theirs: String, join: StatuslineJoin, selection: StatuslineSelection,
                           input: Data? = nil, configDir: String? = nil) async -> String? {
        guard let python = pythonPath else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> String? in
            guard let args = IntegrationInstaller.standard.composeArguments(theirs: theirs, join: join, selection: selection) else { return nil }
            return StatuslinePreview.run(python: python, arguments: args, input: input, configDir: configDir)
        }.value
    }

    /// Sanduhr's statusline printed once against the sample statusline JSON, for the page's
    /// preview (item 68). Nil when it couldn't run (no python3, a build without the scripts).
    func sampleStatusline() async -> String? {
        guard let python = pythonPath else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> String? in
            guard let args = IntegrationInstaller.standard.sampleArguments() else { return nil }
            return StatuslinePreview.run(python: python, arguments: args, input: StatuslinePreview.sampleJSON())
        }.value
    }

    /// The input for Test with live data: Sanduhr's current numbers and the folder's latest
    /// session (item 63b).
    func liveStatuslineInput(folder: String) async -> StatuslineLiveInput.Result {
        let withCwd = !StreamerMode.shared.isOn // streamer: masked — a statusline prints the working folder as the project's name
        return await Task.detached(priority: .userInitiated) { StatuslineLiveInput.build(folder: folder, withCwd: withCwd) }.value
    }

    /// The mods `folder` loads that draw status entries in Claude Code's status area (item 63b).
    func modStatusEntries(folder: String) async -> [ModStatusEntry] {
        let home = self.home
        return await Task.detached(priority: .userInitiated) { ModStatusEntries.scan(folder: folder, home: home) }.value
    }

    /// Someone else's entry under Sanduhr's key, for the consent sheet.
    func otherEntry(_ kind: IntegrationKind, folder: String) -> String? {
        IntegrationInstaller.standard.otherEntry(kind, folder: folder)
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.directoryURL = URL(fileURLWithPath: home)
        panel.prompt = "Add"
        panel.message = "Choose a Claude Code folder (one with a projects folder or a .claude.json)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard ClaudeCodeFolders.looksLikeHome(url.path, home: home) else {
            noteFolder = nil
            note = ("That folder doesn't look like a Claude Code folder: it has no projects folder and no .claude.json.", true)
            return
        }
        let p = AccountData.normalized(url.path)
        if !chosen.contains(p) { chosen.append(p) }
    }

    /// Installs (or updates) `kind` in `folder`. With `replaceOther`, someone else's entry is
    /// replaced (the consent sheet asked); with `combine`, someone else's statusline is kept and
    /// shown with Sanduhr's (item 63). Returns the other entry when one turned up unasked.
    func install(_ kind: IntegrationKind, folder: String, replaceOther: Bool, combine: StatuslineJoin? = nil,
                 selection: StatuslineSelection = StatuslineSelection(), linked: [String]) async -> String? {
        // The mod and the hooks run inside Claude Code: no python3 needed.
        guard let python = kind.needsPython ? pythonPath : (pythonPath ?? "") else { return nil }
        busy = folder
        noteFolder = folder
        defer { busy = nil }
        let outcome = await Task.detached(priority: .userInitiated) { () -> Result<IntegrationInstaller.Outcome, IntegrationInstaller.Failure> in
            do {
                return .success(try IntegrationInstaller.standard.install(kind, folder: folder, python: python,
                                                                         replaceOther: replaceOther, combine: combine,
                                                                         selection: selection))
            } catch let f as IntegrationInstaller.Failure {
                return .failure(f)
            } catch {
                return .failure(.writeFailed(file: folder))
            }
        }.value
        await load(linked: linked)
        if kind == .hooks { NotificationCenter.default.post(name: .sanduhrHooksDidChange, object: nil) }
        switch outcome {
        case .success(.installed):
            // The band takes Sanduhr's segment looks from Combine; Replace clears them (item 65f).
            if kind == .statusline, replaceOther || combine != nil {
                BandFileWriter.shared.setMeterStyles(combine != nil ? selection.theirs?.ours : nil)
            }
            if kind == .mcp {
                await checkMCPStarts(folder: folder, python: python)
                return nil
            }
            let what = combine != nil && kind == .statusline
                ? "Statusline combined with yours" : "\(kind.title) installed"
            note = ("\(what) for \(display(folder)). Claude Code sessions started from now on use it.", false)
            return nil
        case .success(.needsReplaceConsent(let other)):
            return other
        case .failure(let f):
            note = (message(f), true)
            return nil
        }
    }

    /// #144: the registration being present proves nothing. Start the server as Claude Code will and hear it answer, so a
    /// server that can't start is said now: Claude Code itself shows it as no server at all, not as a failed one.
    func checkMCPStarts(folder: String, python: String) async {
        let place = display(folder)
        noteFolder = folder
        note = (McpLaunchProbe.checking(place), false)
        let launch = IntegrationInstaller.standard.mcpLaunch(python: python)
        let probe = await Task.detached(priority: .userInitiated) {
            McpLaunchProbe.check(command: launch.command, args: launch.args)
        }.value
        note = probe.ok
            ? (McpLaunchProbe.answering(place, version: probe.version), false)
            : (McpLaunchProbe.notAnswering(place, reason: probe.reason ?? McpLaunchProbe.didNotStart), true)
    }

    /// What Check reads the registered entry with (tests point it at a temp home).
    var checkInstaller: IntegrationInstaller = .standard

    /// Check on an installed MCP row (2.42.3): start the entry `folder`'s `.claude.json` registers, as Claude Code will
    /// run it (not what Install would write now), and say what it heard.
    func checkMCP(folder: String, linked: [String]) async {
        let place = display(folder)
        busy = folder
        defer { busy = nil }
        noteFolder = folder
        note = (McpLaunchProbe.checkingInstalled(place), false)
        let installer = checkInstaller
        let read = await Task.detached(priority: .userInitiated) {
            (launch: installer.registeredMCPLaunch(folder: folder), status: installer.status(.mcp, folder: folder))
        }.value
        guard let launch = read.launch else {
            await load(linked: linked)
            note = (McpLaunchProbe.noEntry(place), true)
            return
        }
        let probe = await Task.detached(priority: .userInitiated) {
            McpLaunchProbe.check(command: launch.command, args: launch.args)
        }.value
        note = probe.ok
            ? (McpLaunchProbe.answeringInstalled(place, version: probe.version), false)
            : (McpLaunchProbe.notAnsweringInstalled(place, reason: probe.reason ?? McpLaunchProbe.didNotStart,
                                                    outdated: read.status == .outdated), true)
    }

    /// Mods & Config, By Seat's Statusline (item 71, slice 1e): new picks for Sanduhr's own
    /// entry, alone or combined, written as an update (the receipt and Remove are unchanged).
    /// Nil when written, else what went wrong.
    func repickStatusline(folder: String, selection: StatuslineSelection, combined: Bool) async -> String? {
        guard let python = pythonPath else { return "Python 3 wasn't found, so the statusline can't run." }
        busy = folder
        defer { busy = nil }
        let failure = await Task.detached(priority: .userInitiated) { () -> IntegrationInstaller.Failure? in
            do {
                _ = try IntegrationInstaller.standard.install(.statusline, folder: folder, python: python,
                                                              selection: selection, repick: true)
                return nil
            } catch let f as IntegrationInstaller.Failure {
                return f
            } catch {
                return .writeFailed(file: folder)
            }
        }.value
        if let failure { return message(failure) }
        // The band takes Sanduhr's segment looks from a combined line (item 65f).
        if combined { BandFileWriter.shared.setMeterStyles(selection.theirs?.ours) }
        return nil
    }

    func remove(_ kind: IntegrationKind, folder: String, linked: [String]) async {
        busy = folder
        defer { busy = nil }
        let failure = await Task.detached(priority: .userInitiated) { () -> IntegrationInstaller.Failure? in
            do {
                try IntegrationInstaller.standard.remove(kind, folder: folder)
                return nil
            } catch let f as IntegrationInstaller.Failure {
                return f
            } catch {
                return .writeFailed(file: folder)
            }
        }.value
        await load(linked: linked)
        if kind == .hooks { NotificationCenter.default.post(name: .sanduhrHooksDidChange, object: nil) }
        noteFolder = folder
        note = failure.map { (message($0), true) }
            ?? ("\(kind.title) removed from \(display(folder)).", false)
    }

    /// Remove refused: the record of what Sanduhr wrote there was set aside as unreadable.
    nonisolated static func setAsideText(_ file: String) -> String {
        "Sanduhr's record of what it wrote to \(file) couldn't be read and was set aside, so Remove can't undo it exactly. Nothing was changed. Edit the file by hand, or reinstall and then Remove."
    }

    private func message(_ f: IntegrationInstaller.Failure) -> String {
        switch f {
        case .malformed(let file):
            return "Couldn't safely edit \(display(file)): it isn't valid JSON, so Sanduhr left it as it is. Fix or remove the file in Claude Code, then try again."
        case .scriptsMissing:
            return "This copy of Sanduhr doesn't contain the integration scripts. Nothing was changed."
        case .writeFailed(let file):
            return "Couldn't write \(display(file)). Nothing was changed."
        case .receiptSetAside(let file):
            return IntegrationsModel.setAsideText(display(file))
        }
    }
}

/// Settings, Claude Code (raw value `integrations`; item 49, Settings v2 slice 2): one home for
/// what Sanduhr installs into Claude Code folders: the MCP server, the statusline and the Claude
/// Code hook, per folder, with the account each folder follows. The meters mod is a mod, so
/// its controls live on Mods & Config (2026-10-08); each folder shows its state in one line with
/// the way there. Its consent points at the accounts' Share with your agents choices.
struct IntegrationsSettings: View {
    var vm: UsageViewModel
    @Bindable var navigation: SettingsNavigation
    @State private var model = IntegrationsModel()
    @State private var consent: IntegrationConsent?

    /// The accounts' linked folders, listed even where discovery wouldn't find them.
    private var linked: [String] { vm.realAccountLabels.compactMap { vm.dataChoices(for: $0).folder } }
    /// Mods & Config's model, kept by the window: each folder's meters mod state, read only here.
    private var mods: ModsPageModel { navigation.modsPage }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Its preview draws only sample input, so its folded strip says so (slice 3).
                PreviewFold(page: .integrations, note: PreviewSamples.statusline.label) { IntegrationsPreview(model: model) }
                NeedsAccountNote(vm: vm, text: NeedsAccountNote.claudeCode)
                IntegrationsIntro()
                PythonRow(model: model, reload: reload)
                    .settingsAnchor(SettingsAnchor.python)
                HStack {
                    Text("Folders").font(.headline)
                    Spacer()
                    Button("Add Folder…") {
                        model.choose()
                        reload()
                    }
                }
                .settingsAnchor(SettingsAnchor.folders)
                folderList
                GlowHint()
                if let note = model.note, model.noteFolder == nil {
                    IntegrationNote(text: note.text, isError: note.isError)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            await model.load(linked: linked)
            await mods.load(linked: linked)
        }
        .sheet(item: $consent) { c in
            IntegrationConsentSheet(consent: c, vm: vm, model: model,
                                    install: { join, selection in confirm(c, combine: join, selection: selection) },
                                    openAccounts: {
                                        consent = nil
                                        navigation.selection = .credentials
                                    },
                                    closeSheet: { consent = nil },
                                    cancel: { consent = nil })
                .environment(\.openModsPage) {
                    consent = nil
                    navigation.selection = .mods
                }
        }
    }

    @ViewBuilder
    private var folderList: some View {
        if model.loaded && model.folders.isEmpty {
            Text("No Claude Code folder found (~/.claude or a ~/.claude-name folder). Add one to install into it.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        ForEach(model.folders) { f in
            IntegrationFolderBox(folder: f, model: model, owner: vm.account(linkedTo: f.path),
                                 meters: MetersModStatus.text(mods.own.first { $0.folder == f.path }, fallback: f.meters),
                                 install: { kind in ask(kind, folder: f.path) },
                                 update: { kind in Task { await run(kind, folder: f.path, replace: false, combine: nil) } },
                                 remove: { kind in Task { await model.remove(kind, folder: f.path, linked: linked) } },
                                 check: { Task { await model.checkMCP(folder: f.path, linked: linked) } },
                                 openAccounts: { owner in
                                     navigation.accountToShow = owner
                                     navigation.selection = .credentials
                                 })
        }
    }

    /// Reads both models again: Add Folder… and Check Again can change what each shows.
    private func reload() {
        Task {
            await model.load(linked: linked)
            await mods.load(linked: linked)
        }
    }

    private func ask(_ kind: IntegrationKind, folder: String) {
        model.note = nil
        consent = IntegrationConsent(kind: kind, folder: folder, other: model.otherEntry(kind, folder: folder))
    }

    private func confirm(_ c: IntegrationConsent, combine: StatuslineJoin?, selection: StatuslineSelection) {
        consent = nil
        Task {
            await run(c.kind, folder: c.folder, replace: c.other != nil && combine == nil, combine: combine,
                      selection: selection)
        }
    }

    private func run(_ kind: IntegrationKind, folder: String, replace: Bool, combine: StatuslineJoin?,
                     selection: StatuslineSelection = StatuslineSelection()) async {
        if let other = await model.install(kind, folder: folder, replaceOther: replace, combine: combine,
                                           selection: selection, linked: linked) {
            consent = IntegrationConsent(kind: kind, folder: folder, other: other)
        }
    }
}

private struct IntegrationsIntro: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Claude Code").font(.headline)
            Text("The MCP server lets Claude Code ask Sanduhr about your usage, as each account's Share with your agents choice allows. The statusline shows the active account's meters under Claude Code's prompt, whichever account a folder is linked to; Sanduhr's meters mod draws them as bars above it, switched on Mods & Config. The Claude Code hook lets Claude Code tell Sanduhr when a session waits on you or finishes, so Sanduhr can notify you, show a card on the Desk and glow the notch. Each is installed per Claude Code folder: Sanduhr adds one entry to that folder's settings, keeps a backup of the file beside it, and Remove takes the entry out again. Nothing leaves this Mac.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The python3 the scripts run with, or what is needed when there is none.
private struct PythonRow: View {
    var model: IntegrationsModel
    let reload: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch model.python {
            case .found(let path, let version):
                Text("Runs with Python \(version) at \(path).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .tooOld(let path, let version):
                missing("The Python at \(path) is \(version); the integrations need 3.9 or later.")
            case .missing:
                missing("The integrations run on Python 3.9 or later, and none was found.")
            case nil:
                Text("Looking for Python…").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func missing(_ first: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(first + " macOS includes one with Apple's Command Line Tools; Python from python.org or Homebrew works too. Sanduhr doesn't start an install on its own.")
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Install Command Line Tools…") { PythonFinder.installCommandLineTools() }
                Button("Check Again", action: reload)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange.opacity(0.12)))
    }
}

/// Where the glow the hooks feed is switched on (item 51).
private struct GlowHint: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("The Claude Code hook only tells Sanduhr; the glow itself is off until you turn it on in Notch, Notch glow.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            SettingsLinkButton(.notch, anchor: SettingsAnchor.glow)
        }
        .settingsAnchor(SettingsAnchor.glowHint)
    }
}

/// One folder: the account it follows, then its MCP server, statusline and Claude Code hook
/// rows, and the meters mod's state with the way to Mods & Config.
private struct IntegrationFolderBox: View {
    @ObservedObject private var streamer = StreamerMode.shared
    let folder: IntegrationFolderState
    var model: IntegrationsModel
    let owner: String?
    /// "Meters above the prompt: on" (MetersModStatus).
    let meters: String
    let install: (IntegrationKind) -> Void
    let update: (IntegrationKind) -> Void
    let remove: (IntegrationKind) -> Void
    /// Check on the MCP server row (2.42.3).
    let check: () -> Void
    let openAccounts: (String?) -> Void

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                FolderAccountRow(owner: owner, open: { openAccounts(owner) })
                ForEach(IntegrationFolderKinds.withControls, id: \.self) { kind in
                    IntegrationRow(kind: kind, status: folder.status(kind),
                                   combined: kind == .statusline && folder.statuslineCombined,
                                   file: model.configDisplay(kind, folder: folder.path),
                                   enabled: model.canRun(kind),
                                   install: { install(kind) }, update: { update(kind) },
                                   remove: { remove(kind) },
                                   check: kind == .mcp ? check : nil)
                }
                MetersModLine(text: meters)
                if let note = model.note, model.noteFolder == folder.path {
                    IntegrationNote(text: note.text, isError: note.isError)
                }
            }
            .padding(4)
        } label: {
            Text(model.display(folder.path)).font(.body.monospaced())
        }
    }
}

/// The line saying what the last action did: green, or red for an error.
private struct IntegrationNote: View {
    let text: String
    let isError: Bool

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(Color.hex(isError ? "f87171" : "4ade80"))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The rows with controls in a Claude Code folder box: the meters mod's are on Mods & Config.
enum IntegrationFolderKinds {
    static let withControls = IntegrationKind.allCases.filter { $0 != .meters }
}

/// The account a folder follows (Settings v2, F18): the one Accounts' Data links to it, or the
/// active account, and whose meters its sessions show (item 74). The link itself is set in Accounts.
private struct FolderAccountRow: View {
    let owner: String?
    let open: () -> Void
    @ObservedObject private var streamer = StreamerMode.shared

    /// The linked account as it reads on screen (its codename on stream).
    private var shownOwner: String? { owner.map { AccountDisplay.label($0, mask: streamer.mask) } } // streamer: masked — the account a folder links

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("Account").frame(width: 150, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.text(shownOwner))
                Text(SeatSnapshots.metersHere(owner: shownOwner)) // "Meters here show Work" (item 74)
            }
            .font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Button("Change in Accounts…", action: open)
        }
    }

    /// "Work", or "Follows the active account" for a folder no account links.
    static func text(_ owner: String?) -> String { owner ?? "Follows the active account" }
}

/// The meters mod's state in a folder, no controls: they live on Mods & Config (2026-10-08).
private struct MetersModLine: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(text).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            SettingsLinkButton(.mods, anchor: SettingsAnchor.metersMod)
        }
    }
}

private struct IntegrationRow: View {
    let kind: IntegrationKind
    let status: IntegrationStatus
    /// The statusline is combined with the user's own (item 63).
    var combined = false
    let file: String
    let enabled: Bool
    let install: () -> Void
    let update: () -> Void
    let remove: () -> Void
    /// Starts what is registered and says whether it answers; only the MCP server row has it (2.42.3).
    var check: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(kind.title).frame(width: 150, alignment: .leading)
            statusText
            Spacer(minLength: 8)
            buttons
        }
    }

    private var statusText: some View {
        let (text, color): (String, Color) = switch status {
        case .installed: (combined ? "Combined with your statusline" : "Installed", Color.hex("4ade80"))
        case .outdated: ("Outdated", .orange)
        case .notInstalled: ("Not installed", .secondary)
        case .other: (kind == .statusline ? "Another statusline is set" : "Another sanduhr entry is set", .secondary)
        case .unreadable: ("\(file) isn't valid JSON", Color.hex("f87171"))
        }
        return Text(text).font(.caption).foregroundStyle(color)
    }

    @ViewBuilder
    private var buttons: some View {
        switch status {
        case .notInstalled, .other:
            Button("Install…", action: install).disabled(!enabled)
        case .outdated:
            HStack {
                checkButton
                Button("Update", action: update).disabled(!enabled)
                Button("Remove", action: remove).disabled(!enabled)
            }
        case .installed:
            HStack {
                checkButton
                Button("Remove", action: remove).disabled(!enabled)
            }
        case .unreadable:
            EmptyView()
        }
    }

    @ViewBuilder
    private var checkButton: some View {
        if let check {
            Button("Check", action: check)
                .disabled(!enabled)
                .help("Start the registered server the way Claude Code does, and say whether it answers.")
        }
    }
}

/// What the consent sheet is about.
struct IntegrationConsent: Identifiable, Equatable {
    let kind: IntegrationKind
    let folder: String
    /// Someone else's entry the install would replace.
    let other: String?
    var id: String { "\(kind.rawValue)|\(folder)" }
}

/// Before an install: what Claude Code (and Claude) get, what is written where.
private struct IntegrationConsentSheet: View {
    @ObservedObject private var streamer = StreamerMode.shared
    let consent: IntegrationConsent
    var vm: UsageViewModel
    var model: IntegrationsModel
    /// Install; a join combines someone else's statusline with Sanduhr's (item 63), keeping the
    /// segments picked (item 63b).
    let install: (StatuslineJoin?, StatuslineSelection) -> Void
    let openAccounts: () -> Void
    /// Closes the sheet on the way to a page a link button opens.
    let closeSheet: () -> Void
    let cancel: () -> Void
    @State private var join: StatuslineJoin = .line
    @State private var selection = StatuslineSelection()
    @State private var band = false

    /// The statusline sheet when one is already set: Combine, Replace or Cancel.
    private var offersCombine: Bool { consent.kind == .statusline && consent.other != nil }

    /// The sheet's content scrolls above its buttons, so a tall Combine picker never pushes them
    /// off the screen (2026-10-07). About 220 points stay for the title bar and the buttons.
    static var maxContentHeight: CGFloat {
        max(260, (NSScreen.main?.visibleFrame.height ?? 800) - 220)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    if offersCombine, let other = consent.other {
                        CombineChoice(other: other, folder: model.display(consent.folder), folderPath: consent.folder,
                                      model: model, join: $join,
                                      selection: $selection, band: $band)
                    } else if let other = consent.other {
                        ReplaceNotice(other: other, folder: model.display(consent.folder), kind: consent.kind)
                    }
                    Text(writes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: Self.maxContentHeight)
            .fixedSize(horizontal: false, vertical: true)
            buttons
        }
        .padding(20)
        .frame(width: offersCombine ? 600 : 460)
    }

    @ViewBuilder
    private var header: some View {
        Text(Self.headline(consent.kind))
            .font(.headline)
        if consent.kind == .mcp {
            MCPConsentBody(vm: vm, folder: model.display(consent.folder), openAccounts: openAccounts)
        } else if consent.kind == .hooks {
            HooksConsentBody(folder: model.display(consent.folder), closeSheet: closeSheet)
        } else {
            Text("Claude Code sessions using \(model.display(consent.folder)) show the active account's session and weekly meters under the prompt, read from the numbers Sanduhr saves on this Mac. Claude Code shows the line to you; it isn't added to the conversation.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack {
            Spacer()
            if offersCombine {
                Button("Cancel", role: .cancel, action: cancel).keyboardShortcut(.cancelAction)
                Button("Replace") { install(nil, StatuslineSelection()) }
                Button("Combine") { install(join, banded) }
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Not Now", role: .cancel, action: cancel).keyboardShortcut(.cancelAction)
                Button(consent.other == nil ? "Install" : "Replace and Install") { install(nil, StatuslineSelection()) }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    /// The picks with the band choice (item 65f).
    private var banded: StatuslineSelection {
        var s = selection
        s.band = band
        return s
    }

    static func headline(_ kind: IntegrationKind) -> String {
        switch kind {
        case .mcp: "Let Claude Code ask Sanduhr about your usage?"
        case .statusline: "Show the meters in Claude Code?"
        case .meters: MetersConsentSheet.headline
        case .hooks: HooksConsentCopy.headline
        }
    }

    /// What Install writes, where.
    private var writes: String {
        let file = model.configDisplay(consent.kind, folder: consent.folder)
        if consent.kind == .hooks { return HooksConsentCopy.writes(file: file) }
        if offersCombine {
            return "Either way Sanduhr sets \(consent.kind.keyPath) in \(file), keeping your line's padding, refresh interval and vim setting, and keeps a copy of the file as it was, with .sanduhr-backup added to its name. Remove puts your statusline back exactly as it is now."
        }
        return "Sanduhr sets \(consent.kind.keyPath) in \(file) and keeps a copy of the file as it was, with .sanduhr-backup added to its name. Remove takes the entry out again."
    }
}

/// Someone else's entry the install replaces (the MCP server named sanduhr).
private struct ReplaceNotice: View {
    let other: String
    let folder: String
    let kind: IntegrationKind

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(folder) already has \(kind == .statusline ? "a statusline" : "an MCP server named sanduhr"):")
                .fixedSize(horizontal: false, vertical: true)
            OtherCommandBox(text: other)
            Text("Installing replaces it. Sanduhr keeps it and puts it back when you remove Sanduhr's.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The other entry's text, set off in a box.
struct OtherCommandBox: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.monospaced())
            .lineLimit(3)
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.secondary.opacity(0.12)))
    }
}

/// The Claude Code hook's Install question (2.47): what it tells Sanduhr, and exactly what it reads
/// and keeps. Pinned by IntegrationHooksTests.
enum HooksConsentCopy {
    /// The Install question: the hook notifies, shows a Desk card and glows, so the headline names the events.
    static let headline = "Let Claude Code tell Sanduhr when it finishes or needs you?"

    static func lead(_ folder: String) -> String {
        "Claude Code sessions using \(folder) tell Sanduhr when you send a prompt, when they wait on you (a permission prompt or a question) and when a turn finishes, so Sanduhr can time the turn, notify you and glow the notch."
    }

    static let keeps = "The hook reads what Claude Code hands it, which includes your prompt, and keeps only the session's folder and its session id. It writes those two to a small file in Sanduhr's folder, which Sanduhr deletes as it reads it, and nothing else. Nothing leaves this Mac, and while Sanduhr isn't running the hook writes nothing."

    static let background = "Only with Watchers, Show Claude Code's background work on: when a turn finishes, the hook also hands Sanduhr the session's background tasks (each one's kind, status and short description, and the Claude Code folder), never a command. Sanduhr reads that and deletes it at once."

    /// What Install writes, where.
    static func writes(file: String) -> String {
        "Sanduhr adds one entry to each of \(IntegrationKind.hooks.keyPath) in \(file), keeping every hook already there, and keeps a copy of the file as it was, with .sanduhr-backup added to its name. Remove takes out only those three entries."
    }
}

/// What the Claude Code hook tells Sanduhr (item 51, 2.47), and where the glow is switched on.
private struct HooksConsentBody: View {
    let folder: String
    let closeSheet: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(HooksConsentCopy.lead(folder))
                .fixedSize(horizontal: false, vertical: true)
            Text(HooksConsentCopy.keeps)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(HooksConsentCopy.background)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline) {
                Text("The glow stays off until you turn it on in Notch, Notch glow.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                SettingsLinkButton(.notch, anchor: SettingsAnchor.glow, before: closeSheet)
            }
        }
    }
}

/// What each account lets the MCP server read, and the way to change it.
private struct MCPConsentBody: View {
    var vm: UsageViewModel
    let folder: String
    let openAccounts: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Claude Code sessions using \(folder) can call Sanduhr's tools. What they read follows each account's Share with your agents choice, and answers become part of those conversations:")
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(vm.realAccountLabels, id: \.self) { label in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(label).font(.callout.weight(.medium))
                        Text(Self.shares(vm.dataChoices(for: label).share)).font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.leading, 8)
            if !vm.realAccountLabels.contains(where: { vm.dataChoices(for: $0).share != .off }) {
                Text("No account shares anything now, so the tools answer with nothing until you choose otherwise.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Change in Accounts…", action: openAccounts)
            Text("The server reads only files on this Mac, never your session key, and never uses the network.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    static func shares(_ s: ShareChoice) -> String {
        switch s {
        case .off: "Off: nothing"
        case .meters: "Meters: the meters and their history"
        case .activity: "Meters and activity: also Claude Code tokens by day, model and project"
        }
    }
}
