# Mac Desk Looks Implementation Plan

> **For agentic workers:** This plan runs as a Cart `/take` unattended run, one worker per task, each on its own
> branch and worktree with its own Verify. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Mac 2.49.0 ships five ready-made Desk looks (Fold, Terminal, Editorial, Marquee, Quiet corner), applied in
one click from Settings or setup, fitted to the wallpaper's brightness, plus a neon glow on the Desk's ink.

**Architecture:** The design format gains `glow` and the saved look gains the glow and the message color, so a look is
an ordinary design. A pure catalog and a pure fit turn a look plus a wallpaper reading into a design; an IO reader makes
the reading. An applier writes the fit under a keep-the-first-snapshot rule. The gallery and setup only call the applier.

**Tech Stack:** Swift 5.9 / SwiftUI, Swift Testing, ImageIO, Python 3 (the MCP server), pytest.

**Spec:** `docs/superpowers/specs/2026-11-24-mac-desk-looks-design.md` (the "design"). Read it whole; section numbers
below are its sections.

## Global Constraints

- Mac only. Never touch `windows-dotnet/`. Never `sed -i` a tracked file. Nothing committed names a home path or a person.
- A Desk where no look is applied and the glow is off draws and saves exactly as 2.48.0. Tasks that touch a shared
  surface pin it with a test.
- No network, no new library, no new permission, no new entitlement. The wallpaper is read in memory, never written.
- Never read a wallpaper under `~/Desktop`, `~/Documents`, `~/Downloads` or iCloud Drive (`~/Library/Mobile Documents`).
- Glow: `false`, `true`, or 0.2 to 1.0; default strength 0.6; radius 6 to 22 pt and opacity 0.45 to 0.9, linear in
  strength. Glow on with `shadow: true` in one design is refused. Keys (Desk suite): `inkGlow` (false when absent),
  `inkGlowStrength` (0.6 when absent).
- Contrast: WCAG relative luminance, 3:1, a gradient judged by its worst color.
- Copy, exact: "Uses <font> on this Mac." / "Uses its dark ink on your wallpaper." / "Uses its plate on your
  wallpaper." / "That look is gone." / "Finish arranging the Desk first." / "<name> is your Desk already." /
  "<name> is on your Desk." / " The Desk was switched on." / "Put back your Desk from before <name>." /
  "Covered by Neon glow." / "On your Desk"
- Release rows: `mac/Info.plist` 2.49.0, build 72; What's New id `desk-looks`, destination `.deskLayout`.
- Keep SwiftUI bodies small (the macos-15 CI type-checker). Dev builds run signed out against the file store.

## Review Focus

1. **Two displays of opposite brightness:** a stack on the second display is judged against that display's reading, and
   each piece keeps the display it was on. Tests in Tasks 4 and 6.
2. **Flip A, B, C, then an agent design, then Put my Desk back:** returns the Desk from just before the agent design
   (the look C), not the original, because the agent design took a fresh snapshot. Test in Task 6.
3. **A look's font uninstalled after it was applied** (Didot removed): the Desk draws the fallback, and the Desk still
   counts as that untouched look. Test in Task 4.
4. **The wallpaper changed after a look was applied:** the Desk still counts as untouched (its light ink is one of the
   look's two inks), and the cards refit when Settings opens. Tests in Tasks 4 and 7.
5. **Clicking a card while Arrange is on, or while Reset runs:** nothing is written and the status line says why (Reset:
   nothing at all). Test in Task 6.

---

### Task 1: `glow` in the design format, both validators

**Files:**
- Modify: `mac/Sources/Sanduhr/Desk/DeskDesign.swift`, `mac/Sources/Sanduhr/Desk/DeskDesignApply.swift`,
  `mac/Sources/Sanduhr/Models/DeskTheme.swift`, `mac/Sources/Sanduhr/Desk/DeskStateExport.swift`,
  `mac/Sources/Sanduhr/Models/SetupPrompt.swift`, `mac/integrations/sanduhr_mcp.py`
- Create: `mac/Tests/SanduhrTests/Fixtures/desk-designs/glow-on.json`, `glow-strength.json`, `glow-off.json`,
  `glow-out-of-range.json`, `glow-wrong-type.json`, `glow-with-shadow.json`; their entries in `expected.json`
- Test: `mac/Tests/SanduhrTests/DeskDesignTests.swift`, `mac/integrations/tests/test_propose_desk.py`

**Interfaces:**
- Produces: `enum DeskGlow: Equatable { case off, on, strength(Double) }`; `DeskDesign.glow: DeskGlow?`;
  `DeskDesignLook.glow: Bool`, `DeskDesignLook.glowStrength: Double`; `DeskLook.glowKey = "inkGlow"`,
  `DeskLook.glowStrengthKey = "inkGlowStrength"`, both in `DeskLook.keys`; `DeskGlow.range = 0.2...1.0`,
  `DeskGlow.defaultStrength = 0.6`.

- [ ] **Step 1: Write the failing tests.** In `DeskDesignTests`: `glowParsesEachForm` (`false` → `.off`, `true` →
  `.on`, `0.8` → `.strength(0.8)`); `glowRefusesOutOfRangeAndWrongType` (`0.1`, `1.2`, `"on"` each give a reason on
  field `glow`); `glowWithShadowIsRefused` (reasons name both `glow` and `shadow`); `glowMergeTurnsShadowOff`
  (`merged` of `glow: true` over a shadowed look gives `glow == true, shadow == false`) and the reverse
  (`shadow: true` over a glowing look → `glow == false`); `glowStrengthMergeKeepsStrengthForTrue`;
  `glowChangeLines` ("Neon glow: off to on", "Glow strength: 60% to 80%"); `glowWritesAndPutsBack` (write sets
  `inkGlow`/`inkGlowStrength`; `changedKeys` lists them; `Undo.putBack` restores them). Add the six fixture files and
  their `expected.json` cases; the existing fixture runners in both suites pick them up.
- [ ] **Step 2: Run** `cd mac && ./test.sh --filter DeskDesign` and `python3 -m pytest -q integrations/tests/test_propose_desk.py`. Expected: FAIL (unknown field `glow`).
- [ ] **Step 3: Implement.** Add `"glow"` to `DeskDesign.fields` and to Python `DESIGN_FIELDS`, the `propose_desk`
  input schema (`{"type": ["boolean","number"], "minimum": 0.2, "maximum": 1.0}` with a description) and `get_desk`'s
  design. Leave `windowsOnlyPieces["glow"]` as is (it is the Windows glow *piece*). Canonical/normalized output writes
  `glow` after `shadow`. `DeskStateExport` reports `glow` (bool) and `glow_strength`. `SetupPrompt`'s design fields teach
  `glow` in one line: "glow: true, false, or 0.2 to 1.0 (a neon glow in the ink's colors; not with shadow: true)".
- [ ] **Step 4: Run** both commands again. Expected: PASS. Then the whole `./test.sh` and pytest: PASS.
- [ ] **Step 5: Commit** "feat(mac): glow in the Desk design format".

### Task 2: The message color follows the ink; agent Apply matches the preview

**Files:**
- Modify: `mac/Sources/Sanduhr/Desk/DeskDesignApply.swift`, `mac/Sources/Sanduhr/Models/DeskTheme.swift`,
  `mac/Sources/Sanduhr/Services/DeskDesignProposalHandoff.swift`, `mac/Sources/Sanduhr/Widgets/WidgetDeskPreview.swift`,
  `mac/Sources/Sanduhr/Desk/NotchView.swift`
- Test: `mac/Tests/SanduhrTests/DeskDesignReviewTests.swift`, `DeskDesignTests.swift`

**Interfaces:**
- Consumes: Task 1's `DeskDesignLook`.
- Produces: `DeskDesignLook.messageColor: String` (the saved `messageColor`, no `#`, comma list; default `9ad7ff`);
  `DeskLook.messageColorKey = "messageColor"`; `DeskInkPreview.notchFollows: Bool` (true by default).

- [ ] **Step 1: Write the failing tests.** `inkDesignSetsMessageColor` (`merged` with `ink: ["#7cfc9a"]` gives
  `messageColor == "7cfc9a"`; a design without `ink` leaves it); `messageColorChangeLine` ("Message color: #9ad7ff
  to #7cfc9a"); `messageColorInSnapshot` (apply then `Undo.putBack` restores the old `messageColor`, absent stays
  absent); `deskDesignPreviewLeavesNotchText` (while a Desk design previews, `DeskInkPreview.shared.notchFollows ==
  false`; a widget proposal's preview keeps it true); `noInkNoMessageWrite` (a layout-only design leaves
  `messageColor` byte-identical).
- [ ] **Step 2: Run** `./test.sh --filter DeskDesign`. Expected: FAIL.
- [ ] **Step 3: Implement.** `merged` sets `messageColor` from `ink`; `write`, `changedKeys` and `putBack`'s known-key
  list include `messageColorKey`. `DeskDesignDeskHost.show` sets `ink.notchFollows = false`, `end()` restores true;
  `NotchView.textColor` uses the preview only when `notchFollows`.
- [ ] **Step 4: Run** the filter, then the whole suite. Expected: PASS.
- [ ] **Step 5: Commit** "fix(mac): an applied Desk design colors the message as its preview did".

### Task 3: Drawing the glow, its Settings, and its cost

**Files:**
- Create: `mac/Sources/Sanduhr/Desk/DeskGlow.swift` (the style math and the view modifier)
- Modify: `mac/Sources/Sanduhr/Desk/DeskView.swift` (`DeskInk`, the message's glow input), `mac/Sources/Sanduhr/Desk/SettingsView.swift`
  (Desk Look, Colors; Desk Message's glow row), the Desk's frame/padding code the glow needs (`DeskWindowPlan.swift`
  or `DeskFrames.swift`, worker's finding)
- Test: `mac/Tests/SanduhrTests/DeskGlowTests.swift`

**Interfaces:**
- Consumes: Task 1's keys and `DeskGlow.range`.
- Produces: `enum DeskGlowStyle { static func radius(strength: Double) -> CGFloat; static func opacity(strength: Double) -> Double; static func extraPadding(strength: Double) -> CGFloat }`.

- [ ] **Step 1: Write the failing tests.** `radiusEnds` (0.2 → 6, 1.0 → 22, 0.6 → 14); `opacityEnds` (0.45, 0.9);
  `paddingIsRadiusPlusFour`; `glowAndShadowExclude` (the Settings model: turning Neon glow on writes `inkShadow =
  false`, turning the shadow on writes `inkGlow = false`); `messageGlowForcedNotWritten` (glow on: the message draws
  glowing while `messageGlow` stays its stored value); `glowOffDrawsAsBefore` (with `inkGlow` absent, the piece's
  frames equal 2.48's for the same layout); `clickAreasDontGrow` (hit-test rects are the same with the glow on).
- [ ] **Step 2: Run** `./test.sh --filter DeskGlow`. Expected: FAIL.
- [ ] **Step 3: Implement.** In `DeskInk`: behind the inked content, the same content blurred by `radius` at `opacity`,
  flattened (`drawingGroup` or a layer-backed blur) so a clock tick does not re-blur more than it must; the drop
  shadow is not drawn while the glow is on. With the plate on, the glow sits between the plate and the ink; OLED
  care's dim and drift apply to it as part of the piece. Frames grow by `extraPadding` only while the glow is on. Desk Look,
  Colors: a "Neon glow" toggle beside "Drop shadow under the text", and "Glow strength" (a slider over `DeskGlow.range`,
  accessibility value a percentage) shown while on. Desk Message: the glow toggle shows on and disabled with the
  caption "Covered by Neon glow." while the glow is on.
- [ ] **Step 4: Run** the filter and the whole suite. Expected: PASS. `./build.sh --debug` builds.
- [ ] **Step 5: Commit** "feat(mac): the Desk's neon glow".
- [ ] **Step 6 (run lead, at close-out, not the worker):** the cost check from design §7 on the owner's Mac: cputime
  delta over 60 s with the Desk on Marquee, glow off, then on at 1.0. Over 0.3 percentage points: switch the drawing to a
  one-color shadow at depth zero in the ink's middle color, and record the numbers in the run's decisions either way.

### Task 4: The looks and the fit (pure)

**Files:**
- Create: `mac/Sources/Sanduhr/Desk/DeskReadyLooks.swift` (the five, as Swift literals), `mac/Sources/Sanduhr/Desk/DeskLookFit.swift`
- Test: `mac/Tests/SanduhrTests/DeskReadyLooksTests.swift`, `DeskLookFitTests.swift`

**Interfaces:**
- Consumes: Task 1's `DeskDesign.glow`, Task 2's `DeskDesignLook.messageColor`.
- Produces:
  - `struct DeskReadyLook: Equatable, Identifiable { let id, name, blurb: String; let fontFallback: String; let lightInk: [String]; let design: DeskDesign }`
  - `enum DeskReadyLooks { static let all: [DeskReadyLook]; static func look(_ id: String) -> DeskReadyLook? }` (ids
    `fold`, `terminal`, `editorial`, `marquee`, `quiet-corner`, in that order)
  - `struct DeskWallpaperReading: Equatable { var luminance: [String: [DeskAnchor: Double]] }`, keyed by
    `DeskScreenInfo.id`, or `"main"` for the primary display when its `id` is nil
  - `enum DeskLookFit { enum Step { case asDesigned, lightInk, plate, noReading }; struct Result { let design: DeskDesign; let notes: [String]; let step: Step }; static func fit(_ look: DeskReadyLook, current: DeskDesignLook, reading: DeskWallpaperReading?, screens: [DeskScreenInfo], installed: (String) -> Bool) -> Result; static func isUntouched(_ current: DeskDesignLook, look: DeskReadyLook) -> Bool; static func relativeLuminance(hex: String) -> Double; static func contrast(_ a: Double, _ b: Double) -> Double }`

- [ ] **Step 1: Write the failing tests.** `everyLookParses` (each `design` round-trips through `DeskDesign.parse`
  with no reasons); `everyLookNamesEveryPiece` (all ten Mac pieces, shown or hidden); `noMustNots` (no name or note
  in the design, no `weatherNickname`, no piece `monitor` or `source`); `valuesMatchDesign` (the table in design §3,
  exactly: fonts, inks, light inks, tilts, sizes, styles; Marquee `glow == .strength(0.6)` and `shadow == false`; the
  others `shadow == true`, `glow == .off`); `fontsShipOnMacOS14` (each font is installed on the test Mac).
  Fit: `darkWallpaperKeepsDesign`; `whiteWallpaperEditorialTakesLightInk` (note "Uses its dark ink on your
  wallpaper."); `midGrayTakesPlate` (luminance ~0.2, neither ink reaches 3:1; plate on, designed ink, the plate note);
  `oneLightCellDecidesWholeLook` (only the `tc` cell light → the whole look changes ink); `gradientJudgedByWorst`;
  `noReadingAsDesigned` (no note); `secondDisplayJudgedOnItsOwn` (Review Focus 1); `missingFontTakesFallback` ("Uses
  the system font on this Mac." for `""`); `fitKeepsDisplaysAndSources` (each piece's monitor and source come from
  `current`); `fittedInkIsMessageColor`. Untouched: `eachFitStepCounts`; `movedResizedTiltedInkFontDiffer`;
  `sourceAndDisplayDontCount`; `uninstalledFontStillUntouched` (Review Focus 3); `wallpaperChangeStillUntouched`
  (Review Focus 4).
- [ ] **Step 2: Run** `./test.sh --filter "DeskReadyLooks|DeskLookFit"`. Expected: FAIL.
- [ ] **Step 3: Implement.** WCAG: `L = 0.2126R + 0.7152G + 0.0722B` over linearized sRGB; `contrast = (max+0.05)/(min+0.05)`.
  A stack's cell is its display's reading at its anchor; pieces on "main" or "all" resolve through `screens` (for "all",
  every display's cell counts). The plate step does not re-judge.
- [ ] **Step 4: Run** the filter and the whole suite. Expected: PASS.
- [ ] **Step 5: Commit** "feat(mac): five ready-made Desk looks and fitting them to the wallpaper".

### Task 5: Reading the wallpaper

**Files:**
- Create: `mac/Sources/Sanduhr/Desk/DeskWallpaperReader.swift`
- Test: `mac/Tests/SanduhrTests/DeskWallpaperReaderTests.swift`

**Interfaces:**
- Consumes: Task 4's `DeskWallpaperReading`.
- Produces: `enum DeskWallpaperReader { static func reading(screens: [DeskScreenInfo], url: (String) -> URL?) -> DeskWallpaperReading?; static func cells(of image: CGImage) -> [DeskAnchor: Double]; static func resolve(_ url: URL) -> URL?; static func isProtected(_ url: URL, home: URL) -> Bool }`, and
  `@MainActor final class DeskWallpaperCache { static let shared; func reading(screens: [DeskScreenInfo]) -> DeskWallpaperReading?; func invalidate() }`.

- [ ] **Step 1: Write the failing tests** (images and plists written to a temp folder in the test): `cellsOfSplitImage`
  (left half black, right half white → `tl/ml/bl` ≈ 0, `tr/mr/br` ≈ 1, centers ≈ 0.5); `madesktopReadsThumbnail` (a
  plist with `thumbnailPath` resolves to that file); `heicPrimaryImage` (a two-image HEIC written with ImageIO reads its
  first image); `protectedFoldersNotRead` (`~/Desktop/x.jpg`, `~/Documents`, `~/Downloads`, `~/Library/Mobile
  Documents` → nil, and the file is never opened: pass a URL to a file that does not exist and assert nil without an
  error path); `picturesFolderRead`; `missingFileNoReading`; `aDisplayWithNoURLIsAbsent` (the reading omits it).
- [ ] **Step 2: Run** `./test.sh --filter DeskWallpaperReader`. Expected: FAIL.
- [ ] **Step 3: Implement.** The app's `url` closure is `NSWorkspace.shared.desktopImageURL(for:)` per `NSScreen`.
  Decode with `CGImageSourceCreateThumbnailAtIndex` (index 0, max pixel size 48); never write. The cache drops its
  reading on `NSApplication.didChangeScreenParametersNotification` and when Settings ▸ Desk Layout appears.
- [ ] **Step 4: Run** the filter and the whole suite. Expected: PASS.
- [ ] **Step 5: Commit** "feat(mac): read the wallpaper's brightness for the Desk looks".

### Task 6: Applying a look and Put my Desk back

**Files:**
- Create: `mac/Sources/Sanduhr/Desk/DeskLookApplier.swift`
- Modify: `mac/Sources/Sanduhr/Desk/DeskDesignApply.swift` (`recordBefore` gains `fromLook`, a new `extendBefore`,
  `Undo.fromLook` and its caption), `mac/Sources/Sanduhr/Desk/SettingsView.swift` (`DeskDesignUndoSection` caption),
  `mac/Sources/Sanduhr/Debug/DebugCommand.swift`, `DebugHooks.swift`, `DebugSnapshot.swift`
- Test: `mac/Tests/SanduhrTests/DeskLookApplierTests.swift`

**Interfaces:**
- Consumes: Tasks 4 and 5.
- Produces: `@MainActor final class DeskLookApplier { init(defaults: DefaultsStore, screens: @escaping () -> [DeskScreenInfo], reading: @escaping () -> DeskWallpaperReading?, installed: @escaping (String) -> Bool, deskBusy: @escaping () -> Bool, resetting: @escaping () -> Bool, dismissPendingDesign: @escaping () -> Void, switchDeskOn: @escaping () -> Bool); func apply(id: String, now: Date) -> String?; func currentLookID() -> String? }` (`apply` returns the status line, nil during Reset; `switchDeskOn` returns true when it changed anything); `DeskLookApplier.shared` wired to the app; `static func recordBefore(_:over:name:now:in:fromLook: Bool = false)`; `static func extendBefore(_ next: DeskDesignLook, over current: DeskDesignLook, in store: DefaultsStore)`.

- [ ] **Step 1: Write the failing tests** (fake store): `flipThreeThenPutBack` (A, B, C, then `putBack` → every saved key
  equals the start, `inkGlow` and `messageColor` included, and no snapshot remains); `extendAddsOnlyMissingKeys`
  (Fold then Marquee: the snapshot gains `inkGlow` with the original value; keys already held keep their original);
  `changedLookIsSnapshotted` (A, then the user moves a piece, then B → a fresh snapshot of the changed Desk);
  `agentDesignAfterLookTakesFreshSnapshot` (Review Focus 2); `deskSwitchedOn` (off → on, status ends " The Desk was
  switched on."); `alreadyThatLook` ("Fold is your Desk already."); `unknownID` ("That look is gone."); `busyRefuses`
  ("Finish arranging the Desk first.", nothing written) and `resettingDoesNothing` (Review Focus 5); `keepsDisplays`;
  `lookCaption` (`Undo.caption` reads "Put back your Desk from before Fold." after Fold then Terminal); `agentCaptionUnchanged`;
  `pendingAgentDesignDismissed`.
- [ ] **Step 2: Run** `./test.sh --filter DeskLookApplier`. Expected: FAIL.
- [ ] **Step 3: Implement** per design §5. `switchDeskOn` in the app sets `deskEnabled` and setup's desktop choice
  through the same path `SetupService` uses. Debug: `smoke do look <id>` applies a look; `state.yaml` gains
  `desk.glow`, `desk.glow_strength` and `desk.look` (the untouched look's id or null).
- [ ] **Step 4: Run** the filter, the whole suite and `ruby smoke/selftest.rb`. Expected: PASS.
- [ ] **Step 5: Commit** "feat(mac): apply a Desk look in one click, with one way back".

### Task 7: The Looks section in Settings

**Files:**
- Create: `mac/Sources/Sanduhr/Desk/DeskLooksSection.swift` (section, card, small card for setup)
- Modify: `mac/Sources/Sanduhr/Desk/SettingsView.swift` (`DeskLayoutSection` gets `DeskLooksSection()` first),
  `mac/Sources/Sanduhr/Models/SettingsIndex.swift`
- Test: `mac/Tests/SanduhrTests/DeskLooksSectionTests.swift`

**Interfaces:**
- Consumes: Task 6's `DeskLookApplier`, Task 5's cache, Task 4's fit, `DeskLayoutMap`.
- Produces: `struct DeskLookCardModel: Equatable { let id, name, accessibilityLabel: String; let note: String?; let isCurrent: Bool }` and `static func cards(applier:fit:) -> [DeskLookCardModel]`; `struct DeskLookCard: View` with a `compact: Bool` for setup.

- [ ] **Step 1: Write the failing tests:** `fiveCardsInOrder`; `labelReadsNameBlurbNote` ("Editorial look. <blurb>
  Uses its dark ink on your wallpaper."); `currentCardMarked` (label ends "On your Desk."); `noteIsAtMostOne`;
  `refitOnAppear` (a changed reading changes the cards' notes, Review Focus 4); `searchFindsLooks` (`SettingsIndex`
  finds Desk Layout for "looks", "presets", "styles", "gallery").
- [ ] **Step 2: Run** `./test.sh --filter DeskLooksSection`. Expected: FAIL.
- [ ] **Step 3: Implement** per design §6: a wrapping grid of buttons (`Button` so Return, Space and VoiceOver press
  apply; focus alone never applies), the wallpaper crop of the main display (flat dark gray with no reading), the
  name in the fitted font and ink where the look's clock stands, the piece map via `DeskLayoutMap`, the status line as
  an `.accessibilityAddTraits(.updatesFrequently)` text that VoiceOver announces.
- [ ] **Step 4: Run** the filter and the whole suite. Expected: PASS. `./build.sh --debug` builds.
- [ ] **Step 5: Commit** "feat(mac): the Looks gallery on Settings, Desk Layout".

### Task 8: Start with a look, in setup

**Files:**
- Modify: `mac/Sources/Sanduhr/Models/Setup.swift` (`SetupChoices.look: String? = nil`),
  `mac/Sources/Sanduhr/Models/SetupViewModel.swift`, `mac/Sources/Sanduhr/Models/SetupService.swift`,
  `mac/Sources/Sanduhr/Views/SetupWindow.swift`, `mac/Sources/Sanduhr/Models/SetupCopy.swift` (`startWithLook = "Start with a look"`)
- Test: `mac/Tests/SanduhrTests/SetupDeskTests.swift`

**Interfaces:**
- Consumes: Task 6's `DeskLookApplier.apply`, Task 7's `DeskLookCard(compact: true)`.

- [ ] **Step 1: Write the failing tests:** `lookDisabledWithoutDesktop` (desktop off → the look clears and the row is
  disabled); `pickTogglesMark`; `continueAppliesAfterDeskOn` (the applier is called once, after the desktop choice is
  applied); `noPickBehavesAsBefore` (choices equal 2.48's, no applier call).
- [ ] **Step 2: Run** `./test.sh --filter SetupDesk`. Expected: FAIL.
- [ ] **Step 3: Implement** the sideways-scrolling strip of five compact cards under "A nicer desktop", inside the
  480-point window.
- [ ] **Step 4: Run** the filter and the whole suite. Expected: PASS.
- [ ] **Step 5: Commit** "feat(mac): start with a look in setup".

### Task 9: Release rows

**Files:**
- Modify: `mac/Info.plist`, `mac/Sources/Sanduhr/Models/WhatsNewCards.swift`, `mac/Tests/SanduhrTests/WhatsNewTests.swift`,
  `CHANGELOG.md`, `mac/README.md`, `docs/PRIVACY.md`, `mac/smoke/` (a new section and its selftest fixture)

- [ ] **Step 1: Update the tests:** `WhatsNewTests` pins the table count +1, the 2.49.0 ids `["desk-looks"]` and its
  destination `.deskLayout`.
- [ ] **Step 2: Run** `./test.sh --filter WhatsNew`. Expected: FAIL.
- [ ] **Step 3: Write the rows.** Info.plist `2.49.0` / `72`. `release2490` first in `table`: id `desk-looks`, title
  "Ready-made Desk looks", body "Five complete looks for your Desk, from a slanted fold to a quiet corner. One click
  applies one, it fits itself to your wallpaper, and Put my Desk back undoes it. A neon glow can light the ink too.",
  art `.symbol("paintpalette")`. CHANGELOG under `## Unreleased (mac)` (keep that heading). README's Desk section.
  PRIVACY: "To fit a ready-made look and draw its card, Sanduhr reads your wallpaper's brightness in memory; nothing is
  stored or sent, and pictures in Desktop, Documents, Downloads and iCloud Drive are never read." Smoke: each look over a
  dark and a light wallpaper, flip all five then Put my Desk back, the glow at both slider ends, setup with a look.
- [ ] **Step 4: Run** the whole suite, `ruby smoke/selftest.rb` and pytest. Expected: PASS.
- [ ] **Step 5: Commit** "chore(mac): 2.49.0 build 72 rows for the Desk looks".

## Run notes

- Order: 1, 2, 3 and 4 in sequence (each consumes the last); 5 can run beside 3; 6 after 4 and 5; 7 and 8 after 6; 9 last.
- Every worker's Verify: its filter, then `cd mac && ./test.sh`, `ruby smoke/selftest.rb`, `python3 -m pytest -q integrations/tests`.
- Close-out: `./build.sh`, Task 3 Step 6 on the owner's Mac (back up and restore the Desk per the repo's dev-build
  rules), and each look seen on the real Desk.
