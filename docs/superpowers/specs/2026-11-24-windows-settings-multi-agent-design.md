# Settings for a multi-agent app, and the three 4.9 smoke minors: design (5.0 spec 6)

**Status:** approved by Este, 2026-11-25, with the group named "Pacing & usage" and section 6's dialog work
widened after the cause was found. Rulings made while writing are marked **Ruling**. Windows only.
**Umbrella:** `2026-11-17-windows-5-0-umbrella.md`. **Builds on:** `docs/settings-v2-windows/spec.md` (the
sidebar, the index, the aliases and the one-name-per-control contract), `2026-11-17-agent-notifications-design.md`
(the Notifications page, the glow for every agent) and `2026-11-20-desk-looks-design.md` (the neon glow).
**Decisions:** dashboard `p0mAFAw5J6GUjF1jovZN` (regroup and rename, not words-only, not a page per agent),
`f5cXIZtiA503goiDSeTS` (the sidebar, one rename), `FafmMZwAtiWTT71dmK8w` (the section moves and "Agent glow"),
`gl9qDKlRqmWbq8IEjPCX` (the rulings), `B8ubG68crqSmTQNW9Whn` ("Pacing & usage", the dialog's real cause and
the wider dialog work).

## 1. Intent

Settings was laid out when Sanduhr paced one Claude subscription. 4.9 and 5.0 added Codex, the Antigravity
CLI and agent notifications, and the layout still reads as a Claude app with extras:

- "Claude Usage" holds the sessions ledger and the session archive, which cover every agent.
- "Alerts" (limit warnings) and "Notifications" (an agent's turn ended) sit side by side as near-synonyms.
- "Accounts" means Claude accounts, while Codex and Antigravity are switched on under "Sources", in another group.
- The glow's placement lives on the Claude Code page, though the glow lights for every agent since spec 4.
- Privacy's "What Claude can change" needs a footnote to say that Claude means any agent.
- Sources introduces itself naming only Codex.

5.0 regroups the sidebar, retitles one page and moves one section, so nothing in the layout assumes Claude.
No control is added or removed, and no setting changes its key or its value.

Success: an any-agent user finds where agents are switched on and where their signals are tuned without
reading a Claude-named page, and every link written before 5.0 still lands on the right control.

## 2. Decided

- **Regroup and rename.** Same pages, same controls. Not a words-only pass and not a page per agent.
- **One page is retitled:** "Claude Usage" becomes "Usage", the Mac's word. Accounts, Alerts, Notifications
  and Sources keep their titles, and the group headings tell the near-synonyms apart.
- **The page's id stays `claudeusage`.** The `SettingsPage.ClaudeUsage` enum member is not renamed, so every
  old link and every `--settings claudeusage` argument works with no alias.
- **Where the glow shows moves to Notifications.**
- **The Desk piece "Claude Code glow" becomes "Agent glow".**
- **Privacy's heading becomes "What agents can change".**
- **Sources names every source it lists.**
- **The three 4.9 smoke minors are fixed here** (section 6).

## 3. The sidebar

| Group | Pages, in order |
|---|---|
| (none) | General, Privacy |
| Agents | Sources, Accounts, Claude Code, Notifications |
| Pacing & usage | Usage, Alerts, Publish usage |
| Widget | Widget, Themes, Mods & Widgets |
| Desktop | Desk, Desk Look, Message, Now playing, Weather, Watchers, Launcher, Drawers (unchanged) |
| Help | About |

- The "Extend" group goes away: Claude Code joins Agents, and Mods & Widgets joins Widget.
- Six groups, each page once, as today. Settings still opens on General.
- **The third group is headed "Pacing & usage"** (Este, 2026-11-25). The first sketch headed it "Usage".
  With the page retitled, that heading would be the same words as its first page's title. Settings v2
  avoided that repeat for "Desktop" and "Desk"; the "Widget" group, which has held the Widget page since
  slice 5, is the one group that repeats its page's title, and it is left as it is. Alerts under
  Pacing & usage still reads as limit warnings. Sentence case, as "Publish usage" under it.
- Moving a page between groups changes no link, no anchor and no search result: all three use page ids.

## 4. Names that change

| Where | Was | Becomes |
|---|---|---|
| Page title, `SettingsPage.ClaudeUsage` | Claude Usage | Usage |
| Sidebar group | Extend | (gone) |
| Sidebar group | Usage | Pacing & usage |
| Sidebar group | (new) | Agents |
| Desk piece, `SettingsNames.DeskGlow` | Claude Code glow | Agent glow |
| Claude Code page, the section under the folder cards | Claude Code glow | Claude Code hook |
| Privacy heading, `WhatClaudeCanChange` | What Claude can change | What agents can change |
| Privacy's page line, `PrivacyLine` | What Sanduhr sends off this PC, and what Claude can change on it. | What Sanduhr sends off this PC, and what agents can change on it. |
| Privacy intro, `AgentsIntro` | Claude means any agent that uses Sanduhr's MCP server. Claude reaches these through that server, and each needs it installed. | The switches below say Claude. They cover any agent that uses Sanduhr's MCP server, and each needs it installed. |
| Sources intro, `SourcesIntro` | The AI plans Sanduhr tracks. Codex is read from its own logs on this PC; nothing is sent anywhere. | The AI agents Sanduhr tracks. Codex and Antigravity are read from their own logs on this PC; nothing is sent anywhere. |
| Accounts, signed out, `SignedOutAccountsLine` | Claude Usage, Alerts and the meters fill in after you sign in. | Usage, Alerts and the meters fill in after you sign in. |

Rules for the table:

- **Display names only.** The piece key `glow`, the `claude_code_glow` settings keys, the design field
  `glow` and every anchor id other than the two in section 5 stay as they are. No migration.
- **Link titles follow the page title:** "Claude Usage settings…" becomes "Usage settings…" in every menu
  and button, through `SettingsNames.LinkTitle`.
- **Ruling: the Privacy intro is reworded, not dropped.** The switches under that heading still read
  "Let Claude…" on four pages ("Let Claude show watchers", "Let Claude change the Desk directly", "Let Claude
  style songs directly", "Let Claude read this folder's project totals"). They follow the Mac's words, and
  renaming them is the wider rename this spec declined. One line keeps the heading and its rows from
  disagreeing.
- **The Sources sentence is built from the source list** (`AgentSources`), so a source added later joins it.
  The sentence names the sources read from logs; Claude's plan is not one of them.
- **The retired-names table gains** "Claude Usage", "Claude Code glow" and "What Claude can change", each
  pointing at its new name. `SettingsNamesTests` then refuses them in any menu, tour step, What's New card
  or Settings label, so older cards and the tour are reworded in the same change.
- The comment at the top of `SettingsNames.cs` that says page titles stay as shipped is rewritten: a title
  may change when PRIVACY.md, the Store copy and the retired table change with it.

## 5. What moves between pages

### Where the glow shows: Claude Code to Notifications

- The sub-section "Where the glow shows" (the target choice, the screen edge, the monitor, the Desk piece's
  status line and the taskbar-flash caption) moves to Notifications, inside "Where it shows".
- Order inside "Where it shows": the five switches (Windows notification, Desk card, Glow when an agent
  finishes, Glow when an agent is waiting on you, taskbar flash), then "Where the glow shows", then Try it.
  Try it stays last, so a change of placement can be tried at once.
- The link button "Where the glow shows…" on Notifications goes away: the controls are now on the page.
- The anchor keeps its id, `glow-where`, on its new page.
- The Desk page's Pieces row for the glow links to `notifications#glow-where` and reads
  "Notifications settings…" (`SettingsNames.DeskPiecePage("glow")` answers Notifications).
- Streamer mode masks on the Notifications page whatever these controls masked on the Claude Code page.
- The controls' state moves with them. The Claude Code page's view model keeps only the hook's status.

### What stays on the Claude Code page

- A section headed "Claude Code hook" (`SettingsNames.ClaudeCodeGlowHook`, which the folder cards already
  use for the same thing) with the line that says which folders have the hook, and the
  "Notifications settings…" link.
- Its anchor is `hook`. The search words "hook", "hooks", "glow hook" and "notifications hook" answer with
  this section, and leave the Folders entry, so one row answers each word.

### Old links

| Old link | Lands on |
|---|---|
| `claudecode#glow-where` | `notifications#glow-where` |
| `claudecode#glow` | `notifications#notify-show` |

- Both are rows in `SettingsIndex.Aliases`. Neither old anchor stays in the index, which is what lets an
  alias fire.
- **Ruling: `claudecode#glow` lands on Notifications, Where it shows,** not on the hook section. A link
  written before 5.0 to that anchor meant the glow's switches, and spec 4 moved those to Notifications.

### What does not move

- The sessions ledger, the session archive and the meter history stay on Usage. The new title fits them.
- Each agent's switches stay on Sources; Claude's accounts stay on Accounts.
- Limit warnings stay on Alerts; agent turn signals stay on Notifications.

## 6. The three 4.9 smoke minors

### The archive list picks up an agent without reopening Settings

- **Seen:** with Settings open, switching an agent on under Sources does not add its row to Usage, Overview,
  Session archive. The row appears after Settings is closed and reopened.
- **Cause:** `LocalCcViewModel.RebuildRoots` runs once, in the constructor.
- **Wanted:** the list follows the sources while Settings is open. Switching a source on adds its row,
  switching it off removes it, in either order and any number of times.
- The rebuild reads consent and never writes it. A row that was on stays on, and a new row shows the consent
  the vault already holds for it.
- A rebuild while a purge or the stop-archiving question is open does not drop or duplicate a row.

### Sources names more than Codex

- **Seen:** the Sources page's intro and its search row name only Codex.
- **Wanted:** the intro as in section 4. The search row is titled "Sources" (`SettingsNames.SourcesTitle`)
  and answers "codex", "antigravity", "agy", "OpenAI", "Google" and "activity only" as well as today's words.
- The page keeps a trademark notice for every name it shows (Store test 10.1.4.4).

### An agent can answer the stop-archiving question, and every other one

**Seen:** in the 4.9 smoke, the "Stop archiving …?" question's two buttons ("Erase it", "Keep data") were
reported as not exposed to UI Automation.

**Found (2026-11-25, a throwaway test over the real dialog, since deleted):**

- **The buttons are exposed.** Both are named by their labels, both answer Invoke, and they carry the ids
  `PrimaryButton` and `SecondaryButton`.
- **The dialog has no name.** `ThemedDialog` is the only window in the app with an empty `Title`, so a
  client cannot find it by name. An owned dialog is a top-level window in the UI Automation tree, never a
  child of Settings, so a client that searches under Settings does not find it either.
- **The question opens inside the checkbox's own call.** WPF posts a button's Invoke and returns at once,
  but it runs a checkbox's change inside the Toggle call. The archive checkbox asks its question in that
  change, so the client's Toggle does not return while the question is up, and a client that works one call
  at a time, which an agent is, never gets to the buttons. Measured: a checkbox's handler had run when
  Toggle returned; a button's had not when Invoke returned.
- **A checkbox that acts through a command does nothing for a client.** Five controls keep their action on
  a `Command` and show their value one way: the meters switch and the two pack switches on Mods & Widgets,
  the compact switch on Widget, and the look cards in Set up Sanduhr. A checkbox offers UI Automation only
  Toggle, and Toggle flips the box without running the command. Measured: after Toggle the box read checked
  and the command had run 0 times, for a checkbox and for a toggle button.
- **The inventory found two more questions asked inside a change.** Desk Look's "Follow the widget theme"
  switch asks where the look goes, and each edit in the look editor under it (a font, six colors, the plate
  box) asks again, with a second question for a new theme's name. Drawers' own switch already waits until
  its change has settled, and is the model.
- **Not yet shown from outside the app.** Nothing built here is launched on this PC, so a real client
  against a real window waits for an installed test build (section 12).

**Wanted.** Every window Sanduhr opens can be found, read and answered through UI Automation, by a person's
screen reader or by an agent driving the app, and no step leaves the client waiting:

1. **Every window has a name that says what it is.** `ThemedDialog`'s name is its question, the text of its
   title line. The dialogs titled only "Sanduhr" today (the archive consent, the MCP consent, the Claude
   Code folder consent) take the words of their own heading. No two different dialogs share a name.
2. **A dialog's message is readable from the window.** The window's description (its UI Automation help
   text) is the message under the title, so one read of the window gives the question and its consequence.
3. **Buttons keep stable ids.** `PrimaryButton`, `SecondaryButton` and `TertiaryButton` on `ThemedDialog`
   are part of what an agent relies on, and a test pins them. A hidden button is not in the control view.
4. **A question raised by changing a value opens after the change returns.** This covers every checkbox,
   switch, radio button, combo box, slider and text box, whoever changed it. The control shows the new value
   at once, the question follows, and an answer that undoes the change puts the control back. Questions
   raised by a button or a menu command stay as they are: WPF already posts those.
5. **One door for modal windows.** Every modal window opens through one helper. A test reads the App's
   source and refuses a `ShowDialog()` or a `MessageBox.Show` anywhere else, and tests replace the helper
   with a recorder, so a test can press a control and see what would have been asked without a window
   blocking it.
6. **Every modal call is inventoried.** There are 48 today across 23 files, plus seven file and folder
   pickers. The plan lists each with what triggers it (a button, a menu command, a value change, startup).
   Each one triggered by a value change is moved behind rule 4 and gets a test that makes the change through
   the control's UI Automation pattern and checks that nothing was asked before the call returned and that
   the question was asked after. The inventory (2026-11-25) found three: the archive checkbox, the Follow
   switch and the look editor's edits. Everything else starts from a button, a menu or startup.
7. **A checkbox or toggle acts when a client toggles it.** The five controls whose action is a command run
   that command when UI Automation toggles them, exactly as a click does, and the run is posted like a
   button's so a question it asks does not hold the call. A test reads the App's XAML and refuses a plain
   checkbox, radio button or toggle button that carries a `Command`.

The archive checkbox is the first case of rule 4. Its behavior is otherwise unchanged: unchecking stops the
archive at once, the question offers to erase what was kept, and "Keep data" leaves the box unchecked. The
Follow switch and the look editor keep theirs too: Cancel puts the switch or the edited value back.

Out of this section: a blanket test that flips every control in Settings. Some switches write outside the
scratch profile (Windows startup), so the inventory and its per-site tests carry the guarantee.

## 7. Search, links and guards

- **Search lands where the words now live:**

| Typed | First result |
|---|---|
| notifications, agent notifications | the Notifications page |
| alerts, limit alerts, limit warnings | the Alerts page |
| usage, claude usage | the Usage page |
| where the glow shows, agent glow | Notifications, Where the glow shows |
| codex, antigravity | Sources |
| hook, glow hook | Claude Code, Claude Code hook |
| agents | Privacy, What agents can change (today's boost, kept) |

- Bare "glow" lists both glows, Notifications' "Where the glow shows" and Desk Look's "Neon glow". Neither
  is promised first place.
- Alerts gains the search words "limit alerts", "limit warnings" and "usage alerts". Search rows and
  "Alerts settings…" links show a title without its group, and these words cover that.
- Every anchor in the index is marked in the XAML and the reverse, as `SettingsIndexTests` checks today.
- Where a test pins a page's Tab order today, the pin is updated for the moved controls. The moved controls
  are reached by Tab in the order section 5 gives.
- Guards that pin the old layout change with it: the group list and `GroupTitle` in `SettingsNamesTests`,
  `SettingsIndexTests` and `SettingsModsIndexTests`; the glow link in `DeskPiecesSettingsTests`,
  `DeskSplitPagesTests` and `NotificationsPageTests`.
- New guards: no group heading other than "Widget" equals the title of a page in it; each alias in section 5 resolves; the
  three renamed names are in the retired table; every window has a name; no modal window opens outside the
  one helper (section 6).

## 8. Words outside Settings

Changed in the same build:

- **The welcome tour:** "The Usage page shows your Claude Code tokens by day and project…", the Mac's sentence.
- **The archive consent dialog** (`VaultConsentDialog.xaml`): "…in Settings, Usage, Overview."
- **The MCP's two hints** in `ToolLogic.cs` that point at "Settings, Claude Usage, Overview", and the MCP
  tests that pin them. Strings only: `Sanduhr.Mcp.csproj` and `TrustBoundaryTests` do not change.
- **The render harness scenarios** under `tools/` that name the page.
- **`docs/PRIVACY.md`:** the two Windows rows that say "Settings ▸ Claude Usage". The paragraph headed
  "The Claude Usage page (item 48)" is the Mac's and is left for the Mac agent.
- **`README.md`, `windows-dotnet/README.md`, `windows-dotnet/docs/spec.md`:** the sidebar, the page title and
  the glow's home.
- **`docs/themes/AGENT_PROMPT.md`:** its path to the MCP install was stale before this; it now names the
  Claude Code page.
- **`CHANGELOG.md`** under Unreleased, and **one What's New card** for 5.0 that says the sidebar has an
  Agents group and that where the glow shows is on Notifications. It does not name the old page title: a
  card may not use a retired name (the retired-names guard refuses it), and the changelog carries the
  rename. Its Show me opens `notifications#glow-where`.

Carried to the release paperwork, as lines added to the umbrella's "For the release paperwork":

- **Store copy.** The live copy in the Store Listing Console says "Claude Usage". The listing rewrite uses
  "Usage" and the new group names.
- **Hosted privacy page.** No new data, destination, capability or file, so `docs/store/hub-privacy-5.0.0.md`
  gains no paragraph. The hub issue asks for "Settings ▸ Usage" wherever the hosted page says
  "Settings ▸ Claude Usage" for Windows.
- **Reviewer letter.** Nothing required. Screenshots taken for the listing show the new sidebar.

Left as they are: the dated files under `docs/store/` (listing copy, release notes and reviewer letters of
past versions) and the dated plans and specs. They record what shipped.

## 9. The Mac

Nothing under `mac/` changes. For the Mac agent:

- The Mac's page is already titled "Usage". Its sidebar has no Agents group, no Sources page and no
  Notifications page; when it gains them, this layout is the one to match.
- "Agent glow" is a Windows name for the Desk piece. The Mac keeps "Claude Code glow hook" for the hook,
  which is still Claude Code's.
- The PRIVACY.md paragraph headed "The Claude Usage page (item 48)" describes the Mac's page under its old
  title.

## 10. Out of scope

- Renaming the "Let Claude…" switches, Accounts, Alerts, Notifications or Sources.
- A page per agent, or any new page.
- Renaming `SettingsPage` members, settings keys, anchor ids beyond section 5, or the piece key `glow`.
- The waiting signal for Codex, more sources, and the Gemini meter (after 5.0, as the umbrella says).

## 11. Constraints for the build

- Windows code only. Never edit `mac/` or `vscode/`. Never touch `docs/appcast.xml`.
- `Sanduhr.Mcp.csproj`, `TrustBoundaryTests` and `Updates/UpdateChecker.cs` do not change.
- CRLF working tree, LF index: no `sed -i` on a tracked file.
- A dev build shares data folders with the installed app, so nothing built here is launched on this PC.
  Launch checks run on CI.
- Verifying the branch means all of: `dotnet test` on `tests/Sanduhr.Tests`, `tests/Sanduhr.Mcp.Tests` and
  `tests/Sanduhr.App.Tests`, and `dotnet build Sanduhr.slnx --nologo -m:1`, which is the only step that
  builds `tools/`.
- Nothing committed names a home path, an employer or a person.
- **Branch:** `feat/windows-5-0-settings-agents`, cut from `feat/windows-5-0-desk-looks`, because both edit
  `SettingsNames.cs`, `SettingsIndex.cs` and the Desk page. It is rebased onto `main` after PR #532 merges,
  and its PR opens then.

## 12. Testing

- **Core:** the sidebar's groups and order; page and link titles; the retired table; the two aliases through
  `Resolve`, `Check` and `ParseLink`; the search table in section 7; `DeskPiecePage` and `DeskPieceName` for
  `glow`; the Sources sentence against `AgentSources`.
- **App:** the Notifications page holds the moved controls, in the pinned Tab order, named for UI Automation;
  the Claude Code page holds the hook section and no glow placement; the Desk Pieces row's link; the archive
  list following a source switched on and off; `ThemedDialog`'s name, description, button names and button
  ids in all three shapes; every other dialog's name; the archive checkbox, the Follow switch and a look-editor edit, changed
  through their UI Automation patterns with nothing asked before the call returns; the five command switches
  toggled through UI Automation with their command run once; the source checks for the one modal helper and
  for a command on a plain checkbox; streamer masking on the moved controls and on a dialog's name.
- **MCP:** the two hint strings.
- **By hand, on an installed test build:** the sidebar read top to bottom with Narrator; Search for each row
  of the table in section 7; `Sanduhr.exe --settings claudecode#glow-where` and `--settings claudeusage` from
  a terminal; a Desk Pieces "Notifications settings…" press; a source switched on with Usage, Overview open
  in the same Settings window; the stop-archiving question driven by a UI Automation client in another
  process: uncheck the box with Toggle, see the call return, find the dialog by its name from the desktop
  root, read its description, invoke "Keep data".
