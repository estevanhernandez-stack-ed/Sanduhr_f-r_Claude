# Run Report: mac-desk-looks-2-49

9 merged, 0 held, 0 parked, 0 stopped.

## Ready to push
- **Integration branch:** `cart/mac-desk-looks-2-49` (base `6eab0ecf` on `docs/mac-desk-looks-design`, which sits on
  `main` `16df3f9c`). Worktree: `~/.cwt/sanduhr-f-r-clau-mac-desk-looks-2-49/int`. Nothing touches `windows-dotnet/`.
- **Commits** (each item merged locally after its own checks):
  - `4a0385a4` the design, `6eab0ecf` the plan
  - `2da5e1f8` glow in the Desk design format (Swift and the Python MCP, six shared fixtures)
  - `3720dc85` an applied Desk design colors the message as its preview did; the preview leaves the notch alone
  - `96daa801` the Desk's neon glow: the blurred copy, the Desk Look switch and slider
  - `9777ad5f` five ready-made looks and the fit to the wallpaper
  - `8862b58d` reading the wallpaper's brightness (protected folders never opened)
  - `d543f718` one-click apply and Put my Desk back (judgment-tier worker; the lead broke `extendBefore` and saw
    `flipThreeThenPutBack` fail)
  - `4c6b0312` the Looks gallery on Settings, Desk Layout
  - `e649e883` Start with a look in setup
  - `18a139b1` 2.49.0 build 72: What's New `desk-looks`, CHANGELOG `## Unreleased (mac)`, README, PRIVACY, smoke §82;
    `8a480c99` the lead's CHANGELOG corrections
  - `7565e840` after the live check: a card's look name is its title, the clock box shows a time, and the card's
    map slants as the Desk does (D12)
- **Checks on the integration branch:**
  - `./test.sh`: 4086 tests in 438 suites passed (4088 after `7565e840`).
  - `ruby smoke/selftest.rb`: 1112 checks passed.
  - pytest: 389 passed, 261 subtests.
  - `./build.sh`: built, universal (`x86_64 arm64`), 2.49.0 build 72; unsigned here, as expected with no signing
    identity on this Mac (CI signs).
  - Every item was also checked on its own branch, and the lead re-ran each item's own tests before merging.

To push:
```bash
git -C ~/.cwt/sanduhr-f-r-clau-mac-desk-looks-2-49/int push -u origin cart/mac-desk-looks-2-49
gh pr create --base main --head cart/mac-desk-looks-2-49 --title "Mac 2.49.0: ready-made Desk looks and the neon glow" --body-file <body>
```
Commit this run folder with the PR, with its `state.json` paths changed to `~`. The local `docs/mac-desk-looks-design`
branch is contained in it and can be deleted after the merge.

## Live check (done with the owner, after the run)
The dev build ran on the real Desk, then the release app and every Desk setting were restored and compared with the
backup.
- **The glow's cost:** cputime over 60 s on Marquee, glow off vs on at 1.0: +0.02 points, under the 0.3 budget.
- **The Looks gallery** was checked on the dev build over the real wallpaper; the owner approved the Quiet corner card.
- **Owner feedback:** the look names drawn inside the card maps read like Desk pieces. Fixed in `7565e840` (D12).
- **Not eyeballed:** the setup window at its new 640 pt height (D10).

## Parked / Stopped
None.

## Decisions to skim
`decisions.md`, D1 to D11. The ones with stakes:
- **D8:** the undo rules. A look extends only a look's snapshot; otherwise it starts a fresh one, so there is always
  a way back.
- **D5:** the glow takes no layout room (one full-screen window per display), so the plan's padding step was not
  needed.
- **D6:** light and dark wallpapers on two displays fall through to the plate; the mid-gray band where neither ink
  works exists only for Terminal.
- **D10:** a picked look in setup shows a "What happened" pane on Continue.

## Your tree
Untouched; you're on `docs/mac-desk-looks-design` (spec and plan). This run folder ships with the PR.
