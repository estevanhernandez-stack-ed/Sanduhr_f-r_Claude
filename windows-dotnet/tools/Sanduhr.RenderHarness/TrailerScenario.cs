using System.IO;
using System.Windows;
using System.Windows.Media.Imaging;
using Sanduhr.App.Desk;
using Sanduhr.App.ViewModels;
using Sanduhr.Core;

// The trailer scenario (trailer): the key pictures a video editor needs, 2560x1440, written to <out>/trailer/. One moment is taken
// at the start and handed to every picture, so the clock and date never change between two pictures that cross-fade. Same rules
// as store-shots: demo accounts, the invented profile, the wallpaper stand-in, a scratch settings folder for the looks, no network,
// never App, never Start(), and AssertNoUserName on every picture.
//
//   --scenario trailer
//
// PNGs: looks/<look>.png (six ready-made looks through ApplyLook, no widget), looks/marquee-glow-off.png and
// looks/marquee-glow-full.png (Marquee with its glow off, and on at full strength), glow/off.png and glow/on.png (the same two at
// 3840x2160, for the shot that frames the clock), cards/desk-0..3.png
// (Dashboard with its clock moved to the bottom right, its rings to the top right, and 0 to 3 agent cards above the clock), widget/f000..f059.png (the meters filling, ease-out) and widget/still.png.
public static partial class Program
{
    const int TrailerSweepFrames = 60;
    const double TrailerWidgetScale = 2.4;
    const int TrailerGlowWidth = 3840;

    /// <summary>One agent turn as the app's own notifier would put it on the board: the board's ApplyTurn with the notifier's words.</summary>
    static void TrailerTurn(WatcherBoard board, string agent, AgentTurnKind kind, string project, TimeSpan? took, DateTimeOffset now) =>
        board.ApplyTurn(
            new AgentTurnEvent(agent, kind, "trailer-" + agent, "D:\\code\\" + project, now, took),
            NotificationText.CardTitle(agent, project), AgentSources.ShortName(agent), now);

    static async Task RenderTrailer(WidgetViewModel vm)
    {
        var at = DateTimeOffset.Now;
        at = new DateTimeOffset(at.Year, at.Month, at.Day, at.Hour, at.Minute, 0, at.Offset);
        Log.Add($"trailer: one moment for every picture, {at:yyyy-MM-dd HH:mm}");

        // ---- the Desk pictures, no widget on top ----
        using (var rig = new StoreLookRig())
        {
            foreach (var id in new[] { "quiet-corner", "ice", "marquee", "terminal", "editorial", "dashboard" })
            {
                rig.Apply(id);
                bool dashboard = id == "dashboard";
                await RenderStoreLookDesk(rig, null, "looks/" + id, 0, 0,
                    dashboard ? StoreWatchers : null, dashboard ? StoreLauncher() : null, at, "trailer",
                    song: id is "marquee" or "quiet-corner" ? MarqueeSong : null);
            }

            // Marquee again, the same way, then its glow switched off in the Desk's own ink setting.
            rig.Apply("marquee");
            rig.Store.SaveDeskInk(rig.Store.LoadDeskInk() with { Glow = false });
            await RenderStoreLookDesk(rig, null, "looks/marquee-glow-off", 0, 0, null, null, at, "trailer", song: MarqueeSong);

            // The glow shot frames the clock alone, so its two pictures are drawn at 3840x2160: glow off, then the glow on at the
            // top of its slider (Settings, Desk, Look, Glow strength at 100%). The look turns it on at 70%, which at a video's
            // size reads as brighter type more than as a glow.
            await RenderStoreLookDesk(rig, null, "glow/off", 0, 0, null, null, at, "trailer", TrailerGlowWidth, MarqueeSong);
            rig.Store.SaveDeskInk(rig.Store.LoadDeskInk().WithGlow(true).WithGlowStrength(DeskGlow.MaxStrength));
            await RenderStoreLookDesk(rig, null, "glow/on", 0, 0, null, null, at, "trailer", TrailerGlowWidth, MarqueeSong);
            await RenderStoreLookDesk(rig, null, "looks/marquee-glow-full", 0, 0, null, null, at, "trailer", song: MarqueeSong);

            // Dashboard with the board growing one card at a time. Everything else is the same. The cards arrive in the order the
            // trailer's voice names them ("Codex finished. Claude Code is waiting on you."); the third arrives after the line.
            // The shot closes in on the bottom right corner while the voice says "Sanduhr Desk tells the time", so the clock is
            // moved into that corner first, with the layout's own Put (what dragging the piece in Settings, Desk, Layout writes).
            // It goes to the bottom of the stack: a bottom corner grows upward, so the clock stays where it is as cards arrive.
            // The rings take the clock's old corner. Left in the middle of the right edge they shift as the corner under them
            // grows, and the shot's frame would cut through them.
            rig.Apply("dashboard");
            var desk = rig.Store.LoadDesk();
            var arranged = new DeskArrangement(desk.Layout);
            arranged.Put("clock", DeskAnchor.BR, null);
            arranged.Put("meters", DeskAnchor.TR, null);
            arranged.Put("telemetry", DeskAnchor.TR, null);
            rig.Store.SaveDesk(desk with { Layout = arranged.Layout });
            Log.Add($"trailer cards layout: {arranged.Layout}");
            var board = new WatcherBoard();
            for (int n = 0; n <= 3; n++)
            {
                if (n == 1) TrailerTurn(board, AgentSources.Codex, AgentTurnKind.Finished, "pixel-garden", TimeSpan.FromMinutes(12), at);
                if (n == 2) TrailerTurn(board, AgentSources.Claude, AgentTurnKind.Waiting, "trail-notes", null, at.AddMinutes(-2));   // waiting since two minutes before the moment
                if (n == 3) TrailerTurn(board, AgentSources.Antigravity, AgentTurnKind.Finished, "recipe-box", TimeSpan.FromMinutes(4), at);
                var shown = board.Ordered();
                Log.Add($"trailer cards desk-{n}: {string.Join(" | ", shown.Select(w => w.Title + " / " + w.State))}");
                await RenderStoreLookDesk(rig, null, $"cards/desk-{n}", 0, 0, _ => shown, StoreLauncher(), at, "trailer");
            }
        }

        // ---- the widget alone ----
        var main = new Sanduhr.App.MainWindow { DataContext = vm };
        OffScreen(main);
        main.Show();
        main.Left = -20000;
        await Settle2();
        try
        {
            // Dressed as for the Store: no model name on a meter, the demo banner and footer folded away.
            foreach (var t in vm.Tiers.Where(t => t.TierKey == TierModel.SevenDaySonnet).ToList())
                vm.Tiers.Remove(t);
            foreach (var b in Descendants<System.Windows.Controls.Border>((DependencyObject)main.Content)
                .Where(b => System.Windows.Automation.AutomationProperties.GetName(b) == vm.DemoBanner))
                b.Visibility = Visibility.Collapsed;
            vm.FooterText = "";
            main.SizeToContent = SizeToContent.Height;
            await Settle2();

            // The meters are driven through the card's own Update, the call a fetch makes: the bar, the percent, the pace tick and the
            // pace text all follow the number.
            var session = vm.Tiers.Single(t => t.TierKey == TierModel.FiveHour);
            var weekly = vm.Tiers.Single(t => t.TierKey == TierModel.SevenDay);
            string Iso(TimeSpan span) => at.Add(span).ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.fffK", System.Globalization.CultureInfo.InvariantCulture);
            // The weekly meter ends at 92% with 173880 s of the week gone, so the card's own burn projection reads "expires in
            // 4h 12m": elapsed * (100 - 92) / 92 = 15120 s. The trailer's voice says "four hours" over this picture.
            const int WeeklyEnd = 92;
            string sessionReset = Iso(TimeSpan.FromHours(2)), weeklyReset = Iso(TimeSpan.FromSeconds(7 * 86400 - 173880));
            var sessionHistory = session.Sparkline;
            var weeklyHistory = weekly.Sparkline;
            void Drive(int s, int w)
            {
                session.Update(s, sessionReset, null, null, sessionHistory, vm.Palette, session.SparklineStyle, at);
                weekly.Update(w, weeklyReset, null, null, weeklyHistory, vm.Palette, weekly.SparklineStyle, at);
            }

            BitmapSource Shot() => Snap((FrameworkElement)main.Content, TrailerWidgetScale);
            void Write(string name)
            {
                var img = Shot();
                FrameTo("trailer", name, (img, (FrameW - img.PixelWidth) / 2.0, (FrameH - img.PixelHeight) / 2.0));
            }

            for (int i = 0; i < TrailerSweepFrames; i++)
            {
                double t = i / (double)(TrailerSweepFrames - 1);
                double ease = 1 - Math.Pow(1 - t, 3);
                Drive((int)Math.Round(42 * ease), (int)Math.Round(WeeklyEnd * ease));
                await Settle();
                Write($"widget/f{i:000}");
            }
            // The resting widget: the sweep's last state, set again from the sample numbers.
            Drive(42, WeeklyEnd);
            await Settle();
            Write("widget/still");
        }
        finally
        {
            main.Close();
        }
    }
}
