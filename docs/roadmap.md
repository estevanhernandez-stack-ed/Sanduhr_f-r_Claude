# Sanduhr Desk for Mac: roadmap

Drafted 2026-12-13, after Mac 2.51.0 (streamer mode). Sources: a cross-pollination sweep of the
dashboard decision log (both Sanduhr projects and the sibling repos that cite Sanduhr), the open
issues, `docs/BACKLOG.md`, and the code under `mac/`. Sizes are rough: S is a day or less, M a
slice or two of a Cart run, L a run of its own. It replaces the Mac parity plan, written against
Windows 3.4 and retired with this file (in git history before 2026-12-13).

The Mac now matches Windows on the usage core, Codex and Antigravity limits, streamer mode, the
ready-made looks, drawers and setup. What it lacks is the trust surface Windows built in 4.0, and
the Desk design format both apps share but read differently.

## Now

The trust page first: it is what a new user reads, and it carries tests that stop a regression.

1. **What leaves this Mac** (M). Shipped in 2.52.0. A list on the Privacy page of every outbound host and what it
   carries, with a `// network:` marker on each call site and a reach test that fails when a call
   has no marker or the list misses one. A port of Windows 4.0 (Settings v2 slice 6,
   `NetworkDisclosureTests`); the Mac already has the same shape in `StreamerReachTests`. Another
   estate app was held on exactly this drift and calls it the Sanduhr pattern.
2. **What Claude can change** (S to M). Shipped in 2.52.0. The same page lists every write path an agent has
   (`propose_desk`, `propose_theme`, `propose_widget`, `propose_mod`, `propose_desk_messages`,
   `propose_now_playing_looks`, `propose_config`, `propose_install`), what each touches and how it
   is undone. Ships in the same minor as item 1.
3. **Settings regrouped as Windows 5.0 groups them** (S to M). The Agents and Pacing & usage
   groups, as the Windows multi-agent spec asks the Mac to match when it gains them (it has). Fix
   PRIVACY.md's "Claude Usage (item 48)" paragraph in the same change.
4. **Ink words in `propose_desk`** (M). Accept `auto`, `light`, `dark` and `theme` instead of
   refusing them, resolving `auto` against the wallpaper brightness the Mac already reads
   (DeskLookFit). Today a design an agent writes for both apps is refused on the Mac, and the
   Dashboard look had to be bent around it.
5. **Saved designs** (M). Up to 10 named Desk designs with pinning, beside Put my Desk back, as
   in the Windows 5.0 looks spec. The Mac keeps one snapshot, so a person cannot keep two custom
   Desks.

The pin chip and the notarize retry rode 2.52.0 with items 1 and 2.

## Next

- **The Launcher piece** (L). The biggest remaining Desk gap: the MCP refuses `launcher`, agent
  designs lose it, and the Dashboard look was adapted around it. Wait for the call below.
- **Desk follows the widget theme** (M). Windows has Follow the widget theme and theme colors for
  the message; the Mac only has the reverse (Match Desk). Port it, or record that the split is on
  purpose.
- **Codex waiting on you** (S per app). Build it once with the Windows agent: whichever Codex log
  marker it finds, the Mac reads the same files.
- **Setup at 640 pt** (S). Check the setup window by eye on a short screen; port Windows 5.0's
  scrolling choices if Continue falls off it.
- **Settings an agent can reach** (M). A vibe-access pass over Mac Settings so every control has a
  name and a value in the accessibility tree. Streamer verification already leaned on that tree
  because OCR of the Desk's handwriting is thin; smoke checks get cheaper with it.
- **Lock screen helper on Intel and macOS 15 (#356)** (S). Ask the testers forum for an Intel
  Mac on macOS 15 rather than waiting on the old Mac.

## Later

- **Set up your Desk with Claude** (L, BACKLOG #8). The design session as an interview that ends
  with the person's own widget or mod.
- **Looks that bring their own wallpaper** (M). With the wallpaper under its control a look can
  skip the plate fallback the brightness fit needs. Pairs with the Windows task.
- **Sanduhr as a Code-Wrap source** (M). The vault and `get_usage_history` hold token days that
  predate transcripts. Check what Code-Wrap reads first.
- **Streamer mode's known gaps** (S to M, mostly upstream): the Mods project-name drift from lossy
  folder encoding, installed skill files in Mods, and the statusline preview's cwd.
- **Localization** (L). Neither app has string catalogs, and the localization tool has no SwiftUI
  adapter yet.

## Handed to the Windows agent

- **Contrast floor:** the Mac's fit enforces 3:1; Windows' Ice stop `#3a63e0` reaches 2.89:1 on
  near-black. The Mac floor should win.
- **Unreadable codename book:** the Mac moves it aside to `.bad` and fails closed; pin the same on
  Windows.
- **Save this Desk:** Windows has no manual save; the Mac added a Save this Desk button in Settings, Desk,
  Designs. Decide whether Windows follows.

## Not doing

- A Velopack-style release-count tripwire in `mac-release.yml`: it would only fire after 90 Mac
  releases in a row.
- An ICS URL field for meetings: meetings stay on EventKit unless Windows parity asks for it.

## The open call

The Launcher, the ink words and the follow-direction split are one question: is the Desk a single
product with one design format and two renderers, or two products that share looks? The first
means the Mac accepts every field a Windows design carries and draws its nearest equivalent; the
second keeps refusing with a reason. Recommendation: one format, two renderers, because agents
already write designs for both apps and every refusal is a design lost on one of them.
