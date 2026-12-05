namespace Sanduhr.Core;

/// <summary>What an <see cref="InkEffect"/> draws.</summary>
public enum InkEffectKind
{
    /// <summary>The ink inside the source, blurred, moved and tinted: a drop shadow, or with no offset a one-color glow.</summary>
    Shadow,
    /// <summary>The source filled as a rounded box, blurred: the plate behind the text.</summary>
    Plate,
}

/// <summary>
/// One soft layer the Desk under the desktop icons draws under an island's ink, in the island's captured pixels. All lengths are in
/// those pixels. <paramref name="Source"/> is the piece whose ink casts the shadow, or the plate's box; <paramref name="Radius"/> is
/// the blur's reach; <paramref name="Dx"/> and <paramref name="Dy"/> move a shadow; <paramref name="Opacity"/> is 0 to 1;
/// <paramref name="Corner"/> is the plate's corner radius.
/// </summary>
public readonly record struct InkEffect(InkEffectKind Kind, PxRect Source, double Radius, int Dx, int Dy, byte R, byte G, byte B, double Opacity, double Corner = 0);

/// <summary>
/// Draws <see cref="InkEffect"/>s into a captured island (premultiplied BGRA, 4 bytes a pixel). WPF draws the Desk's shadow, glow and
/// plate with effects, and its bitmap renderer draws no effects on Arm (seen on the hosted Arm runner, 2026-11-21), which is how the
/// Desk under the desktop icons is captured. There the host takes the effects off the pieces and this draws them: the same picture,
/// made from the ink's own alpha. The blur is three box blurs sized to the Gaussian WPF draws for the same radius (a deviation of
/// a third of the radius, measured against WPF's own shadow and glow on x64).
/// </summary>
public static class InkEffectPixels
{
    /// <summary>
    /// The three boxes for a blur of <paramref name="radius"/>, each as half its width (a box of 2 is 5 pixels wide), narrowest
    /// first. Run one after another they have the spread of a Gaussian whose deviation is a third of the radius. No radius, no boxes.
    /// </summary>
    public static int[] Boxes(double radius)
    {
        if (!double.IsFinite(radius) || radius <= 0) return [0, 0, 0];
        const int n = 3;
        double variance = radius * radius / 9;
        int narrow = (int)Math.Sqrt(12 * variance / n + 1);
        if (narrow % 2 == 0) narrow--;
        narrow = Math.Max(1, narrow);
        // How many of the three take the narrow width; the rest are one step wider.
        int some = (int)Math.Round((12 * variance - n * narrow * narrow - 4 * n * narrow - 3 * n) / (-4.0 * narrow - 4));
        some = Math.Clamp(some, 0, n);
        var boxes = new int[n];
        for (int i = 0; i < n; i++) boxes[i] = (i < some ? narrow : narrow + 2) / 2;
        if (boxes[n - 1] == 0) boxes[n - 1] = 1;   // any radius at all softens the edge
        return boxes;
    }

    /// <summary>How far past its source an effect can draw.</summary>
    public static int Reach(InkEffect e) => Boxes(e.Radius).Sum() + Math.Max(Math.Abs(e.Dx), Math.Abs(e.Dy));

    /// <summary>Draws every effect under the ink in <paramref name="px"/>: plates first, then shadows, each in list order. Every shadow
    /// is cast by the ink as captured, never by another effect. One frame, nothing kept; an island that is drawn again and again
    /// keeps an <see cref="InkEffectPainter"/>.</summary>
    public static void Apply(byte[] px, int width, int height, IReadOnlyList<InkEffect> effects) =>
        new InkEffectPainter().Apply(px, width, height, effects);

    /// <summary>
    /// One effect's blurred shape, 0 to 255 a pixel, before its color and opacity: where it lands in the bitmap
    /// (<paramref name="x0"/>, <paramref name="y0"/>, <paramref name="w"/> by <paramref name="h"/>) and the shape itself; null when
    /// it lands nowhere. <paramref name="ink"/> is the captured alpha, one byte a pixel.
    /// </summary>
    internal static byte[]? Shape(InkEffect e, byte[] ink, int width, int height, out int x0, out int y0, out int w, out int h)
    {
        x0 = y0 = w = h = 0;
        var s = e.Source;
        if (s.IsEmpty) return null;
        bool plate = e.Kind == InkEffectKind.Plate;
        int dx = plate ? 0 : e.Dx, dy = plate ? 0 : e.Dy;
        var boxes = Boxes(e.Radius);
        int spread = boxes.Sum();
        // Where the effect can land: the source, moved, and the blur's reach around it, inside the bitmap.
        long left = Math.Max(0L, (long)s.X + dx - spread), top = Math.Max(0L, (long)s.Y + dy - spread);
        long right = Math.Min(width, (long)s.Right + dx + spread), bottom = Math.Min(height, (long)s.Bottom + dy + spread);
        if (right <= left || bottom <= top) return null;
        x0 = (int)left;
        y0 = (int)top;
        w = (int)(right - left);
        h = (int)(bottom - top);

        var mask = new int[w * h];
        if (plate) Box(mask, w, h, x0, y0, s, e.Corner);
        else
            for (int y = 0; y < h; y++)
            {
                int sy = y0 + y - dy;
                if (sy < s.Y || sy >= s.Bottom || sy < 0 || sy >= height) continue;
                for (int x = 0; x < w; x++)
                {
                    int sx = x0 + x - dx;
                    if (sx < s.X || sx >= s.Right || sx < 0 || sx >= width) continue;
                    mask[y * w + x] = ink[sy * width + sx];
                }
            }

        if (spread > 0)
        {
            var scratch = new int[w * h];
            foreach (int box in boxes)
            {
                if (box == 0) continue;
                Blur(mask, scratch, w, h, box, across: true);
                Blur(scratch, mask, w, h, box, across: false);
            }
        }
        var shape = new byte[w * h];
        for (int i = 0; i < shape.Length; i++) shape[i] = (byte)Math.Clamp(mask[i], 0, 255);
        return shape;
    }

    /// <summary>The plate's box into <paramref name="mask"/>: 255 for a pixel whose middle is inside the rounded box.</summary>
    private static void Box(int[] mask, int w, int h, int x0, int y0, PxRect s, double corner)
    {
        double r = double.IsFinite(corner) ? Math.Clamp(corner, 0, Math.Min(s.Width, s.Height) / 2.0) : 0;
        for (int y = 0; y < h; y++)
        {
            double py = y0 + y + 0.5 - s.Y;
            if (py < 0 || py > s.Height) continue;
            double cy = py < r ? r - py : py > s.Height - r ? py - (s.Height - r) : 0;
            for (int x = 0; x < w; x++)
            {
                double px = x0 + x + 0.5 - s.X;
                if (px < 0 || px > s.Width) continue;
                double cx = px < r ? r - px : px > s.Width - r ? px - (s.Width - r) : 0;
                if (cx * cx + cy * cy <= r * r || cx == 0 || cy == 0) mask[y * w + x] = 255;
            }
        }
    }

    /// <summary>One box blur of <paramref name="from"/> into <paramref name="to"/>, along rows or along columns; outside the mask is clear.</summary>
    private static void Blur(int[] from, int[] to, int w, int h, int box, bool across)
    {
        int lines = across ? h : w, length = across ? w : h, step = across ? 1 : w, size = 2 * box + 1;
        for (int line = 0; line < lines; line++)
        {
            int start = across ? line * w : line;
            int sum = 0;
            for (int i = 0; i <= box && i < length; i++) sum += from[start + i * step];
            for (int i = 0; i < length; i++)
            {
                to[start + i * step] = (sum + size / 2) / size;
                int enter = i + box + 1, leave = i - box;
                if (enter < length) sum += from[start + enter * step];
                if (leave >= 0) sum -= from[start + leave * step];
            }
        }
    }

    internal static int Div255(int v) => (v + 127) / 255;
}

/// <summary>
/// Draws one island's <see cref="InkEffect"/>s frame after frame and keeps each effect's blurred shape between frames. A shape is
/// made again only when its effect changed or the ink inside its source did, so a piece that redraws many times a second (a song's
/// bars) costs the pieces beside it nothing but the laying of their kept shapes under the ink. Not thread-safe: one island, one thread.
/// </summary>
public sealed class InkEffectPainter
{
    private sealed class Layer
    {
        public InkEffect Effect;
        public int X0, Y0, W, H;
        /// <summary>The ink's alpha inside the source when the shape was made (a shadow's only; a plate's shape needs no ink).</summary>
        public byte[] Cast = [];
        public byte[] Shape = [];
        public bool Used;
    }

    private readonly List<Layer> _layers = [];
    /// <summary>The layers of the last frame in the order they were laid; while a frame's are the same, what is under the ink is kept too.</summary>
    private List<Layer> _laid = [];
    private int _width, _height;
    private byte[] _ink = [], _under = [], _cast = [];

    /// <summary>How many shapes the last <see cref="Apply"/> had to make; the rest were kept ones.</summary>
    public int Made { get; private set; }

    /// <summary>Draws every effect under the ink in <paramref name="px"/> (premultiplied BGRA): plates first, then shadows, each
    /// in list order. Every shadow is cast by the ink as captured, never by another effect.</summary>
    public void Apply(byte[] px, int width, int height, IReadOnlyList<InkEffect> effects)
    {
        Made = 0;
        if (width <= 0 || height <= 0 || px.Length < (long)width * height * 4) return;
        int count = width * height;
        if (width != _width || height != _height)
        {
            _layers.Clear();
            _laid = [];
            _width = width;
            _height = height;
            _ink = new byte[count];
            _under = new byte[count * 4];
        }
        if (effects.Count == 0)
        {
            _layers.Clear();
            _laid = [];
            return;
        }
        var ink = _ink;
        for (int i = 0, j = 3; i < count; i++, j += 4) ink[i] = px[j];

        foreach (var layer in _layers) layer.Used = false;
        var laid = new List<Layer>(effects.Count);
        foreach (var e in effects)
            if (e.Kind == InkEffectKind.Plate && Find(e) is { } layer) laid.Add(layer);
        foreach (var e in effects)
            if (e.Kind == InkEffectKind.Shadow && Find(e) is { } layer) laid.Add(layer);
        _layers.RemoveAll(l => !l.Used);
        // The same shapes in the same order as last frame: what is under the ink is already drawn.
        if (Made > 0 || !laid.SequenceEqual(_laid))
        {
            Array.Clear(_under);
            foreach (var layer in laid) Lay(layer);
        }
        _laid = laid;
        if (laid.Count == 0) return;

        // The ink over what is under it.
        var under = _under;
        for (int i = 0, j = 0; i < count; i++, j += 4)
        {
            int a = under[j + 3];
            if (a == 0) continue;
            int keep = 255 - ink[i];
            if (keep == 0) continue;
            px[j] = (byte)Math.Min(255, px[j] + InkEffectPixels.Div255(under[j] * keep));
            px[j + 1] = (byte)Math.Min(255, px[j + 1] + InkEffectPixels.Div255(under[j + 1] * keep));
            px[j + 2] = (byte)Math.Min(255, px[j + 2] + InkEffectPixels.Div255(under[j + 2] * keep));
            px[j + 3] = (byte)Math.Min(255, px[j + 3] + InkEffectPixels.Div255(a * keep));
        }
    }

    /// <summary>The effect's layer: a kept one whose effect and casting ink are the same, or a new one. Null for an effect that
    /// draws nothing.</summary>
    private Layer? Find(InkEffect e)
    {
        if (!double.IsFinite(e.Opacity) || e.Opacity <= 0 || e.Source.IsEmpty) return null;
        int castLength = e.Kind == InkEffectKind.Shadow ? Cast(e.Source) : 0;
        foreach (var kept in _layers)
            if (!kept.Used && kept.Effect == e && kept.Cast.AsSpan().SequenceEqual(_cast.AsSpan(0, castLength)))
            {
                kept.Used = true;
                return kept;
            }
        if (InkEffectPixels.Shape(e, _ink, _width, _height, out int x0, out int y0, out int w, out int h) is not { } shape) return null;
        var made = new Layer { Effect = e, X0 = x0, Y0 = y0, W = w, H = h, Shape = shape, Cast = _cast.AsSpan(0, castLength).ToArray(), Used = true };
        _layers.Add(made);
        Made++;
        return made;
    }

    /// <summary>One layer's shape, in its color at its opacity, over what is already under the ink.</summary>
    private void Lay(Layer layer)
    {
        var e = layer.Effect;
        int strength = (int)(Math.Clamp(e.Opacity, 0, 1) * 256 + 0.5);
        var under = _under;
        var shape = layer.Shape;
        for (int y = 0; y < layer.H; y++)
        {
            int at = y * layer.W, j = ((layer.Y0 + y) * _width + layer.X0) * 4;
            for (int x = 0; x < layer.W; x++, j += 4)
            {
                int a = (shape[at + x] * strength + 128) >> 8;
                if (a <= 0) continue;
                int keep = 255 - a;
                under[j] = (byte)Math.Min(255, InkEffectPixels.Div255(e.B * a) + InkEffectPixels.Div255(under[j] * keep));
                under[j + 1] = (byte)Math.Min(255, InkEffectPixels.Div255(e.G * a) + InkEffectPixels.Div255(under[j + 1] * keep));
                under[j + 2] = (byte)Math.Min(255, InkEffectPixels.Div255(e.R * a) + InkEffectPixels.Div255(under[j + 2] * keep));
                under[j + 3] = (byte)Math.Min(255, a + InkEffectPixels.Div255(under[j + 3] * keep));
            }
        }
    }

    /// <summary>The ink's alpha inside <paramref name="source"/> (the part of it in the bitmap) into the scratch; how many bytes.</summary>
    private int Cast(PxRect source)
    {
        int left = Math.Max(0, source.X), top = Math.Max(0, source.Y);
        int right = (int)Math.Min(_width, (long)source.Right), bottom = (int)Math.Min(_height, (long)source.Bottom);
        if (right <= left || bottom <= top) return 0;
        int w = right - left, length = w * (bottom - top);
        if (_cast.Length < length) _cast = new byte[length];
        for (int y = top, at = 0; y < bottom; y++, at += w)
            _ink.AsSpan(y * _width + left, w).CopyTo(_cast.AsSpan(at, w));
        return length;
    }
}
