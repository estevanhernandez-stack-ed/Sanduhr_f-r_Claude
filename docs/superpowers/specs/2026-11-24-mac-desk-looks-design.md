# Ready-made Desk looks and the neon glow, Mac: design (2.49.0)

**Status:** approved by the owner, 2026-11-24, after a builder check. Mac only.
**Builds on:** the Mac Desk design format (`mac/Sources/Sanduhr/Desk/DeskDesign.swift`, `DeskDesignApply.swift`),
the fold (2.37.0), and Windows 5.0's design `2026-11-20-desk-looks-design.md` (on the #532 branch), which this
adapts rather than ports.
**Decisions:** dashboard `vtRiryLpG1Iwb0bUaCAZ` (do it, design before #532 merges), `dQ7UCAS4OuzxqkfSHu1i`
(five Mac looks), `HY4yuhXG91z1cpExloUi` (fit by wallpaper brightness, glow in this release).

## 1. Intent

Someone who installs Sanduhr for the desktop judges the Desk in the first minute. Today a new Mac Desk is the
default layout in one ink, and a complete look only arrives if the user designs one with an AI chat. 2.49.0
gives them five complete looks made for the Mac, applied in one click from Settings or from setup and undone
by Put my Desk back, plus a neon glow on the Desk's ink.

Success: a new user has a Desk worth a screenshot in under a minute, and the looks show off what only the Mac
Desk does (the fold).

## 2. Decided by the owner

- **Made for the Mac, using the fold.** Not the Windows six. (2026-11-24)
- **Five looks, as auditioned on the owner's Desk through `propose_desk`:** Fold, Terminal, Editorial, Marquee,
  Quiet corner. "All five ship."
- **Approach B:** the looks fit themselves to the wallpaper by reading its brightness; the cards show the real
  wallpaper. Not the `auto` and `light` ink words, and no change to what `propose_desk` judges.
- **The glow ships in this release** (the architect's recommendation, taken with "b"; the owner can still defer
  it, which would only remove section 7 and Marquee's `glow: true`).

Called by the architect and stated to the owner without objection:

- One click applies, with no review bar: these looks are ours, not an agent's.
- Flipping through looks keeps the snapshot from before the first one, so Put my Desk back returns the user's
  own Desk.
- A look leaves the user's content alone: message lines, the weather place and nickname, now playing looks and
  each piece's display.
- The gallery is a Looks section in Settings plus "Start with a look" in setup.

## 3. A look

### What it is

A look is a name, a blurb, a design in exactly the format `propose_desk` accepts, and two Mac-only extras:

```json
{
  "id": "terminal",
  "name": "Terminal",
  "blurb": "One green column, leaning.",
  "font_fallback": "",
  "light_ink": "#0b5d2a",
  "design": { "font": "Menlo", "ink": "#7cfc9a", "plate": false, "shadow": true, "glow": false, "layout": { } }
}
```

- `design` parses with `DeskDesign.parse` unchanged (plus the new `glow`, section 7). A test parses every look
  through it, so any look can be auditioned with `propose_desk` as is.
- `font_fallback` is used when the design's font is missing; `""` is the system font. All five fonts ship with
  macOS 14, the app's floor, so the fallback is a belt, not a plan.
- `light_ink` is the ink the look uses on a wallpaper too light for its own ink (section 4). One `#rrggbb` or a
  gradient, like `ink`.
- Where the five live (Swift literals or bundled JSON) is the builder's call. The package's only resource today
  is test `Fixtures`; a literal avoids a new resource rule.

**Must carry:** `layout` naming every piece the Mac draws (`message`, `clock`, `claude`, `meters`, `nowPlaying`,
`telemetry`, `weather`, `watchers`, `meetings`, `companion`), each shown with anchor, size and tilt (and style
where the piece takes one) or hidden; `font`, `ink`, `plate`, `shadow`, `glow`.
**Must not carry:** `name` or `note` inside the design, `weather` (the nickname is the user's), `monitor` on any
piece (each piece stays on the display the user put it on), `source` on any piece (Claude, Codex or Combined is
the user's).

A test holds both lists for every look.

**The message's color follows the look** (owner, 2026-11-24): applying a look writes `messageColor` (Desk suite) to
the fitted ink, so the message matches the look as it did in every audition. The message's font
(`messageFont`), its glow switch and the notch text color stay the user's (architect's call: the auditions
showed the notch following too, but the notch is its own surface).

### The five

As auditioned 2026-11-24 (request ids in the session; the owner saw each one on the real Desk). Pieces not
listed are hidden. The Mac stacks pieces at one anchor in its fixed piece order, not the file's order.

| Look | Font | Ink | Light ink (architect's call) | Plate | Shadow | Glow | Layout |
|---|---|---|---|---|---|---|---|
| Fold | Avenir Next Condensed | `#ff4fd8`, `#7b5cff`, `#33e0ff` | `#9b1f86`, `#3b2a9e`, `#0b6f8a` | off | on | off | `ml` at tilt −16: message 1.0, clock 1.4, meetings 0.9. `mr` at tilt 16: meters 1.1 ring, claude 1.0 slim, nowPlaying 0.9 |
| Terminal | Menlo | `#7cfc9a` | `#0b5d2a` | off | on | off | `tl` at tilt −6: message 0.9, clock 1.2, claude 1.0 slim, meters 1.0 ticks, telemetry 0.9 ticks, nowPlaying 0.9, meetings 0.9 |
| Editorial | Didot | `#f4ecd8` | `#2b2620` | off | on | off | upright. `tl`: clock 1.6. `tc`: message 1.1. `bl`: claude 0.9 slim, meetings 0.9, nowPlaying 0.9 |
| Marquee | DIN Condensed | `#ffb347`, `#ffd08a` | `#8a4b00`, `#a8650f` | off | off | 0.6 | upright. `tc`: message 1.0, clock 1.6. `bc`: nowPlaying 1.0, claude 0.9 slim, meetings 0.9 |
| Quiet corner | Avenir Next | `#eef2f7` | `#1e2530` | off | on | off | upright. `bl`: message, clock, claude slim, nowPlaying, meetings, all 0.8 |

Marquee was auditioned with the shadow, because the Mac had no glow; it ships with the glow and no shadow.
Sizes multiply the user's own clock and message size settings (`timeSize`, `messageSize`), which a look leaves
alone, as the auditions did. A Desk with very large settings may crowd a 1.6 clock; that is accepted, and the
user's sizes stay theirs (architect's call).
Tuning sizes after a look lands is fine; the tests pin the rules above, not these numbers.

## 4. Fitting a look to the wallpaper

A pure function, `DeskLookFit.fit(look, wallpaper:, fonts:) -> (design, notes)`, runs before a card is drawn and
before a look is applied.

**The wallpaper reading.** For each display a shown stack sits on: `NSWorkspace.shared.desktopImageURL(for:)`,
decoded once at a small size (about 48 by 30 pixels; the builder's call), held in memory, never written. For each
anchor, the mean relative luminance (WCAG) of the third-by-third cell of the picture that anchor sits in.

What gets read (architect's calls, checked on this Mac 2026-11-24):
- A `.madesktop` (macOS's own dynamic and aerial wallpapers in `/System/Library/Desktop Pictures`) is a plist; read
  the picture at its `thumbnailPath`.
- A multi-image HEIC: the primary image, whatever `NSImage`/ImageIO decodes by default. No time-of-day selection.
- A picture under `~/Desktop`, `~/Documents`, `~/Downloads` or iCloud Drive is **not read**, without trying, because
  reading it can raise a macOS folder-access prompt, and a prompt in the first minute is worse than a gray card.
  `~/Pictures` and the system folders raise none.
- A folder rotation between pictures, a missing file or any decode failure: no reading for that display.

**The steps, per look, judged on every shown stack:**

1. **Font.** Missing: take `font_fallback`. Note: "Uses <font> on this Mac."
2. **As designed.** Every ink color reaches 3:1 against its stack's cell: keep it.
3. **Light ink.** Otherwise, if `light_ink` reaches 3:1 on every stack: use it. Note: "Uses its dark ink on your
   wallpaper."
4. **Plate.** Otherwise: the designed ink with the plate on. Note: "Uses its plate on your wallpaper." The soft
   plate (black at 30%) does not guarantee 3:1 on a mid-grey picture; this is the best the look can do, and
   it is still the user's Desk to change.
5. **No reading:** as designed, no note.

The check is one look-wide choice, not per stack: a look keeps one ink, on its pieces and its message alike, and
the message's stack is judged like any other. A gradient is judged by its worst color.

`DeskLookFit` lives with the Desk code, not the MCP: an agent's `propose_desk` is still not judged against the
wallpaper.

## 5. Applying a look

`DeskLooks.apply(id:)`, beside the design handoff's Apply:

1. Reset running: nothing. An unknown id: "That look is gone." The Desk being arranged: "Finish arranging the
   Desk first." A pending agent design under review is dismissed.
2. Fit the look.
3. The Desk already is that fit: "<name> is your Desk already." (switching the Desk on if it was off, and saying
   so).
4. **The snapshot.** Unless the current Desk is an untouched look, record the before snapshot as today
   (`DeskDesignApply.recordBefore`), named for the look. If it is an untouched look, keep the existing snapshot
   and **add** to it any key this apply changes that the snapshot does not hold yet, with its current value
   (which is still the user's, since no look changed it). Without this, Fold then Marquee would leave Marquee's
   glow behind after Put my Desk back.
5. Write the fitted design through `DeskDesignApply.write`, the layout replaced whole in the look's pieces, each
   keeping its current display and source, and `messageColor` set to the fitted ink. `messageColor` is a snapshot
   key like the others, so Put my Desk back returns the user's message color.
6. Switch the Desk on if it was off (`deskEnabled`, and setup's "A nicer desktop").
7. Answer "<name> is on your Desk." plus " The Desk was switched on." when step 6 did something.

**Untouched look**: the current layout (anchors, sizes, tilts, styles, hidden), shadow and glow equal the look's;
its font is the look's font or fallback; its ink is the look's `ink` or `light_ink`, and `messageColor` equals that
ink; the plate is either. Display and source never count.

### Agent designs: Apply matches the preview

Found in the auditions (dashboard `kdG9Ms8yXE7D3UQpoDob`): a `propose_desk` preview paints the message and the
notch text in the design's ink (`DeskInkPreview`), but Apply writes only `inkColor`. Fixed in this release
(owner's yes): a design carrying `ink` writes `messageColor` on Apply as well, inside the same snapshot, and a Desk
design's preview stops recoloring the notch text (architect's call, matching the looks; a widget proposal's
preview keeps recoloring it as today). The changes lines gain "Message color: … to …".

**Put my Desk back** works as today and gains the glow keys in its known-key list. Its caption, when the snapshot
came from a look: "Put back your Desk from before <first look>." The snapshot records that it came from a look
(a `from: "look"` field), so the agent-design caption is unchanged.

## 6. The gallery

### Settings

A **Looks** section at the top of Settings, Desk Layout, above the agent design and Put my Desk back sections it
sits beside today. (Desk Layout is where Put my Desk back already lives, and a look is mostly an arrangement.)

- Five cards in a wrapping grid, then a status line for the last answer (spoken by VoiceOver).
- **A card**: a crop of the user's wallpaper for the main display, with the look's name in its fitted font and
  ink (and plate and glow when it has them) standing where the look puts its clock, and the piece map in that ink,
  drawn by the existing `DeskLayoutMap` code. Under it, the blurb and at most one fit note. The look that is the
  Desk now carries "On your Desk" and a check mark.
- No readable wallpaper: the card's top is a flat dark gray.
- **Cards are buttons.** Tab and arrows move focus; Return, Space, a click or VoiceOver's press applies. Accessible
  label: "<name> look. <blurb> <note>", plus "On your Desk." on the current one.
- Settings search finds the section under "looks", "presets", "styles" and "gallery" (`SettingsIndex`).

### Setup

Under "A nicer desktop", beside "Design it with an AI chat": **Start with a look**, the five cards small (name over
the wallpaper crop) in one sideways-scrolling row, since the setup window is a fixed 480 points wide.

- Enabled only while "A nicer desktop" is on. A click marks a card; clicking it again clears it.
- Nothing changes until Continue. Continue with a look marked applies it after the Desk is switched on.

## 7. The neon glow

### The design field

A new top-level field, `glow`: `false` off; `true` on at the strength already set; a number from 0.2 to 1.0, on at
that strength.

- `glow` on with `shadow: true` in the same design is refused, naming both fields.
- Merging: turning the glow on turns the shadow off; `shadow: true` turns the glow off.
- Changes lines, the state export, `get_desk`, the Python MCP's `DESIGN_FIELDS` and `propose_desk` schema
  (`mac/integrations/sanduhr_mcp.py`), and `SetupPrompt`'s design fields all learn it. Today's refusal text
  "the Mac Desk has no glow piece" refers to the Windows glow *piece* (`windowsOnlyPieces`) and stays.
- Stored in the Desk suite beside `inkShadow`: `inkGlow` (bool, off when absent) and `inkGlowStrength` (default
  0.6). Both join `DeskLook.keys`, `changedKeys` and Put my Desk back.

### Drawing

In the one place every piece takes its ink, the `DeskInk` modifier (`DeskView.swift`): behind the inked content, a
copy of it blurred, so a gradient glows as its gradient.

- Strength maps to a blur radius of 6 to 22 points and an opacity of 0.45 to 0.9.
- What glows: everything `deskInk` covers (text, meters, slim bars, rings, ticks). The message keeps its own glow
  path (`DeskMessageLine`, its fixed pair of shadows), forced on: while Neon glow is on, the message glows as if
  `messageGlow` were on, and Desk Message's glow switch shows on and disabled, with "Covered by Neon glow."
  `messageGlow` itself is never written, so the user's value returns when Neon glow goes off, and it stays out of
  the snapshot. The message's glow ignores the strength slider. A `{noglow}` line still wins.
- Not: the companion, drawers, the notch, the Claude Code glow.
- The glow must not be clipped by a piece's window or frame; growing the padding by radius plus 4 while it is on is
  the Windows answer, and the builder checks the Mac's frames (`DeskWindowPlan`, `DeskFrames`, the click
  layer's hit areas, which must not grow with it).
- With the plate on, the glow sits between the plate and the ink. OLED care dims and drifts it with its piece.
  The glow never counts toward the contrast check.

### Cost

The Desk is always on screen, and its clock redraws at least every minute. Measure as the idle CPU work did: cputime
deltas of the app over 60 seconds with the Desk shown, glow off, then on at 1.0 on Marquee. **Budget: the glow adds
no more than 0.3 percentage points.** This is measured once, during the build, on the owner's Mac. It is not a
runtime probe. Over budget, after flattening the glow layer (`drawingGroup` or a layer-backed blur) so it stops
re-rendering, the release ships the glow as a one-color shadow at depth zero in the ink's middle color, and the
result goes in the run's decisions. No per-Mac switching and no Settings line.

### Settings

Desk Look, Colors: **Neon glow**, a switch beside "Drop shadow under the text"; turning one on turns the other off.
**Glow strength**, a slider shown while the glow is on, with a percentage as its accessibility value.

## 8. Rows

- `mac/Info.plist` 2.49.0, build 72. A What's New card, id `desk-looks`, destination Settings, Desk Layout, with its
  `WhatsNewTests` lines.
- CHANGELOG `## Unreleased (mac)`. README's Desk section. `docs/PRIVACY.md`: one sentence, the wallpaper is read
  in memory to fit looks and draw their cards, and nothing is stored or sent.
- A smoke section: each look applied over a dark and a light wallpaper, flipping through all five then Put my Desk
  back, the glow at both ends of the slider, setup with a look picked. Debug hooks: `look <id>` applies a look,
  and `state.yaml` reports the glow and whether the Desk is an untouched look.

## 9. Testing

- Every look: parses through `DeskDesign.parse`; carries the must fields and none of the must-nots; names every
  Mac piece; its fonts exist on this Mac (or are the system font).
- `DeskLookFit` over fixture wallpaper readings (dark, light, mid-gray, one light cell under one stack, two
  displays of opposite brightness, no reading): each step occurs somewhere; notes match; Editorial on white takes
  its light ink; a gradient is judged by its worst color.
- Applying, with a fake store: A then B then C then Put my Desk back returns the original Desk exactly, the glow
  included; a second press says the Desk is already as it was; a look the user then changed is snapshotted like
  any Desk; the Desk is switched on when it was off; display and source survive; an agent design after a look
  records a fresh snapshot.
- Untouched: each fit step still counts; a moved piece, a size, a tilt, another ink or font each make it differ;
  a changed source or display does not.
- An agent design with `ink`: Apply writes `messageColor` too, Put my Desk back restores it, the changes lines name
  it, and its preview leaves the notch text alone.
- `glow`: each form, out of range and wrong types refused, with `shadow: true` refused, merge both ways, changes
  lines, the state export; the same in pytest for the Python MCP.
- The gallery: five buttons with their labels, focus without applying, the current look marked; setup applies only
  on Continue and is disabled with "A nicer desktop" off.
- By hand: each look on the owner's Desk over a dark and a light wallpaper; the glow cost measurement.

## 10. Not in this release

- The `auto`, `light`, `dark` and `theme` ink words, and judging an agent's design against the wallpaper (approach C).
- An agent listing or applying built-in looks through the MCP.
- Wallpapers inside looks, the user's own looks in the gallery, sharing looks.
- Choosing the order of pieces within an anchor.
- A pulsing glow, a glow per piece, a glow color apart from the ink, and the spectrum visualizer (#314 item 3).
- Hover preview on the cards.

## 11. Left to the builder

Where the look data lives; the wallpaper decode size; how the glow avoids clipping in the Mac's frames; the card
sizes and grid; the exact debug hook spellings. Anything else that changes what the user sees comes back to the
owner.
