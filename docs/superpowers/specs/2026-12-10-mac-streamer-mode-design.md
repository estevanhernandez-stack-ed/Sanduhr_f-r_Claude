# Mac streamer mode and codenames

Date: 2026-12-10. Status: draft for Este's approval. Surface: `mac/` only. Bound project: Sanduhr (macOS).

## Intent

Windows Sanduhr has had streamer mode since 4.0: one switch that turns every account, folder and project name the
app shows into a stable codename ("Dune Fox"), so the widget, the Desk and Settings can sit in a stream, a screen
share or a recording without exposing anything, while the live numbers stay real. The Mac has no masking at all
(`docs/mac-widgets-spec.md` says so outright). The goal is parity: the Mac hides what Windows hides, by the same
rules, so a user moving between the two apps meets one behavior. Mac 2.50.0 already matched Windows' name and looks;
this is the largest parity gap left.

## Goals

- One switch, off by default, in three places: a new Settings ▸ Privacy page, the menu bar menu, and the widget's
  right-click menu. While on, the menu bar shows that it is on (see Settings and indicators).
- Every name Windows codenames is codenamed on the Mac too, wherever the Mac shows it: the widget, the Desk, the
  notch island, Settings, notifications, the Claude Code statusline.
- The codename book behaves as on Windows: drawn codenames stay put across launches; **Shuffle codenames…** redraws
  them; **Rename…** sets your own under the same rules; **Show the real name** keeps a chosen name visible.
- Meeting titles, a Mac-only surface, become a generic "Meeting" while on (Este, 2026-12-10).
- The weather place search reads as region and country while on (Windows f04d004f).
- A coverage test makes a new name-showing call site fail CI until it declares how streamer mode treats it.

## Non-goals

- Detecting OBS or screen capture. Windows is manual only, and so is the Mac.
- Masking MCP answers. Windows leaves them real by Este's ruling; they become part of a conversation, not a screen.
- Masking CSV exports. They keep real names, with Windows' caption "Exports keep real names."
- Masking what the user types (Desk messages, a weather nickname, an account label they are typing), Claude Code's
  own screen, system dialogs (Save panel, Finder), claude.ai's sign-in pages, or what Claude proposes for the Desk.
  These match Windows' "What streamer mode cannot hide" list, which the Privacy page states.
- Songs and artists in Now playing stay as they are, as on Windows.
- Changing demo mode. It stays a separate debug switch with made-up data; streamer mode never swaps in fake data.
- Changing stored data. Streamer mode masks at display time only. The vault, history and the per-account
  `ProjectNamesChoice` (hidden `p-<sha10>` names written at ingest) are untouched.

## Anti-goals

- A real name leaking into what a process outside the app *shows on screen* because of streamer mode's own files:
  `streamer.json` carries codenames and hashed references only, and `band.json` carries masked watcher titles while
  on. `seats.json` is exempt and keeps its real paths and labels (builder's call, below): it is a lookup file the
  statusline, the meters mod and the MCP server key on by real folder path, as Windows' `seats.json` does, and the
  statusline masks what it prints through `streamer.json`.
- Codenames that drift: the same folder must not read "Dune Fox" today and "Iron Owl" tomorrow without a Shuffle.
- A half-masked screen: a Settings page that masks some rows and not others with no banner saying what it covers.
- Masking that changes layout or truncation so much that a stream looks broken.

## Constraints

- Never edit `windows-dotnet/`; read it for the rules. The Windows sources are `Sanduhr.Core/Codenames.cs`,
  `Sanduhr.Core/StreamerMask.cs`, `Sanduhr.Core/StreamerFile.cs`, `Sanduhr.Core/WeatherPicker.cs`,
  `App/Services/StreamerService.cs`, and the reach table in `docs/settings-v2-windows/spec.md` §272-345.
- CI runs `swift test` on macos-15: keep SwiftUI bodies small.
- The book holds real names. It lives only in the app's Application Support folder, mode `0600`, never in a file
  any script reads, and Reset Sanduhr… removes it.
- Nothing committed names a home path or a person; tests use made-up names.

## Approaches considered

- **A. Faithful port (picked by Este).** A Swift masking service mirroring Windows: same categories, pool, drawing
  method, Rename and Shuffle rules, a per-call-site marker and a coverage test. Most work (about two weeks), but the
  rules match Windows exactly and future features can't leak silently.
- **B. A lighter demo mode.** Reuse demo mode's filters to hide cards and blank names. An evening of work, but no
  codenames, so no Rename, Shuffle or allowlist, and a Usage tab of identical "a project" rows. Fails parity.
- **C. Reuse the hidden-names option** (`ProjectNamesChoice.hidden`). Masks at the source by storing hashes, so
  it is one-way (real names are never stored and can't come back) and rewrites history. Wrong for a display switch.

## Design

### The codename model (port of `Codenames.cs`)

- **Pool:** Windows' 14 × 14 word lists and deny list, copied verbatim so both platforms draw from the same words.
  Past 196 pairs a numeral is added ("Dune Fox 2").
- **Drawing:** HMAC-SHA256 with a per-install 32-byte salt over (category, real name), stepping past codenames
  already in use. One shared used-set across categories. Same algorithm as Windows; the salt is per machine, so the
  two platforms draw different codenames for the same folder, and that's fine.
- **Categories:** Account, Folder, Project, Skill, Repo, Runner, Host, City, AddOn. Windows' Email category exists
  in the enum for file parity, but the Mac shows no emails, so nothing uses it.
- **Keys:** the real string trimmed, per category; a folder's key is its full path lower-cased.
- **One directory, one codename (builder's call).** The category follows what the surface shows. A surface that
  shows a project's leaf name (Usage rows in `names` mode, notifications, turn cards, Mods) masks it as **Project**,
  keyed by the lower-cased leaf. A surface that shows a path (Settings folder cards, Usage rows in `full` mode, path
  text) masks the path as **Folder**, keyed by the full path, and masks the leaf inside it as Project, so the leaf a
  viewer sees reads the same codename everywhere. Rows the vault already stores as hidden `p-<sha10>` codes are not
  real names: they stay as they are (`// streamer: notname`).
- **Book:** `~/Library/Application Support/Sanduhr/codenames.json`, `0600`: `{schema_version, salt, maps, chosen,
  shown}` exactly as Windows lays it out. On load, untrusted entries are dropped one by one, not the whole file.
  Created the first time streamer mode turns on.
- **Default allowlist:** `sanduhr-meters`, `sanduhr`, `inline`, as on Windows.
- **Shuffle:** asks first; a new salt, the map cleared; the allowlist and named codenames survive.
- **Rename:** at most 32 characters (24 for a folder, the statusline's cut); unique ignoring case; no control,
  format, private-use, invisible or non-space whitespace characters; never equal to a real name the app hides, a
  folder's leaf with or without its dot, the statusline's label for it, or the Mac user name (`NSUserName()` and the
  full name from `NSFullUserName()`); blank draws a new one; a real name that later matches a named codename sends
  that row back to a drawn one.

### The masking service (port of `StreamerMask.cs`)

One type, `StreamerMask`, reached through a shared `StreamerMode` that holds the switch and the book. Every
name-showing call site goes through it:

- `name(_ category, _ real)`: the codename when on, the real name when off or shown.
- `omit(_ value)`: blanks a value that has no masked form, such as a full path in a tooltip.
- `folder(_ path)` and `folderName(_ path)`: codename for a folder by its full path.
- `paths(in text)`: rewrites free text so `~/…/leaf`, `/Users/<name>/…/leaf` and `/Volumes/<vol>/…/leaf` show the
  leaf's codename, and the user name never appears.
- `weatherName(place, nickname)`: the nickname if set (the user typed it), else the city's codename.
- `meeting(_ title)`: "Meeting" when on (Mac-only).
- `watchers(_ cards)`: a runner card's runner gets its codename; other cards get only their paths masked.

Every call site carries a `// streamer: masked | key | notname | export | demo — why` comment. A
`StreamerReachTests` suite scans `mac/Sources` for name-showing APIs and fails on any call site without a marker,
as Windows' `StreamerReachTests` does. A sweep test renders the masked surfaces with a sentinel real name and
fails if it appears anywhere.

### What each Mac surface becomes

| Surface | While on |
|---|---|
| Account labels: widget chip, menu bar menu, Accounts page, the Desk's Claude line | Account codename |
| Usage ▸ Overview projects, Trends top projects, Sessions table | Project/folder codename |
| Session row tooltips with full working paths | Omitted |
| Mods ▸ Largest projects; work-seat names | Codename |
| Agent notifications ("alpha, 4m 12s") and turn cards | Project codename (wrap the notifier's `projectName` closure) |
| Watchers: runner cards, agent watcher titles with paths | Runner codename; paths masked; titles otherwise as written |
| Desk meetings piece and the notch's next meeting | "Meeting", time kept |
| Weather piece | Nickname, else city codename |
| Weather place search results | "Region, Country", numbered when two read the same; a place with neither keeps its codename; an allowlisted city keeps its name; results don't write to the book |
| Claude Code folder paths in Settings (shown as `~` paths) | Folder codename |
| Widget packs and companions made on this Mac | AddOn codename (Windows 4.7) |
| CSV exports (Sessions, Meters) | Real names, with "Exports keep real names." |
| MCP answers, songs, Desk messages, nicknames, Claude-written text | Unchanged |

### Processes outside the app

- **Statusline (builder's call):** on the Mac its lead segment is the *account* label from `seats.json`, not a
  folder name, so it shows the **account** codename, matching the widget chip. The app writes
  `~/Library/Application Support/Sanduhr/streamer.json`: `{schema_version, on, accounts: {ref: codename},
  shown: [ref]}`, where a ref is the first 8 hex digits of SHA-256 of the seat's `account_ref`, and a shown ref is
  an account ticked Show the real name. There is no `folders` map: nothing on the Mac statusline would read it. No
  real name goes in. `integrations/sanduhr_statusline.py` reads it as Windows' script does:
  - file **missing** (streamer mode never turned on): the real label, as today;
  - `on: false`: the real label;
  - `on: true`: the codename for the seat's ref, or the real label for a shown ref;
  - present but malformed, of another schema version, or `on: true` with no entry for the ref: **no label**
    (fail closed once streamer mode has been used).
  Written the first time streamer mode turns on and on every change after.
- **`band.json` (meters mod watchers):** written with masked watcher titles while on.
- **`desk-state.json`:** unchanged except that it never gains a real name it didn't already carry.
- **MCP server:** no change (non-goal). `mcp-access.json` gains nothing.
- **`snapshot.json`:** no streamer field, as on Windows.

### Settings and indicators

- A new **Privacy** page (`SettingsPage.privacy`) after Notifications: the switch, a line on what it covers, the
  "What streamer mode cannot hide" list, **Show the real name** (a list of hidden names, each row showing its
  codename, a checkbox and **Rename…**; while streamer mode is on the list shows codenames only), and
  **Shuffle codenames…**. Settings search finds it by "streamer", "privacy", "codename", "obs" and "stream".
- While on: the menu bar menu's switch is checked and its status line reads "Streamer mode on"; the widget's
  account chip shows an eye-slash spoken "Streamer mode on"; every Settings page that masks something shows a
  one-line banner.
- Reset Sanduhr… removes `codenames.json` and `streamer.json`.
- What's New card for the release that ships it; `docs/PRIVACY.md` gains the Mac rows.

## Calls made at the builder check (Este to confirm while reading)

1. `seats.json` keeps real paths and labels; only what the statusline prints is masked.
2. The Mac statusline shows the account codename; `streamer.json` has an `accounts` map and no `folders` map; a
   missing file means real labels (streamer mode never used), a broken one means no label.
3. A directory reads one codename everywhere: leaf names mask as Project by leaf, paths as Folder with their leaf
   masked as Project; stored `p-<sha10>` codes stay as they are.

## Left to the builder

- Plan slicing (Windows built it as slice 7 of Settings v2; the plan at
  `docs/superpowers/plans/2026-10-26-settings-v2-slice-7.md` is a good template).
- The scan rules for the reach test (which APIs count as name-showing), tuned to Mac call sites.
- Exact banner copy per page, in the app's voice.
- Where the eye-slash sits if the chip is hidden in compact mode.
