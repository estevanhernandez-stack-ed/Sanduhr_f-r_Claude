# Windows 5.0: the growth release

**Status:** shape approved by Este, 2026-11-17. Each part below gets its own spec and plan.
**Ships as:** 5.0.0.0, one Store submission and one GitHub release. 4.9.0.0 was the last 4.x; a 4.9.x patch stays possible.

## Goal

More users, from two groups in one release:

- **Any-agent users.** People who pace Codex, the Antigravity CLI, Claude Code or a mix, not only Claude subscribers.
- **Desktop customizers.** People who come for the Desk and may never sign in to an AI plan.

Each group gets a lead feature, and the trailer and Store listing carry both pitches.

## The five parts

| Part | Spec | What it is | Lead for |
|---|---|---|---|
| Agent notifications | spec 4 | Working, finished and waiting signals per agent, on the glow, the taskbar flash, a Desk card and a Windows toast | Any-agent users |
| Ready-made Desk looks | spec 5 | A gallery of complete designs applied in one click, plus a neon glow on the ink | Customizers |
| Cleanup and organization | spec 6 | Settings pages and names reorganized for a multi-agent app, and the three 4.9 smoke minors | Both |
| Arm64 | spec 7 | A second Store package, an arm64 GitHub installer with its own update feed, and a one-time notice for x64 installs on Arm PCs | Both |
| Trailer and listing | no spec, a release task | New trailer, new screenshots, a description that carries both pitches | Both |

## Decisions already made

- **Signals ship as they are readable, labelled per agent.** Finished and working for Claude Code, Codex and the Antigravity CLI. Waiting-on-you for Claude Code only: neither Codex nor the Antigravity CLI writes that state to disk on the machine checked (event names only, 2026-11-17). Limit alerts stay as they are. Settings says which agent supports which signal.
- **Four surfaces, each with its own switch.** The glow, the taskbar flash and the Desk watcher card extend from Claude Code to every agent. The Windows toast is new.
- **Codex's finished signal is exact.** Its rollouts mark every turn with `task_started` and `task_complete`. The Antigravity CLI's is inferred from the last step's status plus quiet time, so it is conservative.
- **A notification needs a live watcher.** The Vault's five-minute ingest is too slow.
- **Ready-made looks reuse the design format `propose_desk` writes,** and Put my Desk back is the undo.
- **The spectrum visualizer is a stretch.** It captures sound, so it would be opt-in and would change the privacy page and the reviewer letter. The neon glow has no privacy cost and is in.

## Order

Spec 4, spec 5, spec 6, then the trailer and listing once the features exist to film. Arm64 runs alongside from early on, because it touches only the build and release pipeline and is the part most likely to surprise.

## If scope threatens the release

Cut in this order: the spectrum visualizer, then arm64 to 5.1, then the neon glow.

## Out of 5.0

- A waiting signal for Codex (task filed, after 5.0).
- More sources (Cursor, the Gemini CLI, local models) and the Gemini meter.
- Rainmeter import.

## For the release paperwork

Carried here so they are not lost when the 5.0.0.0 reviewer letter, Store copy and hosted privacy text are
written (release-runbook Phases 2 and 7).

- **Reviewer letter: a trademark line for toasts and Desk cards (owner's decision, 2026-11-18).** A
  notification's title and a Desk card's title name Codex and Antigravity ("Codex finished",
  "Antigravity · project") where no notice can sit beside them. The letter states that these names are used
  nominatively to say which agent's turn ended, with the usual statement that "Codex" is a trademark of
  OpenAI and "Antigravity" is a trademark of Google LLC and that Sanduhr is not affiliated with either. The
  Notifications page itself carries all three notices.
- **Reviewer letter: the disclosure change from spec 4.** No new destination, capability or library. The
  Claude Code hook now writes one small file per event under `%USERPROFILE%\.sanduhr` naming the event, the
  folder and the session, which Sanduhr deletes as it reads; a Windows notification shows the agent, the
  project's name and how long the turn ran.
- **Hosted privacy page.** `docs/store/hub-privacy-5.0.0.md` holds spec 4's paragraph; each later 5.0 part
  adds its own. File the hub issue and check the page before the Store commit.
- **Ready-made looks and the glow (spec 5).** No new data, destination, capability or file: the looks are embedded, the wallpaper on
  a card stays in memory, the glow is two values inside `desk_ink`. Reviewer letter: nothing required. Store What's New: a line for
  the six looks and one for the neon glow. Trailer: flip through the looks in Settings ▸ Desk. The Mac's MCP refuses `glow` by design.
  Under the desktop icons the glow is one color (measured, 8.54 ms against an 8 ms budget). The setup window is capped at the
  screen's work area. One Settings guard moved: Tab reaches Pieces in 11 stops, was under 10; the owner confirms.
- **Settings for every agent (spec 6).** No new data, destination, capability or file. Reviewer letter: nothing required; screenshots
  show the new sidebar (Agents; Pacing & usage). Store copy: the listing rewrite says "Usage", never "Claude Usage", and names the
  Agents group. Hosted privacy page: ask the hub for "Settings ▸ Usage" wherever it says "Settings ▸ Claude Usage" for Windows, and
  "Settings ▸ Sources" for "Settings ▸ Usage ▸ Sources". Trailer: the sidebar reads top to bottom as agents, pacing, widget, desktop.
- **Arm64 (spec 7).** Reviewer letter: one sentence that the submission carries an x64 and an arm64
  package with the same features and the same capabilities. Store Listing Console:
  `apps/sanduhr/config.toml` lists both package files under `packages`. Partner Center: both packages
  go into the Packages page of the one submission. What's New: a line that Sanduhr is now native on
  Arm PCs. The Windows download links (`INSTALL.md`, `docs/index.html`) move from `releases?q=v4` to
  `releases?q=v5` before the tag; the release workflow refuses the tag until they do. Run the Arm
  check on the draft before publishing (release-runbook Phase 6). In that same change, add the small
  print "Arm PC? Take the win-arm64 installer on the same page." under the Windows download button in
  docs/index.html. The rehearsal in the arm64 plan's Task 12, the gate before the 5.0 tag, ran
  on 2026-11-20 and passed (run 44725897790): the first run of the Arm check's `draft` job, of the
  workflow token reading a draft, and of an x64 package packed on an x64 PC installing on Arm. Rehearse
  again before the tag if the Arm check workflow, the release-asset check or the build scripts change
  after that date. The 5.0 release notes name both
  installers at the top, because the notice lands people on a release list and never names the file.

## Open

- The restart-to-update check on a real Store install, which decides whether the 0x80073D02 known issue leaves the 5.0 notes.
