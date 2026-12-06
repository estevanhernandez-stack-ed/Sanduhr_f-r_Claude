using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Sanduhr.App.Desk;
using Sanduhr.App.Services;
using Sanduhr.App.ViewModels;
using Sanduhr.Core;

// The 5.0 frames of store-shots (12 to 17): the ready-made looks on the Desk, the looks gallery, Notifications, Sources and an
// agent's finished card. Nothing here reads this PC: the wallpaper is a drawn stand-in (the looks service is handed its summary
// and the cards their picture), the looks run over a scratch settings folder, and the Sources and Notifications pages get view
// models built over that folder with the agents' folders answered by hand. The real Codex and Antigravity folders are never
// opened, and no agent log is read for these frames.
public static partial class Program
{
    /// <summary>The wallpaper stand-in: a dusk gradient with a warm bloom low on the left and a cool one high on the right. Dark
    /// enough that automatic ink reads light, as it would on most desktops people photograph.</summary>
    static Grid StoreWallpaper(double w, double h)
    {
        var g = new Grid
        {
            Width = w, Height = h, ClipToBounds = true,
            Background = new LinearGradientBrush(Color.FromRgb(0x14, 0x16, 0x34), Color.FromRgb(0x3a, 0x22, 0x4a), 90),
        };
        g.Children.Add(new Border
        {
            Background = new RadialGradientBrush(Color.FromArgb(0x90, 0xe2, 0x7a, 0x4a), Colors.Transparent)
            { Center = new Point(0.2, 0.95), GradientOrigin = new Point(0.2, 0.95), RadiusX = 0.7, RadiusY = 0.6 },
        });
        g.Children.Add(new Border
        {
            Background = new RadialGradientBrush(Color.FromArgb(0x70, 0x4a, 0x7a, 0xe0), Colors.Transparent)
            { Center = new Point(0.85, 0.15), GradientOrigin = new Point(0.85, 0.15), RadiusX = 0.6, RadiusY = 0.7 },
        });
        g.Measure(new Size(w, h));
        g.Arrange(new Rect(0, 0, w, h));
        g.UpdateLayout();
        return g;
    }

    const int WallW = 256, WallH = 144;
    static BitmapSource? _storeWallpaperBitmap;
    static WallpaperOverview? _storeWallpaperOverview;

    /// <summary>The stand-in as a small picture, the size the look cards get from the real wallpaper.</summary>
    static BitmapSource StoreWallpaperBitmap()
    {
        if (_storeWallpaperBitmap is { } cached) return cached;
        var rtb = new RenderTargetBitmap(WallW, WallH, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(StoreWallpaper(WallW, WallH));
        rtb.Freeze();
        return _storeWallpaperBitmap = rtb;
    }

    /// <summary>What the wallpaper summary would say about the stand-in, made with the same Core math the app uses.</summary>
    static WallpaperOverview StoreWallpaperOverview()
    {
        if (_storeWallpaperOverview is { } cached) return cached;
        var px = new byte[WallW * WallH * 4];
        StoreWallpaperBitmap().CopyPixels(px, WallW * 4, 0);
        var summary = WallpaperSummary.From(px, WallW, WallH, WallW * 4, WallpaperSummary.DefaultAnchors(WallW, WallH))
            ?? throw new InvalidOperationException("store-shots: the wallpaper stand-in could not be summarized.");
        return _storeWallpaperOverview = WallpaperOverview.Combine([new WallpaperMonitorSummary(0, true, 1920, 1080, summary)]);
    }

    /// <summary>The looks service over a scratch settings folder and the wallpaper stand-in. Applying a look here is the app's own
    /// ApplyLook, so what lands in the scratch store is what a user's click writes.</summary>
    sealed class StoreLookRig : IDisposable
    {
        private readonly string _root;

        public SettingsStore Store { get; }
        public DeskDesignService Service { get; }

        public StoreLookRig()
        {
            _root = Path.Combine(Path.GetTempPath(), "sanduhr-harness-store-looks-" + Guid.NewGuid().ToString("N")[..8]);
            var paths = new Paths(appDataBase: Path.Combine(_root, "appdata"), homeDir: Path.Combine(_root, "home"),
                localAppDataBase: Path.Combine(_root, "local"));
            Store = new SettingsStore(paths);
            // A place and a button, so a look's cards do not end on "needs a place" lines; the pieces' pictures are drawn by hand below.
            Store.SaveDeskWeather(Store.LoadDeskWeather() with { Place = WeatherPlace.Create("Lakeside", "Texas", "United States", 32.7555, -97.3308) });
            Store.SaveLauncher(new LauncherModel(LauncherOrientation.Row,
                [LauncherButton.Create(LauncherKind.App, "Acme.Notes_0123456789abc!App", null, "Notes", null)!]));
            Service = new DeskDesignService(paths, Store, ui: Dispatcher.CurrentDispatcher)
            {
                LookWallpaper = StoreWallpaperOverview,
                Monitors = () => [],
                HasWatcher = () => true,
            };
        }

        public void Apply(string id)
        {
            var result = Service.ApplyLook(id);
            if (!result.Ok) throw new InvalidOperationException($"store-shots: the {id} look did not apply: {result.Message}");
        }

        public void Dispose()
        {
            Service.Dispose();
            try { Directory.Delete(_root, true); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
    }

    /// <summary>The Launcher piece's buttons, drawn from invented apps.</summary>
    static DeskLauncherFrame StoreLauncher()
    {
        (string Id, string Name, string Label, string Letter, Color Color)[] apps =
        [
            ("Acme.Dashboard_0123456789abc!App", "Acme Dashboard", "Dashboard", "D", Color.FromRgb(0x2e, 0x6f, 0xd1)),
            ("Acme.Music_0123456789abc!App", "Acme Music", "Music", "M", Color.FromRgb(0xd1, 0x4a, 0x7a)),
            ("Acme.Notes_0123456789abc!App", "Acme Notes", "Notes", "N", Color.FromRgb(0x3a, 0xa3, 0x6a)),
        ];
        var model = new LauncherModel(LauncherOrientation.Row,
            [.. apps.Select(a => LauncherButton.Create(LauncherKind.App, a.Id, null, a.Label, null)!)]);
        var icons = apps.ToDictionary(a => a.Id, a => (ImageSource)Draw(a.Letter, a.Color, 256), StringComparer.Ordinal);
        var names = apps.ToDictionary(a => a.Id, a => a.Name, StringComparer.Ordinal);
        return new DeskLauncherFrame(model, new HashSet<string>(), icons, names, new Dictionary<string, ImageSource>(StringComparer.Ordinal));
    }

    /// <summary>Two cards from agents on invented work.</summary>
    static IReadOnlyList<Watcher> StoreWatchers(DateTimeOffset now) =>
    [
        new Watcher { Id = "a:1", Source = WatcherSource.Agent, Title = "pixel-garden CI", Total = 12, Done = 7, State = WatcherState.Running, Started = now.AddMinutes(-6), Touched = now },
        new Watcher { Id = "a:2", Source = WatcherSource.Agent, Title = "Review the trail-notes release", State = WatcherState.Waiting, Started = now.AddMinutes(-2), Touched = now },
    ];

    /// <summary>Codex finished a 12 minute turn in pixel-garden: the card the app's own notifier puts on the Desk, built through the
    /// board's own ApplyTurn with the notifier's own words.</summary>
    static IReadOnlyList<Watcher> StoreAgentCard(DateTimeOffset now)
    {
        var board = new WatcherBoard();
        var turn = new AgentTurnEvent(AgentSources.Codex, AgentTurnKind.Finished, "store-turn-1", "pixel-garden", now, TimeSpan.FromMinutes(12));
        board.ApplyTurn(turn, NotificationText.CardTitle(AgentSources.Codex, "pixel-garden"), AgentSources.ShortName(AgentSources.Codex), now);
        return board.Ordered();
    }

    /// <summary>The track a Look plays when its strip shows the whole title (Marquee, Quiet corner): an invented song.
    /// Layouts that cut the title off keep the default one.</summary>
    static readonly (string Title, string Artist) MarqueeSong = ("Slow Hours", "Kettle & Brass");

    /// <summary>The Desk wearing the look the rig applied last, over the wallpaper stand-in, the widget on top. Drawn the way the
    /// Desk controller draws a Desk that does not follow the theme: the saved settings, the saved ink read over the wallpaper's
    /// brightness, the frame as it is.</summary>
    static async Task RenderStoreLookDesk(StoreLookRig rig, BitmapSource? widget, string name, double widgetLeft, double widgetTop,
        Func<DateTimeOffset, IReadOnlyList<Watcher>>? watchers = null, DeskLauncherFrame? launcher = null,
        DateTimeOffset? at = null, string folder = "store-shots", int width = FrameW, (string Title, string Artist)? song = null)
    {
        // The trailer passes one moment for every picture; store-shots reads the clock, as before.
        var now = at ?? DateTimeOffset.Now;
        now = new DateTimeOffset(now.Year, now.Month, now.Day, now.Hour, now.Minute, 0, now.Offset);
        string Iso(TimeSpan span) => now.Add(span).ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.fffK", System.Globalization.CultureInfo.InvariantCulture);
        var usage = new DeskUsage(
            [new DeskTier(TierModel.FiveHour, 42, Iso(TimeSpan.FromHours(2))),
             new DeskTier(TierModel.SevenDay, 63, Iso(TimeSpan.FromDays(4)))],
            now.AddMinutes(-1), false, false, null);
        var message = new DeskMessageFrame(new MessageToday(usual: "keep building."), DeskMessageSettings.Default);
        var track = new NowPlayingInfo
        {
            Title = song?.Title ?? "I Constantly Thank God for Esteban", Artist = song?.Artist ?? "Panic! At The Disco",
            Duration = 210, Elapsed = 180, ElapsedAt = now, Playing = true,
        };
        var audio = new AudioLevelSource();
        float[] levels = [0.1f, 0.35f, 0.6f, 0.45f, 0.85f, 0.55f, 0.95f, 0.7f, 0.4f, 0.8f, 0.6f, 0.3f, 0.7f, 0.5f, 0.75f, 0.35f];
        foreach (var l in levels) audio.Bars.Push(l * l, now);
        var telemetry = new TelemetrySource();
        telemetry.Preview(new TelemetrySample(23, 61, 48, now));
        var place = WeatherPlace.Create("Lakeside", "Texas", "United States", 32.7555, -97.3308);
        var reading = new WeatherReading(68, 0, 79, 56, 1, 81, 60, now.AddMinutes(-5));

        var screen = new DeskScreen("DISPLAY1", new PxRect(0, 0, 1920, 1080), new PxRect(0, 0, 1920, 1032), 1.0, true,
            TaskbarClearance.Insets(new PxRect(0, 0, 1920, 1080), new PxRect(0, 0, 1920, 1032), [], 1.0));
        var settings = (rig.Store.LoadDesk() with { Enabled = true }).Normalized();
        var ink = DeskInk.Resolve(rig.Store.LoadDeskInk(), null, StoreWallpaperOverview().Brightness);
        var view = new DeskView(screen, settings, new DeskFonts());
        var frame = DeskLookResolver.Frame(new DeskFrame
        {
            Usage = usage, Now = now, Message = message, Track = track, Bars = true, Audio = audio,
            Telemetry = telemetry, WeatherOn = true, Place = place, Weather = reading,
            Watchers = watchers?.Invoke(now) ?? [], Launcher = launcher,
        }, null, ThemeCatalog.BuiltIns["obsidian"]);
        view.Update(frame, new DeskInkMap(ink));

        var root = new Grid { Width = 1920, Height = 1080 };
        root.Children.Add(StoreWallpaper(1920, 1080));
        root.Children.Add(new System.Windows.Shapes.Rectangle
        {
            Height = 48, VerticalAlignment = VerticalAlignment.Bottom, Fill = new SolidColorBrush(Color.FromArgb(0xB0, 0x0a, 0x0b, 0x10)),
        });
        root.Children.Add(view);
        if (widget is not null)
        {
            var w = new Image
            {
                Source = widget, Stretch = Stretch.Fill, Width = widget.PixelWidth / ShotScale, Height = widget.PixelHeight / ShotScale,
                HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(widgetLeft, widgetTop, 0, 0),
                Effect = new DropShadowEffect { BlurRadius = 50, ShadowDepth = 12, Direction = 270, Opacity = 0.6, Color = Colors.Black },
            };
            RenderOptions.SetBitmapScalingMode(w, BitmapScalingMode.HighQuality);
            root.Children.Add(w);
        }
        root.Measure(new Size(1920, 1080));
        root.Arrange(new Rect(0, 0, 1920, 1080));
        await Settle2();
        AssertNoUserName(root);
        // The Desk is laid out at 1920x1080 and drawn at the picture's size, so a wider picture is the same Desk with more pixels:
        // the trailer asks for one where a shot frames a small part of the screen.
        int height = width * FrameH / FrameW;
        double s = width / 1920.0;
        var rtb = new RenderTargetBitmap(width, height, 96 * s, 96 * s, PixelFormats.Pbgra32);
        rtb.Render(root);
        string path = Path.Combine(Out, folder, name + ".png");
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        var enc = new PngBitmapEncoder();
        enc.Frames.Add(BitmapFrame.Create(rtb));
        using (var f = File.Create(path)) enc.Save(f);
        Log.Add($"png {folder}/{name}.png {width}x{height}");
        view.Dispose();
        audio.Dispose();
        telemetry.Dispose();
    }
}
