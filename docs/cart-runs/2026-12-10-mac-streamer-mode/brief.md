# Run Brief: mac-streamer-mode

## Ask
"overnight, take it" (after "approved, write the plan").

## Source
- **Kind:** plan file
- **Location:** `docs/superpowers/plans/2026-12-10-mac-streamer-mode.md`, implementing `docs/superpowers/specs/2026-12-10-mac-streamer-mode-design.md` (approved by Este 2026-12-10).

## Intent
Mac streamer mode, ported rule for rule from Windows: one switch turns every account, folder and project name the app shows into a stable codename.

## Done when
- All eight plan tasks are merged on `cart/mac-streamer-mode`, each with its own tests green.
- On the integration branch: `cd mac && ./test.sh && ruby smoke/selftest.rb && python3 -m pytest -q integrations/tests` passes.

## Out of scope
- The version bump, What's New card and CHANGELOG entry: they wait for 2.50.0 (PR #567).
- Anything in `windows-dotnet/`. Pushing, PRs, dashboard task status.

## Inferred
- Every item is `go`: none touches money, sign-in, secrets or deploys (D1).
- The items run in plan order, each depending on the one before (D2).
- Workers run in the `bulk` tier on Sonnet, at high effort for tasks 1, 2, 7 and 8 and medium for the rest (D3).

## Mode
Unattended: the ask says "overnight". Auto mode was on at the preflight.
