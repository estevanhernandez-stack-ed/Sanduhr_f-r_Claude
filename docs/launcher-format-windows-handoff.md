# Launcher button format: what Windows needs to accept

For the Windows agent. The Mac Launcher (2.5x, PRs #583 and #584, part 3 in progress) widened the shared
button format. Windows still refuses the new members, so a design made on a Mac opens on Windows without its
launcher. Nothing on the Mac waits on this; it is parity work for when Windows picks it up.

Source of truth, in this order: the spec `docs/superpowers/specs/2026-12-15-mac-desk-launcher-design.md`
§5 (the format), §6 and §7 (what the new fields do), and the Python validator `design_launcher_button` in
`mac/integrations/sanduhr_mcp.py`, which the Mac's `LauncherFormat.check` matches. The shared fixtures are
`mac/Tests/SanduhrTests/Fixtures/desk-designs/launcher-*.json`, with verdicts in that folder's
`expected.json` under `cases`.

## The button, after the change

`desk_launcher` in `settings.json` and `launcher` in a design stay one shape. A button had
`{kind, target, image, label, glow}`. It now has five more members:

| Member | Value | Absent means | Meaning |
|---|---|---|---|
| `mac_target` | a Mac bundle id, like `com.example.notes` | no Mac app | The Mac's app for an `app` button. Windows keeps it and never opens it. |
| `sprite` | a sprite pack id, `^[A-Za-z0-9._-]{1,64}$` | no sprite | Sprite art. An id this machine doesn't have installed is not a refusal: the button draws its other art. |
| `behavior` | `still`, `alive` or `active` | `still` | Still art, an animated sprite in its slot, or a sprite that walks the Desk edges. |
| `runs_away` | `true` | off | The button runs from the pointer while you're coding (spec §7). |
| `catch` | a whole number 1 to 5 | 3 | How hard it is to catch. Only with `runs_away`. |

`target` changes too: **an `app` button may leave it out when it has a `mac_target`.**

## Rules both validators keep

The reasons are the exact strings the Mac and the Python MCP return, so the shared fixtures pass unchanged.

| Case | Field | Reason |
|---|---|---|
| An app with neither target | `buttons[i].target` | `an app needs a target, a mac_target or both` |
| A link with a `mac_target` | `buttons[i].mac_target` | `a link has no mac_target` |
| A link with no `target` | `buttons[i].target` | `a link needs a target` |
| `mac_target` empty | `buttons[i].mac_target` | `Choose an app.` |
| `mac_target` over 255 bytes (UTF-8) | `buttons[i].mac_target` | `That app ID is too long.` |
| `mac_target` with other than ASCII letters, digits, `-`, `.` | `buttons[i].mac_target` | `An app ID has letters, digits, - and . only.` |
| `mac_target` with one part | `buttons[i].mac_target` | `An app ID has at least two parts, like com.example.app.` |
| `mac_target` with an empty part | `buttons[i].mac_target` | `An app ID has no empty part.` |
| `sprite` not a string of the pattern above | `buttons[i].sprite` | `must be an installed sprite pack id, or null` |
| `behavior` not one of the three | `buttons[i].behavior` | `must be still, alive or active` |
| `runs_away` not a boolean | `buttons[i].runs_away` | `must be true or false` |
| `catch` not a whole number 1 to 5 | `buttons[i].catch` | `must be a whole number from 1 to 5` |
| `catch` without `runs_away: true` | `buttons[i].catch` | `needs runs_away` |
| `behavior` other than `still` without a sprite | `buttons[i].behavior` | `needs a sprite` |
| `runs_away: true` without a sprite | `buttons[i].runs_away` | `needs a sprite` |
| An unknown member | `buttons[i]` | `unknown member 'x'; a button has kind, target, mac_target, image, label, glow, sprite, behavior, runs_away and catch` |
| A button that isn't an object | `buttons[i]` | `must be an object with kind, target, mac_target, image, label, glow, sprite, behavior, runs_away and catch` |

The bundle id checks run in the order listed and stop at the first that fails. `catch` is checked for range
and for `runs_away` separately, so a bad `catch` without `runs_away` gets both reasons. A JSON `true` is not
a number for `catch`; `4.0` is 4.

What a parsed button keeps, as `expected.json` shows: `behavior` only when it isn't `still`, `runs_away`
only when true, `catch` only when `runs_away` is on and the value isn't 3.

## What changes on Windows

1. **`DeskDesign.ParseButton`** (`Sanduhr.Core/DeskDesign.cs`): accept the five members and the optional
   `target` with the rules above, and widen both member lists in its reason strings. `LauncherTarget.Validate`
   still judges `target` when it is present. The Mac only checks a Windows `target` loosely (not empty, at
   most 260 UTF-16 units, no control characters: `launcher_windows_target_problem`) and passes an AUMID
   through untouched (`launcher-windows-app.json`), so Windows' own check stays the stricter one.
2. **`LauncherModel.FromJson` and `ToJson`** (`Sanduhr.Core/LauncherModel.cs`): today a button without a
   usable `target` is skipped and the new members are dropped on load, so saving the Launcher once strips a
   Mac design's buttons. Keep every member through load and save, and keep a Mac-only app button.
3. **Drawing a Mac-only app button**: draw it dimmed, the way a missing target draws, and a click opens
   Launcher settings at that button (spec §4, "A missing target").
4. **`sprite`, `behavior`, `runs_away`, `catch`**: keep them, and draw such a button as its other art
   (Still) until Windows chooses to build sprite buttons and running away. Those are parity items, not part
   of this handoff.
5. **Fixtures**: run the shared `launcher-*.json` cases through `DeskDesign` with the verdicts in
   `expected.json`. Both are `DeskDesign.cs` and `LauncherModel.cs`, which `Sanduhr.Mcp.csproj` already
   source-links, so no new file joins the MCP allowlist.

## Done when

- The 12 `launcher-*.json` fixtures get the `expected.json` verdicts from Windows' `DeskDesign`.
- A design with a Mac-only app button opens on Windows with its launcher, that button dimmed.
- Loading and saving the Launcher keeps `mac_target`, `sprite`, `behavior`, `runs_away` and `catch`
  unchanged.
