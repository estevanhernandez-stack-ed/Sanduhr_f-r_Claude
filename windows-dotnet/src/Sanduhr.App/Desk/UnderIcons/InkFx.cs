using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using Sanduhr.Core;
using Rectangle = System.Windows.Shapes.Rectangle;

namespace Sanduhr.App.Desk.UnderIcons;

/// <summary>
/// The Desk's shadow, one-color glow and plate under the desktop icons, on a PC whose bitmap renderer draws no effects. The island
/// under the icons is a bitmap capture (<see cref="UnderIconsHost"/>), WPF draws a capture in software, and on Arm that renderer
/// skips <see cref="DropShadowEffect"/> and <see cref="BlurEffect"/> (the hosted Arm runner, 2026-11-21). Where the probe says so,
/// the host takes those effects off the island's pieces before it captures them, and <see cref="InkEffectPixels"/> draws them into
/// the captured pixels. Where the renderer draws effects (x64), nothing here runs and the picture is WPF's own, as shipped.
/// </summary>
internal static class InkFx
{
    private static bool? _bitmapDraws;

    /// <summary>Test seam: true makes the host draw the effects on any PC, false never; null asks the probe.</summary>
    internal static bool? Force { get; set; }

    /// <summary>Whether the host draws the effects itself. Asked on the UI thread (the probe renders).</summary>
    public static bool ByHost => Force ?? !BitmapDrawsEffects;

    /// <summary>Whether this PC's bitmap renderer draws a drop shadow, probed once.</summary>
    public static bool BitmapDrawsEffects => _bitmapDraws ??= Probe();

    /// <summary>
    /// A 40 by 40 white square under a white shadow of radius 10, captured the way the host captures an island: true when any pixel
    /// 6 past the square's edge is lit. A probe that cannot run says true, which leaves the Desk drawn as it always was.
    /// </summary>
    internal static bool Probe()
    {
        try
        {
            const int pad = 20, side = 40, size = side + 2 * pad;
            var square = new Rectangle
            {
                Width = side, Height = side, Fill = Brushes.White,
                Effect = new DropShadowEffect { ShadowDepth = 0, BlurRadius = 10, Color = Colors.White, Opacity = 1 },
            };
            var root = new Border { Child = square, Padding = new Thickness(pad) };
            root.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
            root.Arrange(new Rect(root.DesiredSize));
            root.UpdateLayout();
            var brush = new VisualBrush(root) { Stretch = Stretch.Fill, ViewboxUnits = BrushMappingMode.Absolute, Viewbox = new Rect(0, 0, size, size) };
            var dv = new DrawingVisual();
            using (var dc = dv.RenderOpen()) dc.DrawRectangle(brush, null, new Rect(0, 0, size, size));
            var rtb = new RenderTargetBitmap(size, size, 96, 96, PixelFormats.Pbgra32);
            rtb.Render(dv);
            var px = new byte[size * size * 4];
            rtb.CopyPixels(px, size * 4, 0);
            int near = pad - 6, far = pad + side + 6, mid = size / 2;
            int[] probes = [mid * size + near, mid * size + far, near * size + mid, far * size + mid];
            return probes.Any(i => px[i * 4 + 3] > 0);
        }
        catch (Exception e) when (e is InvalidOperationException or ArgumentException or NotSupportedException or OutOfMemoryException
            or System.Runtime.InteropServices.COMException)
        {
            return true;
        }
    }

    /// <summary>What was taken off an element, so it can be drawn by the host and put back.</summary>
    private sealed record Taken(Effect Effect, double Opacity, bool Plate);

    private static readonly DependencyProperty TakenProperty =
        DependencyProperty.RegisterAttached("Taken", typeof(Taken), typeof(InkFx));

    /// <summary>
    /// The effects to draw under <paramref name="root"/>'s ink, in the pixels of a capture that maps the root's box onto
    /// <paramref name="sx"/> by <paramref name="sy"/> pixels per DIP. On the way it takes them off the tree: a piece's
    /// <see cref="DropShadowEffect"/> is removed and remembered, and a plate (a childless filled <see cref="Border"/> under a
    /// <see cref="BlurEffect"/>) loses its blur and is hidden, since the host draws all of it. Call it before every capture: pieces
    /// are rebuilt as the Desk updates, and a rebuilt piece carries its effect again.
    /// </summary>
    public static List<InkEffect> Collect(FrameworkElement root, double sx, double sy)
    {
        var found = new List<InkEffect>();
        if (!(sx > 0) || !(sy > 0)) return found;
        foreach (var el in Elements(root, visibleOnly: true))
        {
            Take(el);
            if (el.GetValue(TakenProperty) is not Taken taken) continue;
            try
            {
                if (Effect(el, taken, root, sx, sy) is { } e) found.Add(e);
            }
            catch (InvalidOperationException)
            {
                // Not in the root's tree any more (the Desk is rebuilding): nothing to draw for it this frame.
            }
        }
        return found;
    }

    /// <summary>Puts back everything <see cref="Collect"/> took off <paramref name="root"/>'s tree, for an island that goes back to
    /// drawing in its own window. An element that was given a new effect since keeps the new one.</summary>
    public static void Restore(FrameworkElement root)
    {
        foreach (var el in Elements(root, visibleOnly: false))
        {
            if (el.GetValue(TakenProperty) is not Taken taken) continue;
            el.Effect ??= taken.Effect;
            if (taken.Plate) el.Opacity = taken.Opacity;
            el.ClearValue(TakenProperty);
        }
    }

    private static void Take(UIElement el)
    {
        switch (el.Effect)
        {
            case DropShadowEffect shadow:
                el.SetValue(TakenProperty, new Taken(shadow, el.Opacity, Plate: false));
                el.Effect = null;
                break;
            case BlurEffect blur when el is Border { Child: null, Background: SolidColorBrush }:
                el.SetValue(TakenProperty, new Taken(blur, el.Opacity, Plate: true));
                el.Effect = null;
                el.Opacity = 0;
                break;
        }
    }

    private static InkEffect? Effect(UIElement el, Taken taken, FrameworkElement root, double sx, double sy)
    {
        var box = new Rect(el.RenderSize);
        if (!taken.Plate && VisualTreeHelper.GetDescendantBounds(el) is { IsEmpty: false } content) box.Union(content);
        if (box.Width <= 0 || box.Height <= 0) return null;

        var matrix = Matrix.Identity;
        if (!ReferenceEquals(el, root))
        {
            var to = el.TransformToAncestor(root);
            box = to.TransformBounds(box);
            if (to is MatrixTransform flat) matrix = flat.Matrix;
        }
        int x = (int)Math.Floor(box.X * sx), y = (int)Math.Floor(box.Y * sy);
        var source = new PxRect(x, y, (int)Math.Ceiling(box.Right * sx) - x, (int)Math.Ceiling(box.Bottom * sy) - y);
        // One length for the blur: the piece's own scale (its size on the Desk, the Desk's scale) times the capture's.
        double scale = Math.Sqrt(Math.Abs(matrix.Determinant) * sx * sy);

        if (taken.Effect is DropShadowEffect shadow)
        {
            double angle = shadow.Direction * Math.PI / 180;
            var move = matrix.Transform(new Vector(shadow.ShadowDepth * Math.Cos(angle), -shadow.ShadowDepth * Math.Sin(angle)));
            var c = shadow.Color;
            return new InkEffect(InkEffectKind.Shadow, source, shadow.BlurRadius * scale,
                (int)Math.Round(move.X * sx, MidpointRounding.AwayFromZero), (int)Math.Round(move.Y * sy, MidpointRounding.AwayFromZero),
                c.R, c.G, c.B, shadow.Opacity);
        }
        if (taken.Effect is BlurEffect blur && el is Border { Background: SolidColorBrush fill } plate)
        {
            // The plate is hidden from the capture, so what dims the island (the host's dim, OLED care) is not on it: put it on here.
            double opacity = fill.Color.A / 255.0 * fill.Opacity * taken.Opacity;
            for (DependencyObject? up = VisualTreeHelper.GetParent(el); up is not null; up = VisualTreeHelper.GetParent(up))
            {
                if (up is UIElement over) opacity *= over.Opacity;
                if (ReferenceEquals(up, root)) break;
            }
            return new InkEffect(InkEffectKind.Plate, source, blur.Radius * scale, 0, 0, fill.Color.R, fill.Color.G, fill.Color.B,
                opacity, plate.CornerRadius.TopLeft * scale);
        }
        return null;
    }

    /// <summary>Every element in <paramref name="root"/>'s visual tree, the root first; with <paramref name="visibleOnly"/>, not
    /// the ones that are hidden or collapsed, nor anything under them.</summary>
    private static IEnumerable<UIElement> Elements(DependencyObject root, bool visibleOnly)
    {
        var open = new Stack<DependencyObject>();
        open.Push(root);
        while (open.Count > 0)
        {
            var node = open.Pop();
            if (node is UIElement el)
            {
                if (visibleOnly && el.Visibility != Visibility.Visible) continue;
                yield return el;
            }
            if (node is not Visual and not System.Windows.Media.Media3D.Visual3D) continue;
            for (int i = VisualTreeHelper.GetChildrenCount(node) - 1; i >= 0; i--)
                open.Push(VisualTreeHelper.GetChild(node, i));
        }
    }
}
