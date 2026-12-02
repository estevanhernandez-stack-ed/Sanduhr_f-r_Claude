# Run Brief: mac-desk-looks-2-49

## Ask
"proceed": run the approved plan `docs/superpowers/plans/2026-11-24-mac-desk-looks.md` unattended, local branches
only, nothing pushed until the owner says so.

## Source
- **Kind:** a plan file written by superpowers:writing-plans from an owner-approved design.
- **Where:** plan `docs/superpowers/plans/2026-11-24-mac-desk-looks.md`; spec
  `docs/superpowers/specs/2026-11-24-mac-desk-looks-design.md` (approved 2026-11-24). Items are the plan's Tasks 1 to 9,
  one to one.

## Intent
Mac 2.49.0: five ready-made Desk looks made for the Mac (Fold, Terminal, Editorial, Marquee, Quiet corner), applied in
one click from Settings or setup, fitted to the wallpaper's brightness, undone by Put my Desk back, plus a neon glow on
the Desk's ink. A Desk with no look applied and the glow off behaves as 2.48.0.

## Done when
- Items 1 to 9 are merged on `cart/mac-desk-looks-2-49`.
- `cd mac && ./test.sh`, `ruby smoke/selftest.rb` and `python3 -m pytest -q integrations/tests` pass there.
- `./build.sh` builds.
- Close-out: the glow cost measured (plan Task 3 Step 6) and each look seen on the owner's real Desk, with the Desk backed
  up and restored per the repo's dev-build rules.

## Out of scope
- The `auto`/`light` ink words and judging agent designs against the wallpaper (design §10).
- An agent listing or applying looks through the MCP.
- The release itself, and any push.
- `windows-dotnet/` (read only).

## Inferred
- Base: `docs/mac-desk-looks-design` at `6eab0ecf` (the spec and plan commits on top of `main` `16df3f9c`). The run's PR
  will carry the spec and plan with the code.
- Version 2.49.0 build 72 (design §8).

## Mode
Unattended (the ask, and the late window: 21:38). Auto mode is on.
