# Notes for certification — reviewer letter (v5.0.0.0)

> Paste the block between the `---` markers into Partner Center → Submission options → Notes for certification.
> This field never goes through the Store Listing Console API, so it is confirmed in Partner Center or not at all.
>
> Framing: a feature release under a new product name, with no new destination, no new capability and no new library.
> Three things the reviewer meets first: the listing's product name changes to Sanduhr Desk in this submission, the
> submission carries an arm64 package beside the x64 one, and the one new disclosure is local: Claude Code's hook, when
> the user installs it, writes one small file per event under `%USERPROFILE%\.sanduhr`, which Sanduhr reads and deletes.
> The manifest changes only its version and the product name wherever it appears.

---

```
Hello reviewer,

This updates v4.9.0.0: same Identity (626LabsLLC.SanduhrfrClaude) and
Publisher CN. The product is renamed Sanduhr Desk (name reserved
2026-12-02); the listing's product name changes in this submission, and
the manifest changes only its version and the product name. The only
capability is still runFullTrust. No telemetry.

New package: an arm64 build beside the x64 one, same code and manifest.

New in 5.0.0.0: a Windows notification or a Desk card when Claude Code,
Codex or the Antigravity CLI finishes a long turn. Codex and Antigravity
turns come from the logs 4.9 already reads. For Claude Code, only if the
user installs Sanduhr's hook, the hook writes one small file per event
under %USERPROFILE%\.sanduhr: the event, the project folder, the session
id and the time, never a prompt or a reply. Sanduhr reads each file and
deletes it. The privacy policy gains a paragraph. Also new: six
ready-made Desk looks and a neon glow, drawn locally.

To review: Settings > Notifications shows each switch; Settings > Desk >
Looks applies a look in one click, and Put my Desk back undoes it.

No new network destination and no new library.

Everything from 4.0 is preserved (10.1.4.4): the trademark disclaimer,
burn-rate projection and pacing, the Privacy page, tool-strip navigation
with accessible names, and dialogs legible in light and dark mode.

"Claude" and "claude.ai" are trademarks of Anthropic PBC, "Codex" is a
trademark of OpenAI, and "Antigravity" is a trademark of Google LLC, used
nominatively. Sanduhr Desk is an independent third-party tool, not
affiliated with or endorsed by Anthropic PBC, OpenAI or Google LLC.

Estevan Hernandez
626 Labs LLC
```

---

## Pre-submission sanity check (v5.0.0.0)

- [ ] First line names the live version (4.9.0.0); confirm in Partner Center before pasting
- [ ] Version lockstep: csproj trio + `<Identity Version>` = `5.0.0.0`; `Sanduhr.Mcp.csproj` at 5.0.0
- [ ] `Package.appxmanifest` declares `runFullTrust` only; `git diff v4.9.0 -- windows-dotnet/src/Sanduhr.App/Package.appxmanifest` shows only the version, the two display names, the startup task's display name and the description's product name
- [ ] Both packages from the `v5.0.0` release draft in the one package slot: `windows-dotnet/dist/Sanduhr-Store-x64-v5.0.0.0.msix` and `windows-dotnet/dist/Sanduhr-Store-arm64-v5.0.0.0.msix`
- [ ] The listing's Product name switched to Sanduhr Desk in this submission (store-listing-console `apps/sanduhr`, `[product_names]`)
- [ ] The hosted privacy policy (626labs.dev/privacy.html#privacy-sanduhr) carries the Agent notifications paragraph (`docs/store/hub-privacy-5.0.0.md`) before commit; its check command returns 2 or more
- [ ] Store listing copy that names Codex or Antigravity carries their trademark lines
- [ ] `dotnet test windows-dotnet/Sanduhr.slnx` green
- [ ] The paste block is under Partner Center's 2000-character cap for Notes for certification

## Source

Follows [`reviewer-letter-4.9.0.0.md`](./reviewer-letter-4.9.0.0.md).
