import AppKit
import os
import Vision

/// sanduhr://debug/... for the smoke tools in mac/smoke/: window renders, the accessibility tree
/// and the app's state as YAML, and a few actions that drive the app. Off unless DebugGate says
/// so; then every such link is ignored with one log line. Development tooling only.
@MainActor
enum DebugHooks {
    private static let log = Logger(subsystem: "com.626labs.sanduhr", category: "debug")

    static var isOn: Bool {
        DebugGate.isOn(defaultsFlag: UserDefaults.standard.bool(forKey: DebugGate.defaultsKey),
                       environment: ProcessInfo.processInfo.environment)
    }

    static func handle(_ url: URL, app: AppDelegate) {
        guard isOn else {
            log.info("debug link ignored: hooks are off (smoke enable turns them on)")
            return
        }
        let request = DebugLink.parse(url)
        let dir = request.dir.map { URL(fileURLWithPath: $0, isDirectory: true) }
        if let dir {
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                for stale in ["done", "error"] {
                    try? FileManager.default.removeItem(at: dir.appendingPathComponent(stale))
                }
            } catch {
                log.error("debug: cannot create \(dir.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return
            }
        }
        guard let command = request.command else {
            finish(dir, error: request.error ?? "bad debug link")
            return
        }
        log.info("debug: \(url.absoluteString, privacy: .public)")
        switch command {
        case .snapshot:
            guard let dir else { return }
            let run = {
                do {
                    try snapshot(into: dir, app: app)
                    finish(dir)
                } catch {
                    finish(dir, error: error.localizedDescription)
                }
            }
            if primeAccessibility() {
                // SwiftUI builds its element tree a moment after it hears a client is listening.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { run() }
            } else {
                run()
            }
        case .action(.theme(let id), _) where ThemeRegistry.theme(id: id) == nil:
            finish(dir, error: "unknown theme: \(id) (one of \(ThemeRegistry.themes.map(\.id).joined(separator: ", ")))")
        case .action(.hotKey(let s, let combo, _), _)
            where SanduhrHotKeys.check(combo ?? s.defaultCombo, for: s) != nil:
            finish(dir, error: "hot-key refused: \(SanduhrHotKeys.check(combo ?? s.defaultCombo, for: s)!.note)")
        case .action(.look(let id), _) where DeskReadyLooks.look(id) == nil:
            finish(dir, error: "look: unknown look \(id) (one of \(DeskReadyLooks.all.map(\.id).joined(separator: ", ")))")
        case .action(.widgetRemove(let id), _) where !removable(id):
            finish(dir, error: "widget-remove: \(id) is not an installed made-here pack")
        case .action(.sources(let steps), _):
            // The Sources group's refusals (a color that is not hex, Primary on a source that is off) are the error.
            if let refusal = app.applySourcesForSmoke(steps) {
                finish(dir, error: refusal)
            } else {
                perform(.sources(steps), app: app) { finish(dir) }
            }
        case .action(let action, _):
            perform(action, app: app) { finish(dir) }
        }
    }

    /// A made-here pack by this id is installed (a catalog pack is never removed by a hook).
    private static func removable(_ id: String) -> Bool {
        SettingsWindowController.shared.widgetsPage.installed.contains { $0.id == id && $0.madeHere }
    }

    /// The status line the last `look` answered, for state.yaml's `desk.look_line` (nil until one ran, or during Reset).
    private static var lookLine: String?

    /// The last `reset --dry-run` plan, for state.yaml's `reset_dry_run` (nil until one ran).
    private static var resetDryRun: Reset.Report?

    private static var accessibilityPrimed = false

    /// SwiftUI hosting views expose no children until an assistive client says it is listening,
    /// which VoiceOver does by setting AXEnhancedUserInterface (and Electron-style clients
    /// AXManualAccessibility) on the app. The app sets them on itself once, the first time the
    /// hooks need the tree. Returns true on that first call, so the caller can let SwiftUI
    /// build the tree before walking it.
    private static func primeAccessibility() -> Bool {
        guard !accessibilityPrimed else { return false }
        accessibilityPrimed = true
        let set = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        for attribute in ["AXEnhancedUserInterface", "AXManualAccessibility"] where NSApp.responds(to: set) {
            _ = NSApp.perform(set, with: NSNumber(value: true), with: attribute)
        }
        return true
    }

    /// `done` (empty) or `error` (the message), written last so the caller can wait on it.
    private static func finish(_ dir: URL?, error: String? = nil) {
        if let error { log.error("debug: \(error, privacy: .public)") }
        guard let dir else { return }
        let name = error == nil ? "done" : "error"
        try? Data((error ?? "").utf8).write(to: dir.appendingPathComponent(name), options: .atomic)
    }

    // MARK: Actions

    private static func perform(_ action: DebugAction, app: AppDelegate, then done: @escaping @MainActor () -> Void) {
        // Most actions change SwiftUI state; a short beat lets the windows lay out before the
        // caller snapshots them.
        let settle = { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { MainActor.assumeIsolated { done() } } }
        switch action {
        case .showWidget: app.showPanel()
        case .hideWidget: app.hidePanel()
        case .settings(let section, let anchor): SettingsWindowController.shared.show(section, anchor: anchor)
        case .settingsLink(let section): SettingsWindowController.shared.show(section)
        case .settingsSearch(let query): SettingsWindowController.shared.search(query)
        case .closeSettings: SettingsWindowController.shared.close()
        case .refresh:
            Task { @MainActor in
                await app.viewModel.refresh()
                settle()
            }
            return
        case .testAlert: Notifier.shared.sendTest()
        case .pulse(let tier): DeskController.shared.pulse([tier])
        case .tool(let command): app.perform(command)
        case .desk(let on):
            UserDefaults.desk.set(on, forKey: DeskController.enabledKey)
            DeskController.shared.apply()
        case .notch(let on):
            UserDefaults.desk.set(on, forKey: DeskController.notchKey)
        case .notchPill(let mode):
            // off clears the override too, so a notched Mac goes back to its island alone.
            let desk = UserDefaults.desk
            NotchPill.set(mode != .off, in: desk)
            switch mode {
            case .force: desk.set(true, forKey: NotchPill.debugForceKey)
            case .off: desk.removeObject(forKey: NotchPill.debugForceKey)
            case .on: break
            }
            DeskController.shared.applyPill()
        case .justTheDesk(let on):
            app.setUsageForSmoke(!on)
        case .setup(let desktop, let usage, let codex):
            app.applySetupForSmoke(desktop: desktop, usage: usage, codex: codex)
        case .sources:
            break    // handled in handle(), where a refusal can become the error
        case .notify(let step): app.notifyForSmoke(step)
        case .drawers(let step):
            // Only against a stand-in Desktop: without the override a smoke run would sort, or
            // put back, the real Desktop's files.
            guard DebugDrawersGuard.allowed() else {
                NSLog("Sanduhr debug: drawers action refused without %@", DrawerDesktop.overrideVariable)
                break
            }
            let service = DrawerService.shared
            switch step {
            case .on: service.turnOn()
            case .sort: service.sort()
            case .apply: service.apply()
            case .off: service.confirmTurnOff()
            }
        case .cameraLight(let on): CameraLightController.shared.setManual(on)
        case .glow: NotchGlowController.shared.fire()
        case .look(let id): lookLine = DeskLookApplier.shared.apply(id: id, now: Date())
        case .lookPutBack: DeskDesignApply.Undo.read(UserDefaults.desk)?.putBack(in: UserDefaults.desk)
        case .demo(let on):
            DeskController.shared.model.setDemo(on)
            // The widget, the menu bar, both Claude meters pieces, Usage and Accounts (slice 4).
            app.viewModel.setDemo(on)
            BandFileWriter.shared.refresh()
        case .theme(let id): app.viewModel.selectTheme(id: id)
        case .cycleAccount: app.viewModel.cycleAccount()
        case .usage(let tab): SettingsWindowController.shared.show(.usage, usageTab: tab)
        case .whatsNew(let open):
            if open { WhatsNewWindowController.shared.show() } else { WhatsNewWindowController.shared.close() }
        case .tour(let step): WelcomeTourWindowController.shared.show(step: step - 1)
        case .closeTour: WelcomeTourWindowController.shared.close()
        case .watchTest(let test): WatcherStore.shared.debug(test)
        case .launcherTest(let test): LauncherStore.shared.debug(test)
        case .avTest(.camera, let on): AVIndicatorController.shared.setFake(camera: on)
        case .avTest(.mic, let on): AVIndicatorController.shared.setFake(mic: on)
        case .messageEditor(.add):
            SettingsWindowController.shared.show(.message)
            SettingsWindowController.shared.messageEditor.debugAdd()
            SettingsWindowController.shared.revealNewLine()
        case .messageEditor(.revert): SettingsWindowController.shared.messageEditor.load()
        case .deskArrange(.start): DeskController.shared.arrangeDesk()
        case .deskArrange(.test): DeskController.shared.model.arrange.smokeEdit()
        case .deskArrange(.hide): DeskController.shared.model.arrange.smokeHide()
        case .deskArrange(.show): DeskController.shared.model.arrange.smokeShow()
        case .deskArrange(.done): DeskController.shared.endArrange(keep: true)
        case .deskArrange(.cancel): DeskController.shared.endArrange(keep: false)
        case .hotKey(let s, let combo, let anyway):
            // Refused because macOS uses the keys, the refusal shows in state.yaml (`hot_keys.<s>_refusal`).
            if let combo { ShortcutRecorderModel.shared.save(combo, for: s, insist: anyway) } else { ShortcutRecorderModel.shared.reset(s) }
        case .modsConfig(let tab, let seat):
            SettingsWindowController.shared.show(.mods)
            SettingsWindowController.shared.modsPage.showTab(tab, seat: seat)
        case .modsSheet(let sheet):
            let mods = SettingsWindowController.shared.modsPage
            SettingsWindowController.shared.show(.mods)
            mods.showTab(.bySeat, seat: nil)
            let demo = app.viewModel.demo
            // The page reads the folders off the main thread: wait for them, then open the sheet.
            Task { @MainActor in
                for _ in 0..<100 where !mods.loaded { try? await Task.sleep(nanoseconds: 100_000_000) }
                guard mods.loaded else { return }
                switch sheet {
                case .export:
                    if let seat = mods.shownSeat(demo: demo) { await mods.startConfigExport(seat) }
                case .exportSample:
                    mods.configExport = SampleConfigPack.exportState()
                case .importSample:
                    mods.configImport = SampleConfigPack.state(seat: SampleConfigPack.seat)
                }
            }
        case .widgetFromFile(let path):
            // The same call the panel makes; nil data is the "couldn't be read" sentence.
            SettingsWindowController.shared.widgetsPage.installFromFile(FileManager.default.contents(atPath: path))
        case .widgetRemove(let id):
            SettingsWindowController.shared.widgetsPage.uninstall(id)
        case .resetDryRun:
            // Reads the plan only: no step runs (Reset.perform is the sheet's alone).
            resetDryRun = Reset.dryRun(in: .standard)
        }
        settle()
    }

    // MARK: Snapshot

    private struct Failure: LocalizedError {
        let errorDescription: String?
    }

    private static func snapshot(into dir: URL, app: AppDelegate) throws {
        let windows = sanduhrWindows()
        let names = DebugTree.uniqueNames(windows.map(\.kind))
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        var entries: [DebugWindowEntry] = []
        for (window, name) in zip(windows.map(\.window), names) {
            let rendered = render(window)
            if let png = rendered?.png {
                try png.write(to: dir.appendingPathComponent("\(name).png"), options: .atomic)
            }
            var budget = DebugTree.maxNodes
            var tree = (window.accessibilityChildren() ?? []).flatMap {
                walk($0, depth: 0, budget: &budget, primaryHeight: primaryHeight)
            }
            if let rendered, let view = window.contentView {
                let area = DebugTree.topLeft(window.convertToScreen(view.convert(view.bounds, to: nil)),
                                             primaryHeight: primaryHeight)
                tree += recognizeText(rendered.image, in: area)
            }
            entries.append(DebugWindowEntry(
                name: name, windowID: window.windowNumber, title: window.title,
                frame: DebugTree.topLeft(window.frame, primaryHeight: primaryHeight),
                visible: window.isVisible, tree: tree))
        }
        try write(.list(entries.map(\.yaml)), to: dir.appendingPathComponent("tree.yaml"))
        try write(DebugState.yaml(state(app)), to: dir.appendingPathComponent("state.yaml"))
    }

    private static func write(_ node: YAMLNode, to url: URL) throws {
        try Data(YAMLEmitter.emit(node).utf8).write(to: url, options: .atomic)
    }

    /// Sanduhr's windows on screen and what each one is. The status item's own window and
    /// open menus are left out.
    private static func sanduhrWindows() -> [(window: NSWindow, kind: String)] {
        let desk = DeskController.shared
        let settings = SettingsWindowController.shared.window
        return NSApp.windows.compactMap { w in
            guard w.isVisible else { return nil }
            let kind: String
            if w is FloatingPanel { kind = "widget" }
            else if w === desk.window || desk.extraDeskWindows.contains(where: { $0 === w }) { kind = "desk" }
            else if w === desk.wingsWindow { kind = "notch" }
            else if w === desk.pillWindow { kind = "pill" }
            else if w === CameraLightController.shared.window { kind = "camera" }
            else if w === NotchGlowController.shared.window { kind = "glow" }
            else if w === AVIndicatorController.shared.window { kind = "indicators" }
            else if w === settings { kind = "settings" }
            else if w === WhatsNewWindowController.shared.window { kind = "whats-new" }
            else if w === WelcomeTourWindowController.shared.window { kind = "welcome-tour" }
            else if w.isSheet || w.sheetParent != nil { kind = "sheet" }
            else {
                let cls = String(describing: type(of: w))
                if cls.contains("StatusBar") || cls.contains("Menu") || cls.contains("Popover") { return nil }
                kind = "window"
            }
            return (w, kind)
        }
    }

    /// The window's content drawn in process at backing scale, as PNG. Needs no Screen
    /// Recording permission; vibrancy and other compositor effects may draw flat.
    private static func render(_ window: NSWindow) -> (png: Data, image: CGImage)? {
        guard let view = window.contentView, view.bounds.width > 0, view.bounds.height > 0,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]), let image = rep.cgImage else { return nil }
        return (png, image)
    }

    /// The text actually drawn in a window, read from its render with Vision: one `OCRText` node
    /// per line, label = the text, frame on screen. SwiftUI only exposes its accessibility tree to
    /// a real assistive client, which the smoke tools are not, so this is what they match on.
    /// It also catches text that is clipped or drawn outside the window, which a tree would not.
    ///
    /// Vision runs off the main thread with a time limit: a synchronous call once never returned
    /// during a long smoke run and froze the app (2026-10-04). A window whose text is not read in
    /// time reports none, and the snapshot goes on.
    private static func recognizeText(_ image: CGImage, in area: CGRect) -> [DebugTreeNode] {
        let job = TextJob()
        job.request.recognitionLevel = .accurate
        job.request.usesLanguageCorrection = false
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            do { try VNImageRequestHandler(cgImage: image).perform([job.request]) } catch { job.error = error }
            done.signal()
        }
        guard done.wait(timeout: .now() + textTimeout) == .success else {
            job.request.cancel()
            log.error("debug: text recognition timed out after \(Int(textTimeout), privacy: .public) s")
            return []
        }
        if let error = job.error {
            log.error("debug: text recognition failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
        return (job.request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string, !text.isEmpty else { return nil }
            return DebugTreeNode(role: "OCRText", label: text,
                                 frame: DebugTree.screenRect(normalized: observation.boundingBox, in: area))
        }
    }

    /// One element and what is under it. Elements that are not accessibility elements of their
    /// own (plain container views) are skipped and their children take their place.
    /// How long one window's text recognition may take before the snapshot gives up on it.
    private static let textTimeout: TimeInterval = 5

    /// The request and its error, handed to the background queue and read back after the wait.
    private final class TextJob: @unchecked Sendable {
        let request = VNRecognizeTextRequest()
        var error: Error?
    }

    private static func walk(_ any: Any, depth: Int, budget: inout Int,
                             primaryHeight: CGFloat) -> [DebugTreeNode] {
        guard budget > 0, depth < DebugTree.maxDepth,
              let element = any as? NSAccessibilityProtocol else { return [] }
        let children = (element.accessibilityChildren() ?? []).flatMap {
            walk($0, depth: depth + 1, budget: &budget, primaryHeight: primaryHeight)
        }
        guard element.isAccessibilityElement() else { return children }
        budget -= 1
        let label = [element.accessibilityLabel(), element.accessibilityTitle()]
            .compactMap { $0 }.first { !$0.isEmpty }
        return [DebugTreeNode(
            role: element.accessibilityRole()?.rawValue,
            subrole: element.accessibilitySubrole()?.rawValue,
            label: label,
            value: DebugTree.value(element.accessibilityValue()),
            enabled: element.isAccessibilityEnabled(),
            frame: DebugTree.topLeft(element.accessibilityFrame(), primaryHeight: primaryHeight),
            children: children)]
    }

    // MARK: State

    private static func state(_ app: AppDelegate) -> DebugStateInput {
        let desk = DeskController.shared
        let vm = app.viewModel
        let settings = SettingsWindowController.shared
        let info = Bundle.main.infoDictionary ?? [:]
        let widgetVisible = app.widgetVisible
        var s = DebugStateInput()
        s.deskEnabled = desk.enabled
        s.deskRunning = desk.running
        s.layout = UserDefaults.desk.string(forKey: "layout")
        s.companion = desk.model.companion.debug
        s.widgets = WidgetsDebug.make(SettingsWindowController.shared.widgetsPage)
        s.deskPieces = DeskArrangement(s.layout ?? DeskLayout.standard).shown(
            showMeetings: UserDefaults.desk.object(forKey: "showMeetings") as? Bool ?? true)
        let arrange = desk.model.arrange
        s.deskArrange = DeskArrangeDebug(active: arrange.active, changed: arrange.session?.changed ?? false,
                                         working: arrange.working?.string, clickThrough: desk.clickThrough,
                                         barVisible: desk.arrangeBarVisible, hidden: arrange.working?.hidden ?? [])
        s.notch = UserDefaults.desk.bool(forKey: DeskController.notchKey)
        s.hasNotch = desk.wingsWindow != nil
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        s.notchPill = NotchPillDebug(on: NotchPill.isOn(in: UserDefaults.desk), forced: NotchPill.forced(in: UserDefaults.desk),
                                     shown: desk.pillWindow?.isVisible == true,
                                     frame: desk.pillFrame.map { DebugTree.topLeft($0, primaryHeight: primaryHeight) })
        s.notchLeft = NotchContent.saved(.left, in: .desk)
        s.notchRight = NotchContent.saved(.right, in: .desk)
        s.notchStrip = NotchContent.saved(.strip, in: .desk)
        s.cameraInUse = CameraLightController.shared.cameraInUse
        s.cameraLight = CameraLightController.shared.showing
        let np = NowPlayingController.shared
        // A `defaults write` from the smoke runner posts no change notice: read the places now.
        np.apply()
        s.nowPlaying = NowPlayingDebug(enabled: np.active, placed: np.placed, source: np.source,
                                       fallbackReason: np.fallbackReason, state: np.state)
        s.nowPlayingIdle = .saved(in: .desk)
        // A `defaults write` from the smoke runner posts no change notice: apply the indicators'
        // switches and places now (item 67).
        let av = AVIndicatorController.shared
        av.apply()
        s.avIndicators = AVIndicatorsDebug(camera: av.cameraInUse, mic: av.micInUse, shown: av.spot.name)
        let playing = desk.model.nowPlaying
        let avPlace = AVPlace.saved(in: UserDefaults.desk)
        s.avIndicators.place = avPlace.rawValue
        s.notchShows = NotchShowsDebug(
            left: NotchContent.effective(s.notchLeft, at: .left, nowPlaying: playing, idle: s.nowPlayingIdle,
                                         watchers: desk.model.watchers, indicators: desk.model.avIndicators,
                                         avPlace: avPlace),
            right: NotchContent.effective(s.notchRight, at: .right, nowPlaying: playing, idle: s.nowPlayingIdle,
                                          watchers: desk.model.watchers, indicators: desk.model.avIndicators,
                                          avPlace: avPlace),
            strip: NotchContent.effective(s.notchStrip, at: .strip, nowPlaying: playing, idle: s.nowPlayingIdle,
                                          watchers: desk.model.watchers, indicators: desk.model.avIndicators,
                                          avPlace: avPlace))
        s.widgetVisible = widgetVisible
        s.widgetVisibility = .saved()
        s.menuBar = .saved()
        s.menuBarItemHidden = MenuBarItem.isHidden()
        s.settingsOpen = settings.isOpen
        s.settingsSection = settings.window == nil ? nil : settings.section
        s.settingsAnchor = settings.window == nil ? nil : settings.anchor
        s.settingsAnchorVisible = settings.anchorVisible
        s.settingsPreviewFolded = settings.previewFolded
        let recorder = ShortcutRecorderModel.shared
        s.hotKeys = HotKeysDebug(join: SanduhrHotKeys.isOn(.join, in: UserDefaults.desk),
                                 settings: SanduhrHotKeys.isOn(.settings, in: UserDefaults.desk),
                                 registered: desk.hotKeysRegistered,
                                 joinKeys: SanduhrHotKeys.combo(.join).display,
                                 settingsKeys: SanduhrHotKeys.combo(.settings).display,
                                 joinTaken: desk.takenShortcuts.contains(.join),
                                 settingsTaken: desk.takenShortcuts.contains(.settings),
                                 joinRefusal: recorder.refusals[.join]?.kind,
                                 settingsRefusal: recorder.refusals[.settings]?.kind,
                                 joinClash: recorder.clash(.join),
                                 settingsClash: recorder.clash(.settings),
                                 checkAppMenus: AppMenuReader.isOn(),
                                 appMenusTrusted: AppMenuReader.isTrusted)
        s.settingsPreview = settings.isOpen ? SettingsPreviewKind.of(settings.section) : nil
        s.usagePageOpen = settings.isOpen && settings.section == .usage
        s.usageTab = settings.usageTab
        s.lockLine = LockLineDebug(on: UserDefaults.desk.bool(forKey: LockLineKeys.on),
                                   helper: LockLineDaemon.state.rawValue,
                                   text: LockLineController.line(vm: vm, now: Date()))
        s.justTheDesk = SetupStore.load().map { !$0.claudeUsage } ?? false
        s.drawers = DrawersDebug.of(DrawerService.shared)
        s.setup = SetupDebug.of(stored: SetupStore.load(), drawersOn: DrawerService.shared.settings.enabled,
                                deskEnabled: desk.enabled,
                                migrated: UserDefaults.standard.bool(forKey: SetupStore.migratedKey))
        s.demo = DemoDebug(on: vm.demo, widgetTiers: vm.visibleTiers().count, deskLine: desk.model.claudeLine != nil,
                           notchMeters: desk.model.claudeCompact != nil, accounts: vm.accountLabels.count,
                           usageRows: vm.demo ? settings.usagePage.meterRows.count : 0)
        s.resetDryRun = resetDryRun
        let sourceSetup = SetupStore.load()
        s.sources = SourcesDebug.of(setup: sourceSetup, settings: AgentSourceSettings.load(),
                                    consent: MCPAgentConsent.load())
        s.codex = CodexDebug.of(app.codexUsage)
        s.agentNotifications = app.agentNotificationsDebug()
        s.turnCards = TurnCardDebug.rows(WatcherStore.shared.board.watchers, now: Date())
        s.agentWatch = app.agentWatchDebug()
        s.widgetSources = WidgetSourcesDebug.of(app.widgetSourceLayout())
        let display = app.menuBarDisplay()
        s.menuBarDisplay = MenuBarDisplayDebug(text: display.reading?.text, tooltip: display.tooltip)
        s.footer = vm.footerText()
        let vaultService = VaultService.standard
        s.vaultAgents = VaultAgentDebug.rows(roots: vaultService.reader.agentRoots(),
                                             meta: { vaultService.store.loadMeta($0.rawValue) })
        let meters = settings.usagePage
        s.meterHistory = MeterHistoryDebug(all: meters.metersAll && KeychainStore.accounts.labels.count > 1, window: meters.metersWindow.rawValue,
                                           rows: meters.meterRows.count, series: meters.meterRows.reduce(0) { $0 + $1.series.count })
        let mods = settings.modsPage
        s.modsPage = ModsPageDebug(open: settings.isOpen && settings.section == .mods, loaded: mods.loaded,
                                   counts: mods.counts, checked: mods.checks.count, cli: mods.claude != nil)
        s.modsConfig = ModsConfigDebug(tab: mods.tab.debugName, seats: mods.seats.count,
                                       counts: ConfigCatalog.counts(mods.catalog, failedChecks: mods.failedChecks), shown: mods.shownCards(demo: vm.demo).count,
                                       selected: mods.shownSeat(demo: vm.demo).flatMap { s in mods.seats.firstIndex { $0.path == s.path } }.map { $0 + 1 } ?? 0,
                                       bySeat: mods.seats.map { mods.counts($0.path) },
                                       loads: mods.shownLoads(demo: vm.demo).map(\.load),
                                       compare: mods.comparison(demo: vm.demo)?.counts ?? [])
        s.messageEditor = settings.messageEditor.debugState(open: settings.isOpen && settings.section == .message)
        s.messageEditor.todaySpecial = desk.model.specialMessages.count
        // A `defaults write` from the smoke runner posts no change notice here: apply the saved
        // warning settings before reporting, as Desk's minute refresh and the widget's countdown
        // tick would.
        desk.model.refreshMeterWarnings()
        s.meters = desk.model.meters
        vm.refreshMeterWarnings()
        s.widgetWarnings = Tier.allCases.filter(vm.warningTiers.contains)
        s.hiddenLimits = Tier.allCases.filter(vm.hiddenTiers.contains)
        s.temporaryLimits = Tier.allCases.filter(vm.temporaryTiers.contains)
        s.silencedLimits = LimitMenu.silenced(in: UserDefaults.desk)
        s.meetingsCount = desk.model.meetings.count
        s.deskPieceClicks = DeskPieceClicks.isOn(in: UserDefaults.desk)
        s.deskPlate = DeskPlate.isOn(in: UserDefaults.desk)
        s.deskUnderIcons = DeskLayer.isOn(in: UserDefaults.desk)
        let deskLook = DeskDesignLook.read(UserDefaults.desk)
        s.deskLook = DeskLookDebug(glow: deskLook.glow, glowStrength: deskLook.glowStrength,
                                   look: DeskLookApplier.shared.currentLookID(), lookLine: lookLine,
                                   designsCount: DeskDesignProposalHandoff.shared.designs.list().count)
        s.launcher = LauncherDebug(model: LauncherStore.shared.model, roaming: LauncherSprites.totalRoaming,
                                     guard: MainActor.assumeIsolated { LauncherGuardMonitor.shared.isOn })
        s.oledCare = OledCare.isOn(in: UserDefaults.desk)
        if desk.running, let size = desk.windowSize {
            s.deskFrames = desk.model.elements()
            s.deskFramesProblem = DeskFrameCheck.problem(s.deskFrames, window: size)
        }
        // A `defaults write com.apple.dock` posts nothing here: read the Dock's settings now.
        if desk.running { desk.dock.refreshPrefs() }
        let dockPrefs = desk.running ? desk.dock.prefs : DockFollower.readPrefs()
        let dockInset = desk.running ? desk.model.dockInsets.amount(on: dockPrefs.side) : 0
        s.dock = DockDebug(side: dockPrefs.side, autohide: dockPrefs.autohide, inset: Int(dockInset.rounded()))
        s.alerts = AlertSettings(UserDefaults.standard)
        s.lastFetch = vm.lastUpdated
        switch vm.activeTool {
        case .deepWork: s.activeTool = "deep-work"
        case .snake: s.activeTool = "snake"
        case nil: s.activeTool = nil
        }
        s.pacingPinned = vm.pacingPinned
        s.pulseCount = desk.model.pulseCount
        s.glowCount = NotchGlowController.shared.count
        s.glowShape = NotchGlowController.shared.lastShape
        s.glowSwitches = NotchGlowController.shared.switches
        s.theme = vm.theme.id
        s.menu = app.currentMenu(widgetVisible: widgetVisible)
        s.menuSubmenus = SanduhrMenu.submenus(accounts: app.currentAccountsMenu())
        s.credentialsStore = KeychainStore.kind
        s.accountRef = AccountRef.of(KeychainStore.accounts.active)
        s.accountsCount = KeychainStore.accounts.labels.count
        s.plan = vm.shownPlan?.name
        s.historyDays = MeterHistory.days(KeychainStore.accounts.active, in: KeychainStore.accounts.defaults)
        s.accountData = AccountData.choices(for: KeychainStore.accounts.active, in: KeychainStore.accounts.defaults)
        s.localActivityReading = vm.localActivityReading
        s.localActivityEvents = vm.localBurn.events
        s.vault = vm.vault.state(for: s.accountData)
        let folders = ClaudeCodeFolders.discover(home: NSHomeDirectory(), environment: ProcessInfo.processInfo.environment).map(\.path)
            + vm.realAccountLabels.compactMap { vm.dataChoices(for: $0).folder }
        (s.mcpInstalled, s.statuslineInstalled, s.metersInstalled, s.hooksInstalled)
            = IntegrationInstaller.standard.installedCounts(folders: folders)
        s.pendingMessages = DeskMessageHandoff.shared.pending != nil
        s.pendingTheme = ThemeProposalHandoff.shared.pending != nil
        s.pendingWidget = WidgetProposalHandoff.shared.pending != nil
        s.pendingDeskDesign = DeskDesignProposalHandoff.shared.pending != nil
        s.follow = vm.followEnabled
        s.followPaused = vm.followPaused
        (s.seatSnapshots, s.seats) = SeatSnapshots.counts(in: .standard)
        s.version = info["CFBundleShortVersionString"] as? String ?? ""
        s.whatsNew = WhatsNewDebug(lastSeen: WhatsNew.lastSeen(), pending: WhatsNew.pending(current: s.version),
                                   open: WhatsNewWindowController.shared.isOpen, hidden: WhatsNew.hidden())
        let tour = WelcomeTourWindowController.shared
        s.tour = TourDebug(open: tour.isOpen, step: tour.isOpen ? tour.navigation.index + 1 : 0,
                           stepsShown: WelcomeTour.steps(features: WelcomeTourWindowController.features(),
                                                     usageOff: !SetupStore.claudeUsageOn()).count,
                           done: WelcomeTour.done(), pending: WelcomeTour.state() == .pending)
        s.build = info["CFBundleVersion"] as? String ?? ""
        let shown = desk.model.watchers
        s.watchers = WatchersDebug(count: shown.count, states: shown.map(\.state),
                                   placements: WatcherPlacement.places(in: .desk),
                                   agents: UserDefaults.standard.bool(forKey: WatcherStore.agentsKey),
                                   background: UserDefaults.standard.bool(forKey: WatcherStore.backgroundKey),
                                   intro: desk.model.watcherIntroUntil != nil)
        return s
    }
}

/// The `drawers` debug action runs only in a debug build whose `SANDUHR_DRAWERS_DESKTOP` names a
/// stand-in Desktop. The hooks also answer in a release build, which ignores the override
/// (DrawerDesktop), so there the action is always refused: it would act on the real Desktop.
enum DebugDrawersGuard {
    static func allowed(environment: [String: String] = ProcessInfo.processInfo.environment,
                        debugBuild: Bool = isDebugBuild) -> Bool {
        guard debugBuild, let p = environment[DrawerDesktop.overrideVariable] else { return false }
        return DrawerPaths.normalize(p) != nil
    }

    #if DEBUG
    static let isDebugBuild = true
    #else
    static let isDebugBuild = false
    #endif
}
