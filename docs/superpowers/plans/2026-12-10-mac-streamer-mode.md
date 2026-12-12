# Mac streamer mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. In this repo a Cart `/take` run executes it: one list item per task.

**Goal:** One switch that turns every account, folder and project name the Mac app shows into a stable codename, ported rule for rule from Windows.

**Architecture:** A pure `CodenameBook` (drawing, rename rules, JSON) under `Models/`, a `StreamerMask` that every name-showing call site goes through, and a `StreamerMode` observable that holds the switch and the book and writes `streamer.json` for the statusline. Surfaces are wired in three groups, then a Privacy page and a reach test that fails CI on any unmarked call site.

**Tech Stack:** Swift 6 / SwiftUI, Swift Testing (`./test.sh`), CryptoKit (`HMAC<SHA256>`), Python 3 statusline (`pytest`).

**Spec:** `docs/superpowers/specs/2026-12-10-mac-streamer-mode-design.md`. Windows reference (read only): `windows-dotnet/src/Sanduhr.Core/Codenames.cs`, `StreamerMask.cs`, `StreamerFile.cs`, `WeatherPicker.cs`, `windows-dotnet/src/Sanduhr.App/Services/StreamerService.cs`, `docs/settings-v2-windows/spec.md` §272-345.

## Global Constraints

- `mac/` only. Never edit `windows-dotnet/`. Never `sed -i` a tracked file (CRLF working tree, LF index).
- Off by default. Manual switch only; no capture detection.
- Display-time masking only: the vault, history and `ProjectNamesChoice` storage are never changed.
- Never masked: MCP answers, CSV exports (caption "Exports keep real names."), songs and artists, Desk messages, weather nicknames, text the user is typing, Claude-written text.
- Meeting titles show "Meeting" while on; the time stays.
- The book is `~/Library/Application Support/Sanduhr/codenames.json`, POSIX mode `0600`, at most 4 MiB, schema version 1. It holds real names and is read by no script.
- `streamer.json` (same folder) holds no real name: `{schema_version: 1, on, accounts: {ref: codename}, shown: [ref]}`, ref = first 8 lowercase hex digits of SHA-256 of the seat's `account_ref`.
- `seats.json` is unchanged.
- Pool, deny list and default allowlist are copied verbatim from `Codenames.cs` (`FirstWords`, `SecondWords`, `DenyPairs`, `DefaultShown`).
- Rename: at most 32 characters, 24 for a Folder. Blank draws a new one.
- Keep SwiftUI bodies small (CI type-checks on macos-15). Tests use made-up names in temp folders. Nothing committed names a home path or a person.
- Every name-showing call site carries `// streamer: masked | key | notname | export | demo — <why>`.

## Review Focus

1. **A damaged or foreign `codenames.json`** (truncated, wrong schema, a 5 MiB file, a bad salt): streamer mode must still mask. Expect bad entries dropped one by one; an unreadable file moved aside to `codenames.json.bad` and a fresh book started. Never a crash, never a real name on screen. Test in Task 1 and Task 2.
2. **Switching streamer mode while Settings, the Desk and the notch are open**: every visible name flips at once without reopening anything. Test in Task 2 (`StreamerMode` publishes; a view model observing it re-renders) and Task 7 (smoke check).
3. **Two real names that differ only in case or spacing** (`Work` / `work `, `~/Code/Alpha` / `~/code/alpha`): accounts and projects key on the trimmed string, so they get distinct codenames; folders key on the lower-cased full path, so they get one. Test in Task 1.
4. **A Rename that would reveal or collide**: a real name, a folder leaf with or without its dot, the Mac user name or full name, a codename already in use in any case. All rejected with the right reason. Test in Task 1.
5. **The statusline when `streamer.json` is stale or broken**: missing file shows the real label; `on: true` with a malformed body, another schema version or no entry for the ref shows no label. Test in Task 3.

---

### Task 1: The codename book

**Files:**
- Create: `mac/Sources/Sanduhr/Models/Codenames.swift`
- Test: `mac/Tests/SanduhrTests/CodenamesTests.swift`

**Interfaces:**
- Produces:
  - `enum CodenameCategory: String, CaseIterable { case account, email, folder, project, skill, repo, runner, host, city, addon }` (raw values are Windows' `Codenames.Id`).
  - `enum CodenameRename: Equatable { case ok, cleared, tooLong, badCharacter, taken, realName, tooLongForFolder }`
  - `struct CodenameEntry: Equatable { category, real, codename: String?, shown: Bool, chosen: Bool }`
  - `final class CodenameBook` with `init(salt: Data, withDefaults: Bool = true)`, `static func new() -> CodenameBook`, `salt`, `count`, `codename(_:_:) -> String?`, `assign(_ category:, _ real:) -> String`, `isShown`, `isChosen`, `setShown(_:_:_:)`, `rename(_ category:, _ real:, to name: String?) -> CodenameRename`, `shuffle(salt: Data)`, `entries() -> [CodenameEntry]`, `var demoted: ((CodenameCategory) -> Void)?`.
  - `enum Codenames` with `saltBytes = 32`, `minSaltBytes = 16`, `schemaVersion = 1`, `fileName = "codenames.json"`, `maxFileBytes = 4 << 20`, `maxChosenLength = 32`, `maxFolderChosenLength = 24`, `firstWords`, `secondWords`, `pool`, `denyPairs`, `defaultShown`, `startIndex(salt:category:real:) -> Int`, `checkChosen(_:category:) -> CodenameRename`, `matchesReal(_:category:real:userNames:) -> Bool`, `statuslineLabel(leaf:) -> String`, `load(from: URL) -> CodenameBook?`, `save(_:to:) -> Bool`.

- [ ] **Step 1: Write the failing tests**

```swift
@Suite("Codenames") struct CodenamesTests {
    let salt = Data(0..<32)
    @Test func poolMatchesWindows() {
        #expect(Codenames.firstWords.count == 14 && Codenames.secondWords.count == 14)
        #expect(Codenames.pool.count == 196 && Codenames.pool.first == "Dune Fox")
        #expect(Set(Codenames.pool).isDisjoint(with: Codenames.denyPairs))
    }
    // Vectors computed from Windows' algorithm with salt 0x00...0x1f; the two platforms must agree.
    @Test func startIndexMatchesWindows() {
        #expect(Codenames.startIndex(salt: salt, category: .folder, real: "/users/demo/code/alpha") == 148)
        #expect(Codenames.startIndex(salt: salt, category: .project, real: "alpha") == 140)
        #expect(Codenames.startIndex(salt: salt, category: .account, real: "Work") == 37)
        #expect(CodenameBook(salt: salt, withDefaults: false).assign(.account, "Work") == "Mesa Owl")
    }
    @Test func assignIsStableUniqueAndOverflows() { /* same input twice → same name; 197 names → the 197th ends " 2"; never equals its own real name ignoring case */ }
    @Test func caseAndSpacingKeys() { /* "Work" and "work " → two codenames (keys trimmed, case kept); folder keys are given lower-cased by the caller */ }
    @Test func renameRules() {
        let b = CodenameBook(salt: salt, withDefaults: false)
        _ = b.assign(.folder, "/users/demo/.claude-work"); _ = b.assign(.project, "alpha")
        #expect(b.rename(.project, "alpha", to: String(repeating: "x", count: 33)) == .tooLong)
        #expect(b.rename(.folder, "/users/demo/.claude-work", to: String(repeating: "x", count: 25)) == .tooLongForFolder)
        #expect(b.rename(.project, "alpha", to: "a\u{200B}b") == .badCharacter)
        #expect(b.rename(.project, "alpha", to: "claude-work") == .realName)   // a folder leaf without its dot
        #expect(b.rename(.project, "alpha", to: "ALPHA") == .realName)
        #expect(b.rename(.project, "alpha", to: "  ") == .cleared)
        #expect(b.rename(.project, "alpha", to: "Quiet Lake") == .ok && b.isChosen(.project, "alpha"))
    }
    @Test func defaultsAreShown() { #expect(CodenameBook(salt: salt).isShown(.project, "sanduhr-meters")) /* and the other DefaultShown entries, copied from Codenames.cs:332 */ }
    @Test func shuffleKeepsChosenAndShown() { /* after shuffle: chosen and shown entries survive, others redraw, salt changes */ }
    @Test func roundTripAndTrust() { /* save → load equal; file mode 0600; a file over 4 MiB, a salt under 16 bytes, an unknown schema → nil; one bad entry among good ones → that entry dropped, rest kept */ }
}
```

The `matchesReal` user-name inputs come from the caller (`NSUserName()`, `NSFullUserName()`); the book's rename takes them through an injectable `userNames: [String]` property so tests pass made-up ones.

- [ ] **Step 2: Run to verify they fail**

Run: `cd mac && ./test.sh --filter Codenames`
Expected: FAIL, `CodenameBook` not found.

- [ ] **Step 3: Implement `Codenames.swift`**

Port `Codenames.cs` method by method. `startIndex` = HMAC-SHA256(key: salt, message: UTF-8 of `category.rawValue + "\u{1F}" + real`), first 4 bytes big-endian as `UInt32`, modulo `pool.count`. JSON layout identical to Windows' `ToJson`/`FromJson` (salt as base64). `save` writes atomically, then sets `0600`.

- [ ] **Step 4: Run to verify they pass**

Run: `cd mac && ./test.sh --filter Codenames`
Expected: PASS.

- [ ] **Step 5: Commit** — `feat(mac): the codename book, ported from Windows`

### Task 2: The mask and the switch

**Files:**
- Create: `mac/Sources/Sanduhr/Services/StreamerMask.swift`, `mac/Sources/Sanduhr/Services/StreamerMode.swift`
- Test: `mac/Tests/SanduhrTests/StreamerMaskTests.swift`

**Interfaces:**
- Consumes: Task 1's `CodenameBook`, `CodenameCategory`.
- Produces:
  - `struct StreamerMask` with `init(on: Bool, book: CodenameBook?, home: String, userName: String)`, `static let off`, `on`, `name(_ category:, _ real: String?) -> String`, `omit(_ real: String?) -> String?`, `hides(_:_:) -> Bool`, `static func folderKey(_ path: String) -> String` (standardized, `~` expanded, lower-cased), `folder(_ path:) -> String`, `folderName(_ leaf:) -> String` (Project category, lower-cased leaf), `paths(_ text: String?) -> String`, `weatherName(place: String?, nickname: String?) -> String`, `meeting(_ title: String) -> String`, `watchers(_ cards: [WatcherCard]) -> [WatcherCard]` (use the Mac's existing watcher card type from `Services/Watchers.swift`).
  - `@MainActor final class StreamerMode: ObservableObject` with `static let shared`, `@Published private(set) var isOn: Bool` (UserDefaults key `streamerMode`, default false), `func setOn(_:)`, `var mask: StreamerMask`, `var book: CodenameBook?`, `func shuffle()`, `func rename(...) -> CodenameRename`, `func setShown(...)`, and a `supportDir: URL` injected for tests.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func offShowsRealNames() { #expect(StreamerMask.off.name(.project, "alpha") == "alpha") }
@Test func onShowsCodenamesAndShownStaysReal() { /* on: name(.project,"alpha") is a pool name; after setShown it is "alpha" */ }
@Test func folderAndLeafAgree() { /* folder("~/code/alpha") ends with the same codename name(.project,"alpha") returns: one directory, one codename (spec, builder call 3) */ }
@Test func pathsRewritesPosixPaths() {
    let m = mask(home: "/Users/demo", userName: "demo")
    let out = m.paths("see /Users/demo/code/alpha and ~/code/beta and /Volumes/Ext/gamma, user demo")
    #expect(!out.contains("alpha") && !out.contains("beta") && !out.contains("gamma") && !out.contains("demo"))
}
@Test func meetingIsGeneric() { #expect(onMask.meeting("1:1 with someone") == "Meeting" && StreamerMask.off.meeting("Standup") == "Standup") }
@Test func weatherPrefersNickname() { /* nickname wins; else city codename; off → place */ }
@Test func pCodesStayAsTheyAre() { #expect(onMask.name(.project, "p-0123456789") == "p-0123456789") }
@Test func damagedBookStillMasks() { /* write garbage to codenames.json; setOn(true) → file moved to codenames.json.bad, a fresh book, name(.project,"alpha") is a pool name */ }
@Test func switchPublishes() async { /* observe $isOn; setOn(true) delivers true; the book file appears on first on */ }
```

- [ ] **Step 2: Run to verify they fail** — `./test.sh --filter StreamerMask`, FAIL.
- [ ] **Step 3: Implement** `StreamerMask` as a port of `StreamerMask.cs` with POSIX path rules (`~`, `/Users/<name>`, `/Volumes/<vol>`), plus `meeting`. A `p-` followed by ten hex digits is treated as not a name. `StreamerMode` creates the book on first `setOn(true)`, saves after each assign through a debounced write, and moves an unreadable file aside to `codenames.json.bad`.
- [ ] **Step 4: Run to verify they pass** — PASS.
- [ ] **Step 5: Commit** — `feat(mac): the streamer mask and switch`

### Task 3: `streamer.json` and the statusline

**Files:**
- Create: `mac/Sources/Sanduhr/Services/StreamerFile.swift`
- Modify: `mac/integrations/sanduhr_statusline.py` (`seat_label`, around line 363), `mac/Sources/Sanduhr/Services/StreamerMode.swift`
- Test: `mac/Tests/SanduhrTests/StreamerFileTests.swift`, `mac/integrations/tests/test_statusline_streamer.py`

**Interfaces:**
- Consumes: `StreamerMode`, the seat list from `Services/SeatSnapshots.swift` (`Seat.accountRef`, `Seat.label`).
- Produces: `enum StreamerFile { static let fileName = "streamer.json"; static func ref(_ accountRef: String) -> String; static func payload(on: Bool, seats: [Seat], mask: StreamerMask) -> Data; static func write(...) }`; `StreamerMode` calls `write` on every switch change, assign, rename, shown change and seat change, once the book exists.

- [ ] **Step 1: Write the failing tests** — Swift: the payload's `accounts` maps `ref(accountRef)` → the account codename; a shown account is in `shown` and not in `accounts`; the bytes contain no seat label and no folder path. Python (temp `SANDUHR_SUPPORT_DIR`): missing file → real label; `on: false` → real label; `on: true` → codename; shown ref → real label; malformed JSON, `schema_version: 2`, or `on: true` with no entry → `None`.
- [ ] **Step 2: Run to verify they fail** — `./test.sh --filter StreamerFile` and `python3 -m pytest -q integrations/tests/test_statusline_streamer.py`, FAIL.
- [ ] **Step 3: Implement** the writer (atomic, `0644`, same folder as `seats.json`) and, in `seat_label`, read `streamer.json` after the seat lookup per the spec's four cases. No network, no new dependency.
- [ ] **Step 4: Run to verify they pass** — both PASS, and `python3 -m pytest -q integrations/tests` stays green.
- [ ] **Step 5: Commit** — `feat(mac): the statusline shows the account codename on stream`

### Task 4: Accounts on every surface

**Files:**
- Modify: the widget account chip (`Views/RootView.swift` and the chip view it uses), the menu bar menu's account rows (`Models/SanduhrMenu.swift`, `Services/AccountMenu*` if present), the Accounts page (`Views/SettingsWindow.swift` credentials page), the Desk's Claude line (`Desk/DeskMeters.swift:20,130-151`).
- Test: `mac/Tests/SanduhrTests/StreamerAccountsTests.swift`

**Interfaces:**
- Consumes: `StreamerMode.shared.mask.name(.account, label)`.

- [ ] **Step 1: Failing tests** — the menu model built with an on-mask lists account codenames and no label; the Desk Claude line text uses the codename; with the mask off both show labels. Where a view has no testable model, extract a small `func displayLabel(_ label: String, mask: StreamerMask) -> String` next to it and test that.
- [ ] **Step 2: Verify fail.**
- [ ] **Step 3: Implement**, adding a `// streamer: masked — account label on screen` marker at each site. The text field where the user edits an account label stays real (`// streamer: notname — user is typing it`).
- [ ] **Step 4: Verify pass**, then the full `./test.sh`.
- [ ] **Step 5: Commit** — `feat(mac): account labels become codenames on stream`

### Task 5: Usage, Mods and folders

**Files:**
- Modify: `Views/UsageSettings.swift:518` (Overview), `Views/UsageHistoryViews.swift:66,213,227,245` (Trends, Sessions, session tooltips, Sessions CSV), `Views/UsageMetersViews.swift:58,102` (Meters CSV), `Views/ModsSeatRepoSections.swift:30` and `Views/ModsSeatSections.swift` (Largest projects, work-seat names), `Services/ClaudeCodeFolders.swift:35-38` call sites that show `~` paths in Settings.
- Test: `mac/Tests/SanduhrTests/StreamerUsageTests.swift`

- [ ] **Step 1: Failing tests** — a session row in `names` mode shows `folderName(leaf)`; in `full` mode shows `folder(path)`; a `p-` row is unchanged; the tooltip's working path is `nil` while on; the Sessions and Meters CSV writers produce real names while on, and the export button's caption reads "Exports keep real names." while on.
- [ ] **Step 2: Verify fail.**
- [ ] **Step 3: Implement** with markers (`masked`, `export`, `notname` for `p-` rows).
- [ ] **Step 4: Verify pass**, full suite.
- [ ] **Step 5: Commit** — `feat(mac): Usage and Mods show codenames on stream`

### Task 6: Notifications, watchers, meetings, weather and packs

**Files:**
- Modify: `Services/AgentNotificationsWiring.swift` (pass a masking `projectName` into `AgentTurns`), `Services/AgentNotifier.swift:51-70`, `Services/Watchers.swift` and `Services/BandFile.swift:111-113` (cards on screen and in `band.json`), the meetings line in `Desk/NotchContent.swift:152-157` and the Desk meetings piece in `Desk/DeskModel.swift`/`Desk/DeskSupport.swift`, the weather piece (`Desk/DeskWeatherView.swift`) and the place search (`Desk/WeatherSettings.swift`), companion and widget packs made here (Windows 4.7 `AddOn`).
- Create: `mac/Sources/Sanduhr/Desk/WeatherPicker.swift` (port of `WeatherPicker.cs`)
- Test: `mac/Tests/SanduhrTests/StreamerSurfacesTests.swift`, `mac/Tests/SanduhrTests/WeatherPickerTests.swift`

**Interfaces:**
- Produces: `enum WeatherPicker { static func labels(for results: [WeatherPlaceResult], mask: StreamerMask) -> [String] }` (use the Mac's existing place-result type).

- [ ] **Step 1: Failing tests** — a finished-turn notification body built while on contains the project codename and "4m 12s"; `band.json` written while on carries masked watcher titles and runner codenames; the notch and Desk meeting lines read "Meeting" with their times; the weather piece shows the nickname else the city codename; place search results read "Illinois, United States", numbered "Springfield, Illinois, United States (2)" style when two read the same (copy Windows' exact numbering format from `WeatherPicker.cs`), a place with neither region nor country keeps its codename, and searching writes nothing to the book.
- [ ] **Step 2: Verify fail.**
- [ ] **Step 3: Implement** with markers. A notification already delivered stays as it was in Notification Center (documented in Task 8).
- [ ] **Step 4: Verify pass**, full suite, `ruby smoke/selftest.rb`, and `node integrations/band-fixtures/generate.ts --check` if `band.json`'s shape moved (it should not).
- [ ] **Step 5: Commit** — `feat(mac): notifications, watchers, meetings and weather on stream`

### Task 7: The Privacy page, the switches and the indicators

**Files:**
- Modify: `Views/SettingsWindow.swift:13-17` (add `case privacy` after `notifications`), `Models/SettingsIndex.swift` (entries with synonyms "streamer", "privacy", "codename", "obs", "stream"), `Models/SettingsNames.swift` (copy), `Models/SanduhrMenu.swift` (a Streamer mode toggle and the "Streamer mode on" status line), `Views/RootView.swift:101` (widget context menu toggle; eye-slash on the account chip with accessibility label "Streamer mode on").
- Create: `mac/Sources/Sanduhr/Views/PrivacySettings.swift`, `mac/Sources/Sanduhr/Views/StreamerBanner.swift`
- Test: `mac/Tests/SanduhrTests/PrivacySettingsTests.swift`, plus `MenuTests` and `SettingsReachTests` updates; smoke scenario `mac/smoke/scenarios/streamer.yaml`

- [ ] **Step 1: Failing tests** — the menu model has the toggle and status line; Settings search finds Privacy by each synonym; the Show the real name list built while on shows codenames only; Rename surfaces each `CodenameRename` reason as a line of copy; Shuffle asks first and Cancel changes nothing; each page that masks something carries the banner.
- [ ] **Step 2: Verify fail.**
- [ ] **Step 3: Implement.** Page content: the switch, one line on what it covers, the "What streamer mode cannot hide" list (the spec's non-goals in the app's voice), Show the real name (rows: codename, checkbox, Rename…), Shuffle codenames…. Keep each SwiftUI body small; split rows into their own views.
- [ ] **Step 4: Verify pass**, full suite, `ruby smoke/selftest.rb`; with the debug hooks on, a smoke run toggling streamer mode with Settings, the Desk and the notch open shows no sentinel name.
- [ ] **Step 5: Commit** — `feat(mac): Settings, Privacy and the streamer mode switches`

### Task 8: The reach test, the sweep and the docs

**Files:**
- Create: `mac/Tests/SanduhrTests/StreamerReachTests.swift`, `mac/Tests/SanduhrTests/StreamerSweepTests.swift`
- Modify: `docs/PRIVACY.md` (Mac rows for `codenames.json` and `streamer.json`, and the cannot-hide list), `docs/mac-widgets-spec.md:460` (drop "No streamer mode on the Mac"), `mac/README.md` (feature line)

- [ ] **Step 1: Write the reach test** — scan `mac/Sources` for the name-showing APIs (account `label`, `CCProjectName.displayName`, `projectName(`, meeting `.title`, weather `place`/`city`, watcher `title`, `ClaudeCodeFolders` display paths, `UNMutableNotificationContent` body); every hit must have a `// streamer:` marker on its line or the line above. The builder tunes the API list; the test's own list is the contract.
- [ ] **Step 2: Write the sweep** — with the mask on and fixtures using the sentinel real name `qxSentinel`, build every masked surface's model (menu, Usage rows, notification body, `band.json`, notch line, Desk Claude line, Privacy list) and assert `qxSentinel` appears in none.
- [ ] **Step 3: Run** — `./test.sh --filter Streamer`; fix any unmarked site the reach test finds (mark it with the right kind, masking it if it shows a name).
- [ ] **Step 4: Reset** — add a case to the existing Reset tests: after the records part runs over a temp support folder holding `codenames.json` and `streamer.json`, neither exists (Reset already empties the folder; this pins it).
- [ ] **Step 5: Docs**, then the full gate: `./test.sh && ruby smoke/selftest.rb && python3 -m pytest -q integrations/tests`.
- [ ] **Step 6: Commit** — `test(mac): streamer mode reach and sweep; privacy docs`

Release bits (the version bump, What's New card, CHANGELOG under `## Unreleased (mac)`) are left to the ship step, after 2.50.0 (PR #567) lands, so the version doesn't collide.
