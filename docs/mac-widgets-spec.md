# Widgets and the Desk on the Mac (parity with Windows 3.8 and 3.9)

Spec, 2026-10-27, revised the same day with the owner's calls (end of this file). Dashboard task: "Mac:
parity with Windows 3.8 (widgets, companion, propose_widget, Desk upgrades)". Windows references:
`docs/widgets-3.8-spec.md` and `docs/ci-watchers-3.9-spec.md`, as built in `windows-dotnet/` (read
it, never edit it). BACKLOG #8 is the direction.

## Where the Mac starts

- **The catalog is live.** `626Labs-LLC/sanduhr-widgets` v1.0.0 is a signed `catalog.json` with four
  packs:
  - `hourglass`: a sprite with four stages.
  - `oled-neon`: a theme.
  - `oled-neon-palettes` and `oled-neon-effects`.
  It is signed with ECDSA P-256 and Key A, which Windows pins in `WidgetCatalog.PinnedKeys`. Every
  pack's `sanduhr_min` is `3.8.0`, a Windows version number (section 1).
- **Mac theme packs drop in.** `ThemeLint.colorFields` matches the catalog's theme fields one for one.
- **Sanduhr Time writes its day files on the Mac too:** `~/.sanduhr/time/days/*.json` (from the VS
  Code extension).
- **What the Mac has to build on:**
  - the Desk piece system: `DeskView.Widget` (`clock`, `claude`, `meters`, `nowPlaying`, `watchers`,
    `meetings`, `message`), `DeskPiece` and `DeskArrangement`'s `widget:anchor[:scale]` words;
  - the Claude handoff pattern: request and result files in `~/Library/Application Support/Sanduhr`,
    `HandoffWatch`, a banner to review, and an off-by-default direct switch;
  - `CCLogReader`'s activity days;
  - watchers and alerts, and `UsageMath.paceInfo`;
  - the idle-CPU rule: Core Animation layers, not redraw loops (`BreathLayerView`);
  - the bundled fonts and their process registration (`BundledFonts`).
- **What it doesn't have:**
  - a pack validator in Swift, P-256 signature checks (CryptoKit is only used for SHA-256 today) and
    a stored-zip reader;
  - OLED care;
  - `get_desk` and `propose_desk` (the Mac MCP has only the message tools);
  - a system piece and a weather piece;
  - level bars: the Mac's now-playing line has a position bar only;
  - any Docker reader.

## Scope

Five releases, each shippable on its own. Nothing from Windows 3.8 or 3.9 is left out; 2.39.0
is the Mac's own addition (sections 18 and 19).

| Release | What | Windows ref |
|---|---|---|
| **2.35.0: the catalog, the companion and OLED care** | Settings ▸ Widgets, the signed catalog, install, update and uninstall, the `companion` Desk piece, theme and palette packs joining the Mac's lists, effects packs listed only (as on Windows). OLED care for the whole Desk and the widget. | 3.8 spec A, 3.7 OLED care |
| **2.36.0: Claude-made widgets and your own art** | `propose_widget` in the Mac MCP, the review banner with a live Desk preview, made-here packs, and "Use my own art…". | 3.8 spec B and C |
| **2.37.0: the Desk, shaped by hand or by Claude** | `get_desk` and `propose_desk` in the Mac MCP, the fold (a per-stack slant), meter styles (bar, slim, ring, ticks), and font packs. | 3.8 E to G, #314, #336 |
| **2.38.0: new pieces** | The system piece (CPU, RAM, disk), the weather piece with its nickname, and CI watchers from local runners. | 3.6 system and weather, 3.8 G, 3.9 |
| **2.39.0: sprites from your own art** | "New sprite from an image…": a PNG sheet, a cell size, cells tagged to actions, a pack made here. Claude can propose the motion for it (which cells walk, the frame rate, moods to actions) from the sheet's size alone, never its pixels. Live now-playing bars from the playing app's audio, opt-in (section 14). | Mac first; Windows parity handed over; bars are 3.8 G parity |

Out of scope: pushing anything to the catalog from the app, and the Rainmeter spike (a report on
Windows skins, not a feature).

---

## Release 2.35.0

## 1. Trust: the same rules as Windows, in Swift

- **Catalog signature.** `CryptoKit.P256.Signing.PublicKey(derRepresentation:)` from the pinned
  SubjectPublicKeyInfo (Key A, the same bytes as Windows; a list, so `.sig2` rotation works), and
  `ECDSASignature(rawRepresentation:)` for the 64-byte P1363 signature.
  - The signature is verified before `catalog.json` is parsed.
  - Rollback: a `generated_at` older than the newest one seen is refused.
  - Limits: catalog 1 MB, signature 1 KB, at most 1000 packs.
  - The catalog parser is as strict as Windows': entry keys exactly `id, kind, name, sanduhr_min,
    sha256, size, url, version`.
- **`sanduhr_min` is a pack-format level, not the Mac's version.** The catalog numbers it in Windows
  versions (`3.8.0`), and Windows' parser refuses any extra entry key, so the catalog can't carry a
  Mac field without breaking every Windows 3.8 install. The Mac therefore compares `sanduhr_min`
  with `PackFormat.supported`, a constant in Windows numbering (`"3.8.0"` in 2.35.0), never with
  `CFBundleShortVersionString`. A pack that needs a newer format shows "Needs a newer Sanduhr" and
  doesn't install. The constant moves only when the Mac gains a newer format's features, with a test
  that pins it. Same `MeetsMinimum` rule: a minimum that isn't MAJOR.MINOR.PATCH is never met.
- **Downloads.**
  - Only `https://github.com/626Labs-LLC/sanduhr-widgets/releases/latest/download/` for the catalog
    and its signatures.
  - Pack URLs must start with `.../releases/download/`.
  - Redirects are followed by hand: at most 5, https only, and only to `github.com`,
    `objects.githubusercontent.com` and `release-assets.githubusercontent.com`.
  - An ephemeral `URLSession` with no cookies and the user agent `Sanduhr`.
  - Timeouts: 20 s for small files, 90 s for zips.
  - A zip is capped at its catalog `size`, then its SHA-256 is compared in constant time.
- **Zip.** A port of `WidgetZip`: stored entries only, never inflated.
  - Refused: compressed or encrypted entries, data descriptors, ZIP64, symlinks, directories,
    unsafe, non-ASCII or case-colliding names.
  - The local and central headers must agree, and the CRC must check.
  - Limits: 67 entries, 5 MB per entry, 10 MB total.
- **One validator, ported to Swift, one fixture corpus.**
  - **The MCP (Python)** vendors `sanduhr-widgets/tools/validate.py` unchanged, with its version
    pinned in a header comment.
  - **The app** gets `PackValidator.swift`, a port of the same rules (Windows' `PackValidator.cs` is
    the line-by-line guide). The app never runs Python.
    - Messages are byte-equal, so every side reports the same reasons.
    - Covered: the manifest, files, banned extensions and magic bytes, LICENSE, PNG (full chunk,
      CRC and IDAT checks via the Compression framework's zlib), sprite v1/v2, pixel sheets,
      palettes, effects, themes (through the existing `ThemeLint`), fonts (for 2.37.0, ported now so
      parity is whole), and the trademark rule.
  - **Fixtures:**
    - Copy `tools/fixtures` (8 good, 42 bad, plus the 4 real packs) and `python-expected.tsv` into
      `mac/Tests/SanduhrTests/fixtures/widget-packs/`, as Windows did.
    - A Swift test asserts parity with the expected file.
    - A Python test runs the vendored `validate.py` on the same fixtures.
  - The app validates on every install, and again after "Use my own art…".
- **The MCP stays network-free and propose-only.** Validation is pure. Downloads and installs
  happen only in the app.

## 2. Packs on disk

- **Location:** `~/Library/Application Support/Sanduhr/widgets/<id>/`, plus `widgets/widgets.json`:
  `{schema_version: 1, catalog_generated_at, packs: [{id, version, source: catalog|claude|local,
  installed_at, enabled}]}`, the same shape as Windows'.
- **Install:** unpack into `widgets/.staging/<id>/`, validate, rasterize pixel sheets into
  `.raster/<sheet>.png` with Core Graphics, then rename into place. An id keeps its source.
- **Uninstall** removes the folder and its row.
- **Reset Sanduhr…** gets a `Widgets` part of its own, next to Themes, shown as its own checkbox.
- `ResetGate` blocks writes after a reset, as it does for every writer.

## 3. Settings ▸ Widgets

A new page in the Desktop group, after Lock Screen.
- **The catalog**, shown with Install or Update. It's fetched only when the page opens or on
  "Check the catalog again"; nothing polls. A failure is one quiet line.
- **Installed widgets:** kind, version and source ("from the catalog" or "made here"), with
  Uninstall.
- **Companion** picker: one companion at a time. With no pick, the first installed sprite by id.
- **Let it roam**, on by default.
- **Pack themes** join the Themes strip.
- **Pack palettes** join `MessagePalette.all`, so the message editor's and now-playing's gradient
  lists gain them, named as in the pack.
- **Effects packs** are listed as installed only, with the note "Effects packs don't draw yet", as
  on Windows.

## 4. The companion piece

**Placement.** A new Desk piece, `companion`, added the usual way:
- `DeskLayout.widgets`, `DeskView.Widget` and `DeskPiece`;
- default anchor `bc`, its scale from the layout word;
- the Settings preview, the debug snapshot and tests.
It isn't hit-testable.

**Render.**
- A `CALayer` whose `contents` is the stage's sheet (`magnificationFilter = .nearest`).
- Frames are stepped by a discrete `CAKeyframeAnimation` on `contentsRect` at the sprite's fps, so
  the render server animates it and the app's CPU stays out of the loop. This follows the
  `BreathLayerView` pattern.
- Bottom-centre anchoring, cell size × pack scale × piece scale.

**Pausing.**
- It pauses (`speed = 0`) whenever `MessageMotion.paused` holds: screensaver, sleep, session or
  occlusion.
- Reduce Motion (`NSWorkspace.accessibilityDisplayShouldReduceMotion`) means no roaming and 1 fps.

**Roam.**
- Walks the pack's edges of the Desk's screen: out and back along the bottom, hopping between the
  side edges when the pack has no bottom edge.
- 12 s walking, 8 s resting.
- It holds still while asleep (exhausted) and while a trigger plays.
- The motion is a `CABasicAnimation` on `position` inside the Desk window. No extra window.
- OLED care's drift and dim apply to it (section 5).

**Growth.** Piecewise linear through (0, 0), (3, 0.10), (10, 0.35), (30, 0.75), (60, 1) coding
days. This is Windows' `CompanionGrowth` curve, pinned by tests.
- The days come from `~/.sanduhr/time/days/*.json` when it's present; otherwise from the dates of
  Claude Code activity in `CCLogReader`.
- `widgets/companion.json` keeps the highest growth reached, so it never goes backwards.
- It's re-read once an hour.
- Never from tokens.

**Mood**, from the active account's limits, as Windows' `CompanionMoods`:

| Mood | When |
|---|---|
| exhausted | any limit at 100% or more |
| worried | weekly at 85% or more, or 5 or more points ahead of pace (`paceInfo`) |
| focused | within 5 points of pace |
| content | otherwise, and when signed out |
| celebrate | for 10 minutes after a weekly limit, or one that was at 100%, resets |

**Triggers:**

| Trigger | Fires when |
|---|---|
| needs_you | a watcher goes to `waiting` |
| job_passed | a watcher goes to `passed` |
| near_limit | a limit crosses the Alerts line or 100% upward (`AlertSettings`) |
| idle | no input for 20 minutes |

**Idle, shared with OLED care.** One `IdleClock` reads
`CGEventSource.secondsSinceLastEventType(.combinedSessionState, ...)` (it needs no permission and
learns only how long ago, never what), every 5 s and only while the Desk is showing.

**Demo mode** shows the hourglass at a fixed stage with sample moods. It never reads real growth.

**Debug state.** `state.yaml` gains `companion: {pack, stage, mood, roaming}` (ids and enums only).

## 5. OLED care

A port of Windows' `OledCare` (3.7.0): Settings ▸ Desk, **OLED care**, off by default (`deskOledCare`).
The caption is Windows': "For OLED screens: the Desk drifts a few pixels every few minutes, dims
when you're away, and never holds pure white." macOS can't reliably tell an OLED panel either, so it
stays a switch.
- **Drift.** `OledDrift`'s figure-eight: 16 points, `x = 6 sin(kπ/8)`, `y = 6 sin(kπ/4)`, rounded,
  one step every 3 minutes, a 48-minute loop that averages to the anchor. The Desk moves each
  piece's layer by the offset (in points; Windows' pixels at 1×), never re-lays it out, and the
  clamp keeps it clear of the menu bar, the notch and the Dock (`DockClearance`). A piece already
  outside that area is never pulled in. The companion and the lock screen line drift with it; the
  notch island doesn't, since it sits on a black notch.
- **Dim.** After 5 minutes without input (the shared `IdleClock`), the Desk and the widget dim, easing
  in; the first input wakes them. Windows' `OledIdle` thresholds and edges, pinned by tests.
- **No pure white.** `DeskInk.capWhite`: with OLED care on, the Desk ink, message gradients and
  now-playing ink are capped at Windows' off-white.
- A one-step move every 3 minutes is a single implicit layer animation: no timer runs between steps.

---

## Release 2.36.0

## 6. Claude-made widgets

**`propose_widget` in `mac/integrations/sanduhr_mcp.py`**, with the same input schema and guide
text as Windows' `ToolCatalog.cs` `propose_widget`:
- `kind`: sprite, palette or effects. A theme redirects to `propose_theme`; fonts are refused.
- `pack` fields: the id is namespaced `my-`; default license CC0-1.0 and default version 1.0.0.
  `sanduhr_min` is written by Sanduhr as Windows' `WidgetProposal.SanduhrMin` (`3.8.0`), the
  pack-format level of section 1, so a pack made on either platform installs on both.
- The tool runs the vendored `validate.py` plus the trademark rule, and returns `rejected` with
  reasons before writing anything. Otherwise it writes `widget-request.json` atomically
  (`{schema_version, id, requested_at, pack_id, note?, files: {path: text}}`, at most 4 MB) and polls
  `widget-result.json` the way the other proposals do (`queued` when the app doesn't answer).

**The app** takes the request through `HandoffWatch`, re-validates it in Swift, and holds it in
memory only (a newer one replaces it; requests older than 600 s are dropped).
- It posts the existing suggestion notification and shows a **WidgetSuggestionBanner** in Settings
  ▸ Widgets. The banner has:
  - the name, Claude's note, "What this widget is", the files and their license, and "made here,
    on this Mac only";
  - for a sprite, **Make it the companion**;
  - **Preview on the Desk**, which puts the sprite in as the companion temporarily, or the palette
    as the Desk ink;
  - **Apply** and **Dismiss**.
- Result statuses: `previewing`, `applied` (with `companion`), and `rejected` (reasons `dismissed`,
  `replaced`, `busy`, `install_failed`, `not_ready`).
- **No direct switch covers widgets.** A new pack always waits for Apply.

## 7. Your own art

On a made-here sprite, **Use my own art…** opens an `NSOpenPanel` for one PNG per stage.
- It's checked with the pack image rules: PNG signature and chunks, at most 2 MB and 4096 px, an
  exact multiple of the cell, and cells for every frame used.
- The PNG is copied to `art/<stage>.png`, the patch version is bumped, the whole pack is
  re-validated, and it's reinstalled as `local`.
- A user's PNG is never sent anywhere.

---

## Release 2.37.0

## 8. `get_desk` and `propose_desk`

The Mac MCP gains Windows' two Desk tools, same names, schemas and guide text, so one prompt works
on both platforms. They're the base the fold, meter styles and the weather nickname ride on.
- **`get_desk`** reads the Desk's layout words, ink, which pieces show, and (as each lands) tilts,
  styles and the weather nickname, plus `limits` (`piece_style`, tilt range). It reads the settings
  file the app already exports; no new file.
- **`propose_desk`** takes a design and writes `desk-request.json`; the app reviews it in a banner
  on Settings ▸ Desk with a live preview on the Desk, Apply and Dismiss, through `HandoffWatch`, as
  the message proposals do. Same result statuses. The existing off-by-default direct switch for
  Claude's suggestions does **not** cover a whole-Desk design; it always waits for Apply.
- Fields Windows has that the Mac lacks (the system and weather pieces until 2.38.0) are refused
  with a reason, never dropped silently.

## 9. The fold

Windows' #314, affine only: `tilt`, whole degrees from -20 to 20, is the slant of a piece's
**stack**, so the pieces at one anchor share one slant.
- The layout word grows a fourth field, `widget:anchor:scale:tilt` (`clock:ml:1:-18`), written only
  when not 0, so every older layout reads and writes unchanged and a 2.36 build reads the scale and
  ignores the tilt. `DeskArrangement` parses and writes it with Windows' rules: a piece that joins a
  stack takes its slant, one alone keeps its own, and a design that gives two pieces of one stack
  different tilts is refused.
- Drawn with a `CGAffineTransform` shear on the stack's container layer (negative rises to the
  right), plate included. Arrange Desk hit-tests, outlines and drags the slanted quad
  (`DeskHitTest` gains the quad math). Perspective stays out.
- Settings ▸ Desk: a Slant stepper per stack; `propose_desk` takes `tilt`.

## 10. Meter styles

Windows' #336: a per-piece `style` on `claude` and `meters` (and `system` from 2.38.0): `bar` (the
default, drawn exactly as today), `slim` (label and value on one line over a thin bar, about half
the height; the Claude line becomes two short rows), `ring` (small 270-degree arc gauges with the
value inside and a short name in the open bottom, side by side) and `ticks` (ten cells, unlit ones a
faint outline, the OLED-friendly one).
- A Claude limit keeps its pace mark in every style; slim, ring and ticks leave out the reset line.
- The layout word's fifth field, `widget:anchor:scale:tilt:style` (`meters:tr:1:0:ring`), written
  only when not `bar`, with the scale and tilt holding their places.
- A style is the piece's own (the tilt stays the stack's). Nothing animates. Settings ▸ Desk gets a
  Style picker under each of those pieces' places; `propose_desk` refuses a style on any other piece
  or an unknown word.
- Which source a usage piece draws (2.46, agent sources item 8): a `src=` field on `claude` and `meters`,
  `combined` (default), `claude` or `codex`, written wherever after the other fields and before `@display`
  (`meters:tr:1:0:ring:src=codex@all`) and never for Combined, so every older word reads and writes as it
  did. Settings ▸ Desk and Arrange offer Shows only while Codex is on; `propose_desk` takes `source` on those
  two pieces and `get_desk` reports it with `limits.piece_source`. With one source on every piece draws as before.

## 11. Font packs

The validator already checks them (section 1): `.ttf`/`.otf` only, 1 to 4 files, 5 MB each, no
`.ttc`, OFL-1.1 or Apache-2.0, magic bytes.
- An installed font pack's faces are registered with `CTFontManagerRegisterFontsForURL(..., .process)`,
  the way `BundledFonts` registers EsteFont: this app only, never the system, gone when the pack is
  uninstalled. They join the font pickers (the message editor, the Desk ink font, the widget font).
- A face CoreText refuses to register is reported on the pack's row and the pack stays installed
  but unused.
- Claude can't propose fonts, as on Windows. The catalog has none today, so the live check uses a
  fixture pack.

---

## Release 2.38.0

## 12. The system piece

Windows' system readings as a Desk piece, `system`: CPU, memory and disk, every 5 s and only while
the Desk shows.
- CPU from `host_processor_info` tick deltas, memory from `host_statistics64` (used against
  physical), disk from the boot volume's `volumeAvailableCapacityForImportantUsage`.
- Meter styles apply. Read locally, never sent or stored.

## 13. The weather piece and its nickname

Windows' Settings ▸ Weather and Desk piece, with the #315 nickname.
- **Settings ▸ Weather:** type a city; Look up sends that name, and only that, to
  `geocoding-api.open-meteo.com`. The chosen place's latitude and longitude go to
  `api.open-meteo.com` for the forecast every 30 minutes while the piece is placed; stale after 3
  hours. No Location Services, no account, no key. The user agent is `Sanduhr`.
- **"Show it as"**: a nickname up to 24 characters, written only when set, shown instead of the
  place's name; the search and the forecast never see it. `propose_desk` takes `weather {nickname}`
  (`""` goes back to the place's name) and `get_desk` reports it.
- Two new outbound hosts, both in PRIVACY in this release.

## 14. Livelier now-playing bars

Windows draws the bars from the playing app's peak meter, an audio level only. The Mac has no
public per-app level that doesn't involve capture: the route macOS offers is a Core Audio process
tap (macOS 14.2+), which hands the app the audio itself and asks for the System Audio Recording
permission. The spike (`docs/spikes/2026-10-30-audio-tap-bars.md`) confirmed it: no per-app level exists without the tap, and a denied
tap returns silence with no error. **Decided 2026-10-30: the tap ships in 2.39.0, opt-in** (settled
call 6). It was left out of 2.38.0.
- **First, see the prompt.** A throwaway dev build turns the switch on once on a live Mac to record the
  prompt's exact text and the System Settings label; the PRIVACY and Settings copy are written from that.
- **The switch:** its own, off by default, under Now playing, with a one-line note that turning it on asks
  for System Audio Recording. Turning it on is the only moment a prompt can appear; off ends the tap at once.
- **The tap:** `CATapDescription` on the playing app's process only (from `NowPlayingInfo.pid`, re-tapped
  when it changes), in a private aggregate device, unmuted; one peak per callback into memory; nothing
  kept, written or sent. Torn down on pause, on switch off and while the Desk is hidden.
- **Denied:** the position bar stays, and the row shows "Allow in System Settings" when the player is
  producing output (`kAudioProcessPropertyIsRunningOutput`) but every buffer is zero for a few seconds.
  Never re-prompted; no private TCC calls.
- **Motion:** Windows' `AudioBars` and `AudioBarMotion` as built: attack, decay, a peak cap that holds 9
  frames and then falls faster, "Gradient bars" (`nowPlaying.barsGradient`, off), and calm bars with Reduce
  Motion. Bars are a `CAReplicatorLayer` driven by the level, still at idle, so the idle rule holds.
- `NSAudioCaptureUsageDescription` joins `mac/Info.plist` (the owner's file). Bars that move without a real
  level are not built.

## 15. CI watchers from local runners

Windows 3.9's rule, unchanged: **list and logs, never inspect.** Watcher cards for every job a
GitHub Actions runner container on this Mac runs.
- Docker's local socket (`~/.docker/run/docker.sock`, then `/var/run/docker.sock`), over a small
  HTTP/1.1 client on a Unix socket (`NWConnection`). Exactly two requests, built from a two-value
  enum: `GET /containers/json` and `GET /containers/{id}/logs?follow=1&stdout=1&stderr=1&timestamps=1&tail=200`.
  The id must match `^[0-9a-f]{64}$` or the request isn't built. No redirects, a 10 s limit on the
  headers. Never inspect (its response holds the runner's registration token), never write, start,
  stop or exec.
- Which containers count, the log grammar (`Running job:`, `Job … completed with result:`,
  `Listening for Jobs`) and the multiplexed frame decoder are ports of `RunnerLog` and
  `DockerLogFrames`, tested on Windows' captured fixtures.
- Cards land in the Mac's existing watchers piece, and the companion's triggers see them.
- **A structural boundary test,** like `DockerPipeBoundaryTests`: the socket path appears in one file
  only, and that file's only request call takes the enum.
- Off by default, behind the same switch name as Windows.

---

## Release 2.39.0

Added 2026-10-28 by the owner after the 2.36.0 own-art check.

## 18. A new sprite from your own art

Today **Use my own art…** only swaps the sheets of a sprite that already exists. 2.39.0 makes one
from nothing.
- Settings ▸ Widgets ▸ **New sprite from an image…**: an `NSOpenPanel` for one PNG, checked with
  the pack image rules of section 7 (PNG signature and chunks, at most 2 MB and 4096 px).
- The user sets the cell size (8 to 64 px on a side; the sheet must be a whole number of cells),
  sees the cells as a grid, and tags cells to actions: `walk` (two or more, in order), `sit`, `nap`,
  `cheer` and `worry`. An untagged action falls back to `sit`. A name, and optionally a scale.
- Sanduhr writes `pack.json` (id `my-<slug>`, license CC0-1.0, version 1.0.0, `sanduhr_min`
  3.8.0), `sprite.json` (the animations, moods and triggers mapped from the tags the way the
  hourglass maps them) and `art/sprite.png`, validates the whole pack (strict), and installs it as
  `local`. It is the same install path as own art; nothing new is written outside the pack's folder.
- One stage only in 2.39.0. Art per growth stage stays on the backlog (#9).
- **Making the sheet is the user's business.** A user may draw it by hand or agree with Claude, in
  any tool, to turn their own art into a sheet. That happens outside Sanduhr; Sanduhr only reads the
  finished PNG the user picks. Sanduhr itself never sends the image anywhere and never shows it to
  Claude.

## 19. Claude maps the motion, never sees the art

`propose_sprite_motion` in the Mac MCP, beside `propose_widget`:
- Input: the id of an installed made-here sprite, and `sprite.json` fields only: `animations`
  (cell indices), `fps`, `scale`, `moods`, `triggers`, `roam`. No image, no pixels.
- What Claude may know about the art: `get_widgets` (or a field on an existing read tool) reports
  for each made-here sprite its frame size and cell count, never the image.
- The server checks the fields with the validator against that cell count and hands them over in a
  request file like `widget-request.json`. The app shows the review banner with **Preview on the
  Desk** (the sprite with the proposed motion, in memory) and **Apply**, which rewrites
  `sprite.json`, bumps the patch version and reinstalls. Same statuses and limits as section 6.
- The image boundary holds: Claude never supplies or reads an image (BACKLOG #8 gap 3).

## Release 2.42.0

Added 2026-11-06. Issue #408, the Mac half; Windows shipped its half in #437 and #440 (4.7.0). The
building blocks exist and the Windows behaviour is the reference, so this is an entry point plus
glue, and the sentences.

## 20. Install a widget pack from a file

A pack made outside Sanduhr (SpriteForge's companion export, the logo script, a zip packed by hand)
passes `validate.py --strict` today and still has no way in: zips come only from the catalog, own
art only swaps the sheets of a pack already installed, and `propose_widget` refuses PNG sheets by
design.

- Settings ▸ Widgets ▸ **Install widget from file…**, beside **New sprite from an image…**: an
  `NSOpenPanel` for one `.zip`. The file is read once, with the catalog download's byte cap, and
  nothing else on disk is touched.
- **Read** with `WidgetZip.read`, so the catalog's limits apply unchanged: paths, sizes, file
  count, no links. A zip it refuses installs nothing; the status line carries its sentence.
- **Version** before validation: `WidgetCatalog.meetsMinimum(manifest.sanduhrMin)` with the
  catalog's own sentence, "<Name> needs a newer Sanduhr (it asks for widget format <v>)."
- **Validate** with `PackValidator.validate(files, folderName: manifest.id, strict: true)`. On
  failure the status line shows the validator's sentences (the first three, then "and N more") and
  nothing is written.
- **Install** with `WidgetStore.install(files, manifest, source: .local, replaceMadeHere: true)`.
  The pack lists as made here, with Uninstall and Use my own art like any local pack. Installing the
  same id again updates it (the store swaps same-source installs atomically). A catalog pack of the
  same id is never replaced: the store's refusal sentence shows and nothing changes. Settled by the
  Windows half; no suffixed ids.
- **A sprite becomes the companion** (parity with #440). Only the companion choice is written,
  through `CompanionSettings`; the layout is left alone. The line says where it went:
  - "<Name> is on your Desk now. It came from your file and stays on this Mac."
  - Desk off: "<Name> is your companion now. Turn the Desk on in Settings, Desk to see it."
  - Companion piece hidden: "<Name> is your companion now. It is hidden; tick Companion in
    Settings, Desk to show it."
  A palette or effects pack leaves the companion as it was: "<Name> is installed from your file. It
  stays on this Mac." An update says "updated" in place of "installed".
- The status line is `WidgetsModel.fileInstallStatus`, beside `ownArtStatus`, cleared when the
  panel opens; the sheet never blocks on a sentence.
- Streamer mode (2.51.0) is the Mac counterpart of the #440 name mask: a pack made on this Mac reads as its AddOn codename in the status line while it is on (see mac/README.md, Streamer mode).
- **Privacy.** Sanduhr reads only the file you pick, copies the pack into `widgets/<id>/`, sends
  nothing anywhere, and never shows the file to Claude. PRIVACY.md's Mac paragraph (the one that
  starts "On the Mac from 2.36.0") gains the sentence, and the On the Mac table's own-art row gains
  the zip. The seat report and `get_widgets` show the pack as `local`, as they do own art.
- **Not in 2.42.0:** drag and drop onto the Widgets page (#408 calls it nice to have), anything in
  the catalog, the Windows half.

Tests (`WidgetFileInstallTests`; the zips are built in the test the way `WidgetZipTests` builds
its `ZipSpec`s, from the `WidgetPackFixtures` good and bad packs):
- a good pack installs, lists as made here with source `local`, and its files match the zip;
- a bad pack (missing `LICENSE`, a blocked word in the name, a sheet over 4096 px) installs
  nothing and the status line carries the validator's sentence;
- the same id installed twice ends as one pack with the second zip's files;
- a zip whose id matches an installed catalog pack is refused and the catalog pack is unchanged;
- a `sanduhr_min` above the supported format is refused before validation;
- a sprite pack becomes the companion and a palette does not, with the three Desk states' lines;
- a zip `WidgetZip` refuses (a link, an oversize entry) installs nothing.

Release: `mac/Info.plist` 2.42.0, build 57. A What's New card (`version: "2.42.0"`, id
`widget-from-file`, destination `.widgets`) with its `WhatsNewTests` lines. CHANGELOG under
`## Unreleased (mac)` ▸ New. Smoke section 75 with a scenario that installs the reference pack
from a zip and checks the Desk. Done when a SpriteForge export that passes `validate.py --strict`
installs on the Mac and walks on the Desk.

## Release 2.43.0

Added 2026-11-11. BACKLOG #9, the three sprite follow-ups, Mac first (Windows has none of them).
Every rule below keeps the image boundary of sections 18 and 19: the art is read on the Mac, never
sent anywhere, never shown to Claude. Built by the run in `docs/cart-runs/2026-11-11-sprites-2-43/`.

## 21. Export a pack

A pack made here can only leave the Mac by hand today (copying `widgets/<id>/` and zipping it).

- Settings ▸ Widgets, an installed row whose source is `local` (made here, own art, installed from a
  file) gains **Export…**. A catalog pack never shows it: its zip is the catalog's.
- **Export…** opens an `NSSavePanel` named `<id>-<version>.zip`. Sanduhr reads the pack's files
  from `WidgetStore`, validates them strict (`PackValidator.validate(files, folderName: id,
  strict: true)`) and writes the zip only when they pass. A pack that fails says why with the
  validator's sentences (the first three, then "and N more") and writes nothing.
- The zip is `WidgetZip.write`: stored entries, CRC-32, the paths sorted, a fixed DOS date, no
  directories and no extra fields, so the same pack always makes the same bytes. It refuses what
  `WidgetZip.read` would refuse. Every zip it writes installs through **Install widget from file…**
  (section 20) as the same pack.
- Status line `WidgetsModel.exportStatus`: "<Name> is exported to <file name>." or the refusal.
  Cleared when the panel opens.
- **Privacy.** Sanduhr writes only where you save. Nothing is uploaded, submitted or shown to
  Claude; carrying the zip to Windows or the catalog is yours (spec Scope).

Tests (`WidgetExportTests`): write then read returns the same files for both `fromUser` values; two
writes are byte-identical; `unzip -t` accepts the output; a made-here sprite exports and installs in
a fresh store with byte-identical files; a catalog pack is not exportable; a pack edited on disk
into failing validation is refused and nothing is written.

## 22. Import an animated GIF

- **New sprite from an image…** (section 18) accepts `.gif` beside `.png`. A GIF is read once with
  `CGImageSource`, which returns every frame already composited at the full canvas with its
  disposal applied; each frame as returned is one cell, laid out row-major, 16 across
  (`PixelSheet.layout`), into one PNG sheet in memory. The sheet must meet the pack image rules (`WidgetOwnArt.imageSize`).
- The tagging sheet opens with the cell set to the frame size, walk tagged with every frame in order,
  sit with frame 1. The user changes the tags as for a PNG.
- **fps** is the median frame delay (`kCGImagePropertyGIFUnclampedDelayTime`, else
  `kCGImagePropertyGIFDelayTime`; a delay of 0 counts as 0.1 s) as frames per second, rounded and
  held in 1...24. It goes into `sprite.json`; a PNG keeps 8. `WidgetNewSprite.Input` gains an
  optional `fps`.
- Refusals, one sentence each, nothing made:
  - "That GIF has one frame. A sprite needs two or more to walk."
  - "That GIF's frames are WxH. A sprite's cells are 8 to 64 pixels on a side."
  - "That GIF has N frames. A sprite takes at most 256."
  - the 2 MB and 4096 px sentences of `imageSize` for the made sheet;
  - "That file isn't a GIF Sanduhr can read." when ImageIO can't.

Tests (`SpriteFramesTests`): GIFs written in the test with `CGImageDestination`, frames of distinct
colours and delays: the sheet's cells hold the frames in order; the fps rule including 0 delays;
each refusal; a pack made from a GIF validates strict.

## 23. Import an Aseprite sheet

- **New sprite from an image…** accepts `.json`: the data Aseprite writes beside a sheet with
  `File ▸ Export Sprite Sheet`, JSON Data, as a hash or an array. Native `.aseprite` files are not
  read.
- The sheet is the PNG `meta.image` names, read only from the folder the JSON is in: a plain file
  name (no `/`, no `..`), a regular file, not a link. Nothing else is read.
- Every frame must be one cell of one uniform grid: the same `w` and `h`, at `x` and `y` multiples of
  them, not `rotated`, not `trimmed`. Each frame becomes its row-major cell index; frames in the
  order the JSON lists them (array order, or the hash's keys in file order).
- `meta.frameTags` named after an action (walk, sit, nap, cheer, worry; any case) pre-fill that tag
  with the frames `from` to `to`: `forward` as is, `reverse` backwards, `pingpong` forward then back
  without repeating the ends, `pingpong_reverse` the same from the end. Other tags are listed under
  the grid as "Not used: <names>." With no action tags, walk is every frame and sit frame 1, as for a
  GIF.
- **fps** from the frames' median `duration` (ms), the GIF rule.
- Refusals: "That isn't an Aseprite sheet's JSON.", "The frames aren't one grid of same-size cells.
  Export with Trim and Rotate off.", "The sheet <name> isn't next to the JSON.", "The sheet's name
  has a folder in it. Sanduhr reads only a sheet beside the JSON.", and the image rules.

Tests (`AsepriteSheetTests`, JSON and PNG built in the test): hash and array forms; each direction;
durations to fps; untagged; a trimmed and a non-grid export refused; a `meta.image` with a path or a
link refused; a made pack validates strict.

## 24. Own art, a column per stage

- **Use my own art…** on a sprite with two or more stages opens a sheet with one column per stage in
  growth order: the stage name, "From N% growth" (`min_growth`), the current sheet's first cell, a
  **Choose…** button, and after a pick the new sheet's first cell or the check's sentence
  (`WidgetOwnArt.checkImage`).
- **Apply** runs `WidgetOwnArt.apply` once with every column picked: one patch bump, one reinstall.
  Unpicked stages keep their sheets. A column whose pick failed blocks Apply until it is picked again
  or cleared. **Cancel** changes nothing.
- A one-stage sprite keeps today's single panel.
- `OwnArtStagesModel` holds the columns and picks, so tests drive it without a panel.

Tests (`OwnArtStagesTests`): columns follow `min_growth`; a bad pick shows its sentence and blocks
only Apply; two of three stages picked changes exactly those sheets with one patch bump; a
one-stage sprite skips the sheet.

Release: `mac/Info.plist` 2.43.0, build 63. A What's New card (`version: "2.43.0"`, id
`sprites-in-and-out`, destination `.widgets`) with its `WhatsNewTests` lines. CHANGELOG under
`## Unreleased (mac)` ▸ New. PRIVACY.md's Mac paragraph names GIF and Aseprite files and Export.
Smoke section 77. Done when a GIF and an Aseprite export each become a sprite that walks on the
Desk, and its exported zip installs back as the same pack.

---

## 16. Privacy, docs and release (every release)

- **`docs/PRIVACY.md`, Mac section, in the same release as the thing it describes:**
  - **2.35.0:** the catalog host and its three redirect hosts, only when Settings ▸ Widgets opens or
    on Install or Update; no account, cookie or identifier, user agent `Sanduhr`. The widgets folder,
    `widgets.json` and `companion.json`; the companion's reads of Sanduhr Time day files and Claude
    Code activity dates (dates only); the idle check (seconds since input, never what). OLED care's
    preference.
  - **2.36.0:** the widget handoff files; a user's own art stays on the Mac.
  - **2.37.0:** the Desk handoff files; font packs registered for this app only.
  - **2.39.0:** the new-sprite panel and `art/sprite.png`; the motion handoff files and that Claude
    sees only a sprite's frame size and cell count; the bars' audio tap (one app's output, a peak in
    memory, nothing kept or sent, the permission and how to revoke it).
  - **2.38.0:** the system readings (local only); the two Open-Meteo hosts and exactly what each
    sees; the Docker socket and its two requests.
  - The hub's privacy page gets the same rows (hub issue) before each release.
- **Docs:** `mac/README.md` sections per feature; `docs/mac-smoke-test.md` sections for each.
- **Release:** each release gets its What's New card(s) and CHANGELOG, as usual.
- **The ship check:** every new file, preference, host and helper has its PRIVACY paragraph in the
  same release, and a new host also updates "Privacy in one paragraph" in `docs/setup-guide.md`. This is the 2.33.0 lesson.

## 17. Order of work (2.35.0)

1. The fixture corpus and `PackValidator.swift`, to byte-equal parity. This is the largest item.
2. `WidgetZip` (stored-only reader), `WidgetCatalog` (signature, rollback, `PackFormat`, limits),
   the download client with the redirect rules, and the Core Graphics pixel-sheet rasterizer.
3. `WidgetStore` (staging, install, uninstall, `widgets.json`, Reset part) and Settings ▸ Widgets.
4. `IdleClock` and OLED care (drift, dim, white cap).
5. The `companion` piece: render, roam, growth, mood, triggers, demo and debug state.
6. Pack themes and palettes join their lists. Effects are listed only.
7. PRIVACY, README, smoke tests, What's New cards, CHANGELOG.

Items 1, 2 and 4's pure rules are testable on their own, so they suit an unattended run. Items 3, 4's
drawing and 5 need live checks on the Desk.

## Settled (owner, 2026-10-27)

1. **Everything in.** Windows' 3.8 and 3.9 extras, font packs and OLED care join the plan, as four
   releases instead of three. Own art folds into 2.36.0.
2. **The validator is ported to Swift.** The app never runs Python; the MCP vendors `validate.py`.
3. **Reset** gets a Widgets checkbox of its own.
4. **`sanduhr_min`** stays the shared, Windows-numbered pack-format level (section 1).
5. **OLED care** ships in 2.35.0 with the companion.
6. **Bars: spike first, then 2.39.0 opt-in.** The spike confirmed a Core Audio process tap needs the
   System Audio Recording permission. The owner chose (2026-10-30) to ship it in 2.39.0 behind its own
   off-by-default switch, after the prompt is seen once on a live Mac; 2.38.0 keeps the position bar.
7. **CI watchers (2.38.0): built for parity, last in the release.**
8. **Own sprite art (2026-10-28).** A new sprite from the user's own sheet and Claude-proposed motion
   go in as 2.39.0 (sections 18 and 19). GIF and Aseprite import, art per growth stage and pack export
   are on the backlog (#9). A user agreeing with Claude to make a sheet from their own art is fine:
   that is separate from Sanduhr, which only uses the finished sheet.
