using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Sanduhr.App.Desk;
using Sanduhr.App.Desk.UnderIcons;
using Sanduhr.Core;
using Xunit.Abstractions;

namespace Sanduhr.App.Tests;

/// <summary>
/// The Desk's shadow, one-color glow and plate under the desktop icons, drawn by the host where the bitmap renderer draws no effects
/// (<see cref="InkFx"/>; Arm, where nobody on the team has a PC). The tests named "on this PC" take whichever way this machine
/// takes, so the hosted Arm runner checks the host's drawing and x64 checks WPF's; the others force the host's drawing, so every
/// machine checks it. The Arm job also keeps the pictures (<c>TestResults/under-icons-*.png</c>): that is the look at an Arm Desk.
/// </summary>
public sealed class InkFxTests(ITestOutputHelper output)
{
    private static readonly DateTimeOffset Now = new(2026, 11, 20, 12, 0, 0, TimeSpan.Zero);
    private static readonly Size Unbounded = new(double.PositiveInfinity, double.PositiveInfinity);

    private sealed record Shot(byte[] Raw, byte[] Px, int W, int H, IReadOnlyList<InkEffect> Fx)
    {
        public int Alpha(int x, int y) => Px[(y * W + x) * 4 + 3];
    }

    /// <summary>The content as the under-icons host captures it: in a padded root, laid out and settled, then (with
    /// <paramref name="byHost"/>) its effects taken off, drawn through a brush into a bitmap, and the effects drawn into the pixels.</summary>
    private static Shot Capture(FrameworkElement content, double pad, bool byHost, double scale = 1, double opacity = 1)
    {
        if (content.Parent is Border was) was.Child = null;
        var root = new Border
        {
            Child = content, Padding = new Thickness(pad), Opacity = opacity,
            HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top,
        };
        root.Measure(Unbounded);
        root.Arrange(new Rect(root.DesiredSize));
        root.UpdateLayout();
        Dispatcher.CurrentDispatcher.Invoke(DispatcherPriority.ApplicationIdle, () => { });
        int w = (int)Math.Ceiling(root.ActualWidth * scale), h = (int)Math.Ceiling(root.ActualHeight * scale);
        IReadOnlyList<InkEffect> fx = byHost ? InkFx.Collect(root, w / root.ActualWidth, h / root.ActualHeight) : [];
        var brush = new VisualBrush(root) { Stretch = Stretch.Fill, ViewboxUnits = BrushMappingMode.Absolute, Viewbox = new Rect(0, 0, root.ActualWidth, root.ActualHeight) };
        var dv = new DrawingVisual();
        using (var dc = dv.RenderOpen()) dc.DrawRectangle(brush, null, new Rect(0, 0, w, h));
        var rtb = new RenderTargetBitmap(w, h, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(dv);
        var raw = new byte[w * h * 4];
        rtb.CopyPixels(raw, w * 4, 0);
        var px = raw.ToArray();
        InkEffectPixels.Apply(px, w, h, fx);
        return new Shot(raw, px, w, h, fx);
    }

    private static TextBlock Piece(Effect? effect = null) => new()
    {
        Text = "12:34", FontSize = 100, FontWeight = FontWeights.Bold, FontFamily = new FontFamily("Segoe UI"),
        Foreground = Brushes.White, Effect = effect,
    };

    private static DropShadowEffect Shadow() => DeskView.Shadow(DeskInkMap.Light.Default);

    /// <summary>The pixels lit in <paramref name="lit"/> that the bare piece leaves clear, and their summed color (premultiplied).</summary>
    private static (int Count, long R, long G, long B, long A) Added(byte[] lit, byte[] bare)
    {
        int count = 0;
        long r = 0, g = 0, b = 0, a = 0;
        for (int i = 0; i < lit.Length; i += 4)
        {
            if (bare[i + 3] > 8 || lit[i + 3] <= 8) continue;
            count++;
            b += lit[i];
            g += lit[i + 1];
            r += lit[i + 2];
            a += lit[i + 3];
        }
        return (count, r, g, b, a);
    }

    private static string Way(bool byHost) => byHost ? "the host" : "WPF";

    // ---- what this PC does ----

    [Fact]
    public void What_this_pcs_bitmap_renderer_does_is_reported() => Sta.Run(() =>
    {
        bool draws = InkFx.Probe();
        // The question the probe leaves open: with an effect it cannot draw, does the renderer still draw the element?
        var bare = Capture(Piece(), 30, byHost: false);
        var under = Capture(Piece(Shadow()), 30, byHost: false);
        int ink = 0, kept = 0;
        for (int i = 3; i < bare.Raw.Length; i += 4)
        {
            if (bare.Raw[i] <= 200) continue;
            ink++;
            if (under.Raw[i] > 200) kept++;
        }
        output.WriteLine($"UNDER THE ICONS: bitmap draws a drop shadow {draws}, a piece under an effect keeps {kept} of {ink} ink pixels, "
            + $"effects drawn by {Way(!draws)}, process architecture {RuntimeInformation.ProcessArchitecture}");
        Assert.True(ink > 1000, $"the bare piece drew {ink} pixels");
    });

    [Fact]
    public void On_this_pc_a_piece_under_the_icons_has_its_shadow() => Sta.Run(() =>
    {
        bool byHost = !InkFx.Probe();
        var bare = Capture(Piece(), 30, byHost: false);
        var lit = Capture(Piece(Shadow()), 30, byHost);

        var added = Added(lit.Px, bare.Px);
        output.WriteLine($"shadow drawn by {Way(byHost)}: {added.Count} pixels");
        Assert.True(added.Count > 1500, $"the shadow, drawn by {Way(byHost)}, added {added.Count} pixels");
        // Black, but for the white ink's own soft edge in the same pixels: every channel well under the alpha.
        Assert.True(added.R * 3 < added.A && added.G * 3 < added.A && added.B * 3 < added.A,
            $"the shadow is r {added.R}, g {added.G}, b {added.B} in an alpha of {added.A}, not black");
    });

    [Fact]
    public void On_this_pc_a_piece_under_the_icons_has_its_glow() => Sta.Run(() =>
    {
        bool byHost = !InkFx.Probe();
        double pad = DeskGlow.Pad(1.0);
        var bare = Capture(Piece(), pad, byHost: false);
        var lit = Capture(Piece(DeskGlowLayer.OneColor("3a63e0", 1.0)), pad, byHost);

        var added = Added(lit.Px, bare.Px);
        output.WriteLine($"glow drawn by {Way(byHost)}: {added.Count} pixels");
        Assert.True(added.Count > 8000, $"the glow, drawn by {Way(byHost)}, added {added.Count} pixels");
        // 3a63e0: blue well over green, green over red.
        Assert.True(added.B > added.G * 1.8 && added.G > added.R * 1.3, $"the glow is r {added.R}, g {added.G}, b {added.B}, not 3a63e0");
        // It fades out inside the island's room: nothing on the bitmap's outermost rows and columns.
        for (int x = 0; x < lit.W; x++) Assert.True(lit.Alpha(x, 0) <= 2 && lit.Alpha(x, lit.H - 1) <= 2, $"the glow is cut off at column {x}");
        for (int y = 0; y < lit.H; y++) Assert.True(lit.Alpha(0, y) <= 2 && lit.Alpha(lit.W - 1, y) <= 2, $"the glow is cut off at row {y}");
    });

    // ---- the host's drawing, on any PC ----

    [Fact]
    public void The_host_takes_the_effect_off_before_the_capture_and_draws_it_into_the_pixels() => Sta.Run(() =>
    {
        var bare = Capture(Piece(), 30, byHost: false);
        var piece = Piece(Shadow());
        var lit = Capture(piece, 30, byHost: true);

        Assert.Null(piece.Effect);
        // The capture itself has no shadow from WPF in it, on a PC whose renderer would have drawn one: the take is seen at once.
        Assert.Equal(0, Added(lit.Raw, bare.Px).Count);
        Assert.Equal(bare.Raw, lit.Raw);
        var added = Added(lit.Px, bare.Px);
        Assert.True(added.Count > 1500, $"the host's shadow added {added.Count} pixels");
        // Every ink pixel is as captured: the shadow is under the ink.
        for (int i = 0; i < lit.Raw.Length; i += 4)
            if (lit.Raw[i + 3] == 255) Assert.Equal(lit.Raw[i], lit.Px[i]);
    });

    [SkippableFact]
    public void The_hosts_shadow_and_glow_are_about_the_size_of_the_ones_WPF_draws() => Sta.Run(() =>
    {
        Skip.IfNot(InkFx.Probe(), "this machine's bitmap renderer draws no effects to compare with");
        double pad = DeskGlow.Pad(1.0);
        var bare = Capture(Piece(), pad, byHost: false);
        foreach (var (name, make) in new (string, Func<Effect>)[] { ("shadow", Shadow), ("glow", () => DeskGlowLayer.OneColor("3a63e0", 1.0)) })
        {
            var wpf = Added(Capture(Piece(make()), pad, byHost: false).Px, bare.Px);
            var host = Added(Capture(Piece(make()), pad, byHost: true).Px, bare.Px);
            output.WriteLine($"{name}: WPF {wpf.Count} pixels, summed alpha {wpf.A}; the host {host.Count} pixels, summed alpha {host.A}");
            Assert.InRange((double)host.Count / wpf.Count, 0.6, 1.6);
            Assert.InRange((double)host.A / wpf.A, 0.6, 1.6);
        }
    });

    [Fact]
    public void An_effect_is_described_in_the_captures_pixels() => Sta.Run(() =>
    {
        // The piece at twice its size on the Desk, the capture at 1.5 pixels a DIP: every length is tripled.
        var piece = Piece(new DropShadowEffect { Color = Color.FromRgb(10, 20, 30), Opacity = 0.4, BlurRadius = 8, ShadowDepth = 1.5, Direction = 270 });
        var scaled = new Border { Child = piece, LayoutTransform = new ScaleTransform(2, 2) };
        var shot = Capture(scaled, 30, byHost: true, scale: 1.5);

        var e = Assert.Single(shot.Fx);
        Assert.Equal(InkEffectKind.Shadow, e.Kind);
        Assert.InRange(e.Radius, 23.9, 24.2);   // the capture is a whole number of pixels, so its scale is a hair over 1.5
        Assert.Equal((0, 5), (e.Dx, e.Dy));   // 1.5 down, tripled, rounded away from zero
        Assert.Equal((10, 20, 30), (e.R, e.G, e.B));
        Assert.Equal(0.4, e.Opacity, 6);
        // The piece's box: after the root's padding, at the capture's scale.
        Assert.InRange(e.Source.X, 43, 45);
        Assert.InRange(e.Source.Y, 43, 45);
        Assert.InRange(e.Source.Width, (int)(piece.ActualWidth * 3) - 1, (int)(piece.ActualWidth * 3) + 3);
        Assert.InRange(e.Source.Height, (int)(piece.ActualHeight * 3) - 1, (int)(piece.ActualHeight * 3) + 3);
    });

    [Fact]
    public void A_sideways_shadow_keeps_its_direction() => Sta.Run(() =>
    {
        var piece = Piece(new DropShadowEffect { BlurRadius = 0, ShadowDepth = 6, Direction = 0 });   // 0 degrees: to the right
        var e = Assert.Single(Capture(piece, 30, byHost: true).Fx);
        Assert.Equal((6, 0), (e.Dx, e.Dy));
    });

    [Fact]
    public void What_was_taken_is_put_back_and_a_newer_effect_is_kept() => Sta.Run(() =>
    {
        var shadow = Shadow();
        var a = Piece(shadow);
        var b = Piece(Shadow());
        var stack = new StackPanel { Children = { a, b } };
        Capture(stack, 30, byHost: true);
        Assert.Null(a.Effect);
        var newer = new DropShadowEffect();
        b.Effect = newer;

        InkFx.Restore((FrameworkElement)stack.Parent);

        Assert.Same(shadow, a.Effect);
        Assert.Same(newer, b.Effect);
        // Nothing is remembered after that: a second capture without the host's drawing finds no effects of its own to draw.
        a.Effect = null;
        b.Effect = null;
        Assert.Empty(InkFx.Collect((FrameworkElement)stack.Parent, 1, 1));
    });

    [Fact]
    public void A_piece_that_is_hidden_casts_nothing() => Sta.Run(() =>
    {
        var hidden = Piece(Shadow());
        hidden.Visibility = Visibility.Hidden;
        var stack = new StackPanel { Children = { Piece(Shadow()), hidden } };
        Assert.Single(Capture(stack, 30, byHost: true).Fx);
    });

    // ---- a real island ----

    private static DeskScreen Screen()
    {
        var bounds = new PxRect(0, 0, 1920, 1080);
        var work = new PxRect(0, 0, 1920, 1032);
        return new DeskScreen("TEST", bounds, work, 1.0, true, TaskbarClearance.Insets(bounds, work, [], 1.0));
    }

    private static DeskUsage Usage()
    {
        string iso = Now.AddHours(2).ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.fffK", System.Globalization.CultureInfo.InvariantCulture);
        return new DeskUsage([new DeskTier(TierModel.FiveHour, 42, iso)], Now.AddMinutes(-1), false, false, null);
    }

    /// <summary>The clock and the meters in one island, as the Desk builds them, with made-up numbers.</summary>
    private static (DeskView View, FrameworkElement Island) Island(ResolvedInk ink, bool plate)
    {
        var settings = (DeskSettings.Default with { Enabled = true, Layout = "clock:bl meters:bl", Font = "Segoe UI", Plate = plate }).Normalized();
        var view = new DeskView(Screen(), settings, new DeskFonts(["Segoe UI"]));
        view.Update(new DeskFrame { Usage = Usage(), Now = Now }, new DeskInkMap(ink));
        return (view, view.TakeIslands().Single().Content);
    }

    private static ResolvedInk GlowInk() =>
        DeskInk.Resolve(new DeskInkSettings(DeskInkMode.Custom, "8f5bd6,3a63e0,33fdff", false, true, 1.0), null, null) with { GlowOneColor = true };

    [Fact]
    public void A_plate_is_hidden_from_the_capture_and_drawn_by_the_host_with_the_islands_dim_on_it() => Sta.Run(() =>
    {
        var (view, island) = Island(DeskInkMap.Light.Default, plate: true);
        var shot = Capture(island, DeskGlow.BasePad, byHost: true, opacity: 0.5);

        var plate = Assert.Single(shot.Fx, e => e.Kind == InkEffectKind.Plate);
        Assert.Equal(DeskPlate.Opacity * 0.5, plate.Opacity, 2);
        Assert.InRange(plate.Corner, DeskPlate.CornerRadius - 0.1, DeskPlate.CornerRadius + 0.1);
        Assert.InRange(plate.Radius, DeskPlate.Blur - 0.1, DeskPlate.Blur + 0.1);
        Assert.Equal((0, 0, 0), (plate.R, plate.G, plate.B));   // black behind light ink
        Assert.Contains(shot.Fx, e => e.Kind == InkEffectKind.Shadow);
        // Just inside the plate's top edge, above the ink: the plate alone, at its strength.
        int x = plate.Source.X + plate.Source.Width / 2, y = plate.Source.Y + 6;
        Assert.Equal(0, shot.Raw[(y * shot.W + x) * 4 + 3]);   // not in the capture
        Assert.InRange(shot.Alpha(x, y), 36, 41);   // 30% of 50%
        view.Dispose();
    });

    [Fact]
    public void On_this_pc_a_real_island_has_its_shadow_its_plate_and_its_glow() => Sta.Run(() =>
    {
        bool byHost = !InkFx.Probe();
        foreach (var (name, ink, plate, pad) in new[]
        {
            ("shadow-and-plate", DeskInkMap.Light.Default, true, DeskGlow.BasePad),
            ("glow", GlowInk(), false, DeskGlow.Pad(1.0)),
        })
        {
            var (bareView, bareIsland) = Island(ink with { Glow = 0, ShadowOpacity = 0 }, plate: false);
            var bare = Capture(bareIsland, pad, byHost: false);
            var (view, island) = Island(ink, plate);
            var lit = Capture(island, pad, byHost);
            Assert.Equal((bare.W, bare.H), (lit.W, lit.H));

            var added = Added(lit.Px, bare.Px);
            output.WriteLine($"{name}, drawn by {Way(byHost)}: {added.Count} pixels around the ink in {lit.W}x{lit.H}");
            Assert.True(added.Count > 3000, $"{name}, drawn by {Way(byHost)}, added {added.Count} pixels around the ink");
            string file = $"under-icons-{name}-{RuntimeInformation.ProcessArchitecture}".ToLowerInvariant();
            Save(lit, file);
            bareView.Dispose();
            view.Dispose();
            if (byHost) continue;
            // Where WPF drew it, the host's drawing of the same island beside it, to compare by eye and by size.
            var (hostView, hostIsland) = Island(ink, plate);
            var host = Capture(hostIsland, pad, byHost: true);
            var hostAdded = Added(host.Px, bare.Px);
            output.WriteLine($"{name}, drawn by the host: {hostAdded.Count} pixels, summed alpha {hostAdded.A} against WPF's {added.A}");
            Assert.InRange((double)hostAdded.Count / added.Count, 0.7, 1.4);
            Assert.InRange((double)hostAdded.A / added.A, 0.7, 1.4);
            Save(host, file + "-drawn-by-the-host");
            hostView.Dispose();
        }
    });

    /// <summary>Never fails: what the host's drawing costs on this machine, on top of a capture. On the Arm runner this is the
    /// number for an Arm PC; the capture's budget is 8 ms (5.0 spec 5).</summary>
    [Fact]
    public void The_hosts_drawing_is_timed() => Sta.Run(() =>
    {
        foreach (double scale in new[] { 1.0, 2.0 })
        {
            var (view, island) = Island(GlowInk(), plate: true);
            var shot = Capture(island, DeskGlow.Pad(1.0), byHost: true, scale: scale);
            // A frame where every piece changed (the first one), and a frame where none did (a neighbour's bars moved).
            double Median(Func<InkEffectPainter> painter)
            {
                var times = new List<double>();
                for (int i = 0; i < 9; i++)
                {
                    var with = painter();
                    var px = shot.Raw.ToArray();
                    long t0 = System.Diagnostics.Stopwatch.GetTimestamp();
                    with.Apply(px, shot.W, shot.H, shot.Fx);
                    times.Add(System.Diagnostics.Stopwatch.GetElapsedTime(t0).TotalMilliseconds);
                }
                times.Sort();
                return times[4];
            }
            var kept = new InkEffectPainter();
            kept.Apply(shot.Raw.ToArray(), shot.W, shot.H, shot.Fx);
            output.WriteLine($"HOST DRAWING at scale {scale:F1}: {shot.Fx.Count} effects in {shot.W}x{shot.H}, every piece changed "
                + $"{Median(() => new InkEffectPainter()):F2} ms, none changed {Median(() => kept):F2} ms, "
                + $"process architecture {RuntimeInformation.ProcessArchitecture}");
            view.Dispose();
        }
    });

    /// <summary>The capture over a mid-gray desktop, as a PNG beside the test results (CI keeps it). Made-up numbers only.</summary>
    private void Save(Shot shot, string name)
    {
        string? dir = AppContext.BaseDirectory;
        while (dir is not null && !File.Exists(Path.Combine(dir, "Sanduhr.App.Tests.csproj"))) dir = Path.GetDirectoryName(dir);
        if (dir is null) return;
        var flat = new byte[shot.Px.Length];
        for (int i = 0; i < flat.Length; i += 4)
        {
            int keep = 255 - shot.Px[i + 3];
            for (int c = 0; c < 3; c++) flat[i + c] = (byte)Math.Min(255, shot.Px[i + c] + (0x60 * keep + 127) / 255);
            flat[i + 3] = 255;
        }
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(BitmapSource.Create(shot.W, shot.H, 96, 96, PixelFormats.Bgr32, null, flat, shot.W * 4)));
        try
        {
            string path = Path.Combine(Directory.CreateDirectory(Path.Combine(dir, "TestResults")).FullName, name + ".png");
            using var file = File.Create(path);
            encoder.Save(file);
            output.WriteLine($"picture: TestResults/{name}.png");
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            output.WriteLine($"picture not saved: {e.GetType().Name}");
        }
    }
}
