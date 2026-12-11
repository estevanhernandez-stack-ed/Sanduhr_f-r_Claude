# Run Brief: mac-sanduhr-desk-2-50

**Ask (verbatim):** "now for Sanduhr, we need to get even with windows again and move on to Sanduhr Desk" / "Take it, Sanduhr Desk" / "attended, go"

**Source:** parity audit of Windows 4.8 to 5.0 against `mac/Sources` (this session); Este's rename ruling (dashboard decision B032enYlKb2geBgik5Ix).

**Intent:** the Mac catches up with Windows 5.0's name and looks. It ships as Mac 2.50.0.

**Done when:** the Mac calls itself "Sanduhr Desk" everywhere it names itself; the Ice and Dashboard looks apply from the Looks gallery alongside the five it has; `./test.sh`, `ruby smoke/selftest.rb` and `python3 -m pytest -q integrations/tests` pass; 2.50.0 carries its What's New card and its CHANGELOG entry under `## Unreleased (mac)`.

**Out of scope:** streamer mode and codenames, and the weather search on stream (next minor, needs a spec); the Keep on top pin look; the VS Code extension's name; anything in `windows-dotnet/`.

**Inferences:**
- Display-only rename, mirroring Windows (decision zmezsctIX2PjrKaLpmFg): `CFBundleDisplayName` becomes "Sanduhr Desk", `CFBundleName` stays "Sanduhr". The bundle id, the `Sanduhr.app` file name, the Sparkle feed, the cask token and the MCP server name are unchanged. "Sanduhr" stays the short name in running text. (from this session's decision log)
- The Keychain item label applies to new items only; lookups use service and account. (from KeychainStore.swift)
- The Mac has no Launcher piece, so Dashboard puts meetings at bottom center where Windows has the launcher. The Mac has no "auto" ink, so Dashboard uses a light ink, a dark `lightInk` and plates. (from DeskReadyLooks.swift and the Windows look json)
- Fold stays, giving seven looks. (from the ask)

**Mode:** attended (Este, 21:11, after the late-window prompt).
