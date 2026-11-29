using System.IO;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using Sanduhr.App.Controls;
using Sanduhr.App.Services;
using Sanduhr.App.ViewModels;
using Sanduhr.App.Views;
using Sanduhr.Core;
using Xunit;

namespace Sanduhr.App.Tests;

/// <summary>5.0 spec 6, section 6: what a UI Automation client, a screen reader or an agent, can find and do.</summary>
[Collection("SettingsWindow")]
public sealed class ModalAutomationTests : AppWindowFixture
{
    /// <summary>A widget over scratch folders with a vault whose active agents the test sets.</summary>
    private (WidgetViewModel Widget, VaultService Vault, List<string> Active) WidgetWithVault()
    {
        var (widget, _) = ScratchWidget("Personal");
        var vault = new VaultService(new SettingsStore(ScratchPaths()), new CcLogReader(Profile, () => []));
        var active = new List<string>();
        vault.ActiveAgents = () => [.. active.Select(a => (IAgentBurnSource)new NamedAgent(a))];
        widget.AttachVaultService(vault);
        return (widget, vault, active);
    }

    [Fact]
    public void The_archive_list_follows_a_source_switched_on_and_off() => AppHost.Run(() =>
    {
        var (widget, _, active) = WidgetWithVault();
        var overview = new LocalCcViewModel(widget, true, _ => { });
        Assert.DoesNotContain(overview.Roots, r => r.Name == AgentSources.Codex);

        for (int round = 0; round < 3; round++)
        {
            active.Add(AgentSources.Codex);
            overview.ReloadRoots();
            Assert.Single(overview.Roots, r => r.Name == AgentSources.Codex);

            active.Clear();
            overview.ReloadRoots();
            Assert.DoesNotContain(overview.Roots, r => r.Name == AgentSources.Codex);
        }
    });

    [Fact]
    public void A_Sources_switch_tells_whoever_listens() => AppHost.Run(() =>
    {
        var store = new SettingsStore(ScratchPaths());
        int switched = 0;
        var sources = new SourcesViewModel(store, () => true, _ => { }, () => ["codex-home"], () => true, _ => { })
        {
            SourceSwitched = () => switched++,
        };

        sources.SetOn(AgentSources.Codex, true);
        Assert.Equal(1, switched);
        sources.SetOn(AgentSources.Codex, false);
        Assert.Equal(2, switched);
        sources.SetActivityOn(AgentSources.Antigravity, true);
        Assert.Equal(3, switched);
        sources.SetActivityOn(AgentSources.Antigravity, false);
        Assert.Equal(4, switched);
    });

    /// <summary>Modal windows are recorded, not shown, and answered with <paramref name="answer"/>.</summary>
    private static List<Window> Recorded(bool? answer = false)
    {
        var seen = new List<Window>();
        Modal.Opener = w => { seen.Add(w); return answer; };
        return seen;
    }

    private static Button ButtonOf(Window dialog, string id) => Assert.IsType<Button>(dialog.FindName(id));

    private static string NameOf(UIElement element) => UIElementAutomationPeer.CreatePeerForElement(element).GetName();

    /// <summary>The name a UI Automation client receives for a window. A window that was never shown has no handle, and its peer
    /// then reports an empty name; creating the handle (not showing the window, so nothing loads and no chime plays) is enough.</summary>
    private static string WindowNameOf(Window window)
    {
        _ = new System.Windows.Interop.WindowInteropHelper(window).EnsureHandle();
        return NameOf(window);
    }

    [Fact]
    public void A_question_is_named_for_what_it_asks_and_its_buttons_keep_their_ids() => AppHost.Run(() =>
    {
        var seen = Recorded();
        try
        {
            ThemedDialog.Show(null, "Stop archiving Codex?", "Its totals stay until you erase them.", MessageBoxButton.YesNo,
                ThemedDialogKind.Warning, playSound: false, primaryLabel: "Erase it", secondaryLabel: "Keep data");
            ThemedDialog.Show(null, "Export complete", "Saved.", playSound: false);
            ThemedDialog.ShowConfirm(null, "Shuffle the codenames?", "Every name changes.", "Shuffle", "Keep them");
            ThemedDialog.ShowChoice(null, "Follow the widget theme", "Where does the look go?", "Add it to Dusk", "Make a new theme");
            Assert.Equal(4, seen.Count);

            var two = seen[0];
            Assert.Equal("Stop archiving Codex?", two.Title);
            Assert.Equal(two.Title, WindowNameOf(two));   // what a client receives for the window
            Assert.Equal(two.Title, ((TextBlock)two.FindName("TitleText")).Text);   // the same text, so the same streamer mask
            Assert.Equal("Its totals stay until you erase them.", AutomationProperties.GetHelpText(two));
            Assert.Equal("Erase it", NameOf(ButtonOf(two, "PrimaryButton")));
            Assert.Equal("Keep data", NameOf(ButtonOf(two, "SecondaryButton")));
            Assert.Equal(Visibility.Collapsed, ButtonOf(two, "TertiaryButton").Visibility);
            foreach (var id in new[] { "PrimaryButton", "SecondaryButton", "TertiaryButton" })
                Assert.Equal(id, UIElementAutomationPeer.CreatePeerForElement(ButtonOf(two, id)).GetAutomationId());

            var one = seen[1];
            Assert.Equal("Export complete", one.Title);
            Assert.Equal(one.Title, WindowNameOf(one));
            Assert.Equal("OK", NameOf(ButtonOf(one, "PrimaryButton")));
            Assert.Equal(Visibility.Collapsed, ButtonOf(one, "SecondaryButton").Visibility);

            Assert.Equal("Shuffle the codenames?", seen[2].Title);
            Assert.Equal(seen[2].Title, WindowNameOf(seen[2]));
            Assert.Equal("Shuffle", NameOf(ButtonOf(seen[2], "PrimaryButton")));

            var three = seen[3];
            Assert.Equal("Follow the widget theme", three.Title);
            Assert.Equal(three.Title, WindowNameOf(three));
            Assert.Equal(Visibility.Visible, ButtonOf(three, "TertiaryButton").Visibility);
            Assert.All(new[] { "PrimaryButton", "SecondaryButton", "TertiaryButton" },
                id => Assert.False(string.IsNullOrWhiteSpace(NameOf(ButtonOf(three, id)))));
        }
        finally { Modal.Opener = null; foreach (var w in seen) w.Close(); }
    });

    /// <summary>A checkbox in a window, bound two ways to <paramref name="path"/> on <paramref name="source"/>, and its Toggle.</summary>
    private static (Window Host, CheckBox Box, IToggleProvider Toggle) BoundBox(object source, string path)
    {
        var box = new CheckBox();
        box.SetBinding(System.Windows.Controls.Primitives.ToggleButton.IsCheckedProperty,
            new System.Windows.Data.Binding(path) { Source = source, Mode = System.Windows.Data.BindingMode.TwoWay });
        var host = new Window { Content = box };
        OffScreen(host);
        host.Show();
        host.UpdateLayout();
        var toggle = (IToggleProvider)UIElementAutomationPeer.CreatePeerForElement(box).GetPattern(PatternInterface.Toggle);
        return (host, box, toggle);
    }

    [Fact]
    public void Unchecking_an_archive_folder_asks_after_the_toggle_has_returned() => AppHost.Run(() =>
    {
        var (widget, vault, _) = WidgetWithVault();
        var overview = new LocalCcViewModel(widget, true, _ => { });
        var row = new VaultRootToggleViewModel(overview, ".claude-qxwork", true);
        overview.Roots.Add(row);
        var seen = Recorded(answer: false);
        var (host, _, toggle) = BoundBox(row, nameof(VaultRootToggleViewModel.IsEnabled));
        try
        {
            toggle.Toggle();
            Assert.False(row.IsEnabled);
            Assert.False(vault.IsConsented(".claude-qxwork"));   // the archive stopped at once
            Assert.Empty(seen);                                   // nothing was asked inside the client's call

            Pump();
            var dialog = Assert.Single(seen);
            Assert.Equal(LocalCcViewModel.StopArchivingQuestion(".claude-qxwork"), dialog.Title);
            Assert.False(row.IsEnabled);                          // "Keep data" leaves the box unchecked
        }
        finally { host.Close(); Modal.Opener = null; }
    });

    [Fact]
    public void A_folder_checked_again_before_the_question_runs_is_not_asked_about() => AppHost.Run(() =>
    {
        var (widget, vault, _) = WidgetWithVault();
        var overview = new LocalCcViewModel(widget, true, _ => { });
        var row = new VaultRootToggleViewModel(overview, ".claude-qxwork", true);
        overview.Roots.Add(row);
        var seen = Recorded();
        try
        {
            row.IsEnabled = false;
            row.IsEnabled = true;
            Pump();
            Assert.Empty(seen);
            Assert.True(vault.IsConsented(".claude-qxwork"));
        }
        finally { Modal.Opener = null; }
    });

    [Fact]
    public void Follow_asks_where_the_look_goes_after_the_toggle_has_returned() => AppHost.Run(() =>
    {
        var (widget, _) = ScratchWidget("Personal");
        var svm = new SettingsViewModel(widget, () => Task.CompletedTask, _ => Task.CompletedTask);
        var match = svm.ThemeMatch;
        match.Follow = true;    // a built-in theme: a new theme of the person's own is made and followed, nothing asked
        match.Follow = false;   // the look stays; the widget's theme is still the person's own
        Assert.True(match.Service.FollowOnAsks);
        int asked = 0;
        match.Service.AskAddOrNew = _ => { asked++; return ThemeAddChoice.Cancel; };
        var (host, _, toggle) = BoundBox(match, nameof(ThemeMatchViewModel.Follow));
        try
        {
            toggle.Toggle();
            Assert.Equal(0, asked);

            Pump();
            Assert.Equal(1, asked);
            Assert.False(match.Follow);   // Cancel puts the switch back
        }
        finally { host.Close(); }
    });

    [Fact]
    public void An_edit_to_the_followed_look_asks_after_the_change_has_returned() => AppHost.Run(() =>
    {
        var (widget, _) = ScratchWidget("Personal");
        var svm = new SettingsViewModel(widget, () => Task.CompletedTask, _ => Task.CompletedTask);
        var match = svm.ThemeMatch;
        match.Follow = true;
        Assert.True(match.Follow);
        bool plate = match.Editor.Plate;
        int asked = 0;
        match.Service.AskWhere = (_, _) => { asked++; return ThemeEditChoice.Cancel; };
        var (host, _, toggle) = BoundBox(match.Editor, nameof(ThemeDeskEditorViewModel.Plate));
        try
        {
            toggle.Toggle();
            Assert.Equal(0, asked);

            Pump();
            Assert.Equal(1, asked);
            Assert.Equal(plate, match.Editor.Plate);   // Cancel puts the edited value back
        }
        finally { host.Close(); }
    });

    [Fact]
    public void Two_edits_back_to_back_ask_once_and_a_cancel_puts_both_back() => AppHost.Run(() =>
    {
        var (widget, _) = ScratchWidget("Personal");
        var svm = new SettingsViewModel(widget, () => Task.CompletedTask, _ => Task.CompletedTask);
        var match = svm.ThemeMatch;
        match.Follow = true;
        bool plate = match.Editor.Plate;
        string glow = match.Editor.Glow;
        int asked = 0;
        match.Service.AskWhere = (_, _) => { asked++; return ThemeEditChoice.Cancel; };

        match.Editor.Plate = !plate;
        match.Editor.Glow = "#112233";
        Assert.Equal(0, asked);

        Pump();
        Assert.Equal(1, asked);
        Assert.Equal(plate, match.Editor.Plate);
        Assert.Equal(glow, match.Editor.Glow);
    });

    private static void ToggledByAClient(ToggleButton control, Func<int> ran)
    {
        var host = new Window { Content = control };
        OffScreen(host);
        host.Show();
        try
        {
            host.UpdateLayout();
            var peer = UIElementAutomationPeer.CreatePeerForElement(control);
            var toggle = (IToggleProvider)peer.GetPattern(PatternInterface.Toggle);

            toggle.Toggle();
            Assert.Equal(0, ran());   // posted, like a button's Invoke: a question the command asks cannot hold the call
            Pump();
            Assert.Equal(1, ran());
            Assert.Equal(ToggleState.On, toggle.ToggleState);

            control.IsEnabled = false;
            Assert.Throws<ElementNotEnabledException>(() => toggle.Toggle());
            Pump();
            Assert.Equal(1, ran());

            // A click posted while the control was enabled does not run if the control was disabled before the queue drained.
            control.IsEnabled = true;
            toggle.Toggle();
            control.IsEnabled = false;
            Pump();
            Assert.Equal(1, ran());
        }
        finally { host.Close(); }
    }

    [Fact]
    public void Each_consent_dialog_is_named_for_its_own_question_to_a_client() => AppHost.Run(() =>
    {
        var one = new IntegrationConsentDialog(new ConsentSpec(
            "Put the usage meters in this folder's statusline?", "Intro.", "~/.claude-a", "Details.", "Install"));
        var two = new IntegrationConsentDialog(new ConsentSpec(
            "Let the glow hooks run in this folder?", "Intro.", "~/.claude-b", "Details.", "Install"));
        try
        {
            Assert.Equal("Put the usage meters in this folder's statusline?", WindowNameOf(one));
            Assert.Equal("Let the glow hooks run in this folder?", WindowNameOf(two));
            Assert.NotEqual(WindowNameOf(one), WindowNameOf(two));
        }
        finally { one.Close(); two.Close(); }
    });

    [Fact]
    public void A_Sources_switch_adds_the_agent_to_the_archive_list() => AppHost.Run(() =>
    {
        var (widget, _, active) = WidgetWithVault();
        var svm = new SettingsViewModel(widget, () => Task.CompletedTask, _ => Task.CompletedTask);
        Assert.DoesNotContain(svm.ClaudeCode.Overview.Roots, r => r.Name == AgentSources.Codex);

        active.Add(AgentSources.Codex);
        svm.Sources.SourceSwitched!.Invoke();

        Assert.Single(svm.ClaudeCode.Overview.Roots, r => r.Name == AgentSources.Codex);
    });

    [Fact]
    public void A_command_checkbox_runs_its_command_when_a_client_toggles_it() => AppHost.Run(() =>
    {
        int ran = 0;
        ToggledByAClient(new CommandCheckBox { Command = new CommunityToolkit.Mvvm.Input.RelayCommand(() => ran++) }, () => ran);
    });

    [Fact]
    public void A_command_toggle_button_runs_its_command_when_a_client_toggles_it() => AppHost.Run(() =>
    {
        int ran = 0;
        ToggledByAClient(new CommandToggleButton { Command = new CommunityToolkit.Mvvm.Input.RelayCommand(() => ran++) }, () => ran);
    });
}

/// <summary>An agent source that is named and reads nothing.</summary>
file sealed class NamedAgent(string agent) : IAgentBurnSource
{
    public string Agent => agent;
    public IReadOnlyList<AgentBurnFile> Discover() => [];
    public Stream Open(AgentBurnFile file) => Stream.Null;
    public IBurnLineParser NewParser(string? state) => new ClaudeLineParser();
}
