# Mac Desk Launcher — design

Mac only (`mac/`), roadmap Now 6. Ported from the Windows Launcher
(`2026-10-21-desk-launcher-design.md`, `windows-dotnet/src/Sanduhr.Core/Launcher*.cs`, read only) under the
2026-12-14 call **one format, two renderers**, and extended with sprite buttons. The shared-format additions
in §5 are handed to the Windows agent; nothing here edits `windows-dotnet/`.

## 1. Intent

The Dock already opens apps. The Mac Launcher is for what the Dock can't do: **oversized desktop buttons
that belong to the Desk's design**, with your own art, the Desk's font and ink, a glow, and the option to be
one of Sanduhr's sprite characters. A sprite button can come alive, roam the Desk, and, set on a game,
sprout legs and run from you while you're supposed to be coding. You can always catch it.

It also closes the last Desk gap in the shared format: the MCP stops refusing `launcher`, agent designs keep
their buttons, and the Dashboard look gets its launcher back.

## 2. Decided by the owner

- Targets are **apps and https links only**. No folders, documents, scripts or command lines.
- The point is the look: bigger than a Finder icon, styled with the Desk, not a second Dock.
- Buttons can be **sprite characters**, chosen per button.
- A per-button **Active** option makes the sprite roam the Desk.
- A sprite button can **run away while you code** ("because you need to code and not game").
- **It must stay catchable.** Running away is a joke and a speed bump, never a wall.
- Approach A: one spec, three parts, the shared format designed once up front.

## 3. Approaches

- **A, chosen.** One spec in three shippable parts (still Launcher, sprites, runs away), with every new
  shared-format field decided now so the Windows agent gets one handoff.
- **B.** Mac-only sprite buttons first, the format later. Faster to the fun part, but a Mac design with
  sprite buttons would be refused on Windows from day one, which breaks one format, two renderers.
- **C, dropped.** Only the companion doubles as a launcher button. Too small for "oversized icons".

## 4. The piece

- **One Launcher piece**, widget word `launcher` in `DeskArrangement`, holding 1 to 8 buttons in a row
  (default) or a column. Placed, sized (the shared 0.6 to 1.6 scale), hidden, put on a monitor and arranged
  like every other piece. No tilt and no style: a design that gives the launcher either is refused, as on
  Windows.
- **Oversized.** A button's image is **96 pt at scale 1** (58 to 154 pt across the scale range; the Finder's
  largest desktop icon is 128). Everything else in the slot is a share of the image size, taken from
  Windows' `LauncherLayout` (gap 0.28 of an image, label type 0.15/0.55 of an image with an 11 pt floor, a
  labelled slot 1.7 to 2.6 images wide, two label lines at most). "The same on both" means the same
  proportions and order, not the same points: Windows keys its size to the Desk's type size, the Mac to
  this base. *(My call: the 96 pt base.)*
- **Fits its monitor.** When the row (or column) is wider (taller) than the monitor's Desk area less the
  margins, every button shrinks by one factor until it fits, down to a 40 pt image; past that the row wraps
  into a second row (a column into a second column). The stored scale never changes, so the same design on a
  bigger screen draws bigger. Validators don't judge size. *(My call.)*
- **Unplaced by default.** Adding the first button while the piece is unplaced places it at the first free
  corner among bottom left, bottom right, top left, top right (else bottom left), and Settings says so:
  "Placed at bottom left. Move it under Where each piece sits." (Windows' rule and sentence.)
- **Always takes clicks**, like now playing, whatever "Clock and message take clicks" says. Each button is
  its own click area (a new `DeskElement.Kind.launcherButton`, key the button's index); the space between
  buttons passes clicks to the desktop. Hover glows, a click launches with a short press dip, a two-finger
  click opens the shared Desk menu with **Launcher Settings…** at that button.
- The Desk sits below windows, so a button works where the Desk is uncovered. Stated, not a bug.

### A button

- **Target**, exactly one kind:
  - **app**: a Mac app by **bundle identifier** (`com.google.Chrome`). The Mac's "only what you installed"
    rule: the id must resolve through Launch Services (`NSWorkspace.urlForApplication(withBundleIdentifier:)`)
    to an `.app` inside `/Applications`, `/System/Applications` or `~/Applications` (subfolders allowed). The
    picker offers only such apps, saving requires it to resolve now, and every click resolves it again and
    opens it with `NSWorkspace.openApplication(at:configuration:)`: no arguments, no documents, never a path
    a design or setting supplied. Chrome web apps installed to `~/Applications/Chrome Apps` count, so the
    626Labs Dashboard app works the way it does on Windows.
  - **link**: an absolute `https://` URL with a host, at most 2048 characters; the same rule Windows has and
    the Mac already ports (`DeskDesign` link check). Opened with `NSWorkspace.open`, in your browser.
- **Art**, in order of precedence: a **sprite** (an installed sprite pack's id), else a **picked image**,
  else the **app's own icon** (`NSWorkspace.icon(forFile:)`, drawn at the button's pixel size), else a link
  glyph for a link.
- **Picked image**: a PNG, at most 1 MB, decoded and re-encoded to a **512 px** square, stored as
  `~/Library/Application Support/Sanduhr/launcher/<sha256 hex>.png` (0600). The name follows Windows'
  `IsImageName` pattern (16 to 64 lowercase hex, `.png`), so a shared design names images the same way; the
  files themselves never travel. A design naming an image this Mac doesn't have draws the fallback art.
- **Label**: optional, at most 24 characters, control characters dropped, drawn under the art in the Desk
  font and ink. Off by default.
- **Glow**: optional `#rrggbb` hover halo, else the Desk ink.
- **Behavior** (needs a sprite; a button without one is always Still):
  - **Still**: the art, no motion. Default.
  - **Alive**: the sprite animates in its slot (§6).
  - **Active**: the sprite roams the Desk (§6).
- **Runs away while you code**: a switch, needs a sprite, works with Alive or Active (§7).

### A missing target

An app that no longer resolves, or an app button carrying only a Windows target (§5), draws **dimmed**; a
click opens Settings ▸ Launcher at that button instead of failing silently. A failed launch shows the
standard Sanduhr toast with the button's name. Launching never elevates and never waits.

## 5. The shared format

`desk_launcher` in Windows' `settings.json` and `launcher` in a design are one shape. Today a button is
`{kind, target, image, label, glow}` and Windows refuses any other member. The additions:

| Field | Value | Meaning |
|---|---|---|
| `mac_target` | a bundle identifier, or absent | The Mac's app for an `app` button. |
| `target` | an AUMID or path form (app), a URL (link) | Unchanged for links. **Optional for an `app` button that has a `mac_target`.** |
| `sprite` | an installed sprite pack id, or absent | Sprite art. |
| `behavior` | `still`, `alive`, `active`; absent is `still` | §6. |
| `runs_away` | `true`, or absent | §7. |
| `catch` | `1` to `5`; absent is `3` | Catch difficulty, §7. Refused without `runs_away`. |

Rules both renderers keep:

- An `app` button needs `target`, `mac_target` or both. Each renderer opens its own and draws the button
  **dimmed** when its own is missing, so one design carries a button for both machines.
- A `link` button never has `mac_target`.
- `behavior` other than `still`, and `runs_away`, are refused without `sprite`.
- A `sprite` id that isn't installed is not a refusal: the button draws its other art, and Settings says
  "Sprite not installed."
- Bundle id shape (the first gate; membership is the second): reverse-DNS, ASCII letters, digits, `-` and
  `.` only, at least two segments, no empty segment, at most 255 characters.

On the Mac, `settings.json` doesn't exist: the Launcher lives in the Desk suite as JSON under
`deskLauncher`, the same object as Windows' `desk_launcher`. Saved designs (`SavedDesigns.swift`) carry it
like every other field; when designs are pruned or deleted, images no remaining design and no current
button uses are deleted (Windows' `ImagesToDelete`).

**Until Windows accepts the new fields**, a design with them opens on Windows without its launcher, with
Windows' own reason. That's the handoff (§11); no Mac change waits on it.

## 6. Sprite buttons (part 2)

- **Shape of the work** *(my call)*: the companion's brain stays the companion's. Part 2 extracts the
  per-sprite drawing and walking (`CompanionLayerView`'s sheet code, one `CompanionRoamer` per sprite) into a
  small multi-sprite driver the companion and the launcher both use; it does not make the brain always-on.
- The sprite is drawn by the companion's renderer (`CompanionLayerView` and its sheet code), at the button's
  art size: the pack's `scale` is ignored and the frame is fitted to the slot.
- **Alive**: idle plays `sit`, or `nap` when the Mac has been idle 20 minutes (the shared `IdleClock`).
  Hover plays `cheer` once; a click plays `pop` (or `cheer`) as the app opens. The **mood follows the
  companion's mood** (`CompanionBrain`) while the companion is running, so a launcher looks worried near the
  limit; with the companion off, launcher sprites stay `content`. *(My call: no brain runs for the
  launcher alone.)* Triggers (`needs_you`, `job_passed`) are the companion's only.
- **Active**: the sprite walks the Desk edges with `CompanionPath` and `CompanionRoamer` (12 s walking, 8 s
  resting), on the monitor the Launcher piece is on, its slot left empty but reserved. Clicking it wherever
  it is launches. Each Active button starts at a different point of the route, so two don't walk in step.
  It walks **its own pack's `roam.edges`**; a pack with no roam edges can't be Active (Settings greys the
  choice: "This sprite doesn't walk."). Launcher sprites and the companion share the screen edges and may
  pass each other; nobody avoids anybody, and only launcher sprites take clicks (the companion's layer never
  does). **At most 3 Active buttons**; a fourth is saved as Active but behaves as Alive, and Settings says so
  ("Three can roam at once. This one stays home."). *(Builder's call: the cap, for clicks and CPU.)*
- **Click area of a moving sprite** comes from its layer's presentation position. Clicks and hover on a
  roaming sprite must be as reliable as on a still button: the moving frame refreshes the Desk's click areas
  at least every 100 ms while one moves, and only then.
- **Pauses** exactly when the companion's do (Desk covered, screens asleep, screen saver, session away).
  **Reduce Motion**: frame rate 1, no walk; an Active button stays in its slot as Alive.
- Nothing runs without a sprite button: no timer, layer or observer, the companion's rule.

## 7. Runs away while you code (part 3)

**The guard** is on while either is true, and lifts **10 minutes** after both go quiet:

- A **Claude Code turn is in progress** (the `UserPromptSubmit` hook seen and its `Stop` not yet, capped at
  30 minutes per turn) or one ended in the last 10 minutes. Source: the existing hook signals
  (`ClaudeCodeGlow`, `AgentTurns`).
- **Something waits on you**: a watcher in `waiting`, or a Claude Code session waiting (the `Notification`
  hook), each counted for at most 30 minutes after it started waiting, so a stale wait can't keep a button
  running forever. *(My call.)*

Without the Claude Code hooks the guard still runs on watchers. The switch stays on, and its caption adds
"Works best with the Claude Code hooks (Settings ▸ Claude Code)." while they aren't installed. *(My call.)*

The guard is one shared signal; **every runs-away button has its own chase** (its dodge count, tired timer
and calm-after-catch). The guard lifting ends every chase; the guard coming back starts each one fresh, with
dodges at 0, except a button still in its calm time. *(My call.)*

*(Builder's call, accepted by default: these two signals. Hours you set are out of scope.)*

**While the guard is on**, a runs-away button:

1. **Sprouts legs.** It plays `walk` and leaves its slot at its level's run speed, then keeps roaming the
   Desk edges, whatever its behavior. It never leaves the Desk.
2. **Dodges.** When the pointer comes within its level's reach, it hops along the route away from the
   pointer, its level's hop or to the route's end. After its level's dodges it's **tired**: it plays `nap`
   where it stands for its level's nap, and a click opens the app. Not caught in time, it gets up and the
   dodges start over.
3. **Caught** (opened): it stays home and calm for its level's calm time, even with the guard on.
4. **Guard lifts**: it walks back to its slot and resumes its behavior.

### Catch difficulty

Every chase number above is one **Catch difficulty** slider per button, five steps (Este's call: the
options become one slider). Step 3 is the default and is the chase as first designed.

| Step | Name | Dodges | Run speed | Reach | Hop | Nap (catch window) | Calm after a catch | Reduce Motion clicks |
|---|---|---|---|---|---|---|---|---|
| 1 | Pushover | 1 | 1.25x walk | 0.5 sprite | 1/8 screen | 120 s | 20 min | 2 |
| 2 | Easy | 2 | 1.5x | 0.75 | 1/6 | 90 s | 15 min | 2 |
| 3 | Fair | 3 | 2x | 1 | 1/4 | 60 s | 10 min | 2 |
| 4 | Slippery | 5 | 2.5x | 1.25 | 1/3 | 40 s | 7 min | 3 |
| 5 | Greased | 7 | 3x | 1.5 | 1/3 | 30 s | 5 min | 3 |

*(My call: the numbers and names; they're a table in one file, tuned by eye on the Mac.)*

The floor never moves: **every step is catchable.** Even Greased tires after a fixed number of dodges and
then naps where it can be clicked, so the worst case is seven hovers. The two-finger menu works throughout
and opens Settings at that button.

**With Reduce Motion on**, nothing runs, and only **while the guard is on**: the button stays home at half
opacity with a small running-shoe badge (a missing target is dimmed with no badge, so the two never look
alike). The first click shows "Ship first? Click again to open." under it for 5 seconds; clicking again in that
window opens it (twice more at steps 4 and 5, the line counting down). With the guard off it is an ordinary button. *(My call.)*

`state.yaml` gains `launcher: {buttons, roaming, guard}`: counts and on/off only, never a target or label.

## 8. Settings ▸ Desk ▸ Launcher

A new page in the Desktop group (anchor `desk-launcher`), searchable by "launcher", "button", "shortcut",
"app", "sprite".

- The button list: add, remove, reorder (drag, and Move up / Move down for the keyboard).
- **Add app…**: a searchable list of installed apps (the three roots, the app's icon and name).
- **Add link…**: an https URL and a label.
- Per button: **Change image…**, **Use the app's icon**, **Sprite** (a picker of installed sprite packs,
  with None), **Behavior** (Still, Alive, Active; disabled without a sprite), **Runs away while you code**
  (disabled without a sprite; caption: "While Claude Code works, it runs. Catch it to open it."),
  **Catch difficulty** (a five-step slider, Pushover to Greased, shown while Runs away is on; the step's
  name under it),
  **Label**, **Glow color**, and for an app button that carries only a Windows target, **Choose a Mac
  app…**.
- Row or column.
- **Streamer mode**: a link row shows scheme, host and an ellipsis while it's on (Windows'
  `StreamerLauncherTests` rule, through `StreamerMask`).
- Every control has an accessibility label.

## 9. Agents and designs

- `propose_desk` (Python MCP and `DeskDesign.swift`) **accepts `launcher`** and the `launcher` layout piece:
  remove both from `windowsOnlyFields` / `windowsOnlyPieces` and their Python twins. The MCP checks shape
  (§5, Windows' rules for the rest); the app checks app membership at preview, and the review lists a
  button whose app isn't installed as dimmed with "Not installed on this Mac". Claude can't supply an
  image: `image` must be a name `get_desk` returned.
- `get_desk` returns the launcher (orientation; per button kind, target, mac_target, image name, label,
  glow, sprite, behavior, runs_away) and a `sprite_packs` list of installed sprite packs (`id`, `name`),
  catalog ones included. The shared fixtures under `Tests/SanduhrTests/Fixtures/desk-designs/` gain
  launcher cases both validators judge alike.
- **Dashboard** gets its launcher back along the bottom, as on Windows, and meetings return to the place
  Windows' Dashboard gives them. An empty launcher hides with Windows' sentence "The Launcher needs
  buttons."
- A look's "untouched" judgement ignores the user's buttons, as on Windows.

## 10. Privacy, reset, cost

- **PRIVACY.md**: one row. The button list (bundle ids, https links, labels, sprite ids) in the Desk
  preferences and the images you picked in `…/Sanduhr/launcher/`. Nothing is sent; a link opens in your
  browser only when you click it. App icons come from the Mac itself. No new network destination.
- **Reset** removes the `deskLauncher` key and the `launcher/` folder.
- **Idle cost**: Still buttons draw once and cost nothing at rest. Sprite buttons use the companion's
  Core Animation path; measured with cputime deltas (the idle CPU method), three Active buttons plus the
  companion stay within the companion's own budget plus 50 percent.

## 11. Parts, release, handoff

1. **Still Launcher** — the piece, app and link targets, images, labels, glow, Settings, the full shared
   format parsed (sprite fields read and kept, drawn as Still), MCP and `get_desk`, saved designs, the
   Dashboard look, privacy, reset. Ships alone.
2. **Sprite buttons** — Alive and Active.
3. **Runs away** — the guard, the chase, Reduce Motion's version.

Each part is a minor with its What's New card. **Windows handoff** (filed for the Windows agent, not done
here): accept `mac_target`, `sprite`, `behavior`, `runs_away`, and the optional `target`; draw a Mac-only
app button dimmed; sprite buttons and running away as parity items when Windows chooses.

## 12. Testing

- **Core** (swift-testing): bundle id shape (good and hostile: paths, spaces, quotes, `..`, schemes, 256
  characters); membership against a fake Launch Services that resolves inside and outside the roots; link
  rules (reused); model parse and write round-trip, the 8-button cap, label and glow normalising; the shared
  format rules of §5; layout and hit-testing for row and column at both ends of the scale.
- **Guard and chase** as pure state machines with injected clocks: guard on and off at the 10-minute edge,
  the 30-minute caps; for every difficulty step, its dodges then tired, its nap then recovery, its calm after
  a catch, and Reduce Motion's clicks in 5 s; and the floor: at every step, a pointer that keeps following
  catches the button.
- **Shared fixtures**: the Python and Swift validators agree on every launcher case.
- **Smoke**: a scenario that adds an app and a link button, snaps `desk_frames`, and checks the click areas.
- **By eye** before release: an oversized button at 1.6 on a light and a dark wallpaper, a sprite button
  Alive and Active, a chase at Pushover, Fair and Greased with Claude Code working, the chase with Reduce Motion on.

## 13. Not in this design

Folders, documents, scripts and command lines; matching a Windows app to a Mac app by name; hours-based
guarding; more than one Launcher piece; per-button hotkeys; favicon fetching; Claude supplying images or
sprites; launcher sprites joining the companion's triggers.

## 14. Left to the builder

The exact Settings layout; how the app picker scans the three roots (and how often it refreshes); the hop
animation's curve; where the reserved slot of an Active button shows in Arrange; how part 1 stores sprite
fields it doesn't draw yet; file and type names.
