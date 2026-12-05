using Sanduhr.Core;
using Xunit;

namespace Sanduhr.Tests;

/// <summary>The shadow, the one-color glow and the plate as the under-icons host draws them into an island's captured pixels, on a PC
/// whose bitmap renderer draws no effects (Arm). Premultiplied BGRA throughout.</summary>
public class InkEffectPixelsTests
{
    private const int W = 100, H = 100;
    private static readonly PxRect Square = new(40, 40, 20, 20);

    /// <summary>A clear bitmap with opaque white ink in each of <paramref name="rects"/>.</summary>
    private static byte[] Ink(params PxRect[] rects)
    {
        var px = new byte[W * H * 4];
        foreach (var r in rects)
            for (int y = r.Y; y < r.Bottom; y++)
                for (int x = r.X; x < r.Right; x++)
                    px.AsSpan((y * W + x) * 4, 4).Fill(255);
        return px;
    }

    private static (int B, int G, int R, int A) At(byte[] px, int x, int y)
    {
        int i = (y * W + x) * 4;
        return (px[i], px[i + 1], px[i + 2], px[i + 3]);
    }

    private static InkEffect Shadow(PxRect source, double radius = 9, int dx = 0, int dy = 0, double opacity = 1) =>
        new(InkEffectKind.Shadow, source, radius, dx, dy, 255, 0, 0, opacity);

    [Fact]
    public void No_effects_leave_the_pixels_alone()
    {
        var px = Ink(Square);
        var before = px.ToArray();

        InkEffectPixels.Apply(px, W, H, []);

        Assert.Equal(before, px);
    }

    [Fact]
    public void A_shadow_spills_past_the_ink_in_its_color_and_fades_out_within_its_radius()
    {
        var px = Ink(Square);

        InkEffectPixels.Apply(px, W, H, [Shadow(Square)]);

        var near = At(px, 37, 50);   // 3 px left of the ink
        Assert.InRange(near.A, 20, 200);
        Assert.Equal(near.A, near.R);   // premultiplied red: the red is the alpha
        Assert.Equal(0, near.G);
        Assert.Equal(0, near.B);
        var far = At(px, 33, 50);   // 7 px left: fainter
        Assert.InRange(far.A, 1, near.A - 1);
        Assert.Equal(0, At(px, 40 - InkEffectPixels.Reach(Shadow(Square)) - 1, 50).A);   // past the reach: nothing
        Assert.Equal((255, 255, 255, 255), At(px, 50, 50));   // the ink itself is on top, unchanged
    }

    [Fact]
    public void A_shadow_is_as_strong_as_its_opacity_says()
    {
        var full = Ink(Square);
        var half = Ink(Square);

        InkEffectPixels.Apply(full, W, H, [Shadow(Square, opacity: 1)]);
        InkEffectPixels.Apply(half, W, H, [Shadow(Square, opacity: 0.5)]);

        int a = At(full, 38, 50).A, b = At(half, 38, 50).A;
        Assert.InRange(b, a / 2 - 2, a / 2 + 2);
    }

    [Fact]
    public void An_offset_moves_the_shadow()
    {
        var px = Ink(Square);

        InkEffectPixels.Apply(px, W, H, [Shadow(Square, radius: 3, dy: 4)]);

        Assert.True(At(px, 50, 62).A > 200, "3 px under the ink lies inside the shadow moved down by 4");
        Assert.Equal(0, At(px, 50, 37).A);   // above the ink the shadow has moved away
    }

    [Fact]
    public void A_radius_of_zero_is_a_hard_copy()
    {
        var px = Ink(Square);

        InkEffectPixels.Apply(px, W, H, [Shadow(Square, radius: 0, dx: 3)]);

        Assert.Equal((0, 0, 255, 255), At(px, 61, 50));   // the copy shows right of the ink
        Assert.Equal(0, At(px, 63, 50).A);
        Assert.Equal(0, At(px, 39, 50).A);
    }

    [Fact]
    public void Only_the_ink_inside_the_source_casts_the_shadow()
    {
        var other = new PxRect(10, 10, 10, 10);
        var px = Ink(Square, other);

        InkEffectPixels.Apply(px, W, H, [Shadow(Square)]);

        Assert.Equal(0, At(px, 8, 15).A);   // beside the other piece: no shadow, it is not this effect's piece
        Assert.True(At(px, 38, 50).A > 0);
    }

    [Fact]
    public void A_second_effect_reads_the_ink_not_the_first_effects_shadow()
    {
        var once = Ink(Square);
        var twice = Ink(Square);
        var e = Shadow(Square, opacity: 0.5);

        InkEffectPixels.Apply(once, W, H, [e]);
        InkEffectPixels.Apply(twice, W, H, [e, e]);

        int edge = 40 - InkEffectPixels.Reach(e) - 1;
        Assert.Equal(0, At(twice, edge, 50).A);   // no wider: a shadow of a shadow would reach further
        Assert.True(At(twice, 38, 50).A > At(once, 38, 50).A);   // two layers, one over the other
    }

    [Fact]
    public void A_plate_is_a_soft_rounded_box_under_the_ink()
    {
        var px = Ink(Square);
        var plate = new InkEffect(InkEffectKind.Plate, new PxRect(20, 20, 60, 60), 4, 0, 0, 0, 0, 0, 0.3, Corner: 18);

        InkEffectPixels.Apply(px, W, H, [plate]);

        Assert.InRange(At(px, 30, 50).A, 75, 78);   // inside: black at 30%
        Assert.Equal(0, At(px, 30, 50).R);
        Assert.InRange(At(px, 20, 50).A, 20, 60);   // on the edge: about half way through the fade
        Assert.InRange(At(px, 18, 50).A, 1, 30);   // just outside: the blur's tail
        Assert.Equal(0, At(px, 14, 50).A);
        Assert.True(At(px, 22, 22).A < 10, "the corner is rounded away");
        Assert.Equal((255, 255, 255, 255), At(px, 50, 50));   // the ink is on top
    }

    [Fact]
    public void A_plate_goes_under_a_shadow_whatever_the_order()
    {
        var plate = new InkEffect(InkEffectKind.Plate, new PxRect(20, 20, 60, 60), 0, 0, 0, 0, 255, 0, 1);
        var a = Ink(Square);
        var b = Ink(Square);

        InkEffectPixels.Apply(a, W, H, [plate, Shadow(Square, radius: 0, dx: 5)]);
        InkEffectPixels.Apply(b, W, H, [Shadow(Square, radius: 0, dx: 5), plate]);

        Assert.Equal((0, 0, 255, 255), At(a, 62, 50));   // the red shadow, over the green plate
        Assert.Equal(a, b);
    }

    [Fact]
    public void Ink_that_is_part_clear_lets_the_layer_show_through()
    {
        var px = Ink();
        px.AsSpan((50 * W + 50) * 4, 4).Fill(128);   // one half-clear white pixel
        var plate = new InkEffect(InkEffectKind.Plate, new PxRect(20, 20, 60, 60), 0, 0, 0, 0, 0, 255, 1);

        InkEffectPixels.Apply(px, W, H, [plate]);

        var p = At(px, 50, 50);
        Assert.Equal(255, p.A);
        Assert.Equal(255, p.B);
        Assert.InRange(p.R, 127, 129);   // the white ink's red, with no red from the blue plate
    }

    [Fact]
    public void An_effect_at_the_bitmaps_edge_is_cut_off_not_an_error()
    {
        var corner = new PxRect(0, 0, 10, 10);
        var px = Ink(corner);

        InkEffectPixels.Apply(px, W, H, [Shadow(corner, dx: -4, dy: -4), Shadow(new PxRect(95, 95, 20, 20)), Shadow(new PxRect(-50, -50, 10, 10))]);

        Assert.True(At(px, 12, 5).A > 0);
        Assert.Equal((255, 255, 255, 255), At(px, 5, 5));
    }

    // ---- the painter: shapes kept between frames ----

    private static readonly PxRect Other = new(10, 70, 12, 12);

    private static byte[] Fresh(byte[] ink, params InkEffect[] effects)
    {
        var px = ink.ToArray();
        InkEffectPixels.Apply(px, W, H, effects);
        return px;
    }

    [Fact]
    public void A_frame_that_did_not_change_is_drawn_from_kept_shapes()
    {
        var painter = new InkEffectPainter();
        InkEffect[] effects = [Shadow(Square), Shadow(Other, opacity: 0.5)];
        var first = Ink(Square, Other);
        painter.Apply(first, W, H, effects);
        Assert.Equal(2, painter.Made);

        var second = Ink(Square, Other);
        painter.Apply(second, W, H, effects);

        Assert.Equal(0, painter.Made);
        Assert.Equal(first, second);
    }

    [Fact]
    public void Only_the_piece_whose_ink_changed_is_drawn_again()
    {
        var painter = new InkEffectPainter();
        InkEffect[] effects = [Shadow(Square), Shadow(Other)];
        painter.Apply(Ink(Square, Other), W, H, effects);

        // The other piece loses a corner; and ink appears where no piece is.
        var changed = Ink(Square, Other);
        changed.AsSpan((70 * W + 10) * 4, 4).Clear();
        changed.AsSpan((5 * W + 90) * 4, 4).Fill(255);
        var px = changed.ToArray();
        painter.Apply(px, W, H, effects);

        Assert.Equal(1, painter.Made);
        Assert.Equal(Fresh(changed, effects), px);
    }

    [Fact]
    public void A_changed_effect_is_drawn_again_and_a_dropped_one_is_forgotten()
    {
        var painter = new InkEffectPainter();
        var ink = Ink(Square, Other);
        painter.Apply(ink.ToArray(), W, H, [Shadow(Square), Shadow(Other)]);

        var px = ink.ToArray();
        painter.Apply(px, W, H, [Shadow(Square, radius: 4)]);
        Assert.Equal(1, painter.Made);
        Assert.Equal(Fresh(ink, Shadow(Square, radius: 4)), px);

        px = ink.ToArray();
        painter.Apply(px, W, H, [Shadow(Square, radius: 4), Shadow(Other)]);
        Assert.Equal(1, painter.Made);   // the dropped one was not kept
        Assert.Equal(Fresh(ink, Shadow(Square, radius: 4), Shadow(Other)), px);
    }

    [Fact]
    public void A_plate_is_kept_whatever_the_ink_does()
    {
        var painter = new InkEffectPainter();
        var plate = new InkEffect(InkEffectKind.Plate, new PxRect(20, 20, 60, 60), 4, 0, 0, 0, 0, 0, 0.3, Corner: 18);
        painter.Apply(Ink(Square), W, H, [plate]);

        var moved = Ink(new PxRect(30, 30, 10, 10));
        var px = moved.ToArray();
        painter.Apply(px, W, H, [plate]);

        Assert.Equal(0, painter.Made);
        Assert.Equal(Fresh(moved, plate), px);
    }

    [Fact]
    public void A_bitmap_of_another_size_starts_over_and_no_effects_draw_nothing()
    {
        var painter = new InkEffectPainter();
        painter.Apply(Ink(Square), W, H, [Shadow(Square)]);

        var small = new byte[50 * 50 * 4];
        small.AsSpan((25 * 50 + 25) * 4, 4).Fill(255);
        var expected = small.ToArray();
        InkEffectPixels.Apply(expected, 50, 50, [Shadow(new PxRect(20, 20, 10, 10))]);
        painter.Apply(small, 50, 50, [Shadow(new PxRect(20, 20, 10, 10))]);
        Assert.Equal(1, painter.Made);
        Assert.Equal(expected, small);

        var px = Ink(Square);
        painter.Apply(px, W, H, []);
        Assert.Equal(0, painter.Made);
        Assert.Equal(Ink(Square), px);
    }

    [Fact]
    public void The_same_effect_twice_is_two_layers_both_kept()
    {
        var painter = new InkEffectPainter();
        var e = Shadow(Square, opacity: 0.5);
        var first = Ink(Square);
        painter.Apply(first, W, H, [e, e]);
        Assert.Equal(2, painter.Made);

        var second = Ink(Square);
        painter.Apply(second, W, H, [e, e]);
        Assert.Equal(0, painter.Made);
        Assert.Equal(first, second);
    }

    [Theory]
    [InlineData(0, 0, 0, 0)]
    [InlineData(-3, 0, 0, 0)]
    [InlineData(double.NaN, 0, 0, 0)]
    [InlineData(1, 0, 0, 1)]   // any radius softens the edge
    [InlineData(4, 1, 1, 1)]   // the plate
    [InlineData(8, 2, 2, 3)]   // the ink's shadow
    [InlineData(22, 7, 7, 7)]   // the glow at full strength
    public void The_boxes_for_a_blur_radius(double radius, int a, int b, int c) => Assert.Equal([a, b, c], InkEffectPixels.Boxes(radius));

    [Theory]
    [InlineData(4)]
    [InlineData(8)]
    [InlineData(13)]
    [InlineData(22)]
    [InlineData(66)]
    public void The_boxes_spread_like_a_gaussian_a_third_of_the_radius_wide(double radius)
    {
        // A box 2b+1 wide has a variance of ((2b+1)^2 - 1) / 12; variances add.
        double variance = InkEffectPixels.Boxes(radius).Sum(b => ((2 * b + 1) * (2 * b + 1) - 1) / 12.0);
        Assert.InRange(Math.Sqrt(variance) / (radius / 3), 0.85, 1.15);
    }
}
