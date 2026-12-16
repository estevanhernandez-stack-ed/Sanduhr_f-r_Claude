# Mac Desk Launcher Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. In this repo a Cart `/take` run executes it: one list item per task. Parts 1, 2 and 3 are separate runs; each part ships alone.

**Goal:** Oversized, Desk-styled launcher buttons on the Mac Desk (apps and https links), sprite buttons that come alive and roam, and a catchable "runs away while you code" chase with a five-step difficulty.

**Architecture:** A pure `Launcher` core under `Models/` (model, target rules, layout, the shared format), an App layer for Launch Services, images and the Desk piece, a Settings page, and the design format on both validators (Swift and the Python MCP). Part 2 extracts the companion's sprite drawing and walking into a multi-sprite driver both the companion and the launcher use. Part 3 adds two pure state machines (the guard, the chase) and wires them to the existing Claude Code hook signals and watchers.

**Tech Stack:** Swift 6 / SwiftUI / AppKit, Core Animation, Swift Testing (`./test.sh`), Python 3 MCP (`pytest`), the Ruby smoke harness.

**Spec:** `docs/superpowers/specs/2026-12-15-mac-desk-launcher-design.md`. Windows reference (read only): `windows-dotnet/src/Sanduhr.Core/LauncherModel.cs`, `LauncherTarget.cs`, `LauncherLayout.cs`, `LauncherImagePolicy.cs`, `DeskDesign.cs` (`ParseLauncher`, `ParseButton`), `DeskDesignLibrary.cs` (`ImagesToDelete`), `docs/superpowers/specs/2026-10-21-desk-launcher-design.md`.

## Global Constraints

- `mac/` only. Never edit `windows-dotnet/`. Never `sed -i` a tracked file (CRLF working tree, LF index). No version bump and no What's New card inside a run; the ship commit adds them.
- Targets are apps and https links only. No folders, documents, scripts, arguments or command lines, ever.
- An app is a bundle id that Launch Services resolves to an `.app` under `/Applications`, `/System/Applications` or `~/Applications` (subfolders allowed). Checked at save, at preview and again at every click. Opened with `NSWorkspace.openApplication(at:configuration:)`, never a path a design or setting supplied.
- Bundle id shape: ASCII letters, digits, `-` and `.`, at least two segments, no empty segment, at most 255 characters.
- Link: absolute `https://`, host present, at most 2048 characters (reuse the existing `DeskDesign` link check).
- 1 to 8 buttons, row (default) or column. Label at most 24 characters, control characters dropped. Glow `#rrggbb`.
- Image: PNG, at most 1 MB, re-encoded to a 512 px square, stored as `~/Library/Application Support/Sanduhr/launcher/<sha256 hex>.png`, mode 0600; names match `^[0-9a-f]{16,64}\.png$`.
- Button art at scale 1 is 96 pt (scale 0.6 to 1.6); shares from Windows' `LauncherLayout` (gap 0.28 of an image, label type 0.15/0.55 of an image with an 11 pt floor, labelled slot 1.7 to 2.6 images wide, two label lines). Fit: shrink by one factor to a 40 pt floor, then wrap.
- Stored on the Mac in the Desk suite (`com.626labs.sanduhr.desk`) under `deskLauncher`, the same JSON object as Windows' `desk_launcher`.
- Shared-format button: `kind`, `target`, `mac_target`, `image`, `label`, `glow`, `sprite`, `behavior` (`still`/`alive`/`active`), `runs_away`, `catch` (1 to 5, default 3).
- Copy, verbatim: "Placed at bottom left. Move it under Where each piece sits." · "Not installed on this Mac" · "Sprite not installed." · "Three can roam at once. This one stays home." · "This sprite doesn't walk." · "While Claude Code works, it runs. Catch it to open it." · "Works best with the Claude Code hooks (Settings ▸ Claude Code)." · "Ship first? Click again to open." · "The Launcher needs buttons."
- Keep SwiftUI bodies small (CI type-checks on macos-15). Tests use made-up apps, links and temp folders. Nothing committed names a home path or a person. `state.yaml` gets counts and on/off only, never a target or label.

## Review Focus

1. **A Windows design whose app buttons carry only an AUMID**: it applies, each such button draws dimmed, and a click opens Settings ▸ Launcher at that button. Never a refusal, never a crash. Test in Task 6 (`windowsOnlyAppButtonIsKeptAndDimmed`) and Task 4 (`missingTargetClickOpensSettings`).
2. **An app deleted or moved between save and click**: the click re-resolves, opens nothing, draws the button dimmed and opens Settings at it. Test in Task 3 (`clickReResolves`).
3. **A hostile or odd picked image** (0 bytes, 1 MB + 1, a JPEG renamed `.png`, a 20000 px PNG, an animated PNG): refused with a reason, nothing written to `launcher/`. Test in Task 3 (`imageImportRefusals`).
4. **A button removed, reordered or set back to Still while its sprite roams or is mid-chase**: its layer, roamer and click area go away at once, and the other sprites keep their state. Test in Task 9 (`editingButtonsStopsTheirSprites`) and Task 12 (`removingAChasedButtonEndsItsChase`).
5. **Sleep, wake or a clock change during the guard or a chase**: timers run on a monotonic clock, and nothing stays running after the guard should have lifted. Test in Task 10 (`guardSurvivesSleep`) and Task 11 (`chaseSurvivesSleep`).

---

## Part 1: the still Launcher

### Task 1: The launcher core

**Files:**
- Create: `mac/Sources/Sanduhr/Models/Launcher.swift`
- Test: `mac/Tests/SanduhrTests/LauncherModelTests.swift`

**Interfaces:**
- Produces:
  - `enum LauncherKind: String { case app, link }`, `enum LauncherOrientation: String { case row, column }`, `enum LauncherBehavior: String { case still, alive, active }`
  - `struct LauncherButton: Equatable { kind, target: String?, macTarget: String?, image: String?, label: String?, glow: String?, sprite: String?, behavior: LauncherBehavior, runsAway: Bool, catchLevel: Int }` with `static let maxLabel = 24`, `static func isImageName(_:) -> Bool`, `static func normalizeLabel(_:) -> String?`, `static func normalizeGlow(_:) -> String?`, `func displayName(appName: String?) -> String`.
  - `enum LauncherTarget` with `static func validateBundleID(_:) -> String?` (nil = ok, else the reason), `static func validateLink(_:) -> String?` (wraps the existing `DeskDesign` link rule), `static func linkHost(_:) -> String`.
  - `struct LauncherModel: Equatable { orientation, buttons }` with `static let key = "deskLauncher"`, `static let widget = "launcher"`, `static let maxButtons = 8`, `static let empty`, `static func parse(_ json: Any?) -> LauncherModel` (drops bad entries, keeps the rest), `func json() -> [String: Any]`, `add`, `remove(at:)`, `replace(at:with:)`, `move(from:to:)`, `var images: Set<String>`.
  - `enum LauncherFormat` with `static func check(button: [String: Any], field: String) -> (LauncherButton?, [DeskReason])`: the shared-format rules of spec §5 that both renderers keep.

- [ ] **Step 1: Write the failing tests**

```swift
@Suite("Launcher model") struct LauncherModelTests {
    @Test func bundleIDShape() {
        #expect(LauncherTarget.validateBundleID("com.google.Chrome") == nil)
        for bad in ["Chrome", "com..x", "/Applications/X.app", "com.x y", "com.x\"", "file://x", ".com.x", String(repeating: "a.", count: 128)] {
            #expect(LauncherTarget.validateBundleID(bad) != nil, "\(bad)")
        }
    }
    @Test func linkRulesMatchWindows() { #expect(LauncherTarget.validateLink("http://x.test") != nil); #expect(LauncherTarget.validateLink("https://x.test/a") == nil) }
    @Test func roundTripKeepsEveryField() { /* a model with an app (macTarget only), an app (target + macTarget), a link, a sprite button alive with runs_away and catch 5 → json() → parse == original */ }
    @Test func parseDropsBadEntriesAndCapsAtEight() { /* 10 entries, 2 bad → 8 good kept in order */ }
    @Test func sharedFormatRules() {
        // app needs target or mac_target; link never has mac_target; behavior/runs_away need sprite; catch needs runs_away; catch outside 1...5 refused
        #expect(LauncherFormat.check(button: ["kind": "app"], field: "b").1.count == 1)
        #expect(LauncherFormat.check(button: ["kind": "link", "target": "https://x.test", "mac_target": "com.x.y"], field: "b").1.count == 1)
        #expect(LauncherFormat.check(button: ["kind": "app", "mac_target": "com.x.y", "behavior": "alive"], field: "b").1.count == 1)
        #expect(LauncherFormat.check(button: ["kind": "app", "mac_target": "com.x.y", "sprite": "hourglass", "catch": 4], field: "b").1.count == 1)
        #expect(LauncherFormat.check(button: ["kind": "app", "mac_target": "com.x.y", "sprite": "hourglass", "runs_away": true, "catch": 6], field: "b").1.count == 1)
        #expect(LauncherFormat.check(button: ["kind": "app", "target": "Microsoft.WindowsTerminal_8wekyb3d8bbwe!App"], field: "b").1.isEmpty)
    }
    @Test func labelAndGlowNormalise() { /* 30-char label → 24, control chars dropped, "" → nil; "#ABC" → "#aabbcc"; "red" → nil */ }
}
```

- [ ] **Step 2:** Run `./test.sh --filter LauncherModelTests`. Expected: FAIL, the types don't exist.
- [ ] **Step 3: Implement** `Launcher.swift` to the interfaces. Windows' AUMID rules for `target` are not re-checked on the Mac beyond "a non-empty string without control characters, at most 260"; Windows owns that shape.
- [ ] **Step 4:** Run `./test.sh --filter LauncherModelTests`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(mac): launcher core, the shared button format`.

### Task 2: Layout and hit-testing

**Files:**
- Create: `mac/Sources/Sanduhr/Models/LauncherLayout.swift`
- Test: `mac/Tests/SanduhrTests/LauncherLayoutTests.swift`

**Interfaces:**
- Consumes: `LauncherModel`, `LauncherOrientation`.
- Produces: `struct LauncherSlot: Equatable { frame, image, label: CGRect }`; `struct LauncherGeometry { slots: [LauncherSlot], size: CGSize, imageSize: CGFloat, labelSize: CGFloat, fit: CGFloat }`; `enum LauncherLayout` with `static let baseImage: CGFloat = 96`, `minImage: CGFloat = 40`, the Windows shares as constants, `static func layout(_ model: LauncherModel, scale: Double, labelled: [Bool], available: CGSize) -> LauncherGeometry`, `static func button(at point: CGPoint, in g: LauncherGeometry) -> Int?`.

- [ ] **Step 1: Write the failing tests:** `imageIs96AtScaleOne` (`imageSize == 96`, `fit == 1`), `scaleEnds` (0.6 → 57.6, 1.6 → 153.6 with room), `eightLabelledShrinkToFit` (available 1512 wide, scale 1.6 → `size.width <= 1512`, `fit < 1`, one row), `wrapsBelowTheFloor` (available 400 wide, 8 buttons → `imageSize == 40`, two rows), `columnMirrorsRow`, `gapsPassThrough` (a point between two slots → nil; inside slot 3 → 3).
- [ ] **Step 2:** `./test.sh --filter LauncherLayoutTests`, expect FAIL.
- [ ] **Step 3: Implement** the layout: compute at the stored scale, then one shrink factor `min(1, available / natural)` floored where the image reaches 40 pt, then wrap into as few rows (columns) as fit at 40 pt.
- [ ] **Step 4:** expect PASS.
- [ ] **Step 5: Commit** `feat(mac): launcher layout fits its monitor`.

### Task 3: Apps, links and images

**Files:**
- Create: `mac/Sources/Sanduhr/Services/LauncherApps.swift`, `mac/Sources/Sanduhr/Services/LauncherImages.swift`
- Test: `mac/Tests/SanduhrTests/LauncherAppsTests.swift`, `mac/Tests/SanduhrTests/LauncherImagesTests.swift`

**Interfaces:**
- Produces:
  - `protocol AppResolving { func url(forBundleID: String) -> URL?; func installedApps() -> [InstalledApp] }` with a live `LaunchServicesResolver` and a test fake. `struct InstalledApp: Equatable { bundleID, name: String, url: URL }`.
  - `enum LauncherApps` with `static let roots: [URL]` (the three), `static func resolve(_ bundleID: String, with: AppResolving) -> URL?` (nil when outside the roots or not an `.app`), `static func open(_ button: LauncherButton, resolver: AppResolving, workspace: Workspacing) -> LaunchOutcome`, `enum LaunchOutcome: Equatable { case opened, missing, failed(String) }`, `static func icon(for url: URL, pixels: Int) -> NSImage`.
  - `protocol Workspacing` over `openApplication(at:configuration:)` and `open(_ url:)`, live and fake.
  - `struct LauncherImages { init(dir: URL) ; func importPNG(_ data: Data) -> Result<String, LauncherImageError>; func url(for name: String) -> URL?; func delete(_ names: Set<String>) }`, `static let maxBytes = 1 << 20`, `static let side = 512`.

- [ ] **Step 1: Write the failing tests:** `resolvesOnlyInsideTheRoots` (fake maps one id under `/Applications`, one under `/tmp` → only the first resolves; one at `~/Applications/Chrome Apps/X.app` resolves), `clickReResolves` (resolve ok at save, the fake drops it, `open` → `.missing` and the workspace fake records no call), `linkOpensThroughWorkspace` (records exactly the URL), `appOpensWithoutArguments` (the recorded configuration has empty `arguments`), `imageImportRefusals` (0 bytes, `maxBytes + 1`, JPEG bytes, a 20000 px PNG header, an APNG → each an error and the temp dir stays empty), `importedImageIs512AndNamedByHash` (same bytes twice → same name, file mode 0600, decoded size 512×512).
- [ ] **Step 2:** expect FAIL.
- [ ] **Step 3: Implement.** Resolution standardises the URL and requires it to be inside a root after resolving symlinks. The 20000 px case is refused from the header before decoding (`CGImageSource` properties).
- [ ] **Step 4:** expect PASS.
- [ ] **Step 5: Commit** `feat(mac): launcher apps through Launch Services, private images`.

### Task 4: The piece on the Desk

**Files:**
- Create: `mac/Sources/Sanduhr/Desk/LauncherPieceView.swift`, `mac/Sources/Sanduhr/Desk/LauncherStore.swift`
- Modify: `mac/Sources/Sanduhr/Desk/SettingsView.swift:625` (`DeskLayout.widgets` gains `("launcher", "Launcher")`), `mac/Sources/Sanduhr/Desk/DeskHitTest.swift` (`DeskElement.Kind.launcherButton = "launcher_button"`, key the index), `mac/Sources/Sanduhr/Desk/DeskView.swift`, `mac/Sources/Sanduhr/Desk/DeskClickLayer.swift`, `mac/Sources/Sanduhr/Desk/DeskModel.swift`
- Test: `mac/Tests/SanduhrTests/LauncherPieceTests.swift`

**Interfaces:**
- Consumes: Tasks 1 to 3.
- Produces: `@Observable final class LauncherStore { static let shared; var model: LauncherModel; func save(_:); func firstPlacement(in arrangement: DeskArrangement) -> (DeskAnchor, String) }` (reads and writes `deskLauncher` in the Desk suite); `LauncherPieceView(model:geometry:ink:font:missing:)`; `enum LauncherArt { case sprite(String), image(URL), appIcon(URL), linkGlyph }` with `static func art(for: LauncherButton, images: LauncherImages, resolver: AppResolving) -> LauncherArt` (part 1 never returns `.sprite`).

- [ ] **Step 1: Write the failing tests:** `pieceIsUnplacedByDefault`, `firstAddPlacesAtFirstFreeCorner` (bottom left taken → bottom right; message `"Placed at bottom right. Move it under Where each piece sits."`), `everyButtonIsAClickArea` (3 buttons → 3 `launcherButton` elements keyed "0" to "2"; gaps are not), `takesClicksWithTheSwitchOff` (`DeskPieceClicks` off → still clickable), `artPrecedence` (image beats app icon; missing image name → app icon; link → glyph), `missingTargetClickOpensSettings` (an app button with only `target` → drawn dimmed, click → Settings at `.launcher` with that index), `twoFingerMenuHasLauncherSettings`.
- [ ] **Step 2:** expect FAIL.
- [ ] **Step 3: Implement.** Hover glows (glow color, else the ink), click dips then launches through `LauncherApps.open`; `.missing` dims and opens Settings; `.failed` posts the standard Sanduhr toast with `displayName`. No tilt, no style on this piece.
- [ ] **Step 4:** expect PASS; also `./test.sh --filter DeskHitTestTests` and `--filter DeskArrangementTests` still pass.
- [ ] **Step 5: Commit** `feat(mac): the Launcher piece on the Desk`.

### Task 5: Settings ▸ Launcher

**Files:**
- Create: `mac/Sources/Sanduhr/Views/LauncherSettings.swift`, `mac/Sources/Sanduhr/Views/LauncherAppPicker.swift`, `mac/Sources/Sanduhr/Views/LauncherLinkSheet.swift`
- Modify: `mac/Sources/Sanduhr/Views/SettingsWindow.swift` (`SettingsSection.launcher`, title "Launcher", in the Desktop group after `.widgets`), `mac/Sources/Sanduhr/Models/SettingsIndex.swift` (anchor `desk-launcher`; terms launcher, button, shortcut, app, sprite)
- Test: `mac/Tests/SanduhrTests/LauncherSettingsTests.swift`; update the tests that pin the Desktop group and the section list (`SettingsHomesTests`, `SettingsReachTests`, `MenuTests` as they fail)

**Interfaces:**
- Consumes: `LauncherStore`, `LauncherApps`, `LauncherImages`, `StreamerMode.shared.mask`.
- Produces: `@Observable final class LauncherSettingsModel` (`add(app:)`, `add(link:label:)`, `remove`, `move`, `setImage`, `useAppIcon`, `setLabel`, `setGlow`, `chooseMacApp(at:)`, `setOrientation`, `var status: String?`); `static func rowTitle(_ b: LauncherButton, appName: String?, streamer: Bool) -> String`.

- [ ] **Step 1: Write the failing tests:** `addingPastEightIsRefused`, `addAppSavesOnlyResolvableApps`, `addLinkRefusesHttp`, `moveUpDownReorders`, `removingDeletesUnusedImages` (an image still used by a saved design stays), `windowsOnlyButtonOffersChooseAMacApp`, `streamerMasksLinkRows` (on: `"https://example.test/…"`; off: the full URL), `searchFindsLauncher` (each term reaches `desk-launcher`).
- [ ] **Step 2:** expect FAIL.
- [ ] **Step 3: Implement** the page. Sprite, Behavior, Runs away and Catch difficulty controls are not on the page in part 1.
- [ ] **Step 4:** expect PASS, then the whole `./test.sh`.
- [ ] **Step 5: Commit** `feat(mac): Settings, Launcher`.

### Task 6: Designs, the MCP and saved designs

**Files:**
- Modify: `mac/Sources/Sanduhr/Desk/DeskDesign.swift` (`launcher` leaves `windowsOnlyFields` and `windowsOnlyPieces`; `var launcher: LauncherModel?`; parse through `LauncherFormat`), `mac/Sources/Sanduhr/Desk/DeskDesignApply.swift` (`DeskDesignLook.launcher`), `mac/Sources/Sanduhr/Desk/DeskDesignHandoff.swift` (review lists not-installed buttons), `mac/Sources/Sanduhr/Desk/SavedDesigns.swift` (carry `launcher`; image cleanup), `mac/Sources/Sanduhr/Desk/DeskStateExport.swift` (`launcher`, `sprite_packs`), `mac/integrations/sanduhr_mcp.py` (`DESIGN_WINDOWS_ONLY_FIELDS`/`PIECES` lose launcher; `design_launcher(node, reasons)` mirrors `LauncherFormat`; `get_desk` returns `launcher` and `sprite_packs`; tool descriptions), `mac/integrations/tests/`, `mac/Tests/SanduhrTests/Fixtures/desk-designs/` (+ `expected.json`)
- Test: `DeskDesignTests`, `DeskDesignLibraryTests`, `DeskDesignReviewTests`, `integrations/tests/test_design_launcher.py`

**Interfaces:**
- Consumes: `LauncherFormat.check`, `LauncherModel`, `LauncherApps.resolve`.
- Produces: `DeskDesign.launcher: LauncherModel?`; `DeskDesignLibrary.imagesToDelete(gone:remaining:current:) -> Set<String>`; Python `design_launcher`.

- [ ] **Step 1: Write the failing tests and fixtures:** fixtures `launcher-ok.json` (app by mac_target, link, sprite alive), `launcher-windows-app.json` (AUMID only: ok), `launcher-bad-scheme.json`, `launcher-nine.json`, `launcher-catch-without-runs.json`, `launcher-image-supplied.json` (an image name `get_desk` didn't return: refused "must be the stored image name from get_desk, or null; Claude cannot supply a new image"), each with its verdict in `expected.json`. Swift: `windowsOnlyAppButtonIsKeptAndDimmed`, `reviewSaysNotInstalled` ("Not installed on this Mac"), `savedDesignKeepsLauncher`, `imagesToDeleteKeepsShared`. Python: `test_fixtures_agree` covers the new files; `test_get_desk_lists_launcher_and_sprite_packs`.
- [ ] **Step 2:** `./test.sh --filter DeskDesign` and `python3 -m pytest -q integrations/tests`. Expect FAIL.
- [ ] **Step 3: Implement** both validators to the same verdicts.
- [ ] **Step 4:** expect PASS on both.
- [ ] **Step 5: Commit** `feat(mac): designs and the MCP carry the launcher`.

### Task 7: Dashboard, privacy, reset, smoke and docs

**Files:**
- Modify: `mac/Sources/Sanduhr/Desk/DeskReadyLooks.swift` (Dashboard: launcher at bottom center as on Windows; meetings to Windows' Dashboard place; drop the "no launcher" comment), `mac/Sources/Sanduhr/Services/Reset.swift` (the `deskLauncher` key and the `launcher/` folder), `mac/Sources/Sanduhr/Desk/DeskStateExport.swift` or the debug snapshot (`launcher: {buttons, roaming, guard}`; part 1 writes roaming 0 and guard off), `docs/PRIVACY.md` (one row, spec §10), `mac/README.md` (a "The Launcher" section), `mac/smoke/scenarios/launcher.yaml`, `mac/smoke/selftest` fixtures as needed
- Test: `DeskReadyLooksTests`, `ResetTests`, `ruby smoke/selftest.rb`

- [ ] **Step 1: Write the failing tests:** `dashboardPlacesTheLauncher`, `untouchedIgnoresButtons` (a look still reads untouched after the user edits the launcher), `emptyLauncherHidesWithTheSentence` ("The Launcher needs buttons."), `resetRemovesLauncher`, `snapshotCountsOnly` (no target or label string appears in the snapshot); smoke scenario adds one app and one link button through hooks and checks two `launcher_button` frames in `desk_frames`.
- [ ] **Step 2:** expect FAIL.
- [ ] **Step 3: Implement**, and write the PRIVACY row and README section.
- [ ] **Step 4: The part 1 gate**, from `mac/`: `./test.sh`, `ruby smoke/selftest.rb`, `python3 -m pytest -q integrations/tests`, `./build.sh --debug`. All pass.
- [ ] **Step 5: Commit** `feat(mac): Dashboard gets its launcher back; privacy, reset, smoke`.

---

## Part 2: sprite buttons

### Task 8: One sprite driver for many sprites

**Files:**
- Create: `mac/Sources/Sanduhr/Desk/SpriteActor.swift` (one sprite: its sheet layer, animation, optional `CompanionRoamer`)
- Modify: `mac/Sources/Sanduhr/Desk/CompanionDriver.swift`, `mac/Sources/Sanduhr/Desk/CompanionLayerView.swift`
- Test: `mac/Tests/SanduhrTests/SpriteActorTests.swift`; `CompanionTests`, `CompanionPieceTests`, `CompanionBehaviourTests` unchanged and passing

**Interfaces:**
- Produces: `final class SpriteActor { init(pack: WidgetPack, fitTo: CGSize); func play(_ animation: String, once: Bool); func roam(path: CompanionPath, startAt: Double, speed: Double); func stopRoaming(); var presentationFrame: CGRect; func pause(); func resume(); func tearDown() }`. The companion becomes one `SpriteActor` plus its brain; behaviour unchanged.

- [ ] **Step 1: Write the failing tests:** `fitsToSlotIgnoringPackScale`, `tearDownLeavesNoTimerOrLayer`, `presentationFrameFollowsTheWalk` (injected time).
- [ ] **Step 2:** expect FAIL. **Step 3:** extract. **Step 4:** the new tests and every Companion suite pass.
- [ ] **Step 5: Commit** `refactor(mac): a sprite actor the companion and the launcher share`.

### Task 9: Alive and Active

**Files:**
- Create: `mac/Sources/Sanduhr/Desk/LauncherSprites.swift`
- Modify: `LauncherPieceView.swift`, `LauncherArt` (`.sprite`), `DeskClickLayer.swift` (moving click areas), `LauncherSettings.swift` (Sprite picker with None, Behavior), `DeskStateExport.swift` (roaming count)
- Test: `mac/Tests/SanduhrTests/LauncherSpritesTests.swift`

**Interfaces:**
- Consumes: `SpriteActor`, `CompanionPath`, `CompanionBrain` (read only), `IdleClock`.
- Produces: `@Observable final class LauncherSprites { func sync(model: LauncherModel, packs: [WidgetPack], mood: CompanionMood?, reduceMotion: Bool); var clickFrames: [Int: CGRect] }`; `enum LauncherSpritePlan { static func plan(_ model: LauncherModel, packs:) -> [Int: SpriteRole] }` with `enum SpriteRole { case still, alive, active(start: Double), aliveCapped, aliveNoEdges, missingPack }`.

- [ ] **Step 1: Write the failing tests:** `fourthActiveStaysHome` (4 active → 3 `.active`, 1 `.aliveCapped`; Settings line "Three can roam at once. This one stays home."), `packWithoutEdgesCantBeActive` ("This sprite doesn't walk."), `activeStartsAreSpread` (3 starts distinct and at least a quarter route apart), `missingPackDrawsOtherArt` ("Sprite not installed."), `moodFollowsCompanionOnlyWhileItRuns` (nil mood → content), `reduceMotionKeepsActiveHome`, `clickFramesRefreshWhileMoving` (refresh ≤ 100 ms while any `.active` moves; no refresh timer when none do), `editingButtonsStopsTheirSprites` (remove index 1 mid-roam → its actor torn down, the others keep their positions), `nothingRunsWithoutSpriteButtons`.
- [ ] **Step 2:** expect FAIL. **Step 3: Implement**: alive idles `sit` (`nap` after 20 min idle), hover `cheer` once, click `pop` (else `cheer`); active walks its pack's `roam.edges` on the piece's monitor with 12 s walk / 8 s rest; pauses with the companion's pause rules. **Step 4:** PASS, then the part 2 gate (as Task 7 step 4) plus an idle CPU check by cputime delta with three Active buttons and the companion: within the companion's own budget plus 50 percent.
- [ ] **Step 5: Commit** `feat(mac): sprite buttons come alive and roam`.

---

## Part 3: runs away while you code

### Task 10: The guard

**Files:**
- Create: `mac/Sources/Sanduhr/Models/LauncherGuard.swift`
- Modify: the place `ClaudeCodeGlow` / `AgentTurns` and the watchers publish (subscribe only; no change to their behaviour)
- Test: `mac/Tests/SanduhrTests/LauncherGuardTests.swift`

**Interfaces:**
- Produces: `struct LauncherGuard { static let tail: TimeInterval = 600; static let cap: TimeInterval = 1800; mutating func turnStarted(at:), turnEnded(at:), waitingStarted(id:at:), waitingEnded(id:at:); func isOn(at now: TimeInterval) -> Bool }` on a monotonic clock (`ProcessInfo.systemUptime`-based, injected in tests); `static func hooksCaption(hooksInstalled: Bool) -> String?`.

- [ ] **Step 1: Write the failing tests:** `onDuringATurn`, `offTenMinutesAfterStop` (on at 599 s, off at 600 s), `turnCappedAtThirty` (no Stop → off 30 min after start plus the tail), `waitingCappedAtThirty`, `watcherWaitingTurnsItOn`, `guardSurvivesSleep` (a 2-hour jump → off), `hooksCaption` (missing hooks → "Works best with the Claude Code hooks (Settings ▸ Claude Code).").
- [ ] **Step 2:** FAIL. **Step 3:** implement and subscribe. **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat(mac): the launcher's coding guard`.

### Task 11: The chase and catch difficulty

**Files:**
- Create: `mac/Sources/Sanduhr/Models/LauncherChase.swift`
- Test: `mac/Tests/SanduhrTests/LauncherChaseTests.swift`

**Interfaces:**
- Produces: `struct CatchDifficulty { level: Int (1...5); name: String; dodges: Int; runSpeed: Double; reach: Double; hop: Double; nap: TimeInterval; calm: TimeInterval; reduceMotionClicks: Int; static let all: [CatchDifficulty]; static let defaultLevel = 3 }` with the spec §7 table verbatim (Pushover 1, 1.25, 0.5, 1/8, 120, 1200, 2 · Easy 2, 1.5, 0.75, 1/6, 90, 900, 2 · Fair 3, 2, 1, 1/4, 60, 600, 2 · Slippery 5, 2.5, 1.25, 1/3, 40, 420, 3 · Greased 7, 3, 1.5, 1/3, 30, 300, 3). `struct LauncherChase { enum State { home, fleeing(dodgesLeft: Int), tired(until:), calm(until:), returning } ; mutating func guardChanged(on:at:); mutating func pointerNear(at:) -> ChaseAction?; mutating func clicked(at:) -> Bool (true = open); mutating func tick(at:) }`, `enum ChaseAction { case hop, none }`; `struct ReduceMotionChase { mutating func clicked(at:) -> (open: Bool, line: String?) }`.

- [ ] **Step 1: Write the failing tests:** `tableMatchesSpec` (every value above), `everyStepIsCatchable` (for each level: guard on, a pointer that keeps following → after `dodges` hops the state is `tired` and the next click opens), `napThenRecovers` (not clicked within `nap` → fleeing with full dodges), `calmAfterCatch` (guard stays on → home until `calm` passes), `guardLiftEndsChase` (→ returning, then home), `guardReturnStartsFresh` (dodges reset; a calm button stays calm), `reduceMotionClicks` (Fair: first click → "Ship first? Click again to open.", second within 5 s opens, after 5 s starts over; Greased needs 3), `chaseSurvivesSleep`.
- [ ] **Step 2:** FAIL. **Step 3:** implement. **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat(mac): the chase and its five steps`.

### Task 12: The chase on the Desk

**Files:**
- Modify: `LauncherSprites.swift` (fleeing pace, hop away from the pointer along the route, nap where it stands, walk home), `LauncherPieceView.swift` (Reduce Motion: half opacity, running-shoe badge, the line under the button), `LauncherSettings.swift` (Runs away switch with its caption and the hooks caption; Catch difficulty slider, five steps, step name under it, shown while Runs away is on), `DeskStateExport.swift` (`guard`)
- Test: `mac/Tests/SanduhrTests/LauncherChaseDeskTests.swift`

- [ ] **Step 1: Write the failing tests:** `guardOnSendsRunawaysRunning` (only buttons with `runsAway`), `hopMovesAwayFromPointer`, `twoFingerMenuWorksMidChase`, `missingTargetAndReduceMotionLookDifferent` (badge only on the chase), `sliderHiddenWithoutRunsAway`, `removingAChasedButtonEndsItsChase`, `snapshotGuardIsOnOffOnly`.
- [ ] **Step 2:** FAIL. **Step 3:** implement. **Step 4:** PASS, then the part 3 gate (as Task 7 step 4).
- [ ] **Step 5: Commit** `feat(mac): launcher sprites run away while you code`.

---

## After each part

- By eye on this Mac (dev build rules in `CLAUDE.md`: release app quit, Application Support backed up, never sign in): part 1, an oversized button at 1.6 on a light and a dark wallpaper and the Dashboard look; part 2, a sprite button Alive and Active; part 3, a chase at Pushover, Fair and Greased with Claude Code working, and with Reduce Motion on.
- File the Windows handoff (spec §11) once part 1 is on main: accept `mac_target`, `sprite`, `behavior`, `runs_away`, `catch` and the optional `target`; draw a Mac-only app button dimmed.
