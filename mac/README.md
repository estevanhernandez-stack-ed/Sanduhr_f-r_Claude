# Sanduhr Desk — macOS (SwiftUI)

Native Mac rewrite of the legacy Python/tkinter widget (`sanduhr.py`, removed from the tree on
2026-09-13 and kept at git tag `legacy/python-v2.3.0`). Feature parity
plus real vibrancy, SF Pro, and no dock icon.

New to Sanduhr? The [setup guide](../docs/setup-guide.md) walks through signing in, the Desk, the notch,
accounts and Claude Code, one task at a time.

## Build

Requires macOS 14+ and Xcode 15+ command-line tools (`xcode-select --install`).

```
./build.sh                 # release build → Sanduhr.app, universal (arm64 + x86_64)
SIGN_IDENTITY=- ./build.sh # same, ad-hoc signed (no Developer ID needed)
./build.sh --debug         # native-arch debug build (faster iteration)
./test.sh                  # swift test, with the SDK and plugin paths the command line tools need
```

Smoke tools for a running dev build (window shots, the UI tree as YAML, scenarios): see
[smoke/README.md](smoke/README.md).

Run the result:

```
open Sanduhr.app
```

## Release

Signed, notarized releases are built by GitHub Actions; setup and steps are in
[docs/mac-release.md](../docs/mac-release.md).

## Package as a drag-install DMG

For the classic "drag the app onto Applications" experience:

```
./make-dmg.sh              # builds app if needed, produces Sanduhr.dmg
./make-dmg.sh --skip-build # reuse existing Sanduhr.app
```

`open Sanduhr.dmg` mounts a window showing the app next to an Applications
alias — drag across to install, eject the DMG, done. Uses only `hdiutil` +
`osascript`, no Homebrew or extra tools.

## First run

A new install opens **Set up Sanduhr** first (see that section). With **Track my AI usage** ticked and no key saved, the sign-in sheet follows: click **Sign In to Claude…** on it. Sanduhr opens claude.ai's own sign-in in a
window of its own; once you're signed in, it keeps the session key and closes the window. The
window's web view stores nothing: its cookies live in memory for that one sign-in and are gone
when it closes, and no key, cookie or page is logged.

- **Signed up with Google?** Continue with Google finishes in the window (#357): Google's popup
  opens in a small window of its own, built from the configuration WebKit passes in, so it keeps
  `window.opener` and the cookie store and hands the result back to claude.ai, then closes. Loading
  the popup in the main view instead is what used to leave Google's page white. If a Google page
  still sits blank for 4 seconds, a panel covers it with the steps: sign in in your browser, copy
  the `sessionKey` cookie, and paste it (**Open claude.ai in Browser**, **Paste a Key Instead**).
- **Paste instead:** every sign-in window and the welcome sheet have **Paste a Key Instead**,
  which opens Settings → Accounts with the key field showing; **How do I find this?** under it
  has the plain Chrome and Safari steps for copying the `sessionKey` cookie.
- The same window signs in a new account (**Add Account…**, **Sign In to Claude…**) and an
  account whose session expired (**Sign In Again…** on its page; a signed-in account shows a green Signed in pill and offers **Replace Sign-In…** under Change Sign-In instead; the widget says "Session
  expired — sign in again").

Where the key is stored depends on the build:

- **Release builds** (signed with the Developer ID, as every published release is): the
  macOS Keychain, as generic-password items under service `com.626labs.sanduhr` (accounts
  `sessionKey` and `cf_clearance`), readable after first unlock with no Touch ID prompt. The
  item trusts Sanduhr's signature, so updates read it without asking. Updating from 2.3.1 or
  earlier moves the key out of the old file once: Sanduhr writes the Keychain, reads it back,
  and only then deletes the file; if anything fails it keeps the file and carries on with it.
- **Dev builds** (`./build.sh --debug`, ad-hoc signed): a permissions-restricted plaintext file
  at `~/Library/Application Support/Sanduhr/credentials.json` (mode `0600`, readable only by
  your user account). Every ad-hoc rebuild has a new signature, which would make the Keychain
  ask for your login password each time. `SANDUHR_KEYCHAIN=1` in the environment forces the
  Keychain on a dev build to test that path; expect that prompt after a rebuild.

`smoke/smoke state` reports which one is in use as `credentials_store`.

### Accounts

Sanduhr keeps named Claude accounts (2.4.0+, ported from Windows 2.2). One is active: only it
is shown and fetched every 5 minutes. **Settings, Accounts** lists them with the active one
marked; for the selected account it has the key fields (Save), Rename, Sign Out, Remove
Account and Make Active, and **Add Account…** takes a label (1 to 32 letters, digits, spaces,
underscores or hyphens) and a key. With two or more accounts the widget's title area shows
the active label as a chip (click it for the next account), the widget and menu bar menus gain
an **Accounts** submenu (each account, then Manage Accounts…), and Desk's claude line starts
with the label. The notch stays as it is. A switch never needs a relaunch: the meters clear,
"Switching account…" shows, and the new account's history and numbers load.

- **Slots.** Each account has its own pair in the store the build uses (Keychain or file),
  `sessionKey:{label}` and `cf_clearance:{label}`, the Windows slot names. Updating from 2.3.x
  moves the single saved key to an account called **Personal** (written, read back, and only
  then the old slots deleted). A fresh install creates Personal with the first key saved.
- **Registry.** The labels and the active one are in the app's defaults (`accounts`,
  `activeAccount`), so menus and Settings never touch the Keychain to list them.
- **History.** One file per account, `history.{label}.json`; the old `history.json` becomes
  Personal's once. Rename moves the file, Remove deletes it, Sign Out keeps it. Each keeps 30
  days of readings (item 43), unless that account's Meter history is Off (below).
- **Data (item 44).** Settings, Accounts, Data holds each account's Meter history, Claude Code
  folder, Claude Code activity (`off`/`live`/`record`), Project names (`names`/`hidden`/`full`)
  and Share with your agents (`off`/`meters`/`activity`), in defaults `accountData`
  (`{label: {activity, names, share, folder}}`, missing means the default: nothing linked,
  tracked or shared, names). They follow Rename and go with Remove. Folders are found in the
  home folder (`.claude`, `.claude-*`, and `CLAUDE_CONFIG_DIR` when set) when they hold
  `projects/` or their `.claude.json` (inside it for any other folder; for `~/.claude`, the
  placement rule below); Choose… takes any folder that looks like one. One folder per account, one account
  per folder; a folder linked elsewhere moves only after a confirmation. The suggestion compares
  `oauthAccount.organizationUuid` (the only field decoded) with the account's organization, in
  memory. Sharing goes to the MCP server through `mcp-access.json` (item 47, see Claude Code integrations).
- **Live Claude Code activity (item 45).** With activity Live only or Keep a record and a linked
  folder, the widget reads that folder's session logs (`projects/<project>/**/*.jsonl`, nested
  subagent transcripts included) for the shown account and puts a small "+Nk" before a card's
  percent: the input and output tokens Claude Code used in that limit since the last refresh
  (opus, sonnet and haiku models map to the Opus, Sonnet and All Models weekly cards, as on
  Windows). claude.ai's numbers lag by minutes and the widget asks every 5; the badge covers
  both. It starts again from zero at each refresh and grows with a scan every 30 seconds, off
  the main thread; the scan walks the logs with their attributes read in bulk (`logFiles(under:)`,
  one read per directory, not a stat per file), as the vault's walk and the per-seat activity check
  do (BACKLOG #7). `CCLogReader` is a port of Windows `CcLogReader` (worktree and subfolder
  folding for project names, burn for a local day, by model, by project, by skill); it reads
  only the timestamp, model, token counts, cwd and skill of `assistant` lines, never message
  content, and keeps its parse in memory: per file the offset of the last whole line, so a
  grown file is read from there (after checking the 64 bytes before it) and an unchanged one
  isn't opened. Not tracked, or no folder, opens nothing. Nothing is stored.
- **The vault (item 46).** Keep a record writes the Windows usage vault, same formats and file
  names (`docs/superpowers/specs/2026-07-12-usage-vault-design.md`), for every account whose
  activity is Keep a record with a folder linked, not only the shown one:
  `~/Library/Application Support/Sanduhr/vault/<folder id>/` holds `sessions-YYYY-MM.json`
  (the record: one row per session per month it touched, continuation rows for later months,
  nested subagent transcripts as their own rows with `parent_session`), `rollups-YYYY-MM.json`
  (a cache rebuilt from the month's sessions), `checkpoints.json` (per log file, keyed by the
  SHA-256 of its lowercased path: size, .NET-ticks mtime, offset, the 64-byte tail guard, the
  months it touched) and `meta.json`. The folder id is the first 16 hex digits of the SHA-256 of
  the folder's standardized path, lowercased (Mac volumes are case-insensitive; checkpoint keys
  fold the same way, as on Windows). `VaultIngester` is a port of Windows `VaultIngester`:
  ingest order shards, rollups, checkpoints last; a grown file is read from its offset after the
  tail guard checks out, a shrunk or rewritten one whole, a file quiet for an hour once more and
  then sealed; a torn last line is never consumed; an unreadable shard becomes a timestamped
  `.bad` (never deleted) and the folder's checkpoints go, so the next cycle rebuilds. One writer:
  an `flock` on `vault/.writer.lock` in place of the Windows named mutex (a second Sanduhr skips
  its cycle). `VaultService` runs a cycle at launch, after each refresh and when a choice changes,
  on a utility queue, one at a time. Project names: Names as Windows (`name~` + 8 hex of the
  cwd's hash); Hidden `p-` + 10 hex of the SHA-256 of the folded project name in `project_key`
  and `project_name`, never the name or cwd; Full paths keeps `cwd`. Erase: the activity leaves
  Keep a record first (the tombstone), then the writer lock is taken (up to 10 s; an in-flight
  cycle checks the choice before each file and before writing, and stops), then the folder's
  directory is deleted. `VaultReader` (by day, week, project, model, tier, skill, sessions,
  coverage) and `VaultLedgerCsv` are pure and tested, for items 47 and 48.
- **Share with your agents (item 47).** `MCPAccess` (pure, tested) turns the accounts' choices into
  `mcp-access.json`; the view model rewrites it from `reloadAccounts`, so every change to a choice,
  a link, the account list or the active account lands, atomically (a temp file renamed over it,
  mode 0600) and only when its bytes change. The Project names picker is enabled for Keep a record
  or Meters and activity.
- **The Usage page (item 48; "Claude Usage" before Settings v2).** A Settings section under Accounts (`SettingsSection.usage`;
  Tools, Claude Usage… in every menu opens it), chosen over a separate window because the choices
  that decide what it can show are in Accounts, Data one row up, and Settings is already the one
  window every menu, the Settings shortcut (⌥S unless changed) and the notch open. One account at a time (the active one, a picker
  with two or more), three tabs. Overview: `CCLogReader.days` (one pass, per local day) for the
  live side, the vault's rollups for closed days. The hot-day rule: days before the local date of
  the record's last finished pass come from the record, that day and later from the live reader,
  never both; a pass older than 15 minutes (three cycles) or none at all is degraded mode, the
  whole 30 days live with a status line, and a page that finds yesterday still hot asks for one
  pass. Live only reads the live side alone. Trends: `VaultReader.readWeeks` and `topProjects`
  over 4, 12 or 26 weeks; a week without tokens and with an uncovered day (before `meta.since`,
  or a gap in `covered`) is drawn with a dot texture, never as a zero bar, and the current week
  is hatched. Sessions: `readSessions` rows keyed `root|uuid`, scoped tokens from each session's
  `by_day` for Today, Yesterday, 7d (default) or All, sorted with a typed comparator, rows
  expanded by id, in a `List` that owns its scrolling; Export CSV… sends the rows as shown
  through `VaultLedgerCsv` to an `NSSavePanel` file (root = the folder's name). Project names are
  whatever the record holds, and live days are named under the account's choice (`p-` codes for
  Hidden), never resolved back. Records on this Mac (`VaultStewardship`) lists every
  `vault/<id>` folder with its size, oldest day and linked account, or none; Erase… goes through
  `VaultService.erase(id:)`, after switching a still-recording account to Live only. The models
  (`UsagePage.swift`, `UsagePageLoader.swift`) are pure and tested on synthetic vaults; a 6,000-session
  record reads, sorts, rescopes and exports in well under a second. Reloads follow each ingest
  cycle (`VaultService.onCycleEnd`), each refresh, and every minute on Overview.
- **One-click install (item 49).** `SettingsSection.integrations`, under Claude Usage: installing the
  MCP server is the other half of Share with your agents, and its consent sheet points back at Accounts.
  `IntegrationScripts`, `IntegrationInstaller`, `JSONEdit` and `PythonFinder` are pure or work on
  injected folders, and are tested on temp homes (see Claude Code integrations).
- **Readers.** `snapshot.json` names the active account by `account_ref` (first 4 bytes of the
  SHA-256 of the label, as on Windows) and is deleted at once on a switch; `state.yaml` has
  `account_ref`, `accounts_count`, `history_days`, `data` (the active account's choices and
  `folder_linked`), `local_activity` (`reading`, and `events` counted since the last refresh),
  `vault` (`recording`, `months`, `last_ingest_ok`), `usage_page` (`open`, `tab`), `follow`,
  `follow_paused`, `snapshots` and `seats` (per-seat meters, counts). Labels and folder paths never
  go into a log, `snapshot.json` or `state.yaml`.

#### Following the account in use

**Follow the account I'm using** (Settings, Accounts, shown with two or more accounts) is off by
default. With it on, every 15 minutes each signed-in inactive account gets one usage request
through its own client (its organization is looked up once, then cached). An account is *in
use* when its five-hour session rose since its previous check; a reset is not use. Sanduhr
switches only on a clear signal: one other account in use and the active one idle over the
same 15 minutes. When both are in use it stays, and the menu marks the other "· in use" with a
dot on the chip. At most one automatic switch per 30 minutes; switching by hand (chip, menu,
Settings) pauses following for 3 hours, or until the account you picked has been idle for 30
minutes. After an automatic switch the chip and Desk's line read "Work (in use)" for a minute.
No notification. A failed check is ignored; a refused key skips that account until a new key
is saved for it. The decision is `AccountFollow.decide`, pure and unit-tested.

#### Per-seat meters (item 74)

Each Claude Code folder linked to an account (Accounts, Data) shows that account's meters in its
sessions, whichever account Sanduhr shows. `SeatSnapshots` (pure, on an injected folder) holds the
files; `SeatMeters` (the view model's, with an injectable client, clock and wait) keeps them:

- **On once any folder is linked.** Beside `snapshot.json` (still the active account's,
  unchanged), Sanduhr writes `snapshot.<account_ref>.json` per linked account, the same schema
  (`SnapshotWriter`, atomic, `writer_version` stamped), and `seats.json`,
  `{"schema_version": 1, "seats": [{"folder": "<real path>", "account_ref": "<8 hex>"}]}`: the
  folder with `~` expanded, symbolic links followed (`realpath(3)`) and no trailing slash. No label,
  email or key; owner-only (0600, put back even when the bytes are unchanged), rewritten only when
  its bytes change. A signed-out linked account keeps its row and gets a signed-out file (no tiers),
  so its sessions say "sign in again" rather than show the active account; signed in again, the
  file goes until its next reading. Remove or unlink deletes the account's file and row, a rename
  moves its file to the new ref with `account_ref` rewritten, and unlinking the last folder deletes
  everything (back to `snapshot.json` alone).
- **Fetching.** The active account's fetch also writes its seat file (rechecked to still be the
  active account). An account that becomes a seat (linked, signed in, at launch, or no longer the
  active one) is fetched once soon after when its file is missing or older than the interval, so a
  seat has a reading with Follow off. After an active fetch that did not fail on the network, every
  inactive signed-in linked account in use is fetched: in use for following (`accountsInUse`), or
  with Claude Code activity in its folder (`SeatActivity`: the newest `projects/**/*.jsonl`
  modified within 10 minutes, file times only, checked once per round off the main thread; following
  itself never hears of it, so it never switches on that). They go one round at a time, one
  account after another, `SeatSnapshots.stagger` (5 s) apart, through its own client. An account
  read within the refresh interval (less a tenth for timer jitter), by a round or by following's own
  15-minute check (whose answers are written too, no extra request), is skipped, so a manual
  Refresh never reads it again early. A failed fetch writes the error kind and keeps the last tiers;
  a refused key skips the account until a new key is saved; an answer for an account switched to,
  signed out, unlinked or renamed mid-request is dropped. Otherwise an account is not fetched and
  its file keeps the last reading, stamped `captured_at`. An account with no folder is never fetched
  for a seat.
- **Readers.** The statusline, the meters mod and `get_usage` take `CLAUDE_CONFIG_DIR` (unset:
  `~/.claude`; `~` expanded against HOME; relative reads as unlinked) and look it up in `seats.json`
  (at most 64 KB, `schema_version` exactly 1, rows with `~` expanded): Python matches folders by file
  identity (`st_dev`, `st_ino`), by the folded real path (NFC, lower case) when either can't be
  stat'ed; the mod, whose stat has no file id, by the folded real path. A linked folder reads its
  account's file; any other folder, or no readable `seats.json`, reads `snapshot.json` as before. A
  linked folder never borrows another account's numbers: until its file exists the statusline
  falls back to Claude Code's own `rate_limits` (marked `*`), the mod draws nothing and `get_usage`
  says `missing`. A seat file past the dead band shows its numbers "as of 23m" (`get_usage`: stale,
  `seat_not_in_use`), never "start widget". `get_usage` answers with `scope: seat_account` for a
  seat (Share with your agents still decides), `active_account_only` otherwise. `SANDUHR_SNAPSHOT`
  still names one file and skips the lookup. The Python helper is one block in both scripts, pinned
  identical by a test.
- **Settings.** Each Claude Code folder box's Account row says "Meters here show Work" for a linked
  folder, "the active account" otherwise; Accounts, Data has **Link a Claude Code Folder…**
  (`SettingsNames.linkFolder`) for an account with none, the folder picker of Choose….

### Signing out

**Settings, Accounts, Sign Out** (after a confirmation) deletes the selected account's session
key and `cf_clearance` from both the Keychain and the file on a release build. A dev build clears
only the file: it never deletes a Keychain item, which belongs to the release build on the same
Mac. Only Personal's Sign Out also clears the pre-accounts `sessionKey` slots. The account stays in the list, signed out, with its history. Signing out the active account stops
the refresh and clears the shown usage: the widget says "Signed out — sign in" (click it for
Settings, Accounts), Desk and the notch show the sign-in line instead of meters, and
`snapshot.json` says `session_expired` with no tiers so the statusline and MCP server stop
showing old numbers. Paste a key into the account and Save to sign in again; no relaunch
needed. **Remove Account…** (its own confirmation) signs out, deletes the account's history
file and drops it from the list; removing the active account switches to the next one.
Signing out only removes the key from this Mac; it does not end the session on claude.ai.

Dragging Sanduhr to the Trash removes neither store: run Settings, About, Reset Sanduhr… (below)
or sign out first, or delete the
`com.626labs.sanduhr` items in Keychain Access (release builds) or
`~/Library/Application Support/Sanduhr/credentials.json` (dev builds).

### Cloudflare fallback

If the widget shows "Cloudflare — add cf_clearance", copy the `cf_clearance`
cookie the same way and paste it into the second field in **Settings, Accounts**.
Most accounts don't need this.

## Claude Code integrations

`mac/integrations/` holds a statusline segment and the `sanduhr` MCP server, Python 3.9+ standard
library only, and the `sanduhr-meters` Claude Code mod. The statusline and the mod read only
`snapshot.json`, or with per-seat meters (item 74) `seats.json` and this seat's
`snapshot.<account_ref>.json`.

**Installing from Settings (item 49).** Settings, Claude Code (Integrations before Settings v2; raw value `integrations`) lists the Claude Code folders
(`ClaudeCodeFolders.discover`, the accounts' linked folders, folders installed into, and Add
Folder…) with Install, Update or Remove for each integration, behind a consent sheet. No `claude`
CLI: `IntegrationInstaller` writes the entries itself, the way Windows' `McpIntegrationInstaller`
and `StatuslineInstaller` do. After an MCP install (2.42.2, #144, Windows #470) `McpLaunchProbe` runs the registered
`command` and `args` (`IntegrationInstaller.mcpLaunch`) through `ProcessRunner` with one `initialize` on stdin and a 15 s
timeout, and the status line says the server is answering (with its version) or why not: python3 missing, the script
missing, couldn't start, stopped at once with its exit code, no answer in time, not MCP, or a different server. stderr is
never shown. An installed or outdated MCP row has **Check** (2.42.3): `IntegrationsModel.checkMCP` reads the entry the file
registers now (`IntegrationInstaller.registeredMCPLaunch`, not what Install would write) and runs the same probe, with
advice to Update on an outdated row. Apple's `/usr/bin/python3` stub with no developer tools behind it
(`PythonFinder.stubUsable`, file checks only) is never started, since that opens Apple's install dialog: the probe says
Python is missing, and `isCurrent` reads such an entry as outdated. A registration alone proves nothing: a command that can't start is listed by Claude Code as no server, not a failed one:

```jsonc
// <folder>/.claude.json, or for ~/.claude the placement rule's file (see Mods)
"mcpServers": { "sanduhr": { "type": "stdio", "command": "/usr/bin/python3",
  "args": ["~/Library/Application Support/Sanduhr/integrations/current/sanduhr_mcp.py"] } }
// <folder>/settings.json
"statusLine": { "type": "command",
  "command": "/usr/bin/python3 '~/Library/Application Support/Sanduhr/integrations/current/sanduhr_statusline.py'" }
```

(paths absolute in the files). The file is checked as strict JSON first (a malformed file is never
written; the row and the error say so); `JSONEdit` splices the one member into the text, copying
the file's indentation, so every other byte stays; the result is parsed and compared with the
original minus that member before writing; `<file>.sanduhr-backup` is kept before the first
change; the write is a temporary sibling renamed over the file (a symlinked file is written
where it points, permissions kept), retried up to three times if the file changed meanwhile.
`integrations/installs.json` records what each install did (file created, `mcpServers` created,
the inside of an object it filled from empty, the value it replaced), so Remove undoes exactly
that: byte for byte when nothing else changed, someone else's statusline put back. An entry is
Sanduhr's when it runs `sanduhr_mcp.py` (or Windows' `sanduhr-mcp`), or when the statusline
command is only `<python> <…/sanduhr_statusline.py>`; a statusline of your own that calls the
script among other commands is never touched. Status: Installed (names the current link and an
existing python3, scripts current), Outdated (Sanduhr's entry naming other scripts, such as
install.sh's copies, or a missing python3: Update rewrites it), Not installed, someone else's
entry, or not valid JSON.

**Combine with your statusline (item 63).** Claude Code has one `statusLine` and no way to
compose two, so when a folder already has one, the sheet offers Combine (the default), Replace or
Cancel. Combine writes a wrapper command:

```
<python> '<…/current/sanduhr_statusline.py>' --chain-b64 <base64 of your command> --join line|same [--padding <n>]
```

The script reads Claude Code's stdin JSON once and runs your command through `/bin/sh -c` with the
same bytes and environment, in its own process group, within 1.5 s (64 KiB of output kept); it
kills the group on timeout and when Claude Code cancels it (SIGTERM/SIGINT), and sets
`SANDUHR_CHAIN_DEPTH` so a combined line never chains again. `line` prints your rows, then
Sanduhr's on its own row; `same` appends `ESC[0m │ <segment>` to your last row and falls back to
`line` when that would not fit `COLUMNS − padding − 20` (escapes stripped, wide characters counted
as two). Your command hanging or failing never blanks Sanduhr's segment, a non-zero exit keeps
your output, the script always exits 0, and reasons go only to stderr (`claude --debug`). With a
dead or missing snapshot, the segment falls back on stdin's `rate_limits`, marked `*`
(`5h 23%* | wk 41%*`). The new value carries your `padding`, `refreshInterval` and
`hideVimModeIndicator` (Replace now does too). `isOurStatusline` accepts exactly that flag
grammar and nothing looser; an existing Sanduhr command, alone or combined (any seat or version),
is unwrapped to the innermost command of yours. The receipt gains `mode` (`replace` or
`combine`, optional so older receipts read); Update rebuilds the command from its shape, and
Remove puts back the exact bytes of your old `statusLine` as before. The row reads "Combined with
your statusline".

**Pick the segments (item 63b).** The grammar takes two more optional flags, in this order after
`--padding`:

```
… --join line|same [--padding <n>] [--keep-theirs-b64 <base64 of JSON>] [--mine <list>]
```

`--keep-theirs-b64` carries `{"keep": [...], "drop": [...], "new": false, "sep": [null, "pipe"],
"with": "bar"}` (every key optional): matchers kept and dropped, whether segments never seen stay
(`new`, default true), a separator per line to split on (null: detected) and the glyph to join
with (`with`: `bar`, `pipe`, `dot`, `bullet`, `powerline`, `powerline-thin`, `spaces`; absent
keeps your own separators). At run time each line of yours is cut on its
separator (`powerline` , `powerline-thin` , `bar` │, `pipe` |, `bullet` •, `dot` ·, `spaces`
for two or more, `none`), detected as the glyph the line holds most. A segment's matcher is its
leading token with escapes taken out: a word, `#` for a number, else the first glyph, so `⎇ main`
and `⎇ dev` are both `⎇` and a segment missing from a run shifts nothing. Dropped segments go and
the rest are rejoined on your own separators, each piece carrying the SGR state in force before it
and a reset after; powerline arrows between segments that weren't neighbors (and a new end cap)
are redrawn from the two backgrounds. A line nothing of survives goes; when nothing of yours is
left, Sanduhr's line prints alone, never the other way round. Any doubt (an unfinished escape, a
carriage return or other control character, an empty segment) keeps the line whole, and a line
where nothing drops prints byte for byte as it came, unless `with` is set. `with` replaces the
glyph between segments everywhere in the final line: between yours, between Sanduhr's (its usual
` | `) and at the same-row seam (its usual ` │ `); a powerline arrow takes the two neighbors'
backgrounds. `--mine` is a comma list in this order:
`session`, `weekly` (with hot per-model weeklies), `resets` (the default three), `codex`
(`cx 5h 40% wk 12%`, 2.48), `context` (`ctx 8%`) and `model` (`Opus`), the last two from Claude Code's stdin;
notices (stale, update) always show. `codex` is the Codex chip: always offered, it shows Codex whatever else is picked, and
`nocodex` is a marker (it takes no style) that turns it off. A list with neither name keeps 2.46's rule, cx shows when session
or weekly is in the list, so every older command prints and rewrites the same bytes; the sheet writes the smallest form, and
the keep-one guard ignores Codex. Each flag is left out when it holds the default, so a combine without picks writes the same
command as before, and older combined commands read and run unchanged. Swift checks the payloads
exactly as the script does, so a hand-edited command it would refuse stays the user's.

The sheet runs `--inspect-b64 <base64 of your command>` once against the documented sample
statusline JSON (made-up numbers): your command runs, and the script prints JSON with your
output, each line split under every separator (the detected one named) and Sanduhr's segments one
by one. That becomes chips (`StatuslineChips`): yours in blue, Sanduhr's in amber, struck
through when dropped, chips that share a matcher toggling together, a line kept whole shown as
one chip that can't be clicked, one of Sanduhr's always kept. Each change runs `--compose-b64
<base64 of your output> --join … [picks]`, which prints what the runner would without running
your command again, and the preview draws it. Two controls sit apart: **Split yours on** (per
line, how the script reads your line into segments; it changes the chips, and the preview
composes again at once with the choice even when nothing is picked, while the command stays
without picks) and **Join with** ("Same as yours" or a glyph, which changes the line itself).
Every control has a caption under it and a tooltip.

**Mods in the picker.** "From your mods" lists the mods the folder loads that draw a status
entry: `env.CLAUDE_CODE_PLUGIN_DIRS` entries and `enabledPlugins` keys set to true (resolved through
`plugins/installed_plugins.json`), kept when `hooks/hooks.json` lists `modules` and the source
(`.ts`, `.tsx`, `.js`, `.mjs`, `.cjs`, `.jsx`, `node_modules` skipped, 400 files, 512 KB each)
calls `ui.status`; an `@inline` mod set to false in `enabledPlugins` is left out. Files are read
as text; no mod code runs and the `claude` CLI isn't called. The chips are read-only: Claude Code
draws those entries in its status area beside the statusline, so the statusline command can't
keep or drop them, and the sheet says to use the mod's own settings or turn it off for the
folder (a `userConfig` entry that mentions status is named in the chip's tooltip). The preview
adds a "Claude Code's status area" row with `⚠ <name>: …` placeholders, captioned that the text is
known only inside a session. With none: "No mods in this folder draw status entries."

**Test with live data.** The button builds the statusline input from the sample's shape with
snapshot.json's `five_hour` and `seven_day` (percent, and resets as epoch seconds), the current
time, and, from the newest `projects/*/*.jsonl` in the folder (its last 256 KB, only `model`,
`usage` and `cwd` of the last assistant turn), the model (`claude-opus-5-5` reads "Opus 5.5"),
context use (input plus cache tokens over a 200k window, 1M for `[1m]` or past 200k) and working
folder. It runs `--inspect-b64` again with that input, refills the chips keeping every pick (a
segment seen for the first time is a new chip, kept), composes the preview from it, and says
"Tested 12:04 with live numbers" (or which parts were sample values).

**Kinds and duplicates.** `classify` in the script names each segment of yours from its text,
escapes stripped, first fit wins: `branch` (⎇, U+E0A0, `git:`/`branch:`, `main`/`master`/`develop`
/`dev`/`trunk`/`HEAD`, `a/b` or kebab-case tokens with optional `*+!?`), `cost` (`$` then a digit, so
`$PATH` isn't), `model` (the whole segment is Opus/Sonnet/Haiku/Fable with an optional version, or a
`claude-*` id, so a branch `opus-fix` stays a branch), `context`, `session` (`5h`/`session`) and
`weekly` (`wk`/`weekly`/`7d`) each with a percent, `tokens` (`15.5k`, `1.2M`, `n tokens`), `time`
(clock-like), `directory` (`~`, `/`, `./`), else `segment` ("Your segment"). A leading icon and a
`model:`-style label are read past. `--inspect-b64` carries `kind` per segment; chips show the
kind's name, the live text and a tooltip ("Branch, from your statusline: ⎇ main"), in one chip
style for all three sections (blue yours, amber Sanduhr's, purple mods). `StatuslineDuplicate.find`
pairs what is kept: yours against Sanduhr's by kind (Model, Context, Session, Weekly), yours
against a mod whose name or description names the kind (git/branch, cost, model, context, and
usage words), and a usage-like mod (usage, limit, quota, meter, rate, token, or `sanduhr-meters`,
now listed even without a status entry, as "Above the prompt") against Sanduhr's Session and
Weekly. Both chips get a badge; a summary sits above the preview; yours against Sanduhr's offers
Keep yours (Sanduhr's segment goes, never its last one) and Keep Sanduhr's (yours is dropped); a
mod's duplicate only explains and points at its own settings or the Mods page.

**Styles.** The picks JSON takes `"style": {"<matcher>": {...}}` for yours and `"ours": {"session":
{...}}` for Sanduhr's. A style is `ink` (1 to 4 hex colors, `#rgb` or `#rrggbb`, `#` optional;
several are a per-character gradient), `font` (`bold`, `italic`, `bold-italic`, `sans`, `mono`,
`double-struck`, `script`, `fraktur`, `small-caps`) and the booleans `bold`, `italic`, `dim`,
`underline`; anything else, more than 64 entries or a key over 64 characters is refused by both
Swift and the script. `ink` and the letter-style key `font` follow the Desk's effects grammar so
item 65 can share them; there is no shimmer, since a statusline prints once per refresh. At run
time a styled segment of yours is rebuilt: with `ink` its own foreground colors go (backgrounds
stay, so a powerline block keeps its color) and each character gets its truecolor; the attributes
are set again after each of its own SGR escapes; letters map to the Mathematical Alphanumeric
forms with the Letterlike holes (italic h, script B E F H I L M R e g o, fraktur C H I R Z,
double-struck C H N P Q R Z), digits only in bold, double-struck, sans and mono, small caps from
the IPA and Latin Extended letters (x stays x); widths are unchanged; a reset ends it. Sanduhr's
parts are styled the same way. The chip's brush or its context menu opens the popover: Keep its
own colors (default), One color or Gradient (2 to 4 stops), Bold/Italic/Dim/Underline, Letters,
"Statuslines can't animate; the meters mod's band above the prompt draws Sanduhr's segments in
this look and moves it (sweep, shimmer, glow)." Mods' chips have no popover. Sanduhr's own looks
(session, weekly, resets) also reach the meters mod's band through `band.json` (below).

**Sanduhr's meters above the prompt instead (item 65f).** The Combine sheet's checkbox "Show
Sanduhr's meters above the prompt instead (animated)" adds a trailing `--band` to the combined
command (`StatuslineSelection.band`; the runner and `parseStatusline` both read it, and Update keeps
it): the runner then prints only their line, plus Sanduhr's context and model when `--mine` picks
them, and the session, weekly and reset segments (with any notice) are left to the meters mod's
band. Their segments are untouched; re-running their command in the band is out of scope. The mod
must be installed in the same folder (the caption says so); without it, Sanduhr's meters simply
don't show in that folder.

**Powerline glyphs.** U+E0B0 to U+E0B3 are Private Use Area glyphs only Nerd Fonts have, so
`PowerlineGlyph` draws them: menu items get a drawn icon and the label "Powerline arrow (needs a
Nerd Font)" / "Powerline thin arrow (needs a Nerd Font)" with the shapes described in the
tooltip; chips draw them inline; the preview cuts them out of the ANSI runs (`ANSIText.pieces`)
and draws the arrow in the run's foreground over its background, as a terminal would. U+E0A0
reads ⎇.

**Scripts.** `build.sh` copies both into `Sanduhr.app/Contents/Resources/integrations/`.
`IntegrationScripts` copies them to `integrations/<stamp>/` (12 hex of a SHA-256 over the
scripts' names and bytes) and points the symlink `integrations/current` at it with one
`rename(2)`; the settings name `current/…`, so an app update never rewrites Claude Code's files.
It is Windows' stamped-folder design: there a running session pins the exe; here nothing is
locked, but a session starting mid-update must read the old set or the new one whole. The
refresh runs on install and at launch when `current` exists. Stamped folders are deleted only at
launch: a Claude Code session keeps loading the mod from the folder it started with, so one swapped
out or unpinned while the app runs (Update on the Mods page) stays until then; the launch keeps the
current stamp, the one it swapped out, every stamp a receipt pins and every stamp a receipt's
settings file still names (`…/integrations/<stamp>/`), and deletes the rest. Remove of the last
install deletes them all. install.sh's
flat copies beside them are never touched.

**The meters mod (item 50).** `mac/integrations/mods/sanduhr-meters/` is a Claude Code mod (a
plugin of function hooks: `.claude-plugin/plugin.json`, `hooks/hooks.json`, `hooks/register.tsx`,
the pure logic in `hooks/meters.ts`, its state contract in `types/index.d.ts`). It needs a Claude
Code version that loads mods (`claude plugin test` exists). It draws a band above the prompt
from `snapshot.json`, read with `$.fs.read` on session start and every 30 seconds:

```
Session ▕█████│▏░░░▏ 61% resets 2h 14m   Weekly ▕███████│█▎▏ 93% ⚠ resets Tue
```

The bars are the widget's colors (green, yellow, orange, red from 90%) with eighth-cell fill, the
pink `│` is where pace says usage should be now, and ⚠ is the widget's meter warning (weekly 90%
with more than a day left; the session at 90% with more than an hour left, the widget's rule for
it when switched on). Stale (7.5 to 15 minutes) dims the band and adds `(9m ago)`; older is one
line, `Sanduhr: no update for 22m. Is the widget running?`; signed out is `Sanduhr: sign in to see
your meters.`; a failed fetch keeps the last numbers dimmed with `last known, offline`; a limit
whose reset passed shows `reset` instead of its stale percent; a newer schema asks for an update;
no snapshot draws nothing. Options (`userConfig`, Claude Code's config menu): `bars` (both,
session, weekly), `style` (compact, one line; full, a line per meter with the pace words and the
reset time, folding to compact when the band is short or narrow) and `label` (a name of your own
shown first; the snapshot only carries `account_ref`). Toasts, at most once per limit and reset
window across sessions (keys kept in `$.store`): when a limit starts warning, and when the
session limit resets (within ten minutes of it). Redraws come from a changed file or the minute
tick, and the tick redraws only when a countdown or age it shows changed. On macOS (mod 0.3.0,
item 74) it resolves `CLAUDE_CONFIG_DIR` once per session (`$.fs.stat` with `resolve`) and reads
the snapshot `seats.json` names for it. Windows reads
`%APPDATA%\Sanduhr\snapshot.json`; `SANDUHR_SNAPSHOT` names another file for testing. Tests:
`claude plugin test mac/integrations/mods/sanduhr-meters` (the engine's own test kit; the band is
mounted on the terminal surface with the file system, clock, env and store beneath mocked).

**The animated band and the watcher band (items 65f, 66; mod 0.2.0).** The mod also reads
`band.json` beside the snapshot every 2 seconds (`hooks/band.ts`, pure; `SANDUHR_BAND` names
another file for testing). The app writes it (`BandFile`, `BandFileWriter`), owner-only (0600) and
atomically, only when what it says changed, and deletes it when it would say nothing:

```json
{"meters":{"styles":{"session":{"bold":true,"font":"script","ink":["#ff2a6d","#05d9e8"]}}},
 "reduce_motion":false,"schema_version":1,
 "watchers":[{"done":4,"short":"CI","source":"agent","started_at":"…","state":"waiting","title":"CI on main","total":12},
             {"kind":"shell","source":"automatic","state":"running"}],
 "written_at":"2026-10-07T15:00:00.000Z"}
```

`meters.styles` are the Combine sheet's Style popover looks for Sanduhr's session, weekly and reset
segments (the statusline's style grammar; kept in `bandMeterStyles` in `com.626labs.sanduhr`, set
at each Combine, cleared by Replace): the band draws the meter's name and percent (session, weekly)
and the reset words (resets) in that look, one Text per character run with the ink's gradient,
the letter style mapped as the statusline maps it, bold, italic, dim and underline as Text props;
the bars keep the widget's usage colors. `reduce_motion` is macOS's Reduce Motion (rewritten when
it changes). `watchers` is there only while **Show watchers above the prompt** is on (Settings,
Integrations, Watchers; `watchersInBand`, off by default): the shown watchers in the board's order
(work ones left out in demo mode), an agent's as `title`, `short`, `state`, `done`/`total` and
`started_at`/`ended_at`, Claude Code's background work as `kind` and `state` only, never its
description, note or link. While watchers show the file is written again each minute; the mod
ignores watchers in a file older than three minutes (Sanduhr quit or crashed), and quitting writes
them empty.

What moves, drawn the way the owner's now-playing mod draws: a bar **sweeps** once when its limit
crosses a warning line (50, 75 or 90%) between two readings, a three-character light brightening
toward white across the bar and its percent in 1.1 s; a limit within ten minutes of its reset
**shimmers** (the light passes over its reset words every 4 s); a limit that warns **glows** (its
percent and ⚠ brighten and fade every 4 s). Watcher rows, one per watcher under the meters (at
most six, then "+N more", folding to what the band's rows allow): the state mark (● running, ◉
waiting on you pulsing amber, ✓ passed in green fading toward grey over its last seconds before
Sanduhr drops it, ⚠ failed in red, ○ lost touch and ✓ finished in grey), the title (the short one
below 60 columns; background work reads "background shell"), the time so far and `done/total`.
Frames: 80 ms (12.5 a second, under the engine's 30) only while a light, pulse or fade moves,
else once a second, and a frame redraws only when what the band shows changed (a minute's
countdown, a pace mark's cell, a watcher's seconds). Motion stops with Reduce Motion or the mod's
own `motion` option (`on`, `off`; Claude Code's config menu). A malformed `band.json` is ignored
whole (the meters draw as before); a malformed watcher row or style is dropped alone.

Install adds the mod's folder, `~/Library/Application Support/Sanduhr/integrations/current/mods/sanduhr-meters`,
to `env.CLAUDE_CODE_PLUGIN_DIRS` in the chosen folder's `settings.json` (the user settings, where
Claude Code reads that variable), joined with `:`, the path-list separator Claude Code splits it on
here (`;` on Windows): the `env` object and the key are made when missing, an existing list keeps
every entry and gets the mod last, an older Sanduhr entry is replaced where it stands. Remove takes
out only entries that are Sanduhr's mod (a folder ending in `mods/sanduhr-meters` inside
`Sanduhr/integrations/`; a copy elsewhere is yours), deletes the key or `env` only when Sanduhr made
them and nothing else is left, and puts the original bytes back when the list is otherwise what it
was. The mod needs no python3. The mod's files ride in the stamped folder (`build.sh` bundles it
without its tests); Claude Code writes its type declarations into `.claude-plugin/types/` of a mod
folder it loads, and the stamp covers only the shipped files, so that never reads as altered.

**The Claude Code hook (item 51; "the notch glow hooks" before Settings v2, "the Claude Code glow hook" from then to 2.47).** *2.47.0 widened it: three events and one script, see Agent notifications; the entries and the Stop command below are 2.46's, kept for the older generations Update still recognizes.* The fourth kind needs no scripts and no python3: Install adds
one matcher group to each of `hooks.Notification` and `hooks.Stop` in the chosen folder's
`settings.json`, in the shape of Claude Code's settings schema (`{matcher?, hooks: [{type:
"command", command, async, timeout}]}`):

```json
"Notification": [{ "matcher": "permission_prompt|idle_prompt|elicitation_dialog",
                   "hooks": [{ "type": "command", "async": true, "timeout": 5,
                               "command": "/usr/bin/notifyutil -p com.626labs.sanduhr.claude-code.waiting || true" }] }],
"Stop":         [{ "hooks": [{ "type": "command", "async": true, "timeout": 5,
                               "command": "… /usr/bin/notifyutil -p com.626labs.sanduhr.claude-code.done || true" }] }]
```

(The Stop command's first half is the background-work handoff, below.) `async` runs it in the
background, so Claude Code never waits on it; `notifyutil -p` posts a Darwin notification, which
reaches every running Sanduhr (`ClaudeCodeSignal`, registered with `notify_register_dispatch` at
launch) and never launches one; `|| true` keeps Claude Code from reporting a hook error. Hooks
before this opened `sanduhr://claude-code?event=…` behind `pgrep -xq Sanduhr`, but `open` goes to
the app LaunchServices registers for the scheme and launches it: with a dev build running, every
turn launched the installed copy. Those commands read as outdated and Install rewrites them. The
matcher keeps sign-in and other notices out of "waiting". `hooks` and the two lists are made when
missing; an existing list keeps every entry and gets Sanduhr's last; an older entry of Sanduhr's is
rewritten where it stands. A group is Sanduhr's when every hook in it is a command posting
`com.626labs.sanduhr.claude-code.` with `notifyutil -p` or opening `sanduhr://claude-code?`; a
group of yours that also runs it is yours and stays. Remove takes Sanduhr's groups out in the reverse
order, deletes a list or `hooks` only when Sanduhr made it and nothing else is in it, and gives an
emptied list or object back what it held, so the file is byte for byte what it was (the receipt's
`hooks` field records what was made). `JSONEdit` gained array appends, replacements and removals
for this.

The app side: both notification names and the link reach `NotchGlowController.claudeCode`.
`ClaudeCodeLink` (kept for manual tests and hooks not yet updated) accepts `sanduhr://claude-code?event=waiting|done` only (the host,
no path, exactly one `event` item with a known value; anything else on that host is dropped) and
needs no debug gate. `NotchGlowController.claudeCode` glows when the event's switch is on
(`notchGlowClaudeWaiting`, `notchGlowClaudeDone` in the Desk defaults, off by default), the front
app isn't a terminal or editor in `ClaudeCodeGlowRules.terminalBundleIDs` while
`notchGlowClaudeSkipTerminal` is on (the default), and `ClaudeCodeGlowLimiter` allows it (one glow
per kind per 20 seconds; `done` within 5 seconds of a `waiting` glow is dropped; only glows that
happen count). The glow is `fire(topFallback: true)`: around the island or the plain notch as
usual, the covered-strip rule included; with no notched screen, around a 200-point spot at the top
center of the main screen, the camera light's no-notch width (`glow_shape: top`).

**Python.** `PythonFinder` prefers `/usr/bin/python3` (stable across Homebrew changes), but only
when the developer folder it forwards to (`/var/db/xcode_select_link`, else the Command Line
Tools or Xcode) holds a python3, checked by file, because running the stub without them opens
macOS's install dialog. Then `/opt/homebrew/bin/python3`, `/usr/local/bin/python3` and
python.org's. Each candidate is run once with `-I -c` for its version (3.9+). With none, the page
explains and offers Install Command Line Tools… (`xcode-select --install`) only on a click.

**Scripts by hand.** `bash mac/integrations/install.sh` still copies both to
`~/Library/Application Support/Sanduhr/integrations/` and registers the server with
`claude mcp add sanduhr --scope user`; `--remove` undoes it. The page shows such an entry as
Outdated, and Update moves it to the app's copy.

The server (`sanduhr_mcp.py`) speaks the Windows `sanduhr-mcp` protocol with the same tool names
and result shapes: `get_usage`, `get_local_burn_by_project`, `get_model_usage`,
`get_usage_history`, `ping`, `propose_theme` (below), plus two Mac tools for Desk messages (below),
the watcher tools, `propose_now_playing_looks` (Now playing, below), `propose_widget` (Claude-made
widgets, below; no switch needed, because nothing installs until you press Apply), `get_desk` and
`propose_desk` (the Desk for Claude, below; no switch needed either, because a design waits for Apply),
`propose_sprite_motion` (a made-here sprite's motion, below), and `propose_mod`,
`list_catalog`, `propose_install` with `get_mod_status` (Mod Studio: a mod's files for you to
review, your kept mods, a request to turn one on in a folder; only while **Let agents propose
mods** is on), and `propose_config` under the same switch (agents, skills, commands, output
styles, settings keys and MCP servers for one Claude Code folder, opened on By Folder as an import
you review).
`publish_usage` is dropped on the Mac. What it may read comes from
`mcp-access.json`, which the app writes:

```json
{ "schema_version": 1,
  "accounts": [ { "account_ref": "1a2b3c4d", "active": true, "share": "activity",
                  "history_file": "history.Work.json", "names": "hidden",
                  "vault_id": "0123456789abcdef", "live_folder": "/Users/me/.claude-work" } ] }
```

Only accounts that share are listed. `names` and `live_folder` come with `activity` and a folder
that is read (Live only or Keep a record), `vault_id` with `activity` and Keep a record.
`live_folder` is there because the burn and model tools read the raw session logs for rolling
1, 7 and 30-day windows, as Windows does; the vault holds whole local days only.

| Tool | Off | Meters | Meters and activity |
| --- | --- | --- | --- |
| `get_usage` | `not_shared` | the active account's meters | also `local_burn_since_snapshot` from its folder |
| `get_local_burn_by_project` | nothing | nothing (`disabled` when no account shares activity) | tokens by project per account (`root` is its `account_ref`), names as chosen |
| `get_model_usage` | nothing | nothing | tokens by model; the meter join only with the snapshot of an account in the totals |
| `get_usage_history` | nothing | `meter_history`: daily peak per limit | also the record's days and top projects (Keep a record) |
| `ping` | counts only | counts only | counts only |

No access file, an unreadable one or another `schema_version` shares nothing (`not_shared`, and
`ping.sharing.access_file` says why). Hidden returns the record's `p-` code for every project,
full paths only for Full paths. The server never takes a path argument, never logs and makes no
network request; the files it writes are the request files it hands Sanduhr: `desk-messages-request.json`,
`theme-request.json`, `now-playing-looks-request.json`, `watch-request-<ms>-<seq>-<id>.json` (only while
`watchers.json`, written by Sanduhr, says agents may show watchers), and `mod-request.json`,
`mod-install-request.json` and `config-request.json` (only while `mods-agents.json` says agents may
propose mods); the Desk message, theme, now playing and watcher requests are described below. `SANDUHR_SUPPORT_DIR`
points it at a test folder (and Desk's folder beside it).

**Desk messages from Claude (item 54).** `get_desk_messages` returns `{status, file_found, lines,
pinned, rotate, mix_daily, special_mode, special_seconds, today, today_special, limits}`: every raw line of Desk's `messages.txt`,
whether a line is pinned, the rotation, the mix switch, the usual raw line the Desk shows now and the
date lines it shows above it today. Its description teaches the syntax (plain, `Mon:`, `MM-DD:`,
`#`, which line shows when, rotation, pinning; that birthdays, anniversaries and holidays are date
lines that add to the day, one per person, added with mode add) and the effects, with taste tips.
`propose_desk_messages {lines, mode: add|replace, note?}` checks the lines (1 to 60, 120 characters
each, no control characters, at least one message line, prefixes and effects must parse; refusals
come back at once with `reasons` and write nothing), then writes `desk-messages-request.json`
atomically (mode 0600) and waits up to 10 seconds for the app's `desk-messages-result.json`:

```jsonc
// request (server → app)
{ "schema_version": 1, "id": "<32 hex>", "requested_at": "2026-10-04T10:00:00.1234560+00:00",
  "lines": ["{ink:#ff2a6d,#05d9e8} {glow} hello there."], "mode": "add", "note": "for the week" }
// result (app → server), rewritten when the user decides
{ "id": "<same>", "completed_at": "…", "result": { "status": "pending_approval" | "applied" | "rejected",
  "mode": "add", "reasons": ["…"], "lines_added": 1, "lines_skipped": 0 } }
```

No answer within the wait is `queued` / `app_not_responding`; the app takes a request up to ten
minutes old. Neither tool is gated by Share with your agents: the messages are on the desktop already,
and a proposal only asks. The server never writes `messages.txt`. The app (`DeskMessageHandoff`,
watching Sanduhr's folder with the themes watcher) checks the request again (`MessageProposal`,
the server's rules and wording, pinned by a test reading the server's constants), then either
applies it, with Settings, Message, "Let Claude change the messages directly" on
(`messageClaudeDirect`, off by default), or holds it as a suggestion: a banner on Settings, Message
("Claude suggested N lines", the note, Dismiss, Review…, Add or Replace), a badge on Message in the
sidebar, and a notification without sound only while alerts are on (their delivery and quiet hours;
`MessageSuggestionNotice`). Add appends and skips lines already in the list; Replace keeps the
comment block at the top of the file and replaces the rest. Either way the previous file is kept as
`messages.txt.previous`. A suggestion waits in memory (quitting drops it); a newer one replaces it.
The app writes `desk-messages-state.json` (`{schema_version, pinned, pinned_line, rotate,
mix_daily, special_mode, special_seconds}`) when the pin, the rotation, the mix switch or On special
days changes, for `get_desk_messages`, which reports them.

**Which lines show (item 69).** Each day the Desk draws one usual line and, on a date with its own
lines, those too (`MessageEngine.today`). The usual line comes from today's weekday lines when there
are any, else from the plain lines; with Settings, Message's "Mix every-day lines in on days with
their own line" (`messageMixDaily`, off by default) the weekday lines and the plain lines take
turns together. Plain lines rotate by day; a weekday's lines rotate by week (they used to step by
day, which comes round to a weekday every 7, so seven Friday lines always showed the same one).
Date lines (`MM-DD:`) no longer replace the usual line: every line for today's date shows, stacked
above it, each with its own effects; more than 3 take turns hourly, 3 at a time. Hourly rotation
keeps hour steps within each pool. The message piece draws the date's lines at 0.8 times the
message size (full size when no usual line shows) with a gap of 0.12 times the message size
between lines (`DeskMessageStack`). Places with room for one line (the notch's Message choice)
show the first date line, else the usual one. A pinned line replaces the usual line only: the
date's lines still stack above it, so a pinned "good vibes only" and a birthday both show.
`get_desk_messages` mirrors the rules (`desk_today`).

**On special days (item 69).** Settings, Message's bar has "On special days": **Stack** (the
default, as above), **Take turns** or **Scroll** (`messageSpecialMode` `stack`, `turns`, `scroll`),
and, unless Stack, "Each line shows for" 5 s, 10 s (default), 30 s, 1 min or 5 min
(`messageSpecialSeconds`). Take turns and Scroll show one line at a time at the full message size
(a line's own `{size:}` still applies), cycling through the date's lines and then the usual line.
The line showing is decided by the clock alone (`MessageSpecialMode.index`: the seconds since 1970
divided by the time each line shows, modulo the number of lines), so the Desk, the notch's Message
and the previews show the same line at the same moment. `DeskModel.updateCycle` sets the index and
waits with one one-shot timer for the next change; while the Desk can't be seen (covered, screens
asleep, screen saver, session away: `motionPaused`, as `{shimmer}` rests) it holds the line and
schedules nothing, and on return it jumps to the clock's line. On a day without date lines, or with
a date line and no usual line, nothing cycles and nothing is scheduled. Every line is laid out
unseen underneath the one showing, so the piece keeps the size of the biggest and nothing around it
moves. Take turns crossfades in 0.4 s. Scroll is a slow ticker: the new line glides up in from below
by its own height while the old one glides up out of view, both fading as they move, in 0.8 s, so
one line is visible at a time. With Reduce Motion both swap at once. Each line that comes in is a new
view, so its `{write}` plays again; `{shimmer}` and `{sweep}` run as on a single line. The Message
preview card shows the chosen mode live, with a sample date line ("Sample: special day") until today
has one. "Today:" lists the lines in cycle order.

**Message effects.** Tags at the start of a line's text, after any prefix, in any order:
`{ink:#hex,…}` (1 to 4 colors, a gradient from two), `{glow}` / `{noglow}` (over Settings, Desk,
Look's new "Glow around the message", `messageGlow`), `{size:0.5…2}` (times the message size),
`{write}` (the line draws itself in, left to right, over 1.5 s when it first appears, once) and
`{shimmer}` (a light band sweeps across it in 1.6 s every 8 s), `{sweep}` (item 65: a light three
characters wide crosses the line in 1.1 s, brightening each character toward white as it passes,
the now-playing mod's glow; once, 0.6 s after the line appears, or with `{sweep:<seconds>}` again
every 2 to 3600 seconds) and `{font:<style>}` (item 65: a letter style, the statusline's names:
`bold`, `italic`, `bold-italic`, `sans`, `mono`, `double-struck`, `script`, `fraktur`, `small-caps`;
case, spaces, hyphens and underscores don't matter, so `{font:smallcaps}` works). Bold, italic and
small caps draw in the line's own font (`MessageTypography`): bold is the family's Bold face from
`BundledFonts.face` (EsteFont's), or a synthesized weight for a family without one; italic is a
12-degree slant of the line; small caps are the capitals with lowercase letters drawn as capitals
at the font's x-height. The other five have no face in any handwriting font, so they draw as
Unicode math letters (`LetterMap`, a port of the statusline's table with its Letterlike holes such
as script B and double-struck R; `test_sanduhr_statusline.py` checks the two tables match) in the
system font: A to Z, a to z and, where the style has them, digits; accents and punctuation stay as
written, and VoiceOver reads the plain text. The notch shows the message without its tags, with
its letter style. `MessageMarkup` parses strictly for
proposals and leniently on the Desk: an unknown or malformed tag ends the tags and draws, with the
rest, as plain text; a line of tags alone draws as written. Reduce Motion shows `{write}` at once and
turns `{shimmer}` and `{sweep}` off. Cost: a line without `{write}`, `{shimmer}` or `{sweep}` draws
as before (no mask, no task); `{write}` is one animation; `{shimmer}` is a task that sleeps between
sweeps and stops while the Desk is covered (window occlusion), the screens sleep, the screen saver
runs or the session is switched away (`MessageMotion.paused`); `{sweep}` draws 30 frames a second
only during its 1.1 s run, sleeps between runs and rests the same way (a once-only sweep that has
run does not repeat when the Desk comes back into sight; one that was covered before it ran runs
then). Settings, Message's Replay sweeps a `{sweep}` line at once.

**The Message editor (item 69).** Settings, Message is a list of lines, each a row with the line
drawn as the Desk draws it (`MessageRowPreview`: `DeskMessageLine` at 22 points on the preview
wallpaper, in the Desk's message font, color and glow; Reduce Motion stills it as it does the
Desk). A row's Edit opens its controls: **When** (Every day, Monday to Sunday, or A date as a month
and a day menu, written as `Mon:` or `10-31:`), **Text** (plain, no tags), **Color** (As the Desk,
One color, or a Gradient of 2 to 4 color wells, and a Palette menu with the now-playing mod's
synthwave, sunset, ocean, aurora, ember, bubblegum, toxic and gold), **Glow** (On, Off, As the
Desk), **Size** (0.5 to 2 times, in 0.05 steps), **Letters** (As written and the nine letter
styles) and **Motion** (None, Write in, Shimmer, Sweep), each with a one-line tooltip. The controls
write the existing tags only, in the order ink, glow, size, font, motion: Fridays, "ship it." in a
sunset gradient in script with a sweep is `Fri: {ink:#ff7e5f,#feb47b,#ffd86f} {font:script}
{sweep} ship it.` Rows have Pin (today's line stays: the pin holds the row's tags and text),
Duplicate, Move Up, Move Down and Delete (the row's menu; VoiceOver has Move Up and Move Down too),
and drag to reorder. Add Line, the rotation (Once a day, Every hour), the mix switch, Save
(Command-S) and Revert sit above the list, with "Today:" naming everything the Desk draws today
(the date's lines, then the usual one, joined by " / "). Each row's note says what happens to it
(`MessageDocument.note`): "October 31 · shows above the day's message" (plus "· with N others that
day", and "· 3 at a time, taking turns hourly" past three), "Fridays · takes turns with N others"
or "Fridays · shows instead of the every-day lines" ("· mixes with every-day lines" with the switch
on), "Every day · takes turns with N others · steps aside on days with their own line" ("· mixes in
on days with their own line" with the switch on). The **List | Text** switch shows the file itself (Text) with the tag reference beside it and the
free pin field; List goes back. Both views edit one document (`MessageEditorModel`), and
switching carries unsaved edits across. `MessageLineModel` reads the file into rows: a styled row
(when, text, look) for each line the controls can represent; a raw row, shown as written and kept
verbatim, for one they can't (a tag Sanduhr doesn't know or that is malformed, two motions on one
line, a date that isn't one, a prefix with nothing after it); comments and blank lines are kept in
place and not listed. Each row writes the line it was read from, byte for byte, until it is changed,
so an unchanged file saves back exactly (CRLF endings and a missing final newline included) and a
changed row rewrites only its own line; a new line with no text is left out. A row whose text the
Desk would read differently (it starts with `{` or `#`, or like a day on an Every day line) says so
under it. Claude's suggestion card stays at the top of the page, and **Ask Claude** below the list
has a copyable example prompt and the "Let Claude change the messages directly" switch.

**Themes from Claude (item 55).** `propose_theme {theme, save_as?, apply?}` is the Windows tool:
same name, inputs and result shape. `theme` is the theme JSON in `docs/themes/template.json`'s
snake_case fields (`name`, the fourteen `#rrggbb` colors, optional `description` and the glass
dials); `save_as` a file key (`^[a-z0-9][a-z0-9-]{0,39}$`, default the name slugged); `apply`
default true. The description teaches the fields, the dials' ranges, what the lint measures and
Match Desk. The server lints first (`lint_theme`, a Python copy of the Windows `ThemeLint`, the same
rules and wording) and refuses a broken theme or a built-in's key at once (`rejected`, `reason`
`invalid_params` / `invalid_theme` / `reserved_name`, `findings: [{level, field, message}]`),
writing nothing. A clean theme becomes `theme-request.json` (atomic, mode 0600) and the server
waits up to 10 seconds for `theme-result.json`:

```jsonc
// request (server → app)
{ "schema_version": 1, "id": "<32 hex>", "requested_at": "…", "theme": { "name": "Tidepool", … },
  "save_as": null, "apply": true }
// result (app → server), rewritten when the user decides
{ "id": "<same>", "completed_at": "…", "result": {
  "status": "applied" | "saved" | "pending_approval" | "rejected" | "error",
  "reason": "invalid_theme" | "reserved_name" | "dismissed" | "name_taken" | "save_failed" | …,
  "remedy": "…", "key": "tidepool-2", "name": "Tidepool", "previous_key": "obsidian",
  "saved_path": "…/themes/tidepool-2.json", "renamed_from": "tidepool", "findings": [ … ] } }
```

No answer is `queued` / `app_not_responding`; the app takes a request up to ten minutes old. The
app (`ThemeProposalHandoff`, on the same folder watch as the Desk messages, `HandoffWatch`) lints
again with `ThemeLint` (the Swift port; errors refuse, warnings ride along) and refuses a built-in's
key (`ThemeRegistry.builtIn`, Match Desk included). With Settings, Widget, Themes, "Let Claude
change themes directly" on (`themeClaudeDirect`, off by default) it saves and applies as asked;
otherwise the Themes page shows "Claude suggested a theme" with the theme's gallery card, its name
and description, the lint's notes (hover), and Dismiss, Save, Save & Apply; Themes in the sidebar
gets a badge and a notification posts as for Desk messages. **A user theme is never overwritten:**
when the key's file holds a different theme the next free key is used (`tidepool-2`, up to `-99`)
and the result names `renamed_from`; a file already holding the same theme is reused. A partial
`accent_bloom` or `inner_highlight` gets the Windows defaults and `breath_period_ms` a whole number,
so the Mac's loader reads what Windows reads. `glass_on_mica` is required here as on Windows, though
a hand-written Mac theme may leave it out. The theme's name and description are never logged.

**Themes with a title style (item 65d).** A theme may carry `title_ink` (2 to 4 `#rrggbb` stops,
the widget title's gradient left to right) and `title_style` (a letter style by the `{font:…}`
names: `bold`, `italic`, `bold-italic`, `small-caps` drawn by the widget font, `sans`, `mono`,
`double-struck`, `script`, `fraktur` as Unicode letters in the system font). `TitleBarView` draws
the title through `ThemeTitleText`; without them it draws as before, in `text`, semibold. Both
lints check the shape (an error names the field) and each stop's contrast on the card, as for
`text` (a warning at under 4.5:1, "title_ink stop 2 reads at 2.1:1 on the card"). A hand-written
file with a value the widget can't draw (one stop, a style it doesn't know) still loads, with the
title as before. `propose_theme` passes them through; `docs/themes/template.json` lists both as
`null` and `docs/themes/AGENT_PROMPT.md` explains them.

Tests: `python3 -m unittest discover -s mac/integrations/tests` (also a Mac CI step), over temp
folders: each sharing level, no access file, hidden names, and the Windows MCP tests' cases. The
two lints share `mac/Tests/SanduhrTests/Fixtures/theme-builtins.json`, the built-ins they must pass
clean.

## Agent sources (2.46.0)

Codex's limits sit beside Claude's, and Codex and the Antigravity CLI count in the Vault beside Claude Code. It is
two Windows releases in one (4.8 limits, 4.9 activity); `docs/superpowers/specs/2026-11-19-mac-agent-sources-design.md`
records what the Mac does differently, and the run's decisions are in `docs/cart-runs/2026-11-20-mac-agent-sources-2-46/decisions.md`.
`AgentSource` (`claude`, `codex`, `antigravity`; not `UsageSource`, which is the Claude Code activity source) names them.
Antigravity has no limits, so it is never a widget section, a Primary or a Desk meter.

### Sources (Settings, Usage)

A **Sources** group tops Settings ▸ Usage: a row per source with its switch, a color and, for Claude and Codex, Primary.
Claude's and Codex's switches are the setup's `usage` entry (`SetupSettings.usage`, keys `claude` and `codex`), the same
entry Set up Sanduhr's Continue writes, and they go through `SetupService.apply`, so turning Claude off has the
consequences and lines it has in setup. Antigravity's "Activity only" switch is its own key, `sources.antigravity.on`
(off by default). Colors (`sources.<id>.color`, `#RRGGBB`; Claude `#E0875A`, Codex `#2FB5A3`, Antigravity `#7B8CF0`)
and Primary (`sources.primary`) sit in the same domain. `SourceContrastTests` holds each default at 3:1 or better
against every built-in theme's glass and bar track. A Mac with only Claude on writes `{claude: Bool}` as in 2.45.0.
A Sources change posts `sanduhrSourcesDidChange`: the widget and menu bar redraw and the Vault ingests, so a Mac with only
Antigravity on doesn't wait for a launch.

### Codex limits

`CodexUsageService` polls every 30 seconds while Codex is on (no FSEvents stream; the reader tails the newest files, and
a cache keyed by file size and modification time means an unchanged `.jsonl.zst` is not decompressed again).

- **Where it reads.** `~/.codex/sessions/**/rollout-*.jsonl` and `rollout-*.jsonl.zst`, and `$CODEX_HOME/sessions` only when
  the app's own environment has `CODEX_HOME` (an app opened from the Dock doesn't see a shell's export, so the row says
  "Reads ~/.codex"). Nothing outside `sessions/` is opened, never `auth.json`, and there is no network call: a test
  counts every file the reader opens. A `token_count` event gives the percents, window lengths, reset times, the plan name
  and the event's timestamp; nothing else on the line is kept.
- **Which reading wins.** The newest 20 rollouts by modification time plus the newest 20 by the session stamp in their
  names are read, and the newest event inside them wins: Codex rewrites old rollouts when it compresses them, so
  modification time alone picks wrong. Plain files are read from their end in doubling chunks (64 KB up to a 4 MB tail);
  a compressed one is decompressed under a cap and its last 4 MB searched.
- **Windows by length.** 300 minutes is the 5-hour tier and 10080 the weekly; any other length is dropped and logged once.
  `UsageResponse` is reused, so `UsageMath` and the pace marker work unchanged.
- **Freshness.** A reading is fresh for 30 minutes after its `as_of`; each tier is fresh or stale on its own, and a tier
  whose reset has passed reads 0% and counts as fresh. A stale limit dims, keeps its countdown and draws no pace or burn,
  and never alerts.
- **Primary and combined bars.** Primary (Claude by default) is the source the menu bar and the combined bars' fill follow;
  a source that is off can't lead. With two sources on, two combined bars (5-hour, weekly) draw `SourceBar`'s two-tone
  layout (the primary's fill, a tick where the other is) with no warning glow, breath or pace tick, then a section per
  source with a header (name, color, Codex's "as of"); Codex's cards leave out Claude's limit menu and local burn, and draw a
  sparkline from `history.@codex.json` (2.48: the recorder keeps the recent window in memory and `WidgetSources.build` puts each
  tier's points on its card; meter history off for `@codex` draws none, and demo mode draws a made-up one).
  A lone Claude section has no header, and one source on draws today's widget exactly. Compact keeps the primary's
  highest card. The menu bar's tooltip appears only when the other source is further out or a Codex primary is stale.
- **Desk meters.** A meter piece's source is a `src=` field of the layout word (`Combined` writes nothing, so every older
  word round-trips); only `claude` and `meters` take one. Pulses are keyed by source and limit (2.48, reversing 2.46's "Codex never pulses"):
  a Codex alert with the Desk in Alerts' delivery pulses the pieces that show Codex, a Codex piece or a Combined row joined with
  Codex, and never a Claude-only piece; with Desk-only delivery and no such piece it stays a banner (`Notifier.deskCanPulse`).
  Combined rows now pulse for Claude alerts too. Quiet hours still leave pulses alone, and a Claude-only Mac pulses as before.
- **Alerts.** Per source, on `codex|tier|resets_at|kind` once-keys; Codex alerts are off by default and arrive as banners.
- **Files.** `history.@codex.json` (HistoryStore, the reserved `@codex` account; 30 days) and `snapshot.codex.json` beside
  `snapshot.json`, same schema with `source: "codex"` and no `account_ref`. The snapshot goes when Codex is turned off or a
  reading comes back empty. `sanduhr_statusline.py` appends `cx 5h 40% wk 12%` while it is under 30 minutes old (Combine's Codex chip, below), and
  `sanduhr_mcp.py` (0.6.0-mac) adds a `codex` block to `get_usage` (`status`, `stale`, `as_of`, `age_seconds`, `plan`,
  `tiers`) when it reads; a test checks the MCP and the statusline import no network module.
- **Demo mode** shows a sample Codex section when Codex is on and never reads `~/.codex`.

### Agent burn (Codex and the Antigravity CLI in the Vault)

`vault/codex` and `vault/antigravity` are agent roots beside the account folders. They are not accounts: there is no Keep a
record choice, they ingest while their source is on (the Codex poll triggers an ingest at most every five minutes, and a
Sources change triggers one), and `VaultRootMeta` carries `agent` (absent means Claude, so Claude roots write exactly what
2.45.0 wrote and an old checkpoint re-encodes byte for byte). A checkpoint may carry a parser state (the Codex model and last
total) so a grown rollout resumes.

- **Codex.** One rollout is one session, keyed by its file name without `.jsonl` or `.jsonl.zst`, so a rollout Codex compresses
  later replaces its row. It reads timestamps, segment boundaries, model names, token counts and the working folder, which it
  turns into a project name through `CCProjectName.displayName` and keeps; the folder path is never stored.
- **Antigravity CLI.** Each `~/.gemini/antigravity-cli/brain/<conversation id>/.system_generated/logs/transcript.jsonl` is one session
  (`transcript_full.jsonl` repeats it and is never opened). The project comes from `conversation_summaries.db`, opened read-only
  with a two-second busy timeout and exactly `SELECT conversation_id, workspace_uris FROM conversation_summaries`, which a test
  pins: `title`, `preview` and `raw_summary` can't be read. Activity only: the IDE keeps protobuf Sanduhr can't read, and the
  limits live server-side. Antigravity and Gemini are trademarks of Google LLC, and Sanduhr is not affiliated with or endorsed by Google.
- **Where it shows.** Agent roots join every account's Overview and Sessions on the Usage page, while their rows exist (even after the
  source is switched off): the widget footer's per-agent pieces (`TokenFormat.compact`, the burn between the last two ingests, left
  out when zero, none in demo), `UsageStripChart` stacked by agent with each agent's 30-day total in its accessible name,
  `UsageRankedList` shares ("13.0M (Codex)"), the Sessions agent filter (shown with more than one agent) and label, and
  `VaultLedgerCsv`'s trailing `agent` column (always appended, Claude-only included). Skills stays Claude-only. Trends reads the
  agent roots too (2.48, `UsageTrends.build`, `UsagePageLoader.trends`): agent roots with tokens in the span stack into the weeks
  in source colors with a legend, the chart's accessible name gives each agent's total, a week reads "no record" only when every
  contributing source has a gap that week, an idle agent root changes nothing, top projects merge by name with shares, the
  footer's "History kept since" uses the earliest contributing root, and a Mac with agents and no Claude record still shows
  Trends. A Claude-only Trends is pinned as 2.47.1 drew it.
- **Erase.** Erasing an agent's record under Records on this Mac sets `vault.agentStopped.<agent>` and then purges; the agent
  stays stopped until its source is switched on again.

### The vendored zstd decoder

Codex writes `.jsonl.zst` and neither macOS nor Apple's Compression decodes zstd, so `Sources/CZstd` is zstd's own
decompress-only single-file decoder as a C target (`CZstd` in `Package.swift`). The tag (v1.5.7), the tarball's SHA-256 and the
amalgamation command are in the header comment of `zstddeclib.c`; `zstd.h` and `zstd_errors.h` are copied from the same tarball's
`lib/`, and the BSD licence is in `THIRD-PARTY-NOTICES.txt`. `Zstd.decompress` (Swift) streams through `ZSTD_decompressStream`,
caps the output (64 MB by default; Codex's burn reader raises it to 64 times the file on disk), decodes concatenated frames and
throws on a bad or truncated frame. To update: download the new release tarball, verify its published SHA-256, run the
tarball's `build/single_file_libs/combine.py -r ../../lib -x legacy/zstd_legacy.h -o zstddeclib.c zstddeclib-in.c` (the amalgamator
`create_single_file_decoder.sh` runs), then replace the `.c`, the two headers and the tag and hash in the comment together. `ZstdTests`
uses a made-up text fixture compressed once with the zstd CLI.

## Agent notifications (2.47.0)

A notification, the notch glow and a Desk card when Claude Code, Codex or the Antigravity CLI finishes a long turn, and when
Claude Code waits on you. The Mac port of Windows 5.0's agent notifications: the design is
`docs/superpowers/specs/2026-11-21-mac-agent-notifications-design.md`, the plan the same name under `plans/`, and the run's
decisions D1 to D10 are in `docs/cart-runs/2026-11-21-mac-agent-notifications-2-47/decisions.md`. There is no fourth surface:
Windows' taskbar flash has no Mac counterpart and the menu bar and the Dock stay quiet.

**Signals per agent.** Everything becomes an `AgentTurnEvent` (`Services/AgentTurns.swift`: agent, kind `started`, `finished`,
`stopped`, `waiting` or `idle`, project name, session, time, duration).
- **Claude Code** comes from the hook (below): a prompt sent is `started`, a Notification is `waiting` (or `idle` when no turn
  is open), Stop is `finished`; the duration is `finished` minus the session's last `started`, unknown without one.
- **Codex** comes from its rollouts (`CodexTurnReader`): `task_started`, `task_complete` (the duration from `duration_ms`) and
  `turn_aborted` (`stopped`). The project is the `cwd` of the `turn_context` in force; a rollout whose `session_meta` names
  `forked_from_id` or `parent_thread_id` is a sub-agent's and notifies nobody (the mark sticks). Compressed rollouts are
  finished history and are never followed.
- **The Antigravity CLI** comes from `brain/*/.system_generated/logs/transcript.jsonl` (`AntigravityTurnReader`): `USER_INPUT`
  is `started`; a `PLANNER_RESPONSE` with status `DONE` and no `tool_calls` key arms a 90-second wait, any new line cancels it,
  and expiry raises `finished` timed by that step, so the notification arrives about a minute and a half late. There is no
  `stopped`. The project is the 2.46 summaries lookup. Only whether the `tool_calls` key exists is read, never its value.
Neither Codex nor the Antigravity CLI writes a waiting signal, so neither ever says "waiting".

**The hook and its script.** Install and Update write three entries in each linked folder's `settings.json`:
`UserPromptSubmit` (`prompt`), `Notification` with the old matcher `permission_prompt|idle_prompt|elicitation_dialog`
(`waiting`) and `Stop` (`done`), each `async` with a 5-second timeout. One command serves all three
(`IntegrationInstaller.hookCommand`):

```sh
d="$HOME/Library/Application Support/Sanduhr"; /usr/bin/pgrep -xq Sanduhr &&
  /usr/bin/osascript -l JavaScript -e '<signalScript>' "$d" <prompt|waiting|done> >/dev/null 2>&1;
  /usr/bin/notifyutil -p com.626labs.sanduhr.claude-code.<prompt|waiting|done> || true
```

`signalScript` (JavaScript for Automation, on every Mac; python3 may not be) reads the hook's whole input once, which on a
prompt includes the prompt's text, and keeps only `cwd` (clipped to 1024) and `session_id` (128). It writes
`cc-signal-<unix ms>-<uuid>.json`, `{"v":1,"event":"prompt"|"waiting"|"done","cwd":…,"session":…,"at":<ms>}`, mode 0600, under
the hidden name `.cc-signal-….json.tmp` and renames it, so the app never reads half a file; it writes nothing once 100 signal files
wait. On `done` it also writes item 66's `watch-stop-*.json` background report (only while `watchers.json` holds
`"background":true`), because the input can be read only once; the `pgrep` gate stays in the shell. Its text holds no single
quote and is pinned by `SignalScriptTests`, which also runs it. Measured on 2.47: a median 47.5 ms per prompt, 50.5 ms on
done with background on, none of it waited on by Claude Code. The post comes after the rename, so a post from this hook always
finds its file.

**Routing a post: new or bare.** `ClaudeCodeSignal` registers the three names with `notify_register_dispatch`. On any post
`AgentNotificationsWiring.handlePost` first has the watcher read the waiting signal files. Files found: the post is the new
hook's, the rules decide everything and the legacy glow does not fire (`Route.notifications`). No file: an older hook (or a
file the 100-file cap dropped), so a bare `waiting` or `done` lights the notch glow under the glow switches exactly as in
2.46 and nothing else (`Route.legacyGlow`); a bare `prompt` is nothing. Each file is read and deleted at once; one older than
10 minutes, over 4 KB or malformed is deleted unread, a leftover `.cc-signal-….tmp` older than 10 minutes is removed, and a
timestamp more than 60 seconds ahead is dropped. A malformed stdin still writes a signal, with no identity (the `-` session).
Every older hook command (item 51's open-link, item 66's, 2.46's) reads as Outdated and Install or Update rewrites it in place.
The `sanduhr://claude-code` link keeps 2.46's two events (`waiting` and `done`) and nothing else. At launch nothing replays:
the first pass over waiting files records each turn's start and raises nothing.

**Following the files** (`AgentActivityWatcher`). One FSEvents stream per followed agent home, filtered to the rollout and
transcript paths, falls back to a 30-second poll if the stream fails; a ticker runs only while it has work (5 seconds while an
Antigravity end is armed, 30 while polling). Offsets are kept in memory per file, with a torn last line held for the next read.
At launch a file changed in the last 10 minutes is read from up to its last 4 MB to learn whether a turn is open, without
notifying; an older file starts at its end and is read when it grows. A missing home is not followed and is noticed on a later
`update`. Paths go through `realpath`, since Foundation strips `/private`. Codex's homes are `CodexHomes` (`~/.codex` plus the
app's own `CODEX_HOME`, as 2.46); the Antigravity CLI's is `~/.gemini/antigravity-cli`. An agent is followed only while its
switch is on (Codex and Antigravity: Sources; Claude Code: the updated hook in at least one folder, an outdated hook doesn't
count, and the claude.ai usage source plays no part, D9). Demo mode follows nothing. A Mac with only Claude's usage on and no
updated hook follows no stream and runs no timer.

**The rules** (`NotificationRules.decide`, pure). In this order: the idle switch, `started` (never interrupts), the threshold,
the surfaces' switches, quiet hours, then the front app (read lazily, only when an interrupt is otherwise due) and the limiter
(one kind at most every 20 s per agent and session, no `finished` within 5 s of a `waiting`; quiet hours and the front-app
rule never use up a slot).

| Event | Notification and glow | Desk card |
|---|---|---|
| `started` | Never | A card with a running timer |
| `finished` | At the threshold or longer, with the agent's app not in front | Always |
| `stopped` | As `finished`, worded "stopped" | Always |
| `waiting` | At once, unless the agent's app is in front | Always |
| `idle` (Claude Code) | Only with the idle switch on, then as `waiting`; shares the waiting glow switch and slot | Never |

An unknown duration never interrupts unless the threshold is Every turn. "In front" is `NSWorkspace.frontmostApplication`'s bundle
id against `ClaudeCodeGlowRules.terminalBundleIDs` for every agent, plus, for Codex, an app named "Codex" or a bundle id starting
`com.openai.` (D3; the exact id was not readable on a Mac without Codex, so a wrong match only means a notification while the
Codex app is in front). The repeat of an end (same agent, session, kind and time) that the limiter would let through after 20 s
is dropped, so a wake after sleep raises one notification and never a negative time.

**Surfaces.**
- **Notification** (`AgentNotifier`, `Notifier.postAgent`): title "Claude Code finished", "Codex stopped" or "Claude Code is
  waiting on you"; body "your-project, 4m 12s" (the project alone for waiting and the idle reminder; durations print zero-padded,
  "45s", "4m 05s", "1h 02m"). The identifier is `agent-<agent>-<session>`, so a session's newer notification replaces its older
  one; the idle reminder has its own. Thread `sanduhr-agents`; the alert sound setting applies. A click shows the widget
  (`AppDelegate.showPanel()`); limit alerts' banners and clicks are unchanged (pinned). Quiet hours (`AlertSettings.quietEnabled`,
  `quietStart`, `quietEnd`) hold the notification and the glow; Alerts' master switch and delivery route are not consulted.
- **Notch glow** (`NotchGlowController`): `fire()` takes an optional `#RRGGBB`. `finished` and `stopped` glow in the agent's Sources
  color; `waiting`, `idle` and every other glow keep the notch ink. Where it shows follows the existing target settings.
- **Desk turn card** (`WatcherSource.turn` on the watchers board, `WatcherBoard.applyTurn`): "Codex · your-project", a running
  time starting at the event's own time (clamped to the last hour), then "finished · 4m" for about a minute before it fades; a
  `started` on a running session refreshes it. A running card loses touch after an hour (Antigravity's after 10 minutes) and is
  removed 60 seconds later; a turn still writing keeps it alive, with activity reported at most once a minute. The card needs
  the watchers piece placed and not "Let Claude show watchers", stays out of the Claude Code band, and is hidden in demo mode.
  Switching an agent off, or the card switch, clears its cards.

**Settings ▸ Notifications** (`SettingsSection.notifications`, icon `bell.badge`, after Alerts; `NotificationsSettingsView`, words
in `NotificationsPageCopy`): a row per agent (what it supports, its switch state, and for Claude Code each linked folder's hook
status with Update; Codex and Antigravity read "Switch it on in Usage ▸ Sources" while off), the notification, glow and card
switches, "Only for turns longer than" (Every turn, 30 seconds, 1 minute, 2 minutes, 5 minutes; waiting always counts), "Not while the
agent's app is in front", the idle reminder, and **Try it** per surface, which shows a sample through `AgentNotifier.tryIt`
whatever the switches say. macOS permission is asked when the notification switch turns on or its Try it is pressed; while macOS
has not been asked an "Allow Notifications" line is there, and a refusal shows a line with Open System Settings. The glow
switches are the Desk-defaults keys Notch ▸ Glow already shows (`notchGlowClaudeDone`, `notchGlowClaudeWaiting`,
`notchGlowClaudeSkipTerminal`), their captions widened from Claude Code to every agent, so nothing is migrated.

| Setting | Key (standard defaults unless noted) | Default |
|---|---|---|
| Notification | `agentNotifications.banner` | On |
| Desk card | `agentNotifications.card` | On |
| Glow on finished / on waiting | `notchGlowClaudeDone`, `notchGlowClaudeWaiting` (Desk defaults) | Off, unchanged on upgrade |
| Not while in front | `notchGlowClaudeSkipTerminal` (Desk defaults) | On |
| Threshold, seconds (0 is Every turn) | `agentNotifications.threshold` | 60 |
| Idle reminder | `agentNotifications.idle` | Off; On once if `notchGlowClaudeWaiting` was on |
| Upgrade rule ran | `agentNotifications.migrated` | set at first launch of 2.47.0 |

A change for people who had the glow on: with the updated hook, a finished glow waits for a one-minute turn; Every turn restores
the old behavior (the CHANGELOG says so). An outdated hook's glow is unchanged.

**Privacy.** No network, no new library and no new permission beyond the notification one the app already asks for. Codex and
Antigravity files are the ones 2.46 reads, now also for turn markers and step status, never `last_agent_message`, a step's
`content`, `thinking` or `tool_calls` value, or any message text. The hook reads the prompt on stdin and keeps only the folder and
session. `cc-signal-*.json` holds a folder path and a session id and is deleted as read; turn state lives in memory only; the
notification's text (agent, project, duration) stays in macOS Notification Center until cleared. Reset Sanduhr… removes any signal
file with the rest of Sanduhr's folder (step 3). Failures: an unparsable line is skipped and never thrown out of the watcher, a
malformed, oversized or stale signal file is deleted unread, a Codex rollout compressed or removed mid-turn drops that turn (no
`finished` is invented), and a surface that throws is logged by type without stopping the others.

**Smoke.** `smoke do notify agent=<claude|codex|antigravity> kind=<started|finished|stopped|waiting|idle> [session= project= duration=]`
feeds a made-up event to `AgentNotifier.handle`, so the real rules decide (switches, threshold, quiet hours, front app, limiter);
`notify kind=post event=prompt|waiting|done` runs the routing a Claude Code post takes without posting a Darwin name (drop a
`cc-signal-<unix ms>-<random>.json` into Sanduhr's folder first for the file path; with none it is a bare post). `state.yaml` has
`agent_notifications` (the settings, `events` handed to the notifier and `last`: agent, kind, the three surface flags, glow color,
title and body), `turn_cards` (agent, project, state and whole seconds) and `agent_watch` (what is followed, by folder label and
mode `fsevents`, `polling` or `post`; never a path). A banner posts a real notification, so a run that raises one leaves it in
Notification Center. Section 81 of `docs/mac-smoke-test.md` walks it; `smoke/README.md` has the syntax and
`smoke/selftest.rb` the fixtures. The idle CPU bar with Codex and Antigravity on and quiet is under 1 percent of a core, measured with cputime deltas (section 81).

## Mods

Item 64, slice 1: Settings, Mods & Config (Mods before Settings v2; under Claude Code) lists every mod and plugin each Claude Code
folder loads, read-only. The folders are the ones Integrations lists: `~/.claude`, the
`~/.claude-*` folders and `CLAUDE_CONFIG_DIR`'s (`ClaudeCodeFolders.discover`, which now skips
`*.config-backup-*` copies a config tool leaves beside a home, unless `CLAUDE_CONFIG_DIR` names
one), the accounts' linked folders and the folders Sanduhr installed into.
The "What a new session starts with" card sits above the Catalog, By Folder and Compare tabs, so it shows on every tab (anchor `session-load`).

**The ground (item 71, slice 0).** `ClaudeCodeFolders.discover` also skips `.claude-backup-*`
folders a seat migration leaves. **Add Folder…** under the folders keeps a folder discovery
doesn't find, as a Sanduhr preference (defaults `seats`: `{labels, marks, added}`, absolute
paths, never in a log or state.yaml; nothing is written into the folder), listed while it still
looks like a Claude Code folder, with **Forget Folder** in its box; Claude Code's page lists
those folders too. **The `.claude.json` placement rule:** Claude Code reads `~/.claude.json` for
`~/.claude` when `CLAUDE_CONFIG_DIR` is unset, and `~/.claude/.claude.json` only when the
variable names `~/.claude` (such a start creates a 423-byte stub there with no sign-in). With
both files, the one holding `oauthAccount` wins (nothing in it is decoded), then the newer, and a
tie goes to `~/.claude.json`; the folder's box on Mods & Config names both. Remove edits the
file each receipt names, so an entry written into the stub under the old rule comes out of the
stub; the rule's file is used only when no receipt names one, and when only an unreadable
receipt does, Remove changes nothing and says so. **Receipts** (`installs.json`) decode record
by record (`ReceiptLog`): a record that doesn't decode is reported on Mods & Config and kept byte
for byte on the next save, an unchanged record is written back from its own bytes (fields a newer
Sanduhr added survive), and the others still undo; a file that isn't a JSON array is moved aside
to `installs.json.unreadable`. While any receipt is unreadable or set aside, the launch prune
deletes no stamped folder and Remove keeps the scripts. **Foundations for slice 1:** `Seats`
(each folder with its user-chosen label, defaulting to the folder's name and never read from the
folder's files, and its mark: work when its linked account is marked work, else the per-seat
toggle, else unmarked; a link never marks a seat personal), `SeatWall` (only a personal seat is a
copy source), `ConfigMask` (by path: values under `env`, `headers`, `oauthAccount` or any key
naming a token, key, secret, password, credential, auth, authorization, bearer or cookie; by
value: URL userinfo, secret-named query parameters, the value of a secret-named flag or
`NAME=value`, `Authorization:` and `Cookie:` headers, `Bearer …` and key-shaped strings inside
commands, args and permission rules; names kept, never editable) and `ClaudeProcesses` (the seat
of each running `claude` of this user, from `CLAUDE_CONFIG_DIR` in its launch environment through
`KERN_PROCARGS2`; arguments and every other variable are dropped while parsing).

**Catalog | By Folder (item 71, slice 1a).** Under Sanduhr's own mod the page has two tabs,
**Catalog** and **By Folder** (`ModsTabBar`, `ModsTab.bySeat`, anchor `mods#inventory`; the screen
says "folder" for a Claude Code folder everywhere since 2026-10-17, the code keeps "seat"), the choice kept by the
page's model while the Settings window lives. Each seat is read once per load by
`SeatScanner.scan` (`SeatScan.swift`), files only: no CLI, no network, no marketplace refresh,
no mod or server started, nothing written. It reads the seat's `settings.json` (a file that
doesn't parse is reported with its line and column, never as empty), the plugins
`ModInventory.scan` finds plus plugin folders under `plugins/synced/` or `plugins/cache/synced/`
(`name@synced`; where claude.ai keeps a synced plugin's files is unverified, so a seat without
those folders lists none), the marketplaces in `plugins/known_marketplaces.json` and
`extraKnownMarketplaces` with the plugins their cached `.claude-plugin/marketplace.json` lists,
`agents/`, `commands/` (a subfolder's as `folder:name`), `output-styles/` and `skills/*/SKILL.md`
(`skills/synced/` labelled as from claude.ai) with each file's frontmatter `name` and
`description`, MCP servers from `.claude.json` (user scope, and each project's local entry),
`managed-mcp.json` and each plugin's `.mcp.json` or manifest `mcpServers` (transport, the URL's
host or the masked command, env and header names, never values), and for each project its
`.claude.json` lists (at most 400) the project's `.claude/` agents, commands, output styles and
skills, its `.mcp.json`, and the plugins its `.claude/settings.json` or `settings.local.json`
turns on (with install records at project or local scope). `ConfigCatalog.build` makes one
card per extension across every seat: plugins and mods by name (sources such as "Marketplace
alpha", "Inline folder", "Skills folder", "claude.ai (synced)", "Sanduhr"; two sources is the
**Duplicate** badge), the plugins every cached marketplace lists, Sanduhr's own `sanduhr-meters`
(always, first), and agents, skills, commands, output styles and MCP servers grouped by name.
A card shows its name, kind, version, description, sources, Check's risk line when Check ran,
what needs a look (declared and not installed, a missing folder, on twice in one seat), and a
chip per seat that holds it: the seat's label, its Work, Personal or Not marked badge and **On**,
**Off**, **Declared, not installed**, **In N projects** (never which) or **Its session only**. A
card with no chip is **Available** (Sanduhr's own mod says **Not installed** instead, the Studio's
word). A chip opens By Folder at that seat with the extension lit.
Filters: Kind, Folder, Everything, Installed somewhere, Available only, Needs a look (a duplicate,
a problem or a Check that failed), and search over name, description and sources. **Duplicate**
counts only sources a plugin is installed or turned on from; a marketplace that merely lists it
doesn't make one. Project plugins resolve as Claude Code does: managed `enabledPlugins` over a
project's `settings.local.json` over its `settings.json`, key by key, and a project-scope install
record means installed there, not on; managed `enabledPlugins` also switch a seat's own plugins.
**Demo mode** shows each card as `CatalogCard.demoView` draws it: every source, description,
version, problem and chip is recorded with whether a work seat supplied it, so demo keeps only
what a seat that isn't work supplied (a personal seat's description wins), and drops a card only
work seats hold or only a work seat's marketplace lists; the Folder filter offers no work seat, and
By Folder drops work seats. Descriptions and versions go through `ConfigMask.maskString`.
**Bounded reads:** only regular files are read (never a FIFO, socket or device), each with a
size cap (`.claude.json` 32 MB, `installed_plugins.json` and `marketplace.json` 4 MB, settings
2 MB, others 1 MB); a file over its cap, not JSON, or holding a comment or trailing comma (Claude
Code's strict JSON refuses both, Foundation's parser doesn't) is unreadable, and the Catalog
names each seat with such a file ("some files couldn't be read. See By Folder."). The walks of
`agents/`, `commands/` and `output-styles/` skip hidden folders (`.git`) and `node_modules`, go at
most three folders down and share a budget of 5,000 visits per seat; a spent budget marks the
seat's list partial. Symlinked subfolders aren't followed, so a link loop can't trap a walk and a
command kept behind a folder link isn't listed. A subfolder's command is named `folder:name`, as
the slash-commands docs name it. The page reads in two passes, Sanduhr's own mod rows first, so
Meters above the prompt never waits on the Catalog, and each seat's `.claude.json` placement is
read once and handed to the scan. Closing the Settings window puts the page back on Catalog. Nothing on the page writes to a seat except
Sanduhr's own mod.

**By Seat (item 71, slice 1b).** A seat picker (one chip per seat: label, Work, Personal or
Unmarked badge, and a green dot while a `claude` of this user runs in it, from `ClaudeProcesses`),
then the seat's header (its folder, linked account, install model, the Claude Code version read
from a native install's `versions/<v>` path, never by running `claude`, whether Sanduhr's own
`CLAUDE_CONFIG_DIR` names it, **Label** and the mark picker, Forget Folder for a folder added by
hand) and eight sections, each a disclosure with a one-line summary that shows collapsed
(`SeatSectionID`, `SeatSummary`). `SeatReports.build` reads every seat in one background pass
(files only: no CLI, no git, no network, nothing written; every value through `ConfigMask`):
**Settings** (`SettingsPrecedence.walk`, labelled "computed by Sanduhr", checked against the
settings, settings-reference and managed-settings docs: `managed-settings.json` then
`managed-settings.d/*.json` in name order merged into one managed layer (later file wins a value,
lists combine, blocks merge key by key, `fallbackModel` and `modelPicker` replaced whole,
`extraKnownMarketplaces` per entry), each row naming the file that set it, and a managed file that
doesn't parse is a lint because Claude Code won't start; then project local, project shared,
user. Objects merge key by key and lists combine at any depth; `fallbackModel` and `modelPicker`
whole; `availableModels` as-is from managed, merged otherwise; `modelSettings` per model;
`enabledPlugins`, `env`, `permissions`, `hooks` and `autoMode` one row per member; the docs'
exceptions table (`disableClaudeAiConnectors`, `maxEffortLevel`,
`permissions.blockReadsOutsideWorkingDirectories`, `enableArtifact` with `disableArtifact`,
`isolatePeerMachines`, `syncClaudeAiSkills`, `syncClaudeAiPlugins`, `useAutoModeDuringPlan`,
`autoMode.classifyAllShell`, `remoteControlAtStartup`, `crossSessionInbound`) each from the levels
it names; a value where it is ignored is left out with a warning (the user-or-managed keys, the
full list of `env` variables a project can't set, the sync switches in a shared project file,
and with `allowManagedPermissionRulesOnly` every non-managed permission rule). The seat view
walks managed and the seat's own file and counts the projects that set each key too, never
naming them. On a work seat a value's absolute paths outside the seat show as
"‹path outside the seat›" (`WallMask`), and so do hook commands. Each row has
its source and file, the honored badge, "this machine only" from `.seat/local-keys.json`, and the
lints: `Write(path)` allow rules, a `settings.local.json` in the seat folder, Windows paths,
`permissions`/`hooks`/`env` in `.claude.json`, a statusline command not on this Mac. A
`settings.json` with a comment or a trailing comma is unreadable, with the line and column,
because Claude Code's strict JSON refuses it even where Foundation's parser doesn't);
**Instructions** (`SeatInstructions`: the managed CLAUDE.md or `claudeMd` key, the seat's
CLAUDE.md, `rules/**/*.md` with their `paths` gates, `@` imports outside code resolved up to four
hops and marked outside the seat or unresolved, `claudeMdExcludes` with how many CLAUDE.md files
each matches, the warning when `~/.claude/CLAUDE.md` would load into a non-default seat, and each
project's `MEMORY.md` against 200 lines and 25 KB with links to missing files);
**Extensions** (`SeatExtensionsCheck`: agents, skills, commands and output styles with scope and
shadowing notes, `skillOverrides`, plugins enabled, installed and declared side by side, the
parity checks, every hook from settings and loaded plugins read-only, then item 64's Mods list
with Check); **MCP servers** (`SeatMCPView`: managed, local, project, user, plugin, with
shadowing by name, the same endpoint under two names, `.mcp.json` approval and the recommended
route); **History** (`cleanupPeriodDays` or the 30-day warning, `desktopSessionCleanupPeriodDays`,
transcript size, the last 30 days, the oldest session, `history.jsonl`, subagent folders that
outlived their session); **Housekeeping** (`SeatHousekeeping`: Sanduhr's backups first, temp
files, stray backups, copies beside the seat, a stub `.claude.json`, `bridge-spawn/`, project
keys and folders that differ only in case; read-only); **Seat** (`SeatRepo`: git clone,
copy-installed or plain folder, the branch from `.git/HEAD`, whether the origin in `.git/config`
matches `.seat/seat.json`'s remote (the match only, never the remote or the file's name),
`.seat/state.json` read in either spelling or "unknown schema", the kill switch, and the
never-list in three buckets from the seat's own `.gitignore`); **Drift** (`SeatDriftCheck`: keys
that differ, with masked values only between two personal seats and "differs" across the wall,
extensions one seat holds and the other doesn't, and routing from each project's
`.vscode/settings.json`, flagging a work seat's project that routes to a non-work seat). A work
seat's view never draws its project names: its imports read "Import 1" or "An import outside the
seat", its `claudeMdExcludes` and never-list patterns are counted, and a personal seat's routing
counts the projects routed into a work seat without naming them (in demo mode not at all).
Imports follow the memory docs: a bare `@README` imports, `\ ` keeps a space, a quoted path
doesn't; CLAUDE.md, rule and `MEMORY.md` reads are regular files only, capped at 1 MB and marked
when longer. `.vscode/settings.json` is read as JSONC (comments and trailing commas allowed);
Claude Code's own files stay strict. Never-list words match whole words of a pattern
(`keybindings.json` isn't a key file). Drift skips key comparison when either `settings.json` is
unreadable and says so, and in demo mode leaves work seats out of its counts. The transcript walk
counts every entry against its 200,000 cap and says when its sizes are partial. `.claude.json` is
parsed once per load, by the scan. `SeatMtimes` snapshots modification dates, and the tests use
it to prove building every report changes nothing.

**What a folder loads** (`ModInventory.scan`, files only, no CLI): the folders in its
settings.json's `env.CLAUDE_CODE_PLUGIN_DIRS` (`@inline`; off when `enabledPlugins["<name>@inline"]`
is false), every plugin in `plugins/installed_plugins.json` or keyed `<name>@<marketplace>` in
`enabledPlugins` (on only when that key is true; a key without a record, such as a `@synced`
plugin, is listed without files), plugin folders under `skills/` (`<name>@skills-dir`), and the
mods a session made under `dev-mods/<session>/` (the session folder itself, or each plugin folder
in it), which load in that session only. A row shows the name, version (the manifest's, else the
install record's), description, where it loads from, On, Off, Its session only or Missing (a
listed folder that isn't there), Mod or Plugin (a mod's `hooks/hooks.json` lists `modules`), and
what it touches. A `@synced` plugin from claude.ai that no settings file names has no trace on
disk, so `claude plugin list --json` (not called here) can count more than this page.

**What it touches** comes from the static scan shared with Integrations' status entries
(`ModStatusEntries.forEachSource`): a mod's source files read as text, never node_modules, hidden
folders, `.d.ts` files or tests (which name APIs without the mod calling them), at most 400 files
of 512 KB. Surfaces: a band above the prompt (`AbovePrompt`), a pane (`component: 'Pane'` or
`ui.open`), a status entry (`ui.status`), toasts (`ui.toast`) and slash commands (`command.run`
matchers, `command.register`, and any plugin's `commands/*.md`). Capabilities: runs programs
(`process.run`/`spawn`, a settings-style `"type": "command"` hook, an MCP server), uses the network
(`http.fetch`, an `"type": "http"` hook) and reads or writes files (`fs.*`). A mod's surfaces are
drawn in a TerminalPreviewFrame as a sketch (`ModSketch`): blocks stand in for its content, so
nothing is live text, labeled "Sketch: drawn by the mod in Claude Code".

**Check** runs `claude plugin validate <folder> --json` (`ModCheck`), which reads a plugin without
running its code; `claude plugin test`, which runs it, is never called. `claude` is the first
executable on PATH, then `~/.local/bin`, `~/.claude/local`, `/opt/homebrew/bin`, `/usr/local/bin`,
`~/.npm-global/bin` and `~/.bun/bin`; it runs with its own folder and Homebrew's first on PATH
(so a node script finds node), from the temp folder, and is stopped after 10 seconds. The JSON
becomes a risk card (`ModCheckReport`): whether Claude Code would load it, errors and warnings
with the folder's paths shortened, the hooks and `$` calls, and a risk level with its reasons:
high for programs, the network, writing files or settings, gating or rewriting what Claude does
(`tool.*`, `prompt.*`, `session.append`, `agent.*`, `telemetry.*`, `gatingHooks`) and
secret-looking environment names; medium for reading files or the environment; low otherwise.
Without `claude` the button is off and the page says why.

Other mods are read-only: the page says switching them comes later, and a copy of Sanduhr's mod
outside Sanduhr's folder (a checkout) is marked read-only too.

**Sanduhr's own mod** (slice 2, `ModSwitch.swift`, `ModsOwnSettings.swift`): a section at the top,
**Meters above the prompt** (anchor `mods#meters`), for `sanduhr-meters` with a switch per Claude
Code folder, Update and Remove, all through the receipt in `integrations/installs.json`, so each
undoes byte for byte. It is the mod's one home: Settings v2's slice 2 had moved these controls to
Claude Code's folder boxes, and on 2026-10-08 they came back here, because the meters above the
prompt are a mod and people look for a mod on the mods page. Claude Code's folder boxes and
Watchers' Above the prompt show its state per folder ("Meters above the prompt: on",
`MetersModStatus`) with **Mods & Config Settings…**, no controls. On in a folder without the
entry opens the install consent sheet (`MetersConsentSheet`), then installs through
`IntegrationInstaller.install(.meters…)` like the old Install…; an entry naming older scripts
(`.outdated`) shows Update, which installs again. The watchers' rows in the band stay switched on
Watchers (Show watchers above the prompt decides what `band.json` carries), and the band's looks
come from the statusline's Combine sheet, whose "…instead (animated)" stays there because it
changes the statusline command. A row in the inventory is Sanduhr's
when its path is a `…/Sanduhr/integrations/…/mods/sanduhr-meters` entry (`isOurModEntry`).

- **Off** writes `enabledPlugins["sanduhr-meters@inline"]: false` into the folder's settings.json
  (the documented switch for a plugin folder mod), keeping the list entry, the version and the
  mod's own options. The receipt's `switched` (`SwitchReceipt`) records the member as it was:
  its old value's bytes, or that the key (and `enabledPlugins` itself) was made, and what sat
  between empty braces.
- **On** undoes that switch. Where the user's own `false` is there, it writes `true` and records
  the `false`, which Off puts back. Where the folder's list has no entry, it asks, then adds one
  pinned to the app's stamped version, `integrations/<stamp>/mods/sanduhr-meters` (the receipt's
  `pinned`), through the same JSONEdit splice as Integrations' Install. Refresh keeps every stamp
  a receipt pins, so an app update never pulls a pinned version out from under a folder.
- **Update** shows when a pinned entry names a stamp other than the app's. It compares what the
  two versions can do: the validator's `$` calls and gating hooks when `claude` answers for both,
  else the static scan's capabilities for both (`ModCapabilities.added`). Anything new stops the
  update for a question ("The new version can also: …"); the version in use stays until you
  agree. Then the entry moves in place and the old stamp goes once nothing pins it. An entry
  through the `current` link (installed from Integrations) follows the app's updates as before.
- **Remove** is the installer's Remove for the mod, which now undoes the switch first: the folder's
  settings.json is back to its bytes from before Sanduhr touched it. A member someone changed
  since is left as it is.
- **What else decides.** Claude Code merges `enabledPlugins` key by key, and a project's value
  beats the user's. After each switch the page re-reads the managed settings
  (`/Library/Application Support/ClaudeCode/managed-settings.json`) and every project the folder's
  `.claude.json` lists (`.claude/settings.json` and `.claude/settings.local.json`, at most 400)
  and says so when one disagrees: "A project setting keeps it on in ~/code/app
  (.claude/settings.json)." Otherwise: "Takes effect in new Claude Code sessions (or after
  /reload-plugins)."

The Combine sheet's mod chips (Integrations, Statusline) link to the page: "Switch it on the Mods
page". A summary card (item 68's pattern) counts mods, plugins, how
many are on, the folders and any missing. state.yaml's `mods_page` holds flags and counts only.
Tests: `ModsPageTests` (temp folders and the validator's JSON captured as fixtures under
`Tests/SanduhrTests/Fixtures/mods-validate/`; Check against a stand-in `claude` script) and
`ModSwitchTests` (temp folders: off and on round trips byte for byte, the user's own off, a
member changed meanwhile, project and managed overrides, an update that asks and one that
doesn't, pinned stamps surviving refresh, Remove back to the original bytes).

## Top-center pill

Issue #119. A Mac mini, an iMac, an external display or a clamshell MacBook has no camera notch,
so the island never drew there. **Top-center island on screens without a notch** (Settings, Desk,
Notch, under the island switch; `notchPill` in the Desk defaults, off by default) draws the
island's two wings as one black capsule over the middle of the menu bar instead: the same wing
content (`NotchWingsView` with `pill`, no camera gap and no top flares), the same click to open
Settings, the same two-finger menus on now playing, a watcher or the indicators. Its window
(`DeskController.pillWindow`) is built next to the wings window, at the wings' level, and sized by
`NotchPill.frame` to the width the wings report (`NotchWingsView.onPillWidth`): as tall as the
menu bar, centered on the screen, never wider than 30 percent of it, never narrower than it is
tall. Both wings empty, nothing draws and the window hides.

The rules (`NotchPill`, all pinned): main screen only in this cut; never on a screen with a notch,
where the island draws; hidden while the menu bar is hidden (full screen, auto-hide) and while the
pointer is in the menu bar, so whatever sits under the pill can always be reached; the width cap
keeps room for app menus and status items on either side. The middle of the menu bar is not free
space the way the notch is, and the collision rule waits for real no-notch hardware: issue #119
keeps that check. While the pill is up, a notch glow outlines it (`NotchGlowLayout.shape` with
`hasPill`, shape `top`) and the camera fill light hugs it as it would the notch
(`DeskController.pillRect`). Nothing changes on a notched Mac, and nothing with the switch off:
`buildWingsWindow` is as it was.

Smoke: `smoke do notch-pill on|off|force` (`force` also writes `notchPillForce`, so a notched Mac
draws the pill for the smoke tools; `off` clears both), state.yaml's `notch_pill` (`on`, `forced`,
`shown`, `frame`), and the window is kind `pill` in tree.yaml.

    defaults write com.626labs.sanduhr.desk notchPill -bool true       # the switch; off by default
    defaults write com.626labs.sanduhr.desk notchPillForce -bool true  # debug: the pill on a notched Mac too

## Camera and mic indicators

Item 67. Indicators only, read-only: a red recording dot while any app uses a camera, and an
orange mic glyph while any app uses the microphone. In Settings, Notch, Camera and mic (all
in `com.626labs.sanduhr.desk`):

- **Show the red dot** (`avCameraDotMode`): Never (the default), For cameras without a visible
  light (`hiddenLight`), or Always. A MacBook's built-in camera has its own green light that can't
  be turned off, so a dot for it only repeats that light. `hiddenLight` shows the dot only when a
  running camera isn't built in (an external or Continuity camera: CoreMediaIO's
  `kCMIODevicePropertyTransportType` isn't `'bltn'`, read with the device list, never opening it),
  or the built-in one runs with the lid closed (IOPMrootDomain's `AppleClamshellState`, read again
  on every camera reading and screen change). `CameraLightVisibility` decides, pure. The switch
  before the picker (`avCameraDot`, a Bool) migrates once: on becomes `hiddenLight`.
- **Show a mic while the microphone is on** (`avMicGlyph`), off by default.
- **Pulse the dot gently** (`avPulse`, on).
- **Where they show** (`avPlace`, Settings v2 slice 2): `besideLeft`, `besideRight` (the default),
  `left`, `right` or `strip`. One picker for what were two controls, the side picker (`avSide`,
  still written for a side, so an older build reads it) and a wing or the strip set to Camera and
  mic (`NotchContent.avIndicators`). In a wing or the strip they show while one is in use and the
  place's own content the rest of the time (`AVPlace.content`, then `NotchContent.effective`); a
  place whose text is off puts them beside the camera. `SettingsMigrations` moves a 2.10 profile
  once: a place on Camera and mic becomes that placement and goes back to its default content,
  otherwise `avSide` becomes Beside the camera, left or right.

They run only while Desk runs and they are on. The top-center pill counts as the island
(`AVIndicatorPlacement.islandUp`): with the island switch on and either the wings or the pill up,
the indicators draw beside its text or in a chosen place, and the tab shows only when neither the
wings nor the pill is up.

**Motion** (`AVIndicatorMotion`). Coming and going is a 0.25-second ease-in-out opacity fade, the
island's room growing or shrinking with it in the same transaction; the tab fades its window. The
dot breathes between 0.55 and full opacity on a 1.6-second cosine, computed from each frame's time
(`TimelineView(.animation)`), not a state that flips. With Reduce Motion there is no breath and the
fades are instant. The slot beside the camera (`AVBesideSlot`) is always in the island's row: its
width is the layout's room (0 when nothing shows), its content clipped and faded with it, so it is
never inserted or removed and leaves nothing behind; `avDrawn` keeps the last indicators so the fade
out shows what was there.

**Signals.** The camera's is `CameraMonitor`, the camera light's own (CoreMediaIO's
`kCMIODevicePropertyDeviceIsRunningSomewhere`); `AVIndicatorController` runs a second instance, so
the indicator works with the camera light off. The microphone's is `MicMonitor`: Core Audio's
`kAudioDevicePropertyDeviceIsRunningSomewhere` on the default input device, with a listener on it
and one on `kAudioHardwarePropertyDefaultInputDevice`, so it follows a headset as it connects
(`MicWatch`, pure). No polling: C function listeners with a retained target as client data, as in
`CameraMonitor`, each hopping to the main queue. Both settle through `CameraActivity`: on at once,
off 0.5 s after the last device stops. Reading those properties opens no stream, reads no audio
and needs no permission, so macOS never asks; nothing in Sanduhr touches `AVCaptureDevice` or opens
an input. Sanduhr learns only in-use booleans, never which app; nothing is logged (a failed
listener call logs its OSStatus once) or saved. One limit: the flag is per device, so a headset
whose playback and microphone are one Core Audio device can show the mic while it only plays.

**Where they show** (`AVIndicatorPlacement`, `AVIndicatorSpot`). With the island up, beside the
camera on the chosen side: the island grows by their room (`AVIndicatorLayout.besideRoom`, the
dot, the mic and a 6-point spacing), so the wings keep theirs, and the strip under the camera
follows the same width. Picking **Camera and mic** for a wing or the strip (`NotchContent.avIndicators`)
moves them there instead; with nothing in use that place shows its own default, as Watchers does.
With the island off, or on a screen without a notch, they get their own small black tab at the
top (`badge`): against the notch on the chosen side, or at the top center like the camera light.
A click or a two-finger click opens a menu of read-only lines ("Camera in use", "Microphone in
use", disabled) and Notch Settings…, which opens Settings, Notch. Nothing mutes or changes a
device. The strip takes its clicks through `DeskHitTest` (`av_indicators`, key `strip`).

The camera dot is the only red dot in Sanduhr: a failed watcher draws a red triangle instead.

**Debug.** `smoke/smoke do av-test camera on|off` and `av-test mic on|off` fake a signal in
memory (shown through the same settings, a faked camera counting as one without a visible light;
off hands back the real one). `state.yaml` has
`av_indicators: {camera, mic, shown}`, `shown` one of `none`, `beside_left`, `beside_right`,
`places`, `badge`; the tab's window is kind `indicators`. `scenarios/av-indicators.yaml` runs it.

## Watchers

Live cards for work in flight (item 66, slice 1), on a notch place or in a Desk corner: a state mark
(running blue, waiting on you amber, passed green with a check, failed a red exclamation-mark
triangle rather than a dot, since a red dot means the camera is on, finished and lost touch
grey), the title, the time so far, `done/total` when there is a total, and a one-line note. Settings,
Watchers (its own page since Settings v2 slice 2; was a section of Integrations) is their one home:
two switches, both off by default (`watchersAgents`, `watchersBackground` in `com.626labs.sanduhr`),
Where they show, the glow rule and Above the prompt. Placement is the usual: Watchers as a notch
wing's or the strip's content (the most urgent watcher plus "+N", the place's default while there
is none), or the Watchers piece on the Desk (the stack, up to four, then "+N more"). The Watchers
page edits both inline, **On the notch** and **On the Desk**, on the same keys as the Notch page's
pickers and the Desk page's row (`WatcherPlacement.notchSpot`, `setNotchSpot`), and says whether a
waiting watcher can glow the notch now and why not (`WatcherPlacement.glowStatus`). A click opens
the watcher's link (https only); a two-finger click opens Dismiss, Dismiss All and Watchers
Settings…. "Waiting on you" pulses (not with Reduce Motion) and fires the notch glow once, when
watchers show somewhere and Desk runs. Passed and finished fade after 6 seconds; failed
stays until dismissed; a watcher with no update for its window greys as lost touch (10 minutes for
an agent's; an automatic one is confirmed at each Stop and greys only after an hour without one, the
session closed mid-task). Most urgent first: waiting, failed, running, lost touch, then the rest.
Everything is in memory: quitting drops every watcher.

**The notch line.** A notch place on Watchers plays an intro when the top watcher changes (its id)
or its state does (`WatcherIntro`): the full line, "PR 140 CI: combine statuslines · 2m · 4/12 +1",
scrolling through once with now playing's timing and fade (`ScrollOnceText`, `NowPlayingScroll`)
when it doesn't fit, or held 4 seconds when it does. Then it rests on "<short> · <done/total>"
("PR 140 · 4/12 +1"), "<short> · <elapsed>" without a total. With Reduce Motion it goes straight to
rest. The phase lives on `DeskModel.watcherIntroUntil` (its length measured for the widest wing),
so the wings' width follows it: up to the wing maximum during the intro, back to the short form
after. The short title is the agent's `short` (up to 12 characters), else derived from the title:
"PR 140" from "PR 140", "PR #140" or "pull 140", else "#140" from a number anywhere, else "v2.8.0"
from "Release 2.8.0" or "v2.8.0", else the first word clipped to 10 characters. Background tasks use
a workflow's name or the description's first word. The Desk rows keep the full title.

**Agents (`watch_start`, `watch_update`, `watch_end`).** The MCP server checks the arguments (title
1 to 80 characters on one line, short up to 12, link `https://` only and at most 2048 characters, total 1 to
1,000,000, note up to 140 characters, state running or waiting, result passed or failed, ids it
started this session) and refuses with `watchers_off` unless `watchers.json` (written by the app)
says `"agents": true`. Then it writes `watch-request-<ms>-<seq>-<id>.json` (0600, atomic) and returns
the id at once; the app (`WatcherStore`, on the shared `HandoffWatch`) reads each request in name
order, deletes it, decodes it again (`WatcherRequest`: stale after ten minutes, a bad link or total
dropped) and updates the board (`WatcherBoard`, pure). `work: true` from the agent, or a request from
a Claude Code folder (`CLAUDE_CONFIG_DIR`, else `~/.claude`) linked to an account marked **Work
account** in Settings, Accounts, Data, tags the watcher: work watchers hide while demo mode is on.

**Claude Code's background work.** The Stop event of the Claude Code hook also hands over the session's
`background_tasks` (Claude Code 2.1.288's `StopHookInput`), only while `watchers.json` says `"background":true`. Since 2.47.0
that is the same one script that writes the notification signal (`signalScript`, see Agent notifications; Claude Code's input
can be read only once, so one script does both). The command, as `IntegrationInstaller.hookCommand` writes it for every event
(`done` here):

```sh
d="$HOME/Library/Application Support/Sanduhr"; /usr/bin/pgrep -xq Sanduhr &&
  /usr/bin/osascript -l JavaScript -e '<signalScript>' "$d" done >/dev/null 2>&1;
  /usr/bin/notifyutil -p com.626labs.sanduhr.claude-code.done || true
```

`pgrep` gates the script (watchers.json outlives a quit Sanduhr): no report or signal waits in the folder for a later launch,
and a report written longer ago than a request's ten minutes is deleted unread anyway (`WatcherStore.isStale`). The post is
made either way. Before 2.47.0 the Stop command ran a separate `stopTasksScript` behind a shell `grep` of `watchers.json`; that
text is gone, and that command is one of the older generations that read as Outdated.

On `done`, with background on, the script keeps the session id, `CLAUDE_CONFIG_DIR` and per task (at most 20) only `id`,
`type`, `status`, `description` (clipped to 120) and a workflow's `name`; never `command`, `last_assistant_message`,
`transcript_path` or `cwd`. It writes `watch-stop-<ms>-<uuid>.json` (0600, renamed into place) and the app deletes it on reading.
Each task becomes a watcher (`b:<session>:<task id>`, the description as title, "background shell", "workflow deploy" and so on
as the note); a task missing from the session's next Stop ends as finished (result unknown). The glow still fires as in
item 51 on a bare post, and a post with a signal file goes down the notification path instead.
Installs from before this version show **Outdated**; Update rewrites the entries in place.

**Above Claude Code's prompt.** **Show watchers above the prompt** (off by default) hands the
watchers to the meters mod through `band.json` (see the meters mod above): a row each above the
prompt in every Claude Code folder with the mod installed. Only an agent's watcher's title, short
title, state, progress and times are written, and for background work its kind and state; it is
rewritten on each change and each minute while watchers show, and switching off takes them out.

`state.yaml` has `watchers: {count, states, placements, agents, background}`, never a title, note,
link or description. `smoke do watch-test start|wait|pass|fail|clear` drives a made-up watcher
through the same decoding, whatever the switches say; `scenarios/watchers.yaml` runs it.

## Desk layout

Settings, Desk places each Desk piece (item 59; the pure pieces in `DeskArrangement.swift`; per display since 2.44.0, `docs/superpowers/specs/2026-11-14-mac-desk-per-monitor-design.md`):

- **Eight places.** The four corners, Top center, Bottom center, Middle left and Middle right.
  The top and bottom of a side share a column with a spacer between them, as before, so a growing
  meeting list pushes against the message instead of drawing over it. A side's middle sits in the
  same column, halfway between its top and bottom stacks, so a tall corner pushes it rather than
  drawing over it. The centers share a column of their own between the sides: while a center has
  a piece, the sides draw only in the room it leaves (`DeskColumnsLayout`,
  `DeskAnchorGeometry.columnWidths`, 24 points either side), so a long message at Top left wraps
  and shrinks instead of running under the meters at Top center. Top center sits below the
  notch, and below the island's strip while the island draws (`DeskAnchorGeometry.centerDrop`,
  10 points of room); on a screen without a notch it sits on the top margin like the corners.
  Margins stay global.
- **Your order.** The Order list shows each place that has pieces, top to bottom. Drag a piece up
  or down to reorder it, or onto a piece in another place to move it there; VoiceOver has Move Up
  and Move Down. Picking a new place for a piece keeps the other pieces' order: it goes before the
  first piece there that Settings lists after it.
- **A size per piece.** 60% to 160% in 10% steps, kept when the piece moves. Every piece scales
  from the clock size in Desk Look, the message from its own size.
- **A display per piece (2.44).** Each placed piece draws on the **main display** (the menu bar
  display, `NSScreen.screens.first`, not `NSScreen.main`), on **All displays**, or on one display by
  id (`DeskDisplay`). Main is the default: a layout from before 2.44 has no display and reads as
  main, so nothing moves on update. The display is a suffix on the piece's word, `@all` or
  `@<UUID>` (the display UUID, `CGDisplayCreateUUIDFromDisplayID`, which survives reboots and
  resolution changes, unlike a `CGDirectDisplayID`), and the word is then always the long form, all
  five fields (`clock:tl:1:0:bar@all`): a 2.43 build reads fields 1 to 3 and ignores the rest, so it
  keeps the piece's anchor, size and tilt and only loses the display. A piece whose display is not
  connected draws on the main display at the same anchor and nothing is rewritten, so it returns
  when the display does. A stack is a display and an anchor, so `tl` on two displays are two stacks,
  each with its own slant. Settings' Display picker, Arrange's Show on and `monitor` in
  `get_desk` and `propose_desk` ("main", "all" or an id from `monitors`) all edit this one setting.
- **The map.** The Layout card (`DeskLayoutMap`) draws the screen with the menu bar, the notch (and
  the island), the Dock on its edge and each piece outlined at its place, in its order and at its
  size, live, from the same `DeskArrangement.stacks` call the Desk draws from.

The layout string grows backward compatibly: each word is `widget:anchor`, or `widget:anchor:scale`
with a size other than 1 (`clock:bl:1.2`), and the pieces at one anchor stack in the string's
order. An older string (corners only, no sizes) draws exactly as before (pinned by a test against
the old reader) and is written back unchanged. An anchor this build does not know puts the piece at
its default (the message top left, the rest bottom left) instead of hiding it; an unreadable size is
1, a size outside the range is clamped; a widget named twice keeps its last word; a widget word this
build does not know is dropped on the next change. Older builds skip a word with a size, so going
back to one hides the sized pieces until they are placed again.

`desk_pieces` in the smoke state lists each drawn piece's `piece`, `anchor`, `order` (its place in
the stack, 0 at the top) and `scale`; `scenarios/desk-layout.yaml` reorders a corner and moves
pieces to the new places, checking `desk_frames_ok` each time.

### Arrange on the desktop

Arrange mode (item 60) edits the same layout on the desktop itself, without Settings. It starts
from **Arrange Desk…**, which is in the shared menu (`MenuCommand.arrangeDesk`: the menu bar item's
menu, the widget's menu, the Desk's clock menu in the menu bar, and the shared part of the meters'
menu), at the end of now playing's, a watcher's and the camera and mic indicators' menus, in the
shared menu a two-finger click on a meeting row, the calendar note or the account name opens
(`DeskHitTest.hasSharedMenu`), and on Settings, Desk's Arrange Desk… row. While Desk
is off the menu item is off and says why ("Turn on Desk to arrange it on the desktop.", under the
item and as its tooltip), as the Settings button does. The clock, the message and the claude line
open the same shared menu while **Clock and message take clicks** is on (see Desk clicks below);
off, they let every click through to the Finder and the menu bar and widget menus cover them. The
pure pieces are in `DeskArrange.swift`, the views and the bar's panel in `DeskArrangeViews.swift`.

- **What shows.** Every piece gets a dashed outline with its name and a round resize handle on the
  corner facing the middle of the screen (`DeskArrange.handle`). A piece with nothing to draw (now
  playing while nothing plays) still gets a small box to grab.
- **The bar floats.** The bar with what to do, Cancel and Done is not on the Desk window (which sits
  just below normal windows, so any app window covered it). It is its own small borderless panel
  (`DeskArrangeBarController`, an `NSPanel` at the floating level on every Space) centered on the
  visible frame of the display under the pointer (`DeskArrange.barOrigin`, `DeskArrange.barScreen`),
  shown while arranging, moved when the pointer crosses to another display and with the Desk on a
  display change, and closed when Arrange ends. It reads "Return or Done keeps the
  new layout. Escape or Cancel puts it back." Sanduhr activates and the panel takes the key.
- **Keys.** While arranging, a local key monitor ends Arrange mode wherever the key focus is in
  Sanduhr (the panel, the Desk window after a click on a piece, the widget): Return and keypad
  Enter are Done, Escape is Cancel (`DeskArrange.endKey`, which answers `DeskArrangeEnd`).
- **Settings steps aside.** An open Settings window (where Arrange is often started) is ordered out
  for the duration and brought back, key and in front, when Arrange ends by any route
  (`DeskArrangeStash`).
- **Move and reorder.** Dragging a piece fades it, an outline follows the pointer, and the eight
  anchors light up as dots, the one it would land on bigger. A drop over a stack (its pieces'
  frames plus 26 points for the outline and the name, `DeskArrange.stackBounds`) goes to that
  stack, the dragged piece's own first (`DeskArrange.target`), so a tall stack whose top reaches
  past the halfway line to the next anchor still reorders. Anywhere else it goes to the nearest
  anchor (`DeskArrange.nearest`, measured as shares of the content's width and height so every
  screen shape has the same zones). It lands in front of the first piece there whose middle is
  below the pointer (`DeskArrange.pieceAfter`, `DeskArrangement.put`).
  Anchors, not free placement: a layout survives other displays and Dock moves.
- **Resize.** The handle's drag grows or shrinks the piece by its share of the piece's width plus
  height, snapped live to Settings' 10% steps within 60% to 160% (`DeskArrange.scale`).
- **Nothing saved until Done.** `DeskArrangeMode` (on `DeskModel`) holds the saved string verbatim
  and a working copy that DeskView draws. Done or Return write the working layout once, and only
  when it differs; Cancel or Escape drop it, so the saved string is exactly as it was. Settings' places
  and order are greyed meanwhile. Desk turning off cancels it.
- **Clicks.** While arranging, a full-screen plate at the hit-plate alpha (`DeskArrangePlate`) gives
  every point a drawn pixel and the window takes the mouse over its whole frame
  (`DeskArrange.takesMouse`); the pieces' join, account and menu clicks are off. The window may take
  the key only then (`DeskWindow.takesKey`). Afterwards it goes back to clicks only where something
  is drawn, exactly as before.
- **Same rules.** The Desk lays the working layout out with the same margins, Dock clearance and
  notch drop, and the anchor dots use the same geometry (`DeskAnchorGeometry`). With Reduce Motion a
  drop has no snap animation. VoiceOver gets Move Up, Move Down, Bigger and Smaller on each piece.

- **Across displays (2.44).** Arrange runs on every Desk window, and while it runs every connected
  display with an id has one (`DeskWindowPlan.plan(arranging:)`), so a piece can go to a display that
  had none; Done or Cancel plans from the layout again. Each window shows its own pieces with the
  same chrome and takes the mouse over its whole frame. A drag keeps its start window's coordinates;
  the drop is moved by that window's offset onto the window under the pointer
  (`DeskArrangeMode.drop`, the pure `DeskArrange.dropped`): within one window it is the drop above,
  onto another the piece takes that window's display (`.main` for the main one) at the anchor it
  lands on there, and the lit anchors and the ghost show on the window under the pointer. **The All
  displays rule:** a piece on All displays stays on All displays wherever it is dropped, within a
  window or onto another; only its anchor and place change, everywhere. The companion stays on the
  main display; dropped on another window it does not move. With more than one window, or a piece
  already off the main display, a piece's name tag gains **Show on** (This display, All displays;
  `DeskArrange.showOn`): All writes `@all`, This display the window's display. One display shows
  none of it. The Hidden strip stays on the main window, and a slanted stack on another window is
  dropped on by the box around what is drawn (only the main window reports folds).

`desk_arrange` in the smoke state has `active`, `changed`, `working` (the layout string being
edited), `click_through` (`whole` or `drawn`) and `bar_visible` (the floating bar is on screen);
the `desk-arrange start|test|done|cancel` hook drives it, and `scenarios/desk-arrange.yaml` starts
it from Settings, checks that Settings steps aside and comes back, that the bar shows only while
arranging, that Cancel leaves `layout` alone and that Done writes it.

### Desk windows per display

One Desk window per display that has pieces (`DeskWindowPlan`, `DeskController.buildWindow`): the
main one on the menu bar display (`NSScreen.screens.first`, not `NSScreen.main`) carries every role
it always had (the notch, wings and pill, the Dock follower, drawers, the companion, the camera
badge and the click layer's main plates; Arrange runs on every window, see Across displays above), and each other display a piece draws on
(`DeskScreens.showsOn`) gets a plain window at the same level, click-through the same way. A window
draws only its own share (`DeskWindowPlan.stacks`); a piece on All displays draws on every window, a
piece whose display is not connected falls back to the main one. The companion is one piece with one display (2.45): it draws in the one
window its display resolves to, All displays or a display that is not connected reads as main, and it
re-seats only when its window changes.
Each window has its own geometry (`DeskScreenGeometry`: size and menu bar from its screen; the notch
of that screen and the Dock's share of it when the Dock is always shown, so pieces clear both on every
display; the auto-hiding Dock's slide follows the display under the pointer, one display at a time, `DockTarget`, and reaches
another window through `DeskModel.extraDockInsets`). Frames from another window reach the model moved by its
offset from the main window (`DeskFrameReporting`), so the one hit test covers every display. Frames
are kept per window (`DeskModel.windowFrames`) and a click is judged against the window under the
pointer, so every copy of an All-displays piece takes clicks (2.45) and a piece on one display lets
clicks through on the other. A slanted stack reports its fold on every window, so it clicks by its
shape everywhere. Windows are rebuilt on a display change and come or go when a
layout change adds or empties a display; OLED care drifts and dims them all.

### Desk clicks

The Desk window is transparent and sits just below app windows, and the window server hands a
transparent window a click only where a pixel is drawn and only while it takes the mouse. So Desk
takes the mouse only over its click areas (`DeskHitTest`, from the frames the pieces report through
`onGlobalFrame`), and a near-invisible plate behind each one (`DeskPointerMenu.hitPlateOpacity`,
alpha 3 of 255) makes the gaps between letters count. Everywhere else clicks go to the desktop.

**Clock and message take clicks** (Settings, Desk, Clicks; desk suite key
`piecesTakeClicks`; on when the key is absent, so an existing Desk keeps its clicks, and written off
for a new install by `DeskFirstRun`) adds the clock (time and date), the message (the day's line, a
special day's stack, or the line taking its turn with Take turns or Scroll) and the claude line to
those areas (`DeskPieceClicks`; kinds `clock`, `message` and `claude_line`). A two-finger click on
any of them opens the shared Sanduhr menu (Arrange Desk…, Settings… and the rest) instead of the
Finder's desktop menu; the clock's adds **Desk Look Settings…** and the message's **Edit Messages…** at the
top, and the shared Settings… reads All Settings… there. A plain click on any of them does nothing, like the meters (the account name inside the line still
switches accounts). The cost: a desktop icon right beneath one of them can't be clicked there while
the switch is on. Off, nothing is drawn behind them and they are not click areas, exactly as before.

File drags: while a mouse button is down, Desk never changes whether its window takes the mouse
(`DeskPointerDrag`). A file picked up elsewhere on the desktop is dragged with the window still
ignoring the mouse, so passing over the clock or the message never makes the plates a drop target,
and the drop lands on whatever is beneath. The button coming up lets the window catch up with the
pointer. A drag that starts on a piece itself is Desk's until the button comes up. This rests on
`ignoresMouseEvents` being set before the drag starts, not on toggling it mid-drag, which
the window server is not documented to honour for a drag already under way; it has not been
checked against a live Finder drag in a test (see the smoke test).

## The fold and meter styles

Two Desk looks that ride in the layout word (2.37.0). The layout word is now
`widget:anchor:size:slant:style` (`meters:tr:1:0:ring`); the slant is written only when not 0 and the style only
when not `bar`, with the size and the slant holding their places, so every older layout reads and writes unchanged
and a 2.36 build reads the size and ignores the rest. No new file and no new preference.

- **The fold (a slant per stack).** Settings, Desk, Slant has a stepper per place that has pieces, whole degrees
  from -20 to 20; negative rises to the right, 0 is straight. The slant is the stack's, so the pieces at one place
  share it: a piece that joins a stack takes the stack's slant, one alone keeps its own (`DeskArrangement.setTilt`,
  `stackTilt`). A layout string whose pieces at one place disagree still reads (the stack slants by its first piece);
  the refusal lives in `DeskArrangement.tiltConflicts`, which a design from Claude goes through. Drawn as one
  `transformEffect` shear on the stack's container, plate included, with a `DeskFoldLayout` that reserves the
  slanted height, and only when the slant is not 0: at 0 nothing changes, which keeps idle CPU flat (`DeskFold.swift`,
  `DeskView.swift`). A change from 0 to slanted rebuilds the stack once. Under the shear SwiftUI reports the bounding
  box of what is drawn, so `DeskFold.layoutFrame(fromBounds:)` takes a frame back to the layout before Arrange Desk
  and the click areas hit-test it (`DeskHitTest` has the quad math). Arrange Desk outlines and drags the slanted
  quad; a drop is judged where the pointer is on the stack's own face. OLED care's drift sits inside the shear.
  Plates stay per piece (not one shared plate per stack, as on Windows) and slant with the stack.
- **Meter styles.** Settings, Desk, Style (a menu under the Claude line and the meters, shown while the piece is
  placed): `bar` (today's look, the default), `slim` (a line of label and value over a thin bar; the Claude line
  becomes two short rows), `ring` (small 270-degree arc gauges with the value inside and a short name in the open
  bottom, side by side) and `ticks` (ten cells, unlit ones a faint outline, a reading above zero always lights
  one). Rules in `DeskMeterStyleModel`, drawing in `DeskMeterStyleViews`. A Claude limit keeps its pace mark in
  every style; slim, ring and ticks leave out the reset line. Two departures from Windows: a nearly-full ring shows
  the warning triangle above its value (a colour-only cue fails the bar the other styles meet), and the alert pulse
  is not applied to slim, ring or ticks. Nothing animates in the new styles. Settings previews still draw bars.
- **An unknown style word reads as bar.** A style on any other piece is dropped on the next change.

## OLED care

Settings, Desk, **OLED care** (desk suite key `deskOledCare`, off when absent; the rules are in `OledCare.swift`, ported from Windows' `OledCare`). With it on and the Desk showing: every 3 minutes each Desk piece's offset moves to the next point of a 16-point figure-eight (6 points wide, a 48-minute loop), as one animation, clamped clear of the menu bar, the notch and the Dock; after 5 minutes without input the Desk window eases to 0.40 opacity and the widget window to 0.70 (the first input wakes them in 0.3 s; Reduce Motion snaps); and the Desk ink, the message and now playing never draw pure white (capped to #e6e6e6, hue kept). The notch island and the lock screen line do not drift. Off, none of it exists: no timer, no subscription, no offset. `IdleClock` is the one shared reader of seconds since any input (`CGEventSource`, no permission); it polls only while someone subscribes. `state.yaml` carries `oled_care: on|off` as a bool.

## Desk and the Dock

Desk's pieces stay clear of the Dock on the Desk's screen (item 56, `DockFollower`, the pure
pieces in `DockClearance.swift`). The Dock's own settings are read, never written: `com.apple.dock`
`orientation` (no key is bottom), `autohide`, `tilesize`, `autohide-delay`. A bottom Dock moves the
bottom places up (`bl`, `bc`, `br`); a side Dock moves its whole column in (`tl`, `ml` and `bl` on
the left, `tr`, `mr` and `br` on the right). The Dock's reach is added to the margins (`left`,
`right`, `bottom`) every place sits inside, so the usual margin is kept from the Dock's edge instead
of the screen's.

- **Always shown.** The reach is the screen's `visibleFrame` against its `frame` on the Dock's side
  (the menu bar never counts), read whenever the screen parameters change (the Dock moving,
  resizing, starting or stopping to hide, a screen coming or going) and when the Dock's settings
  change (`com.apple.dock.prefchanged` where macOS posts it, plus every app switch and Space change).
  On two screens only the Desk's screen counts: a Dock on the other one moves nothing.
- **Auto-hiding.** Items rest at the edge. When the Dock comes up they slide clear of it in
  0.25 s (ease in and out, about as long as the Dock's own slide) and settle back when it hides;
  with Reduce Motion they jump. Whether the Dock shows comes from `CGWindowListCopyWindowInfo`:
  the on-screen windows owned by the Dock process (`com.apple.dock`) at the Dock's window layer
  (`CGWindowLevelForKey(.dockWindow)`, 20) that cover the Desk's screen. Bounds and the on-screen
  flag only, so no Screen Recording permission. A window shaped like a strip gives the Dock's
  depth; on macOS 26 the Dock draws in one window as large as the screen, which only says that the
  Dock shows, and the depth is then the always-shown reach last seen at the same tile size, else an
  estimate from `tilesize` (tiles, shelf and gap, rounded up, so it errs clear of the Dock).
  The slide is `DockSlide`: hidden, showing, shown, hiding.
- **Cost.** Nothing polls while the pointer is away from the Dock. The window list is read only on
  the Desk's close pointer watch (the 50 ms timer that already runs near Desk blocks), which also
  runs while the pointer is in the Dock's trigger zone (its screen edge, 6 points deep) and while
  the Dock has not hidden again (`DockWatch`): every tick while the pointer moves in the zone or
  within the Dock's delay plus a second of resting there, every fourth tick once the pointer leaves
  a shown Dock, and not at all once the Dock is hidden and the pointer is away.
- **Missed on purpose.** A Dock that comes up without the pointer near it (Mission Control, App
  Exposé, a keyboard shortcut) is followed once the pointer comes near; one that comes and goes
  without the pointer near the edge is missed. Full-screen Spaces don't show the Desk, so nothing
  there is affected.
- **Click areas** move with the items: the frames are reported as the layout moves, so
  `DeskHitTest` and `desk_frames` follow and `desk_frames_ok` holds during and after the slide.
  `state.yaml` has `dock: {side, autohide, inset}`, `inset` the points applied now.

## Plan label

The widget footer shows the subscription plan as a small capsule at the right, before Use Sonnet: **Max ×20**, **Max**, **Team** or **Pro**. `PlanLabel` (Models/PlanLabel.swift) is a 1:1 port of the Windows `PlanLabel.cs`: the `rate_limit_tier` and `billing_type` of the `/api/organizations` answer the client already fetches (no new request), matched on the lowercased tier (`max_20x`, then `max`, `team`, `pro`) and only for a subscription (`billing_type` of `stripe_subscription`, or a `claude_max`, `claude_pro` or `claude_team` capability; with neither signal it is lenient). An unrecognized tier, an API org or a prepaid one shows no capsule.

The Max plans carry riffs for the capsule's tooltip: Max ×20 has "Plaid Max", "Maximum Overdrive", "Ridiculous Speed" and "Galaxy Brain Max"; Max has "Maximum Effort", "Max Headroom" and "Big Max". They rotate every 4 seconds (`PlanRiffs.interval`); Reduce Motion pins the first. Team and Pro show the plain name. VoiceOver reads "Plan: <name>", never a riff. The capsule is hidden signed out, without numbers on the widget, and before the first fetch.

Settings, Accounts shows each account's plan beside its name. `AccountPlans` keeps the display name per account in the app's defaults under `accountPlans` (`{label: name}`; never the tier, billing type or riffs), set from the active client's fetch and from Following's check of an inactive account, moved on rename, and cleared by Sign Out and Remove Account (Reset Sanduhr removes the whole domain).

`snapshot.json` carries the active account's name as `plan` (null when unknown or signed out), and each `snapshot.<account_ref>.json` carries that seat's. The MCP's `get_usage` returns it as `account.plan`; the statusline and the meters mod don't show it yet. Demo mode shows invented plans and reads no real one (`DemoMode.plan(for:)`: Work is Max ×20, Personal is Pro). `smoke/smoke state` shows `plan` (the name or null) in `state.yaml`, nothing else about the tier.

## Lock screen line

Settings, Lock Screen (`lockScreen`, Desktop group after Notch; #137) keeps one line ready for the
lock screen: `prefix · Claude 29% · resets 6:10 PM · 1 waiting for you`, composed by `LockLine`
(sanitized, 80 characters at most). Desk defaults keys: `lockLine` (off), `lockLinePrefix`,
`lockLineUsage`, `lockLineReset`, `lockLineWaiting` (each on). While the switch is on and demo mode
is off, `LockLineController` composes from the view model and the watchers waiting on you and
`LockLineWriter` writes `~/Library/Application Support/Sanduhr/lock-line.txt` atomically, only when
the text changed. The usage slot is the highest-utilization limit with its own reset time, and reads
"Claude usage unavailable" when the last fetch is older than 20 minutes or the status is not normal.
The line is recomposed every 5 minutes while the session is active, when a setting changes, and as
the session resigns or the screens sleep; nothing runs while the session is away. Turning the switch
off writes an empty file once; demo mode writes nothing; Reset Sanduhr… removes the file with the
rest of the folder. The switch also registers the root helper (`LockLineDaemon`, `SMAppService.daemon`,
one admin prompt): launchd runs `Contents/MacOS/SanduhrLockLineHelper` once a minute, which reads that
file with the checks in `LockLineHelperRules` and sets `LoginwindowText`, keeping and restoring a
message it did not write. Turning the switch off waits for the line to be gone before it unregisters
the helper; a launch sweep finishes an interrupted turn-off. See `docs/lock-screen-line-spec.md`.


**Dev builds and the helper.** The job's label follows the signature: a Developer ID build
registers `com.626labs.sanduhr.lockscreen`, an ad-hoc build `com.626labs.sanduhr.lockscreen.dev`
(build.sh writes the plist; `LockLineDaemon.label` registers whichever the bundle carries). macOS
keeps a helper's background-item record, with the signer that first registered it, across
unregistering and re-approving in Login Items (`sudo sfltool dumpbtm` shows it with no Team
Identifier). In 2.33.0 both kinds of build shared `com.626labs.sanduhr.lockline`, and on a Mac
where a dev build registered first, the signed release was refused at spawn (`launchctl print`:
`spawn failed`, `OS_REASON_CODESIGNING`, `needs LWCR update`); the only reset is `sfltool
resetbtm`, which wipes every app's records. 2.33.1 split the labels; the bundle still carries
2.33.0's plist so the app can unregister it, and a 2.33.0 helper still registered reads as On
until the switch is turned off and on. An ad-hoc dev build's constraint pins the exact binary,
so after a rebuild turn the switch off and on to register the new build.

**After an update (2.39.2).** A signed release's registration can stop spawning after Sparkle
replaces the app, too: on the owner's Mac a helper registered by build 45 failed every run after
the next update (`spawn failed`, exit 78, `needs LWCR update`) while `SMAppService` still said
`.enabled`, so Settings read On and the lock screen kept the last line it set for days. The helper
now rewrites an empty, world-readable heartbeat, `/Library/Application Support/Sanduhr/lockline-alive`,
on every run. `LockLineDaemon.state` reads `.stalled` when the switch's helper is enabled and the
heartbeat is missing or over 5 minutes old, judged only after the app has watched for 3 minutes
since launch, a wake or a registration. `state.yaml` `lock_line.helper` is `off`, `on`, `stalled`,
`needs_approval` or `missing`.

**Only the user can restart it (2.39.3).** 2.39.2 then registered a stalled helper again on its own
(unregister, register). On the owner's Mac the unregister worked and the register was refused,
"Operation not permitted" with no prompt, from the app and from the switch alike, until Sanduhr was
switched off and on under Login Items, Allow in the Background (three administrator password
prompts); then the switch registered it with no password. So Sanduhr no longer re-registers on its
own. A stalled helper reads **Stopped** in Settings, Lock Screen with the steps
(`LockLineDaemon.restartSteps`: switch off, Login Items off and on, switch on) and **Open Login
Items…**. Turning a stalled helper off unregisters it at once instead of waiting on a helper that
will never clear the line, and says the old line stays until a running helper clears it
(`stalledOff`). A refused registration (`EPERM`) gets the same Login Items steps instead of
macOS's sentence.

**On but not registered (2.47.1, #356).** On the owner's Mac the helper stopped on 2026-11-03 and
nobody knew for 19 days: after a Login Items toggle macOS reported `.notRegistered` while the switch
stayed on, and the caption read Off. `LockLineDaemon.state(enabled:status:legacy:)` now takes the
switch: on and not registered (with no 2.33.0 helper enabled) is `.unregistered`, off and not
registered stays `.off`, and needs approval wins whatever the switch or the legacy helper say. The
caption says the helper isn't registered and the lock screen keeps an old line, with **Turn it on
again**, which runs the switch's own install path and shows `installProblem` when macOS refuses.
`LockLineController.checkWarning` posts "The lock screen line stopped updating." (identifier
`lockline-stopped`, a click opens Settings, Lock Screen) when `LockLineDaemon.shouldWarn` says so:
the switch on, the state `.stalled` or `.unregistered`, the 3-minute judge window past since launch,
a wake or a registration, demo mode off, outside Alerts' quiet hours, and none in the last 24 hours
(`lockLineWarnedAt` in the Desk defaults, a date). It is checked at launch, on wake and on the
5-minute recompose; quiet hours record nothing, so the first check after them fires. It never
registers on its own: a register Sanduhr starts may bring an unexpected password prompt, and
2.39.3 saw macOS refuse one without the user's OK. `state.yaml` `lock_line.helper` reads
`unregistered`.
## Now playing

Now playing (items 53, 53b) shows what plays on the Mac, in any app that publishes now playing
(Music, Spotify, Pandora, browser players such as YouTube Music): "▶ Title · Artist" wherever it is
placed, like the rest of Desk: a notch wing or the strip under the camera (pick Now playing in
Settings, Notch) and the `nowPlaying` element in Settings, Desk (a line with a position bar,
in a corner like the other elements; off by default). There is no switch: it runs while it is placed
somewhere and Desk is on (`NowPlayingPlacement`). Click it to play or pause; two-finger click for
Previous, Play/Pause, Next and Now Playing Settings…. It hides when nothing plays, optionally while
paused, and for apps switched off on the Now Playing page (which also has the source, the AppleScript
switch and "Notch Settings…" / "Layout Settings…").

- **When nothing is playing.** A notch wing or the strip on Now playing doesn't go blank when there
  is no line (nothing plays, paused for 15 seconds with Hide while paused on, the app switched off, now playing
  unavailable): it shows the Now Playing page's "When nothing is playing" choice instead, by default
  what that spot shows when Now playing isn't picked (left wing: next meeting or the time; right
  wing: the Claude meters; strip: next meeting or the meters), or any other notch content, or Nothing
  (plain black, as before). The stand-in behaves fully like that content: its text, its wing width
  (no Next room), the island's click (Settings) and no now playing click areas. One pure rule,
  `NotchContent.effective`, decides it for the wings, the strip, `desk_frames` and the glow's
  outline. The saved choice still places now playing, so it keeps running and the next track takes
  the spot back. The Desk line has no stand-in; it simply hides. Settings, Notch says what a place on
  Now playing shows meanwhile ("When nothing plays: Claude meters (its default).").
  `state.yaml` has `now_playing_idle` and `notch_shows: {left, right, strip}` (each place's
  effective content, never its text).

- **Style what's playing (item 65c).** A switch on the Now Playing page, off by default. On, each
  song draws in its own gradient and letter style on the notch wings, the strip and the Desk line
  (its position bar too). A song without a saved look wears one seeded from a hash of its app,
  title and artist (FNV-1a, so the same song looks the same on every launch): one of the eight
  named palettes (`MessagePalette`: synthwave, sunset, ocean, aurora, ember, bubblegum, toxic,
  gold) and small caps, italic, bold or bold italic (`NowPlayingLooks.seedStyles`, the styles the
  hand font draws itself). Resolved looks are cached per song in memory only
  (`NowPlayingLookStore`, keyed by app, title and artist, at most 200, never on disk). The play
  glyph stays plain; a styled title is measured as drawn (`MessageTypography.width`), so a wing
  grows and scrolls for it as for a plain one.
  Looks come from Claude: `propose_now_playing_looks {looks: [{artist, title, colors, font?,
  mood?}]}`, 1 to 50 looks, artist up to 100 and title up to 200 characters on one line, 2 to 4
  hex colors each 3:1 or better on black (the notch), a `{font:…}` style name, a mood of at most 3
  words and 40 characters. The server checks them (`rejected` with reasons, writing nothing),
  writes `now-playing-looks-request.json` (atomic, 0600) and waits up to 10 seconds for
  `now-playing-looks-result.json` (`{status: pending_approval | applied | rejected, reasons?,
  looks_saved?, style_on}`; no answer is `queued`). The app checks again with the same rules and
  wording (`NowPlayingLookProposal`; a test on each side pins them) and either saves at once ("Let
  Claude style songs directly", off by default) or shows "Claude suggested looks for N songs" at
  the top of the page's Looks section, each song drawn in its look with its mood, with Save and
  Dismiss (a newer suggestion replaces a waiting one, which is answered `rejected`). Saved looks
  go to `now-playing-looks.json` (owner-only, `{schema_version: 1, looks: [...]}`, at most 500,
  the oldest dropped) and match by artist and title, ignoring case and extra spaces, in any app.
  This file is the only place a song name is kept: the user's own approved data. **Clear Looks…**
  deletes it. The server never reads what is playing. Desk preferences: `nowPlayingStyle`,
  `nowPlayingLooksClaudeDirect`.

- **Long titles.** A title that doesn't fit its wing (or the strip) scrolls through once when a new
  track starts or the place first shows it: 1.2 s at the beginning, 30 pt/s with ease in and out
  until its end clears the 12 pt fade, 1.0 s at the end, 0.6 s back, then it rests at the beginning.
  It never loops, and never moves with Reduce Motion (`NowPlayingScroll`).
- **While paused** a wing shows a Next button at its outer edge (away from the camera) and the strip
  at its end; the title keeps its beginning visible. The title plays, the button skips
  (`NowPlayingWingLayout`; the strip's button is the `now_playing_next` Desk element).
- **Upgrading from item 53's switch.** Once at launch, a saved `nowPlaying` on with `nowPlayingDesk`
  on (its default) and no now playing in the layout puts `nowPlaying` right after the meters' word in
  the layout (the Claude line's when the meters are off the desktop), where the line used to sit.
  The old keys are ignored after that (`nowPlayingPlacementUpgraded` marks it done).

- **Source.** macOS 15.4 and later answer the MediaRemote "now playing" calls only for Apple-signed
  processes, so Sanduhr bundles [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)
  (BSD-3, vendored unchanged in `Vendor/mediaremote-adapter/`, built by
  `scripts/build-mediaremote-adapter.sh`) and runs its script with `/usr/bin/perl`: `test` once at
  start and five seconds after a wake, then `stream --no-artwork --micros` as a child process, restarted with a
  growing wait if it exits and given up after four quick exits in a row. The findings behind this are
  in `docs/mac-now-playing-spike.md`.
- **Fallback.** When `test` fails (or the stream keeps dying), Music's and Spotify's distributed
  notifications (`com.apple.Music.playerInfo`, `com.spotify.client.PlaybackStateChanged`): no prompt,
  but only those two apps and only from their next change. "Ask Music and Spotify directly" adds
  AppleScript to the running ones when the fallback starts (the Automation prompt, once per app; the
  app's `com.apple.security.automation.apple-events` entitlement and `NSAppleEventsUsageDescription`
  exist for this). While on the fallback, `test` runs again after a minute and then every five
  (`NowPlayingRetry`), keeping the fallback's track on screen; a pass goes back to the stream (2.39.1:
  one failed test after a wake used to leave the fallback in place until a relaunch). The page's
  Source line says Adapter working, Fallback (Music and Spotify only) with the reason (the test
  failed, the stream kept stopping, or the adapter is missing), or Off; `state.yaml` carries the
  reason as `fallback_reason`. Force the fallback with
  `open -n --env SANDUHR_NOWPLAYING_TEST=fail mac/Sanduhr.app`, or `=fail-once` to fail only the
  first test and watch the retry take it back.
- **Controls** go from Sanduhr's own process through `MRMediaRemoteSendCommand` (not gated).
- **In the bundle:** `Contents/Frameworks/MediaRemoteAdapter.framework`,
  `Contents/Helpers/MediaRemoteAdapterTestClient`, `Contents/Resources/NowPlaying/mediaremote-adapter.pl`,
  all universal. Release builds sign the helper, then the framework, then the app (Developer ID,
  hardened runtime, timestamp); CI checks their architectures and the release workflow their
  signatures.
- **Privacy.** Titles and artists stay in memory: never on disk, in a log or in `state.yaml`
  (`now_playing: {enabled, placed, source, state}` only). No network.

### Live audio bars (opt-in)

Spec 14. Settings, Desk, Now Playing, **Live audio bars** (`nowPlaying.barsLevel`, off by default; a
**Gradient bars** switch, `nowPlaying.barsGradient`, shows under it while it is on). With it off
nothing here exists: no tap, no timer, no Core Audio call, and the Desk line looks as it always did.
Turning it on is the only moment macOS can show the System Audio Recording prompt (text from
`NSAudioCaptureUsageDescription` in `Info.plist`), and the prompt comes at the first tap, so when a
track first plays with the Desk showing.

- **The tap** (`Services/CoreAudioProcessTap.swift`, the only file that touches Core Audio, public API
  only): the playing app's pid (`NowPlayingInfo.pid`) and its helpers (`AudioPlayerProcesses`: its
  descendants and the processes whose bundle id sits under its own, since Chrome plays through an audio
  helper) are matched against Core Audio's process list, a
  `CATapDescription(stereoMixdownOfProcesses:)` for those (unmuted, private) becomes a tap, a
  private aggregate device holds it, and an IOProc keeps one peak (the largest absolute sample) under a
  lock. Nothing is kept, written or sent. macOS 14.2+ (the app targets 14.0, so the tap is behind
  `#available`; before 14.2 the switch is disabled). `AudioLevelTap` is the protocol the tests fake.
- **When it runs** (`AudioTapInputs`, `AudioLevelController`): switch on, Desk showing (`DeskController`'s
  motion check), the Now playing line placed on the Desk, a track playing, a pid. It is torn down (IOProc
  stopped and destroyed, aggregate destroyed, tap destroyed) on pause, on switch off, while the Desk is
  hidden and on a pid change, when it taps the new pid. A tap that fails for a pid is not retried until
  the target changes.
- **The bars** (`AudioBarsDriver`): one timer at `AudioBars.frameInterval` (0.2 s with Reduce Motion), only
  while a tap runs. Each tick reads the peak, steps `AudioBars` and `AudioBarMotion`, and hands the
  heights to `AudioBarsLayerView`: a `CAReplicatorLayer` repeats the resting dot, and 16 bar layers
  plus caps are set directly (a replicator copies one layer, so it cannot give each copy a height).
  After 5 seconds under 0.004 the timer stops and the layers settle at rest; the tap's next real peak
  wakes it (`armWake`). Gradient bars blend the Desk ink's stops across the bars.
- **Denied** (`AudioDeniedInference`): macOS gives no error for a denied tap, only zeros. The state
  shows when the player is producing output (`kAudioProcessPropertyIsRunningOutput`) and every peak has
  been exactly zero for 3 seconds. The Desk line then shows the position bar and "Allow in System Settings
  (two-finger click)" (the Desk takes clicks itself, so the action is in the two-finger menu); Settings
  has a button. Both open Privacy & Security, Screen & System Audio Recording
  (`x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture`). No private TCC calls,
  no second prompt. The grant shows in that pane's **System Audio Recording Only** list. A player whose
  sound comes from a process that is neither its child nor under its bundle id (Safari's WebKit GPU
  process may be one) still leaves the bars still.
- **Tests:** `AudioLevelTapTests.swift` (fake tap and ticker; a boundary suite pins that the real tap is
  built in one file and that no private permission call exists). Nothing in the suite creates a tap.

## Fonts

The Desk draws in **EsteFont Pro** (Regular and Bold, version 3.000), the author's handwriting,
which ships inside the app beside its predecessor **EsteFont 26** (Regular and Bold), kept as the
heritage choice: `mac/Resources/Fonts/EsteFontPro-Regular.ttf`, `EsteFontPro-Bold.ttf`,
`EsteFont26-Regular.ttf` and `EsteFont26-Bold.ttf`, copied by `build.sh` to
`Sanduhr.app/Contents/Resources/Fonts/` and sealed by the signature (the build fails if any is
missing or unsealed). At launch Sanduhr registers all four for its own process only
(`CTFontManagerRegisterFontsForURL`, `.process` scope), so nothing is installed on the Mac and other
apps never see them; a copy already installed in Font Book simply draws instead. `BundledFonts`
lists both families; each maps the design's heavier weights (semibold, bold, heavy, black) to its
Bold face (`BundledFonts.face`, `FontSettings.wantsBold`).

- **The Desk** (desk preference `font`): a new install draws in EsteFont Pro. An upgrade keeps the
  font that was on screen, once each (`DeskFont.keepExistingDefault`): a Desk an earlier version
  than 2.6.0 ran with no font picked keeps the system font (`""`; `fontDefaultSettled` marks it
  done), and a Desk 2.6.0 to 2.8.0 ran with no font picked keeps EsteFont 26, the default then
  (`"EsteFont 26"`; `fontProDefaultSettled` marks it done). A picked font stays picked, EsteFont 26
  and EsteFont 2.1 included; one that is no longer installed (the standalone apps' EsteFont 2.1 on a
  Mac without it, say) draws in EsteFont Pro instead (`DeskFont.resolve`). The clock's time uses
  the Bold face of either bundled family.
- **The widget** (`UserDefaults` `fontFamily`) keeps its theme fonts (the system font) unless you pick
  one; with EsteFont Pro or EsteFont 26 picked, its semibold and bold text draws in that family's Bold
  face. Match Desk draws in the Desk's font, either bundled family included.
- Both font pickers (Settings, Desk Look and Settings, Widget) list EsteFont Pro first and
  EsteFont 26 right after it, after System.

EsteFont Pro and EsteFont 26 are © 2009-2026 Estevan Hernandez / 626Labs LLC and licensed only for
use by 626Labs LLC and Estevan Hernandez: they are not covered by the MIT license. Their license is
in `THIRD-PARTY-NOTICES.txt`; Settings, About credits both.

## What's New

After Sanduhr updates, a What's New window shows once, a moment after the widget and Desk are up:
one header for the releases it covers ("New in 2.4.0 – 2.6.0"), then a card for each big feature
since the version you last saw (newest first, at most 8), each with a symbol or a small live
preview and a Show me button that opens the right page of Settings. A
fresh install never shows it (onboarding covers that), and while onboarding is up it waits for a
later launch. Tick **Don't show after updates** in the window to stop the automatic showing;
Settings, About has **What's New…** any time, as do the menu bar, widget and Desk clock menus.
On the version a fresh install started with, it shows that version's cards as **Highlights in
<version>** (`whatsNewInstalledVersion`); after any update, every card.
The cards live in `Sources/Sanduhr/Models/WhatsNewCards.swift`, one array per release: a release
adds its own array and nothing else changes. Related features share a card, which sits with the
newest release it covers and lists every release it spans; it shows when any of them is new. The last version seen is the `whatsNewLastSeen`
default (`defaults write com.626labs.sanduhr whatsNewLastSeen 2.3.4` fakes an update).

## Set up Sanduhr

One window of free choices (2.41.0, `docs/mac-drawers-setup-spec.md` sections 10 to 12, Windows 4.5.0's screen) replaces the welcome
sheet's choosing. **A nicer desktop** (`SetupSettings.desktop`) turns the Desk's pieces on or off, **Tidy my files** is the Drawers
switch, and **Track my AI usage** (Claude) turns usage tracking on or off. **Continue** applies them; **Not now** (a first run) and
**Cancel** save nothing, as does the close button. With nothing ticked Continue is off and says "Pick at least one, or Sanduhr has
nothing to show." Unticking something says what it will do first (under **What changes**): the desktop's clock, message and weather
hide with the layout kept; N drawer files go back to the Desktop; "Your account stays saved. Remove it in Settings, Accounts."; and that
the Claude Code add-ons stay installed.

- **Where it opens.** On a new install (a Mac with no stored setup, half a second after launch, so closing it with Not now asks again
  at the next launch), from the menu bar item's **Set up Sanduhr…**, from Settings, General (**Set up Sanduhr…**, found by Settings
  search), from the What's New card **Choose what Sanduhr shows**, from the sign-in sheet's **Set up Sanduhr…** button, from the last
  Desk-only tour card, and from a menu bar click while no setup exists and no account is signed in
  (`SetupLaunch.menuBarClickOpensSetup`). The window is `Views/SetupWindow.swift`; its model, copy and service are
  `Models/SetupViewModel.swift`, `SetupCopy.swift` and `SetupService.swift`, with `SetupHost` as the test seam.
- **Stored.** `setup` in standard defaults as `{desktop, usage: {claude}}` (Windows' shape, so another usage source can join), and
  `setupMigrated` once the first-launch migration has looked at the install. Drawers keep their own `drawers.*` keys, plus
  `drawers.everSorted`, set when a rules review is applied (a rules run in the journal counts too).
- **Migration** (`SetupMigration`, once). A Mac with an account gets desktop on and usage on, and the Desk's own switch is left as it
  was. A Mac that chose Just the Desk (`justTheDesk`, read only here) gets desktop on, the Desk on and usage off, and the sign-in
  reminder comes back where Just the Desk had silenced it. A Mac with neither stores nothing and opens the window. A stored setup is
  never overwritten, and an upgrade never comes out with usage off for someone signed in. The welcome sheet's Just the Desk button is
  gone: the window's "desktop on, usage off" is the same state.
- **Order of Continue.** Drawers off first (it can be refused by a no to the put-back question, which leaves drawers on while the rest
  still applies), then one save of the setup and the Desk switch, then usage, drawers on, one Desk reload, and last the first drawers
  review (only for drawers just turned on and only while no rules review was ever applied).
- **Usage off** (`Services/UsageSwitch.swift`, the guards in `UsageViewModel`). Stops every Claude usage fetch (the refresh, the
  timers, Follow the account I'm using and the per-seat meters), drops the numbers, sets the status line to "Usage tracking is off. Turn
  it on in Set up Sanduhr." on the Usage, Alerts and Claude Code pages, and deletes `snapshot.json` (at the switch and at each launch
  while off), and from 2.42.4 every per-seat `snapshot.<ref>.json` and `seats.json` with it (`SeatMeters.usageOff`: no sync,
  seed, write or round while off; on again, the cached sync state is dropped so the next sync rewrites them). The account, its Keychain item, history and settings stay: nothing signs out. Sign-out, an account switch and Refresh
  keep it off and write no snapshot. A sign-in, an added account or a saved session key turns it on and fetches; a Save that only changes cf_clearance or clears the key does not. Nothing reaches claude.ai with usage off except a sign-in you start (`suggestedFolder`'s organization request is guarded on usage on). An absent setup, or one with
  no Claude entry, reads as on. The widget starts hidden with usage off and the Desk running (the menu bar item is the way back), and
  the welcome tour takes its Desk-only steps plus a last card, "Usage when you want it", that opens Set up Sanduhr.
- **Desktop off** (`Models/SetupDesk.swift`). Every Desk piece is a layout piece on the Mac, so off hides all of them at draw time and
  in the hit-test layout and the saved layout is never rewritten. The drawer panels are their own windows and keep showing; the notch
  is not a layout piece. Desk Layout's **Arrange the Desk** refuses with "Turn on A nicer desktop in Set up Sanduhr to arrange the
  Desk.", and a Desk design review says Apply saves it for when desktop is on. The Desk reloads on `.sanduhrSetupDidChange`. The weather service and the system sampler decide from the filtered layout (`DeskModel.syncLayout`), so with desktop off the weather piece makes no request and neither polls; they resume when desktop is on.
- **Design it with an AI chat** (`Views/ChatDesignWindow.swift`, `Models/ChatDesignViewModel.swift`, `PastedSetup.swift`,
  `SetupPrompt.swift`). A button on the window and on Settings, Drawers. **Copy prompt** puts the prompt on the pasteboard
  (`SetupPrompt.build`, built only from constants and the Desk's vocabulary: no file name, path or usage number, no product named). The
  answer goes in the paste box; `PastedSetup.read` takes the first balanced JSON block holding `desk` or `drawers` (Windows' shape, so
  one answer reads on either platform; `shortcuts` is the Mac's `links` rule), refuses a paste over 200,000 characters, and one bad
  field rejects the whole paste and is named in the list under "What to fix in the paste". **Preview on my Desk** holds the `desk` half
  as a Desk review (`DeskDesignProposalHandoff.proposePasted`, `propose_desk`'s own validator, heading "An AI chat suggests a Desk
  design") and shows Settings, Desk: held in memory, no result file, no notification, never shown to the MCP. **Use these drawer rules**
  replaces the drawer rules, turns drawers on and opens a rules review (nothing moves before Apply). **Use these drawer settings** saves
  the look, opacity and Tidy corner and flow the paste named, with an **Undo** in the window that restores them and every place. The
  window and its paste clear on close.
- **Smoke.** `smoke/smoke do setup desktop=on|off usage=on|off`, `just-the-desk on|off` (now Set up with usage off or on), state.yaml's
  `setup:` block (`desktop`, `drawers`, `usage`, `migrated`, `pending`: booleans only) and `smoke/scenarios/setup.yaml`. The hook never
  touches drawers.

## Signed out and demo mode

Settings v2, slice 4 (item 72; `Models/SignedOut.swift`, `Models/DemoMode.swift`):

- **Accounts before the first account.** A **Label** (Personal until changed) so the first account
  can be named Work; **Paste a Key Instead** and **Sign In to Claude…** as on the welcome sheet; the
  key field with **How do I find this?** (the guide's Chrome and Safari steps) and cf_clearance
  folded under **Seeing a Cloudflare error?**; then **Data**, read-only: Meter history 30 days,
  Claude Code activity Not tracked, Share with your agents Off, read from the defaults under the
  label being typed (`SignedOut.dataPreview`). Saving adds the account under that label
  (`addAccount`), and an upgrade's `history.json` follows it (`adoptLegacyHistory(into:)`).
- **Dev builds** say so under every key field: "Dev build: the key is kept in a file, not the
  Keychain." (`SignedOut.storeCaption`, when `KeychainStore.kind` is the file store); the welcome
  sheet says the key is kept in a file. Release builds say nothing new.
- **Usage signed out**: with no account, a line saying what will show and **Accounts Settings…**,
  never empty charts (`SignedOut.usageState`).
- **The welcome sheet** is 340 pt wide, the widget's narrowest, and has **Not Now** (Escape): the
  sheet goes for this launch (`WelcomeNotNow`, in memory) and the widget's "Not signed in — sign in"
  line stays the way in. Set up Sanduhr's Track my AI usage off is the lasting choice.
- **Empty notch wings collapse** (`NotchWingsView.collapses`): with Text beside the camera on, a
  wing whose content has nothing to show is 0 wide, so no black slab and the island shrinks to the
  camera on that side; Extra width each side comes back with the content. Nothing (a black wing
  chosen on purpose) and Text beside the camera off keep their width, and a wing on the Claude
  meters holds its width while they are empty only for a moment: an account switch's fade, or a
  key's first fetch still out (`DeskModel.metersPending`). That wait needs a key a client fetches
  with (`DeskUsage.keyPresent`, from `UsageViewModel.canFetch`, the credential store's answer, not
  the account list) and ends after `DeskUsage.firstFetchWait` (90 s); with no key and no numbers
  the meters read as signed out (`DeskUsage.settled`): the sign-in line, or folded with Sign-in
  reminders off. A launch without a key tells the Desk at once (`bootstrap` calls
  `onUsageUpdate`). Usage notes "Signed out on this Mac — showing saved history." for an account
  without a usable key (`UsageViewModel.hasUsableKey`).
- **Demo mode** (`sanduhr://debug/action?name=demo&arg=on`, debug hooks on) now fills every
  surface: `UsageViewModel.setDemo` puts two sample accounts, Work (active) and Personal, with
  made-up numbers and history on the widget, its chip and the menu bar, and through
  `DeskModel.update` on both Claude meters pieces and the notch; Settings, Usage draws the samples'
  meter history and Settings, Accounts draws its real layout over the sample accounts (list, detail pane and the Follow switch) with every account action inert. The real numbers,
  accounts and history wait in memory (`DemoSession`), and every fetch pauses: the active account's
  (an answer already on its way is dropped), Follow the account I'm using (off while demo is on)
  and the per-seat rounds (`SeatMeters.paused`; seats.json and the seat files still follow the real
  accounts). Nothing reaches snapshot.json, a seat file, history, SignInGate or the tour, Hide this
  limit is off (the menus leave it out, Show this limit is disabled), and the Claude Code and Mods
  pages keep listing the real accounts (`realAccountLabels`). Off restores everything exactly and
  fetches. state.yaml: `demo` (`active`, `widget_tiers`, `desk_line`, `notch_meters`, `accounts`,
  and `usage_rows`, the Usage page's charts as drawn); scenario `demo-every-surface.yaml`.

## Welcome tour

A fresh install gets a short tour once, after its first sign-in, as soon as the first fetch
succeeds, so its first card shows your own meters. It uses the What's New window's look, one step
at a time ("Sanduhr Tour", "1 of 5"; taken before signing in, its first card says to sign in and its button opens Accounts): your limits and the pace tick, the Desk (with Show the
Desk and Match Desk switches), the menu bar (with what it shows) and, on a Mac with a notch, the
notch, more than one account, and Claude Code (the Usage page and Claude Code). Choices are
the real settings, written as you make them; Show me opens the widget or the right Settings page
and leaves the tour open. Next and Return move on, Back goes back, Skip the Tour (or Escape) closes
it with every setting as it is, and the last step's Finish ends it. It never installs anything.

Someone who turned Track my AI usage off in Set up Sanduhr gets a Desk-only variant (`WelcomeTour.deskOnly`): the Desk, the
menu bar and the notch (a Mac with one), then Usage when you want it, whose button opens Set up Sanduhr. It is
offered once, a second after Continue, while the tour is pending (`showsAfterSetup`), and
Take the Tour… shows it for as long as usage is off. Finishing or skipping records the same
state as the full tour.

It shows once: never after an update, never on a Mac that already had a key, accounts or a What's
New version when this build first ran, and What's New waits while it is pending. Finishing or
skipping records `welcomeTourState` (`finished` or `skipped`) and What's New's last-seen version,
so the next update shows only newer cards. Take the Tour… in Settings, About and the menus opens it
again any time with the current settings, recording nothing. The cards live in
`Sources/Sanduhr/Models/WelcomeTourSteps.swift`; a card that needs a feature this Mac lacks hides.

## Settings previews

Every Settings page that controls something visible opens with a preview card about 160 points
tall (Notch, Desk, Desk Look, Alerts, Message, Now Playing, Watchers, Widget, General, Claude Code;
Themes keeps its gallery; Mods & Config has a summary card of its counts). Each card is drawn by the surface's own views, never a
mock: NotchView, NotchWingsView, NotchGlowView and AVIndicatorBadge for the notch, DeskPiece (the
Desk's pieces, factored out of DeskView) for Desk Look, Meters, Message and Now Playing,
WidgetCardStack in WidgetGlass (factored out of RootView) for the widget, MenuBarText and
MenuBarItemLook (shared with the status item) for the menu bar, and TerminalPreviewFrame for
Sanduhr's statusline. The views read the same saved settings the page writes, so a change shows
within a frame; their data is a preview `DeskModel` filled from the live one by
`SurfacePreviewData.fill` (through `DeskModel.update`, so the rows come from the Desk's own
functions), with sample meters, demo mode's meetings, a sample track and a sample watcher where
there is no live data yet, named on a "Sample" label. Layout draws `DeskLayoutMap`, a screen-shaped
map with each piece at its place, in its order and at its size, the notch and the Dock on its edge. Previews run under
`isSurfacePreview`: they take no clicks, report no frames and register no click areas; content is
scaled to fit, never cropped; Reduce Motion stills them; each has a one-sentence VoiceOver label.
Nothing captures the screen. `TerminalPreviewFrame` (a dark terminal frame, monospaced, ANSI colors
by ANSIText, powerline glyphs by PowerlineGlyph, an optional animation clock) is shared for later
terminal previews. state.yaml's `settings_preview` names the card the open page shows.

## Settings names

Settings v2 (item 72, `docs/settings-v2-spec.md`) gives each control one name across Settings,
the menus, the tour, What's New and the setup guide. `Models/SettingsNames.swift` holds the names
(Menu Bar Shows, Meetings menu in the menu bar, Notch: the island around the camera, Notch glow,
Claude Code hook, Claude meters (line) and (bars), Check for Updates…, Save & Apply, List and
Text) and the retired ones each replaced. A button or menu item that opens Settings reads
`SettingsSection.linkTitle`, "<Page> Settings…" with the sidebar title exactly (Desk Settings…,
Alerts Settings…, Watchers Settings…, Claude Code Settings…, Accounts Settings…), through
`SettingsLinkButton` in SwiftUI. A click on the notch island opens Settings at Notch. Menu Bar Shows is a submenu of every
Sanduhr menu (`SanduhrMenu.submenus`), not only the menu bar item's. `SettingsNamesTests` checks
the tour, What's New, every menu and every string literal under `Sources/` against the retired
names, and that every "<Page> Settings…" names a real page. Smoke: `settings-link "<Page> Settings…"`,
state.yaml's `menu_submenus` and `scenarios/settings-names.yaml`.

## Settings pages

Settings v2, slice 2 (item 72): twenty-two pages in six groups, as Windows 5.0 groups them (Lock Screen joined Desktop for #137, Widgets after it for 2.35), each feature with one home and every
other mention a status line and a "<Page> Settings…" link.

| Group | Pages (raw value) |
| --- | --- |
| (none) | General (`general`), Privacy (`privacy`) |
| Agents | Accounts (`credentials`), Claude Code (`integrations`), Mods & Config (`mods`), Notifications (`notifications`) |
| Pacing & usage | Usage (`usage`), Alerts (`alerts`) |
| Desktop | Desk (`deskLayout`), Desk Look (`deskLook`), Message (`message`), Notch (`notch`), Lock Screen (`lockScreen`), Widgets (`widgets`), Now Playing (`nowPlaying`), Weather (`weather`), Watchers (`watchers`), Drawers (`drawers`) |
| Widget | Widget (`widgetLook`), Themes (`themes`) |
| Help | Updates (`updates`), About (`about`) |

What moved: General shows the surfaces as status lines (the Desk switch is on Desk, the notch
switch only on Notch, Show the widget and Show the widget now on Widget); Read today's meetings sits
under Desk's Meetings row; Clock and message take clicks moved from Desk Look to Desk, and Notch text
color from Desk Look to Notch; each limit's warning and Show this limit (was Desk, Meters) are
Alerts, Each limit; Pin the pacing calculators (was Pacing & Focus) is on Widget; Watchers is its own
page (was a section of Integrations); the meters mod's switch, Update and Remove are only on Mods &
Config, as Meters above the prompt at the top (slice 2 had them on Claude Code; each Claude Code
folder box now shows a status line with Mods & Config Settings…); each Claude
Code folder box starts with the account the folder follows; Add Folder… sits beside the Folders
heading; Camera and mic has one placement picker, Where they show. A page that needs the Desk says
"Needs the Desk." with Desk Settings… while it is off.

Raw values are a contract (`sanduhr://debug/action?name=settings&arg=<raw>`, the smoke scenarios,
state.yaml's `settings_section`, the tour's and What's New's Show me, the Desk menus), so every page
kept its raw value, and the two that merged parse as aliases (`SettingsSection.resolve`):
`deskMeters` opens Alerts at `each-limit` and `pacing` opens Widget at `pacing`; state.yaml then
reports `settings_section: alerts` (or `widgetLook`) and the new `settings_anchor`.

Launch migrations (`Models/SettingsMigrations.swift`, each idempotent, run after the now playing
upgrade): Show the Claude meters on the desktop (`showClaude`) is retired, and off it hides both
Claude meters pieces in `layout` before the key goes; the shortcuts switch (`hotKeys`) splits into
`hotKeyJoin` and `hotKeySettings`, each seeded from it (the old key stays), and both register
whenever Sanduhr runs, not only with the Desk (state.yaml `hot_keys`); Camera and mic's two controls
become `avPlace` (above). `SettingsHomesTests` covers the pages, the aliases and each migration,
including a 2.10 profile that reads the same after two runs.

## Settings reach

Settings v2, slice 3 (item 72): every section the guide names can be reached on a 628 pt window
without scrolling blind.

- **Anchors.** Every section of every page has a page-local anchor (`Models/SettingsIndex.swift`,
  `SettingsAnchor.all`: `glow` on Notch, `margins` on Desk, `above-prompt` on Watchers, `data` on
  Accounts…), marked in the views with `.settingsAnchor(_:)` (`Views/SettingsReach.swift`).
  `SettingsWindowController.show(_:anchor:)` opens a page scrolled to one: one `ScrollViewReader`
  around the page scrolls to it twice (just after the page appears and again 0.3 s later, for
  rows a lazy form hadn't built yet). In-page links pass one: Needs the Desk opens Desk at its
  switch, the Claude Code hook hints open Notch at Notch glow, the meters mod lines (Claude
  Code's folder boxes, Watchers) open Mods & Config at `meters`, Now Playing's links open Notch at Text and Desk at Where each piece sits.
- **Links.** `sanduhr://settings/<page>#<anchor>` (and `estedesk://`) open there, `<page>` a raw
  value or an alias; an anchor the page lacks is dropped, and the host alone still opens Settings
  where it was left (`SettingsLink.target`). The smoke hook's `settings` takes the same anchor:
  `settings notch glow` or `settings notch#glow` (an unknown anchor is an error naming the page's).
- **Search.** A field over the sidebar. The index (`SettingsSearch.index`) is every page, every
  anchor and every name in `SettingsNames.table`, each with a few synonyms ("percent" and
  "hourglass" for Menu Bar Shows, "corner" and "position" for Where each piece sits, "statusline"
  and "prompt" for Claude Code). Prefix and word match only: each typed word starts a word of the
  title or a synonym. Title matches rank before synonym matches, then sidebar order. Typing filters
  the sidebar to the matching pages with the matching sections under each; choosing one opens it
  scrolled to and lit for 1.5 s, Return opens the best match, Escape clears. Smoke:
  `settings-search <words>`.
- **Previews fold.** Below 600 pt of window height a page's preview is a 44 pt strip with its
  title ("Notch preview") and an arrow; opening it pushes the controls down and is remembered per
  page until the window closes; reopened, it starts folded again. The window opens 680 pt tall
  where the screen allows (was 600), so the default window and anything taller show full previews;
  a small screen squeezed under 600 pt folds them. Claude Code's strip says its card is sample input.
- **Advanced.** A collapsed **Advanced** section on Desk (Margins), Desk Look (the hex fields; the
  Colors section keeps the presets and a swatch) and Notch (Size and Notch text color). Search and
  an anchor link open it; closing the window collapses it again.
- **Message's bar.** Add Line, List | Text, Save and Revert sit above the list and never scroll
  away, with "Unsaved changes" (or today's lines) under them; Rotation (Change the line, Mix, On
  special days) folds to a summary line while all three are as shipped. Add Line puts the new line at
  the top of its day's lines (`MessageDocument.insertAtTopOfGroup`: before the first line with the
  same When, else before the first line, notes staying put), opens its editor and scrolls it into view.
- **Text under the camera** turns on at any height: at 0 it sets Extra height below to 18 pt
  (`NotchChin`), so the island changes at once, and a hint under it says where the height lives.

state.yaml: `settings_anchor_visible` (the anchor's top line is inside the page's scrolling area,
from frames the marked views report; null with no anchor) and `settings_preview_folded`.
`SettingsReachTests` covers the index (every names-table entry indexed at its anchor, the synonyms),
anchor and link parsing, Advanced, folding, Add Line's place and the chin height.

## Settings, Widgets

Settings, Widgets (`widgets`, Desktop group after Lock Screen; docs/mac-widgets-spec.md section 2 and 3)
lists the signed widget catalog with Install, Update or Installed, the installed packs (kind, version,
"from the catalog" or "made here") with Uninstall, and the Companion picker. Nothing polls:
`WidgetsModel.refreshCatalog` runs when the page appears and on Check the catalog again, and a failure is
one quiet line. Install is `WidgetCatalogClient.download` (rules 3 to 5), then `WidgetStore.install`
(rule 6): files go to `widgets/.staging/<id>-<token>/`, pixel sheets are rasterized to
`.raster/<sheet>.png`, and the folder is renamed into `widgets/<id>/` before the `widgets.json` row is
written; a failure at any step puts the old install back. `widgets.json` is Windows' shape
(`schema_version`, `catalog_generated_at`, `packs[{id, version, source, installed_at, enabled}]`), and
`catalog_generated_at` is the rollback marker (`WidgetStore` is the `WidgetCatalogMarker`). An id keeps
its source: a catalog pack never replaces a made-here one, nor the other way round. Every write honors
`ResetGate`.

The Companion is one installed sprite at a time (`CompanionSettings`): the Desk suite key
`deskCompanionPack` (absent: the first installed sprite by id). It always roams, unless Reduce Motion is on.
Installed theme packs join the Theme menu and the gallery as `<packId>:<stem>` (`PackThemes`, registered by
`UserThemes.load`), and palette packs join `MessagePalette.all` as `<palette> · <pack name>`
(`PackInkPresets`); seeded now-playing looks keep drawing from `MessagePalette.builtIn`, so a pack never
changes a song's look. Effects packs are listed as installed only: "Effects packs don't draw yet."

**The pack validator.** `PackValidator` (with `PackValidator+Kinds`, `PackThemes`, `PixelSheet`) is a Swift
port of the catalog's `validate.py`, run on every download and again on the installed folder, with the
shared fixture corpus in `Tests/SanduhrTests/Fixtures/widget-packs/` pinned to the Python messages. The PNG
data check uses `PackInflate`, a small zlib reader written for it, because the Compression framework
decodes a truncated stream to a different length than Python and gives no reason for a corrupt one; bad
streams are worded as stock zlib words them (the wording Python and the Windows app give), not as macOS's
libz does, so one message set serves every platform. `PackFormat.supported` (`3.8.0`) is the pack-format
level this app can install: a pack's `sanduhr_min` is compared with it, never with the app's own version,
because `sanduhr_min` is the shared level numbered by the Windows app's releases. It moves only when the Mac
gains a newer format's features, and a test pins it. The catalog client and the catalog's own checks
(`WidgetCatalog`, `WidgetCatalogClient`, `WidgetDownloader`) are described in docs/PRIVACY.md, On the Mac.

## Claude-made widgets and your own art

With the MCP server installed, Claude can make a sprite, a palette or effects presets for you
(`propose_widget`; a theme goes through `propose_theme`). It is data only: no PNG, no font, no code.
`build_widget` in `sanduhr_mcp.py` builds the pack from Claude's fields (`pack.json` generated, the id
namespaced `my-`, a LICENSE text, the kind's JSON files, pixel sheets as text) and checks it with the
catalog's `widgets/validate.py` (strict, plus the trademark rule) in a transient temp folder it removes
afterwards; `widgets/validate.py` ships beside the script (`build.sh`, `install.sh` and the stamped
`integrations/<stamp>/` folder). A refusal returns `rejected` with reasons and writes nothing. Otherwise it
writes `widget-request.json` (owner-only, atomic) and waits about ten seconds for `widget-result.json`;
no answer is `queued`, `widget_not_responding`, and the request stays for ten minutes.
`WidgetProposalHandoff` takes the request through `HandoffWatch`, re-checks it with `WidgetProposal.decode`
(the app never trusts the server; the Swift build and the Python build are held to the same fixtures in
`Tests/SanduhrTests/Fixtures/widget-proposals/`) and holds the pack in memory only. A newer request answers
the older `replaced`; `busy` means the Desk is being arranged; `not_ready` means no Desk is wired.

- **The banner.** Settings, Widgets shows **Review Claude's widget** only while a proposal waits (and the
  notification opens that page): the name, Claude's note, "What this widget is", the files and their
  license, and "Installs on Apply as a widget made here, on this Mac only." Buttons: **Preview on the
  Desk**, **Make it the companion** (sprites), **Apply**, **Dismiss**.
- **Preview on the Desk** starts only on that click. A sprite is shown as the companion; a palette's first gradient
  colors all the Desk's text (the Desk ink, the notch island and the message, over a line's own `{ink:}`),
  from memory: the saved companion, the three saved colors and the widgets folder are untouched. Dismiss,
  Apply and a newer request take it down. Effects packs have nothing to draw. The answer to Claude is
  `previewing` as soon as the proposal is held, before any click.
- **Apply** installs through `WidgetStore.install(source: .claude)` (a widget made here) and answers
  `applied`; a store failure answers `rejected`, `install_failed`. **Make it the companion** also saves
  `CompanionSettings.pack` and places the Companion piece. Dismiss answers `rejected`, `dismissed`.
- **No direct switch.** Unlike messages and themes, no setting lets Claude install a widget without Apply.
- **`state.yaml`** `pending_suggestions.widget` is a flag only: a proposal's id, kind and content stay out.

**Use my own art.** On an installed sprite made here (Claude's or a local one, never a catalog pack), the
row has **Use my own art…**: an open panel per stage, PNG only. `WidgetOwnArt.checkImage` words each failure
inline (not a PNG, over 2 MB or 4096 pixels, not a whole number of the stage's cells, too few cells for the
frames the animations use). `WidgetOwnArt.apply` copies each chosen image into the pack as
`art/<stage>.png` (`art/sprite.png` for a single-sheet sprite), drops the sheet it replaces, lists the new
files in `pack.json`, adds one to its patch version and validates the whole pack again; the model
(`WidgetsModel.useOwnArt`) reinstalls it as `.local` with `replaceMadeHere`. Nothing leaves the Mac. Only the
first eligible row carries the search anchor, and the banner has no search entry.

### A new sprite from an image (2.39.0)

Settings, Widgets, **New sprite from an image…** (`NewSpritePicker`, `NewSpriteSheet`) opens a file panel for one
PNG; `NewSpriteModel` holds the choices and `WidgetNewSprite` holds the rules, so the sheet is only a view. The
image meets the pack image rules (`WidgetOwnArt.imageSize`: a PNG, at most 2 MB and 4096 pixels). A cell is 8 to
64 pixels on each side and the sheet a whole number of them, numbered row-major. Cells are tagged to `walk`,
`sit`, `nap`, `cheer` and `worry`: `sit` needs one cell, `walk` two or more in the order clicked, and an
untagged `nap`, `cheer` or `worry` plays `sit`'s cells. The tags fill the nine animations the format requires
the way the hourglass does (`pop` and `celebrate` play `cheer`, `focus` plays `sit`, `sleep` plays `nap`), with
the hourglass's moods and triggers. The name becomes the id `my-<slug>` (`-2`, `-3` when taken), the scale is 1
to 4 (default 2), and `fps` is 8. `make` writes `pack.json` (version 1.0.0, CC0-1.0), `sprite.json`, a
`LICENSE` and `art/sprite.png`, validates the whole pack strict, and `WidgetsModel.installNewSprite` installs it
as `.local` with `replaceMadeHere`. One stage only. The image is never sent and Claude never supplies or sees it.

### Claude maps a sprite's motion (`propose_sprite_motion`, 2.39.0)

Claude never sees a sprite's art. `desk-state.json` (the file `get_desk` reads) carries a `sprites` list: for
each sprite made here, its `id`, `name`, `frame_w`, `frame_h` and `cells`, and nothing else. The app works the
cell count out from the sheet's pixel size and the frame size (`SpriteMotionState`; a PNG's header is all it
reads), so the MCP server never opens an image; the list follows installs and uninstalls through the same
`widgetPacksDidChange` the rest of that file does. `propose_sprite_motion` takes the sprite's id and
`sprite.json` fields only (`animations`, `moods` and `triggers` whole; `fps`, `scale`, `roam` optional).
Any other field is refused with a message, an id that is not listed (a catalog sprite) is refused, and the
fields run through the vendored validator's `check_sprite` plus the cell count, with no files read. A good one
becomes `sprite-motion-request.json` (owner-only, atomic; same statuses, ten-second wait and ten-minute window as
`propose_widget`, 256 KB cap) and the answer comes back in `sprite-motion-result.json`.
`SpriteMotionHandoff` and `SpriteMotionProposal.decode` are the app's file layer: the decoder re-checks the
fields, finds the installed made-here sprite and validates the pack with the new `sprite.json` (strict, every
index against the real sheet). Settings, Widgets shows the review banner (`SpriteMotionBanner`): the sprite, Claude's note and what changes
(fps, size, animation lengths), then **Preview on the Desk** (the sprite drawn with the proposed motion from
memory, nothing written), **Apply** and **Decline**. Apply re-reads the installed pack, merges the fields, bumps
the patch in `pack.json`, validates strict and reinstalls as the user's own (`.local`); the art files are the
installed bytes. Answers: `applied`; `rejected` with `dismissed` (Decline), `replaced` (a newer request),
`install_failed` (uninstalled meanwhile, or the pack no longer fits) or `not_ready`. A request past ten
minutes is dropped unanswered; there is no `expired` status. `SpriteMotionReview` holds the logic behind a
`SpriteMotionStoring` seam.

### Install widget from file (2.42.0)

Settings, Widgets, **Install widget from file…** (`WidgetFilePicker`, row in `WidgetsSettings.swift`) opens a file
panel for one `.zip`, read once and no further than a byte past the catalog's cap. `WidgetFileInstall` is the pure
core and runs the catalog's gates in its order: the byte cap, `WidgetZip.read` (paths, sizes, file count, no links),
the `sanduhr_min` floor, then `PackValidator` strict. A refusal installs nothing and its sentence (the first three
validator messages, then "and N more.") is the status under the button. A pack that passes goes through
`WidgetsModel.installFromFile` as the user's own (`.local` with `replaceMadeHere`, listed as made here), so the same
id again updates it and a catalog pack of that id is never replaced (the store refuses with its own sentence). A
pack with a `sprite.json` also becomes the companion: only the companion choice is written, never the Desk's
layout, and the status says where it went (Desk off, Companion hidden or on the Desk). The file is only read; the
zip is not kept and nothing is sent. Since 2.42.1 (#459, the Mac port of Windows #469) the file install reads
`WidgetZip.read(_, fromUser: true)`: deflated entries (inflated into a buffer one byte past the declared size, which
the 5 MB and 10 MB limits bound first, so nothing grows past it; then CRC-32), data descriptors, folder entries,
`__MACOSX/` and `.DS_Store` (skipped, and up to 4x the 67-entry cap of them), one shared top folder (dropped), and a
space in a raw name (the folder; every kept name still meets the validator's path rule). The catalog client keeps
FORMAT 7's stored-only path, and so does `validate.py --zip`. Smoke hooks: `widget-from-file` (`arg=<absolute path to a .zip>`) and
`widget-remove` (`arg=<pack id>`); the scenario is `smoke/scenarios/widget-from-file.yaml`.

### Sprites in and out (2.43.0)

Settings, Widgets. **Export…** (`WidgetExport`, `ExportPicker`) is on a row whose source is `local` only: it reads the
pack's files from `WidgetStore`, validates them strict, and writes `<id>-<version>.zip` through `WidgetZip.write` (stored
entries, CRC-32, sorted paths, a fixed DOS date, so the same pack is the same bytes) to the save panel's URL, atomically.
A failing pack says why with the first three validator sentences and writes nothing; the zip installs through Install
widget from file… as the same pack. **New sprite from an image…** also takes a GIF (`SpriteFrames`: `CGImageSource`
returns each frame composited, one cell per frame, 16 across; fps is the median frame delay in 1...24; at most 256
frames, a file read up to 32 MB) and an Aseprite sheet's JSON (`AsepriteSheet`, `AsepriteImport`: JSON at most 1 MB,
hash or array, the one PNG `meta.image` names beside it as a plain file name and a regular file, never a link; every frame
one cell of one grid, not rotated or trimmed; `frameTags` named after an action pre-fill its tag, fps from the median
`duration`). A native `.aseprite` file is not read. **Use my own art…** on a sprite with two or more stages opens
`OwnArtStagesSheet` (`OwnArtStagesModel`): a column per stage in growth order, one Apply, one `WidgetOwnArt.apply`, one
patch bump; unpicked stages keep their sheets. Nothing is sent and Claude never sees an image.

## The Desk for Claude

With the MCP server installed, Claude can read how your Desk is set up and suggest a whole look for it
(`get_desk`, `propose_desk`; the same names and schemas as Windows, so one prompt works on both). Neither needs a
switch: a design always waits for Apply.

**`get_desk`** answers from `desk-state.json` in `~/Library/Application Support/Sanduhr/`, not from the preferences
plist (reading it from Python races the preferences daemon and can be stale). `DeskStateExporter` writes it
(owner-only, atomic, through `HandoffFiles.writeOwnerOnly`) at launch and 0.5 seconds after a Desk setting, an installed
font, a font pack or the displays change, and only when the bytes differ from its last write, so nothing writes per frame
(`DeskStateExport.swift`). It holds the design (every piece's place, size, slant, style and display, `monitor`: `main`, `all` or a display id,
or hidden; the Desk font, ink, plate and shadow), the pieces and places the Desk knows, `monitors` (each connected
display with Windows' keys: `id`, `name`, `width` and `height` in points, `primary`, and `left`/`top` from the main
display's top-left corner; a one-display Mac lists one), the font names (the Desk's and the message's, the two
bundled families, and the installed families, capped at 2000), the pieces shown, the message and notch colours and the
limits a design must keep. It never holds usage, a message's text, a path or an account name. The server returns it
with `state_age_seconds` and `writer_version`; with no file it answers `no_data` and says to start Sanduhr.

**`propose_desk`** takes `{design, name?, note?}` where `design` has only the fields to change: `layout` (a piece to
`{anchor, size, hidden, monitor, tilt, style}`; `monitor` is `main`, `all` or an id from `monitors`, and an id that
is not connected is refused on `layout.<piece>.monitor`), `font` (a family, or `{family, link}`), `ink` (`#rrggbb`, or two to four for a
gradient), `plate`, `shadow` and `weather` (`{nickname}`: up to 24 characters, `""` goes back to the place's name; the
`telemetry` and `weather` pieces are ordinary layout pieces, `telemetry` takes a style). `design_validate` in `sanduhr_mcp.py` checks it with the app's rules; a refusal returns
`rejected` with reasons and writes nothing. Windows' rules govern the fields and the messages (the Windows C# is the
guide), the spec governs the Mac surfaces. The Mac refuses, with a reason and never silently: `messages`, `looks` and
`theme` (their own tools exist), Windows-only fields (the glow piece). `launcher` is a design field and the Launcher a layout piece: `{orientation, buttons}`, each button through the shared format (`LauncherFormat`, mirrored by `design_launcher` in the MCP), an image only a stored name `get_desk` returned, and the review lists an app button this Mac lacks as "Not installed on this Mac" (it draws dimmed, never refused). `ink` takes one of the words
`auto`, `light`, `dark` and `theme` (trimmed, any case, sent lowercase), one `#rrggbb`, or a gradient: the app resolves a
word to a hex once, when the design is previewed and again at Apply (`DeskInkWord`: light `ffffff`, dark `1b1f27`, theme the
widget theme's text color or light, auto dark when the wallpaper under the shown pieces is brighter than 0.55, else light),
so the saved ink is always hex; a dark ink makes the message color `1f4f86` instead of `9ad7ff`. A tilt that differs inside one
stack (an anchor on one display; a piece that names no monitor keeps its display) is refused, a style on a piece other than `claude`, `meters` and `telemetry` or an unknown word is refused, and Windows'
wallpaper contrast rule is skipped. A good design goes to `desk-request.json` (owner-only, atomic, at most 128 KB) and
the tool waits about ten seconds for `desk-result.json`; no answer is `queued`, `widget_not_responding`, and the request
stays for ten minutes.

`DeskDesignProposalHandoff` takes the request through `HandoffWatch`, deletes the file as it reads it, checks it again
with `DeskDesignHandoff.decode` (the app never trusts the server; the Swift and Python builds are held to the same
fixtures in `Tests/SanduhrTests/Fixtures/desk-designs/`) and holds the design in memory only. A newer request answers
the older `rejected`, `replaced`; `busy` means Arrange Desk is active; `not_ready` means no Desk is wired or Reset
Sanduhr… ran.

- **The review.** A banner, **Claude suggests a Desk design**, tops Settings, Desk only while a design waits (a
  notification, which follows Alerts, opens that page): the name, Claude's note, **What changed** (a plain line per
  difference, `DeskDesignApply.changes`) and **Fonts to install** for a family this Mac lacks, with Claude's link as
  text. Buttons: **Preview on the Desk**, **Apply**, **Dismiss**.
- **Preview on the Desk** starts only on that click. It draws the layout, font, plate, shadow and ink from memory
  (`DeskDesignPreview`, `DeskInkPreview`); no saved setting is written. A font this Mac lacks previews in the nearest
  look it has. Dismiss, Apply and a newer request take it down; with the Desk off the button says to turn it on.
- **Apply** writes only the settings the design changes (`layout`, `font`, `inkColor`, `plate`, `inkShadow` in the
  Desk preferences domain) through `DeskDesignApply.write`, the same `merged` look the preview drew, and answers
  `applied` with the change lines. It waits while a font the design names is missing. **Dismiss** answers `rejected`,
  `dismissed`. No setting lets Claude skip Apply for a design: the direct switches for messages and themes are not read.
- **Put my Desk back.** Apply first saves the stored values of the keys it is about to change as `deskDesignBefore`
  (`DeskDesignApply.recordBefore`; an absent key is recorded as absent). Settings, Desk shows one undo while it exists:
  **Put my Desk back** restores those values and clears the snapshot, **Keep it** only clears it. One snapshot is kept
  (the next applied design replaces it; a design that changes nothing leaves it).
- **Saved designs.** Beside that snapshot, `SavedDesigns.swift` keeps up to ten designs as JSON in
  `Application Support/Sanduhr/designs/`, and Settings, Desk, Designs (`DeskDesignsSection`, `DeskDesignsModel` over
  `DeskDesignProposalHandoff.shared.designs`) lists them newest first with Switch to, Rename, Pin or Unpin and Delete.
  Each action answers with the store's status line; Delete asks nothing, as on Windows. Search finds it as "Designs"
  (anchor `desk-designs`; also "save this desk"). The section's **Save this Desk** button opens a name sheet and calls
  `SavedDesignStore.save(current:name:)`: the Desk as it is, unpinned, pruned by the same ten-slot rule, refused when the
  name is empty or a saved design already is this look. `state.yaml` `desk.designs_count` reports how many are kept.
- **`state.yaml`** `pending_suggestions.desk` is a flag only.

## Ready-made Desk looks and the neon glow

Settings, Desk Layout, Looks (anchor `desk-looks`) offers five complete looks, `fold`, `terminal`, `editorial`, `marquee` and
`quiet-corner` (`DeskLook`; each is a `DeskDesign` that parses with `DeskDesign.parse`). A card draws the look on a
miniature of your Desk (`DeskLayoutMap` in a fitted mode); one click applies it through `DeskLookApplier`, and **Start with a
look** in Set up Sanduhr applies one after the choices are saved, only when the desktop choice is on.

- **Fit.** `DeskLookFit` reads the wallpaper's brightness under each stack (`DeskWallpaperReader`, in memory, one reading per
  display set, nothing stored or sent) and steps through the look's own ink, dark ink, then the plate, so the type stays readable.
  Light and dark cells mixed across displays fall through to the plate. A picture inside Desktop, Documents, Downloads or iCloud
  Drive is never opened (a path check, before the file is touched), and with no reading the look keeps its own ink. The first fit
  note shows on the card and in the status line, which VoiceOver announces.
- **Put my Desk back.** The first look records a snapshot of the Desk's settings (layout, font, ink, plate, shadow, glow and the
  message color); flipping through more looks keeps it, and Put my Desk back writes it whole. A look is *untouched* while a fit
  step still counts and nothing was moved, resized, tilted or recolored; changing a look by hand makes it an ordinary Desk, and an
  agent design applied afterward records a fresh snapshot of its own.
- **The neon glow.** Desk Look has **Neon glow** and a strength slider (0.2 to 1.0, 0.6 when absent: `inkGlowStrength`). The glow is
  a blurred copy of the ink drawn behind it (`DeskGlowBackdrop`, a layer blur), so it takes no layout room and moves no hit
  area. It replaces the drop shadow: switching one on switches the other off. Previews and the gallery cards carry it, the cards at
  a smaller strength so the blur does not swallow card-size type.
- **Claude.** `propose_desk` takes `glow` (`true`, `false` or a number from 0.2 to 1.0; refused with `shadow: true`), and
  `get_desk` reports `glow` and `glow_strength` inside `design`. An applied design's `ink` now also writes the message color, and
  its preview leaves the notch's text and glow outline alone (`DeskInkPreview`).
- **Smoke.** `smoke do look <id>|put-back`, and `state.yaml`'s `desk` block (`glow`, `glow_strength`, `look`, `look_line`, `designs_count`). The
  walk is section 82 in `docs/mac-smoke-test.md`.

## Font packs

A pack of kind `font` in the widget catalog (Settings, Widgets) is loaded for Sanduhr only (2.37.0, spec 11).
`PackFonts` (`Widgets/PackFonts.swift`) registers each enabled font pack's `.ttf` and `.otf` faces with
`CTFontManagerRegisterFontsForURL` at `.process` scope, the way `BundledFonts` registers EsteFont: never the system, gone
when the app quits. Windows copies the fonts into a cache first because WPF holds the file open; Core Text holds
nothing open, so the faces are registered from the pack's own folder, and `release` unloads them before an install
replaces or an uninstall removes the folder. `sync` runs at launch (before any view draws) and whenever the installed
packs change (`WidgetsModel.refreshPackLists`), and unloads a pack that is gone, switched off or changed. Core Text
can refuse that: after the system's font set notice that follows launch, `CTFontManagerUnregisterFontsForURL` answers
201 (not registered) and the family stays listed. So a released pack's families go into `DeskFont`'s withdrawn set,
which `isAvailable` and the pickers honour until the pack registers again; a pack updated in place may draw its old
faces until relaunch, and one that duplicates an installed family hides it until relaunch. The families
join `DeskFont.pickerFamilies`, so the Desk and widget font pickers and `desk-state.json` list them. A face Core Text
refuses is counted per face and left out; the pack's row says "One font couldn't be loaded and is left out." (or the
count). A font already available to the process (installed in Font Book) is harmless and draws. The test fixtures are a
tiny generated font ("Fixture Pack Sans", three glyphs, OFL-1.1) and a truncated copy for the refused case, not a
relabelled bundled font, because EsteFont is not OFL.

## The system piece

The Desk's System piece (layout word `telemetry`, as on Windows; the UI says "System"): CPU, memory and disk as
three rows (2.38.0, spec 12). Place it in Settings, Desk, Pieces; it takes the Claude line's meter styles (bar,
slim, ring, ticks) and no clicks. It is a reading, not usage: no pace mark, no warning, no reset line, and nothing
animates (`DeskTelemetryView.swift`).

- `TelemetryReader` reads the numbers: CPU from the summed `host_processor_info` tick counters, mapped onto
  Windows' shape (idle = idle, kernel = system + idle, user = user + nice) so `Telemetry.cpuPercent` and its tests
  port as they are; memory from `host_statistics64` as active + wired + compressed pages over physical memory
  (a little above Activity Monitor's "Memory Used", which also subtracts purgeable pages); disk from the boot
  volume's total and `volumeAvailableCapacityForImportantUsage` (what Finder shows as available).
- `TelemetrySampler` samples every 5 seconds (`Telemetry.interval`) and only while the Desk runs and the layout
  places the piece: `DeskModel.syncTelemetry` starts and stops it, so no timer exists with the Desk hidden or the
  piece unplaced. The first CPU figure needs a second tick reading, so the sample at start carries 0 for CPU.
- Read locally, never sent or stored. Demo mode draws made-up readings and starts no sampler.

## The weather piece and Settings, Weather

The Desk's Weather piece (layout word `weather`, default place middle right) and its page, Settings, Weather
(2.38.0, spec 13; Windows' piece with the #315 nickname). Rules and numbers are ports of Windows' `Weather`
(`Desk/Weather.swift`, pure, with its tolerant readers); the service is `Desk/WeatherService.swift`.

- **Look up.** Type a city, press Look up: one request to `geocoding-api.open-meteo.com` carrying that name,
  trimmed and capped at 100 characters, and only that. Pick one of up to five places. The Temperature unit
  defaults to the region (Celsius where metric, else Fahrenheit) until you choose. **Clear** forgets the place.
- **The forecast.** `api.open-meteo.com` gets the place's latitude and longitude at two decimals (about 1 km) and
  the unit, once when the piece starts and then at most every 30 minutes, a failed attempt waiting as long as a
  success. `WeatherService.sync(running:placed:)` is the whole rule: it runs only while the Desk runs, the layout
  places the piece, a place is chosen and demo mode is off; otherwise there is no timer and the reading is dropped.
  A new place or unit drops the old reading and asks at once. A reading older than 3 hours draws dim. The reading
  lives in memory.
- **The session.** Ephemeral: no cookies, cache or credentials, no redirects followed (`NoRedirects`), a 15 second
  request timeout, the user agent `Sanduhr`. No Location Services, no account, no key.
- **Show it as.** A nickname of up to 24 characters the Desk shows instead of the place's name; empty goes back to
  the place's name. The search and the forecast never see it. It is saved with the rest in the Desk suite under
  `desk_weather` (`name`, `admin`, `country`, `lat`, `lon`, `unit`, and `nickname` only when set).
  `propose_desk` takes `weather {nickname}` and `get_desk` reports it from `desk-state.json` (the place, its
  coordinates and the unit are not in that file); Apply writes it into `desk_weather` and keeps the place and unit.
- **The credit.** The piece draws "Weather data by Open-Meteo.com" as plain text (it sits under the click layer,
  so a link would need a hit area of its own); Settings, Weather carries the clickable credit and the CC BY 4.0
  licence link. With no place chosen the piece says "Set a city in Settings, Weather".
- Demo mode shows a made-up place ("Mapleton") and reading.

## CI runner cards

Watcher cards for the jobs a GitHub Actions runner container on this Mac runs (2.38.0, spec 15; Windows 3.9's rule,
unchanged: **list and logs, never inspect**). Settings, Watchers, **Show my CI runners' jobs** (`watchersCiRunners`
in `com.626labs.sanduhr`), off by default; with it off nothing opens a socket. The line under the switch says what
Docker is doing: `Watching 2 runners: ...`, `No runner containers are running.`, `Docker isn't running.`, `Docker
refused the connection. Check that your account can use Docker's socket.` or `Docker answered but refused the
request.`

- **The socket.** `DockerSocket` speaks HTTP/1.1 over Docker's Unix socket (`DockerUnixConnection`, `NWConnection`):
  `~/.docker/run/docker.sock` (Docker Desktop), then `/var/run/docker.sock`. Exactly two requests, built from the
  two-value `DockerRequest` enum: `GET /containers/json` and
  `GET /containers/{id}/logs?follow=1&stdout=1&stderr=1&timestamps=1&tail=200`. The id must match
  `^[0-9a-f]{64}$` or the request is not built. No redirect is followed (any non-2xx, a 3xx included, is a refusal),
  and the headers get 10 seconds. Never inspect (its answer holds the runner's registration token), never write,
  start, stop or exec. `DockerSocketBoundaryTests` pins it structurally: the socket paths appear in one file, and
  that file's only request call takes the enum.
- **Which containers.** A running container whose image's own name (no registry, owner, tag or digest) contains
  `actions-runner`, `github-runner` or `gh-runner` (`DockerContainers.runners`). Scaled Compose replicas show their
  container names so the cards tell them apart. The list answer is capped at 4 MB.
- **The service.** `RunnerWatchService` lists every 30 seconds (every 60 while Docker is down, denied or refusing),
  follows each runner's log on its own task, and runs only while the switch is on and the Desk runs
  (`RunnerWatchController`). The log grammar (`Running job: ...`, `Job ... completed with result: ...`,
  `Listening for Jobs`) and the multiplexed frame decoder are ports of Windows' `RunnerLog` and `DockerLogFrames`,
  tested on its captured logs (fixtures renamed `host-*`). Docker replays the last 200 lines on connect; `RunnerFollow`
  keeps that replay from putting up cards for jobs that ended long ago.
- **The cards.** One per job, titled "<runner> · <job>", with the note "CI runner", on the Watchers piece, the notch
  and the companion's triggers like any watcher; they follow the board's rules (passed fades after 6 seconds, failed
  stays until dismissed and glows the notch once). In memory only; demo mode hides them. In `band.json` a runner's
  card is `{source: automatic, kind: runner, state}` with no title, because a runner's name can name a private repo.

## Drawers

Settings, Drawers (2.40.0, spec `docs/mac-drawers-setup-spec.md`, Windows 4.5.0's rules): drawers on the Desk that each show a real folder,
and a rule sorter that fills them after a review. Off by default. **Sanduhr never overwrites, copies across volumes or deletes a
file**, and no file name is ever logged, sent or shown to Claude (`docs/PRIVACY.md` has the full statement).

- **What a drawer is.** An owned drawer is a folder Sanduhr made, `<root>/<Name>`, default root `~/Desktop/Drawers` (so a move is a
  rename on the Desktop's own volume). A view drawer is any folder you add to look at (Settings, Drawers, Folders to look at): its
  files are never moved, emptied or put back. The root can change only while no owned drawer exists, and must be on the Desktop's
  volume. Limits per plan: 24 drawers, 2,000 moves.
- **The rules** (`DrawerRules`), first match wins, all on by default: Screenshots (the `kMDItemIsScreenCapture` flag, or an image named
  "Screenshot" or "Screen Shot"), Images, Documents, Installers, Archives, Links (including Finder aliases) and Older files (30 days,
  1 to 3,650). Custom rules match "name contains" or "name starts with" and may name a drawer, made on the first move
  (`drawerName`). Folders, packages, hidden items, symlinks, iCloud items not downloaded and anything in a drawer never move by a rule.
- **Consent.** Sort my desktop now reads the Desktop's top level and holds the plan as a review on the Desk (`DrawerBars`): "N files
  into M drawers", with Apply, Edit (untick files, rename new drawers) and Dismiss. Apply checks every source again against what the
  review showed (size and date) and drops what changed. There is no watcher on the Desktop and no auto-sort. A file dropped on a drawer
  moves at once, journaled as the user's.
- **Turning on** turns the Desk on too. **Turning off** asks "Put N files back on the Desktop?", then empties every owned drawer onto the
  Desktop (rule moves and hand drops alike, with the journal not read), removes the folders that end up empty (the root too when it is
  the default and empty) and keeps the rules. A folder that still holds something stays listed; turning off again finishes it.
  **Reset Sanduhr…** runs that return first (`ResetSheet` calls `DrawerService.resetAll`), then removes `drawers.*` and the journal and
  reports what stayed, in counts.
- **Files, `Desk/Drawers/`.** Pure, no AppKit and no disk: `DrawerModel` (the value types), `DrawerRules` (the matcher and plan),
  `DrawerPlanValidator` (paths, roots, limits, free names), `DrawerJournal` (the journal's shape, trim, recovery) and `DrawerUndoReturn`
  (Undo's plan and the return's plan). Disk: `DrawerFacts` (`lstat`, `realpath`, the facts a rule reads, the dataless and
  screen-capture checks), `DrawerMover` (the only code that moves a file, and the recovery), `DrawerJournalStore` (the 0600 atomic
  file), `DrawerTrash` (`DrawerItemGuard` and the one `trashItem` call), `DrawerWatcher` (one FSEvents stream over the drawer folders).
  Live: `DrawerService` (settings, review, apply, hand moves, Undo, turn on and off, reset), `DrawerSettings` (`DrawerPrefs`).
  Drawn: `DrawerPanelController`, `DrawerPanel`, `DrawerPanelModel`, `DrawerPlacement`, `DrawerThumbnails` (Quick Look thumbnails,
  cached by path and date), `DrawerBars`; and Settings: `DrawersSettings` with `DrawersSettingsModel`.
- **The safety model.** One move is one `renamex_np(from, to, RENAME_EXCL)`: atomic on a volume, keeps every attribute, refuses an
  existing file at the kernel. `EEXIST` tries the next free Finder-style name ("Report 2.pdf" up to 100); `EXDEV` (another volume) and
  `ENOTSUP` (no exclusive rename) skip the file, never a copy. Each path is resolved and checked right before its move: a direct child
  of the Desktop or a drawer, a regular file for a rule move. A view drawer is never filled. The journal entry is written **before** the
  first move with every move `written: false` and the file's inode, flipped as moves land and saved every 25 moves and at the end; if
  the journal can't be written nothing moves. At launch (Drawers on) `DrawerMover.recover` closes an entry a crash left open, counting a
  pending move as done only when the file left its old place under the recorded inode and sits at its destination, and offers Undo
  (`journal_open`). Undo per run reverses newest first: a file that is gone is skipped, one whose modification date changed (1 ms
  tolerance) is skipped, a taken original place gets the next free name. The journal is `~/Library/Application Support/Sanduhr/drawers-journal.json`
  (mode 0600; Windows' format, the `written` key is `false`, an ISO time or `true`, plus an optional `inode`), the last 50 runs and
  hand moves for 30 days. The only removals in the drawer code are `rmdir` of an empty drawer folder (after unlinking a lone `.DS_Store`)
  and the journal's own file; the only deletion of a user file is `DrawerTrash`'s `FileManager.trashItem`, from the user's Command-Delete
  or Move to Trash, so Put Back works. `DrawerMoverTests` runs on temp folders and pins the invariant: after any sequence every
  starting file exists once, at its start or in a drawer, with its bytes unchanged.
- **The panels.** One borderless panel per drawer at the Desk's click-layer level (360 wide, 330 open, 42 folded), title "Name · count",
  a thumbnail grid, folders first then Finder order, hidden items left out. Return opens, Space is Quick Look, Command-R reveals,
  Command-Delete moves to the Trash; the menu has Open, Quick Look, Show in Finder, Rename, Move to Trash, Rename drawer…, Fold, Hide,
  Look, Tidy drawers and Drawers Settings…. The four looks (Solid, Glass, Outline, Bare; opacity 20 to 100, default 55) are one for all
  with per-drawer overrides. The first two new drawers arrive open, the rest folded. Panels snap within 12 points (Option-drag turns it
  off); Tidy lines them up from the chosen corner and its result bar has Undo. Redraws come from the FSEvents stream, with no timer.
- **Preferences,** `com.626labs.sanduhr.desk`, all under `drawers.`: `enabled`, `root`, `drawers` (JSON: id, name, home, owned), `rules`
  (JSON), `look`, `opacity`, `looks`, `places` (JSON), `folded`, `hidden`, `tidy.corner`, `tidy.direction`. A missing key is its default.
  The Desktop Folder permission is kept in memory only.
- **The Desktop Folder permission.** The macOS prompt (`NSDesktopFolderUsageDescription`) comes at the first user-initiated read: turning
  Drawers on (a names-only probe) or Sort, never at launch (`DrawerService.launch` reads no Desktop). A refusal (`EPERM` or `EACCES`) sets
  `denied`; Settings, Drawers shows "Sanduhr can't see your Desktop." with **Open Files and Folders…**, and an empty drawer on the Desk
  says the same. No private TCC call and no retry loop.
- **state.yaml `drawers:`** (counts and flags, never a name, id or path): `on` (quoted), `drawers` (count), `files` (a number per drawer,
  in drawer order), `permission` (`unknown`, `granted` or `denied`), `review_pending`, `journal_open`. `desk-state.json` and `get_desk`
  carry no drawers and there is no MCP drawer tool.
- **The smoke scenario** (`smoke/scenarios/drawers.yaml`) and the debug action `drawers` (`arg` is `on`, `sort`, `apply` or `off`, calling
  the service like the Settings buttons). The action runs **only in a debug build started with `SANDUHR_DRAWERS_DESKTOP`** naming a
  stand-in folder (`DebugDrawersGuard`); a release build ignores the variable and refuses the action, because it would act on the real
  Desktop. `SANDUHR_DRAWERS_DESKTOP` overrides the Desktop's path in debug builds only (`DrawerDesktop`). The scenario's pre-step, the
  3 .png and 2 .pdf fixture, is at the top of the file; `docs/mac-smoke-test.md` section 73 is the live check on a real Desktop.

## The companion

The Desk's `companion` piece (default place bottom center; a sprite pack from Settings, Widgets picks the
art, `CompanionSettings`) is a small animal that lives on the Desk. It exists only while the piece is
placed, a sprite pack is installed and the Desk shows: with none of those, `CompanionDriver` holds no
timer, observer, subscription or image. Rules are pure and tested apart from the layers:

- **Stage.** Growth, 0 to 1, is a function of distinct coding days (`CompanionGrowth`: 3 days 0.10,
  10 days 0.35, 30 days 0.75, 60 days 1), never of tokens, so a user well under pace grows as fast as one at
  the cap. The stage is the pack's stage with the highest `min_growth` that growth has reached. Days come
  from Sanduhr Time's day files (`~/.sanduhr/time/days/*.json`) when the folder holds any, otherwise from the
  dates of Claude Code activity in the linked folders. `widgets/companion.json` remembers the highest growth,
  the days seen (a log gets pruned; growth never goes down) and the active time; the read runs hourly off the
  main thread.
- **Mood** (`CompanionMoods`, `CompanionBrain`). Under pace is content; near pace (within 5 points) and in use
  is focused; weekly at 85 percent or more, or any limit 5 or more points ahead of its pace line, is worried;
  a windowed limit at 100 percent is exhausted (it sleeps, and does not roam); a weekly limit or one that was
  at 100 rolling into a new window is celebrate for 10 minutes. Signed out or no numbers is content.
- **Triggers** play once and the mood resumes: `needs_you` (a watcher went to waiting), `job_passed` (to
  passed), `near_limit` (a limit crossed its Alerts line, `sessionLine` for the session and `weeklyLine` for the
  rest, or 100 percent, upward; the first reading is only a baseline) and `idle` (20 minutes without input,
  once until input returns).
- **Roam** (`CompanionRoamer`, `CompanionPath`). Always on, with no switch: it walks the
  pack's named edges of the Desk area less the menu bar and the Dock, 12 s walking then 8 s resting, one
  `CAKeyframeAnimation` on position with a stepped mirror, so the render server does the work. Reduce Motion,
  exhausted and a playing trigger each stop it. The sprite layer extends outside its piece's view
  (views do not clip on macOS 14 and later), which keeps OLED drift applying to it unchanged.
- **Pause.** Out of sight (Desk covered, screens asleep, screen saver, session switched away) the layers and the timers hold.
  Reduce Motion drops the frame rate to 1 and cancels the walk.
- **Demo mode.** Only the pack with id `hourglass`, at growth 0.5, cycling the five moods every 20 seconds; it
  reads no real growth, usage or watchers.
- **Idle.** `IdleClock` is one shared reader of the seconds since any input (`CGEventSource`, no permission,
  never what was pressed). The companion subscribes at 5 s while it shows; OLED care subscribes at 15 s while
  it is on. With no subscriber there is no timer.
- **`state.yaml`** has `companion: {pack, stage, mood, roaming}` while the piece shows and `companion: null`
  otherwise.
- **Reload.** The driver re-reads its pack when the Desk preferences change, when the app activates, and on
  `Notification.Name.widgetPacksDidChange`, which `WidgetsModel` posts after an install, update or
  uninstall succeeds.

## Streamer mode (2.51.0)

One switch, Settings ▸ Privacy (also **Streamer mode** in every Sanduhr menu and the widget's context
menu), turns every account label, Claude Code folder, project, skill, CI runner and weather city
Sanduhr shows into a stable two-word codename ("Dune Fox"), and every meeting title into "Meeting"
(the time stays). It is manual: off by default, never started by detecting a capture. Ported rule for
rule from Windows (`Codenames.cs`, `StreamerMask.cs`, `StreamerService.cs`): the pool, the deny list,
the draw (HMAC-SHA256 of category and name, keyed by a per-install salt), the clash rules and Rename's
limits (32 characters, 24 for a folder) are the same.

**Pieces.**

- `Models/Codenames.swift` is the pure book: `CodenameBook` (drawing, Rename, Shuffle, the allowlist,
  JSON) over the categories Account, Email, Folder, Project, Skill, Repo, Runner, Host, City and AddOn.
- `Services/StreamerMask.swift` is the one formatter every name-showing call site goes through
  (`name`, `folderName`, `folder`, `paths`, `meeting`, `watchers`, `weatherName`). Off, it returns its
  input as the page showed it before and assigns nothing. On, a name that is not allowlisted becomes
  its codename, assigned the first time a surface asks.
- `Services/StreamerMode.swift` holds the switch (`UserDefaults` `streamerMode`), the book and the mask
  views read (`StreamerMode.shared.mask`). It publishes, so a view that observes it builds again and
  every visible name flips at once, with Settings, the Desk and the notch open. A new codename saves
  after a 500 ms debounce; a rename, a shown change and a shuffle save at once; `flush()` runs from
  `applicationWillTerminate`, so a codename drawn in the last half second is not lost. After Reset
  nothing is written (`ResetGate`).
- `Services/StreamerFile.swift` writes `streamer.json` for the statusline (below).
- `Views/PrivacySettings.swift`, `Models/PrivacyPage.swift` and `Views/StreamerBanner.swift` are the
  page and the one-line banner each masked page carries.

**One directory, one codename.** A project's leaf and a Claude Code folder's path read the same
codename everywhere (`folderName` keys on the lower-cased leaf, `folder` shows its leaf's codename),
so a viewer never sees two names for one directory. Accounts and projects key on the trimmed string,
so `Work` and `work ` get distinct codenames; a folder keys on its lower-cased full path, so
`~/Code/Alpha` and `~/code/alpha` get one.

**Files.** Both live in `~/Library/Application Support/Sanduhr/`, stay on this Mac and are read by no
network call.

- `codenames.json` is the book: a random salt, each name streamer mode has hidden beside its codename,
  and the names ticked Show the real name. **It holds real names.** Mode `0600`, at most 4 MiB, schema
  version 1, written atomically. A damaged, oversized or foreign file is moved aside to
  `codenames.json.bad` and a fresh book starts, so masking never fails open; a bad entry is dropped on
  its own. Only Sanduhr reads it (no script does).
- `streamer.json` is what the statusline script reads: `{schema_version, on, accounts: {ref: codename},
  shown: [ref]}`, where a ref is the first 8 hex digits of the SHA-256 of a seat's `account_ref`.
  **No real name goes in.** Mode `0644`, like `seats.json`, which is unchanged. It is written only once
  streamer mode has been on (and not before the first seat sync), and rewritten when the switch, a seat
  or a codename changes. A missing file shows the real label (streamer mode never ran); `on: true` with
  a malformed body, another schema or no entry for the seat's ref shows no label.
- Reset Sanduhr… removes both, and `codenames.json.bad`, with History and records: that part empties
  Sanduhr's folder, and `ResetTests` pins these three by name.

**What stays real, on purpose.** Display-time masking only: the vault, history and `ProjectNamesChoice`
storage never change, and sorting by Project still orders by the real names. Not masked: what the MCP
server tells Claude, CSV exports (the buttons say "Exports keep real names."), songs and artists, Desk
messages, a weather place's "Show it as" name, text the person is typing, Claude-written text (a
watcher card's title is Claude's words, so only a path inside it is masked; a Claude proposal's
notification), Claude Code's own screen, claude.ai's pages in the sign-in window and macOS's own
windows. A notification already delivered stays in Notification Center as it was. The Privacy page
lists these under "What streamer mode cannot hide".

**Skills.** Usage's Overview "Skills" list and the Sessions expansion's "Skills:" line read each skill
as its own codename (category Skill, `StreamerUsage.skills`, `UsageLedger.detail`), as Windows does in
its ledger. Skills in Mods & Config are files the person installed and are not masked.

**Known gap.** Mods & Config's "Largest projects" (and the MEMORY.md project beside it) name a project
by Claude Code's encoded folder name (`-Users-me-code-alpha`: the path with its separators turned to
dashes), which is masked as a Project under that whole string. Everywhere else the same directory is
named by its leaf, so the two can read different codenames for one directory. The encoding is lossy
(dashes are ambiguous), so the leaf can't be recovered from it for certain. Cosmetic: no real name
shows.

**Adding a name-showing line.** `StreamerReachTests` scans `mac/Sources` and fails on a line that reads
an account label, a project, a working folder, a folder card, a meeting or watcher title, a weather
place, a skill or a notification's content without a marker, on the line or the comment lines above:
`// streamer: masked | key | notname | export | demo — <why>` (`masked`: goes through the mask or reads
text masked upstream; `key`: a key, count or comparison, never shown; `notname`: not an identifying
value, or text the person is typing; `export`: a file the person asked for; `demo`: demo mode's made-up
names). The usage pipeline (`VaultIngester`, `VaultModels`, `VaultReader`, `CCLogReader`) and the mask's
own files are outside the scan, and a test pins that the pipeline imports no UI framework. A second test
reads every real caller of a builder that takes `mask: StreamerMask = .off` (the default keeps its own
tests off the main actor) and fails when a caller leaves the mask at its default instead of passing
`StreamerMode.shared.mask` or the view's observed `streamer.mask`; a call marked `key` is exempt when
the text it builds is masked where it is drawn (`mask.paths`, `AccountDisplay.relabel`).
`StreamerSweepTests` builds the menu, Usage rows and lists, the expansion, a turn banner, the Desk
line, `band.json`, the Privacy rows and `streamer.json` with a sentinel real name and asserts it shows
in none of them (and does in the book and the off-state rows).

## The Privacy page's disclosures

Settings ▸ Privacy carries two sections besides streamer mode, each with a `SettingsAnchor` and a search entry.

- **What leaves this Mac** (`Models/PrivacyNetworkSection.swift`) draws `NetworkDisclosure.all` (`Models/NetworkDisclosure.swift`): eight rows, each with where, when, what it carries and how to stop it, linking to the Settings page that turns it off.
- **What agents can change** (`Models/PrivacyAgentsSection.swift`) draws `AgentConsents.all` (`Models/AgentConsents.swift`): the 21 MCP tools in nine rows, with the live state read from the same stores the app reads.

Two rules keep them true:

- **A new network call needs a marker and, if it leaves the Mac, a row.** Mark the call site `// network: <id>` (an id from `NetworkDisclosure.all`, `your-browser` for an address handed to the browser, or `local` for a call that stays on the Mac) and, for a destination not listed, add a `NetworkRow`. `NetworkDisclosureTests` pins the inventory per file and fails otherwise; `integrations/tests/test_network_free.py` fails if the MCP server or the statusline imports a network module.
- **A new MCP tool needs a row in `AgentConsents`.** `integrations/tests/test_agent_consents.py` holds the rows' tool names to the server's tool list, and `AgentConsentsTests` holds the switch keys to what the app reads.

## The Launcher

Oversized, Desk-styled buttons that open an installed app or an `https://` link. Settings, Launcher (anchor `desk-launcher`) adds,
orders and edits them; the Desk draws them as the `launcher` piece, placed like any other under Where each piece sits.

- **Rules.** Targets are apps and https links only: no folders, documents, scripts, arguments or command lines. One to eight
  buttons, in a row (default) or a column. A label is up to 24 characters, control characters dropped; a glow is `#rrggbb`.
  An app is a bundle id (ASCII letters, digits, `-` and `.`, at least two segments, at most 255 characters) that Launch
  Services resolves to an `.app` under `/Applications`, `/System/Applications` or `~/Applications`; it is checked at save, at
  preview and again at every click, and opened with `NSWorkspace.openApplication(at:configuration:)`, never with a path a design
  or setting supplied. An app that is gone or moved draws dimmed ("Not installed on this Mac") and a click opens Settings,
  Launcher at that button. A link is absolute `https://`, with a host, at most 2048 characters.
- **Files.** `Models/Launcher.swift` (the model, the target rules and `LauncherFormat`, the one format Windows shares as
  `desk_launcher`), `Models/LauncherLayout.swift` (the slot sizes and the fit, from Windows' `LauncherLayout`),
  `Services/LauncherApps.swift` (Launch Services and icons), `Services/LauncherImages.swift` (picked images),
  `Desk/LauncherStore.swift` (the saved model), `Desk/LauncherPieceView.swift` (the piece), `Views/LauncherSettings.swift`
  with its app picker and link sheet. The buttons are one JSON string under `deskLauncher` in the Desk suite
  (`com.626labs.sanduhr.desk`).
- **Images.** A picked PNG (at most 1 MB, refused with a reason when it is not a real PNG, is animated or is too large) is
  re-encoded to a 512 pixel square and stored as `~/Library/Application Support/Sanduhr/launcher/<sha256>.png`, mode 0600. A
  button's file goes when the button does.
- **Claude and the MCP.** `propose_desk` accepts a `launcher` object and the `launcher` layout piece; its shape rules are
  mirrored in `sanduhr_mcp.py` and `DeskDesign.swift`, and the shared fixtures under `Tests/SanduhrTests/Fixtures/desk-designs/`
  hold the cases both validators judge alike. `image` must be a name `get_desk` returned: Claude cannot supply a picture. A
  Windows design whose app buttons carry only an AUMID applies, and each such button draws dimmed. `get_desk` returns the
  launcher.
- **Dashboard.** The Dashboard look places the Launcher at the bottom center, as Windows' Dashboard does, and hides the
  meetings (Windows' Dashboard shows none). It is the one look that places the Launcher. A look reads as untouched whatever the
  buttons are, and whether or not the piece is placed, unless the look places it itself. A look that shows the Launcher while it
  has no buttons says "The Launcher needs buttons." on its card.
- **Reset.** The history and records part removes the `launcher/` folder with the rest of Sanduhr's folder; the settings part
  removes `deskLauncher` with the Desk preferences domain.
- **Privacy.** `state.yaml`'s `launcher:` block is `buttons`, `roaming` and `guard`, counts and on/off only, never a target
  or a label. Nothing is sent: a link opens in the browser on a click, and no icon or favicon is fetched.
- **Smoke.** `smoke do launcher-test add-app|add-link|clear` puts a made-up TextEdit button or an example.com link in through
  the store, and `scenarios/launcher.yaml` checks two `launcher_button` frames in `desk_frames`. The run clears them.

## Reset Sanduhr…

Settings v2, slice 5 (item 72): About's last section opens a sheet (`Views/ResetSheet.swift`) that
lists what it removes, each part a checkbox, all checked, and runs the checked steps in this order
(`Services/Reset.swift`, `Reset.plan`):

1. **Claude Code folders.** One step per receipt in `integrations/installs.json`, newest install
   first, through `IntegrationInstaller.remove` (the meters mod's `enabledPlugins` switch comes out
   with it, `undoModSwitch`): Sanduhr's entries come out and every other byte stays, so a file
   nobody else changed ends byte for byte as it was. Once no receipt names a file and no Sanduhr
   entry is left in it, its `.sanduhr-backup` goes too, even after someone else's edit. An entry
   still there after Remove fails the step and its receipt is put back. First, because the receipts live in the folder step
   3 deletes (F20). The sheet lists each folder (`~`-relative) with its entries, each folder its own
   checkbox.
2. **Accounts and keys.** `AccountRegistry.remove` for each account (key, cf_clearance, history file,
   per-account preferences), then Sign Out of the pre-accounts slots when anything is there. The
   cleared stores are the registry's: both on a signed build, only the file on a dev build, which
   the sheet's accounts caption and each accounts result row say. A Keychain key that can't be
   deleted is named by slot kind in its row, pointing at Keychain Access.
3. **History and records.** Every top-level item of `~/Library/Application Support/Sanduhr/` except
   `themes/` and `widgets/` (their own parts) and, while any receipt is left or `installs.json` can't be decoded,
   `integrations/`; then the folder if empty. Unreadable receipts list no folder, and the sheet warns.
4. **Desk messages.** `messages.txt` renamed to `messages.txt.previous`, replacing an older one.
5. **Your themes.** `themes/`, then Sanduhr's folder if that left it empty.
6. **Your widgets.** `widgets/` (the installed packs, `widgets.json` and `.staging/`), then Sanduhr's
   folder if that left it empty. Its own checkbox next to Themes.
7. **All settings.** `removePersistentDomain` for `com.626labs.sanduhr` and
   `com.626labs.sanduhr.desk`, last: step 2 reads the account list from the first.

Each step is tried on its own (`Reset.perform`) and reported; a failure (a folder whose file changed
and is no longer JSON Sanduhr can edit, say) leaves that file and its receipt as they are and the
rest still run. An unchecked folder, or a failed one, keeps its receipt, so `integrations/` stays
and its entries keep working and can be removed from Settings, Claude Code after the next launch;
the sheet warns when a folder is unchecked. The sheet ends with every step's result and **Quit
Sanduhr**. With no account and no preferences, the next launch opens Set up Sanduhr.

**Nothing writes back.** Reset and Quit first calls `ResetGate.begin()` and
`AppDelegate.shutDownForReset()` (`Services/ResetShutdown.swift`): refresh and countdown timers
and the API client (the active key in memory), the account follower and its clients, the per-seat
reads, the vault, the theme watcher, the Desk (timers, now playing, both shortcuts), the hand-off
watch, the band's heartbeat and Sparkle's scheduled checks stop, each reporting whether it did;
the widget and every window but Settings go; the menu bar icon offers only Quit Sanduhr and every
menu command is a no-op. While the gate is on, the writers that would put a file back
(`HandoffFiles.writeOwnerOnly`, the theme watcher's re-arm, `UserThemes.load`, history, snapshots,
seat files, `mcp-access.json`, the vault, `messages.txt`'s starter, themes and looks from Claude)
do nothing. At quit `applicationWillTerminate` runs `Reset.sweep` for the checked parts: Sanduhr's
folder again (keeping `integrations/` as above) and both domains, idempotent.

`Reset.perform` has one caller, the sheet's confirmed button (`ResetTests` fails if another file
calls it). The smoke hook `reset --dry-run` runs `Reset.dryRun`, which plans with every part checked
and touches nothing; any other arg is refused. state.yaml: `reset_dry_run`, null until a dry run,
then `touched: false`, `folders` and `steps` (`part`, `kind`, `count` in run order), never a path or
a label. `ResetTests` runs on a temp home with the real installer, a fake credential store and
throwaway defaults suites: the order, everything checked leaving each folder byte-identical, a
changed folder failing alone, the dry run, unchecked folders, an edit between install and reset,
unreadable receipts, an entry still there, the key-store notes, the quit sweep and the hook's
refusal. `ResetShutdownTests` covers the gate (each writer a no-op inside
`ResetGate.$testOverride`, which holds only in its scope) and each service's stop and stopped state.

## Files

- `sessionKey:{label}` + `cf_clearance:{label}` per account → the Keychain, service `com.626labs.sanduhr` (release builds), or `~/Library/Application Support/Sanduhr/credentials.json` (mode `0600`, dev builds); see First run and Accounts above
- Account labels and the active one → `UserDefaults` (`accounts`, `activeAccount`); following → `followAccount`
- Selected theme → `UserDefaults` (`theme`)
- Meter history → `~/Library/Application Support/Sanduhr/history.{label}.json`, one per account, the Windows format. Each reading is kept 30 days (and at most 8640 points per limit, Windows' cap), trimmed when the next one is written; the sparklines draw the last 24 points (about 2 hours). Settings, Accounts, Meter history: Off stops recording an account (`UserDefaults` `meterHistoryOff`, the labels switched off) and offers to erase its file; Remove Account deletes it. `state.yaml` shows the active account's `history_days` (30, or 0 when off)
- Data choices per account (Claude Code folder, activity, project names, Share with your agents) → `UserDefaults` (`accountData`); the linked folder's path stays there, never in `state.yaml`
- What the MCP server may read → `~/Library/Application Support/Sanduhr/mcp-access.json` (mode 0600; see Claude Code integrations)
- Themes from Claude (item 55) → `theme-request.json` (server) and `theme-result.json` (app), mode 0600 in `~/Library/Application Support/Sanduhr/`; a saved theme in `themes/<key>.json`; the opt-in in `UserDefaults` (`themeClaudeDirect`)
- Desk messages from Claude (item 54) → `desk-messages-request.json` (server), `desk-messages-result.json` and `desk-messages-state.json` (app), all mode 0600 in `~/Library/Application Support/Sanduhr/`; the previous list in `~/Library/Application Support/Desk/messages.txt.previous`; the opt-in in the desk preference `messageClaudeDirect`, the glow in `messageGlow`
- Watchers (item 66) → `watchers.json` (the two switches, written by the app), `watch-request-*.json` (MCP server) and `watch-stop-*.json` (the Stop hook), mode 0600 in `~/Library/Application Support/Sanduhr/`, each deleted as the app reads it; the switches `watchersAgents` and `watchersBackground` in `com.626labs.sanduhr`; the work mark in the account's `accountData` entry (`"work": "true"`). Watchers themselves are in memory only
- Claude Code integrations (items 49 to 51) → scripts and the meters mod in `~/Library/Application Support/Sanduhr/integrations/<stamp>/` behind the `current` link; what each install did in `integrations/installs.json` (mode 0600, holds folder paths); the entries themselves in the chosen folder's `.claude.json` / `settings.json` (the Claude Code hook in its `hooks`), with `<file>.sanduhr-backup` beside each. The mod's "already toasted" keys are in Claude Code's own store for the mod. `state.yaml` shows only `integrations: {mcp_installed, statusline_installed, meters_installed, hooks_installed}`
- Window position → `UserDefaults` (`windowFrame`)
- Shortcuts (Settings v2) → desk preferences `hotKeySettings` and `hotKeyJoin`, seeded once from 2.10's `hotKeys`, which stays for an older build; Camera and mic's placement → `avPlace`; 2.10's `showClaude` is removed once its choice is in `layout`
- Now playing (items 53, 53b) → where it shows is the desk preferences `notchLeft`, `notchRight`, `notchStrip` and the `nowPlaying` word in `layout`; the rest is `nowPlayingHidePaused`, `nowPlayingAskApps`, `nowPlayingExcluded` (bundle ids switched off) and `nowPlayingIdle` (When nothing is playing: `automatic` when unset, or a notch content's raw value). Item 53's `nowPlaying` and `nowPlayingDesk` are read once by the upgrade (`nowPlayingPlacementUpgraded`); what plays stays in memory
- EsteFont Pro and EsteFont 26 → `Sanduhr.app/Contents/Resources/Fonts/`, from `mac/Resources/Fonts/` (see Fonts); the Desk's choice in the desk preference `font`
- Third-party notices (Sparkle, mediaremote-adapter, zstd, EsteFont Pro, EsteFont 26) → `Sanduhr.app/Contents/Resources/THIRD-PARTY-NOTICES.txt`, from `mac/THIRD-PARTY-NOTICES.txt`; Settings, About opens it

- Widgets (2.35.0) → `~/Library/Application Support/Sanduhr/widgets/`: one folder per installed pack (with `.raster/` for pixel-sheet PNGs drawn at install), `widgets.json` (Windows' shape: the installed packs and the rollback marker `catalog_generated_at`), `.staging/` (installs and removals in flight) and `companion.json` (`schema_version`, `growth`, `active_ms`, `days`); the companion's choice in the desk preference `deskCompanionPack`; Reset Sanduhr… has a **Your widgets** part
- OLED care (2.35.0) → the desk preference `deskOledCare` (off when absent); nothing on disk
- Desk for Claude (2.37.0) → `desk-state.json` (app; what `get_desk` reads), `desk-request.json` (server) and `desk-result.json` (app), all mode 0600 in `~/Library/Application Support/Sanduhr/`; the undo in the desk preference `deskDesignBefore`; the slant and style are fields of the desk preference `layout`; no new file for them
- Font packs (2.37.0) → the faces stay in the pack's folder under `widgets/`; they are registered for the process only, nothing is installed on the Mac
- System piece (2.38.0) → nothing on disk; the readings live in memory
- Weather (2.38.0) → the desk preference `desk_weather` (place, rounded coordinates, unit, and the nickname when set); the forecast is never written
- CI runner cards (2.38.0) → the preference `watchersCiRunners` (off when absent); nothing on disk, the cards live in memory
- Drawers (2.40.0) → the `drawers.*` preferences in `com.626labs.sanduhr.desk` and `~/Library/Application Support/Sanduhr/drawers-journal.json` (mode 0600, holds full paths, so file names); the folders themselves are real folders on the Mac, `~/Desktop/Drawers/<Name>` by default; Reset Sanduhr… puts the files back first and removes the preferences and the journal
- Agent sources (2.46.0) → `history.@codex.json` and `snapshot.codex.json` in `~/Library/Application Support/Sanduhr/` (see Agent sources); the Vault's `vault/codex/` and `vault/antigravity/` roots; the preferences `sources.primary`, `sources.<id>.color`, `sources.antigravity.on` and `vault.agentStopped.<agent>` in `com.626labs.sanduhr`, and Codex's switch inside the setup's `usage` entry. Reset Sanduhr… removes them with the folder and the domain
- Streamer mode (2.51.0) → `codenames.json` (mode `0600`, holds real names) and `streamer.json` (mode `0644`, no real name) in `~/Library/Application Support/Sanduhr/`, and `codenames.json.bad` beside them when a damaged book was moved aside; the switch in `UserDefaults` `streamerMode`. Local only; Reset Sanduhr… removes all three (see Streamer mode)
- Agent notifications (2.47.0) → `cc-signal-<ms>-<uuid>.json` (and the hidden `.cc-signal-….json.tmp` before its rename) in `~/Library/Application Support/Sanduhr/`, mode 0600, written by the Claude Code hook with a folder path and a session id, deleted as read (Reset removes any left with the folder's other contents); the preferences `agentNotifications.banner`, `.card`, `.threshold`, `.idle` and `.migrated` in `com.626labs.sanduhr`, and the glow's three existing switches in `com.626labs.sanduhr.desk`; turn state is in memory only

## Controls

| Gesture                     | Action                              |
| --------------------------- | ----------------------------------- |
| Drag anywhere               | Move the widget                     |
| Drag any edge or corner     | Resize the widget                   |
| Double-click title          | Toggle compact mode                 |
| Click the account chip      | Switch to the next account (2+ accounts) |
| Click the account name on Desk | Switch to the next account (2+ accounts) |
| Click theme name            | Switch theme                        |
| **Focus** button            | Swap tier cards for hourglass timer |
| **Snake** button            | Play the cooldown snake game        |
| **Graph** button            | Cycle sparkline: Classic / Horizon  |
| **Pin** button              | Toggle always-on-top                |
| **Refresh** button          | Fetch usage now                     |
| **Gear** button             | Open Sanduhr Settings               |
| Hover a tier card           | Reveal cooldown / surplus metrics   |
| Two-finger click widget     | Menu Bar Shows, Tools, Refresh, Settings, Quit menu |
| Two-finger click a tier card | Accounts, Hide (temporary limits), Stop warnings, Hidden Limits, Meters Settings…, then the widget menu |
| Click a Desk meter          | Nothing: the meters are passive, clicks there do nothing |
| Two-finger click a Desk meter | Show or Hide Widget, then the same limit menu |
| Click the Desk clock / message | Settings, Desk Look / Settings, Desk, Message (while "Clock and message take clicks" is on) |
| Two-finger click the Desk clock, message or claude line | Desk Look Settings… (clock) or Edit Messages… (message), then the shared menu (its Settings… as All Settings…) |
| Click now playing (notch or Desk) | Play or pause (item 53) |
| Click Next on a paused wing or strip | Next track (item 53b) |
| Two-finger click now playing | Previous, Play/Pause, Next, Now Playing Settings… |
| Right-click the hourglass   | The widget menu plus Menu Bar Shows (Session, Weekly, Whichever is higher, Rotate) |
| **×**                       | Hide the widget (Desk keeps running) |

## License

MIT. Python original by [626Labs LLC](https://626labs.dev). Third-party code: Sparkle (MIT),
mediaremote-adapter (BSD-3-Clause) and zstd's decoder (BSD), with their licenses in `THIRD-PARTY-NOTICES.txt`. The bundled
EsteFont Pro and EsteFont 26 are proprietary (626Labs LLC), not MIT; their license is in the same file.
