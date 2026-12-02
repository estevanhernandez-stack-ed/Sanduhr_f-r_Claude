# Run List: mac-desk-looks-2-49

Every item: read the plan task it names in `docs/superpowers/plans/2026-11-24-mac-desk-looks.md` (its Global Constraints
and Review Focus apply to every item) and the spec `docs/superpowers/specs/2026-11-24-mac-desk-looks-design.md`. A Desk
with no look applied and the glow off draws and saves as 2.48.0. Never `sed -i` a tracked file. Never touch
`windows-dotnet/`. Nothing committed names a home path or a person. Keep SwiftUI bodies small (macos-15 CI). Tests use
made-up data in temp folders.

Verify for every item: its filter, then `cd mac && ./test.sh && ruby smoke/selftest.rb && python3 -m pytest -q integrations/tests`
(items 3 and 7 also `./build.sh --debug`).

- [ ] **1. Glow in the design format, both validators**
  Spec ref: plan Task 1; design §7 "The design field"
  What to build: `DeskGlow`, `DeskDesign.glow`, `DeskDesignLook.glow/glowStrength`, keys `inkGlow`/`inkGlowStrength`,
  merge/changes/write/snapshot, state export, Python MCP fields/schema/get_desk, SetupPrompt, six shared fixtures. Size M.
  Acceptance: Done when the plan's Task 1 tests pass in Swift and pytest, and the whole suite passes.
  Verify: as above
  Stop class: go

- [ ] **2. The message color follows the ink; agent Apply matches the preview**
  Spec ref: plan Task 2; design §3 and §5 "Agent designs"
  What to build: `DeskDesignLook.messageColor` written from `ink`, in the snapshot; Desk-design previews leave the notch
  text alone (`DeskInkPreview.notchFollows`). Size S.
  Acceptance: Done when the plan's Task 2 tests pass and a layout-only design leaves `messageColor` untouched.
  Verify: as above
  Stop class: go

- [ ] **3. Drawing the glow and its Settings**
  Spec ref: plan Task 3 Steps 1-5; design §7 "Drawing" and "Settings"
  What to build: `DeskGlowStyle`, the blurred copy in `DeskInk`, frame padding, the message forced to glow, Desk Look's
  Neon glow switch and strength slider, Desk Message's covered row. Size M. (Step 6, the cost check, is the run lead's
  at close-out.)
  Acceptance: Done when the plan's Task 3 tests pass, frames with the glow off equal 2.48's, and the debug build builds.
  Verify: as above, plus `./build.sh --debug`
  Stop class: go

- [ ] **4. The five looks and the fit**
  Spec ref: plan Task 4; design §3 and §4
  What to build: `DeskReadyLook(s)` with the five as the design's table, `DeskWallpaperReading`, `DeskLookFit` (fit,
  untouched, WCAG luminance and contrast). Size M.
  Acceptance: Done when the plan's Task 4 tests pass, including Review Focus 1, 3 and 4.
  Verify: as above
  Stop class: go

- [ ] **5. Reading the wallpaper**
  Spec ref: plan Task 5; design §4 "What gets read"
  What to build: `DeskWallpaperReader` (madesktop thumbnail, HEIC primary image, protected folders never read, 48 px
  thumbnail, per-anchor luminance) and `DeskWallpaperCache`. Size M.
  Acceptance: Done when the plan's Task 5 tests pass with images made in the test.
  Verify: as above
  Stop class: go

- [ ] **6. Applying a look and Put my Desk back**
  Spec ref: plan Task 6; design §5
  What to build: `DeskLookApplier`, `recordBefore(fromLook:)`, `extendBefore`, the look caption, the debug hook
  `look <id>` and `state.yaml` `desk.look/glow/glow_strength`. Size L.
  Acceptance: Done when the plan's Task 6 tests pass, including Review Focus 2 and 5, and the smoke selftest passes.
  Verify: as above
  Stop class: go

- [ ] **7. The Looks section in Settings**
  Spec ref: plan Task 7; design §6 "Settings"
  What to build: `DeskLooksSection`, `DeskLookCard`, `DeskLookCardModel`, the section first on Desk Layout, search words.
  Size M.
  Acceptance: Done when the plan's Task 7 tests pass and the debug build builds.
  Verify: as above, plus `./build.sh --debug`
  Stop class: go

- [ ] **8. Start with a look, in setup**
  Spec ref: plan Task 8; design §6 "Setup"
  What to build: `SetupChoices.look`, the strip of compact cards, apply after the Desk is switched on. Size S.
  Acceptance: Done when the plan's Task 8 tests pass and setup with no pick behaves as 2.48.
  Verify: as above
  Stop class: go

- [ ] **9. 2.49.0 release rows**
  Spec ref: plan Task 9; design §8
  What to build: Info.plist 2.49.0/72, the `desk-looks` card and its WhatsNewTests lines, CHANGELOG `## Unreleased (mac)`,
  README, PRIVACY sentence, a smoke section. Size S.
  Acceptance: Done when WhatsNewTests pin the card and the whole suite, selftest and pytest pass.
  Verify: as above
  Stop class: go
