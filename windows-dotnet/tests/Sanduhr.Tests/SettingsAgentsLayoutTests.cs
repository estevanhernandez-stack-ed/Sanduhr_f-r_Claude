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
    public void Claude_Usage_is_titled_Usage_and_keeps_its_id()
    {
        Assert.Equal("Usage", SettingsNames.PageTitle(SettingsPage.ClaudeUsage));
        Assert.Equal("Usage settings…", SettingsNames.LinkTitle(SettingsPage.ClaudeUsage));
        Assert.Equal("claudeusage", SettingsIndex.PageId(SettingsPage.ClaudeUsage));
        Assert.Equal(new SettingsLink(SettingsPage.ClaudeUsage, SettingsIndex.MeterHistory), SettingsIndex.ParseLink("ClaudeUsage#meters"));
        Assert.Equal(["Claude Usage"], SettingsNames.RetiredNames("Open Settings, Claude Usage"));
    }

    [Theory]
    [InlineData("usage")]
    [InlineData("claude usage")]
    public void The_old_and_new_title_find_the_Usage_page(string query)
    {
        Assert.Equal(SettingsPage.ClaudeUsage, SettingsIndex.Search(query)[0].Entry.Page);
    }

    [Fact]
    public void No_group_heading_is_the_title_of_a_page_in_it()
    {
        // "Widget" is the one deliberate repeat: its first page is the widget itself (SettingsIndex.ShowsTheWidget), and it predates this spec.
        foreach (var group in SettingsNames.Sidebar.Where(g => g.Title is not null and not "Widget"))
            Assert.DoesNotContain(group.Pages, p => SettingsNames.PageTitle(p) == group.Title);
    }

    [Fact]
    public void The_renamed_names_are_the_specs()
    {
        Assert.Equal("Agent glow", SettingsNames.DeskGlow);
        Assert.Equal("Agent glow", SettingsNames.DeskPieceName("glow"));
        Assert.Equal("What agents can change", SettingsNames.WhatClaudeCanChange);
        Assert.Equal("What Sanduhr sends off this PC, and what agents can change on it.", SettingsNames.PrivacyLine);
        Assert.Equal("The switches below say Claude. They cover any agent that uses Sanduhr's MCP server, and each needs it installed.",
            SettingsNames.AgentsIntro);
        Assert.Equal(["Claude Code glow"], SettingsNames.RetiredNames("the Claude Code glow"));
        Assert.Equal(["What Claude can change"], SettingsNames.RetiredNames("What Claude can change"));
    }

    [Fact]
    public void Sources_names_every_source_it_reads_from_logs()
    {
        Assert.Equal("The AI agents Sanduhr tracks. Codex and Antigravity are read from their own logs on this PC; nothing is sent anywhere.",
            SettingsNames.SourcesIntro);
        foreach (var source in AgentSources.All.Where(s => s != AgentSources.Claude).Concat(AgentSources.ActivityOnly))
            Assert.Contains(AgentSources.Name(source), SettingsNames.SourcesIntro);
        Assert.Equal(SettingsNames.SourcesTitle, SettingsIndex.Find(SettingsPage.UsageSources, SettingsIndex.SourcesList)!.Title);
    }

    [Theory]
    [InlineData("codex", SettingsPage.UsageSources)]
    [InlineData("antigravity", SettingsPage.UsageSources)]
    [InlineData("activity only", SettingsPage.UsageSources)]
    [InlineData("limit alerts", SettingsPage.Alerts)]
    [InlineData("limit warnings", SettingsPage.Alerts)]
    [InlineData("alerts", SettingsPage.Alerts)]
    [InlineData("notifications", SettingsPage.Notifications)]
    [InlineData("agent notifications", SettingsPage.Notifications)]
    [InlineData("agents", SettingsPage.Privacy)]
    [InlineData("what Claude can change", SettingsPage.Privacy)]
    public void Words_land_on_the_page_that_owns_them(string query, SettingsPage page)
    {
        Assert.Equal(page, SettingsIndex.Search(query)[0].Entry.Page);
    }

    [Fact]
    public void Where_the_glow_shows_is_on_Notifications_and_the_hook_has_its_own_section()
    {
        Assert.Equal(SettingsNames.GlowWhere, SettingsIndex.Find(SettingsPage.Notifications, SettingsIndex.GlowWhere)!.Title);
        Assert.Null(SettingsIndex.Find(SettingsPage.ClaudeCode, SettingsIndex.GlowWhere));
        Assert.Null(SettingsIndex.Find(SettingsPage.ClaudeCode, SettingsIndex.Glow));
        Assert.Equal(SettingsNames.ClaudeCodeGlowHook, SettingsIndex.Find(SettingsPage.ClaudeCode, SettingsIndex.Hook)!.Title);
        Assert.Equal([SettingsIndex.NotifyAgents, SettingsIndex.NotifyShow, SettingsIndex.GlowWhere, SettingsIndex.NotifyWhen],
            SettingsIndex.EntriesOn(SettingsPage.Notifications).Select(e => e.Anchor));
        Assert.Equal(SettingsPage.Notifications, SettingsNames.DeskPiecePage("glow"));
    }

    [Theory]
    [InlineData("claudecode#glow-where", SettingsPage.Notifications, "glow-where")]
    [InlineData("ClaudeCode#Glow-Where", SettingsPage.Notifications, "glow-where")]
    [InlineData("claudecode#glow", SettingsPage.Notifications, "notify-show")]
    [InlineData("notifications#glow-where", SettingsPage.Notifications, "glow-where")]
    [InlineData("claudecode#hook", SettingsPage.ClaudeCode, "hook")]
    public void Old_glow_links_land_on_their_new_homes(string link, SettingsPage page, string anchor)
    {
        Assert.Equal(new SettingsLink(page, anchor), SettingsIndex.ParseLink(link));
    }

    [Theory]
    [InlineData("where the glow shows", SettingsPage.Notifications, "glow-where")]
    [InlineData("agent glow", SettingsPage.Notifications, "glow-where")]
    [InlineData("edge light", SettingsPage.Notifications, "glow-where")]
    [InlineData("glow hook", SettingsPage.ClaudeCode, "hook")]
    [InlineData("hook", SettingsPage.ClaudeCode, "hook")]
    public void Glow_and_hook_words_land_on_their_sections(string query, SettingsPage page, string anchor)
    {
        var top = SettingsIndex.Search(query)[0].Entry;
        Assert.Equal((page, anchor), (top.Page, top.Anchor));
    }

    [Fact]
    public void Bare_glow_lists_both_glows()
    {
        var hits = SettingsIndex.Search("glow").Select(h => (h.Entry.Page, h.Entry.Anchor)).ToList();
        Assert.Contains((SettingsPage.Notifications, (string?)SettingsIndex.GlowWhere), hits);
        Assert.Contains(hits, h => h.Page == SettingsPage.DeskLook);
    }

    [Fact]
    public void Settings_still_opens_on_General()
    {
        Assert.Equal(SettingsPage.General, SettingsNames.Pages[0]);
    }
}
