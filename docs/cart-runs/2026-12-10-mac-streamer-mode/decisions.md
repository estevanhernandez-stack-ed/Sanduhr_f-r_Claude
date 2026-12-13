# Decisions: mac-streamer-mode

## D1
- **Decision:** every item is stop class `go`.
- **Why:** the work is display masking and local files. No money, sign-in, credentials, production data or deploys.
- **Alternative not taken:** `hold` for task 4 (account labels). Labels are display text, not auth.
- **Item:** all
- **How to reverse:** re-class an item and re-run it on its branch.

## D2
- **Decision:** the items run in plan order, each depending on the one before.
- **Why:** tasks 3 to 8 consume task 2's `StreamerMask`, and task 8 scans what 4 to 7 marked.
- **Alternative not taken:** parallel surface items. They would contend for the same SwiftPM build and conflict in shared views.
- **Item:** all
- **How to reverse:** n/a

## D3
- **Decision:** `bulk` tier workers on Sonnet, at high effort for items 1, 2, 7 and 8 and medium for 3 to 6. The session model verifies each report against the item's done-when lines.
- **Why:** this is the seat's tier map. Items 1, 2, 7 and 8 carry the algorithm, the core service, the largest UI and the cross-cutting scan.
- **Alternative not taken:** Opus workers. Higher cost for well-specified tasks.
- **Item:** all
- **How to reverse:** n/a

## D4
- **Decision:** accepted item 1 with the worker's deviations. Load sorts entries by category, then real name, before resolving clashes, where Windows uses file order. Rename limits count UTF-16 units, as .NET does. A salt under 16 bytes is a precondition failure (load returns nil first). Moving a bad file aside is left to item 2's `StreamerMode`.
- **Why:** Swift dictionaries keep no file order, so sorting makes the clash winner deterministic, and a test pins it. UTF-16 units match Windows' `.Length` exactly.
- **Alternative not taken:** an ordered JSON parse to mimic file order. More code for a case only a hand-edited file hits.
- **Item:** 1
- **How to reverse:** change `CodenameBook.from(json:)`'s entry ordering.

## D5
- **Decision:** accepted item 2's mask model. `folder(path)` shows the leaf's Project codename, the same one `folderName(leaf)` gives. The Folder category, keyed by `folderKey`, is used only for "Show the real name". Leaves that come from a directory go through `folderName`, which lower-cases them; `name(.project, _)` keys on the trimmed string. Assigns save after a 500 ms debounce; `flush()` must run at quit (item 8). `paths()` turns the bare user name into `$USER` anywhere in text, and keeps file leaves with known extensions real.
- **Why:** this is the spec's "one directory, one codename" call taken literally. A separate Folder codename would show viewers two names for one directory.
- **Alternative not taken:** Folder-category codenames for paths, as on Windows.
- **Item:** 2 (items 4 to 8 consume it)
- **How to reverse:** make `StreamerMask.folder` assign `.folder` entries.

## D6
- **Decision:** later items call `folderName(leaf)` wherever a leaf came from a path, and `name(.project, _)` only for a project name that isn't a directory leaf.
- **Why:** it keeps Review Focus 3 true in both directions.
- **Alternative not taken:** none.
- **Item:** 4 to 8
- **How to reverse:** n/a

## D7
- **Decision:** accepted item 3. The seats list reaches `StreamerMode` through an injected `SeatMeters.onSeats` hook. `streamer.json` is written only once streamer mode has been on, and not before the first seat sync. An off write happens only when the file already exists.
- **Why:** tests can't touch a real `streamer.json`. A Mac that never used streamer mode keeps the "file missing means real label" case. And there's no window where `on: true` comes with empty accounts, which would blank the statusline.
- **Alternative not taken:** `StreamerMode` watching `seats.json` on disk.
- **Item:** 3
- **How to reverse:** call `writeStreamerFile()` on init.

## D8
- **Decision:** accepted item 4. Menu builders default to `mask: .off`, and `AppDelegate` passes the shared mask. The Desk's Claude line is masked in `DeskModel.refreshClaude`, so Codex's own "Codex" line isn't codenamed. The Rename field starts blank while streamer mode is on (a new behavior, otherwise the real label would sit on screen). More surfaces were masked than the plan listed: Usage captions, record rows, Meters legend, the Integrations owner and the expired-account banner.
- **Why:** `StreamerMode.shared` is MainActor and the existing menu tests aren't. Masking inside the shared text builder would hit the Codex line.
- **Alternative not taken:** defaulting to the shared mask.
- **Item:** 4. Item 8's reach test must check that real callers pass the shared mask.
- **How to reverse:** change the default parameter.

## D9
- **Decision:** accepted item 5. Two gaps carry forward:
  - **Skills are moved into item 8.** The worker left skill names real because the spec's surface table doesn't list them, but Windows codenames skills in the ledger (`CcLedgerViewModel.cs:165-167`), so parity needs them.
  - **Known gap for the report.** Mods "Largest projects" and the MEMORY.md project use Claude Code's encoded folder names (`-Users-me-code-alpha`), masked as Project by that string, so they can read a different codename from the same directory's leaf elsewhere. The encoding is lossy, since dashes are ambiguous, so it isn't decodable to the leaf for certain.
- **Also noted:** sorting by Project still orders by real names (display-only masking). The `ImportRecordRow` "Imported <label>" text is unverified; item 8's sweep checks it.
- **Why:** neither gap breaks the build or exposes a real name. The drift is cosmetic and the skills fix is small.
- **Alternative not taken:** parking item 5.
- **Item:** 5 and 8
- **How to reverse:** n/a

## D10
- **Decision:** accepted item 6, even though the worker didn't run its tests red first. The session checked that the assertions are substantive (the sentinel is absent while on and present while off) before merging. Notifications are masked at the single `routeAgentEvent` choke point. Meetings and weather are masked in the Desk model and view layer, with the real lists kept so switching off needs no re-read. The "why no weather" line is ported only for the no-city case, since the Mac already shows a Desk-off row.
- **Why:** one choke point always uses the mask current when the event is raised.
- **Alternative not taken:** asking the worker to redo the red step. The assertions already discriminate.
- **Item:** 6
- **How to reverse:** n/a

## D11
- **Decision:** accepted item 7.
  - One `StreamerBanner(page:)` sits above the Settings detail and gives a per-page line for 10 pages.
  - The Streamer mode item lives in the shared menu groups, so it shows in every Sanduhr menu. While on, it is checked with the subtitle "Streamer mode on" rather than a separate status row.
  - A standalone eye-slash shows when there is no account chip.
  - The search entry is titled "Not covered", because "hide" outranked General's hourglass in a pinned test.
  - `smoke/scenarios/streamer.yaml` was skipped: the tool hook can't toggle it without new plumbing. A live flip with Settings, the Desk and the notch open is covered only by unit tests plus the views observing `StreamerMode`. That needs a hand check before release.
- **Why:** the menus share one group builder, so splitting it would fork the menu model.
- **Alternative not taken:** a per-page banner, which risked half-covered pages.
- **Item:** 7
- **How to reverse:** move `MenuCommand.streamer` out of `groups()`.
- **Gotcha:** the Usage banner says skills are codenamed, which was false after item 5. Item 8 masks skills to make it true.
