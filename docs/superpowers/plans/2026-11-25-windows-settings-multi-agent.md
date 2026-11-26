# Settings for a multi-agent app (5.0 spec 6) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Regroup the Windows Settings sidebar for a multi-agent app, move the glow's placement to Notifications, and make every window, question and switch usable through UI Automation.

**Architecture:** Names, groups, anchors and aliases live in `Sanduhr.Core` (`SettingsNames`, `SettingsIndex`) and the App reads them, so most of the regroup is table edits plus the tests that pin the tables. The glow's placement becomes its own view model owned by the Notifications page. Modal windows go through one static helper, `Modal`, which also posts a question until after the value change that raised it has returned.

**Tech Stack:** .NET 10, WPF, CommunityToolkit.Mvvm, xUnit (three test projects), Python 3 for two one-off rewrite scripts.

**Spec:** `docs/superpowers/specs/2026-11-24-windows-settings-multi-agent-design.md`

## Global Constraints

- Work on branch `feat/windows-5-0-settings-agents` (cut from `feat/windows-5-0-desk-looks`). Never commit to `main`. Do not push, open a PR or merge: those are the owner's.
- Windows code only: everything under `windows-dotnet/` plus the docs this plan names. Never edit `mac/` or `vscode/`. Never touch `docs/appcast.xml`.
- `windows-dotnet/src/Sanduhr.Mcp/Sanduhr.Mcp.csproj`, `TrustBoundaryTests` and `src/Sanduhr.App/Updates/UpdateChecker.cs` do not change.
- CRLF working tree, LF index: never `sed -i` a tracked file. Edit with the Edit tool, or a Python rewrite that reads and writes with `newline=""` and keeps the file's own line endings.
- **Never launch a locally built Sanduhr on this PC** (it shares data folders with the installed app). Running the test projects is fine. Never stop a running `Sanduhr.exe`.
- Stage files by name. Never `git add .` or `git add docs`: the untracked `.playwright-mcp/` and `dist/` at the repo root are the owner's.
- Commit messages end with `Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>`.
- Nothing committed names a home path, an employer or a person.
- Display names only: the piece key `glow`, the `claude_code_glow` settings keys, the design field `glow`, the `SettingsPage` enum members and the page id `claudeusage` do not change.
- Names: the group headings are exactly `Agents` and `Pacing & usage`; the page title is exactly `Usage`; the Desk piece is exactly `Agent glow`; the Privacy heading is exactly `What agents can change`.
- All commands run from `windows-dotnet/`. Test projects: `tests/Sanduhr.Tests` (Core), `tests/Sanduhr.Mcp.Tests`, `tests/Sanduhr.App.Tests`.
- A task is verified by its own filtered tests. The branch is verified (Task 11) by all three `dotnet test` runs **and** `dotnet build Sanduhr.slnx --nologo -m:1`, the only step that builds `tools/`.
- The App suite is intermittent in tests this branch does not touch (`StreamerPrivacyTests.Shuffle_asks_first_and_cancel_changes_nothing`, `CodexUsageServiceTests.After_reset_a_callback_does_no_io`, one `McpLaunchProbeTests` test, `ShellFilesTests.Thumbnail_gives_a_frozen_image_for_a_text_file`). Rerun one of those once before treating it as yours.

## Review Focus

1. **A link written before 5.0.** `--settings claudecode#glow-where`, `claudecode#glow` and `claudeusage` typed at a terminal, in any letter case, land on the new homes. Tests: Task 4, Step 2.
2. **A source switched on and off repeatedly with Settings open.** The archive list shows the agent's row exactly once each time, never twice and never stale. Test: Task 5, Step 1.
3. **A question whose reason is gone by the time it opens.** The archive box is unchecked and checked again before the posted question runs; no question is asked. Test: Task 8, Step 1.
4. **A client that toggles a disabled switch.** A command switch that is disabled refuses the toggle with `ElementNotEnabledException` and runs nothing. Test: Task 9, Step 1.
5. **Streamer mode on while a question is asked.** The dialog's window name is the same masked text as its visible title, never the real folder name. Test: Task 7, Step 1.

## File Structure

| File | Responsibility |
|---|---|
| `src/Sanduhr.Core/SettingsNames.cs` (modify) | The sidebar groups, page titles, renamed names, the retired table |
| `src/Sanduhr.Core/SettingsIndex.cs` (modify) | Anchors, search words, aliases, the new `hook` anchor |
| `src/Sanduhr.App/ViewModels/GlowPlacementViewModel.cs` (create) | Where the glow shows: target, edge, monitor, the Desk spot. Moved out of `ClaudeCodeViewModel` |
| `src/Sanduhr.App/Views/Modal.cs` (create) | The one door for modal windows and pickers, and `AfterChange` |
| `src/Sanduhr.App/Controls/CommandCheckBox.cs`, `CommandToggleButton.cs` (create) | A checkbox and a toggle button whose UI Automation Toggle clicks them |
| `tests/Sanduhr.Tests/SettingsAgentsLayoutTests.cs` (create) | The new sidebar, the group guard, the aliases, the search table |
| `tests/Sanduhr.Tests/AppAutomationScanTests.cs` (create) | Source guards: one modal door, every window named, no command on a plain checkbox |
| `tests/Sanduhr.App.Tests/ModalAutomationTests.cs` (create) | Dialog names, deferred questions, command switches through UI Automation |

---

### Task 1: The sidebar

**Files:**
- Modify: `src/Sanduhr.Core/SettingsNames.cs:37-50`
- Modify: `src/Sanduhr.App/Views/SettingsWindow.xaml` (the order of the page blocks, by script)
- Create: `tests/Sanduhr.Tests/SettingsAgentsLayoutTests.cs`
- Modify: `tests/Sanduhr.Tests/SettingsNamesTests.cs:185-187`, `SettingsModsIndexTests.cs:68`, `SettingsIndexTests.cs:203`, `SettingsSourcesPageTests.cs:6-12`, `SettingsSlice6IndexTests.cs:38-40`, `SettingsSlice5IndexTests.cs:147`, `tests/Sanduhr.App.Tests/SourcesPageTests.cs:487`

**Interfaces:**
- Produces: `SettingsNames.Sidebar` with groups `null`, `"Agents"`, `"Pacing & usage"`, `"Widget"`, `"Desktop"`, `"Help"`; `SettingsNames.Pages` in that order. Later tasks rely on the group titles and on `Pages` order.

- [ ] **Step 1: Write the failing test**

Create `tests/Sanduhr.Tests/SettingsAgentsLayoutTests.cs`:

```csharp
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
        foreach (var group in SettingsNames.Sidebar.Where(g => g.Title is not null))
            Assert.DoesNotContain(group.Pages, p => SettingsNames.PageTitle(p) == group.Title);
    }

    [Fact]
    public void Settings_still_opens_on_General()
    {
        Assert.Equal(SettingsPage.General, SettingsNames.Pages[0]);
    }
}
```

- [ ] **Step 2: Run it and see it fail**

Run: `dotnet test tests/Sanduhr.Tests --nologo --filter "FullyQualifiedName~SettingsAgentsLayoutTests"`
Expected: `The_sidebar_has_an_Agents_group_and_no_Extend_group` fails on the group titles (`"Usage", "Extend"`). The other two pass.

- [ ] **Step 3: Change the sidebar**

In `src/Sanduhr.Core/SettingsNames.cs` replace the summary and the `Sidebar` property (lines 37-50) with:

```csharp
    /// <summary>The sidebar: six groups, each page once. Widget is a page since slice 5; Widget with no anchor still means the widget itself
    /// (SettingsIndex.ShowsTheWidget). 5.0 (spec 6) groups it for a multi-agent app: "Agents" (who Sanduhr tracks and how they reach
    /// you), "Pacing &amp; usage" (the limits and the record; never just "Usage", which is its first page's title), "Widget" (which
    /// holds Mods &amp; Widgets too) and "Desktop" (the Mac's word). Retired pages (Widgets since slice 4, History since slice 5) stay in
    /// <see cref="SettingsPage"/> for their aliases but are in no group.</summary>
    public static IReadOnlyList<SettingsGroup> Sidebar { get; } =
    [
        new(null, [SettingsPage.General, SettingsPage.Privacy]),
        new("Agents", [SettingsPage.UsageSources, SettingsPage.Accounts, SettingsPage.ClaudeCode, SettingsPage.Notifications]),
        new("Pacing & usage", [SettingsPage.ClaudeUsage, SettingsPage.Alerts, SettingsPage.Publish]),
        new("Widget", [SettingsPage.Widget, SettingsPage.Themes, SettingsPage.Mods]),
        new("Desktop", [SettingsPage.Desk, SettingsPage.DeskLook, SettingsPage.DeskMessage, SettingsPage.NowPlaying, SettingsPage.Weather,
            SettingsPage.Watchers, SettingsPage.Launcher, SettingsPage.Drawers]),
        new("Help", [SettingsPage.About]),
    ];
```

- [ ] **Step 4: Reorder the page blocks in the XAML**

`SettingsSourceScanTests.The_sidebar_in_XAML_matches_the_names_table` requires the `TabItem`s in `SettingsWindow.xaml` to be in `SettingsNames.Pages` order. Each page is one block: its comment lines, then `<TabItem ...>` to `</TabItem>` at 16 spaces of indent. Save this as `reorder_tabs.py` in your scratch directory (not in the repo) and run it once from `windows-dotnet/`:

```python
import io

p = "src/Sanduhr.App/Views/SettingsWindow.xaml"
s = io.open(p, encoding="utf-8", newline="").read()
nl = "\r\n" if "\r\n" in s else "\n"
lines = s.split(nl)
IND = " " * 16
starts = [i for i, l in enumerate(lines) if l.startswith(IND + "<TabItem ")]
ends = [i for i, l in enumerate(lines) if l == IND + "</TabItem>"]
assert len(starts) == len(ends) == 21, (len(starts), len(ends))

first = starts[0]
while lines[first - 1].strip():          # the comment above the first page
    first -= 1
blocks = {}
begin = first
for st, en in zip(starts, ends):
    block = lines[begin:en + 1]
    while not block[0].strip():
        block = block[1:]
    tag = lines[st].split('Tag="')[1].split('"')[0]
    blocks[tag] = block
    begin = en + 1

order = ["General", "Privacy", "UsageSources", "Accounts", "ClaudeCode", "Notifications", "ClaudeUsage", "Alerts", "Publish",
         "Widget", "Themes", "Mods", "Desk", "DeskLook", "DeskMessage", "NowPlaying", "Weather", "Watchers", "Launcher",
         "Drawers", "About"]
assert sorted(order) == sorted(blocks), sorted(set(order) ^ set(blocks))
out = []
for i, tag in enumerate(order):
    if i:
        out.append("")
    out.extend(blocks[tag])
lines[first:ends[-1] + 1] = out
io.open(p, "w", encoding="utf-8", newline="").write(nl.join(lines))
print("reordered", len(order), "pages")
```

Expected output: `reordered 21 pages`. Then `git diff --stat` shows one file with equal insertions and deletions give or take blank lines. The script moves whole blocks and changes no line inside one: `git diff --color-moved=zebra -- src/Sanduhr.App/Views/SettingsWindow.xaml` shows only moved lines. If a line between two pages is neither blank nor part of a comment, stop and move that page by hand instead.

- [ ] **Step 5: Update the tests that pinned the old groups**

Make these exact edits:

- `tests/Sanduhr.Tests/SettingsNamesTests.cs:185-186`: replace the comment and the expected array with
  ```csharp
        // 5.0 (spec 6): "Agents" and "Pacing & usage" replace "Usage" and "Extend"; "Desktop" still does not repeat its first page.
        Assert.Equal(new string?[] { null, "Agents", "Pacing & usage", "Widget", "Desktop", "Help" },
  ```
- `tests/Sanduhr.Tests/SettingsModsIndexTests.cs:68`: rename the test to `Mods_and_Widgets_is_the_Widget_groups_last_page_and_Widgets_leaves_the_sidebar` and replace the line with
  ```csharp
        Assert.Equal(SettingsPage.Mods, SettingsNames.Sidebar.Single(g => g.Title == "Widget").Pages[^1]);
  ```
- `tests/Sanduhr.Tests/SettingsIndexTests.cs:203`: `Assert.Equal("Widget", SettingsNames.GroupTitle(SettingsPage.Mods));`
- `tests/Sanduhr.Tests/SettingsSourcesPageTests.cs:6-12`: rename the test to `Sources_is_the_first_page_of_Agents`, change the summary line to say "first in Agents", and replace lines 11-12 with
  ```csharp
        var agents = SettingsNames.Sidebar.Single(g => g.Title == "Agents");
        Assert.Equal([SettingsPage.UsageSources, SettingsPage.Accounts, SettingsPage.ClaudeCode, SettingsPage.Notifications], agents.Pages.ToArray());
  ```
- `tests/Sanduhr.Tests/SettingsSlice6IndexTests.cs:38-40`: rename the test to `Privacy_is_the_first_groups_second_page`, fix the comment, and expect
  ```csharp
        Assert.Equal([SettingsPage.General, SettingsPage.Privacy],
            SettingsNames.Sidebar[0].Pages);
  ```
- `tests/Sanduhr.Tests/SettingsSlice5IndexTests.cs:147`: `Assert.Equal([SettingsPage.Widget, SettingsPage.Themes, SettingsPage.Mods], SettingsNames.Sidebar.Single(g => g.Title == "Widget").Pages);`
- `tests/Sanduhr.App.Tests/SourcesPageTests.cs:487`: `Assert.Equal("Agents", SettingsSidebar.GetGroupHeader(tab));` and rename the test `The_Sources_page_opens_under_Agents_with_every_control_named`.

- [ ] **Step 6: Run the Core suite and the two App classes**

Run: `dotnet test tests/Sanduhr.Tests --nologo`
Expected: all pass. Search ties are broken by `Pages` order (`SettingsIndex.cs:576-581`), so a top-hit test may move: if one of `SettingsSlice6IndexTests` (lines 66-82), `SettingsSlice5IndexTests:32` or `SettingsIndexTests:142,182` fails, the fix is a search word on the entry that should win, never a change to the order.

Run: `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~SourcesPageTests|FullyQualifiedName~SettingsWindowNamesTests"`
Expected: all pass (the group headings on the tabs come from `SettingsNames.Sidebar`).

- [ ] **Step 7: Commit**

```bash
git add windows-dotnet/src/Sanduhr.Core/SettingsNames.cs windows-dotnet/src/Sanduhr.App/Views/SettingsWindow.xaml windows-dotnet/tests/Sanduhr.Tests windows-dotnet/tests/Sanduhr.App.Tests/SourcesPageTests.cs
git commit -m "feat(windows): the Settings sidebar is grouped for every agent"
```

(Every commit message in this plan gets the `Co-Authored-By` trailer from Global Constraints.)

---

### Task 2: "Claude Usage" becomes "Usage"

**Files:**
- Modify: `src/Sanduhr.Core/SettingsNames.cs:15-16, 76, 695, 1516-1520`, `src/Sanduhr.Core/SettingsIndex.cs:502`
- Modify: `src/Sanduhr.Core/WelcomeTour.cs:57`, `src/Sanduhr.Mcp/ToolLogic.cs:697,702`, `src/Sanduhr.App/Views/VaultConsentDialog.xaml:53`, `src/Sanduhr.App/Views/SettingsWindow.xaml` (the `ClaudeUsage` TabItem)
- Modify: `tools/Sanduhr.RenderHarness/StreamerSmokeScenario.cs:1131,1140,1285`
- Test: `tests/Sanduhr.Tests/SettingsNamesTests.cs:46,107,203,587`, `tests/Sanduhr.App.Tests/ClaudeUsageMetersTests.cs:92`, `tests/Sanduhr.Mcp.Tests/ToolLogicHistoryFallbackTests.cs:156-158`, `ToolLogicUsageTests.cs:26-28`, `tests/Sanduhr.Tests/SettingsAgentsLayoutTests.cs`

**Interfaces:**
- Consumes: Task 1's sidebar.
- Produces: `SettingsNames.PageTitle(SettingsPage.ClaudeUsage) == "Usage"`; `SettingsNames.Retired` contains `("Claude Usage", "Usage", false)`. `SettingsIndex.PageId(SettingsPage.ClaudeUsage)` stays `"claudeusage"`.

- [ ] **Step 1: Write the failing tests**

Add to `SettingsAgentsLayoutTests`:

```csharp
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
```

If `SettingsIndex.Search` returns hits whose page is read another way than `.Entry.Page`, use the member the neighbouring tests in `SettingsIndexTests.cs` use; the assertion is that the first hit is on `SettingsPage.ClaudeUsage`.

- [ ] **Step 2: Run them and see them fail**

Run: `dotnet test tests/Sanduhr.Tests --nologo --filter "FullyQualifiedName~SettingsAgentsLayoutTests"`
Expected: the first fails with `"Claude Usage"`; the theory fails for `"claude usage"`.

- [ ] **Step 3: Change the title, the retired table and the search words**

In `src/Sanduhr.Core/SettingsNames.cs`:

- Lines 15-16, the class comment's last sentence, becomes:
  ```csharp
/// A page title may change when PRIVACY.md, the Store copy and <see cref="Retired"/> change with it: "Claude Usage" became "Usage" in
/// 5.0 (spec 6), the Mac's word.
  ```
- Line 76: `SettingsPage.ClaudeUsage => "Usage",`
- Line 695: `public const string SignedOutAccountsLine = "Usage, Alerts and the meters fill in after you sign in.";`
- In `Retired`, after the `("History settings…", ...)` row, add:
  ```csharp
        // 5.0 (spec 6): the page is "Usage", the Mac's word. Its id in links stays "claudeusage".
        ("Claude Usage", PageTitle(SettingsPage.ClaudeUsage), false),
  ```
- Fix the doc comments that name the page (lines 143, 145, 149, 711, 713, 1516, 1535) to say "Usage".

In `src/Sanduhr.Core/SettingsIndex.cs:502`:

```csharp
        [SettingsPage.ClaudeUsage] = ["Claude Code", "tokens", "usage", "claude usage"],
```

- [ ] **Step 4: Change the words that quote the title**

- `src/Sanduhr.App/Views/SettingsWindow.xaml`, the TabItem with `Tag="ClaudeUsage"`: `Header="Usage"` and `AutomationProperties.Name="Usage"`. Leave `Tag` and `DataContext` alone.
- `src/Sanduhr.Core/WelcomeTour.cs:57`: the body starts `"The Usage page shows your Claude Code tokens by day and project. The Claude Code page adds ...` (only the first three words change).
- `src/Sanduhr.Mcp/ToolLogic.cs:697`: `"The session archive (the vault) could not be read. See the Sanduhr widget (Settings, Usage, Overview)."`
- `src/Sanduhr.Mcp/ToolLogic.cs:702`: `"No archived history for the consented folders. Turn on the session archive (the vault) in the Sanduhr widget (Settings, Usage, Overview) and let it ingest."`
- `src/Sanduhr.App/Views/VaultConsentDialog.xaml:53`: the Text ends `...erase the archive any time in Settings, Usage, Overview.`
- `tools/Sanduhr.RenderHarness/StreamerSmokeScenario.cs:1131,1140`: the label argument `"Claude Usage"` becomes `"Usage"`; line 1285's message starts `$"Usage {view} refresh threw`.

- [ ] **Step 5: Update the tests that pinned the old title**

- `tests/Sanduhr.Tests/SettingsNamesTests.cs:46`: `[InlineData(SettingsPage.ClaudeUsage, "Usage")]`
- `:107`: `[InlineData("Usage settings…")]`
- `:203`: `[InlineData("Settings, Usage, Overview")]`
- `:587`: `Assert.Equal("Usage, Alerts and the meters fill in after you sign in.", SettingsNames.SignedOutAccountsLine);`
- `tests/Sanduhr.App.Tests/ClaudeUsageMetersTests.cs:92`: rename the test `A_card_that_named_History_says_it_opens_Usage` and expect `"Opens Settings, Usage"`.
- `tests/Sanduhr.Mcp.Tests/ToolLogicHistoryFallbackTests.cs:156-158` and `ToolLogicUsageTests.cs:26-28`: `Assert.DoesNotContain("Settings, Usage", (string?)r["remedy"]);` (these guard that the remedy points at the Claude Code page, so they must name the page's current title).

- [ ] **Step 6: Run**

Run: `dotnet test tests/Sanduhr.Tests --nologo` then `dotnet test tests/Sanduhr.Mcp.Tests --nologo` then `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~ClaudeUsageMetersTests|FullyQualifiedName~SettingsWindowNamesTests"`
Expected: all pass. `SettingsSourceScanTests` would name any live string that still says "Claude Usage": fix the string it names, not the table.

- [ ] **Step 7: Commit**

```bash
git add windows-dotnet/src windows-dotnet/tests windows-dotnet/tools/Sanduhr.RenderHarness/StreamerSmokeScenario.cs
git commit -m "feat(windows): the Claude Usage page is titled Usage"
```

---

### Task 3: Agent glow, What agents can change, and Sources names every source

**Files:**
- Modify: `src/Sanduhr.Core/SettingsNames.cs:219-221, 245, 773, 776, 898, 1250-1251, Retired`
- Modify: `src/Sanduhr.Core/SettingsIndex.cs:202-203, 230-235, 499`
- Test: `tests/Sanduhr.Tests/SettingsAgentsLayoutTests.cs`, `DeskPieceNamesTests.cs:17`, `SettingsSlice6NamesTests.cs:15,19`

**Interfaces:**
- Produces: `SettingsNames.DeskGlow == "Agent glow"`, `SettingsNames.WhatClaudeCanChange == "What agents can change"` (constant names unchanged), `SettingsNames.SourcesIntro` as a `static string` property built from `AgentSources`.

- [ ] **Step 1: Write the failing tests**

Add to `SettingsAgentsLayoutTests`:

```csharp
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
```

- [ ] **Step 2: Run them and see them fail**

Run: `dotnet test tests/Sanduhr.Tests --nologo --filter "FullyQualifiedName~SettingsAgentsLayoutTests"`
Expected: the two facts fail on the old texts. Note which theory rows fail: Step 3 adds the words for them.

- [ ] **Step 3: Change the names**

In `src/Sanduhr.Core/SettingsNames.cs`:

```csharp
    public const string DeskGlow = "Agent glow";                       // line 245
    public const string PrivacyLine = "What Sanduhr sends off this PC, and what agents can change on it.";   // line 773
    public const string WhatClaudeCanChange = "What agents can change";   // line 776
    public const string AgentsIntro =
        "The switches below say Claude. They cover any agent that uses Sanduhr's MCP server, and each needs it installed.";   // line 898
```

Replace `SourcesIntro` (line 1251) with a property built from the source list:

```csharp
    /// <summary>The Sources page's first line. It names every source read from its own logs (5.0 spec 6: it named only Codex), built
    /// from <see cref="AgentSources"/> so a source added later joins the sentence. Claude's plan is not read from logs.</summary>
    public static string SourcesIntro { get; } = SourcesIntroFor(
        [.. AgentSources.All.Where(s => s != AgentSources.Claude).Concat(AgentSources.ActivityOnly).Select(AgentSources.Name)]);

    internal static string SourcesIntroFor(IReadOnlyList<string> names)
    {
        string list = names.Count switch
        {
            0 => "Agents",
            1 => names[0],
            _ => $"{string.Join(", ", names.Take(names.Count - 1))} and {names[^1]}",
        };
        string verb = names.Count == 1 ? "is read from its own logs" : "are read from their own logs";
        return $"The AI agents Sanduhr tracks. {list} {verb} on this PC; nothing is sent anywhere.";
    }
```

If anything used `SourcesIntro` as a compile-time constant, the compiler names it; `{x:Static}` in XAML reads a static property as it read the constant.

Update the doc comment at lines 219-221 so it no longer says "Claude Code glow" is the section and the Desk piece: the Desk piece is "Agent glow" since 5.0 (spec 6).

Add to `Retired`, after the row Task 2 added:

```csharp
        // 5.0 (spec 6): the glow lights for every agent, and Privacy's heading says agents.
        ("Claude Code glow", DeskGlow, false),
        ("What Claude can change", WhatClaudeCanChange, false),
```

- [ ] **Step 4: Change the search rows**

In `src/Sanduhr.Core/SettingsIndex.cs`:

- The Alerts entry (line 202-203):
  ```csharp
        E("Alerts", SettingsPage.Alerts, Notifications,
            ["notification", "toast", "enable alerts", "projection", "pace", "reset notifications", "Focus Assist",
             "limit alerts", "limit warnings", "usage alerts"]),
  ```
- The Privacy agents entry keeps its words (line 230-231); only its title follows the constant.
- The Sources entry (lines 233-235):
  ```csharp
        E(SettingsNames.SourcesTitle, SettingsPage.UsageSources, SourcesList,
            ["sources", "codex", "OpenAI", "antigravity", "agy", "Google", "activity only", "primary", "primary source", "color",
             "colors", "colour", "hex", "reset color", "alerts", "tray", "combined bars", "not installed"]),
  ```
- `PageSynonyms` (line 499 and the Sources row): keep `"what Claude can change"` on Privacy and add `"what agents can change"`; add `"antigravity"` to `[SettingsPage.UsageSources]`.

If a theory row from Step 1 still fails, read the two hits it reports and add the query as a search word on the entry that should win. Do not change `Pages` order.

- [ ] **Step 5: Update the tests that pinned the old names**

- `tests/Sanduhr.Tests/DeskPieceNamesTests.cs:17`: `[InlineData("glow", "Agent glow")]`
- `tests/Sanduhr.Tests/SettingsSlice6NamesTests.cs:15`: `Assert.Equal("What agents can change", SettingsNames.WhatClaudeCanChange);`
- `tests/Sanduhr.Tests/SettingsSlice6NamesTests.cs:19`: `Assert.StartsWith("The switches below say Claude.", SettingsNames.AgentsIntro);` (lines 68-69 keep passing: the new text still contains "each needs it installed").

- [ ] **Step 6: Run**

Run: `dotnet test tests/Sanduhr.Tests --nologo`
Expected: all pass except tests about the Claude Code page's `glow` anchor title (`SettingsModsIndexTests:14`), which still pass here because the anchor has not moved yet: its title is now "Agent glow" through the constant.

Run: `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~PrivacyPageTests|FullyQualifiedName~SourcesPageTests|FullyQualifiedName~DeskPiece"`
Expected: all pass.

- [ ] **Step 7: Commit**

```bash
git add windows-dotnet/src/Sanduhr.Core windows-dotnet/tests/Sanduhr.Tests
git commit -m "feat(windows): Agent glow, What agents can change, and Sources names every source"
```

---

### Task 4: Where the glow shows moves to Notifications

Core and App change together here: `SettingsReachIndexTests.Every_anchor_marked_in_XAML_is_in_the_index` (a Core test that reads the App's XAML) fails if the index and the XAML marks disagree.

**Files:**
- Modify: `src/Sanduhr.Core/SettingsIndex.cs` (constants near line 77, anchors 211-217 and 250-262, `NameAnchors` 453 and 472, `Aliases` 718-742)
- Modify: `src/Sanduhr.Core/SettingsNames.cs:302, 432-433, 468, 477-482, 1446`
- Create: `src/Sanduhr.App/ViewModels/GlowPlacementViewModel.cs`
- Modify: `src/Sanduhr.App/ViewModels/ClaudeCodeViewModel.cs:271-377`, `NotificationsViewModel.cs:46-79`, `DeskSettingsViewModel.cs:103-108`, `SettingsViewModel.cs:289-291`, `src/Sanduhr.App/App.xaml.cs:1012-1014`
- Modify: `src/Sanduhr.App/Views/NotificationsPage.xaml:71-78`, `ClaudeCodePage.xaml:10, 249-281`
- Modify: `tools/Sanduhr.RenderHarness/Program.cs:942`
- Test: `tests/Sanduhr.Tests/SettingsAgentsLayoutTests.cs`, `SettingsModsIndexTests.cs:11-16,39`, `SettingsIndexTests.cs:82`, `SettingsNotificationsIndexTests.cs:24,31`, `SettingsDeskSplitIndexTests.cs:166-174`, `SettingsReachIndexTests.cs:12-16,74`, `SettingsNamesTests.cs:476`; `tests/Sanduhr.App.Tests/NotificationsPageTests.cs`, `DeskSplitPagesTests.cs:699-714`, `DeskPiecesSettingsTests.cs:142`, `ModsAndCardsPagesTests.cs:135-161`

**Interfaces:**
- Consumes: `SettingsNames.DeskGlow` ("Agent glow") from Task 3.
- Produces:
  - `SettingsIndex.Hook = "hook"`; `SettingsIndex.GlowWhere` on `SettingsPage.Notifications`; `SettingsIndex.Glow` kept as a constant for its alias only.
  - `SettingsNames.DeskPiecePage("glow") == SettingsPage.Notifications`; `SettingsNames.HookSectionLine`; `SettingsNames.NotifyGlowWhere` and `SettingsNames.GlowNeedsHook` are gone.
  - `public sealed partial class GlowPlacementViewModel` with `static Targets`, `static Sides`, `Target`, `Side`, `Monitors`, `Monitor`, `OnEdge`, `OnDesk`, `Action? GlowReload`, `Action? DeskReload`, `void Reload()`, and records `TargetChoice(GlowTargetKind Kind, string Name)`, `SideChoice(GlowEdgeSide Side, string Name)`, `MonitorChoice(string? Device, string Name)`.
  - `NotificationsViewModel.Glow` of type `GlowPlacementViewModel`.

- [ ] **Step 1: Write the failing Core tests**

Add to `tests/Sanduhr.Tests/SettingsAgentsLayoutTests.cs`:

```csharp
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
```

- [ ] **Step 2: Run them and see them fail**

Run: `dotnet test tests/Sanduhr.Tests --nologo --filter "FullyQualifiedName~SettingsAgentsLayoutTests"`
Expected: does not compile (`SettingsIndex.Hook` does not exist). That is the failure.

- [ ] **Step 3: Change the index**

In `src/Sanduhr.Core/SettingsIndex.cs`:

- Constants, after `public const string Glow = "glow";` add a comment and the new anchor:
  ```csharp
    // "glow" is no longer a section (5.0 spec 6): the constant stays for its alias. The hook's own section is "hook".
    public const string Hook = "hook";
  ```
  and change the comment above `GlowWhere` to `// Notifications (5.0 spec 6; it was on the Claude Code page)`.
- Anchors, Notifications: insert between the `NotifyShow` and `NotifyWhen` entries
  ```csharp
        E(SettingsNames.GlowWhere, SettingsPage.Notifications, GlowWhere,
            ["where the glow shows", "agent glow", "edge light", "screen edge", "monitor", "glow target", "glow place"]),
  ```
- Anchors, Claude Code: in the `Folders` entry delete the four words `"glow hook", SettingsNames.ClaudeCodeGlowHook, "hooks", "notifications hook"`; delete the `E(SettingsNames.DeskGlow, SettingsPage.ClaudeCode, Glow, ...)` entry and the `E(SettingsNames.GlowWhere, SettingsPage.ClaudeCode, GlowWhere, ...)` entry; add after the `FolderConfig` entry
  ```csharp
        E(SettingsNames.ClaudeCodeGlowHook, SettingsPage.ClaudeCode, Hook,
            ["hook", "hooks", "glow hook", "notifications hook", "glow when Claude needs you"]),
  ```
- `NameAnchors`: `[SettingsNames.ClaudeCodeGlowHook] = Hook,` (it was `Folders`).
- `Aliases`: after the three `SettingsPage.ClaudeCode` rows add
  ```csharp
        // 5.0 (spec 6): the glow's place is chosen on Notifications; a link to the old glow section meant its switches.
        new(SettingsPage.ClaudeCode, GlowWhere, "notifications", GlowWhere),
        new(SettingsPage.ClaudeCode, Glow, "notifications", NotifyShow),
  ```

In `src/Sanduhr.Core/SettingsNames.cs`:

- Line 302: `"glow" => SettingsPage.Notifications,`
- Lines 432-433: replace `GlowNeedsHook` with
  ```csharp
    /// <summary>The Claude Code hook's section under the folder cards (5.0 spec 6): what the hook is for, then which folders have it.</summary>
    public const string HookSectionLine =
        "It tells Sanduhr when a Claude Code turn starts, finishes or waits on you. Install it from a folder's card above.";
  ```
- Line 468: delete `NotifyGlowWhere`.
- Lines 477-482: the comment on `NotificationsLinkTitle` becomes "The Claude Code hook section's link to the notification switches"; `GlowFlashCaption` becomes
  ```csharp
    /// <summary>Under Where the glow shows, on Notifications: the taskbar flash has its own switch on the same page.</summary>
    public const string GlowFlashCaption =
        "To flash Sanduhr in the taskbar too, turn on the switch above. Only flash skips the light.";
  ```
- Line 1446, in `Table`: `(GlowWhere, SettingsPage.Notifications),`

- [ ] **Step 4: Create the placement view model**

Create `src/Sanduhr.App/ViewModels/GlowPlacementViewModel.cs`. The logic is `ClaudeCodeViewModel.cs:290-377` moved, with the store passed in:

```csharp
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
```

- [ ] **Step 5: Take the placement out of the Claude Code view model**

In `src/Sanduhr.App/ViewModels/ClaudeCodeViewModel.cs`:

- Delete the `GlowReload` property and its comment (lines 271-272).
- The constructor (lines 274-288) becomes:
  ```csharp
    public ClaudeCodeViewModel(WidgetViewModel widget)
    {
        _widget = widget;
        _host = ClaudeCodeHost.For(widget);
        AskConsent = spec => IntegrationConsentDialog.Ask(_owner, spec);
        Reload();
    }
  ```
- Delete the whole region from the comment `// ---- where the glow lands (spec 6.8)` through `SaveGlowTarget` (lines 290-377), keeping `public void AttachOwner(Window owner) => _owner = owner;`.
- The doc comment on `GlowHookStatus` (line 257) becomes `/// <summary>The Claude Code hook section's line: which folders have the hook (WF11).</summary>`. The property keeps its name.

- [ ] **Step 6: Give it to the Notifications view model and rewire**

In `src/Sanduhr.App/ViewModels/NotificationsViewModel.cs`: in the constructor, after `_agentState = agentState;`, add `Glow = new GlowPlacementViewModel(store);`. Replace the `GlowWhereLink` and `GlowWhereLinkText` members (lines 75-79) with:

```csharp
    /// <summary>Where the glow shows (5.0 spec 6): its own view model, so the page's switches and the placement save apart.</summary>
    public GlowPlacementViewModel Glow { get; }
```

In `Reload()`, add `Glow.Reload();` as the last line inside the `try`.

In `src/Sanduhr.App/ViewModels/SettingsViewModel.cs:289-291` replace the comment and the line with:

```csharp
        // The glow's spot is placed by the Notifications page through its own store: the Desk page reads it again (App replaces this
        // with one that also reloads the running Desk).
        Notifications.Glow.DeskReload = Desk.Reload;
```

In `src/Sanduhr.App/App.xaml.cs:1012-1014` replace the comment and the two lines with:

```csharp
        // Notifications' glow placement: the running glow service re-reads where the glow lands.
        svm.Notifications.Glow.GlowReload = () => _glow?.Reload();
        svm.Notifications.Glow.DeskReload = () => { _desk?.Reload(); svm.Desk.Reload(); };
```

In `src/Sanduhr.App/ViewModels/DeskSettingsViewModel.cs:103-108`:

```csharp
    /// <summary>The link the button opens: the page, and for the glow the section where its place is chosen.</summary>
    public string SettingsLink => PiecePage switch
    {
        null => "",
        SettingsPage.Notifications => SettingsIndex.PageId(SettingsPage.Notifications) + "#" + SettingsIndex.GlowWhere,
        { } page => SettingsIndex.PageId(page),
    };
```

In `tools/Sanduhr.RenderHarness/Program.cs:942`: `svm.Notifications.Glow.Target = GlowPlacementViewModel.Targets.First(c => c.Kind == GlowTargetKind.Desk);` and make the lines around it select `SettingsPage.Notifications` instead of `SettingsPage.ClaudeCode`. Keep the saved file's name.

- [ ] **Step 7: Move the XAML**

In `src/Sanduhr.App/Views/NotificationsPage.xaml`, replace the horizontal `StackPanel` that holds the link and the two Try it buttons (lines 71-78) with:

```xml
                    <!-- Where the glow shows (5.0 spec 6; on the Claude Code page until then). DataContext: the page's Glow. -->
                    <StackPanel views:SettingsAnchor.Id="glow-where" Margin="0,6,0,0" DataContext="{Binding Glow}">
                        <TextBlock Text="{x:Static core:SettingsNames.GlowWhere}" FontSize="12" FontWeight="SemiBold" AutomationProperties.HeadingLevel="Level3"
                                   Foreground="{DynamicResource Sanduhr.Brush.Text}" Margin="0,0,0,6" />
                        <ComboBox Style="{DynamicResource ThemedComboBox}" Width="300" HorizontalAlignment="Left"
                                  ItemsSource="{x:Static vm:GlowPlacementViewModel.Targets}" SelectedItem="{Binding Target, Mode=TwoWay}"
                                  AutomationProperties.Name="{x:Static core:SettingsNames.GlowWhere}" />
                        <StackPanel Orientation="Horizontal" Margin="0,8,0,0" Visibility="{Binding OnEdge, Converter={StaticResource BoolVis}}">
                            <ComboBox Style="{DynamicResource ThemedComboBox}" Width="110" ItemsSource="{x:Static vm:GlowPlacementViewModel.Sides}"
                                      SelectedItem="{Binding Side, Mode=TwoWay}" AutomationProperties.Name="Glow edge" />
                            <ComboBox Style="{DynamicResource ThemedComboBox}" Width="230" Margin="8,0,0,0" ItemsSource="{Binding Monitors}"
                                      SelectedItem="{Binding Monitor, Mode=TwoWay}" AutomationProperties.Name="Glow monitor" />
                        </StackPanel>
                        <TextBlock FontSize="11" TextWrapping="Wrap" Margin="0,8,0,0" Foreground="{DynamicResource Sanduhr.Brush.TextDim}"
                                   Text="{x:Static core:GlowTargetSettings.DeskCaption}" Visibility="{Binding OnDesk, Converter={StaticResource BoolVis}}" />
                        <Border Margin="0,6,0,0" Visibility="{Binding OnDesk, Converter={StaticResource BoolVis}}">
                            <views:DeskPieceStatusPanel DataContext="{Binding DataContext.Desk.GlowPiece, RelativeSource={RelativeSource AncestorType=Window}}" />
                        </Border>
                        <TextBlock FontSize="11" TextWrapping="Wrap" Margin="0,6,0,0" Foreground="{DynamicResource Sanduhr.Brush.TextDim}"
                                   Text="{x:Static core:SettingsNames.GlowFlashCaption}" />
                    </StackPanel>
                    <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
                        <Button Style="{DynamicResource FlatButton}" Padding="10,5" Content="{x:Static core:SettingsNames.NotifyTryFinished}"
                                Command="{Binding TryFinishedCommand}" AutomationProperties.Name="{x:Static core:SettingsNames.NotifyTryFinished}" />
                        <Button Style="{DynamicResource FlatButton}" Padding="10,5" Margin="6,0,0,0" Content="{x:Static core:SettingsNames.NotifyTryWaiting}"
                                Command="{Binding TryWaitingCommand}" AutomationProperties.Name="{x:Static core:SettingsNames.NotifyTryWaiting}" />
                    </StackPanel>
```

Change the comment above the section to `<!-- Where it shows: the surfaces, each with its own switch, then where the glow lands, then Try it. -->`.

In `src/Sanduhr.App/Views/ClaudeCodePage.xaml`, replace lines 249-281 (the comment and the whole `glow` StackPanel) with:

```xml
                <!-- Claude Code hook (5.0 spec 6): which folders have it; it is installed from a card above. The glow's switches and its
                     place are on Settings, Notifications. -->
                <StackPanel views:SettingsAnchor.Id="hook" Margin="0,8,0,0">
                    <TextBlock Text="{x:Static core:SettingsNames.ClaudeCodeGlowHook}" FontSize="13" FontWeight="SemiBold" AutomationProperties.HeadingLevel="Level2"
                               Foreground="{DynamicResource Sanduhr.Brush.Text}" Margin="0,0,0,4" />
                    <TextBlock Text="{x:Static core:SettingsNames.HookSectionLine}" FontSize="11" TextWrapping="Wrap"
                               Foreground="{DynamicResource Sanduhr.Brush.TextSecondary}" />
                    <TextBlock Text="{Binding GlowHookStatus}" FontSize="11" TextWrapping="Wrap" Margin="0,2,0,10"
                               views:LiveRegion.Announces="True" Foreground="{DynamicResource Sanduhr.Brush.TextDim}" />
                    <Button Style="{DynamicResource SettingsLinkButton}" HorizontalAlignment="Left" Margin="0,0,0,4"
                            Content="{x:Static core:SettingsNames.NotificationsLinkTitle}" views:SettingsLinkTo.Link="{Binding NotificationsLinkText}"
                            AutomationProperties.Name="{x:Static core:SettingsNames.NotificationsLinkTitle}" />
                </StackPanel>
```

and change the header comment on line 10 from "then the Claude Code glow (WF11)" to "then the Claude Code hook's section (WF11)".

Nothing these controls draw is masked in streamer mode (target names, sides, "Monitor 1 (main), 1920x1080"), so `SettingsIndex.StreamerPages` does not change.

- [ ] **Step 8: Update the tests**

Core (`tests/Sanduhr.Tests`):

- `SettingsModsIndexTests.cs:11-16`: rename the test `The_Claude_Code_page_holds_folders_their_report_and_the_hook`; expect `[SettingsIndex.Folders, SettingsIndex.FolderConfig, SettingsIndex.Hook]`; line 14 becomes `Assert.Equal(SettingsNames.ClaudeCodeGlowHook, SettingsIndex.Find(SettingsPage.ClaudeCode, SettingsIndex.Hook)!.Title);`. Line 16 (`JumpLinks` empty) stays.
- `SettingsModsIndexTests.cs:39`: `[InlineData("glow hook", SettingsIndex.Hook)]`; rename the test `Claude_Code_words_land_on_the_card_or_the_hook`.
- `SettingsIndexTests.cs:82`: `[InlineData("where the glow shows", SettingsPage.Notifications, SettingsIndex.GlowWhere)]`
- `SettingsNotificationsIndexTests.cs:24`: the page in the predicate becomes `SettingsPage.ClaudeCode && h.Entry.Anchor == SettingsIndex.Hook` (the moved switches' words still must not land on the Claude Code page).
- `SettingsNotificationsIndexTests.cs:31`: rename the test `The_glows_own_words_find_its_place_on_Notifications`; the predicate becomes `h.Entry.Page == SettingsPage.Notifications && h.Entry.Anchor == SettingsIndex.GlowWhere`.
- `SettingsDeskSplitIndexTests.cs:166-174`: `[InlineData("glow", SettingsPage.Notifications)]`
- `SettingsReachIndexTests.cs:12-16`: add `"notifications"` to `V2PageIds`; line 74: `Assert.Equal(24, SettingsIndex.Aliases.Count);`
- `SettingsNamesTests.cs:476`: `SettingsNames.GlowNeedsHook` becomes `SettingsNames.HookSectionLine`.

App (`tests/Sanduhr.App.Tests`):

- `NotificationsPageTests.cs:141-153`: rename the test `Try_it_goes_to_the_app`; delete the two `GlowWhereLink` assertions.
- `NotificationsPageTests.cs:167-175`: in the names list replace `SettingsNames.NotifyGlowWhere` with `SettingsNames.GlowWhere, SettingsNames.GlowFlashCaption`.
- `NotificationsPageTests.cs:181-183`: the comment and the count become
  ```csharp
            // Three agents; toast, card, two glows, flash, in front, the idle reminder; the threshold and the glow's target; two Try it.
            // The edge and monitor lists show only for a screen edge. If the count is off, print each peer's type and name before
            // touching the number: a control with no name is what this test is for.
            Assert.Equal(3 + 7 + 2 + 2, controls.Count);
  ```
- `NotificationsPageTests.cs:199-221`: rename the test `The_three_glow_switches_are_named_by_their_labels`; delete the `link` lookup and its assertion (lines 216-218).
- Add to `NotificationsPageTests`:
  ```csharp
    [Fact]
    public void Where_the_glow_shows_saves_from_this_page() => AppHost.Run(() =>
    {
        var (vm, store) = Build();
        int reloads = 0;
        vm.Glow.GlowReload = () => reloads++;

        vm.Glow.Target = GlowPlacementViewModel.Targets.Single(t => t.Kind == GlowTargetKind.Edge);
        vm.Glow.Side = GlowPlacementViewModel.Sides.Single(s => s.Side == GlowEdgeSide.Bottom);

        var saved = store.LoadGlowTarget();
        Assert.Equal(GlowTargetKind.Edge, saved.Kind);
        Assert.Equal(GlowEdgeSide.Bottom, saved.Side);
        Assert.True(vm.Glow.OnEdge);
        Assert.False(vm.Glow.OnDesk);
        Assert.Equal(2, reloads);

        vm.Reload();   // a visit reads it again and saves nothing
        Assert.Equal(2, reloads);
        Assert.Equal(GlowTargetKind.Edge, vm.Glow.Target.Kind);
    });

    [Fact]
    public void The_glows_place_sits_between_the_switches_and_Try_it() => AppHost.Run(() =>
    {
        var (vm, _) = Build();
        vm.Glow.Target = GlowPlacementViewModel.Targets.Single(t => t.Kind == GlowTargetKind.Edge);
        var window = new Window { Content = new NotificationsPage { DataContext = vm }, Width = 640, Height = 900 };
        OffScreen(window);
        window.Show();
        try
        {
            window.UpdateLayout();
            var names = Walk(UIElementAutomationPeer.CreatePeerForElement((UIElement)window.Content))
                .Where(p => p.GetAutomationControlType() is AutomationControlType.Button or AutomationControlType.CheckBox
                    or AutomationControlType.ComboBox)
                .Select(p => p.GetName()).ToList();
            int flash = names.IndexOf(SettingsNames.NotifyFlash);
            int where = names.IndexOf(SettingsNames.GlowWhere);
            int edge = names.IndexOf("Glow edge");
            int monitor = names.IndexOf("Glow monitor");
            int tryIt = names.IndexOf(SettingsNames.NotifyTryFinished);
            Assert.True(flash >= 0 && flash < where && where < edge && edge < monitor && monitor < tryIt,
                string.Join(" | ", names));
        }
        finally { window.Close(); }
    });
  ```
- `DeskSplitPagesTests.cs:699-714`: line 704 `window.SelectPage(SettingsPage.Notifications, SettingsIndex.GlowWhere);`; line 706 `svm.Notifications.Glow.Target = GlowPlacementViewModel.Targets.First(t => t.Kind == GlowTargetKind.Desk);`; line 710 `Marked(window, SettingsPage.Notifications, SettingsIndex.GlowWhere)`.
- `DeskPiecesSettingsTests.cs:142`: `Assert.Equal("notifications#glow-where", Row(desk, "glow").SettingsLink);`
- `ModsAndCardsPagesTests.cs:135-161`: rename the test `The_hook_section_links_to_the_notification_switches`. Keep the button lookup and the parsed link (lines 150-151 and 157). Replace the `GlowFlashCaption` expectation (lines 154-155) with two assertions on the page's names: it contains `SettingsNames.ClaudeCodeGlowHook` and `SettingsNames.HookSectionLine`, and it does not contain `SettingsNames.GlowWhere`.

- [ ] **Step 9: Run**

Run: `dotnet test tests/Sanduhr.Tests --nologo`
Expected: all pass, including `SettingsReachIndexTests` and `SettingsSourceScanTests` (anchors and marks agree).

Run: `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~NotificationsPageTests|FullyQualifiedName~DeskSplitPagesTests|FullyQualifiedName~DeskPiecesSettingsTests|FullyQualifiedName~ModsAndCardsPagesTests|FullyQualifiedName~ClaudeCodeCardsTests|FullyQualifiedName~SettingsReachTests"`
Expected: all pass. `SettingsReachTests` walks every alias through a real window, so it proves both new aliases land.

Run: `dotnet build tools/Sanduhr.RenderHarness --nologo`
Expected: builds.

- [ ] **Step 10: Commit**

```bash
git add windows-dotnet/src windows-dotnet/tests windows-dotnet/tools/Sanduhr.RenderHarness/Program.cs
git commit -m "feat(windows): where the glow shows is on Notifications; the Claude Code page keeps the hook"
```

---

### Task 5: The archive list follows Sources

**Files:**
- Modify: `src/Sanduhr.App/ViewModels/LocalCcViewModel.cs:147-155`, `SourcesViewModel.cs:48-63, 124-162`, `SettingsViewModel.cs` (after the `Sources = new SourcesViewModel(...)` statement, line 253)
- Test: `tests/Sanduhr.App.Tests/ModalAutomationTests.cs` (create)

**Interfaces:**
- Produces: `public void LocalCcViewModel.ReloadRoots()`; `public Action? SourcesViewModel.SourceSwitched { get; set; }`, invoked after a source's switch is saved, on or off.

- [ ] **Step 1: Write the failing test**

Create `tests/Sanduhr.App.Tests/ModalAutomationTests.cs`. It grows in Tasks 7 to 9; start it with the archive list:

```csharp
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
```

`NamedAgent` is a test double for `IAgentBurnSource`. Read the interface in `src/Sanduhr.Core` (search `interface IAgentBurnSource`) and add, at the bottom of the same file, a `file sealed class NamedAgent(string agent) : IAgentBurnSource` whose `Agent` property returns `agent` and whose other members return empty results (an empty list or `null`, whichever the member's type allows). If `VaultServiceAgentTests.cs` already has such a double, copy its shape.

- [ ] **Step 2: Run it and see it fail**

Run: `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~ModalAutomationTests"`
Expected: does not compile: `ReloadRoots` and `SourceSwitched` do not exist.

- [ ] **Step 3: Implement**

In `src/Sanduhr.App/ViewModels/LocalCcViewModel.cs`, rename the private `RebuildRoots` to a public `ReloadRoots` (the constructor's call follows) and give it a summary:

```csharp
    /// <summary>Reads the archive's roots again: the Claude Code folders on this PC and each agent whose source is on. Settings calls
    /// it when a switch on the Sources page was saved, so the list follows without reopening Settings (5.0 spec 6). It reads consent
    /// and never writes it: a row is built with its saved value, which raises no question.</summary>
    public void ReloadRoots()
    {
        Roots.Clear();
        if (_widget.Vault is not { } vault)
            return;
        var consented = new HashSet<string>(vault.ConsentedRootNames(), StringComparer.Ordinal);
        foreach (var root in vault.DetectedRootNames())   // streamer: masked - via VaultRootToggleViewModel: its Shown is Mask.FolderName (CP 11)
            Roots.Add(new VaultRootToggleViewModel(this, root, consented.Contains(root)));
    }
```

In `src/Sanduhr.App/ViewModels/SourcesViewModel.cs` add the property next to `OnOffChanged`:

```csharp
    /// <summary>A source's switch was saved, on or off: Settings reads the session archive's list again (5.0 spec 6).</summary>
    public Action? SourceSwitched { get; set; }
```

In `SetActivityOn`, after the `try`/`catch`, add `SourceSwitched?.Invoke();` as the method's last line. In `SetOn`, add `SourceSwitched?.Invoke();` as the last line, after `OnOffChanged?.Invoke(...)`. The refused switch (the early `return` at the top of `SetOn`) saves nothing and tells nobody.

In `src/Sanduhr.App/ViewModels/SettingsViewModel.cs`, right after the `Sources = new SourcesViewModel(...)` statement:

```csharp
        // The session archive lists each agent whose source is on: a switch here is read there at once (5.0 spec 6).
        Sources.SourceSwitched = () => ClaudeCode.Overview.ReloadRoots();
```

- [ ] **Step 4: Run**

Run: `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~ModalAutomationTests|FullyQualifiedName~SourcesPageTests|FullyQualifiedName~StreamerUsageTests|FullyQualifiedName~VaultServiceAgentTests"`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add windows-dotnet/src/Sanduhr.App/ViewModels windows-dotnet/tests/Sanduhr.App.Tests/ModalAutomationTests.cs
git commit -m "fix(windows): the session archive list follows a source switched on or off"
```

---

### Task 6: One door for modal windows

**Files:**
- Create: `src/Sanduhr.App/Views/Modal.cs`
- Create: `tests/Sanduhr.Tests/AppAutomationScanTests.cs`
- Modify: every `.ShowDialog(` call in `src/Sanduhr.App` (the list is in Step 4)

**Interfaces:**
- Produces, in namespace `Sanduhr.App.Views`:
  ```csharp
  internal static class Modal
  {
      internal static Func<Window, bool?>? Opener { get; set; }
      internal static Func<Microsoft.Win32.CommonDialog, bool?>? Picker { get; set; }
      public static bool? Show(Window window);
      public static bool? Pick(Microsoft.Win32.CommonDialog dialog, Window? owner = null);
      public static void AfterChange(Action ask);
  }
  ```
  Tasks 7 and 8 rely on `Opener` and `AfterChange`.

- [ ] **Step 1: Write the failing guard**

Create `tests/Sanduhr.Tests/AppAutomationScanTests.cs`:

```csharp
using System.Text.RegularExpressions;

namespace Sanduhr.Tests;

/// <summary>5.0 spec 6, section 6: guards that read the App's source, so a UI Automation client is never left without a way in.</summary>
public sealed class AppAutomationScanTests
{
    private static string AppDir()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir is not null && !File.Exists(Path.Combine(dir.FullName, "src", "Sanduhr.App", "Package.appxmanifest")))
            dir = dir.Parent;
        Assert.NotNull(dir);
        return Path.Combine(dir!.FullName, "src", "Sanduhr.App");
    }

    private static IEnumerable<string> Files(string pattern) =>
        Directory.EnumerateFiles(AppDir(), pattern, SearchOption.AllDirectories)
            .Where(f => !f.Contains(Path.DirectorySeparatorChar + "obj" + Path.DirectorySeparatorChar)
                        && !f.Contains(Path.DirectorySeparatorChar + "bin" + Path.DirectorySeparatorChar));

    private static string Rel(string file) => Path.GetRelativePath(AppDir(), file);

    /// <summary>Source with // comments and XML doc lines removed, so a comment may mention ShowDialog.</summary>
    private static string Code(string file) =>
        string.Join("\n", File.ReadAllLines(file).Where(l => !l.TrimStart().StartsWith("//", StringComparison.Ordinal)));

    [Fact]
    public void Every_modal_window_opens_through_Modal()
    {
        var bad = new List<string>();
        foreach (var file in Files("*.cs"))
        {
            if (Rel(file) == Path.Combine("Views", "Modal.cs")) continue;
            var code = Code(file);
            if (Regex.IsMatch(code, @"\.ShowDialog\s*\(")) bad.Add($"{Rel(file)}: ShowDialog( outside Modal");
            if (Regex.IsMatch(code, @"\bMessageBox\.Show\s*\(")) bad.Add($"{Rel(file)}: MessageBox.Show(");
        }
        Assert.True(bad.Count == 0, Environment.NewLine + string.Join(Environment.NewLine, bad));
    }
}
```

`AppDir()` is the same walk `SettingsSourceScanTests.AppDir()` does (line 26 of that file), so both read one folder.

- [ ] **Step 2: Run it and see it fail**

Run: `dotnet test tests/Sanduhr.Tests --nologo --filter "FullyQualifiedName~AppAutomationScanTests"`
Expected: FAIL, listing about 23 files.

- [ ] **Step 3: Create the door**

Create `src/Sanduhr.App/Views/Modal.cs`:

```csharp
using System.Windows;
using System.Windows.Threading;

namespace Sanduhr.App.Views;

/// <summary>
/// The one door for modal windows (5.0 spec 6). A modal window opened inside a control's own value change holds a UI Automation
/// client in its Toggle, Select or SetValue call until the window closes, so a screen reader or an agent never reaches the window's
/// buttons. WPF posts a button's Invoke, so a question asked from a click is safe; a question asked from a change goes through
/// <see cref="AfterChange"/>. Every ShowDialog in the app is here, and AppAutomationScanTests refuses one anywhere else.
/// </summary>
internal static class Modal
{
    /// <summary>Tests set this: it is called in place of the window's ShowDialog, and its answer is the dialog's.</summary>
    internal static Func<Window, bool?>? Opener { get; set; }

    /// <summary>Tests set this: it is called in place of a file or folder picker.</summary>
    internal static Func<Microsoft.Win32.CommonDialog, bool?>? Picker { get; set; }

    /// <summary>Shows <paramref name="window"/> modally and returns its DialogResult.</summary>
    public static bool? Show(Window window) => Opener is { } open ? open(window) : window.ShowDialog();

    /// <summary>Shows a file or folder picker, over <paramref name="owner"/> when there is one.</summary>
    public static bool? Pick(Microsoft.Win32.CommonDialog dialog, Window? owner = null) =>
        Picker is { } pick ? pick(dialog) : owner is null ? dialog.ShowDialog() : dialog.ShowDialog(owner);

    /// <summary>Runs <paramref name="ask"/> once the value change being handled has returned to the dispatcher. A handler that
    /// must ask a question calls this instead of asking, and <paramref name="ask"/> checks that the question still stands.</summary>
    public static void AfterChange(Action ask) => Dispatcher.CurrentDispatcher.BeginInvoke(DispatcherPriority.Normal, ask);
}
```

- [ ] **Step 4: Route every call through it**

The rule, applied to each call below:

- `x.ShowDialog()` on a `Window` becomes `Modal.Show(x)`. The value it returns is used exactly as before.
- `dialog.ShowDialog()` on an `OpenFileDialog`, `SaveFileDialog` or `OpenFolderDialog` becomes `Modal.Pick(dialog)`; `dialog.ShowDialog(owner)` becomes `Modal.Pick(dialog, owner)`.
- Add `using Sanduhr.App.Views;` where the file lacks it.

The calls (file, then line):

| File under `src/Sanduhr.App` | Lines |
|---|---|
| `Views/ThemedDialog.xaml.cs` | 90, 114, 147 |
| `Views/IntegrationConsentDialog.xaml.cs` | 93 |
| `Views/McpConsentDialog.xaml.cs` | 116 |
| `Views/VaultConsentDialog.xaml.cs` | 61 |
| `Views/ResetWindow.xaml.cs` | 67 |
| `Views/ThemeMatchPrompts.cs` | 44 |
| `Views/DrawersPage.xaml.cs` | 20 (folder picker) |
| `Services/SignInCoordinator.cs` | 104, 221, 253, 300 |
| `ViewModels/AccountsViewModel.cs` | 155 |
| `ViewModels/CcLedgerViewModel.cs` | 442 (save picker) |
| `ViewModels/ClaudeCodeViewModel.cs` | 509 (folder picker; the line moved in Task 4, search `OpenFolderDialog`) |
| `ViewModels/DesignsSettingsViewModel.cs` | 149 |
| `ViewModels/HistoryTabViewModel.cs` | 250 (save picker) |
| `ViewModels/LauncherSettingsViewModel.cs` | 356, 366, 422 (the last is a file picker) |
| `ViewModels/ModsPageViewModel.cs` | 913, 925 (file pickers) |
| `ViewModels/PublishViewModel.cs` | 316, 444 |
| `Desk/Drawers/DrawerPiece.xaml.cs` | 461 |
| `Desk/Drawers/DrawerReviewService.cs` | 406 |

Line numbers are from before this branch; the guard from Step 1 lists whatever is left.

- [ ] **Step 5: Run**

Run: `dotnet test tests/Sanduhr.Tests --nologo --filter "FullyQualifiedName~AppAutomationScanTests"`
Expected: PASS.

Run: `dotnet build src/Sanduhr.App --nologo`
Expected: builds with no new warning.

Run: `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~AccountsDataTests|FullyQualifiedName~ModsPage|FullyQualifiedName~DesignsSettingsTests|FullyQualifiedName~PublishSampleTests"`
Expected: all pass (their own hooks still replace the dialogs before `Modal` is reached).

- [ ] **Step 6: Commit**

```bash
git add windows-dotnet/src/Sanduhr.App windows-dotnet/tests/Sanduhr.Tests/AppAutomationScanTests.cs
git commit -m "refactor(windows): every modal window opens through one helper"
```

---

### Task 7: Every window has a name

**Files:**
- Modify: `src/Sanduhr.App/Views/ThemedDialog.xaml.cs:26-31`, `IntegrationConsentDialog.xaml.cs` (near line 36), `McpConsentDialog.xaml:5`, `VaultConsentDialog.xaml:5`
- Test: `tests/Sanduhr.Tests/AppAutomationScanTests.cs`, `tests/Sanduhr.App.Tests/ModalAutomationTests.cs`

**Interfaces:**
- Consumes: `Modal.Opener` from Task 6.
- Produces: a `ThemedDialog` whose `Title` is its question and whose UI Automation help text is its message; button ids `PrimaryButton`, `SecondaryButton`, `TertiaryButton` pinned by a test.

- [ ] **Step 1: Write the failing tests**

Add to `tests/Sanduhr.App.Tests/ModalAutomationTests.cs`:

```csharp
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
```

Add to `tests/Sanduhr.Tests/AppAutomationScanTests.cs`:

```csharp
    [Fact]
    public void Every_window_has_a_name_that_says_what_it_is()
    {
        var bad = new List<string>();
        foreach (var file in Files("*.xaml"))
        {
            var xaml = File.ReadAllText(file);
            if (!Regex.IsMatch(xaml, @"^\s*<Window\b", RegexOptions.Multiline)) continue;
            var root = xaml[..(xaml.IndexOf('>') + 1)];
            var title = Regex.Match(root, "\\sTitle=\"([^\"]*)\"").Groups[1].Value;
            var behind = file + ".cs";
            bool setInCode = File.Exists(behind) && Regex.IsMatch(Code(behind), @"(^|[\s;{(])Title\s*=\s*[^=]", RegexOptions.Multiline);
            if ((title.Length == 0 || title == "Sanduhr") && !setInCode)
                bad.Add($"{Rel(file)}: the window's Title is \"{title}\" and its code never sets one");
        }
        Assert.True(bad.Count == 0, Environment.NewLine + string.Join(Environment.NewLine, bad));
    }
```

- [ ] **Step 2: Run them and see them fail**

Run: `dotnet test tests/Sanduhr.Tests --nologo --filter "FullyQualifiedName~AppAutomationScanTests"`
Expected: `Every_window_has_a_name_that_says_what_it_is` fails for `ThemedDialog.xaml`, `IntegrationConsentDialog.xaml`, `McpConsentDialog.xaml` and `VaultConsentDialog.xaml`.

Run: `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~ModalAutomationTests"`
Expected: the new fact fails on `two.Title` (empty).

- [ ] **Step 3: Name the windows**

In `src/Sanduhr.App/Views/ThemedDialog.xaml.cs`, in the constructor after `MessageText.Text = message;`:

```csharp
        // The window's name is its question and its description is the message (5.0 spec 6): a UI Automation client finds the
        // dialog by what it asks and reads the consequence without walking its text. Same strings as drawn, so the same mask.
        Title = title;
        System.Windows.Automation.AutomationProperties.SetHelpText(this, message);
```

In `src/Sanduhr.App/Views/IntegrationConsentDialog.xaml.cs`, on the line after the one that sets `TitleText.Text` from the spec's title (near line 36), add `Title = spec.Title;` (use the same expression that line assigns to `TitleText.Text`).

In `src/Sanduhr.App/Views/McpConsentDialog.xaml:5`: `Title="Let Claude check your usage caps?"` (the words of its heading at line 79).

In `src/Sanduhr.App/Views/VaultConsentDialog.xaml:5`: `Title="Keep a local session archive?"` (the words of its heading at line 48).

- [ ] **Step 4: Run**

Run both commands from Step 2.
Expected: PASS. Then `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~SettingsControlStatesTests|FullyQualifiedName~ModsPageListTests|FullyQualifiedName~AppWindowNamesTests"` passes (the tests that read `ThemedDialog.BuildConfirm`).

- [ ] **Step 5: Commit**

```bash
git add windows-dotnet/src/Sanduhr.App/Views windows-dotnet/tests
git commit -m "fix(windows): every dialog has a window name that says what it asks"
```

---

### Task 8: A question raised by a change opens after the change

**Files:**
- Modify: `src/Sanduhr.App/ViewModels/LocalCcViewModel.cs:157-190`, `ThemeMatchViewModel.cs:32-41, 82-90`, `src/Sanduhr.App/Services/ThemeMatchService.cs` (one property)
- Test: `tests/Sanduhr.App.Tests/ModalAutomationTests.cs`, `ThemeMatchSettingsTests.cs`

**Interfaces:**
- Consumes: `Modal.AfterChange`, `Modal.Opener` (Task 6); `ThemedDialog.Title` (Task 7).
- Produces: `public bool ThemeMatchService.FollowOnAsks`.

The pattern already exists in `DrawersSettingsViewModel.OnEnabledChanged` (`_ui.BeginInvoke(TurnOff)`): the handler returns, then the question runs and first checks that it still stands.

- [ ] **Step 1: Write the failing tests**

Add to `tests/Sanduhr.App.Tests/ModalAutomationTests.cs`:

```csharp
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
```

If `Assert.True(match.Service.FollowOnAsks)` fails in the third test, the widget's theme was not left as the person's own by Follow off: make it one the way the test at `ThemeMatchSettingsTests.cs:136` does, before setting `AskAddOrNew`.

- [ ] **Step 2: Run them and see them fail**

Run: `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~ModalAutomationTests"`
Expected: does not compile (`FollowOnAsks`). After adding only that property (Step 3's first edit), the first, third and fourth tests fail on `Assert.Empty(seen)` / `Assert.Equal(0, asked)`: the question ran inside `Toggle()`.

- [ ] **Step 3: Implement**

`src/Sanduhr.App/Services/ThemeMatchService.cs`, above `FollowOn()`:

```csharp
    /// <summary>True when Follow on will ask where the look goes: the widget's theme is one of the person's own. A built-in or a
    /// pack's theme gets a new theme with no question.</summary>
    public bool FollowOnAsks => !Following && ThemeMatch.Origin(ActiveKey) == ThemeOrigin.User;
```

`src/Sanduhr.App/ViewModels/ThemeMatchViewModel.cs`: replace `OnEdited` and `OnFollowChanged` with:

```csharp
    private void OnEdited(ThemeDesk next)
    {
        if (!_service.Following) { ApplyEdit(next); return; }
        // The edited control is still mid-update, and Edit asks where the change goes: the question waits until the change has
        // returned, or a UI Automation client would be held in its call (5.0 spec 6; Drawers' switch does the same).
        Modal.AfterChange(() => ApplyEdit(next));
    }

    private void ApplyEdit(ThemeDesk next)
    {
        var result = _service.Edit(next);
        Reload();   // Update or a new theme: the theme now; Cancel: the theme as it was
        if (!string.IsNullOrEmpty(result.Message))   // streamer: cant - the status names the theme the person typed or picked: the caption's "what you type yourself"
        {
            Status = result.Message;
            _followLine = false;
        }
    }
```

```csharp
    partial void OnFollowChanged(bool value)
    {
        if (_loading) return;
        if (value && _service.FollowOnAsks)
        {
            // Follow on asks where the look goes: after the switch's change has returned (5.0 spec 6).
            Modal.AfterChange(() => { if (Follow && !_service.Following) ApplyFollow(true); });
            return;
        }
        ApplyFollow(value);
    }

    private void ApplyFollow(bool value)
    {
        var result = value ? _service.FollowOn() : _service.FollowOff();
        Reload();   // a Cancel, or a theme that could not be written, puts the switch back
        Status = result.Message;   // streamer: cant - the status names the theme the person typed or picked: the caption's "what you type yourself"
        _followLine = false;
        if (result.Ok) Changed?.Invoke();
    }
```

Add `using Sanduhr.App.Views;` to the file.

`src/Sanduhr.App/ViewModels/LocalCcViewModel.cs`: in `OnRootToggled`, replace the `else` branch and what follows it inside the `try` with:

```csharp
            else
            {
                vault.SetRootConsent(root, false);
                // The check box is still mid-update: the question waits until its change has returned, or a UI Automation
                // client would be held in its Toggle call and never reach the dialog's buttons (5.0 spec 6).
                Modal.AfterChange(() => AskToErase(vault, root));
                return;
            }
            _ = RefreshAsync();
```

and add below `OnRootToggled`:

```csharp
    /// <summary>The stop-archiving question, asked after the check box settled. A root checked again in the meantime is archiving,
    /// so there is nothing to ask.</summary>
    private void AskToErase(VaultService vault, string root)
    {
        try
        {
            if (vault.IsConsented(root)) return;
            var res = ThemedDialog.Show(_owner, StopArchivingQuestion(root), StopArchivingDetail(root),
                MessageBoxButton.YesNo, ThemedDialogKind.Warning,
                primaryLabel: "Erase it", secondaryLabel: "Keep data");
            if (res == MessageBoxResult.Yes)
            {
                _ = PurgeRootAsync(vault, root);   // purge waits on the writer mutex — off the UI thread
                return;
            }
            _ = RefreshAsync();
        }
        catch
        {
            // The vault layer already logs faults — a UI-path exception here must never take down the Settings window.
        }
    }
```

- [ ] **Step 4: Let the existing theme-match tests wait for the posted question**

In `tests/Sanduhr.App.Tests/ThemeMatchSettingsTests.cs` (and `ThemeMatchServiceTests.cs` only where it goes through the view model): a test that sets `AskAddOrNew`, `AskWhere` or `AskName` to anything but the throwing default and then sets `Follow = true` or edits `svm.ThemeMatch.Editor` gets a `Pump();` on the line after that change, before its assertions. Tests on a built-in theme with the throwing default are unchanged: that path asks nothing and stays synchronous.

- [ ] **Step 5: Run**

Run: `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~ModalAutomationTests|FullyQualifiedName~ThemeMatch|FullyQualifiedName~StreamerUsageTests|FullyQualifiedName~AgentLedgerTests"`
Expected: all pass.

- [ ] **Step 6: Commit**

```bash
git add windows-dotnet/src/Sanduhr.App windows-dotnet/tests/Sanduhr.App.Tests
git commit -m "fix(windows): a question raised by a change opens after the change has returned"
```

---

### Task 9: A switch that acts through a command works for a client

**Files:**
- Create: `src/Sanduhr.App/Controls/CommandCheckBox.cs`, `src/Sanduhr.App/Controls/CommandToggleButton.cs`
- Modify: `src/Sanduhr.App/Views/ModsPage.xaml:147, 203, 248`, `WidgetPage.xaml:41`, `SetupWindow.xaml:188`
- Test: `tests/Sanduhr.App.Tests/ModalAutomationTests.cs`, `tests/Sanduhr.Tests/AppAutomationScanTests.cs`

**Interfaces:**
- Produces: `Sanduhr.App.Controls.CommandCheckBox : CheckBox` and `Sanduhr.App.Controls.CommandToggleButton : ToggleButton`. Their UI Automation `Toggle()` posts a click (which toggles the control and runs its `Command`) and throws `ElementNotEnabledException` when disabled.

A stock `CheckBox` or `ToggleButton` offers a client only Toggle, and Toggle changes `IsChecked` without running `Command`. Five controls keep their action on a command and bind `IsChecked` one way.

- [ ] **Step 1: Write the failing tests**

Add to `tests/Sanduhr.App.Tests/ModalAutomationTests.cs` (and `using Sanduhr.App.Controls;`, `using System.Windows.Controls.Primitives;`):

```csharp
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
        }
        finally { host.Close(); }
    }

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
```

Add to `tests/Sanduhr.Tests/AppAutomationScanTests.cs`:

```csharp
    [Fact]
    public void No_plain_checkbox_radio_or_toggle_button_acts_through_a_command()
    {
        // UI Automation's Toggle and Select change the value and never run a Command, so such a control does nothing for a
        // screen reader or an agent. Use controls:CommandCheckBox or controls:CommandToggleButton, or act on the value.
        var bad = new List<string>();
        foreach (var file in Files("*.xaml"))
        {
            var xaml = Regex.Replace(File.ReadAllText(file), "<!--.*?-->", "", RegexOptions.Singleline);
            foreach (Match m in Regex.Matches(xaml, @"<(CheckBox|RadioButton|ToggleButton)\b[^>]*>", RegexOptions.Singleline))
                if (Regex.IsMatch(m.Value, @"\sCommand\s*="))
                    bad.Add($"{Rel(file)}: <{m.Groups[1].Value}> with a Command");
        }
        Assert.True(bad.Count == 0, Environment.NewLine + string.Join(Environment.NewLine, bad));
    }
```

- [ ] **Step 2: Run them and see them fail**

Run: `dotnet test tests/Sanduhr.Tests --nologo --filter "FullyQualifiedName~AppAutomationScanTests"`
Expected: the new fact fails with five lines (three in `Views/ModsPage.xaml`, one in `Views/WidgetPage.xaml`, one in `Views/SetupWindow.xaml`).

The App tests do not compile until Step 3.

- [ ] **Step 3: Create the two controls**

`src/Sanduhr.App/Controls/CommandCheckBox.cs`:

```csharp
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls;
using System.Windows.Threading;

namespace Sanduhr.App.Controls;

/// <summary>
/// A check box whose action is its <c>Command</c> (its <c>IsChecked</c> is bound one way). A stock check box gives UI Automation
/// only Toggle, and Toggle flips the box without running the command, so a screen reader or an agent could not use it. Here Toggle
/// posts a click, as a button's Invoke does: the box toggles, the command runs, and a question the command asks cannot hold the
/// client's call (5.0 spec 6).
/// </summary>
public class CommandCheckBox : CheckBox
{
    protected override AutomationPeer OnCreateAutomationPeer() => new Peer(this);

    private void ClickAsAClient() => OnClick();

    private sealed class Peer(CommandCheckBox owner) : CheckBoxAutomationPeer(owner), IToggleProvider
    {
        void IToggleProvider.Toggle()
        {
            if (!IsEnabled()) throw new ElementNotEnabledException();
            owner.Dispatcher.BeginInvoke(DispatcherPriority.Input, new Action(owner.ClickAsAClient));
        }

        ToggleState IToggleProvider.ToggleState => owner.IsChecked switch
        {
            true => ToggleState.On,
            false => ToggleState.Off,
            _ => ToggleState.Indeterminate,
        };
    }
}
```

`src/Sanduhr.App/Controls/CommandToggleButton.cs` is the same with `ToggleButton` and `ToggleButtonAutomationPeer`:

```csharp
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls.Primitives;
using System.Windows.Threading;

namespace Sanduhr.App.Controls;

/// <summary>A toggle button whose action is its <c>Command</c>: UI Automation's Toggle posts a click, so the command runs
/// (see <see cref="CommandCheckBox"/>).</summary>
public class CommandToggleButton : ToggleButton
{
    protected override AutomationPeer OnCreateAutomationPeer() => new Peer(this);

    private void ClickAsAClient() => OnClick();

    private sealed class Peer(CommandToggleButton owner) : ToggleButtonAutomationPeer(owner), IToggleProvider
    {
        void IToggleProvider.Toggle()
        {
            if (!IsEnabled()) throw new ElementNotEnabledException();
            owner.Dispatcher.BeginInvoke(DispatcherPriority.Input, new Action(owner.ClickAsAClient));
        }

        ToggleState IToggleProvider.ToggleState => owner.IsChecked switch
        {
            true => ToggleState.On,
            false => ToggleState.Off,
            _ => ToggleState.Indeterminate,
        };
    }
}
```

- [ ] **Step 4: Use them in the five places**

Each file needs `xmlns:controls="clr-namespace:Sanduhr.App.Controls"` on its root element if it does not have it. Change only the element's name; every attribute stays, and a style applied by key (`ThemedCheckBox`, `LookPick`) applies to the subclass.

- `src/Sanduhr.App/Views/ModsPage.xaml:147`, `:203`, `:248`: `<CheckBox` becomes `<controls:CommandCheckBox` (these are self-closing).
- `src/Sanduhr.App/Views/WidgetPage.xaml:41`: `<CheckBox` becomes `<controls:CommandCheckBox`.
- `src/Sanduhr.App/Views/SetupWindow.xaml:188`: `<ToggleButton` becomes `<controls:CommandToggleButton`, and its closing `</ToggleButton>` becomes `</controls:CommandToggleButton>`.

- [ ] **Step 5: Run**

Run: `dotnet test tests/Sanduhr.Tests --nologo --filter "FullyQualifiedName~AppAutomationScanTests|FullyQualifiedName~SettingsSourceScanTests"`
Expected: PASS.

Run: `dotnet test tests/Sanduhr.App.Tests --nologo --filter "FullyQualifiedName~ModalAutomationTests|FullyQualifiedName~ModsPage|FullyQualifiedName~WidgetPageTests|FullyQualifiedName~SetupWindowTests|FullyQualifiedName~SetupLookTests"`
Expected: all pass. A test that looked a control up as `CheckBox` or `ToggleButton` still finds the subclass.

- [ ] **Step 6: Commit**

```bash
git add windows-dotnet/src/Sanduhr.App/Controls windows-dotnet/src/Sanduhr.App/Views windows-dotnet/tests
git commit -m "fix(windows): a switch that acts through a command runs it for a UI Automation client"
```

---

### Task 10: What's New, the changelog and the documents

**Files:**
- Modify: `src/Sanduhr.Core/WhatsNewCards.cs` (`Release500()`, `AnchorFor`, the stale comments at lines 12-13, 40, 48), `tests/Sanduhr.Tests/WhatsNewCardsTests.cs:11-27, 65-82`
- Modify: `CHANGELOG.md` (the `## Unreleased` section), `docs/PRIVACY.md:30, 45, 46, 51`, `README.md:74, 77`, `windows-dotnet/README.md:156-157, 176, 241, 250`, `windows-dotnet/docs/spec.md:86, 231, 533`, `docs/themes/AGENT_PROMPT.md:10`, `docs/superpowers/specs/2026-11-17-windows-5-0-umbrella.md`, `docs/BACKLOG.md`

- [ ] **Step 1: Write the failing card test**

In `tests/Sanduhr.Tests/WhatsNewCardsTests.cs`: in `Table_HasEveryReleaseNewestFirst` insert `"settings-agents"` after `"ready-made-looks"` in the expected id list. In `Release500_ShowsTheNotificationsCardAndTheLooksCard` expect `["agent-notifications", "ready-made-looks", "settings-agents"]` and add:

```csharp
        var settings = cards[2];
        Assert.Equal("Settings, grouped for every agent", settings.Title);
        Assert.Equal(SettingsPage.Notifications, settings.Destination);
        Assert.Equal(SettingsIndex.GlowWhere, settings.Anchor);
```

Use the member names the two cards above it are read with in that test (the destination page and the landing anchor).

Run: `dotnet test tests/Sanduhr.Tests --nologo --filter "FullyQualifiedName~WhatsNewCardsTests"`
Expected: FAIL: the id is not in the table.

- [ ] **Step 2: Add the card**

In `src/Sanduhr.Core/WhatsNewCards.cs`, append to `Release500()` a card in the shape of the two above it: version `"5.0.0"`, id `"settings-agents"`, title `"Settings, grouped for every agent"`, body `"The sidebar has an Agents group for Sources, Accounts, Claude Code and Notifications. Where the glow shows is on Notifications now."`, glyph `"\uE713"`, preview `WhatsNewPreview.None`, destination `SettingsPage.Notifications`. In `AnchorFor` add `"settings-agents" => SettingsIndex.GlowWhere,`. The body names no retired name, no Codex and no "Settings, Page" path, so `NamesCodex` and the path checks are untouched. Fix the comments at lines 12-13, 40 and 48 that say "Settings ▸ Usage ▸ Sources" to "Settings ▸ Sources".

Run the command from Step 1 plus `--filter "FullyQualifiedName~SettingsNamesTests"`.
Expected: PASS.

- [ ] **Step 3: The changelog**

In `CHANGELOG.md`, under `## Unreleased`:

- In `### Changed`, the first bullet's second sentence, "Where the glow shows stays on the Claude Code page.", becomes "Where the glow shows moved there too, under Where it shows."
- Add to `### Changed`:
  ```markdown
  - **Settings is grouped for every agent.** The sidebar has an Agents group (Sources, Accounts, Claude Code, Notifications) and a Pacing & usage group (Usage, Alerts, Publish usage); Mods & Widgets sits with Widget and Themes. The Claude Usage page is now called Usage, as on the Mac. Old links and `--settings` arguments open the same places.
  - **The Desk's glow spot is called Agent glow**, since it lights for every agent. Privacy's list of switches is headed "What agents can change".
  ```
- Add a `### Fixes` heading after `### Changed` (the released sections below use that heading) with:
  ```markdown
  - **The session archive list follows Sources.** Switching an agent on or off in Settings ▸ Sources adds or removes its row under Usage ▸ Overview at once, without reopening Settings.
  - **Sources names every source.** Its first line and its search result named only Codex.
  - **Dialogs can be found and answered by a screen reader or an agent.** Every dialog's window is named for what it asks. A question raised by a checkbox (stop archiving a folder, follow the widget theme, an edit to the followed look) opens after the change, so a UI Automation client is no longer held in its call. The meters switch, the pack switches, Compact mode and the looks in Set up Sanduhr now act when a client toggles them.
  ```

- [ ] **Step 4: The other documents**

- `docs/PRIVACY.md:45` and `:46`: "Settings ▸ Claude Usage" becomes "Settings ▸ Usage". Lines 30 and 51: "Settings ▸ Usage ▸ Sources" becomes "Settings ▸ Sources". Leave line 112 (the Mac's paragraph) and line 58.
- `README.md:74`: the path becomes "Settings ▸ Claude Code, on a folder's card, **Install…** beside Statusline". Line 77: "Install it from Settings ▸ Claude Code, on a folder's card, **Install…** beside MCP server".
- `windows-dotnet/README.md:156-157`: describe the sidebar as it is: six groups: General and Privacy; Agents (Sources, Accounts, Claude Code, Notifications); Pacing & usage (Usage, whose first view, Meters, is the 30-day meter history; Alerts; Publish usage); Widget (Widget, Themes, Mods & Widgets); Desktop; Help (About). Line 176: "moved here from Usage (then Claude Usage)". Line 241: say the choice is in Settings ▸ Notifications. Line 250: "(Widget group)".
- `windows-dotnet/docs/spec.md:86`: `Claude Usage` becomes `Usage` in the header list; `:231`: "the Usage refresh"; `:533`: the heading becomes `### 6.8 Where the glow lands` and its first paragraph gains "Chosen in Settings ▸ Notifications since 5.0."
- `docs/themes/AGENT_PROMPT.md:10`: "(Settings ▸ Claude Code ▸ a folder's card ▸ MCP server ▸ Install…".
- `docs/superpowers/specs/2026-11-17-windows-5-0-umbrella.md`, in "For the release paperwork", add after the spec 5 bullet:
  ```markdown
  - **Settings for every agent (spec 6).** No new data, destination, capability or file. Reviewer letter: nothing required; screenshots
    show the new sidebar (Agents; Pacing & usage). Store copy: the listing rewrite says "Usage", never "Claude Usage", and names the
    Agents group. Hosted privacy page: ask the hub for "Settings ▸ Usage" wherever it says "Settings ▸ Claude Usage" for Windows, and
    "Settings ▸ Sources" for "Settings ▸ Usage ▸ Sources". Trailer: the sidebar reads top to bottom as agents, pacing, widget, desktop.
  ```
  and in `## Open` delete the bullet about the three 4.9 smoke minors.
- `docs/BACKLOG.md`: add an entry after #11, in #11's format, titled "Settings for every agent: follow-ups", with these lines:
  - Hand checks on an installed test build (spec section 12): the sidebar read with Narrator; each search in the spec's table; `Sanduhr.exe --settings claudecode#glow-where` and `--settings claudeusage`; a Desk Pieces "Notifications settings…" press; a source switched on with Usage, Overview open; the stop-archiving question driven by a UI Automation client in another process (Toggle returns, the dialog is found by its name from the desktop root, "Keep data" is invoked).
  - The "Let Claude…" switches keep their words; renaming them is a cross-platform call.
  - For the Mac agent: PRIVACY.md's paragraph "The Claude Usage page (item 48)" describes the Mac's page under its old title; the Mac has no Agents group yet, and this layout is the one to match.
  - A blanket test that toggles every Settings control was left out: some switches write outside the scratch profile (Windows startup).

- [ ] **Step 5: Run and commit**

Run: `dotnet test tests/Sanduhr.Tests --nologo`
Expected: all pass.

```bash
git add windows-dotnet/src/Sanduhr.Core/WhatsNewCards.cs windows-dotnet/tests/Sanduhr.Tests/WhatsNewCardsTests.cs CHANGELOG.md README.md docs/PRIVACY.md docs/BACKLOG.md docs/themes/AGENT_PROMPT.md docs/superpowers/specs/2026-11-17-windows-5-0-umbrella.md windows-dotnet/README.md windows-dotnet/docs/spec.md
git commit -m "docs(windows): Settings for every agent in What's New, the changelog and the documents"
```

---

### Task 11: Verify the branch

**Files:** none, unless a run names one.

- [ ] **Step 1: The three suites**

Run, from `windows-dotnet/`:

```bash
dotnet test tests/Sanduhr.Tests --nologo
dotnet test tests/Sanduhr.Mcp.Tests --nologo
dotnet test tests/Sanduhr.App.Tests --nologo
```

Expected: all pass. Before this branch the counts were Core 5843, MCP 329, App 1790; each is the same or higher. For a failure in one of the four known intermittent App tests (Global Constraints), rerun that test once by name.

- [ ] **Step 2: The whole solution**

Run: `dotnet build Sanduhr.slnx --nologo -m:1`
Expected: `Build succeeded`, 0 errors. This is the only step that builds `tools/Sanduhr.RenderHarness`.

- [ ] **Step 3: The untouchables**

Run: `git diff --stat feat/windows-5-0-desk-looks -- windows-dotnet/src/Sanduhr.Mcp/Sanduhr.Mcp.csproj windows-dotnet/src/Sanduhr.App/Updates/UpdateChecker.cs mac vscode docs/appcast.xml` and `git diff --stat feat/windows-5-0-desk-looks -- windows-dotnet/tests | grep -i TrustBoundary`
Expected: both print nothing.

Run: `git status --short`
Expected: only `?? .playwright-mcp/` and `?? dist/`.

- [ ] **Step 4: Record**

Write the three test counts, the build result and the list of hand checks still open (Task 10's backlog entry) into the SDD ledger. Do not push and do not open a PR: PR #532 merges first, then this branch is rebased onto `main`, and both are the owner's.
