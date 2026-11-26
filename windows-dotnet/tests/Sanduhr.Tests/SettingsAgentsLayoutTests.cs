using Sanduhr.Core;

namespace Sanduhr.Tests;

/// <summary>5.0 spec 6: the sidebar grouped for a multi-agent app.</summary>
public sealed class SettingsAgentsLayoutTests
{
    [Fact]
    public void The_sidebar_has_an_Agents_group_and_no_Extend_group()
    {
        Assert.Equal(new string?[] { null, "Agents", "Pacing & usage", "Widget", "Desktop", "Help" },
            SettingsNames.Sidebar.Select(g => g.Title).ToArray());
        Assert.Equal([SettingsPage.General, SettingsPage.Privacy], SettingsNames.Sidebar[0].Pages);
        Assert.Equal([SettingsPage.UsageSources, SettingsPage.Accounts, SettingsPage.ClaudeCode, SettingsPage.Notifications],
            SettingsNames.Sidebar.Single(g => g.Title == "Agents").Pages);
        Assert.Equal([SettingsPage.ClaudeUsage, SettingsPage.Alerts, SettingsPage.Publish],
            SettingsNames.Sidebar.Single(g => g.Title == "Pacing & usage").Pages);
        Assert.Equal([SettingsPage.Widget, SettingsPage.Themes, SettingsPage.Mods],
            SettingsNames.Sidebar.Single(g => g.Title == "Widget").Pages);
        Assert.Equal([SettingsPage.About], SettingsNames.Sidebar.Single(g => g.Title == "Help").Pages);
    }

    [Fact]
    public void No_group_heading_is_the_title_of_a_page_in_it()
    {
        // "Widget" is the one deliberate repeat: its first page is the widget itself (SettingsIndex.ShowsTheWidget), and it predates this spec.
        foreach (var group in SettingsNames.Sidebar.Where(g => g.Title is not null and not "Widget"))
            Assert.DoesNotContain(group.Pages, p => SettingsNames.PageTitle(p) == group.Title);
    }

    [Fact]
    public void Settings_still_opens_on_General()
    {
        Assert.Equal(SettingsPage.General, SettingsNames.Pages[0]);
    }
}
