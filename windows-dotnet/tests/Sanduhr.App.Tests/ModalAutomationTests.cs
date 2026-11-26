using System.IO;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls;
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
            Assert.Equal(two.Title, ((TextBlock)two.FindName("TitleText")).Text);   // the same text, so the same streamer mask
            Assert.Equal("Its totals stay until you erase them.", AutomationProperties.GetHelpText(two));
            Assert.Equal("Erase it", NameOf(ButtonOf(two, "PrimaryButton")));
            Assert.Equal("Keep data", NameOf(ButtonOf(two, "SecondaryButton")));
            Assert.Equal(Visibility.Collapsed, ButtonOf(two, "TertiaryButton").Visibility);
            foreach (var id in new[] { "PrimaryButton", "SecondaryButton", "TertiaryButton" })
                Assert.Equal(id, UIElementAutomationPeer.CreatePeerForElement(ButtonOf(two, id)).GetAutomationId());

            var one = seen[1];
            Assert.Equal("Export complete", one.Title);
            Assert.Equal("OK", NameOf(ButtonOf(one, "PrimaryButton")));
            Assert.Equal(Visibility.Collapsed, ButtonOf(one, "SecondaryButton").Visibility);

            Assert.Equal("Shuffle the codenames?", seen[2].Title);
            Assert.Equal("Shuffle", NameOf(ButtonOf(seen[2], "PrimaryButton")));

            var three = seen[3];
            Assert.Equal("Follow the widget theme", three.Title);
            Assert.Equal(Visibility.Visible, ButtonOf(three, "TertiaryButton").Visibility);
            Assert.All(new[] { "PrimaryButton", "SecondaryButton", "TertiaryButton" },
                id => Assert.False(string.IsNullOrWhiteSpace(NameOf(ButtonOf(three, id)))));
        }
        finally { Modal.Opener = null; }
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
