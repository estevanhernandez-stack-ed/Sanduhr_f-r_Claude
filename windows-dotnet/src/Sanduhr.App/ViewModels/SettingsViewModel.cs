using System.Reflection;
using System.Windows.Input;
using CommunityToolkit.Mvvm.Input;
using Sanduhr.App.Services;
using Sanduhr.App.Updates;
using Sanduhr.Core;

namespace Sanduhr.App.ViewModels;

/// <summary>
/// Backs the Settings window's pages. It owns one view model per page (accounts, alerts, history, Usage and
/// Claude Code, publish, themes, the Desk pages, Now Playing, Weather and Mods &amp; Widgets), the search box's
/// <see cref="Search"/>, the shortcut recorder, and the commands the About page and the sidebar's foot call: What's
/// New, the tour, open a folder or link, Reset and Quit.
/// </summary>
public sealed class SettingsViewModel : System.ComponentModel.INotifyPropertyChanged
{
    public AccountsViewModel Accounts { get; }

    /// <summary>Backs the Themes tab (item 8): paste/save/apply, copy agent prompt,
    /// open folder, installed-themes management.</summary>
    public ThemesViewModel Themes { get; }

    /// <summary>Backs Usage, Meters (the 30-day meter history; the History page until Settings v2, slice 5).
    /// The same object as ClaudeCode.Meters.</summary>
    public HistoryTabViewModel History { get; }

    /// <summary>Backs Usage: Meters, Overview, Trends and Sessions.</summary>
    public ClaudeCodeTabViewModel ClaudeCode { get; }

    /// <summary>Backs the Claude Code page: folders, accounts linked to them and Sanduhr's pieces (where the glow shows is on Notifications).</summary>
    public ClaudeCodeViewModel ClaudeCodePage { get; }

    /// <summary>Settings, Desk (spec 5.1).</summary>
    public DeskSettingsViewModel Desk { get; }

    /// <summary>Settings, Sources (agent layer): on, primary, color and alerts for each source.</summary>
    public SourcesViewModel Sources { get; }

    /// <summary>Settings, Notifications (5.0 spec 4): which agents notify, where it shows and when.</summary>
    public NotificationsViewModel Notifications { get; }

    /// <summary>Settings, Drawers (5.0 drawers spec): on and off, the folder, Sort my desktop now, the rules, the drawers and the recent moves.</summary>
    public DrawersSettingsViewModel Drawers { get; }

    /// <summary>Settings, Message (spec 6.2): the editor, rotation, special days, the look, Claude's suggestions.</summary>
    public DeskMessagePageViewModel MessagePage { get; }

    /// <summary>Called after the Message page saves the file or its settings (the Desk redraws).</summary>
    public Action? MessageChanged { get; set; }

    /// <summary>Set by App: an activity-only source was switched on (5.0 spec 4: the turn watcher looks at its folder at once).</summary>
    public Action? ActivitySourceChanged { get; set; }

    /// <summary>Settings, Now playing (spec 6.3).</summary>
    public NowPlayingPageViewModel NowPlayingPage { get; }

    /// <summary>Settings, Weather (spec 6.5).</summary>
    public WeatherPageViewModel WeatherPage { get; }

    /// <summary>Settings, Desk Look, Match the widget theme (theme match).</summary>
    public ThemeMatchViewModel ThemeMatch { get; }

    /// <summary>Settings, Mods &amp; Widgets (slice 4): the one list. Nothing is fetched until the catalog is opened.</summary>
    private ModsPageViewModel _modsPage = null!;
    private readonly WidgetViewModel _widget;

    /// <summary>Settings, Mods &amp; Widgets (slice 4): the one list. Tests and the harness put in their own (a fake catalog); the setter wires
    /// it to this window's pickers.</summary>
    public ModsPageViewModel ModsPage
    {
        get => _modsPage;
        internal set
        {
            _modsPage = value;
            value.SettingsChanged = PacksChanged;
            // A companion installed from a file: its line's button goes through the Desk tab, which owns the open copy of the Desk.
            value.TurnOnDesk = () => Desk.Enabled = true;
            value.ShowCompanionPiece = () => Desk.PlaceIfHidden(CompanionSettings.Widget);
            value.MetersChanged = installed => ClaudeCodePage.AfterMetersChange(installed);
            value.ShowRealName = names =>
            {
                foreach (var name in names)
                    _widget.Streamer.SetShown(CodenameCategory.AddOn, name, true);
            };
        }
    }

    /// <summary>This PC's font families for the pickers (the bundled ones, the system's, the font packs that are on). A seam for tests.</summary>
    internal Func<IReadOnlyList<string>> PickerFonts { get; set; } =
        () => Sanduhr.App.Desk.DeskFonts.ForThisPc(new Paths()).PickerFamilies();

    /// <summary>
    /// A widget pack was switched, installed or removed (Settings v2 slice 4: every consumer honors the switch): the four font pickers, the Ink
    /// presets and the companion's sprites read again. The widget's theme list is App's (it reloads the themes in the same handler).
    /// </summary>
    public void PacksChanged()
    {
        var fonts = PickerFonts();
        Desk.ReloadFonts(fonts);
        MessagePage.ReloadFonts(fonts);
        ThemeMatch.Editor.ReloadFonts(fonts);
        Themes.Studio.ReloadFonts(fonts);
        Themes.RefreshThemePacks();
        Desk.Reload();   // the Ink presets and the companion's sprites
    }

    /// <summary>Backs the General tab's auto-start control (item 10).</summary>
    public GeneralViewModel General { get; }

    /// <summary>Backs the Alerts tab (WS-B): thresholds, projection/reset
    /// toggles, sound + snake sting, and the test-alert button.</summary>
    public AlertsViewModel Alerts { get; }

    /// <summary>Backs the Publish usage tab: opt-in daily publish to an endpoint
    /// the user chooses (preset, URL, auth, token, per-home share map,
    /// publish-now, status).</summary>
    public PublishViewModel Publish { get; }

    /// <summary>Settings, Widget (Settings v2, slice 5): the widget's own options and Just the Desk's way back.</summary>
    public WidgetPageViewModel WidgetPage { get; }

    /// <summary>Settings, Privacy (Settings v2, slice 6): what leaves this PC and what Claude can change.</summary>
    public PrivacyViewModel Privacy { get; }

    /// <summary>Assembly version for About (e.g. "3.0.0").</summary>
    public string Version { get; }

    /// <summary>About's "What's New…" button.</summary>
    public ICommand ShowWhatsNewCommand { get; }

    /// <summary>About's "Take the tour…" button.</summary>
    public ICommand ShowTourCommand { get; }

    /// <summary>About, Version's "Don't show What's New after updates" (slice 5).</summary>
    public AboutVersionViewModel AboutVersion { get; }

    /// <summary>About, Updates (slice 6): Check for updates once a day, and Check now.</summary>
    public AboutUpdatesViewModel AboutUpdates { get; }

    /// <summary>The sidebar search.</summary>
    public SettingsSearchViewModel Search { get; } = new();

    /// <summary>About: the names the buttons and sections carry.</summary>
    public string WhatsNewTitle => SettingsNames.WhatsNew;
    public string TakeTheTourTitle => SettingsNames.TakeTheTour;
    public string WhereSettingsLiveTitle => SettingsNames.WhereSettingsLive;
    public string ThirdPartyNoticesTitle => SettingsNames.ThirdPartyNotices;
    public string ResetSanduhrTitle => SettingsNames.ResetSanduhr;

    /// <summary>The empty folder lists' link to the Claude Code page, in the names table's "&lt;Page&gt; settings…" form.</summary>
    public string ClaudeCodeSettingsLink => SettingsNames.LinkTitle(SettingsPage.ClaudeCode);
    public string AboutVersionLine => $"{TrayReadout.AppName} {Version}";

    /// <summary>About, Third-party notices: the packages the app ships with.</summary>
    public IReadOnlyList<ThirdPartyPackage> Packages => ThirdPartyNotices.Packages;
    public IReadOnlyList<ThirdPartyFont> Fonts => ThirdPartyNotices.Fonts;
    public IReadOnlyList<ThirdPartyPackage> DataServices => ThirdPartyNotices.DataServices;

    /// <summary>About, Where settings live: the folder holding settings, history, themes and logs. On a Store
    /// install, the package's LocalCache copy when it exists (see <see cref="DataFolders"/>).</summary>
    public string SettingsFolder { get; }

    /// <summary>About's folders as shown (slice 7, CP 23; spec, About): the user folder as %USERPROFILE% while streamer mode is on. The
    /// Show in Explorer commands keep the real paths.</summary>
    public string SettingsFolderShown => StreamerMode.Mask.Paths(SettingsFolder);
    public string LocalFolderShown => StreamerMode.Mask.Paths(LocalFolder);
    public string ClaudeCodeFilesFolderShown => StreamerMode.Mask.Paths(ClaudeCodeFilesFolder);

    /// <summary>About, Where settings live: the usage vault (PRIVACY.md: <c>%LOCALAPPDATA%\Sanduhr\vault\</c>,
    /// or the package's LocalCache copy on a Store install).</summary>
    public string LocalFolder { get; }

    /// <summary>About, Where settings live: <c>%USERPROFILE%\.sanduhr</c>, the files Claude Code, the MCP server,
    /// the statusline and the hooks read.</summary>
    public string ClaudeCodeFilesFolder { get; }

    /// <summary>Opens a folder from About in File Explorer.</summary>
    public ICommand ShowInExplorerCommand { get; }

    /// <summary>Opens a third-party package's page in the browser.</summary>
    public ICommand OpenLinkCommand { get; }

    /// <summary>About's "Reset Sanduhr…" button: asks the orchestrator to open the reset dialog.</summary>
    public ICommand ResetSanduhrCommand { get; }

    /// <summary>Connected by the orchestrator: opens the reset dialog. Null does nothing.</summary>
    public Func<Task>? ResetRequested { get; set; }

    /// <summary>The sidebar foot's "Quit Sanduhr": asks first (WF33), then runs the tray's quit path.</summary>
    public ICommand QuitCommand { get; }

    /// <summary>Connected by the orchestrator: the same quit the tray's Quit runs. Null does nothing.</summary>
    public Action? QuitRequested { get; set; }

    /// <summary>Set up Sanduhr at the top of General (setup spec, section 4); App opens the window.</summary>
    public Action? SetupRequested { get; set; }

    public string SetupTitle => SetupCopy.Title;

    public ICommand OpenSetupCommand { get; }

    /// <summary>What the sidebar's Quit asks first (spec, General). The tray's Quit stays immediate: using the tray is an explicit act.</summary>
    public const string QuitQuestion = SettingsNames.QuitQuestion;

    /// <summary>Tests answer the Quit question here instead of showing it.</summary>
    internal Func<bool>? ConfirmQuitHook { get; set; }

    private System.Windows.Window? _owner;

    /// <summary>The Quit question parents to the Settings window.</summary>
    public void AttachOwner(System.Windows.Window owner) => _owner = owner;

    private bool ConfirmQuit() => ConfirmQuitHook is { } hook
        ? hook()
        : Sanduhr.App.Views.ThemedDialog.Show(_owner, SettingsNames.QuitSanduhr, QuitQuestion,
              System.Windows.MessageBoxButton.YesNo, Sanduhr.App.Views.ThemedDialogKind.Warning,
              primaryLabel: SettingsNames.QuitConfirm, secondaryLabel: SettingsNames.QuitCancel) == System.Windows.MessageBoxResult.Yes;

    /// <summary>Backs the General tab's Shortcuts section (global shortcut + recorder).</summary>
    public ShortcutsViewModel Shortcuts { get; }

    public SettingsViewModel(WidgetViewModel widget, Func<Task> addAccountAsync, Func<string, Task> updateSignInAsync,
        GlobalHotKeyService? hotKeys = null, Action? showWhatsNew = null, Action? showTour = null,
        Func<Task<UpdateProbeResult>>? checkForUpdatesNow = null, bool? isStoreBuild = null, Func<string?>? armBuildUrl = null)
    {
        _widget = widget;
        ShowWhatsNewCommand = new RelayCommand(() => showWhatsNew?.Invoke());
        ShowTourCommand = new RelayCommand(() => showTour?.Invoke());
        OpenSetupCommand = new RelayCommand(() => SetupRequested?.Invoke());
        AboutVersion = new AboutVersionViewModel(new SettingsStore(new Paths()));
        // About, Updates (slice 6): App's checker reads "update_check" from this same file; the Store build (StoreUpdateService's rule) shows its line instead.
        // The Arm build line (5.0 spec 7) shows only for an x64 build on an Arm PC; tests say which the machine is.
        AboutUpdates = new AboutUpdatesViewModel(new SettingsStore(new Paths()), isStoreBuild ?? Sanduhr.Core.Startup.IsPackaged(), checkForUpdatesNow,
            (armBuildUrl ?? ArmBuildNoticeService.UrlIfApplies)(), OpenLink);
        Accounts = new AccountsViewModel(widget, addAccountAsync, updateSignInAsync);
        Themes = new ThemesViewModel(widget);
        History = new HistoryTabViewModel(widget);
        Accounts.HistoryCleared = History.Refresh;
        ClaudeCode = new ClaudeCodeTabViewModel(widget, History, new LocalCcViewModel(
            widget, widget.LoadLocalCcShowBreakdowns(), widget.SaveLocalCcShowBreakdowns),
            new CcTrendsViewModel(widget),
            new CcLedgerViewModel(widget, widget.LoadLedgerGroupByProject(), widget.SaveLedgerGroupByProject));
        ClaudeCode.ShowRealName = (category, real) => widget.Streamer.SetShown(category, real, true);   // slice 7, decision 16
        ClaudeCodePage = new ClaudeCodeViewModel(widget);
        Desk = new DeskSettingsViewModel(new SettingsStore(new Paths()), Sanduhr.App.Desk.DeskFonts.ForThisPc(new Paths()).PickerFamilies(),
            inkPresets: () => PackInkPresets.Merged(new WidgetStore(new Paths().WidgetsDir, Sanduhr.App.Services.WidgetCatalogService.EncodePng)));
        Drawers = new DrawersSettingsViewModel(Sanduhr.App.Desk.DrawerService.Current, Sanduhr.App.Desk.DrawerReviewService.Current, new SettingsStore(new Paths()));
        Sources = new SourcesViewModel(new SettingsStore(new Paths()), () => widget.UsageOn, on => widget.SetUsageOn(on),
            () => CodexHomes.Discover(Environment.GetEnvironmentVariable("CODEX_HOME"),
                Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)),   // streamer: notname - only whether a Codex home exists, never drawn
            () => System.IO.Directory.Exists(AntigravityBurnSource.DefaultCliHome(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile))),   // streamer: notname - only whether the folder exists, never drawn
            agent => { widget.Vault?.SetAgentVaultOn(agent); ActivitySourceChanged?.Invoke(); });
        // The session archive lists each agent whose source is on: a switch here is read there at once (5.0 spec 6).
        Sources.SourceSwitched = () => ClaudeCode.Overview.ReloadRoots();
        // Each row's state is read on each visit: Sources switches Codex and Antigravity, and Claude Code's hook is read from the
        // folders' own files (not the Claude Code page's cards), so it is right before that page is ever shown.
        Notifications = new NotificationsViewModel(new SettingsStore(new Paths()), agent => agent switch
        {
            AgentSources.Codex => (new SettingsStore(new Paths()).LoadSetup()?.CodexUsage ?? false) ? AgentRowState.Ready : AgentRowState.SourceOff,
            AgentSources.Antigravity => new SettingsStore(new Paths()).LoadActivity().GetValueOrDefault(AgentSources.Antigravity)
                ? AgentRowState.Ready : AgentRowState.SourceOff,
            _ => ClaudeCodePage.HookState(),
        });
        var msgPaths = new Paths();
        MessagePage = new DeskMessagePageViewModel(new SettingsStore(msgPaths), System.IO.Path.Combine(msgPaths.AppDataDir, "messages.txt"),
            () => !ResetGuard.Done, () => MessageChanged?.Invoke(), Sanduhr.App.Desk.DeskFonts.ForThisPc(new Paths()).PickerFamilies(),
            Sanduhr.App.Desk.DeskMessageHandoffService.Current?.Handoff);
        NowPlayingPage = new NowPlayingPageViewModel(new SettingsStore(new Paths()), Sanduhr.App.Desk.NowPlayingHub.Current, Sanduhr.App.Desk.NowPlayingLookService.Current);
        WeatherPage = new WeatherPageViewModel(new SettingsStore(new Paths()));
        ThemeMatch = new ThemeMatchViewModel(new ThemeMatchService(new SettingsStore(new Paths()), widget)
            { FontAvailable = family => Sanduhr.App.Desk.DeskFonts.ForThisPc(new Paths()).Has(family) },
            () => widget.Palette.Definition, Sanduhr.App.Desk.DeskFonts.ForThisPc(new Paths()).PickerFamilies());
        // Follow on and off and Match now change the Desk's switch or its own look: the pages that show them read them again, and the
        // running Desk follows (App sets Desk.Changed).
        ThemeMatch.Changed = () =>
        {
            Desk.RefreshFromStore();
            MessagePage.RefreshSettings();
            NowPlayingPage.ReloadSettings();
            Desk.Changed?.Invoke();
        };
        // Each feature page says where its Desk piece sits and can place it (Settings v2, Principle 1): one line per piece,
        // reading and writing the same desk_layout as Desk, Pieces.
        MessagePage.Piece = Desk.PieceStatus("message");
        // Neon glow covers the message's own glow (5.0 spec 5): the message's box on Desk Look follows the switch.
        Desk.InkGlowChanged += () => MessagePage.SetNeonGlow(Desk.InkGlow);
        MessagePage.SetNeonGlow(Desk.InkGlow);
        NowPlayingPage.Piece = Desk.PieceStatus("nowPlaying");
        WeatherPage.Piece = Desk.PieceStatus("weather");
        // The glow's spot is placed by the Notifications page through its own store: the Desk page reads it again (App replaces this
        // with one that also reloads the running Desk).
        Notifications.Glow.DeskReload = Desk.Reload;
        // The two pages share one folder list and one set of installed pieces: a card's change reloads Mods & Widgets, and a meters change
        // there reloads the cards and the snapshot switch (wired in the ModsPage setter, so a page a test puts in is wired too).
        ClaudeCodePage.FoldersChanged += () => ModsPage.ReloadLocal();
        ClaudeCodePage.PiecesChanged += () => ModsPage.ReloadLocal();
        // The companion row's "Get one in Mods & Widgets…" shows sprites; Themes' link shows widget packs (spec, Menus).
        Desk.Companion.GetOne = () => ModsPage.ShowSprites();
        Desk.Companion.TurnOneOn = () => ModsPage.ShowWidgetPacks();
        Themes.ShowPacks = () => ModsPage.ShowWidgetPacks();
        General = new GeneralViewModel(widget: widget);
        ModsPage = new ModsPageViewModel(host: ClaudeCodeHost.For(widget));
        Shortcuts = new ShortcutsViewModel(new SettingsStore(new Paths()), hotKeys);
        Alerts = new AlertsViewModel(widget, () =>
        {
            widget.AlertService?.DeliverTest();
            return Task.CompletedTask;
        });
        Publish = new PublishViewModel(widget.Publish);
        WidgetPage = new WidgetPageViewModel(widget);
        // Each consent is read where its own page writes it (slice 6, decision 10): the Desk pages' store, the widget's mcp_roots, publish.enabled.
        var privacyStore = new SettingsStore(new Paths());
        Privacy = new PrivacyViewModel(privacyStore, ClaudeCodeHost.For(widget), widget.LoadMcpRoots,
            publishOn: () => privacyStore.LoadPublishSettings().Enabled);
        // Streamer mode (slice 7): the widget's service; the window attaches it and detaches it on Closed (decision 15, preflight P15).
        Privacy.Streamer = new StreamerSettingsViewModel(widget.Streamer) { NamesChanged = ReloadNames };
        var v = Assembly.GetExecutingAssembly().GetName().Version;
        Version = v is null ? "3.0.0" : $"{v.Major}.{v.Minor}.{v.Build}";

        // The real folders this build uses (a dev build's SANDUHR_DEV_PROFILE included).
        var paths = new Paths();
        var folders = DataFolders.Resolve(paths);
        SettingsFolder = folders.Settings;
        LocalFolder = folders.Vault;
        ClaudeCodeFilesFolder = paths.ExternalDir;
        ShowInExplorerCommand = new RelayCommand<string>(OpenFolder,
            folder => !string.IsNullOrEmpty(folder) && System.IO.Directory.Exists(folder));
        OpenLinkCommand = new RelayCommand<string>(OpenLink);
        QuitCommand = new RelayCommand(() =>
        {
            if (ConfirmQuit())
                QuitRequested?.Invoke();
        });
        ResetSanduhrCommand = new RelayCommand(async () =>
        {
            try { if (ResetRequested is { } reset) await reset(); }
            catch (Exception) { /* the dialog reports its own failures */ }
        });
    }

    /// <summary>Reset's folder list while the dialog is open (slice 8, decision 13): ReloadNames renames its rows with every page's names.
    /// App.ShowReset sets it and clears it when the dialog closes.</summary>
    internal ResetFolderListViewModel? ResetFolders { get; set; }

    /// <summary>
    /// Streamer mode moved, the codenames were shuffled, or a name was shown or hidden (slice 7 decision 15): every page that masks a name
    /// builds its text again, so nothing on an open page keeps a real name or an old codename. Tasks 9 to 12 add their pages here.
    /// </summary>
    public void ReloadNames()
    {
        Accounts.Reload();
        ClaudeCodePage.Reload();
        Privacy.Reload();
        ModsPage.ReloadLocal();
        // A status line is a sentence built when it was written, with the names as they were then: it is not rebuilt, so it goes (final review C1).
        ModsPage.Status = "";
        ModsPage.MetersStatus = "";
        ClaudeCodePage.StatusText = "";
        Desk.Companion.Reload();
        Desk.Launcher.Reload();   // preflight P3: a link's URL and a raw target
        Drawers.ReloadNames();   // the drawer names and the Drawers folder's path; its status line goes like the others
        History.RefreshNames();
        ClaudeCode.Overview.RefreshNames();
        ClaudeCode.Trends.RefreshNames();
        ClaudeCode.Ledger.RefreshNames();
        Publish.RefreshNames();
        WeatherPage.RefreshNames();
        ResetFolders?.RefreshNames();   // slice 8: Reset's rows, while the dialog is open
        OnPropertyChanged(nameof(SettingsFolderShown));
        OnPropertyChanged(nameof(LocalFolderShown));
        OnPropertyChanged(nameof(ClaudeCodeFilesFolderShown));
        NamesReloaded++;
    }

    /// <summary>Only About's three folder lines change after the window opens (streamer mode, slice 7).</summary>
    public event System.ComponentModel.PropertyChangedEventHandler? PropertyChanged;

    private void OnPropertyChanged(string name) => PropertyChanged?.Invoke(this, new System.ComponentModel.PropertyChangedEventArgs(name));

    /// <summary>Tests count the reloads.</summary>
    internal int NamesReloaded { get; private set; }

    private static void OpenFolder(string? folder)
    {
        // Opens what exists; never creates a folder (a fresh install may not have a vault yet).
        if (string.IsNullOrEmpty(folder) || !System.IO.Directory.Exists(folder))
            return;
        try
        {
            // network: local
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("explorer.exe", $"\"{folder}\"")
            {
                UseShellExecute = true,
            });
        }
        catch
        {
            // Opening Explorer is a convenience; the path is on screen either way.
        }
    }

    private static void OpenLink(string? url)
    {
        // Only fixed https links reach here: ThirdPartyNotices' project pages and the privacy policy (Settings, Privacy).
        if (url is null || !url.StartsWith("https://", StringComparison.Ordinal))
            return;
        try
        {
            // network: your-browser
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(url) { UseShellExecute = true });
        }
        catch
        {
        }
    }
}
