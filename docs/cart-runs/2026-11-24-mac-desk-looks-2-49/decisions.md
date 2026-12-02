# Decisions: mac-desk-looks-2-49

## D1
- **Decision:** The run's base is `docs/mac-desk-looks-design` at `6eab0ecf` (spec and plan on top of `main` `16df3f9c`),
  so the eventual PR carries the design, the plan and the code together.
- **Why:** The builder's tree was on that branch when the run started; the spec and plan aren't on `main` yet.
- **Alternative not taken:** cutting from `main` and opening a separate docs PR.
- **Item:** all
- **How to reverse:** rebase `cart/mac-desk-looks-2-49` onto `main` after merging the docs branch separately.

## D2
- **Decision:** All nine items are `go` and run in list order, each depending on the one before it. Workers are bulk-tier
  (Sonnet) at high effort, except item 6 (apply and the snapshot), which goes to the judgment tier.
- **Why:** Nothing touches money, auth, secrets or stored user data beyond the Desk's own settings keys, which Put my Desk
  back covers. Item 6 owns the undo contract: a wrong snapshot loses a user's Desk, so it gets the stronger model.
- **Alternative not taken:** running item 5 beside item 3 (the plan allows it; the helper runs items one at a time).
- **Item:** all
- **How to reverse:** none needed.

## D3
- **Decision:** Item 1's wording and merge rules. Refusals on field `glow`: "must be true, false, or a number from 0.2
  to 1.0", and for glow with shadow "is on while shadow is true; the neon glow and the drop shadow are never on
  together, so send one of them". `glow: false` with `shadow: true` is allowed. In a merge, `shadow: true` clears the
  glow first, then the glow merges; `glow: false` keeps the stored strength. "Glow strength" change lines appear only
  while the glow is on. `glow` and `glow_strength` sit inside the state file's `design` object.
- **Why:** The plan fixed the behavior, not the copy; these mirror how `size` and `tilt` are refused and clamped.
- **Alternative not taken:** two reasons (one per field) for glow with shadow.
- **Item:** 1
- **How to reverse:** `DeskDesign.swift` and `sanduhr_mcp.py`, with the `glow-*` fixtures in `expected.json`.

## D4
- **Decision:** `messageColor` stays out of `DeskLook.keys` (Match Desk doesn't follow the message color). The notch
  outline glow (`NotchGlow`) stops following a Desk design's preview too, with the notch text. `DeskInkPreview` gained
  `showWidgetPalette`, `showDeskDesignInk` and `clear` so a widget preview always restores `notchFollows`.
- **Why:** The design says the notch is its own surface; the glow outline would otherwise still recolor under a Desk
  design preview.
- **Alternative not taken:** setting `spec` and `notchFollows` by hand in each preview host.
- **Item:** 2
- **How to reverse:** `NotchGlow`'s `textColor` back to `resolved(saved:)`.

## D5
- **Decision:** The glow is a `.background` blurred copy, flattened with `compositingGroup()` and a layer blur, not
  `drawingGroup`. It takes no layout room, so `DeskGlowStyle.extraPadding` exists (and is tested) but nothing consumes
  it: the Mac Desk draws each display in one full-screen window, and a background is not clipped by its piece.
  Previews now carry the glow (`DeskDesignPreview.glow/glowStrength`). The "Covered by Neon glow." row sits in Desk
  Look, where the message glow toggle actually lives.
- **Why:** `drawingGroup` clips the blur to the piece and shows a placeholder for the audio bars' layer view. The
  plan's padding step assumed per-piece windows the Mac doesn't have.
- **Alternative not taken:** growing piece frames, which would have moved hit areas and frames with the glow on.
- **Item:** 3
- **How to reverse:** `DeskGlow.swift`'s `DeskGlowBackdrop`.
- **Known:** with the glow on, the clock's faint click plate is blurred into the glow too. Check it on the real Desk at close-out.

## D6
- **Decision:** Item 4's fit rules. The fitted design carries each piece's current display and source. A piece's cell
  comes from its current display ("all" counts every screen); no cell anywhere means `.noReading`. Light and dark
  cells mixed across displays fall through to the plate. Untouched needs `messageColor` to equal the ink, the saved
  font to match the look's or its fallback (case-insensitive; a never-chosen font is touched), and Marquee's saved
  strength to equal 0.6. Upright looks carry `tilt: 0`, so applying clears an old slant. All fallbacks are the
  system font. `DeskLookFit.Result.messageColor` exposes the fitted ink for the applier.
- **Why:** The spec said "one look keeps one ink"; mixed cells can't satisfy either ink, so the plate is the only
  look-wide answer. The mid-gray band where neither ink passes exists only for Terminal (luminance 0.218 to 0.342).
- **Alternative not taken:** per-stack inks.
- **Item:** 4
- **How to reverse:** `DeskLookFit.swift`.

## D7
- **Decision:** The protected-folder check is on the path string only (standardized, case-insensitive, `/private`
  stripped), before resolving a `.madesktop` and again on its thumbnail path. A symlink in Pictures pointing into
  Desktop is not caught. `reading` takes a `home:` parameter (default the real home) so tests use a fake one.
  The cache keeps a reading per display set and retries a failed read on the next ask; Settings' `invalidate()` on
  appear is item 7's.
- **Why:** Catching a symlink needs touching the file system, which is the thing the rule forbids.
- **Alternative not taken:** resolving symlinks with `resourceValues`, which can trigger the very prompt.
- **Item:** 5
- **How to reverse:** `DeskWallpaperReader.isProtected`.

## D8
- **Decision:** Item 6's undo rules. An untouched look extends the existing snapshot only when that snapshot came
  from a look; with no snapshot (Keep it cleared it) or an agent's, a fresh look snapshot is recorded, so there is
  always a way back and an agent's caption never becomes a look's. The layout is written whole over an empty one
  with each display word kept as stored; a piece not shown before lands on the main display, Combined. "Already that
  look" means the fit changes no saved key. Switching the Desk on goes through `SetupService.apply` with only the
  desktop tick changed and without `afterSetup`, so no welcome tour pops. Debug: a `desk:` map in `state.yaml`
  (`glow`, `glow_strength`, `look`, `look_line`) and `smoke do look put-back`.
- **Why:** The spec's untouched-look rule assumed the snapshot was a look's; an agent design that only renames the
  weather leaves the Desk untouched with an agent snapshot. Lead checked: breaking `extendBefore` fails
  `flipThreeThenPutBack`.
- **Alternative not taken:** extending any snapshot.
- **Item:** 6
- **How to reverse:** `DeskLookApplier.apply`.

## D9
- **Decision:** Item 7's gallery. A new Desk Layout search entry "Looks" (anchor `desk-looks`), since
  `SettingsAnchor.looks` already belongs to Now Playing; look names like "fold" stay out of search (fold is the slant).
  A card shows the first fit note (the font note when there are two). The card reuses `DeskLayoutMap` in a fitted
  mode, with the look's name in the clock's box. On a card the glow is 40% of the look's strength (never below 0.2),
  because the Desk's blur would swallow card-size type. The status line is announced to VoiceOver.
- **Why:** Reuse over a new map; the glow scale is a judgment call to check by eye at close-out.
- **Alternative not taken:** drawing card glow at full strength.
- **Item:** 7
- **How to reverse:** `DeskLooksSection.swift`.

## D10
- **Decision:** Item 8's setup strip. The look's status line joins Continue's result lines, so a pick shows the
  "What happened" pane ("Fold is on your Desk.") and a refusal is never silent; no pick closes as before. The strip
  sits just above "Design it with an AI chat" (which is at the window's bottom), cards say "Picked." rather than "On
  your Desk.", and the setup window's starting height went from 520 to 640 (width stays 480). The look applies only
  after the choices saved and only when the desktop choice is on.
- **Why:** The spec's "under A nicer desktop, beside the design button" isn't one place in the Mac window.
- **Alternative not taken:** closing setup without saying what the look did.
- **Item:** 8
- **How to reverse:** `SetupViewModel.continueTapped`, `SetupWindow` height.
- **Check:** the 640 height on screen at close-out.

## D11
- **Decision:** The What's New body is two sentences ("Five complete looks for your Desk, from a slanted fold to a
  quiet corner: one click applies one, it fits your wallpaper, and Put my Desk back undoes it. A neon glow can light
  the ink too."), not the plan's four, because `eachCardIsShortAndPlain` allows two. The smoke section is §82 of
  `docs/mac-smoke-test.md`. The lead corrected two CHANGELOG lines that described behavior the code doesn't have
  (a made-up note string, and a second Put my Desk back press: on the Mac the button goes away once used).
- **Why:** The card rule is a pinned house style; the changelog has to say what shipped.
- **Alternative not taken:** loosening the card test.
- **Item:** 9
- **How to reverse:** `WhatsNewCards.swift`.

## D12
- **Decision:** After the live check, a look card's name moved out of the map to a title under it, in the look's own
  font. The clock's box shows `9:41`, and each stack on the card is slanted by the same fold transform the Desk uses
  (`DeskLayoutMap.tilts(layout:)`), so Fold's card shows its fold and Editorial's boxes no longer overlap.
- **Why:** The owner found the names inside the maps confusing on every card: they read as pieces of the Desk.
- **Alternative not taken:** keeping the name in the clock's box with a different style.
- **Item:** 7 (fix after the run)
- **How to reverse:** `DeskLooksSection.swift` (`DeskLookCaption`) and `DeskLayoutMap.swift` (`Fitted.name`, `tilts`).
