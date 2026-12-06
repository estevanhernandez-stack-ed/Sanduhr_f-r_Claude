## Sanduhr Desk 5.0 (Windows)

**Download:** [`626Labs.Sanduhr-win-Setup.exe`](https://github.com/estevanhernandez-stack-ed/Sanduhr_f-r_Claude/releases/download/v5.0.0/626Labs.Sanduhr-win-Setup.exe) for x64, or [`626Labs.Sanduhr-win-arm64-Setup.exe`](https://github.com/estevanhernandez-stack-ed/Sanduhr_f-r_Claude/releases/download/v5.0.0/626Labs.Sanduhr-win-arm64-Setup.exe) for Arm PCs (per-user install). **On 3.8 or later, you don't need to download anything:** Sanduhr fetches this update in the background and offers **Restart to update** when it is ready. **Microsoft Store installs update through the Store**, which serves each PC the package for its processor. The `.msix` files on this page are unsigned build artifacts and will not install by double-click; see [INSTALL.md](https://github.com/estevanhernandez-stack-ed/Sanduhr_f-r_Claude/blob/main/INSTALL.md).

### Sanduhr für Claude is now Sanduhr Desk

Same app, same data: your settings, your history and your sign-in stay where they are. The title bar, the tray tooltip and Settings ▸ About carry the new name. On the GitHub build, the Start menu and desktop shortcuts and the Installed apps entry become "Sanduhr" when the update installs.

### What's new

- **Know when your agent is done.** A Windows notification, a card on the Desk, the glow or a taskbar flash when Claude Code, Codex or the Antigravity CLI finishes a long turn, and when Claude Code is waiting on you. It names the agent, the project and how long the turn ran, never anything that was said. It's all in the new Settings ▸ Notifications.
- **Update the Claude Code hook** in Settings ▸ Claude Code to get Claude Code's notification and Desk card. The older hook keeps lighting the glow as before.
- **Six ready-made looks for the Desk.** Settings ▸ Desk ▸ Looks: Quiet corner, Ice, Marquee, Terminal, Editorial and Dashboard, each previewed over your own wallpaper. One click puts a look on, and Put my Desk back returns the Desk you had, however many you try.
- **A neon glow for the Desk's ink**, in the ink's own colors, under Settings ▸ Desk Look ▸ Ink and color.
- **Native on Arm PCs.** An arm64 build ships beside the x64 one, on the Store and as its own GitHub installer with its own update feed. An Arm PC on the x64 GitHub build is told once where the native installer is.
- **Settings is grouped for every agent:** an Agents group (Sources, Accounts, Claude Code, Notifications) and a Pacing & usage group (Usage, Alerts, Publish usage).

Nothing new leaves your PC: 5.0 adds no destination, no capability and no library. The Claude Code hook writes one small file per event under `%USERPROFILE%\.sanduhr`, and Sanduhr reads and deletes it; what that file holds is listed in the [privacy policy](https://github.com/estevanhernandez-stack-ed/Sanduhr_f-r_Claude/blob/main/docs/PRIVACY.md).

### Known issues

- Store installs: if the update won't install (error 0x80073D02), restart Windows and try again.
- Setup.exe is not code-signed, so SmartScreen shows "Windows protected your PC" on first install: More info → Run anyway. The Microsoft Store package is the signed path.

Full changelog: [CHANGELOG.md](https://github.com/estevanhernandez-stack-ed/Sanduhr_f-r_Claude/blob/main/CHANGELOG.md)

"Claude" and "claude.ai" are trademarks of Anthropic PBC, "Codex" is a trademark of OpenAI, and "Antigravity" is a trademark of Google LLC, used nominatively. Sanduhr Desk is an independent third-party tool, not affiliated with, endorsed by, or associated with Anthropic PBC, OpenAI or Google LLC.
