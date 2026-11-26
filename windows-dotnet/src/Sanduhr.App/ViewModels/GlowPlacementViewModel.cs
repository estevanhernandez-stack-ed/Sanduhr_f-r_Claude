using System.IO;
using CommunityToolkit.Mvvm.ComponentModel;
using Sanduhr.App.Services;
using Sanduhr.Core;

namespace Sanduhr.App.ViewModels;

/// <summary>
/// Settings, Notifications, Where the glow shows (5.0 spec 6; on the Claude Code page until then): the target, and for a screen edge
/// its side and monitor. Every change saves "claude_code_glow" at once and tells the running glow.
/// </summary>
public sealed partial class GlowPlacementViewModel : ObservableObject
{
    public sealed record TargetChoice(GlowTargetKind Kind, string Name) { public override string ToString() => Name; }
    public sealed record SideChoice(GlowEdgeSide Side, string Name) { public override string ToString() => Name; }
    public sealed record MonitorChoice(string? Device, string Name) { public override string ToString() => Name; }

    /// <summary>The offered targets, the Desk's spot last (spec 7.3).</summary>
    public static IReadOnlyList<TargetChoice> Targets { get; } =
    [
        new(GlowTargetKind.Window, "At the top of the window you're working in"),
        new(GlowTargetKind.Edge, "Along an edge of a screen"),
        new(GlowTargetKind.Widget, "Only flash Sanduhr in the taskbar"),
        new(GlowTargetKind.Desk, "On a spot on the Desk"),
    ];

    public static IReadOnlyList<SideChoice> Sides { get; } =
        [new(GlowEdgeSide.Top, "Top"), new(GlowEdgeSide.Bottom, "Bottom"), new(GlowEdgeSide.Left, "Left"), new(GlowEdgeSide.Right, "Right")];

    private readonly SettingsStore _store;
    private bool _loading;

    /// <summary>The target as saved. Each control replaces only its own member, so a value the page can't show (a monitor that is
    /// unplugged) survives a change to the others.</summary>
    private GlowTargetSettings _saved = GlowTargetSettings.Default;

    internal GlowPlacementViewModel(SettingsStore store)
    {
        _store = store;
        Reload();
    }

    [ObservableProperty] private TargetChoice _target = Targets[0];
    [ObservableProperty] private SideChoice _side = Sides[0];
    [ObservableProperty] private IReadOnlyList<MonitorChoice> _monitors = [new(null, "Main monitor")];
    [ObservableProperty] private MonitorChoice? _monitor;

    public bool OnEdge => Target.Kind == GlowTargetKind.Edge;

    /// <summary>The Desk is the chosen target: the caption under the list says when it shows there.</summary>
    public bool OnDesk => Target.Kind == GlowTargetKind.Desk;

    /// <summary>Set by App: tells the glow service to read where the glow lands again.</summary>
    public Action? GlowReload { get; set; }

    /// <summary>Asks the running Desk to read its settings again (App sets it); the glow's spot was just placed.</summary>
    public Action? DeskReload { get; set; }

    /// <summary>Reads the saved target again without saving or telling anyone (Settings does this on each visit).</summary>
    public void Reload()
    {
        _loading = true;
        try
        {
            var target = _saved = _store.LoadGlowTarget();
            Target = Targets.First(c => c.Kind == target.Kind);
            Side = Sides.First(c => c.Side == target.Side);
            Monitors = MonitorChoices();
            Monitor = Monitors.FirstOrDefault(m => string.Equals(m.Device, target.Monitor, StringComparison.OrdinalIgnoreCase)) ?? Monitors[0];
        }
        finally { _loading = false; }
    }

    private static IReadOnlyList<MonitorChoice> MonitorChoices()
    {
        var list = new List<MonitorChoice> { new(null, "Main monitor") };
        try
        {
            int n = 1;
            foreach (var m in Sanduhr.App.Interop.DeskNative.Monitors())
                list.Add(new(m.Device, $"Monitor {n++}{(m.Primary ? " (main)" : "")}, {m.Bounds.Width}x{m.Bounds.Height}"));
        }
        catch (Exception e) when (e is DllNotFoundException or EntryPointNotFoundException) { }
        return list;
    }

    partial void OnTargetChanged(TargetChoice value)
    {
        OnPropertyChanged(nameof(OnEdge));
        OnPropertyChanged(nameof(OnDesk));
        Save(_saved with { Kind = value.Kind });
        if (!_loading && value.Kind == GlowTargetKind.Desk) PlaceSpot();
    }

    partial void OnSideChanged(SideChoice value) => Save(_saved with { Side = value.Side });
    partial void OnMonitorChanged(MonitorChoice? value) => Save(_saved with { Monitor = value?.Device });

    /// <summary>Choosing the Desk places the glow's spot at its default place (DeskArrangement.DefaultPlaceFor) when it is not placed
    /// yet, then asks the Desk to draw it (spec 7.3). A spot already placed stays where it is.</summary>
    private void PlaceSpot()
    {
        try
        {
            var desk = _store.LoadDesk();
            var layout = new DeskArrangement(desk.Layout);
            if (layout.PlaceAtDefault("glow") is null) return;
            _store.SaveDesk((desk with { Layout = layout.Layout }).Normalized());
            DeskReload?.Invoke();
            GlowReload?.Invoke();
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            // The target is saved; the spot can be placed from Settings, Desk.
        }
    }

    private void Save(GlowTargetSettings next)
    {
        if (_loading || next == _saved) return;
        _saved = next;
        _store.SaveGlowTarget(next);
        GlowReload?.Invoke();
    }
}
