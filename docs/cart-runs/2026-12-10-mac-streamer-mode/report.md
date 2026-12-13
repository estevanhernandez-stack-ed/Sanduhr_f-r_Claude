# Run Report: mac-streamer-mode

8 merged, 0 held, 0 parked, 0 stopped.

## Ready to push
- **Integration branch:** `cart/mac-streamer-mode` (base `5cc397fa`, the plan commit on `feat/mac-streamer-mode`)
- **Commits:** 8 item commits plus their merges, and one session fix:
  - `4b9640fe` feat(mac): the codename book, ported from Windows
  - `66e825d6` feat(mac): the streamer mask and switch
  - `efda2adc` feat(mac): the statusline shows the account codename on stream
  - `c3db43eb` feat(mac): account labels become codenames on stream
  - `fd5e3401` feat(mac): Usage and Mods show codenames on stream
  - `e211fe99` feat(mac): notifications, watchers, meetings and weather on stream
  - `2754f243` feat(mac): Settings, Privacy and the streamer mode switches
  - `ee4efb6e` feat(mac): streamer mode reach test, Reset and docs
  - `3a68358d` docs(mac): streamer mode ships in 2.51.0, not 2.50.0
- **Checks:**
  - Each item was rerun by the session before its merge: `./test.sh`, `ruby smoke/selftest.rb`, `python3 -m pytest -q integrations/tests`.
  - On the integration branch at close:
    - 4245 tests in 450 suites passed.
    - selftest: 1116 checks passed.
    - 401 passed, 261 subtests passed.
    - `./build.sh --debug` built.
  - No vibe-test or vibe-sec gate ran. The reach test (`StreamerReachTests`) is this run's leak gate.

To push and open the PR:
```bash
git push -u origin cart/mac-streamer-mode
gh pr create --base main --head cart/mac-streamer-mode --title "feat(mac): streamer mode and codenames" --body-file <body>
```
Pushing waits for your say-so.

**Order matters:**
- PR #567 (2.50.0, Sanduhr Desk) should merge first. This branch does not contain it.
- Rebase on main after #567 merges. Expect a CHANGELOG conflict under `## Unreleased (mac)`, and reorder New before Fixes there.
- The version bump to 2.51.0 and the What's New card are still to do at ship time.

## Waiting on you
- **A live flip by hand** before release. Turn streamer mode on and off with Settings, the Desk and the notch open, and check every name flips at once. The smoke tool hook can't toggle it (D11), so unit tests and the views observing `StreamerMode` are the only cover.
- **Read the copy** on the Privacy page: the switch line, the 10-point "What streamer mode cannot hide" list and the per-page banners (D11). It ports Windows' wording, adapted for the Mac.

## Parked
None.

## Stopped
None.

## Decisions to skim
Full ledger: `decisions.md` (D1-D11); two summaries were logged to the dashboard.
- **D5:** one directory, one codename. A path shows its leaf's Project codename, and the Folder category keys only "Show the real name".
- **D7:** `streamer.json` is written only once streamer mode has been on and after the first seat sync, so the statusline is never blanked by an empty accounts map.
- **D8:** mask builders default to `.off` and real callers pass the shared mask. A caller test in item 8 enforces it.
- **D9:** known gap. Mods "Largest projects" uses Claude Code's encoded folder names, so a codename can differ from the same folder elsewhere. Documented in the README.
- **D10:** item 6 skipped red-first. The session checked its assertions discriminate on and off before merging.
- **D11:** the Streamer mode item sits in every Sanduhr menu, and there's no smoke scenario for streamer mode.
- **Session fix:** the docs said "Streamer mode (2.50.0)". Corrected to 2.51.0 in `3a68358d`.

## Left untouched
- `docs/cart-runs/2026-12-10-mac-streamer-mode/` (this run folder) is untracked in the builder tree. Commit it with the PR or keep it local.
