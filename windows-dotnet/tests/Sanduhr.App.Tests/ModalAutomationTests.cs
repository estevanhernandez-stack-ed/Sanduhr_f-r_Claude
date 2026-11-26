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
}

/// <summary>An agent source that is named and reads nothing.</summary>
file sealed class NamedAgent(string agent) : IAgentBurnSource
{
    public string Agent => agent;
    public IReadOnlyList<AgentBurnFile> Discover() => [];
    public Stream Open(AgentBurnFile file) => Stream.Null;
    public IBurnLineParser NewParser(string? state) => new ClaudeLineParser();
}
