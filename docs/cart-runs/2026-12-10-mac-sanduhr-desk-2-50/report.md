# Run Report: mac-sanduhr-desk-2-50

**Tally:** 3 of 3 done, attended, on `feat/mac-sanduhr-desk-2.50`. Nothing pushed.

**Verification:** `./test.sh` 4090 tests passed; `ruby smoke/selftest.rb` 1112 checks passed; `pytest integrations/tests` 389 passed; `./build.sh --debug` builds Sanduhr Desk 2.50.0 (73).

## What shipped

1. **Rename to Sanduhr Desk.** `CFBundleDisplayName`, About, the Quit item (app menu, menu model, both Settings windows, Settings search), the setup trademark line, the theme agent prompt, the Keychain label for new items, the notices, the mac README and the cask's `name`. Unchanged: the bundle id, `CFBundleName` "Sanduhr", `Sanduhr.app`, Sparkle, the cask token, the MCP name.
2. **Looks Ice and Dashboard**, seven looks in all: [fold, ice, terminal, editorial, marquee, quiet-corner, dashboard]. Gallery, setup strip and debug hooks read `DeskReadyLooks.all`, so they picked the new ones up.
3. **2.50.0 release bits:** Info.plist 2.50.0 (73), What's New card `sanduhr-desk` (opens Desk Layout) with its test lines, and a CHANGELOG entry under `## Unreleased (mac)`.

## Decisions made in the run

- Ice's first two ink stops are lighter than Windows' (#9d6ef0, #5f86ff). At #3a63e0 the fit put Ice on a plate over a near-black wallpaper (2.89:1 against the 3:1 floor). The "Ice gradient" ink preset keeps the original stops. (dashboard decision kthggQc6YLCiLW7raT9K)
- Dashboard: meetings take the launcher's spot, the system font, light ink with a dark lightInk, plates on.
- `fontsShipOnMacOS14` skips the system font and bundled families, which are registered at launch, not in tests.

## For release

- `homebrew-tap`: carry `name "Sanduhr Desk"` over from `docs/distribution/sanduhr.rb` when the cask is updated.
- `mac/release.sh` titles a fallback release "Sanduhr for Mac $VERSION". It was left alone; only CI's workflow names releases normally.
- Existing Keychain items keep the old label in Keychain Access. That's cosmetic, since lookups use service and account.

## Next

Push the branch and open the PR (waiting on Este), then dispatch the 2.50.0 release once it merges.
