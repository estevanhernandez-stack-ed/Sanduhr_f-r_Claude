# Run List: mac-sanduhr-desk-2-50

Never `sed -i` a tracked file (CRLF working tree). Never touch `windows-dotnet/`. Nothing committed names a home path or a person. Keep SwiftUI bodies small (macos-15 CI).

Verify for every item: `cd mac && ./test.sh && ruby smoke/selftest.rb && python3 -m pytest -q integrations/tests`.

- [x] **1. Display-only rename to Sanduhr Desk**
  Spec ref: brief Inferences 1-2; Windows rename rules, decision zmezsctIX2PjrKaLpmFg
  What to build: `CFBundleDisplayName`, `AboutInfo.name`, the Quit item (menu model, app menu, Settings window and its help and label, Settings search), the setup trademark line, the theme agent prompt, the Keychain label for new items, `THIRD-PARTY-NOTICES.txt`, `mac/README.md` title, the cask's `name`, plus the tests and smoke fixtures that pin these. Size S.
  Acceptance: Done when no Mac source, test, fixture or cask string says "Sanduhr für Claude" except historical CHANGELOG lines, and the bundle id, the `.app` name, the feed and the cask token are unchanged.
  Verify: as above
  Stop class: go

- [x] **2. Looks Ice and Dashboard**
  Spec ref: `windows-dotnet/src/Sanduhr.App/Desk/Looks/ice.json`, `dashboard.json`
  What to build: two `DeskReadyLook`s in `DeskReadyLooks.swift`, all ten pieces named, Fold kept; `DeskReadyLooksTests` updated for seven. Size S.
  Acceptance: Done when both looks apply through the existing gallery and tests, and the existing five are unchanged.
  Verify: as above
  Stop class: go

- [x] **3. Release bits for 2.50.0**
  Spec ref: repo CLAUDE.md "Gotchas, Mac"
  What to build: `mac/Info.plist` 2.50.0 build 73, a What's New card plus its `WhatsNewTests` lines, a CHANGELOG entry under `## Unreleased (mac)`. Size S.
  Acceptance: Done when the whole suite passes.
  Verify: as above
  Stop class: go
