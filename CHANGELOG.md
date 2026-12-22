# Changelog

## v5.0.0 — 2026-12-06

### New

- **Know when your agent is done.** A Windows notification, a card on the Desk, the glow or a taskbar flash when Claude Code, Codex or the Antigravity CLI finishes a long turn, and when Claude Code is waiting on you. It names the agent, the project and how long the turn ran ("Codex finished", "your-project, 4m 12s"), never anything that was said. By default the notification and the Desk card are on, the glow and the flash are off, and a finished turn only interrupts when it ran at least a minute and the agent's own window isn't in front; all of it is in the new Settings ▸ Notifications. Codex and Antigravity notify while their source is on in Sources. Antigravity's "finished" arrives about a minute and a half after its last step, because its log has no end marker. A finished glow takes the agent's color from Sources.
- **The Claude Code hook is updated.** Update it in Settings ▸ Claude Code to get the notification and the Desk card: the new hook tells Sanduhr which folder and session an event came from, and when a turn started. It writes the folder and the session, never anything that was said, and it stops writing once 100 signals are waiting. In Settings the piece is now called "Claude Code hook". The older hook keeps lighting the glow as before.
- **Six ready-made looks for the Desk.** Settings ▸ Desk ▸ Looks shows Quiet corner, Ice, Marquee, Terminal, Editorial and Dashboard, each drawn over your own wallpaper. One click puts a look on your Desk: its pieces, their places and sizes, its font and its ink. Your Launcher buttons, your messages, your weather place and which monitor each piece is on stay as they are. A look adapts to your wallpaper: where its ink would be hard to read it turns its plate on or takes automatic ink, and the card says so. Put my Desk back returns to the Desk you had before the first look, however many you try, and a built-in look never takes one of your ten saved designs. Set up Sanduhr offers the same six to start with, in a row you scroll sideways.
- **A neon glow for the Desk's ink.** Settings ▸ Desk Look ▸ Ink and color has Neon glow and a Glow strength slider. The glow is in the ink's own colors, so a gradient ink glows as a gradient, and it covers the message too. It takes the place of the drop shadow: turning one on turns the other off. While it is on, the Desk draws no drop shadow anywhere, drawer labels included. An agent can set it with `glow` in `propose_desk`. Under the desktop icons the glow is one color.

- **Native on Arm PCs.** Sanduhr now ships an arm64 build beside the x64 one, on the Microsoft Store and as a GitHub installer (`626Labs.Sanduhr-win-arm64-Setup.exe`) with its own update feed. The Store serves each PC the package for its processor.
- **An Arm PC on the x64 GitHub build is told once.** A notification, and a line in Settings → About → Updates, link to the release list, where the native installer is.

### Changed

- **Sanduhr für Claude is now Sanduhr Desk.** The widget's title bar, the tray tooltip and Settings ▸ About carry the new name, and so do the Start menu entry and the startup task on the Microsoft Store build. On the GitHub build the Start menu and desktop shortcuts and the Installed apps entry are renamed Sanduhr when the update installs. Same app, same data: your settings, your history and your sign-in stay where they are.
- **The glow's switches moved to Settings ▸ Notifications** and now cover every agent. Where the glow shows moved there too, under Where it shows. With the updated hook, a finished glow waits for a turn of at least a minute; choose "Every turn" under "Only for turns longer than" for the old behaviour. If you already had the glow on, it stays on, with the taskbar flash.
- **The setup window never outgrows the screen.** Its choices scroll when the window would be taller than the screen, and Continue stays in view.
- **Claude Code's idle reminder is its own switch.** With the updated hook, the reminder Claude Code raises about a minute after a turn ends is its own switch in Settings ▸ Notifications, off by default; a permission prompt or a question still counts as waiting on you. If you had "glow when waiting" on, the reminder stays on for you.
- **Settings is grouped for every agent.** The sidebar has an Agents group (Sources, Accounts, Claude Code, Notifications) and a Pacing & usage group (Usage, Alerts, Publish usage); Mods & Widgets sits with Widget and Themes. The Claude Usage page is now called Usage, as on the Mac. Old links and `--settings` arguments open the same places.
- **The Desk's glow spot is called Agent glow**, since it lights for every agent. Privacy's list of switches is headed "What agents can change".

### Fixes

- **Settings and the update toast say when an update installs.** On the GitHub build a downloaded update installs when you choose Restart to update, or the next time Sanduhr starts. Settings ▸ About, the network list, the toast and the privacy page used to say only the click installs it.
- **The session archive list follows Sources.** Switching an agent on or off in Settings ▸ Sources adds or removes its row under Usage ▸ Overview at once, without reopening Settings.
- **Sources names every source.** Its first line and its search result named only Codex.
- **Dialogs can be found and answered by a screen reader or an agent.** Every dialog's window is named for what it asks. A question raised by a checkbox (stop archiving a folder, follow the widget theme, an edit to the followed look) opens after the change, so a UI Automation client is no longer held in its call. The meters switch, the pack switches, Compact mode and the looks in Set up Sanduhr now act when a client toggles them.

## v4.9.0 — 2026-11-17

### New

- **Every agent's activity: Codex and the Antigravity CLI join Claude Code's local burn.** Sanduhr reads their own files on this PC, so there's no sign-in and no network. Codex follows its existing switch in Settings ▸ Usage ▸ Sources; the Antigravity CLI has its own "Activity only" switch there, off by default. The Antigravity IDE's usage can't be read (it keeps protobuf only), and Antigravity's limits aren't visible, so only its activity counts. The widget footer shows each agent's new tokens since the last ingest, about five minutes and one ingest behind Claude Code: "CC +12k  ·  Codex +3k  ·  Agy +1k". On the Local burn page the 30-day strip stacks by agent color, each project row gives each agent's share (a project from one agent other than Claude Code names it: "13.0M (Codex)"), the session ledger labels every session with its agent and has an agent filter (shown when more than one agent is present), and the ledger CSV has an `agent` column at the end of each row. The MCP's `get_local_burn_by_project` adds an `agents` list (project totals from the Vault for the day window, with `agents_from`), only for agents you switch on under Settings ▸ Claude Code ▸ Folders ("Let Claude read Codex's project totals"), off by default. Purging an agent's folder on the Local burn page, or erasing the archive, stops its ingest until you switch its source on again.

## v4.8.0 — 2026-11-12

### New

- **Codex limits, beside Claude's.** Tick Codex in Set up Sanduhr or Settings ▸ Usage ▸ Sources and the widget shows its 5-hour and weekly limits under Claude's, with the same pace marker and burn projection. Sanduhr reads them from Codex's own session logs on this PC (plain and compressed, never `auth.json`), so there's no sign-in and nothing is sent anywhere. Each limit shows "as of" the last time Codex wrote an event, and goes stale after 30 minutes without one unless its reset has passed, when it reads 0%; a stale limit dims, keeps its countdown and draws no pace or burn. The widget stacks Claude, then Codex, each under a header; with Claude alone it looks exactly as it did. Each source has a color, a Primary choice and its own alerts (a stale limit never alerts), and with both on, combined two-tone bars show your primary plan's fill and where the other one is. The tray follows the primary (and says "as of earlier" when that is a stale Codex limit), Desk meter pieces get a Shows setting (Combined, Claude or Codex), and the MCP's `get_usage` and the Claude Code statusline (`cx 5h 40% wk 12%`) include Codex too. Codex history is kept in `history.@codex.json`. Turning off the last source while the Desk is off is refused.

- **Name your own codenames.** In Settings ▸ Privacy ▸ Show the real name, each row has **Rename…**: type the codename you want and press Enter. It has to be unique, up to 32 characters (24 for a Claude Code folder, the most the statusline shows), and never a real name Sanduhr hides (a folder's name counts, with or without its dot, and so does the label the statusline shows for it and your Windows user name), and "dune fox" is taken when "Dune Fox" is. Letters of any script and accents are fine; characters that draw nothing (zero-width, tag, variation selectors, filler and blank glyphs) and private-use ones are refused. Shuffle keeps the codenames you named and redraws the rest, and a blank name draws a new one at once, and a real name that appears later and matches a codename you named gives that row a drawn one. Saving a name you didn't change does nothing. A named codename shows everywhere the drawn one did, including the Claude Code statusline. It's saved on this PC in codenames.json and never sent anywhere.

### Fixes

- **A widget pack zip you made yourself installs.** Install widget from file… now reads the zips Explorer's Send to, Compressed folder, Finder's Compress and zip tools make: compressed, with the pack's folder inside (its name may have spaces, as Finder and Explorer keep it), or with a Mac's hidden `__MACOSX` and `.DS_Store` files, which are skipped. It still holds every file to the same size limits while unpacking, checks each one's checksum, and runs every pack rule, so a zip that fails installs nothing and says why. Packs from the catalog keep their own stricter format (#459).
- **Installing the MCP server checks that it starts.** After Install in Settings ▸ Claude Code, Sanduhr starts the server the way Claude Code will and waits for it to answer, then says so: installed and answering, with its version, or installed but not starting, and why (its launcher is missing, the server file it points to is gone, it stopped at once or didn't answer). Before, a launcher that couldn't start looked to Claude Code like no server at all, and nothing said otherwise (#144).

## Unreleased (mac)

## v2.53.0-mac — 2026-12-22

### New

- **Every design Claude applies is kept.** Before a design from Claude is applied, the Desk it replaces is saved as "Before <name>", and the design itself is kept after. Ten are kept, oldest first, and a pinned one is never dropped. One JSON file each under `~/Library/Application Support/Sanduhr/designs/`, local only, removed by Reset. Put my Desk back and Keep it work as before. The Settings list comes next.

- **Settings, Desk, Designs lists the designs kept.** Each row has Switch to, Rename, Pin or Unpin and Delete, with a line saying what the last one did and a count ("3 designs kept."). It sits under the Looks gallery and Settings search finds it as Designs.

- **Save this Desk.** Settings, Desk, Designs has a **Save this Desk** button: type a name and the Desk as it is now joins the saved designs, so a Desk you tuned by hand is kept without waiting for Claude to replace it. A Desk that is already saved is not saved twice ("This Desk is already saved as ..."), and the same ten-design rule applies, with the new one never the one dropped.

- **Claude can read the saved designs.** `get_desk` now returns `designs`: each saved design's id, name, pinned flag and applied time, newest first. It never includes a design's contents, and the list is empty when none are saved.

- **The Launcher.** Oversized Desk buttons that open an app or an `https://` link, placed like any other Desk piece. Add up to eight in Settings ▸ Launcher: pick an installed app or type a link, give it a label and a glow, and choose your own image for it. An app that is no longer installed draws dimmed and a click takes you to its button in Settings. Claude's designs can carry a Launcher, and the Dashboard look places one at the bottom center (its meetings move off the Desk, as on Windows). Nothing is sent: a link opens in your browser only when you click it.

- **Launcher buttons can have a sprite.** In Settings ▸ Launcher pick any installed sprite pack for a button and set its Behavior. Alive sits in its slot, naps after twenty minutes idle, cheers when you hover and pops as the app opens. Active walks its pack's roam edges along the Desk (twelve seconds walking, eight resting, up to three at once) and a click on it launches wherever it is. Reduce Motion keeps an Active sprite at home. Sprites follow the companion's mood only while the companion runs; Sanduhr adds no timer or layer for a Launcher with no sprite buttons.

- **Launcher sprites run away while you code.** Switch on **Runs away while you code** for a button with a sprite and, while Claude Code works or something waits on you (and for ten minutes after), that sprite leaves its slot and runs the Desk edges. Come near and it dodges along the route; after a few dodges it gets tired and naps where it stands, and a click then opens the app or link (a click on a running one opens nothing). It walks home and stays calm for a while after a catch, and walks home when the guard lifts. **Catch difficulty** is a five-step slider (Pushover to Greased) under the switch. With Reduce Motion nothing runs: the button sits at half opacity with a small running-shoe badge, and clicks ask first ("Ship first? Click again to open."). `state.yaml` gains `launcher.guard`, on or off.

### Changed

- **Settings is grouped as on Windows 5.0.** The sidebar has six groups: General and Privacy; Agents (Accounts, Claude Code, Mods & Config, Notifications); Pacing & usage (Usage, Alerts); Desktop; Widget; Help. The Claude Code group is gone, and search lists pages in the new order. Every page keeps its link and its name.
- **Claude can send the ink words auto, light, dark and theme in a Desk design.** `propose_desk` used to refuse them. Light is white, dark is a near-black, theme is the widget theme's text color, and auto picks dark on a bright wallpaper and light on a dark one. The review says what the word became ("Ink: auto, dark for this wallpaper"), and Apply saves that color, not the word, so the Desk keeps it until the next design. A dark ink also gets a dark blue message color.

## v2.52.0-mac — 2026-12-14

### New

- **Privacy says what leaves your Mac and what agents can change.** Settings ▸ Privacy has two new sections. **What leaves this Mac** lists each destination Sanduhr talks to (claude.ai, Open-Meteo, GitHub for the widget catalog and updates, your own git remote, Claude Code) with when it happens, what it carries and a link to the page that turns it off. **What agents can change** lists every tool of the MCP server, whether it is on, asks first or just reads, and where you decide it. Both are searchable, and tests fail when a network call or a tool is added without a row.

### Changed

- **The widget's pin shows when it is on.** While the widget is pinned, a soft accent chip sits behind the pin, as on Windows, and VoiceOver reads **Keep the widget on top** (**Pin to desktop** in subtle mode) with On or Off. The tooltip says which, and what a click does.

## v2.51.0-mac — 2026-12-13

### New

- **Streamer mode.** One switch, Settings ▸ Privacy (also **Streamer mode** in every Sanduhr menu), turns every account label, Claude Code folder, project, skill, CI runner and weather city Sanduhr shows into a stable two-word codename, and every meeting title into "Meeting". It covers the widget, the Desk, the notch, notifications, the statusline and Settings, and flips at once with Settings, the Desk and the notch open. Live numbers stay. Off by default, and manual: Sanduhr never detects a capture. An eye-slash on the account chip says it is on.
- **Show the real name, Rename and Shuffle.** Privacy lists every name with its codename. Tick one to show it as it is on stream, **Rename…** a codename (up to 32 characters, 24 for a folder; never a real name, never one already in use), or **Shuffle codenames…** to draw new ones, which keeps the codenames you named. A codename stays the same from one launch to the next.
- **The statusline follows.** An account's line starts with its codename while streamer mode is on, from `streamer.json`, which holds no real name. A missing file shows the real label; a file that can't be trusted shows none.
- **What stays real.** Only what is drawn changes: the vault, history and settings keep real names. Exports keep real names (the buttons say so while it is on), and so do what the MCP server answers Claude, text you type and Claude's own words. Privacy lists what streamer mode cannot hide. The codename book, `codenames.json`, holds real names, stays on this Mac, and Reset Sanduhr… removes it with `streamer.json`.

## v2.50.0-mac — 2026-12-11

### New

- **Sanduhr für Claude is now Sanduhr Desk.** The name matches the Windows app: Finder, About, the Quit item and Settings carry it, and so does the Homebrew cask. Same app, same data: your settings, your history, your sign-in and your update channel stay where they are, and the app is still `Sanduhr.app`.
- **Two more ready-made looks: Ice and Dashboard.** Ice writes the message and the clock in Sanduhr's handwriting in a cold violet-to-cyan gradient, with the weather across the corner. Dashboard puts the meters and telemetry in rings, with the clock, your watchers and your meetings, on plates. Both fit your wallpaper and undo with Put my Desk back like the other five.

### Fixes

- **The Desk Layout map no longer draws pieces into each other.** The map shrinks your screen but kept each label at full size, so a bottom-center piece could run into a bottom-right one (Companion into Clock and date). A crowded row's labels now shrink until its pieces clear each other; a row with room is unchanged.

## v2.49.0-mac — 2026-12-03

### New

- **Ready-made Desk looks.** Settings ▸ Desk Layout has a **Looks** gallery of five complete looks, each drawn as a card over your own wallpaper: **Fold** (a slanted stack), **Terminal**, **Editorial**, **Marquee** and **Quiet corner**. One click applies one, and **Start with a look** in Set up Sanduhr picks one with the rest of your choices. A look sets the layout, size, slant, font, ink and plate together, and keeps each piece on the display and source it already had.
- **A look fits your wallpaper.** Sanduhr reads your wallpaper's brightness on this Mac, in memory, and picks dark ink, then the plate if no ink holds, so the type stays readable on a light, dark or mixed wallpaper. Its card says so ("Uses its dark ink on your wallpaper."). Pictures in Desktop, Documents, Downloads and iCloud Drive are never read. Nothing is stored or sent.
- **Put my Desk back.** The Desk from before your first look comes back exactly, the glow and the message color included, however many looks you flipped through. A look you then changed by hand is snapshotted like any Desk. Once it has, the button goes away until the next change.
- **A neon glow for the Desk's ink.** Desk Look has a **Neon glow** switch and a strength slider (20 to 100 percent). It lights the ink in its own color and takes the place of the drop shadow, which switches off while the glow is on. Marquee comes with it on. Claude can set it with `glow` in `propose_desk` (`true`, `false` or a strength from 0.2 to 1.0); `get_desk` reports it.

### Fixes

- **An applied Desk design from Claude now colors the message as its preview did.** Apply wrote the design's ink to the Desk but left the message color behind. It now writes both, and Put my Desk back restores both.
- **A Desk design's preview leaves the notch text alone.** The notch is its own surface, so previewing an ink on the Desk no longer recolors the notch's text or glow outline, and a widget preview restores it.

## v2.48.0-mac — 2026-11-23

### New

- **A sparkline on Codex's cards.** The widget's Codex section draws the same sparkline Claude's cards do, from Codex's own history. It follows the meter history switch for Codex, and demo mode draws a made-up one. Claude's sparklines are unchanged.
- **A Codex limit pulses the Desk.** When a Codex alert fires with the Desk in Alerts' delivery, the Desk meters that show Codex pulse: a meter piece set to Codex, or a Combined piece whose row carries Codex. A Claude-only piece never pulses for Codex. With Desk-only delivery and no piece that shows Codex, the alert stays a banner so it doesn't go quiet. Combined meters now pulse for Claude's alerts too. Quiet hours still hold pulses, and a Mac with only Claude pulses exactly as before.
- **A Codex chip in Combine.** The segment picker has a Codex chip (`cx 5h 40% wk 12%`), written as `codex` in the statusline's `--mine` list, with `nocodex` to turn it off on its own. An older combined statusline keeps its output byte for byte: with neither name in its list, Codex shows when Session or Weekly does, as before. A sheet with Session and Weekly dropped now keeps Codex until its chip is switched off. Update the statusline in Settings ▸ Claude Code to get the new script.
- **Trends includes every agent.** The Usage page's Trends tab counts Codex and the Antigravity CLI beside Claude Code, as Overview and Sessions do: the weekly bars stack by agent in the source colors with a legend, each agent's total is in the chart's accessible name, and top projects merge by name with each agent's share. A week reads "no record" only when every source that counted has a gap in it. With Claude Code alone, Trends is unchanged. Skills stays Claude Code's.

### Changed

- **The Claude Code piece is called "Claude Code hook".** It was "Claude Code glow hook" in Settings, the Install question and Notifications. Settings search still finds it by "glow", and the Install question now reads "Let Claude Code tell Sanduhr when it finishes or needs you?", since the hook notifies, shows a Desk card and glows.

## v2.47.1-mac — 2026-11-23

### Fixes

- **The lock screen helper no longer goes missing without a word.** With **Show a line on the lock screen** on and macOS no longer registering the helper (after the Sanduhr toggle in System Settings, General, Login Items, for example), Settings, Lock Screen read "Off" while the lock screen kept an old line. It now says "The lock screen helper isn't registered, so the lock screen keeps an old line." with a **Turn it on again** button, which registers it the way the switch does and shows what macOS said if it refuses.
- **A notification when the lock screen line stops updating.** When the switch is on and the helper has stopped or isn't registered, a notification says "The lock screen line stopped updating." about 3 minutes after launch or a wake; clicking it opens Settings, Lock Screen. It comes at most once a day, waits for Alerts' quiet hours to end, never shows in demo mode, and uses the alert sound setting. Sanduhr still never registers the helper on its own (#356).

## v2.47.0-mac — 2026-11-22

### New

- **Know when your agent is done.** A macOS notification, a card on the Desk or the notch glow when Claude Code, Codex or the Antigravity CLI finishes a long turn, and when Claude Code is waiting on you. It names the agent, the project and how long the turn ran ("Codex finished", "your-project, 4m 12s"), never anything that was said. Claude Code reports working, finished and waiting; Codex working and finished (an interrupted turn says "Codex stopped"); the Antigravity CLI working and finished, about a minute and a half late because its log has no end marker. Codex and the Antigravity CLI notify while their switch in Settings ▸ Usage ▸ Sources is on, Claude Code while its hook is installed. All of it is in the new **Settings ▸ Notifications**, after Alerts: a switch for the notification, the glow (on finished and on waiting) and the Desk card; "Only for turns longer than" (Every turn, 30 seconds, 1 minute by default, 2 or 5 minutes), which holds back short finished turns while a permission prompt or a question still counts at once; "Not while the agent's app is in front" (a terminal or an editor counts for every agent, and the Codex app for Codex); and an idle reminder for Claude Code, off by default. A finished glow takes the agent's color from Sources. **Try it** shows a sample of each surface whatever the switches say. Quiet hours on Alerts hold the notification and the glow, and the card still updates; Alerts' master switch and delivery route don't apply. Clicking a notification shows the widget. If macOS has not been asked, the page offers **Allow Notifications**; if it was refused, a line says so and links to System Settings, and the glow and the card still work. The card is on the Desk's watchers piece wherever it is placed, and turning its switch off clears every agent's cards. The alert sound setting applies to the notification, and nothing is sent anywhere.
- **The Claude Code hook is updated.** Update it in Settings ▸ Claude Code to get the notification and the card. The hook now has three events (a prompt sent, waiting on you, a turn finished) and tells Sanduhr which folder and session each came from. Claude Code hands every hook its input, which includes the prompt text on a prompt; the hook reads it and keeps only the folder and the session id, in a small owner-only `cc-signal-*.json` file in Sanduhr's folder that Sanduhr deletes as it reads it. It only writes while Sanduhr is running, stops at 100 waiting files, and costs about 50 ms in the background, which Claude Code doesn't wait on. The Stop event also carries the background-work report ("Show Claude Code's background work") in the same one script. Every older hook command reads as Outdated and is rewritten in place by Update; until you update, it keeps lighting the glow as before, with no notification or card. Claude Code's notifications follow the hook alone, not the Claude usage source: a Mac with Claude usage off and the hook in a folder still gets them.
- **Turn cards on the Desk.** A card per agent turn on the watchers piece: "Codex · your-project" with a running time, then "finished" with the duration for about a minute before it fades. A card that loses touch is removed a minute later. Cards stay out of the Claude Code band and are hidden in demo mode.

### Changed

- **The glow's switches now cover every agent.** Settings ▸ Notch ▸ Glow shows the same switches as Notifications ("When an agent is waiting on you", "When an agent finishes", "Not while the agent's app is in front"), saved in the same place, so nothing moves.
- **If you had the glow on, a finished glow now waits for a one-minute turn.** With the updated hook, the finished glow follows "Only for turns longer than", 1 minute by default; choose **Every turn** there for the old behavior. A glow from a hook you have not updated is unchanged until you update. Waiting still glows at once.
- **Claude Code's idle reminder is its own switch.** With the updated hook, the reminder Claude Code raises about a minute after a turn ends is "Remind me when Claude Code has waited a minute for my next prompt" in Settings ▸ Notifications, off by default; a permission prompt or a question still counts as waiting on you. If you had "glow when waiting" on, the reminder stays on for you.
- **The hook's piece is still "Claude Code glow hook" in Settings,** and its consent sheet now says the hook reads the prompt and keeps only the folder and the session.

## v2.46.0-mac — 2026-11-21

### New

- **Codex limits, beside Claude's.** Tick Codex in Set up Sanduhr or Settings ▸ Usage ▸ Sources and the widget shows its 5-hour and weekly limits under Claude's, with the same pace marker and burn projection. Sanduhr reads them from Codex's own session logs on this Mac (plain and compressed, in `~/.codex`, and in the folder `CODEX_HOME` names when the app itself has it set; never `auth.json`), so there's no sign-in and nothing is sent anywhere. An app opened from the Dock doesn't see a `CODEX_HOME` exported in your shell, so a Codex that lives elsewhere is missed until it's in the app's own environment. Each limit shows "as of" the last time Codex wrote an event, and goes stale after 30 minutes without one unless its reset has passed, when it reads 0%; a stale limit dims, keeps its countdown and draws no pace or burn. The widget stacks Claude, then Codex, each under a header; with Claude alone it looks exactly as it did. Each source has a color, a Primary choice and its own alerts (off for Codex until you turn them on in Settings ▸ Alerts, and a stale limit never alerts), and with both on, combined two-tone bars show your primary plan's fill and where the other one is. The menu bar follows the primary and gains a tooltip ("Claude week 40%. Codex week 70%.") only when the other source is further out or a Codex primary is stale. Desk meter pieces get a Shows setting (Combined, Claude or Codex), and `propose_desk` and `get_desk` carry it. The statusline gains `cx 5h 40% wk 12%` while Codex's reading is under 30 minutes old, and the MCP's `get_usage` gains a `codex` block (server 0.6.0-mac). Codex history is kept in `history.@codex.json`, and the statusline and the MCP read `snapshot.codex.json`.
- **Every agent's burn: Codex and the Antigravity CLI join Claude Code on the Usage page.** Sanduhr reads their own files on this Mac, so there's no sign-in and no network. Codex follows its switch in Settings ▸ Usage ▸ Sources; the Antigravity CLI has its own "Activity only" switch there, off by default. Their counts go into the Vault as a root each (`vault/codex`, `vault/antigravity`), with no Keep a record choice to make: they count while the source is on, and keep project names only, never a folder path. The Antigravity IDE's usage can't be read (it keeps protobuf only), and Antigravity's limits aren't visible, so only its activity counts. The widget footer shows each agent's new tokens since the last ingest, about five minutes and one ingest behind ("Updated 4:10 PM · Float · Codex +3.0k · Agy +1.0k"), left out when zero. On the Usage page the 30-day strip stacks by agent color, each project row gives each agent's share (a project from one agent other than Claude Code names it: "13.0M (Codex)"), the Sessions ledger labels every session with its agent and has an agent filter (shown when more than one agent is present), and the ledger CSV has an `agent` column at the end of each row. Erasing an agent's record under Records on this Mac (Settings ▸ Usage) stops its ingest until you switch its source on again.
- **The zstd decoder is built in.** Codex compresses old rollouts to `.jsonl.zst` and macOS has no decoder for it, so Sanduhr now carries zstd's own decompress-only decoder (v1.5.7, BSD licence in the third-party notices). It runs on this Mac, caps what a file may expand to and rejects a damaged or truncated one.
- **The MCP's `get_local_burn_by_project` adds an `agents` list** (project totals from the Vault for the day window, with `agents_from`), only for agents you switch on under Settings ▸ Usage ▸ Sources ("Let Claude read Codex's project totals"), off by default.

## v2.45.0-mac — 2026-11-19

### New

- **The companion lives on the display you put it on.** Settings ▸ Desk ▸ Layout gives the companion a Display picker (Main display, or one display; there is no All displays for it, since there is one companion), and in Arrange Desk you can drag it from one display to another. It roams that display clear of its menu bar and Dock. Unplug the display and it comes to the main display; plug it back in and it returns. A one-display Mac behaves as before, and `propose_desk` with a `monitor` for the companion works the same way ("all" draws it on the main display).

### Fixes

- **Every display's Desk keeps clear of its Dock and notch.** A Desk window on a second display ignored that display's Dock and a notch on it, so pieces could sit under either. It now clears an always-shown Dock at the bottom, left or right of that display, and its notch. An auto-hiding Dock's slide now follows it on every display: with separate Spaces, the pieces on the display the Dock comes up on slide clear as it rises, while the other displays' stay put.
- **Every copy of a piece on All displays takes clicks.** Meeting rows, now playing, a meter row's limit menu and watcher links answered only on the main display's copy. They answer on every display now, and a piece on one display lets clicks through on the other.
- **Slanted stacks click by their shape on every display.** On a second display a tilted stack took clicks in the box around it, empty corners included. It now follows the slant, as on the main display.

## v2.44.0-mac — 2026-11-15

### New

- **The Desk on every display.** Each Desk piece now has a display: the main display, All displays, or one display you pick. Settings ▸ Desk ▸ Layout has a Display picker for each piece, and Arrange Desk runs on every display at once: with more than one connected, a piece's name tag gains Show on (This display or All displays) and you can drag a piece from one display to another. Claude places pieces per display through `propose_desk` with a `monitor` of "main", "all" or an id from `get_desk`, which now lists your displays. A display that is disconnected leaves its pieces on the main display, at the same anchor, until it comes back. Every layout you have now stays on the main display, which is always the display with the menu bar, so nothing moves on update. Extra displays get a plain Desk window; the notch, the Dock follower and the companion stay on the main display. Display ids, sizes and positions are saved on this Mac in the Desk layout and `desk-state.json`, and go to Claude only through the local `get_desk` tool.

## v2.43.2-mac — 2026-11-13

### Fixes

- **An account that expires while Alerts are off is still announced once they're on.** 2.43.1 marked an expired account as announced even when Alerts were off or it was quiet hours, so no banner went out and none ever would. Now an account counts as announced only when its banner is actually sent, so turning Alerts on (or quiet hours ending) brings it at the next check. An account that expired while it was the active one counts as told by its own sign-in prompt, so switching away from it brings no banner.

## v2.43.1-mac — 2026-11-13

### New

- **A notification when an account you aren't using expires.** When claude.ai refuses the saved key of an account other than the one Sanduhr shows, a notification says so once ("Personal: session expired"), and clicking it opens Settings, Accounts, where the account shows Session expired with Sign In Again. Before, only that orange line said so, so you found out when you looked. It follows your Alerts settings like Sanduhr's other gentle banners, with no sound. The active account gets none (its own sign-in prompt asks), demo mode sends none, and an account left expired is not announced again at every launch; signing it in again takes the notification away.

### Fixes

- **Reset and Track my AI usage off stop the per-seat meters at once.** A linked Claude Code folder's meter round that was running when you reset Sanduhr or turned usage tracking off went on asking claude.ai for its remaining accounts; after Reset it even used their saved keys again. Nothing was written, but the requests went out. Now a stopped round asks for nothing more, and it no longer clears the round that starts when usage comes back on (#498).

## v2.43.0-mac — 2026-11-11

### New

- **Export a widget you made.** In Settings ▸ Widgets, a widget made here (a sprite you made, your own art, or one installed from a file) has **Export…**. It checks the pack the way an install does, then saves a zip where you choose, named with the widget's id and version. A pack that fails says why and writes nothing, and a catalog widget has no Export (its zip is the catalog's). The same pack always makes the same zip, and it installs back through **Install widget from file…** as the same pack. Sanduhr writes only where you save: nothing is uploaded.
- **Make a sprite from an animated GIF.** **New sprite from an image…** now takes a `.gif` beside a PNG. Each frame becomes a cell, the walk is tagged with every frame in order and the sit with the first, and the speed comes from the GIF's own frame delays. A GIF with one frame, or frames over 64 pixels on a side, or more than 256 frames, says so and makes nothing. The GIF is read on this Mac, never sent anywhere and never shown to Claude.
- **Make a sprite from an Aseprite export.** Pick the JSON Aseprite writes with File ▸ Export Sprite Sheet and Sanduhr reads that JSON and the one sheet it names beside it, nothing else. Tags named walk, sit, nap, cheer or worry fill those actions with their frames, in the direction Aseprite set, and the speed comes from the frames' durations. Export with Trim and Rotate off, so the frames are one grid of same-size cells. Both files stay on this Mac, never sent and never shown to Claude; a native `.aseprite` file is not read yet.
- **Own art, a column for each growth stage.** On a sprite with two or more stages, **Use my own art…** opens one sheet with a column per stage: its name, the growth it starts at, its current first cell, and **Choose…**. Pick the stages you want, and Apply changes them all at once with one version bump; a stage you leave keeps its art. A sprite with one stage keeps the single file panel. The images stay on this Mac, never sent and never shown to Claude.

## v2.42.5-mac — 2026-11-11

### Fixes

- **An account that needs a new sign-in says so, active or not.** In Settings, Accounts, an account whose saved key claude.ai refused now shows **Session expired** in orange, in the list and on its page, with Sign In Again. Before, only the active account could show it: another account whose key had expired still read **Signed in** in green. Any fetch of the account tells it (its own while active, Following's check, a linked Claude Code folder's meter round); a good answer, a new key, Sign Out or Remove clears it. Nothing extra is asked of claude.ai, so an account nothing fetches keeps what it last showed.

## v2.42.4-mac — 2026-11-10

### Fixes

- **Usage off removes the per-folder meter files too.** With **Track my AI usage** off, Sanduhr already deleted `snapshot.json`. It now also deletes the per-folder `snapshot.<account_ref>.json` files and `seats.json`, and writes none until usage is on again, so a linked Claude Code folder's statusline, meters mod and MCP server find no numbers either. Turning usage on writes them again.

## v2.42.3-mac — 2026-11-09

### Fixes

- **Check an installed MCP server.** In Settings, Claude Code, an installed MCP server row has a **Check** button. It starts the server exactly as that folder's `.claude.json` registers it, the way Claude Code will, and the line under the folder says it starts and answers, with its version, or that it doesn't start and why, with what to do: Update when the row is outdated, or remove it and install again. Before, the check ran only right after an install. Nothing goes over the network.
- **What Install, Remove and Check did shows by the folder.** The line saying what happened used to sit under the whole folder list, out of sight with two folders or more. It now shows inside the box of the folder it is about.
- **An MCP entry that names Apple's python3 stub with nothing behind it reads Outdated.** When the Command Line Tools were removed after the install, the row said Installed, though the stub can only offer to install them. It now reads Outdated, so Update points the entry at the Python 3 Sanduhr found, and neither Check nor the install check ever starts the stub, which would open Apple's install dialog.

## v2.42.2-mac — 2026-11-09

### Fixes

- **Installing the MCP server checks that it starts.** After Install in Settings, Claude Code, Sanduhr starts the server the way Claude Code will, sends it one hello and reads the reply. The line under the folder says it's installed and answering, with its version, or that it doesn't start and why: Python 3 is missing, the server file is missing, it stopped at once, it didn't answer within 15 seconds, or something else answered. Before, a server that couldn't start looked like no server at all in Claude Code, and nothing said so. Nothing goes over the network.

## v2.42.1-mac — 2026-11-08

### Fixes

- **A widget pack zip you made yourself installs.** Install widget from file… now reads the zips Finder's Compress, Explorer and zip tools make: compressed, with the pack's folder inside (its name may have spaces), or with a Mac's hidden `__MACOSX` and `.DS_Store` files, which are skipped. Every file is still held to the 5 MB and 10 MB limits before it is unpacked, never unpacks past its declared size, and is checked by its CRC and every pack rule. Catalog downloads stay as strict as before. 2.42.0's "Pack zips are uncompressed" line is gone, since nothing a person picks is refused for its format now.

## v2.42.0-mac — 2026-11-07

### New

- **Install a widget pack from a zip.** Settings ▸ Widgets has **Install widget from file…**, for packs from a pack maker such as SpriteForge. The zip is the catalog's format, uncompressed: a zip from Finder's Compress is refused, and the sentence says how to make one (`zip -0 -r -D` in the pack's folder). The zip gets the same checks as a catalog download (safe to open, the Sanduhr version it needs, every pack rule), and a pack that fails installs nothing and says why. It installs as your own, listed as made here, and installing the same pack again updates it. A pack of the same id from the catalog is never replaced. A sprite from a file becomes your Desk companion, and the line under the button says where it went. The file is only read: nothing is sent anywhere.

### Fixes

- **Uninstalling the companion clears its pick.** Settings, Desk, Companion kept naming the removed pack, so the Desk drew the first installed sprite by fallback while the picker showed a pack that was gone. The pick now leaves with its pack.

## v2.41.0-mac — 2026-11-05

- **Set up Sanduhr.** One window replaces the welcome sheet's Just the Desk: **A nicer desktop**, **Tidy my files** and **Track my AI usage** are three free choices, shown on a new install and any time from the menu bar item's **Set up Sanduhr…**, Settings, General or the What's New card, and **Continue** applies them (**Not now** and **Cancel** save nothing). Unticking something says what it will do first. **Track my AI usage** off stops every usage request, deletes `snapshot.json` (so the statusline, meters mod and `get_usage` have nothing to read) and keeps your account, its Keychain item and its history; saving a key or signing in turns it back on. **A nicer desktop** off hides the Desk's pieces and leaves the drawer panels showing, with your layout kept. An upgrade keeps what you had: a Mac with an account stays on with usage on, a Mac that chose Just the Desk gets usage off, and only a Mac with neither sees the window. **Design it with an AI chat** (also in Settings, Drawers) copies a prompt that holds no file name, path or usage number, and reads the answer you paste back on this Mac only: one bad field rejects the whole paste and names it, **Preview on my Desk** shows the Desk design as a review, **Use these drawer rules** opens a rules review (nothing moves before Apply), and **Use these drawer settings** applies the look and Tidy choices with an **Undo**. The answer reads on Windows too. For the smoke harness, `setup desktop=on|off usage=on|off` and a `setup:` block in `state.yaml`.

## v2.40.0-mac — 2026-11-05

- **Drawers for your Desktop.** Settings, Drawers, **Drawers on the Desk**, off by default. Drawers are folders that sit on the Desk as panels, each showing a real folder: Sanduhr makes them in `~/Desktop/Drawers` as files first go in (seven by default: Screenshots, Images, Documents, Installers, Archives, Links, Older files), and you can add any folder to look at. **Sort my desktop now** builds a review on the Desk ("N files into M drawers", with Apply, Edit and Dismiss) and nothing moves until you press Apply; a file you drop on a drawer moves at once. The rules run top to bottom, the first match wins, and you can turn them off, reorder them, set Older files' days and add your own by name. Every move is one rename that refuses to replace anything (a clash gets "Report 2.pdf"), so Sanduhr never overwrites, copies across disks or deletes a file; Undo reverses a run from the result bar or from Recent runs, and skips a file that changed since. In a drawer, Return opens, Space shows Quick Look, Command-R reveals, Command-Delete moves to the Trash (the Finder's Put Back works), and the menu renames, folds, hides and sets the look (Solid, Glass, Outline or Bare). Turning Drawers off asks "Put N files back on the Desktop?" and puts every file in the drawers Sanduhr made back; Reset Sanduhr… does the same first. macOS asks once for access to your Desktop folder when you turn Drawers on or press Sort, never at launch; if you say no, Settings, Drawers says so and opens Privacy & Security, Files and Folders. Sanduhr keeps a journal of moves at `~/Library/Application Support/Sanduhr/drawers-journal.json` (owner-only, full paths, the last 50 runs and hand moves for 30 days). No file name is logged, sent or shown to Claude, and the MCP server gains no drawer tool.

## v2.39.3-mac — 2026-11-04

- **The lock screen line's restart is in your hands.** 2.39.2 tried to restart a stopped lock screen helper on its own, and macOS refused it until Sanduhr was allowed again in Login Items, so the lock screen kept an old line. Now Settings, Lock Screen says the helper stopped and lists the steps (switch it off, switch Sanduhr off and on under Login Items, Allow in the Background, which asks for your password, then switch it on), with a button to Login Items. Switching a stopped helper off no longer waits ten minutes, and a refused start shows the same steps instead of "Operation not permitted".

## v4.7.0 — 2026-11-07

**Platform:** Windows (.NET 10 / WPF). Install a widget pack from a zip, and the Desk gets lighter. `Sanduhr.Mcp` to 4.7.0. No new outbound destination and no new capability: the manifest changes only its version.

### New

- **Install a widget pack from a zip.** Settings ▸ Mods & Widgets has **Install widget from file…** under the installed list, for packs from a pack maker such as SpriteForge. The zip is the catalog's format, uncompressed with no folders inside: a zip from Explorer's Send to, Compressed folder is refused, and the line says to export one from a pack maker (#459). The zip gets the same checks as a catalog download (safe to open, every pack rule, the Sanduhr version it needs), and a pack that fails installs nothing and says why. It installs as your own, listed as made here, and installing the same pack again updates it. A pack of the same id from the catalog is never replaced. The file is only read: nothing is sent anywhere. A companion sprite from a file becomes your companion right away, and the line says where it went: on your desk now, or, when the Desk is off or the companion piece is hidden, a line that says so with a button that turns the Desk on or shows the piece in one click. While streamer mode is on, the line shows the pack's codename, as the installed list does.

### Fixes

- **The Desk's glow spot shows its color under your icons.** With the Desk under the icons (on by default), a Claude Code glow on the Desk's spot came out white whatever it meant: the copy under the icons kept the pill's first colors. It now glows in your theme's accent while Claude waits for you and green when a turn is done, as it already did with the Desk above the icons.
- **Sanduhr stays light while a long Claude Code session runs.** Every 30 seconds the widget counts the tokens burned since its last fetch, and it did that by reading every session log changed since then from the first line, a long session's log included (one ran to 650 MB). It now reads each log once and after that only what was added, and takes each log's time from the folder listing instead of asking for every file, of thousands, on its own. On that session the app went from about 10% of one CPU core to about 2%.
- **The Desk under your icons is copied when it changes, not every second.** 4.6.0 copied each widget into the layer below the icons once a second whether or not anything on it had changed, which cost about 2% of one core at rest, twice the 1% the notes said. It now copies right after something on the Desk changes (the clock's minute, a meter, a CPU reading, now playing) and through every frame of an animation, with a check every 5 seconds to catch anything else. At rest the whole app now uses under 1% of one core.
- **The companion follows Windows' animation effects without a restart.** Turning Animation effects on (Settings ▸ Accessibility ▸ Visual effects) sped up the companion's frames, but it stayed in place until Sanduhr restarted. The Desk now lays itself out again when the setting changes, so the companion walks within a second of turning animations on and stands still within a second of turning them off.

## v4.6.0 — 2026-11-03

**Platform:** Windows (.NET 10 / WPF). The Desk sits under your desktop icons now. `Sanduhr.Mcp` to 4.6.0. No new outbound destination and no new capability: the manifest changes only its version.

### The Desk under your desktop icons

- **Your icons and fences draw over the Desk.** The clock, meters, message, now playing, weather and the rest draw below the desktop icons and Fences, with the same soft edges as before. On by default, for existing installs too. **Settings, Desk Look, Desktop icons, Keep the Desk under desktop icons** turns it off and the Desk draws above the icons as it did.
- **Right-click a bare part of a widget for the Desk menu.** A second right-click on a widget opens the menu where you clicked; on an icon or empty desktop you get Explorer's own menu. A left click on now playing still plays or pauses, the weather credit still opens its link, and a drag from a widget starts a selection as on empty desktop.
- **The Launcher and drawers stay above the icons**, so their hover glow, touch and dragging work as before.
- **How it works.** Each widget is drawn into a layer Windows keeps below the icons (DirectComposition under Explorer's desktop window), and a mouse hook watches for left and right presses over the Desk. The hook acts only on a press over a drawn part of a widget; every other press, every move and every key goes on untouched, and nothing is recorded. Where Windows can't host the layer, Sanduhr draws the Desk above the icons and Settings says why.
- **The cost** is about 1% of one CPU core at rest: the Desk is copied into the layer once a second, and every frame while something on it animates.

### Fixes

- A test that signed out the active account waited on a real fetch to claude.ai; it now runs with usage off.

## v2.39.2-mac — 2026-11-02

- **The lock screen line keeps up after an update.** After Sanduhr updated, macOS could stop running the small helper that puts the line on the lock screen while Settings still said On, so the lock screen kept showing an old line (often "Claude usage unavailable"). The helper now leaves a sign each time it runs; when that sign goes quiet, Sanduhr registers the helper again on its own (macOS may ask for your password), Settings, Lock Screen says Stopped with a button to do it by hand, and turning the switch off no longer waits on a helper that isn't running.

## v2.39.1-mac — 2026-11-01

- **Now playing finds its way back.** When the system now playing didn't answer once, often right after the Mac woke, Sanduhr stayed on Music and Spotify only until you relaunched it, and browser tracks and the live bars went quiet. It now checks again after a minute and then every five, and goes back as soon as it answers. The check after a wake also waits a few seconds for the Mac to settle. Settings, Now Playing says why it is on the fallback instead of blaming macOS.

## v2.39.0-mac — 2026-10-31

- **A sprite from your own art.** Settings, Widgets, **New sprite from an image…**: choose a PNG, set the cell size (8 to 64 pixels on a side, the sheet a whole number of cells), and tag cells to walk, sit, nap, cheer and worry. Sit needs a cell and walk needs two or more, in order; an untagged nap, cheer or worry plays sit. Name it and Sanduhr makes the pack (CC0, one stage, `art/sprite.png`), checks it strictly and installs it as a widget made on this Mac only. The picture is copied into the pack's folder and is never sent anywhere or shown to Claude.

- **Claude maps the motion, never sees the art.** With the MCP server installed, `get_desk` lists each sprite made here with its id, name, frame size and cell count, and `propose_sprite_motion` hands Sanduhr the motion fields only: which cells play for each action, the frame rate, the moods. Settings, Widgets shows what changes, **Preview on the Desk** plays it from memory, **Apply** rewrites the sprite's motion (patch version up by one, art untouched) and **Decline** drops it. A suggestion notifies you; it is never applied without the button. Two owner-only files carry it, `sprite-motion-request.json` (deleted when read) and `sprite-motion-result.json`, and Reset Sanduhr… removes them.

- **Now playing bars that move.** Settings, Desk, Now Playing, **Live audio bars**, off by default. Turned on, the Desk's Now playing line shows 16 bars over the position bar that move with how loud the playing app is, and **Gradient bars** blends them across the Desk ink. macOS asks once for System Audio Recording (the grant shows under Privacy & Security, Screen & System Audio Recording, System Audio Recording Only). Sanduhr taps only the playing app and its own helper processes, so a song in Chrome moves them too, and keeps one loudness number in memory: no audio is recorded, saved or sent. The tap goes when you pause, hide the Desk or turn the switch off. If the permission is denied, the line says **Allow in System Settings**. Needs macOS 14.2 or later.

- **A short pause keeps the song.** With **Hide while paused** on, a track you pause stays on the notch and the Desk for 15 seconds before it hides, so a click on the title plays it again. A track that was already paused when Sanduhr started still hides at once.

## v2.38.0-mac — 2026-10-30

- **The system piece.** The Desk can show CPU, memory and disk: place **System** in Settings, Desk, Pieces. It takes the same Bar, Slim, Ring and Ticks styles as the meters, with no pace mark and no warning, because it is a reading and not usage. Sanduhr reads it from the Mac every 5 seconds, only while the Desk shows and the piece is placed, and nothing is sent or stored. Claude can place it and style it with `propose_desk`, where it is the `telemetry` piece, as on Windows.

- **The weather piece.** Settings, Weather: type a city, press **Look up** and pick the place. The Desk's Weather piece shows now, today's range and tomorrow, with the Open-Meteo credit. Two hosts, and only while the Desk shows the piece: `geocoding-api.open-meteo.com` gets the city name you typed, and `api.open-meteo.com` gets the place's coordinates, rounded to about 1 km, every 30 minutes at most. The user agent is `Sanduhr`, nothing is kept in cookies, and there is no account, no key and no Location Services. The place, unit and nickname are saved in your Desk settings; the forecast is not saved. A reading older than 3 hours draws dim. Reset Sanduhr… removes them with the rest.

- **A nickname for the place.** **Show it as** (up to 24 characters) is what the Desk shows instead of the place's name. Neither request carries it. With the MCP server installed, `get_desk` reports the nickname and `propose_desk` can suggest one (`weather {nickname}`); it waits for Apply like any design. The place and its coordinates stay out of what Claude reads, and the system and weather pieces are no longer refused in a design.

- **CI runner cards.** Settings, Watchers, **Show my CI runners' jobs**, off by default. With it on and the Desk showing, Sanduhr asks Docker's local socket (`~/.docker/run/docker.sock`, then `/var/run/docker.sock`) for two things only: the running containers, and the log of each GitHub Actions runner container. It never inspects a container (that answer holds the runner's registration token), and never starts, stops or changes one. Each job gets a card with the runner's name on the Desk's Watchers piece and the notch: a passed one fades, a failed one stays and glows the notch once. Cards live in memory, demo mode hides them, and with **Show watchers above the prompt** on, Claude Code's band gets a runner's kind and state only, never its name. The line under the switch says when Docker isn't running or refuses the connection.

- **Not in this release.** The Now playing bars stay the position bar. Moving bars need Sanduhr to tap system audio, which asks for a new permission, so it waits for your call.

## v4.5.0 — 2026-11-01

**Platform:** Windows (.NET 10 / WPF). Sanduhr works without Claude now: pick a nicer desktop, drawers for your files, your AI usage, or any mix. `Sanduhr.Mcp` to 4.5.0. No new outbound destination and no new capability: the manifest changes only its version.

### Set up Sanduhr

- **One screen of free choices.** A new install opens **Set up Sanduhr**: **A nicer desktop** (the clock, a message and the weather), **Tidy my files** (drawers) and **Track my AI usage**. Tick any mix. Nothing is a one-way door: the tray and Settings open it again, and unticking puts things back.
- **No Claude account needed.** With usage off there is no sign-in screen, no meter and no fetching. The widget hides, the saved `snapshot.json` is deleted and any saved account stays until you remove it. The welcome tour skips the usage steps.
- **Design it with an AI chat.** **Copy prompt** puts a prompt on your clipboard for any AI chat. It asks what you like, then gives you a block to paste back. **Preview on my Desk** shows it first, and nothing is saved or moved until you apply it. The answer can set the Desk and the drawers (rules, look, opacity and arrangement). Sanduhr sends nothing anywhere; you carry the text both ways.
- **The tray when usage is off** shows the Sanduhr hourglass instead of "--", and **Tray shows** hides. Settings, General folds the Tray section to one line with a Set up Sanduhr button.
- Upgrades change nothing and the screen does not open. A What's New card, **Choose what Sanduhr shows**, opens it.

### Drawers

- **Drawers on the Desk.** Settings, Drawers: themed panels on the Desk, each showing a real folder in a **Drawers** folder on your Desktop. They open, fold and hide. Drag files in from Explorer or out again; double-click opens; right-click is Explorer's own menu.
- **Rules sort your Desktop, after you say so.** The built-in rules sort screenshots, pictures, documents, installers, archives, shortcuts and files you haven't changed in a month. The review lists every drawer with a few of its files and what stays on the Desktop, and **Apply** moves them with **Undo** on the bar. Rules read as plain sentences and you can switch each one off. Labels drop `.lnk`, `.url` and `.pif`, as Explorer does.
- **Turning drawers off puts every file back** on the Desktop. Moves are the only thing drawers do: no rule deletes, overwrites or renames a file.
- **Four looks.** **Solid**, **Glass** (Windows' own blur), **Outline** and **Bare**, with an opacity slider, in Settings, Drawers or a drawer's right-click **Look** menu.
- **Placement that behaves.** A dragged drawer snaps to other drawers, the Desk's pieces and the screen edges, and slides off your desktop icons when dropped on them; hold **Alt** to place it freely. **Tidy drawers** lines them up from a corner, with **Undo**. A new drawer finds a free place on its own.

### Fixes

- **The Store update notice no longer names the version you already have.** Windows' Store API reports the installed package, not the incoming one, so 4.0.1 was offered as "Sanduhr 4.0.0 is ready" on a 4.0.0 install. Store installs now read "A Sanduhr update is ready. Restart to update?". The GitHub (Setup.exe) channel still names the version, which it reads from the release feed.

## v2.37.0-mac — 2026-10-29

- **Claude can shape your Desk.** With the MCP server installed, `get_desk` tells Claude how your Desk is set up and `propose_desk` hands Sanduhr a whole look: pieces (place, size, slant, style), font, ink, plate and shadow. The server checks it with the app's own rules and refuses what the Mac Desk can't do with a reason: messages, song looks and themes (they keep their tools), the Windows-only fields, and the system and weather pieces until 2.38.0. A good one waits at the top of Settings, Desk as **Claude suggests a Desk design**, with what it changes. **Preview on the Desk** shows it from memory with your saved settings untouched, **Apply** writes only the settings it changes, and **Dismiss** drops it. A font you lack is named with Claude's link as text, and Apply waits until you install it. No setting lets Claude skip Apply, and the design is held in memory only.

- **Put my Desk back.** Apply saves what it replaces, and Settings, Desk offers **Put my Desk back** or **Keep it** until the next design. One snapshot is kept.

- **What Claude reads of your Desk.** Sanduhr keeps `desk-state.json` in its folder (owner-only, written at launch and when a Desk setting or font changes, only when different): the layout, font, ink, plate and shadow, the font names it can use, and the limits a design must keep. Never usage, message text, paths or account names. **Reset Sanduhr…** removes it.

- **The fold.** Settings, Desk, Slant tilts a whole place, plate and all, from -20 to 20 degrees; negative rises to the right. The pieces at one place share the slant. Arrange Desk outlines and drags the slanted piece, and a straight Desk draws and costs exactly what it did.

- **Meter styles.** The Claude line and the meters take a Style: Bar (as before), Slim, Ring or Ticks. Every style keeps the pace mark and the nearly-full warning, and nothing animates in the new ones. The slant and the style are two more fields of the existing layout setting, so an older build keeps reading the rest.

- **Font packs.** Font packs from the widget catalog load for Sanduhr only, never installed on your Mac, and leave its font lists, the Desk and the message the moment you uninstall them. An updated pack shows its new letters after Sanduhr restarts. Their families join the Desk and widget font lists. A face the system refuses is left out, and the pack's row says so.

- **For the smoke harness.** `smoke/smoke state` has `pending_suggestions.desk`, a flag that is true while a Claude-made Desk design waits. Never its content.

## v4.0.1 — 2026-10-29

**Platform:** Windows (.NET 10 / WPF). A fix release. `Sanduhr.Mcp` to 4.0.1. No new outbound destination and no new capability: the manifest changes only its version.

### Fixes

- **The layout map shows every monitor.** Settings ▸ Desk ▸ Layout map drew the main monitor only, so a Desk placed on another monitor showed an empty map. It now draws each connected monitor where Windows arranges it, each with its own taskbar and the pieces the Desk draws there, captioned with the monitor's name. One monitor looks as before.

## v4.0.0 — 2026-10-28

**Platform:** Windows (.NET 10 / WPF). Settings v2 is the release: Settings rebuilt around what you came to do, with search, a Privacy page that lists every destination, streamer mode, and one theme for the widget and the Desk. `Sanduhr.Mcp` to 4.0.0. **No new outbound destination and no new capability:** the manifest still declares `runFullTrust` only and changes only its version. Settings ▸ Privacy is built from one list a test keeps complete, and three existing items are disclosed for the first time there and in PRIVACY: Google's sign-in page (reached in 3.9 too, where it dead-ended), claude.ai's routines budget and WebView2's SmartScreen.

### Settings v2

- **Grouped by task.** The sidebar runs General, Accounts, Alerts and Privacy, then Usage (Claude Usage, Publish usage), Extend (Claude Code, Mods & Widgets), Widget (Widget, Themes), Desktop (Desk, Desk Look, Message, Now playing, Weather, Watchers, Launcher) and About. Every feature has one home, and every link into Settings (menus, What's New, the tour) lands on its section.
- **Search** finds any setting by what it does and opens the page at the section, with Enter on the first result.
- **Settings ▸ Privacy.** What leaves this PC: each destination, when Sanduhr contacts it, what it carries and the switch that turns it off. What Claude can change: each switch that lets Claude write to your Desk, themes or widgets, and where it lives.
- **Claude Usage** has four views: Meters (the 30-day history, renamed from History, with its CSV export), Overview, Trends and Sessions.
- **Claude Code** shows a card per folder: its linked account, the statusline, the MCP server, the glow hook, "Let Claude read this folder's project totals" and what the folder holds.
- **Mods & Widgets** puts everything installed for Sanduhr and for Claude Code in one list. Sanduhr's own mod and packs switch there; other Claude Code mods show read-only.
- **Updates** (Setup.exe build): Settings ▸ About ▸ Updates has **Check for updates once a day**, on by default; off, Sanduhr asks GitHub only when you press Check now. The Store build shows no switch: the Store keeps Sanduhr up to date.
- **Publish usage** gets **Show a sample**: the next record, built on your PC with the code that sends it, shown and never sent. A redirected publish now fails and says where it was sent.
- Visible focus rings, pressed and hover states on Settings' buttons and toggles, rows that Narrator names, and Settings text at AA contrast in all six built-in themes.

### One theme for the widget and the Desk

- **Desk Look ▸ Match the widget theme ▸ Follow the widget theme**: the Desk draws its colors, gradients, font, plate and shadow from the widget's theme and changes with it. **Match now** copies the theme's look into the Desk's own settings once. The Theme Studio edits a theme's Desk look.
- **Use the theme's colors for the message** (Desk Look ▸ Ink and color): the message draws in the theme's message colors and glow, whether or not the Desk follows the theme. Colored lines draw in the theme's colors too and keep their own for when you turn it off. On for new installs, off after an update so no Desk changes color. A Desk design or an accepted suggestion with colored lines turns it off so its colors show.

### Streamer mode

- **Streamer mode** (Settings ▸ Privacy, also in the tray's and the widget's menus, off by default): accounts, emails, Claude Code folders, projects, skills, repos, CI runners, publish endpoints, the weather place and plugin and pack names show as codenames on the widget, the Desk, the tray and in Settings. Numbers stay. **Show the real name** per name, and **Shuffle codenames**. Claude Code's statusline shows the folder's codename too. What it can't hide is listed under the switch.

### Accounts and Reset

- **Reset Sanduhr…** lists each Claude Code folder that holds Sanduhr's entries with its own checkbox. A folder you untick keeps its entries and the files they run. Each part reports what it couldn't remove.

### Fixes

- **Continue with Google works in the sign-in window.** Google's sign-in opens in a small window of its own that closes itself when it's done, and Sanduhr finishes signing in. Before, Google's last page stayed blank. Continue with email still works.
- Clearing meter history now clears one account: Settings ▸ Accounts ▸ Clear this account's history… acts on the selected account only, and its confirmation names what it removes. (Reset still clears every account's history.)
- Reopening Settings, Claude Code no longer unlinks folders from their accounts or shows "Couldn't save that link." The account list is updated in place, and an empty selection is ignored instead of read as "unlink everything".

## v2.36.0-mac — 2026-10-28

- **Claude can make you a widget.** With the MCP server installed, `propose_widget` hands Sanduhr a pixel-art sprite, a palette or effects presets that Claude wrote as text. It is data only: no PNG, no font, no code, and a theme still goes through `propose_theme`. The server names the pack `my-<id>` and checks it with the catalog's own rules, trademark rule included, before anything is written; a refusal writes nothing. A good one waits in Settings, Widgets as **Review Claude's widget**, with Claude's note, what the widget is and its files. **Preview on the Desk** shows a sprite as the companion, or a palette across the Desk's text, notch and message included, from memory, with your saved choices untouched. **Apply** installs it as a widget made here, **Make it the companion** also picks it, and **Dismiss** drops it. No setting lets Claude skip Apply, and the proposal is held in memory only.

- **Use my own art.** On a sprite made here, **Use my own art…** takes one PNG per stage, checks each one (size, cells, frames) with a sentence when it fails, copies it into the widget's folder and reinstalls the widget as your own, with its patch version up by one. Nothing is sent anywhere.

- **The validator ships with the MCP server.** `widgets/validate.py` now installs beside `sanduhr_mcp.py`, in the app's copy and in `mac/integrations/install.sh`, so `propose_widget` works from an installed build.

- **For the smoke harness.** `smoke/smoke state` has `pending_suggestions.widget`, a flag that is true while a Claude-made widget waits. Never its id or content.

## v2.35.0-mac — 2026-10-28

- **Widgets.** Settings, Widgets lists the signed widget catalog and installs the packs you pick: color themes, message palettes, sprites and effects. Sanduhr reaches GitHub only when the page opens, on **Check the catalog again** and on **Install** or **Update**, checks the catalog's signature and each download's size and SHA-256, and checks every file again on this Mac before the pack is put in place. Installed themes join Settings, Widget, Themes; palettes join the Message editor's Palette menu. Effects packs are listed and don't draw yet. **Reset Sanduhr…** has a **Your widgets** part.

- **A companion on the Desk.** Install a sprite pack in Settings, Widgets; its **Desk Settings…** link opens the **Companion** piece's place on Settings, Desk, where you put it on the Desk and move it. It grows with the days you code (read from Sanduhr Time's day files, or Claude Code activity dates, never tokens), shows your pacing as a mood, reacts when a watcher needs you or passes and when a limit nears, naps when you're away, and roams the Desk edges unless Reduce Motion is on. Demo mode shows the hourglass.

- **OLED care.** A switch in Settings, Desk, off by default. On, the Desk's pieces drift a few points every three minutes, the Desk and the widget dim after five minutes without input, and the Desk's ink never draws pure white. Off, none of it runs. Nothing leaves the Mac.

- **For the smoke harness.** `smoke/smoke state` has a `companion` field (`pack`, `stage`, `mood`, `roaming`) while the piece shows, and `null` otherwise.

## v2.34.0-mac — 2026-10-27

- **Your plan on the widget.** The footer shows your plan as a small label, Max ×20, Max, Team or Pro, and on the Max plans its tooltip rotates through a few jokes every few seconds (Reduce Motion keeps the first). Settings, Accounts shows each account's plan beside its name. Claude Code sessions get it too, through the MCP's `get_usage`. No new request: the plan comes from the organization answer Sanduhr already fetches, and only its name is kept. API and prepaid accounts show none.

## v2.33.1-mac — 2026-10-26

- **Continue with Google finishes inside Sanduhr (#357).** Google's sign-in now opens in a small window of its own and hands the result back to claude.ai, so a Google account signs in like an email one: no browser, no copying cookies. The browser-and-paste steps show up only if Google's page stays blank, and Paste a Key Instead is still at the bottom of the window.

- **Links leave the sign-in window only as web addresses.** A link or popup that goes off the sign-in hosts opens in your browser only when it is an `http` or `https` address; anything else is dropped. The welcome sheet, Settings, Accounts, the setup guide and the privacy page now say Google sign-in works in the window.

- **The lock screen helper under a new name.** The helper that puts the line on the lock screen now registers as `com.626labs.sanduhr.lockscreen`. On a Mac where a development build of Sanduhr had registered it first, macOS kept refusing to start the released helper, and the line never showed. If the lock screen line didn't show for you in 2.33.0, turn Settings, Lock Screen off and on once. A 2.33.0 helper that works keeps working until you do.

## v2.33.0-mac — 2026-10-26

- **A line on the lock screen (#137).** Settings, Desktop, Lock Screen puts one short line under the lock screen clock: an optional prefix, your Claude usage, when it resets, and how many watchers are waiting for you, for example `Desk 3 · Claude 29% · resets 6:10 PM · 1 waiting for you`. Anyone at the screen can read it, so every part passes one filter that drops paths, emails, web addresses, secrets and long tokens; only counts, percents and times get through, and the page previews the exact line. Usage older than 20 minutes reads "Claude usage unavailable". Turning it on asks for an administrator password once, to install a small helper that sets the lock screen message; turning it off takes the line away first, then removes the helper, and a message you had there before comes back. Off by default.

## v2.32.0-mac — 2026-10-25

- **What a session starts with, up top.** The Mods & Config card that estimates what a new Claude Code session loads (skill list, agents, MCP servers, the budget warning) sat inside the Catalog tab, where the window's bottom edge cut it at the default size. It now sits above the Catalog, By Folder and Compare tabs, shows on every tab, and Search Settings finds it (#291).

- **No empty bar on a notchless Notch page.** On a Mac without a notch, with the top-center island off, the Notch page's preview drew an empty dark bar. It now draws the menu-bar strip only when the pill or the camera and mic tab sits on it, and the caption says which switch brings the pill (#290).

- **Demo mode shows the real Accounts page.** With demo mode on, Settings, Accounts draws its full layout over the two sample accounts, the Follow the account I'm using switch included, with every account action inert.

- **For the smoke harness.** `mods-config export`, `export-sample` and `import-sample` open the Export Config and Compare on import sheets; the samples are invented and write nothing. The transcript walks sort paths by their bytes.

## v3.9.1 — 2026-10-24

**Platform:** Windows (.NET 10 / WPF). A patch that fixes widget packs: the themes, palettes and fonts of the packs you install now apply. `Sanduhr.Mcp` to 3.9.1. **No new outbound destination and no new capability:** nothing new is read or sent, the manifest still declares `runFullTrust` only and changes only its version, and the MCP trust boundary is unchanged: the link list and `TrustBoundaryTests` are as in 3.9.0, and the new pack code lives in Core files the server does not link.

### Fixes

- Themes, palettes and fonts from installed widget packs now show in the theme list, the Desk ink presets and the Desk fonts. They installed before, but nothing used them. The Desk and message font lists update when Settings reopens.
- Effects packs install and preview, but nothing draws them yet.
- Removing the theme in use switches to Obsidian at once. That includes deleting the theme file you have selected in Settings ▸ Themes. The switch is only shown, never saved, so a pack that can't be read for a moment doesn't change your choice.
- A pack font Sanduhr can't read is left out of the lists instead of failing when the Desk draws with it.
- Theme Studio: starting from a pack's theme offers a file name that saves a copy (`name`, then `name-2`...), and Save no longer replaces one of your themes you didn't start from.

## v3.9.0 — 2026-10-24

**Platform:** Windows (.NET 10 / WPF). CI watchers is the release: a card on the Desk for every job a GitHub Actions runner on this PC runs, read from the runner containers' logs through Docker's local pipe. `Sanduhr.Mcp` to 3.9.0. **No new outbound destination and no new capability:** Docker's pipe is local to your PC, the manifest still declares `runFullTrust` only and changes only its version, and the MCP trust boundary is unchanged: `Watchers.cs`, which the server already links, gained the board's runner operations, all pure (plain values in, cards out), and the link list and `TrustBoundaryTests` are as in 3.8.0.

### CI watchers

- **Show my CI runners' jobs** (Settings ▸ Desk, off by default): a watcher card for every job a GitHub Actions runner container on this PC runs, however it was started. "Running job" puts it up, the result ends it: passed fades, failed stays and glows once, canceled or skipped fades as finished. The companion cheers a passed job.
- **Local only.** Sanduhr reads the runner containers' log output through Docker's local pipe: no GitHub account, no token, no network. It lists containers and follows logs, and makes no other Docker call; a test pins that, since a runner's settings hold its registration token. Runners are picked by image name, so runners added later show without setup.
- A status line under the switch names the runners it watches, or says Docker isn't running, that Docker answered but refused the request, or that your account needs the docker-users group. Runners scaled from one Compose service (`--scale`) each keep their own card, shown by container name.
- Runner cards never go "lost touch" (a runner is silent while a job runs), start with the job's real start time when Sanduhr opens mid-job, and hide in demo mode.

## v3.8.0 — 2026-10-23

**Platform:** Windows (.NET 10 / WPF). Widgets come to the Desk: signed packs from the 626 Labs catalog, a companion that grows with the days you code, and widgets Claude Code makes with you that install only on Apply. Updates restart on your click. This is the Microsoft Store release: the Store was on 3.7.1, and 3.7.2 shipped on GitHub only, so the Store update carries 3.7.2's fixes too. `Sanduhr.Mcp` to 3.8.0. **One new outbound destination**, GitHub releases of `626Labs-LLC/sanduhr-widgets`, reached only when you open Settings ▸ Widgets or install a pack (PRIVACY has the hosts). No new capability; the manifest still declares `runFullTrust` only and changes only its version.

### Widgets

- **Settings ▸ Widgets** (in the Desk group) lists the widget catalog and the packs you have, with Install, Update and Uninstall. The first packs are the hourglass sprite and the OLED Neon theme, palettes and effects. Themes, palettes and fonts from packs were meant to join the lists you already pick from, and only did in 3.9.1. Effects packs install and preview, but nothing draws them yet.
- **The catalog is signed and every pack is checked again on your PC.** Sanduhr verifies the catalog's ECDSA P-256 signature against a key built into the app before it reads a byte of it, refuses an older catalog served back, checks each zip's size and SHA-256 against the catalog, reads the zip without inflating anything, and runs the whole pack through `PackValidator` before it is renamed into `%LOCALAPPDATA%\Sanduhr\widgets\`. Packs are data only: JSON, PNG and fonts, never code.
- **Only when you ask.** The catalog is fetched when you open Settings ▸ Widgets or press **Check the catalog again**; a pack downloads only on Install or Update. Nothing polls in the background, and no account, cookie or identifier goes with the request (the user agent is just "Sanduhr"). Offline, or with a catalog that fails its check, the page says so and installs nothing.

### The companion

- **A new Desk piece, `companion`,** draws the sprite you pick in Settings ▸ Widgets: pixel art at whole-pixel scale, sitting at its anchor or, with **Let it roam**, walking the edges of its monitor. OLED care's drift and dim apply to it; with Windows' animations off it stays put and animates at 1 frame a second.
- **It grows with the days you code, never with your usage.** Growth reads Sanduhr Time's day files when they are there, otherwise the dates your local Claude Code logs show activity; the hourglass reaches its stages at about 3, 10 and 30 coding days and never goes backwards. Its mood follows your pace (content, focused, worried, exhausted at the limit), and it reacts to a watcher waiting on you or passing, an alert threshold, a reset and 20 minutes away.

### Widgets made with Claude

- **A new MCP tool, `propose_widget`.** Claude Code can design a pixel-art sprite (drawn as text: a palette of up to 16 colors and rows of characters, 8 to 32 pixels a side), palettes or effect presets in conversation. The server builds the pack, names it `my-<id>` so it can never replace a catalog pack, and checks it with the catalog's own rules, the trademark rule included, before anything is written. It never accepts a PNG, a font or code; a theme still goes through `propose_theme`.
- **It previews, then waits for Apply.** A sprite shows as the companion and a palette as the Desk ink, under a bar that says what the widget is and lists its files, with **Apply** and **Dismiss**. Nothing installs until Apply, and **Let Claude change the Desk directly** never covers a widget.
- **Use my own art…** on a sprite made here takes your own PNG sprite sheet per stage, checks it with the pack image rules, and checks the whole pack again. Your art stays on your PC; Claude never supplies an image.
- **The trust boundary, widened on purpose.** `sanduhr-mcp` now source-links 30 Core files (was 27): `PackJson`, `PackValidator` and `WidgetProposal`, all pure (bytes in, findings out). The pixel-sheet rasterizer stays in the app. Still no project or package reference and no network; `TrustBoundaryTests` pins the list and scans the new files for IO, network and process names.

### Restart to update

- **One offer, on your click.** When an update is ready, the toast, the tray and the widget say "Sanduhr 3.x is ready. Restart to update?" On yes, Sanduhr closes its WebView2 browsers and waits for them, then asks the Store to install (Windows shows its own dialog) or applies the downloaded update, and opens again on the new version. If the install fails or you cancel, Sanduhr keeps running and the offer stays. It replaces **Quit and update**.
- **Setup.exe installs update themselves from 3.8.** Before 3.8 the update check only noted a newer release in the log. Now it downloads the release in the background, at most once a day, and joins the same offer. A 3.7.x Setup.exe install needs this release's Setup.exe once.

### The Desk

- **The fold.** A Desk design from Claude Code can slant a stack of pieces from -20 to 20 degrees, plate included, so a left stack and a right stack read as two faces of a fold. Arrange Desk hit-tests, outlines and drags the slanted piece. Older layouts read and write unchanged.
- **Call the weather anything** (#315). Settings ▸ Weather ▸ **Show it as** puts a name of up to 24 characters ("Funky Town") on the weather piece in place of the city. The place search and the forecast never see it, and a Desk design can set it under the same review.
- **Livelier bars.** The bars beside now playing ease up and down, fall at a steady rate and wear peak caps that hold, then drop. **Gradient bars** (Settings ▸ Now playing, off by default) spreads your ink's colors across the row. Still the playing app's level only: no audio is captured.
- **Meter styles:** the Claude line, the Claude limits and the system readings each take a style: bars, slim (half the height, one line), rings (small arc gauges side by side) or ticks (ten cells, the OLED-friendly one). Pace marks stay on every style. Pick them in Settings ▸ Desk or ask for them in a Desk design; a slanted stack stays inside its column.

### Fixes

- **The usage connection rebuilds itself** (#331). When the WebView2 browser behind the widget exited, 3.7.1 showed "The WebView control is no longer valid" and never fetched again. Sanduhr now notices the exit, shows "Reconnecting…", and rebuilds the browser 5 seconds later (30 seconds after a failed try, then every 5 minutes); after two failed rebuilds the widget offers **Restart**.
- **From 3.7.2, for Store installs:** WebView2 no longer outlives Sanduhr and blocks the next update (0x80073D02); only one Sanduhr runs at a time; choosing a theme with a screen reader, voice access or the arrow keys applies it (#316); each Claude Code folder's controls and each Desk message line are named for screen readers; Now playing names a web app the way the Start menu does (#317); Launcher labels draw whole up to 24 characters (#318); the design review bar and Arrange Desk's bar open on the monitor the change is on (#319). Details under v3.7.2 below.

## v3.7.2 — 2026-10-22

**Platform:** Windows (.NET 10 / WPF). A patch on GitHub (Setup.exe) only; Store installs get these fixes in 3.8. `Sanduhr.Mcp` to 3.7.2: a Core file it already links gained a pure rule; the link list is unchanged. No new capability and no new outbound destination; the manifest still declares `runFullTrust` only.

### Fixes

- **WebView2 no longer outlives Sanduhr and blocks the next update (0x80073D02).** An `msedgewebview2.exe` left running after Quit kept the package in use, so installing an update failed until Windows restarted. Reproduced on a dev build: a second Sanduhr on the same data folder shared the first one's WebView2 browser, so ending the first left the browser running with its parent gone. Every browser process Sanduhr starts (the usage transport, each inactive account's check, the sign-in window) now sits in a job object that Windows ends with Sanduhr however it exits: Quit, a crash or End task. Quit hides the widget, closes every WebView2, waits up to 5 seconds for the browsers to exit by themselves, then ends any still running; no transport starts a browser once quitting has begun.
- **One Sanduhr at a time.** A second launch (two tray icons were seen once) now shows the running widget and exits. A launch while Sanduhr is still quitting waits for it and then starts, which is the restart after an update. A dev build's `SANDUHR_DEV_PROFILE` keeps its own claim, so it runs beside the installed app.
- **Choosing a theme through UI Automation applies it (#316).** The theme gallery in Settings ▸ Themes and the widget's quick switch are now lists whose items are named for their theme: selecting one with a click, the arrow keys or a screen reader's Select applies it, where before only a mouse click did.
- **Each folder's controls are named for the folder.** Settings ▸ Claude Code read "Linked account for this folder" on every row; the combo, **Forget** and the MCP check box now say which folder ("Linked account for ~\.claude-personal"). Settings ▸ Desk messages does the same per line ("Remove line 2", "Line 2 color").
- **Now playing names the app (#317).** Settings ▸ Now playing showed a web app's raw id ("Playing in Chrome._crx_cinhimbnk…") in the status line and the Apps list. It now shows the name your Start menu gives the app ("YouTube Music"), as the Launcher's app list does, and falls back to the id only when the Start menu doesn't list it.
- **Launcher labels draw whole up to their 24-character limit (#318).** Under its button a label was cut at about ten characters ("YouTube…"). A label now wraps to two lines, and when the longest one still needs room the buttons widen, up to 2.6 icons wide. A Launcher of short labels keeps its size.
- **The design review bar opens where the design is (#319).** With the Desk on a second monitor, **Apply** / **Dismiss** opened on the main monitor while the preview drew on the other. The bar now opens top center on the monitor that holds most of the pieces the design moves, the main monitor on a tie. Arrange Desk's **Done** / **Cancel** bar follows the pieces the same way.

## v3.7.1 — 2026-10-21

**Platform:** Windows (.NET 10 / WPF). Claude designs your Desk, the Desk gets a Launcher, every piece can live on its own monitor, every song can wear its own look, and the Desk learns to go easy on an OLED screen. This is the Microsoft Store release: the Store was on 3.5.0, and 3.6.0 shipped on GitHub only, so the Store update carries 3.6.0's changes too. `Sanduhr.Mcp` to 3.7.1. No new capability and no new outbound destination; the manifest still declares `runFullTrust` only.

### The Desk, designed by Claude

- **Two new MCP tools, `get_desk` and `propose_desk`.** `get_desk` shows Claude how your Desk looks right now: where each piece sits and how big it is, the monitor it is on, the font, ink, plate and shadow, the Launcher's buttons, your widget theme's colors, the font families installed on this PC and the monitors connected. `propose_desk` hands the widget a whole look: layout, font, ink, plate, Launcher, messages, song looks and a widget theme, as many or as few of those as Claude changes. The server checks every field with the widget's own code first (shapes, ranges, the Launcher's targets, the ink's contrast against your wallpaper), so a design that fails is never written. Claude never runs anything: the request is a file in `%USERPROFILE%\.sanduhr`, and the widget answers in another.
- **Claude sees your wallpaper as numbers, and as a picture only if you allow it.** Sanduhr works out up to five dominant colors, the overall brightness, and the brightness and busyness behind each of the eight Desk anchors on each monitor, all on your PC. It also writes a copy of your wallpaper scaled to 1600 pixels as `wallpaper-preview.png`; Claude can open it only if you allow Claude Code to read that file. Nothing is uploaded by Sanduhr.
- **A live review on your real desktop.** A proposed look draws on the Desk and the widget, with a bar at the top of the main monitor: the design's name, Claude's note, what changed, then **Apply** or **Dismiss** (Enter and Escape work). Nothing is written until Apply, and Dismiss puts everything back at once. A font you don't have shows its download link (Sanduhr shows the link and never fetches it), and Apply waits until the font is installed.
- **Let Claude change the Desk directly** (Settings ▸ Desk, off by default) applies a proposal without the bar. The Desk it replaces is still saved first.
- **Saved designs, and Put my Desk back.** Every Apply saves the Desk it replaces. Settings ▸ Desk ▸ Designs keeps ten (the oldest unpinned goes first) and lets you Switch to, Rename, Pin or Delete one. **Put my Desk back**, in Settings and in the tray menu, returns to the look before the last change. Reset Sanduhr… removes the folder.
- **The trust boundary, widened on purpose.** `sanduhr-mcp` now source-links 27 Core files (was 17): the Desk design validator, the wallpaper summary, the piece, ink, plate, font and Launcher rules, and the song look rules. All of them are pure (text, JSON, regex, math). Still no project or package reference and no network; `TrustBoundaryTests` pins the list and scans the new files for IO, network and process names.

### The Launcher

- **Up to eight buttons on the Desk** that open an app or a web page when you click. Settings ▸ Desk ▸ Launcher picks apps from your Start menu, including Chrome and Edge web apps, desktop programs and programs installed on another drive, or takes an `https://` link. A button shows the app's own icon or a PNG you pick (resized on import to a 256 pixel square, never fetched from the web), glows in a color you choose on hover and touch, and is placed on the first button you add.
- **No command lines, ever.** A button opens only something your Start menu lists, through Windows' own app launcher, and checks that again at the click. No arguments, scripts, shortcuts or file paths. This is also why Claude can propose a Launcher without being able to run anything you didn't install.

### One Desk across many monitors

- **Each piece picks its monitor.** **All monitors**, **Main monitor** or one monitor by name, from the new **Monitor** dropdown in Settings ▸ Desk ▸ Where each piece sits. Arrange Desk gains **Show on** and lets you drag a piece from one monitor to another. When a monitor is unplugged its pieces move to the main monitor, and return when it reconnects; nothing is rewritten.

### A look per song

- **Style what's playing** (Settings ▸ Now playing ▸ Looks, off by default) draws the playing song in a gradient and a letter style, and the bars and the position bar take the gradient. A song with no saved look gets one seeded from its title and artist (eight palettes, five letter styles), so every song has a look the moment it plays.
- **A tool for Claude, `propose_now_playing_looks`.** Claude can suggest looks for up to 20 songs. They wait on Settings ▸ Now playing for **Save** or **Dismiss**, each drawn in its look, and a look too dim for the spot it sits in is refused. **Let Claude style songs directly** (off by default) saves them on arrival. **Clear Looks…** deletes every saved look.
- **Shared with the Claude Code now-playing mod.** While the MCP server is installed and Style what's playing is on, Sanduhr writes `now-playing-look.json` with a hash of the song and the look it wears (no title, no artist, no app), and reads `now-playing-look-offer.json` back from the mod, treated as a Claude proposal. The same song wears the same look on the Desk and in Claude Code.

### OLED care

- **Pixel drift, idle dim and no held pure white**, Settings ▸ Desk ▸ OLED care (off by default). The Desk and the widget move a few pixels in a slow figure-eight every 3 minutes, dim after 5 minutes without keyboard or mouse input, and draw pure white ink as a soft off-white (#e6e6e6). The only thing read is the time of the last input; not a key, a click, a program or a place.

### Fixes

- **Automatic ink and the wallpaper read follow the picture Windows still draws.** When the wallpaper's original file was deleted or moved, Sanduhr reads the copy Windows keeps (`TranscodedWallpaper`) instead of falling back to a default.
- **No crash when a theme change redrew a Settings calendar that was never laid out.**
- **The Designs rows are named for screen readers**, and their buttons are exposed to UI Automation.
- **Settings fixes.** Claude Code offers **Update…**, not Install, for a piece already in the folder, and the MCP install says which other folders keep their server and that account links don't change. Mods & Config opens on the folder Claude Code runs from, calls plugins plugins (with a small "mod" tag on the real mods and counts that add up), shows no "vunknown", and every list row in Settings reads out by name instead of by type.
- **A half-written offer from the now-playing mod is waited out** instead of dropped.

## v3.6.0 — 2026-10-21

**Platform:** Windows (.NET 10 / WPF). A Mac-parity slice: the tour learns the Desk, the Desk gets its plate and a better Arrange, the statusline says which folder it is in, and Claude Code can watch work and suggest Desk messages through `sanduhr-mcp`. `Sanduhr.Mcp` to 3.6.0. No new capability, no new outbound destination; the manifest still declares `runFullTrust` only.

### The Desk

- **A plate behind the text.** Settings ▸ Desk gains **Plate behind the text**: a soft rounded plate behind each stack of pieces, dark behind light ink and light behind dark ink, for a desktop with files under it. On for a new install, untouched for an existing one.
- **Arrange Desk hides and shows pieces.** Each piece has **Hide** while arranging, and a **Hidden** strip brings one back. Done writes the layout once; Cancel drops every change. Done waits while every piece is hidden ("Show a piece first, or Cancel."). The Margins section waits while you arrange.
- **Watchers on the Desk.** Turn on **Let agents show watchers** (Settings ▸ Desk, off by default) and place **Watchers**: Claude Code can put a live card on the Desk for work it is watching, with a title, progress and a short note, "waiting on you" when it needs you, fading when it passes. Cards live in memory only.

### Now playing

- **Shows only while something plays.** Now playing appears the moment a media app reports Playing and fades away 5 seconds after a pause or stop; resuming inside those 5 seconds never hides it. The rule reads the media session's own state, never the sound level, so a system chime can't open it. **Keep showing while paused** (Settings ▸ Now playing, off by default) replaces the old hide-while-paused switch. The widget's now-playing line follows the same rule.
- **No hole left behind.** When it hides, the other pieces in its stack slide to close the gap (about 0.6 s), and slide back as it returns (about 1 s), inside a Desk window that never resizes mid-move. With Windows animations off, it snaps.
- **The bars follow the music, not the dings.** The visualizer reads the playing app's own audio-session peak meter (Spotify, browsers, Media Player, Apple Music and more, matched by app), never the System Sounds session or Sanduhr's own chimes, and never the whole output device. Still peak values only, in memory, nothing captured.
- **Whichever app is playing wins.** With several media sessions open, a playing one beats a paused one that Windows calls current, so a paused browser tab can't hide your music.

### Claude Code

- **Five new MCP tools.** `watch_start`, `watch_update` and `watch_end` drive the Desk's watcher cards; `get_desk_messages` reads your Desk messages and `propose_desk_messages` suggests lines, which wait on Settings ▸ Message for **Add**, **Review** or **Dismiss**. Nothing changes your messages without Add. Requests travel as files in `%USERPROFILE%\.sanduhr`; the server stays network-free.
- **The trust boundary, widened on purpose.** `sanduhr-mcp` now source-links 17 Core files (was 11): the widget's own watcher and Desk-message validators, so the server refuses exactly what the widget would. Still no project or package reference; `TrustBoundaryTests` pins the list and reads the new files for IO, network and process names.
- **The statusline names its folder.** Sanduhr's line can start with an **Account** segment: the Claude Code folder's name (`.claude-personal` shows `personal`), or the `SANDUHR_LABEL` you set in that folder's own settings. Worked out when the line renders; Sanduhr stores no name anywhere, and `seats.json` still holds none. A plain `.claude` folder shows no label, and a segment list you picked before is kept exactly.

### Tour and Settings

- **The tour knows the Desk.** The full tour gains an **On your desktop** card whose Show me opens Settings ▸ Desk. Choosing **Just the Desk** opens a three-step Desk-only tour, and Take the tour… shows it while Just the Desk is on.
- **Quit from any Settings page.** **Quit Sanduhr** sits at the foot of the Settings sidebar, the same quit as the tray's. Search finds it as "quit", "exit" or "close".
- **The sidebar's search box and Quit are visible to screen readers**, along with the page list.

### Considered and dropped

- **The Desk under desktop icons** (the Mac's 2.27). A spike on Windows 11 build 26220 showed pieces drawn below the icons appear only with opaque painting, losing the Desk's soft shadows and anti-aliased ink; the shipping Desk already lets icons show and click through its transparent pixels. Findings in `windows-dotnet/docs/spec.md` 5.0b.

## v2.31.0-mac — 2026-10-21

- **The glass breathes for free.** The widget's breathing-glass pulse redrew every filled bar fifteen times a second through a timeline view, forever, a hidden widget included, and that was most of Sanduhr's idle CPU. The pulse is now a Core Animation layer the render server animates; under Reduce Motion it holds its rest tint. Measured on the same build with the meters filled: 4.45 percent of a core before, 0.59 after.

## v2.30.0-mac — 2026-10-20

- **Camera and mic on the pill.** On a Mac without a notch the camera and mic indicators counted only the notch wings as the island, so with the pill up they fell back to their own tab at the top center, under the pill. They now draw beside the pill's text, or in a chosen place, and the Settings Notch preview draws the pill in the tab's place. From the first measurements on a notchless Mac, the pill's width cap goes from 0.36 to 0.30 of the screen, so it always keeps clear of the status items; the hide while the pointer is in the menu bar stays.

- **Lighter when idle.** The local Claude Code scan, the usage vault's walk and the per-seat activity check each enumerated every transcript with three calls per file, the scan every 30 seconds. One shared walk reads a folder's sizes and times in bulk: about 6 ms where it took 129 on a seat with 750 logs. The vault re-ingests once after the update, by its walk-version rule.

- **For the smoke harness.** `smoke/scenarios/just-the-desk.yaml` quotes its `on` and `off` args (a bare one is a YAML boolean).

## v2.29.0-mac — 2026-10-19

- **A tour for the Desk on its own.** Choose Just the Desk on the welcome sheet and a three-step tour opens a moment later: the desktop, the menu bar (with the notch on a Mac that has one), then Sign in any time, whose button opens Accounts. Take the Tour… shows the same three steps for as long as Just the Desk is on. The landing page and README now say the Desk works without a Claude subscription; pacing still needs one.

- **Four small fixes from the polish pass.** The Desk page's Order caption is two sentences with a Learn more link to the setup guide; the meter-warning card's At column lines up with the rest of the page; the Notch page says "Needs the Desk." once with the Desk off; the Desk's hex fields accept three-digit shorthand ("fff", "9ad") and expand it.

- **For the smoke harness.** `just-the-desk on|off` and `desk-arrange hide|show` hooks, a `just-the-desk` scenario, and `desk_arrange.hidden` in the snapshot.

## v2.28.0-mac — 2026-10-18

- **The island, on any screen.** A Mac without a notch (a Mac mini, an iMac, an external display, a closed MacBook) can draw the island's wing text as a pill over the middle of the menu bar: Settings, Desk, Notch gains **Top-center island on screens without a notch**. Same content, same click to Settings, same two-finger menu; the glow and the camera light use the pill's frame. It hides while the pointer is in the menu bar and while the menu bar is hidden, as in full screen, and caps its width so app menus stay clear. Off by default; nothing changes on a Mac with a notch.

- **The Mac app has a scope page.** `docs/mac-scope.md` names the Mac's user, its surfaces and its cuts, and the spec records why the Desk's click layer is not icon-aware.

## v2.27.0-mac — 2026-10-17

- **The Desk can sit under your files.** Settings, Desk, Clicks gains **Keep the Desk under desktop icons**: the Desk window moves below the Finder's desktop icons, so files on the desktop sit on top of its text and can be selected, opened and dragged wherever they are. Meeting rows, watchers, now playing and the account name keep their clicks through a transparent click layer at the Desk's old level; the clock's, message's and meters' menus wait until the option is off. Off by default.

- **A plate behind every Desk piece.** Desk Look's **Plate behind the text** draws a soft dark plate behind each piece, for a desktop with files under it. On for a new install, untouched for an existing one.

- **Arrange Desk hides and shows pieces.** Each piece has Hide while arranging, and a Hidden strip brings one back; Done writes the layout once, Cancel drops it. Margins and the meetings switch wait while arranging.

- **Mods & Config for a first-timer.** The page opens on **Meters above the prompt**, one row per folder with its state and switch, and keeps the rest under **More: mods and config**, which opens by itself once there is a kept mod, a waiting request or a second folder. Filters, sort and the folder pickers appear with two folders or more than ten cards. One word per concept: folder, mod and plugin, On / Off / Not installed. Remove, Dismiss, Undo Import and Forget Folder ask first; export and import notes belong to their folder and clear; the Catalog intro says nothing changes until a button is used.

- **Smaller fixes.** Desk Look's hex fields validate on commit and keep the last good value; a denied Automation permission shows on the Now Playing page with a way to System Settings; the Notch page leads with "Needs the Desk."; three long captions became two sentences with a Learn more link; the Message page is a grouped form; "Clock and message take clicks" starts off for a new install.

## v2.26.1-mac — 2026-10-17

- **Settings read the way Claude Code reads them.** Export Config and the mod inventory now refuse a `settings.json` or `.claude.json` with a trailing comma, as By Seat already showed it; a well-formed file reads exactly as before.

- **No more waiting on a stuck command.** Publishing to a marketplace stops a hung `git` after its timeout instead of waiting forever, and packing or opening a `.sanduhrpack` gives `ditto` a minute.

- **One helper where there were copies.** Hashes, timestamps, JSON file reads, owner-only file writes, the MCP server's answer files and running commands each go through a single helper now. No behaviour change; the kept-mod stamps, pack hashes and answer files are byte for byte the same.

- **Docs caught up.** PRIVACY covers Watchers and signing in inside Sanduhr; the release doc gained rollback, bad-update and after-release sections; `docs/spec.md` points at the Mac app's per-item specs; the checklist and ADRs say what the code says; dead links are gone.

- **CI hardened.** The Mac, docs, vscode and release workflows run with a read-only token (write only on the one job that releases) and every action is pinned to a commit. The vscode extension's tests moved to vitest 4, closing the tinypool advisory in its dev dependencies.

## v2.26.0-mac — 2026-10-16

- **Claude can propose config.** With **Let agents propose mods** on, Claude can send agents, skills, commands, output styles, settings keys and MCP servers for one of your Claude Code folders through `propose_config`. Sanduhr checks it again and scans every file and value for secrets, then lists it on that folder in By Seat: **Review…** opens it like a config pack, where only what the folder lacks can be brought over and Undo Import takes it back; **Dismiss** drops it. A proposal that sets hooks asks for "hooks" typed out. `get_mod_status` tells Claude what you decided.

- **Plugins from a folder travel too.** A plugin from a folder on this Mac (a directory marketplace, or one listed in `CLAUDE_CODE_PLUGIN_DIRS`) used to stay behind. A config pack now carries its files, shell and Python hooks included, each scanned like every other file; a binary or a line that looks like a secret keeps it home and on the carry list. Open writes it under the folder's `carried-plugins/` as a marketplace of its own, then adds and installs it with `claude`, its row naming every hook command it runs. Scripts stay runnable, and Undo Import uninstalls it and removes the files.

- **What to carry by hand.** Every config pack now holds `CARRY.md`, a checklist of what it doesn't bring: rows that couldn't travel and why, rows you left unchecked, the env values and `${VAR}` references still to set, and what no pack holds (the sign-in, `settings.local.json`, a repo's own config, memory, credentials). The list never names a path of your Mac or a watch word. The export sheet counts it; Open shows it under **Carry by hand**, and after an import adds what the import left, with **Copy List**.

- **Switches travel with their values.** A config pack still carries env variables by name, but Claude Code's documented switches (`DISABLE_TELEMETRY`, `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`, `BASH_MAX_TIMEOUT_MS`, model names and the like) now bring their value when it's short and plain. On import their field is filled in and shown, to change if you like; every other value is still typed in and hidden.

- **Published mods name their author.** Publish to Marketplace gives each entry in `marketplace.json` an `author`: the mod's own `plugin.json` author when it has one, else the GitHub owner. A name only, never an email; an author you wrote into the entry yourself stays.

## v2.25.1-mac — 2026-10-16

- **Fixed: publishing a mod that's already published.** The confirm asked "Publish …?" with nothing to do. It now says the mod is already published, shows the commands that add it on another machine, and has **Copy Commands**.

## v2.25.0-mac — 2026-10-16

- **The name to type, in blue.** Keeping or trying a high-risk mod asks for its name typed out. That confirm is now a small sheet that opens with "To keep it, type **name** below.", the name in blue, the field ready with the name as its placeholder, and Keep enabled once it matches. Other confirms are unchanged.

## v2.24.1-mac — 2026-10-16

- **Fixed: a mod's `key` props read as secrets.** Publishing or exporting a mod refused any `.tsx` file using React's `key` prop (`<Box key={id}>`) as a line that looks like a secret. The prop now counts as a name; a token-shaped value is still caught.

## v2.24.0-mac — 2026-10-16

- **A marketplace of your own.** A kept mod's menu on New Mod, From Claude has **Publish to Marketplace…**: pick a git clone of your own marketplace repo once, and Sanduhr writes the mod under `plugins/`, adds it to `.claude-plugin/marketplace.json` and the README's plugin list, then commits and pushes after a confirm that says what changes and where. Any machine adds the repo once with `claude plugin marketplace add owner/repo` and installs each mod by name. A clone with changes not committed, off a branch or without an origin is refused; a file that looks like a secret refuses the publish, and a watch word is named in the confirm. A push that fails keeps the commit and says why.

## v2.23.0-mac — 2026-10-15

- **Watch words for a work folder.** Export Config on a folder marked work has **Watch Words…**: the names that mean work (the company, products, people). A row holding one, as a whole word in any case, says which and starts unchecked, so it stays out of the pack and its any-agent/ folder unless you check it. **Watch Words…** suggests names the folder's own rows use that aren't ordinary words. The list is kept on this Mac only, per folder, and never goes in a pack.

## v2.22.0-mac — 2026-10-15

- **A config pack for any coding agent.** Export Config has **Also for other agents (any-agent/)**, on by default: the pack gains a second folder with the same rows for Codex, Gemini CLI, Cursor, VS Code and others. Skills as Agent Skills (a name the standard doesn't allow is renamed and listed), agents and commands turned into skills, an `AGENTS.md` (CLAUDE.md when checked, and an index of the skills and the environment variables to set), one MCP server file per agent with secrets left as references, a README saying where each file goes, and `LEFT-OUT.md` naming what has no equivalent (plugins, output styles, settings, mods). Opening a pack ignores the folder; 2.21.0 opens these packs too. When the folder would make the pack too big, the switch says so.

## v2.21.0-mac — 2026-10-15

- **Export a Claude Code folder's config.** By Seat has **Export Config…** for every folder. A folder marked work exports too: its pack is stamped as from work, the sheet asks you to leave out anything that names work, and opening it into a folder not marked work warns first. The sheet lists what the folder could carry, grouped, each with a checkbox: CLAUDE.md (off by default), its own agents, skills, commands and output styles, kept mods that are on there, marketplace plugins by where they come from, MCP servers with `${NAME}` in place of every env and header value, the settings Claude Code documents as shareable (permissions, model, output style, hooks, extra marketplaces, the claude.ai sync switches, cleanup period) and environment variables by name only. Your home folder is written as `~`. A row that names a path only this Mac has, or a file with a line that looks like a secret, says which and can't be checked. Sanduhr's own statusline, hooks, MCP server and meters mod never go in, nor any value of an environment variable, sign-in, `.claude.json`, transcripts or memory. **Open Config Pack…** on By Seat (or a double-click on a config pack) opens one into the folder you pick (nothing is chosen for you; **Other Folder…** reaches one Claude Code hasn't used yet), row by row: what the folder lacks can be brought over, what it has the same or its own stays as it is, environment variables it lacks wait for a value you type, kept mods go to New Mod for review, and plugins and MCP servers are shown as the `claude` commands to run, with Copy. Import asks once (naming a folder marked work, and saying when the folder is a git clone whose next sync commits it), writes by receipts, and **Undo Import** takes it back, leaving and naming any file or setting changed since. An import into a folder not listed as a seat keeps its Undo at the top of By Seat. Plugins and MCP servers can be checked too: Sanduhr runs Claude Code's own `claude plugin marketplace add`, `claude plugin install` and `claude mcp add-json` in that folder (never with `-y`, never while a Claude Code session runs there, each command shown first), skips what the folder already has, names any that didn't go in, and Undo Import uninstalls them, removes a marketplace the import added unless a plugin now comes from it, and leaves an MCP server changed since. Without `claude` found they stay as commands to copy.

- **Share a kept mod.** A kept mod's menu on New Mod, From Claude has **Export…**: it writes one `.sanduhrpack` file with the mod's files and what Check found, and nothing from your Claude Code folders (no settings, paths, folder or session names). The pack is also a one-plugin marketplace, so on a Mac without Sanduhr, `claude plugin marketplace add` on the unzipped folder and `claude plugin install <mod>@<mod>-pack` install it. **Open Pack…** on the same tab, or a double-click on a `.sanduhrpack` in Finder, opens one: Sanduhr checks the zip before unpacking anything (no links, no paths outside it, no file over 2 MB or 20 MB in all) and every file against the pack's own list and hashes, then holds the mod to the same rules as a mod Claude proposes. It waits under **Opened from a pack** for Check, **Try in a Session…** and **Keep…**, whether or not agents may propose mods, and Claude's MCP server never hears of it. Try and Keep use your first Claude Code folder not marked work. A pack whose files are kept already says so.

- **Try a mod Claude proposed before keeping it.** A proposal waiting on New Mod, From Claude has **Try in a Session…** once Check passed on its files: Terminal opens Claude Code with the proposed files loaded for that session only, with the Claude Code folder whose session proposed it (the MCP server now sends that folder's name, such as `.claude-personal`), in a folder you choose or a new empty one, after a confirm that names the risk (a high-risk mod asks for its name typed, as Keep does). Trying keeps nothing and turns it on nowhere: the proposal keeps waiting for Keep or Dismiss, and Claude hears no decision.

## v2.20.0-mac — 2026-10-14

- **A click on the notch keeps Settings where you left it.** With Settings already open, clicking the notch island brings the window forward on the page it shows instead of switching it to Notch. With Settings closed, the click still opens the Notch page.
- **Claude can propose a mod.** With **Let agents propose mods** on (New Mod, From Claude; off by default), Claude sends a mod it built to Sanduhr with the MCP server's new `propose_mod` tool, its files inline. It waits under **Proposed by Claude**, and a line at the top of the Catalog says so: read each file, see what Claude Code's validator says it can do (it runs none of the code), then **Keep…** or **Dismiss**. A high-risk mod asks you to type its name. A kept proposal joins your kept mods and turns on in no folder until you do that. `get_mod_status` tells Claude your decision. With the switch on, Build with Claude's prompt ends by proposing the mod. The same switch gives Claude `list_catalog` (your kept mods and, per Claude Code folder, whether each is on; nothing else your folders hold) and `propose_install`, which asks you to turn a kept mod on in one folder: the request waits under **Claude asks to turn on**, and **Turn On…** asks you as usual.
- **Keep a mod Claude made in a session.** New Mod's **From Claude** lists the mods Claude made in your sessions, which Claude Code deletes after a while. **Keep** copies one, unchanged and read-only, into Sanduhr's own folder (a new version beside the old when its files change) and checks what it can do with Claude Code's validator, which runs none of its code. **Try in a Session…** opens Terminal with Claude Code and the kept copy loaded for that session only, after the check and a confirm: in a folder you choose (remembered for next time) or a new empty one, and in the Claude Code folder whose session made the mod. **Forget** deletes the copy. Once its check passes, a kept mod lists your Claude Code folders: **Turn On…** asks first (naming the file and what the check found) and adds the kept copy to that folder's plugin folders list, so new sessions there load it; **Use This Version…** swaps in a newer kept version where the old one stood; **Turn Off** takes it out and leaves `settings.json` as it was. A folder where another plugin already has the name can't turn it on, and a mod that's on somewhere can't be forgotten.
- **New Mod: build one with Claude.** **New Mod…** at the top of the Catalog takes the mod's idea in a sentence, and **Copy Prompt** puts a ready prompt on the clipboard for Claude Code or Claude Desktop. It explains what a mod is, what it may draw, the looks and effects Sanduhr's band already uses, and the rules (no network unless asked, no secrets, read-only by default, tests with `claude plugin test`), and asks Claude to build the mod in that session. The prompt names no folder on your Mac and carries none of your settings, and nothing is installed.
- **Mod Studio.** **Open Studio…** on the meters mod (at the top of Mods & Config, on its Catalog card and its line) opens a sheet that draws the band above the prompt with demo numbers, by the same rules a session draws it. **Show** plays each state: Calm, Near a line, Crossing (the sweep when a meter crosses a warning line), Before reset (the shimmer), Nearly full (the glow and the ⚠) and Watchers, with a terminal width slider, Full style and a preview-only Reduce Motion. **Look** styles Session, Weekly and the reset words with the statusline's brush, and the preview changes as you edit; **Save** shows the new look in every session's band whatever statusline a folder has (before, only a combined statusline could style the band). Nothing in the Studio reads your real numbers.
- **The Studio's Layout tab.** The meters mod's own options, per Claude Code folder: **Meters** (both, session or weekly), **Style** (compact or full), **Label** (a few words before the bars) and **Motion** (on or off), and the preview draws them as you change them. **Save** writes them for the folder shown or for every folder where the mod is on, into that folder's `settings.json` (`pluginConfigs`, where Claude Code's `/config` keeps them), and sessions started after use them. **Reset to Defaults** and **Remove** take Sanduhr's options out again, leaving the file byte for byte as it was. Options you set in Claude Code are left alone, and Layout says so. The Studio's Full style checkbox is now Layout's Style.
- **The Studio's Folders and About tabs.** The meters mod's per-folder rows (its switch, Update, Remove and what each folder says) moved from the top of Mods & Config into the Mod Studio's **Folders** tab, working as before; in demo mode no work folder is listed. The mod itself is a line in the Catalog's **Plugins and mods**, first in its **Mods** run (every mod goes there, ahead of the plugins by source, and each run folds with a click on its title): where it's on ("On in 2 of 3 folders"), **Folders…** and **Studio…**, and its card says whether watcher rows draw through it. Links and search that name it open the Studio's Folders tab. **About** shows the version this copy of Sanduhr carries, where its files are, what it reads and never does, and runs Check (Claude Code's own validator, which reads the files without running them) when you open it.
- **Fixed: Quit works while the Welcome sheet is up.** Signed out, the widget carries the Welcome sheet, and with any sheet attached macOS refused to quit: Quit and ⌘Q only beeped, and a quit from a script or from logging out was answered "canceled". Every Quit in Sanduhr now closes open sheets first, and so does a quit request from the system.
- **A shorter Catalog.** Mods & Config's Catalog shows each item as one line: what kind it is, its name, a dot per folder in that folder's state color (green on, red declared but missing, orange a session mod, gray off) and a mark when it needs a look. Click a line for its full card in place, click the card's name to fold it again, or use **Expand All** and **Collapse All**. A search that finds an item only by what it brings (a skill inside a plugin) opens that line with the names showing. A search marks the words it matched in each name, and with keyboard navigation on, Right Arrow opens a line into its card and Left Arrow folds it again.

## v2.19.0-mac — 2026-10-13

- **Each folder's statusline on Mods & Config.** By Seat has a **Statusline** section under the eight: what the folder's statusline is (Sanduhr's line, yours combined with Sanduhr's, someone else's, or none) and, where Sanduhr's is in it, its segments as chips with the brush for their looks and **Join with**, a preview run as a session in that folder would (its account and its label), and **Save**. Sanduhr's line alone now takes picks too, so a folder with no statusline of its own can choose and style its segments. Save rewrites only the `statusLine` entry, as an update: Remove on Settings, Claude Code still puts back what was there. Install, Update and Remove stay on Settings, Claude Code, and an Update keeps the picks.
- **Fixed: removing an integration from a settings.json Sanduhr created leaves no backup behind.** When a second write had changed that file, Remove deleted the file but kept `settings.json.sanduhr-backup`.
- **The statusline names the account.** In a Claude Code folder linked to an account, Sanduhr's statusline now starts with that account's name (`Personal | 5h 5% | wk 30% | …`), so every folder says whose meters it shows without a script of its own. It's a segment like the others: in a combined statusline it's the **Account** chip, and a combined line whose segments you picked before keeps exactly those. A folder with no account shows no label, and a line with no numbers stays empty. `seats.json` now carries each linked account's name for this; the snapshot files still never hold one.
- **An account's Claude Code folder is part of the account.** Settings, Accounts now starts each account with a **Claude Code** block: the folder it signs in to and **This account is** Work, Personal or Not set (in place of the Work account switch, which keeps its meaning). Mods & Config names a linked folder after its account and takes its side from there; By Seat shows the link with **Edit on Accounts…**, and its own Label and side controls are only for folders no account links. Data keeps Meter history, activity, project names and sharing. Usage's prompt points to the link on Accounts.
- **Quit from any Settings page.** The foot of the Settings sidebar has **Quit Sanduhr**, so a Settings window opened from the notch or the Desk can quit Sanduhr without going to General. ⌘Q works there too.
- **Hide the hourglass.** Settings, General, Menu bar has **Show the hourglass in the menu bar**. Turned off, Sanduhr has no menu bar item; its menu is still in the widget (two-finger click) and on the Desk's clock, and opening Sanduhr again from Finder or Spotlight shows the widget, or Settings when the widget is already showing. Reset Sanduhr… brings the hourglass back so its Quit is always reachable.
- **Fixed: a statusline that calls `integrations/sanduhr_statusline.py` directly shows the right account.** The flat copies `install.sh` leaves in `~/Library/Application Support/Sanduhr/integrations/` were never updated, so a script that called them (a Claude Code folder's own statusline, for example) ran the copy from the day `install.sh` last ran, from before each folder had its own account, and showed the active account's meters in every folder. Sanduhr now turns each flat copy of its scripts into a link to the current ones, so they follow every update, and turns them back into files if its integrations are removed. A file there that isn't Sanduhr's, or a link to somewhere else, is left alone.

## v2.18.0-mac — 2026-10-12

- **Mods & Config opens on a Catalog.** Below Meters above the prompt, the page now has three tabs, **Catalog**, **By Seat** and **Compare**. The Catalog has one card for everything your Claude Code folders hold or a marketplace they added lists: mods and plugins, skills, agents, commands, output styles and MCP servers, each with its version, description, where it comes from and a chip for every folder that has it, with that folder's label, a Work or Personal badge and its state there (On, Off, Declared, not installed, In 3 projects). The same plugin from two marketplaces is one card marked **Duplicate**; a plugin a marketplace lists and no folder installed is **Available**. Filter by kind, by folder, by Installed somewhere, Available only or Needs a look, or search. Click a chip to see that folder on By Seat, where each folder now takes a **Label** and a Work or Personal mark (kept in Sanduhr's settings, never in the folder). Everything is read from files, with size limits: nothing is fetched, run or changed, and a `settings.json` that doesn't parse (a comment or trailing comma included, as Claude Code sees it) says so instead of looking empty; the Catalog names a folder whose files couldn't be read. In demo mode, nothing a Work folder supplied shows: not its chips, sources, descriptions or plugins only its marketplaces list. Sanduhr's own mod stays the only switch on the page.
- **By Seat shows everything one folder loads, and why.** Pick a folder (a green dot means Claude Code is running in it) and read eight sections, each with a one-line summary: **Settings** with where each value comes from and where it is honored (worked out by Sanduhr for the folder as a whole, from managed settings and the folder's own settings.json, with the docs' merge rules and strictest-wins keys; projects that override a key are counted, never named), plus lints for rules that never match and keys in the wrong file; **Instructions**, the CLAUDE.md tree with its `@` imports and rules; **Extensions**, with plugin checks (on but not installed, on from two marketplaces, a missing marketplace) and every hook; **MCP servers** across every source; **History**, with "Transcripts older than 30 days are deleted at the next start" when retention isn't set; **Housekeeping**, leftover backups and temp files; **Seat**, the folder's repo and sync state; and **Drift** against your other folders. Secrets and env values are never shown, a work folder's project names never appear, and across the wall drift shows key names only. A `settings.json` with a comment or trailing comma is called unreadable, as Claude Code sees it. Nothing is changed.
- **The Catalog comes in groups.** **Needs a look** first, then **Yours** (your folders' own skills, agents, commands and output styles, by kind), **Plugins and mods** in runs by where each is installed from, **MCP servers**, and **Available from marketplaces** last, closed, one line per plugin. Groups open and close and stay that way while the window is open; a search opens them all. Each plugin card counts the skills, agents, commands, output styles and MCP servers it brings, with the names behind **Show**, and search finds those names too. Plugins sort by name or by session load.
- **What a new session starts with.** Each folder gets a session load line: the skills and commands Claude can see, the agents and the MCP servers every session starts with, as an estimate of the tokens the skill listing takes. A folder whose listing is over Claude Code's budget on a 200K-token model gets an orange line (Claude Code then drops the descriptions of the skills used least), and each plugin card says about how many tokens it adds in each folder where it is on. `/context` in a session gives the exact figure.
- **Compare two folders.** The **Compare** tab puts two Claude Code folders side by side (the first two by default, with a swap button), each with its session load line, and sorts the Catalog's cards into four groups: only in the first, only in the second, in both but in a different state, and the same in both (closed). Names and states only: settings values stay on By Seat's Drift. Demo mode offers no Work folder to pick. Nothing is changed.

## v2.17.0-mac — 2026-10-11

- **Fixed: the notch's Claude meters wing never stays a blank black slab.** With accounts listed but no key Sanduhr can read on this Mac (a missing or unreadable Keychain item), the wing waited for a first fetch that could never come. It now holds its width only while a key can fetch, and for at most 90 seconds; with no key it says "sign in to Sanduhr" (or folds away when Sign-in reminders are off), and so does the Desk's Claude line. Settings, Usage notes "Signed out on this Mac — showing saved history." with **Accounts Settings…** when the account it shows has no usable key.
- **Fixed: Sanduhr reads the `.claude.json` Claude Code actually uses for `~/.claude`.** When both `~/.claude.json` and `~/.claude/.claude.json` exist, Sanduhr used to pick the inner file, which is often a near-empty stub left by a launch with `CLAUDE_CONFIG_DIR` set to `~/.claude`; the MCP server then showed as not installed and account suggestions missed. Now the signed-in file wins, then the newer one, and Mods & Config names both files in that folder's box. Remove always edits the file Sanduhr wrote to, so an entry written into the stub earlier comes out of the stub. Folders a seat migration leaves (`.claude-backup-*`) are no longer listed.
- **Add Folder… on Mods & Config** keeps a Claude Code folder Sanduhr didn't find, and Claude Code's page lists it too. Sanduhr remembers it in its own settings and writes nothing into the folder; **Forget Folder** in its box stops listing it.
- **One unreadable install record no longer hides the rest.** Sanduhr's install records are read one by one: a record it can't read is kept byte for byte, Mods & Config says so, and every other entry still removes cleanly. While such a record is there, Sanduhr deletes none of its script versions, and Remove of an entry only that record describes changes nothing and says why.
- **Signed out, Sanduhr explains instead of going blank.** Settings, Accounts before your first account has a **Label** (Personal until you change it), so the first account can be called Work; **Paste a Key Instead** beside **Sign In to Claude…**, as on the welcome sheet; **How do I find this?** with plain steps for Chrome and Safari instead of the DevTools shorthand; cf_clearance tucked under **Seeing a Cloudflare error?**; and the **Data** section shown read-only with what the account will start with (Meter history 30 days, Claude Code activity Not tracked, Share with your agents Off). Settings, Usage says "Sign in to see your usage here" with **Accounts Settings…** instead of an empty page. The welcome sheet is no wider than the widget and has **Not Now**, which puts it away until the next launch; the widget's "Not signed in — sign in" stays the way in. A dev build says under the key field that the key is kept in a file, not the Keychain.
- **Empty notch wings fold away.** A wing with nothing to show (Claude meters before sign-in with the sign-in reminder off, Message on a day without a line) no longer draws a black slab: the island shrinks to the camera on that side and comes back at your Extra width each side with the next thing to show. A wing set to Nothing keeps its width, and a Claude meters wing keeps it through an account switch and until a new key's first numbers.
- **Demo mode fills everything.** The screenshot mode (debug hooks, `demo on`) now puts two sample accounts, Work and Personal, with made-up numbers on the widget and its chip, the menu bar, the Desk's Claude meters and Claude line, the notch, Settings, Usage and Settings, Accounts, beside the Desk's sample meetings and message. Nothing real shows, nothing is written and nothing is fetched (Follow the account I'm using and per-account reads included), and Hide this limit is off; off brings your own back. The setup guide's Get help has the two commands. New for the smoke tools: `demo` in state.yaml and the `demo-every-surface.yaml` scenario.
- **Reset Sanduhr… on About.** One sheet removes what Sanduhr wrote, each part with a checkbox, all checked: Sanduhr's entries in each Claude Code folder (listed with what each holds), your accounts and their Keychain items, history and records, Desk messages (kept as `messages.txt.previous`), your themes, and both preferences domains. The Claude Code entries come out first, through the same records Remove uses: Sanduhr's entries and the backup it kept go, and everything else in the file stays as it is, so a file nobody else touched ends byte for byte as it was before Sanduhr. Preferences go last. Before anything is removed, Sanduhr stops fetching, following, recording and watching its folders, so nothing is written back and no removed key stays in memory. A step that fails, such as a folder whose file changed and isn't JSON Sanduhr can edit, is reported without stopping the rest, and the sheet ends with how each step went. Quit Sanduhr, and the next launch starts fresh with the welcome sheet. Uncheck a folder and its entries stay, with a warning; Sanduhr's scripts stay too, so they keep working (with no meters until you sign in again) and can be removed later. A development build clears only its own key file and says so; a release build's Keychain items stay. The setup guide's reset section is rewritten around it, with the Terminal steps kept for when Sanduhr won't open.

## v2.16.0-mac — 2026-10-11

- **Fixed: Update on the meters mod no longer drops the band from a running Claude Code session.** The version the session loaded stays on disk until the next launch of Sanduhr, which deletes versions no settings file names any more.
- **Each Claude Code folder shows its own account's meters.** Link Work to `~/.claude` and Personal to `~/.claude-personal`, and a session in each shows its own account's numbers at the same time, in the statusline, the meters above the prompt and the MCP server's `get_usage`, whichever account Sanduhr shows. A folder linked to an account never shows another account's numbers: signed out, it says to sign in again; not read yet, it shows nothing from Sanduhr (the statusline falls back to Claude Code's own numbers, marked `*`); read a while ago, it shows that reading "as of 23m". A folder no account links shows the active account, as before. Each Claude Code folder box on Settings, Claude Code now says **Meters here show Work** (or **the active account**), and Settings, Accounts has **Link a Claude Code Folder…** for an account with none. Sanduhr reads an account it isn't showing once when its folder is linked (or at launch, when its last reading is older than 5 minutes), then while it is in use: **Follow the account I'm using** saw it in use, or Claude Code wrote a session log in its folder in the last 10 minutes (file times only). Those reads come every 5 minutes, a few seconds after the active fetch, never twice within 5 minutes and not at all after the active fetch failed on the network. As soon as one folder is linked, Sanduhr writes `snapshot.<account_ref>.json` per linked account (the same contents as `snapshot.json`) and `seats.json` (each linked folder's path and its `account_ref`, never a label, owner-only); Remove or unlink deletes an account's file and row, a rename moves its file, and unlinking the last folder deletes them all. `snapshot.json` stays the active account's, so older scripts and the Desk read it as before. The meters mod is now 0.3.0. New for the smoke tools: `snapshots` and `seats` in state.yaml and the `per-seat-meters.yaml` scenario.

## v2.15.0-mac — 2026-10-11

- **Just the Desk: Sanduhr without a Claude account.** The welcome sheet has a new **Just the Desk** button for people who want the Desk (the clock, meetings, a message, now playing and watchers on the desktop) and have no Claude account. Sanduhr then asks for nothing: the sheet doesn't come back, the widget follows its When the widget shows choice instead of waiting for a sign-in, and the Desk and notch drop their sign-in line. Signing in later from Settings, Accounts fills in the Claude meters with the first numbers and turns the sign-in reminder back on. While no account is signed in, Settings, Alerts and Claude Code open with a line saying they start once you sign in, with **Accounts Settings…**.

## v2.14.0-mac — 2026-10-11

- **A clearer first run.** Before you sign in, the widget says **Not signed in — sign in** (a click opens Accounts) instead of "Connecting…" forever, and the footer keeps **Use Sonnet** back until your numbers arrive. The Desk's Claude line and the notch's Claude meters wing say **sign in to Sanduhr** instead of staying blank. A new switch on Settings, Alerts, **Sign-in reminders on the Desk and notch**, turns those lines off (and the "sign in again" one after a session expires), for anyone using the Desk without a Claude account. The tour is now the **Sanduhr Tour**, so it no longer shares a name with the sign-in sheet, and taken before signing in its first step says to sign in, with a **Sign In** button. On a fresh install, **What's New…** shows the highlights of the version you installed instead of every release you never had.

- **Shortcuts can check other apps' menus too.** On General, Shortcuts, turn on **Also check other apps' menus** and keys an open app's menu uses are named before they're saved: "Finder uses ⇧⌘N for “New Folder”. While this shortcut is on, Finder won't get those keys." **Use Anyway** saves them, and while they're on a grey note says Sanduhr takes those keys first. It's off by default and needs Accessibility, which Sanduhr asks for only when you click **Allow in System Settings…**, never at launch. It reads only menu item names and their shortcuts, and no keystroke.

## v2.13.0-mac — 2026-10-10

- **Your meter history as charts, for one account or all of them.** Settings, Claude Usage has a new **Meters** tab: a chart per limit from the readings behind the sparklines, over a **Week** or a **Month**, with "N% now". With two or more accounts, **All accounts** draws one line per account in its own color, with a legend. Limits you hid with their Show switch stay hidden. **Export CSV…** writes every reading kept (`timestamp,tier,util_pct`, or with an `account` column for all accounts), the same file Sanduhr for Windows exports. Everything stays on this Mac.

## v2.12.0-mac — 2026-10-09

- **Shortcuts know macOS's own.** On General, Shortcuts, keys macOS already uses (⌘Space for Spotlight, ⌃↑ for Mission Control, ⇧⌘3 for a screenshot, any shortcut that's on in System Settings, Keyboard, Keyboard Shortcuts) are named and not saved: "macOS uses ⌃↑ for “Mission Control”, so it would get there first." **Use Anyway** saves them, and while they're on a grey note says macOS may get them first; it goes when you turn that shortcut off in System Settings. **Test It** listens for 10 seconds: press the keys once and it says whether they reached Sanduhr (testing ⌥S doesn't open Settings again). No permission is asked for, and no other keystroke is read.

- **Fixed: a plain click on the Desk's clock or message no longer opens Settings.** Both now behave like the meters and the Claude line: a plain click does nothing. **Desk Look Settings…** and **Edit Messages…** are still on their two-finger menus.

## v2.11.0-mac — 2026-10-08

- Accounts: a green **Active** pill and a **Signed in**, **Session expired** or **Signed out** pill beside each account's name; a working account folds its sign-in tools under **Change Sign-In**, so the page no longer looks signed out. The Settings search field looks like one, and Command-F jumps into it.

- A setup guide, docs/setup-guide.md.
- **One name per control, and every Settings… button names its page** (Settings v2, slice 1). A button or menu item that opens Settings now reads the page's sidebar title exactly: **Layout Settings…** (was Desk Layout Settings…), **Meters Settings…** on the limit menus (was Meter Settings…), **Integrations Settings…** on the watcher menus (was Watcher Settings…) and **Accounts Settings…** on Claude Usage (was Data Settings…). Clicking the notch island now opens Settings at **Notch**, not wherever Settings was left. **Menu Bar Shows** is in every Sanduhr menu (the widget's and the Desk's too, not only the menu bar item's) and is its name in Settings, General as well (was Percent beside the hourglass). Other renames, with the stored choices unchanged: **Meetings menu in the menu bar** (was Desk menu in the menu bar), **Notch: the island around the camera** on both General and Notch (was Extend the camera notch on Notch), one **Notch glow** section on Notch (Glow and Glow for Claude Code merged, with an Integrations Settings… link), **Claude Code glow hook** in Integrations (was Notch glow when Claude needs you, or the notch glow hooks), **Claude meters (line)** for the Desk piece (was Claude line), **Check for Updates…** on the Updates page (was Check Now), **Save & Apply** on a theme suggestion (was Save and Apply), and Message's **List | Text** switch (was Edit as text… and Edit as a list). Copy fixes: About and the tour footer say "Works with a paid Claude plan (Pro, Max, Team or Enterprise)"; a day without meetings says "Nothing on the calendar today" ("else" only after the last one); the `Mon:` reference says how Mix changes it; the Mods page says "a record in its own folder" for receipt, sits its "Mods and plugins" heading right above the list, and its card counts "27 enabled plugins" instead of "27 on". Sidebar pages, `sanduhr://` links, smoke actions and every saved setting are unchanged. New for the smoke tools: the `settings-link "<Page> Settings…"` action, `menu_submenus` in state.yaml and the `settings-names.yaml` scenario.
- **One home per feature** (Settings v2, slice 2). Settings has sixteen pages in five groups: General, Accounts, Usage, Alerts; **Desktop**: Desk, Desk Look, Message, Notch, Now Playing, Watchers; **Claude Code**: Claude Code, Mods & Config; **Widget**: Widget, Themes; **Help**: Updates, About. What moved: General shows the Desk, the notch, the widget and the menu bar as status lines with a button to each page, and their switches live on those pages (the Desk switch at the top of **Desk**, the notch switch only on **Notch**, **Show the widget** and **Show the widget now** on **Widget**). **Read today's meetings** sits under the Meetings row on Desk; **Clock and message take clicks** moved from Desk Look to Desk, and **Notch text color** from Desk Look to Notch. Each limit's warning and Show this limit (was the Meters page) are **Alerts, Each limit**; Pin the pacing calculators (was Pacing & Focus) is on **Widget**. **Watchers** is its own page, with where they show on the notch and the Desk right there and a line saying whether a waiting watcher can glow the notch, and why not. Sanduhr's meters mod is a mod, so its switch, Update and Remove live only on **Mods & Config**, as **Meters above the prompt** at the top of the page, one row per Claude Code folder (the install sheet the first time, the project-override note and exact undo as before); each Claude Code folder box ends with one line, **Meters above the prompt: on** (off, not installed), and **Mods & Config Settings…**, and Watchers' Above the prompt links there too. **Show watchers above the prompt** stays on Watchers. Each Claude Code folder box starts with the account the folder follows and **Change in Accounts…**, and **Add Folder…** sits beside the Folders heading. Camera and mic has one placement picker, **Where they show** (beside the camera left or right, a wing, or under the camera), instead of a side picker plus a wing choice. **Option+S opens Settings** and **Option+J joins the next meeting** are two switches and work whenever Sanduhr runs, not only with the Desk on. Show the Claude meters on the desktop is gone: set both Claude meters pieces to Hidden on Desk instead. Buttons follow the pages: **Desk Settings…**, **Alerts Settings…** (the limit menus), **Watchers Settings…** (the watcher menus), **Claude Code Settings…**, **Widget Settings…**. Existing choices carry over: a launch migration moves Show the Claude meters off into the layout, splits the shortcuts switch (each new switch starts on only where the old shortcuts worked, the old switch on and the Desk on, so an install with the Desk off keeps typing ß and ∆), and turns a wing set to Camera and mic into that placement, once. Old `settings` raw values keep working: `deskMeters` opens Alerts at Each limit and `pacing` opens Widget. New for the smoke tools: `settings_anchor`, `hot_keys` and `av_indicators.place` in state.yaml.
- **Every setting within reach** (Settings v2, slice 3). A **Search** field over the sidebar finds any page, section or setting by name or a familiar word (**glow**, **percent**, **margins**, **statusline**): the sidebar narrows to the matches, and choosing one (or Return for the best) opens the page scrolled to it, lit for a moment. Links open a page at a section: `sanduhr://settings/notch#glow`, the same on `estedesk://`, and the in-Settings buttons that point at a section now land on it (Needs the Desk on the Desk switch, the glow hints on Notch glow, the meters mod lines on Mods & Config's Meters above the prompt; search **meters above**, **mod** or **prompt** finds it there). Settings opens 680 pt tall where the screen allows (was 600), with every page's preview in full; squeezed under 600 pt (a small screen), each preview folds to a strip you can open. A few expert settings fold under **Advanced** at the bottom of their page: Desk's Margins, Desk Look's hex colors (Colors keeps the presets) and Notch's Size and Notch text color. Message keeps **Add Line**, **List | Text**, **Save** and **Revert** at the top while the list scrolls; Add Line puts the new line at the top of its day's lines with its settings open and on screen, and the rotation choices fold to a summary while they are as shipped. **Text under the camera too** no longer sits dim at a height of 0: turning it on sets Extra height below to 18 pt, so the strip shows at once. Every saved setting reads as before. New for the smoke tools: `settings <page> <anchor>` (such as `settings notch glow`), `settings-search <words>`, `settings_anchor_visible` and `settings_preview_folded` in state.yaml, and the `settings-reach.yaml` scenario.
- **Change the shortcuts.** On General, Shortcuts, each switch has its keys beside it: click them, press a new combination, it saves; Escape cancels, and **Reset to ⌥S** (or ⌥J) brings the default back. A combination needs ⌘, ⌃ or ⌥ (Shift alone isn't enough) and can't be the other shortcut's keys; if macOS refuses to register them, a note under the switch says another app uses them (macOS doesn't flag every clash, system shortcuts such as ⌘Space included). The switch's label follows the keys (**⌃⌥S opens Settings**). The keys are stored as `hotKeySettingsKeyCode`/`hotKeySettingsModifiers` and `hotKeyJoinKeyCode`/`hotKeyJoinModifiers` in the Desk suite; none saved means ⌥S and ⌥J, so existing installs are unchanged. New for the smoke tools: `hot_keys.join_keys`, `settings_keys`, `join_taken` and `settings_taken` in state.yaml, the `hot-key settings|join <keys>|default` action and the `shortcut-keys.yaml` scenario.

## v2.10.1-mac — 2026-10-08

- **Fixed: the Arrange Desk panel was invisible in 2.10.0.** Its window opened at zero size, so Cancel and Done never showed (Return and Escape still worked). It now opens at its full size, centered above your windows.
## v2.10.0-mac — 2026-10-07

- **Menu items and buttons say where they go.** An item that opens Settings now names the page as the sidebar does: the two Look pages are **Desk Look** and **Widget Look**; the clock's two-finger menu has **Desk Look Settings…**; the camera and mic indicators' menu, Integrations' notch glow rows and the Now Playing and Watchers pages have **Notch Settings…**; Now Playing and Watchers open the Layout page with **Desk Layout Settings…** (Arrange Desk… is only Arrange mode now). An item that does something else says what: the message's menu has **Edit Messages…**. In a menu that also has a page's own Settings item (the clock, the message, the meters and the widget's cards), the shared Settings… reads **All Settings…**; the menu bar item's and the widget's menus keep Settings…. Tools, Camera Light is now **Camera Fill Light**, and so is its section on the Notch page.
- **The clock, the message and the Claude line take clicks.** A two-finger click on the Desk's clock, its message (a special day's stack and lines taking turns included) or the Claude line now opens Sanduhr's menu instead of the Finder's desktop menu; the clock's menu adds **Desk Look Settings…** and the message's **Edit Messages…**, and their **Settings…** reads **All Settings…**. A plain click on the clock opens Settings, Desk Look, and on the message Settings, Desk, Message. Desktop icons right beneath those pieces can't be clicked there while this is on; a file dragged from elsewhere on the desktop still passes over them to the Finder. Settings, Desk Look has the switch, **Clock and message take clicks** (on); off lets every click there through as before.
- **Switch Sanduhr's mod on and off per Claude Code folder.** Settings, Mods now has a box at the top for Sanduhr's own mod (the meters above Claude Code's prompt) with a switch for each Claude Code folder. Off writes `"sanduhr-meters@inline": false` under `enabledPlugins` in that folder's settings.json and keeps everything else; On takes exactly that out again. In a folder that doesn't load it yet, On asks, then adds the mod's folder to `env.CLAUDE_CODE_PLUGIN_DIRS`, pinned to the version this Sanduhr carries. Sanduhr keeps a receipt of every change, so switching back or **Remove** puts settings.json back byte for byte. Because a project's `enabledPlugins` beats your own, the page checks your projects' settings (and managed settings) after each switch and says so when one keeps the mod on or off ("A project setting keeps it on in ~/code/app"). A pinned version shows **Update** when Sanduhr carries a newer one; if the new version can do something the old one couldn't (a new `$` call by Claude Code's validator, or running programs, the network or files by Sanduhr's own scan), it asks before switching. Other mods stay read-only for now, and the Combine sheet's mod chips link to the page.
- **A look for every song.** Settings, Desk, Now Playing has a new **Style what's playing** switch (off by default). On, the song on your notch wing, the strip under the camera and the Desk line draws in its own gradient and letter style, the Desk line's position bar included. Until Claude suggests a look for a song, it wears one picked from its name: one of the eight palettes (synthwave, sunset, ocean, aurora, ember, bubblegum, toxic, gold) and small caps, italic, bold or bold italic in your Desk font, the same look every time that song plays. Claude Code picks looks for songs you play through the MCP server's new `propose_now_playing_looks` (2 to 4 colors that read on the black notch, a letter style and a mood of up to three words per song). Each suggestion shows on the Now Playing page with every song drawn in its look; Save keeps them, Dismiss drops them, and **Let Claude style songs directly** (off by default) saves them at once. Saved looks match a song by artist and title in any app and are kept in `now-playing-looks.json` in Sanduhr's folder until you press **Clear Looks…**; that file is the only place a song name is kept. Looks worked out for what plays stay in memory.
- **Themes can style the widget title.** A theme file may carry `title_ink` (a gradient of 2 to 4 colors) and `title_style` (bold, italic, small caps, script, fraktur and the other letter styles), and the widget's "Sanduhr" title draws in them; themes without them look as before. Claude's `propose_theme` takes both, and the theme check measures each gradient stop against the card like the text. `docs/themes/template.json` lists the two fields.
- **Arrange the Desk on the desktop.** Pick **Arrange Desk…** from the menu bar item's menu, the widget's menu, any Desk two-finger menu (the meters, the meetings, the account name, now playing, the watchers), or the new button on Settings, Desk, Layout, and every piece shows an outline and a round handle. While Desk is off the menu item is greyed and says why. Drag a piece toward any of the eight places: they light up as you drag and it snaps to the nearest. Drag it up or down its own stack to reorder it, and drag its handle to resize it in 10% steps from 60% to 160%. The bar with Cancel and Done floats above every window in the middle of the screen, so no app window can hide it, and Settings steps aside while you arrange and comes back when you finish. Nothing is saved until you press Done (or Return); Cancel (or Escape) puts every piece back exactly as it was. While arranging, the whole desktop takes your clicks, so nothing reaches the Finder by accident; afterwards clicks pass through to the desktop exactly as before. It writes the same layout Settings does, the Dock clearance and the notch still apply, and with Reduce Motion pieces move without the snap.
- **Sanduhr's meters above the prompt, animated.** The meters mod's band now takes the looks you set in the Combine sheet's Style popover for Sanduhr's session, weekly and reset segments (one color or a gradient per character, the letter styles, bold, italic, dim, underline) and adds what a statusline can't: a bar sweeps once with a small white light when its limit crosses 50, 75 or 90%, a limit within ten minutes of its reset shimmers its reset words, and a nearly full limit's percent glows, every 4 seconds. It redraws 12 times a second only while something moves, and otherwise once a second at most, only when something changed. Reduce Motion stills it, and so does the mod's new Motion option. The Combine sheet has a new checkbox, "Show Sanduhr's meters above the prompt instead (animated)": your segments stay in the statusline, and Sanduhr's meters move to the band (context and model stay where they are). The mod is now 0.2.0.
- **Watchers above Claude Code's prompt.** A new switch in Settings, Integrations, Watchers, "Show watchers above the prompt" (off by default), draws a row per watcher in the meters mod's band: the state mark (running, waiting on you pulsing, passed with a check that fades, failed with a red warning triangle, lost touch in grey), the title (the short one in a narrow terminal), the time so far and the progress. Sanduhr hands them over in `band.json` in its folder, readable by you only: an agent's watcher's title, short title, state, progress and times, and for Claude Code's background work only its kind and state, never its description. The file is rewritten on each change and each minute, the rows go when Sanduhr quits, and switching off takes them out.

## v2.9.0-mac — 2026-10-07

- **Claude Code's hooks no longer launch Sanduhr.** The notch glow hooks used to open a `sanduhr://` link, which macOS hands to the installed app and starts it if it isn't running: with a second copy running (a dev build), every finished turn launched the installed one, and a hook could bring back a Sanduhr you had quit. They now post a system notification (`notifyutil -p com.626labs.sanduhr.claude-code.waiting` or `.done`) that reaches whichever Sanduhr is running and does nothing when none is. Settings, Integrations shows hooks installed by an earlier version as Outdated; Install updates them in place and Remove still takes them out exactly. The Stop hook hands over background work only while Sanduhr runs, and a report left from a time Sanduhr wasn't running is dropped unread. The `sanduhr://claude-code` link still works.
- **On special days: stack, take turns or scroll.** Settings, Message has a new "On special days" choice for how a date's lines share the Desk with the day's line. **Stack** (the default) shows them all, the date's lines on top. **Take turns** shows one line at a time, crossfading from the date's lines to the day's line and round again. **Scroll** moves them up one after another like a slow ticker. Pick how long each line shows: 5 s, 10 s, 30 s, 1 min or 5 min. The message keeps one size while lines change, so nothing beside it moves; each line keeps its own effects, and a `{write}` line writes itself in each time it comes round. The notch's Message shows the same line at the same moment. With Reduce Motion lines swap without a fade or glide, and nothing changes while the Desk is covered or the screens sleep. On a day without special lines nothing changes at all. The Message preview shows your choice live.
- **Changed: special days add to the day instead of replacing it.** A date line (`10-31: happy halloween.`) used to be the only line the Desk showed on that date. Now it shows above the day's usual line, so a birthday no longer hides your "good vibes only" (pinned or not), and every line for that date shows (two birthdays on one date both show; more than three take turns hourly, three at a time). The date's lines draw a little smaller than the usual line, each with its own effects; the notch's Message shows the first of them on that date. If you relied on a date line replacing the day's line, this is a deliberate change.
- **Fixed: weekday lines took turns badly.** Several lines for one weekday now come round in turn, one each week; before, seven Friday lines always showed the same one, and other counts repeated or skipped. Weekday lines still replace the every-day lines on their day, unless you switch on Settings, Message's new "Mix every-day lines in on days with their own line", which lets them take turns together. Each row in the editor now says what happens to it ("Fridays · takes turns with 2 others", "Every day · steps aside on days with their own line"), and "Today:" lists everything the Desk draws today. Claude's Desk message tools know the new rules and suggest birthdays and holidays as date lines.
- **A Message editor anyone can use.** Settings, Message is now a list of your lines, each drawn as the Desk draws it. Edit a line to set **When** (every day, a weekday, or a date), its **Text**, and its look with buttons instead of tags: **Color** (the Desk's, one color, or a gradient of 2 to 4 colors, with eight named palettes: synthwave, sunset, ocean, aurora, ember, bubblegum, toxic and gold), **Glow** (on, off, as the Desk), **Size** (0.5 to 2 times), **Letters** (bold, italic, small caps, script, fraktur and the rest) and **Motion** (none, write in, shimmer, sweep). The row's picture changes as you do. Add Line, Duplicate, Delete, drag to reorder (or Move Up and Move Down), Pin a line so it stays, and the daily or hourly rotation all sit on the page; Save writes the file. Fridays' "ship it." in a script sunset gradient with a sweep is a few clicks, and the file holds `Fri: {ink:#ff7e5f,#feb47b,#ffd86f} {font:script} {sweep} ship it.` **Edit as text…** still shows the file itself, now with the tag reference beside it; both views edit the same file and switching keeps your unsaved edits. A file you wrote by hand opens in the list and saves back exactly as it was when you change nothing; lines the editor can't represent (a tag Sanduhr doesn't know, two motions on one line) show as written and stay that way, and notes and blank lines keep their place. Claude's suggestions still arrive in the card at the top, and **Ask Claude** has an example prompt to copy.
- **EsteFont Pro, the Desk's new handwriting.** EsteFont Pro (Regular and Bold, version 3.000) by Estevan Hernandez now ships inside Sanduhr beside EsteFont 26, loaded for Sanduhr only like it (nothing is installed on your Mac). A new install's Desk draws in EsteFont Pro, the clock's time in its Bold face. If you already picked a Desk font it stays, EsteFont 26 included; if your Desk was drawing in EsteFont 26 because you never picked one, it keeps EsteFont 26; a picked font that is no longer installed now falls back to EsteFont Pro. Both font lists (Settings, Desk, Look and Settings, Widget, Look) put EsteFont Pro first and EsteFont 26 right after it, and the widget's semibold and bold text uses the Bold face of either. Settings, About credits both, and the third-party notices carry EsteFont Pro's license.
- **Letter styles and a light sweep for Desk messages.** Two new tags for a line's text. `{font:small-caps}` draws it in a letter style: `bold`, `italic`, `bold-italic` and `small-caps` in your Desk font itself (its Bold face, a slant, capitals with the lowercase letters at x-height size), and `sans`, `mono`, `double-struck`, `script` and `fraktur` as Unicode letters, the same nine styles the statusline offers (`{font:smallcaps}` works too). `{sweep}` sends a small white light, three letters wide, across the line once when it appears, as the now-playing mod's title does; `{sweep:30}` repeats it every 30 seconds (2 to 3600). For example `{font:smallcaps} {sweep} showtime.` With Reduce Motion nothing sweeps; the sweep also rests while the Desk is covered or the screens sleep, and costs nothing between runs. The notch now shows a message line without its tags, in its letter style. Settings, Message's Replay sweeps a `{sweep}` line at once. Claude learns both tags from the MCP server's Desk message tools, and a tag Sanduhr doesn't know still shows as written.
- **More places on the Desk, your order, a size per piece.** Settings, Desk, Layout now offers eight places: the four corners plus Top center, Bottom center, Middle left and Middle right. Top center sits just below the notch, and below the island when it's on. A new Order list shows each place's pieces top to bottom: drag a piece up or down to reorder it, or onto a piece in another place to move it there (VoiceOver has Move Up and Move Down). Each piece has its own size, 60% to 160%, scaled from the clock size in Look (the message from its own size), and it keeps that size when it moves. The map at the top of the page draws every piece where it will sit, in its order and at its size, with the notch and the Dock, and changes as you do. The Dock clearance and the click areas cover the new places. Your current layout looks exactly as before, and a layout string with a place Sanduhr doesn't know puts that piece where it normally goes instead of hiding it. Margins stay the same for every place. Pieces in different places never draw over each other: with something at Top or Bottom center, the sides keep to the room the center leaves (a long message wraps and shrinks short of it), and a Middle left or right piece sits between its side's top and bottom pieces, which push it instead of covering it.
- **A Mods page: see every Claude Code mod you have.** Settings, Mods (under Integrations) lists every mod and plugin each Claude Code folder loads: the plugin folders in its settings, its installed plugins, plugin folders in its skills folder, and mods a session made (which load in that session only). Each shows its name, version, description, where it loads from, whether it is On, Off or Missing, and what it touches: what it draws in Claude Code (a band above the prompt, a pane, a status entry, toasts, slash commands, by name) and whether its code runs programs, uses the network or reads and writes files. A mod's surfaces are drawn as a sketch in a terminal frame, blocks in place of its content. Sanduhr finds all this by reading files; no mod runs. **Check** asks Claude Code's own validator (`claude plugin validate`), which reads a mod without running it, and shows a risk card: whether Claude Code would load it, its errors and warnings, what it hooks and calls, and a low, medium or high risk with the reasons (programs, the network, writing files and steering Claude's tool calls are high). It gives up after 10 seconds; without Claude Code's command line the button says why it is off. A card on top counts mods, plugins, how many are on, and folders. The page is read-only: it never turns a mod on or off or edits a settings file. Backup copies of a Claude Code folder (`*.config-backup-*`) no longer show up as folders here or in Integrations.

- **A live preview in every settings pane.** Each Settings page that changes something you see now opens with a picture of it: the notch island at its true proportions with its wings, the strip, the camera and mic indicators and a Test Glow that glows the card with the real notch (a Mac without a notch shows the top tab); a map of the screen with every Desk piece in its corner and the Dock on its edge (Layout); a Desk corner with the message, clock and meters in your fonts, sizes, ink and glow (Look); the meters with their warnings and hidden limits (Meters); today's message with its effects and a Replay for `{write}` and `{shimmer}` (Message); a wing playing, paused and with nothing playing, and the Desk line (Now Playing); the widget's cards in your theme and font (Widget Look, Pacing & Focus); the menu bar item as it will read, both readings for Rotate (General); and Sanduhr's statusline in a terminal frame with a watcher (Integrations). Each is drawn by the same views as the real thing and changes as you change a setting. Your own numbers, meetings, track and watchers show where Sanduhr has them; until then the card shows made-up ones and says "Sample". Reduce Motion stills them, VoiceOver reads each in one sentence, and nothing captures the screen.
- **Camera and mic indicators on the notch.** A red recording dot while a camera is in use, and an orange mic glyph while any app uses the microphone, set in Settings, Desk, Notch, Camera and mic (both off by default). **Show the red dot** is Never, For cameras without a visible light, or Always: a MacBook's camera has its own green light, so the middle choice shows the dot only for an external or Continuity camera, or the built-in one with the lid closed. The mic has its own switch. They sit on the island beside the camera (left or right, your pick), which grows to fit them so the wings keep their room; pick **Camera and mic** for a wing or the strip under the camera to show them there instead. With the island off, or on a screen without a notch, they show in a small black tab at the top. They fade in and out over a quarter second, and the dot breathes gently (switch it off; with Reduce Motion it holds still and nothing fades). When they go, the island and its wings return exactly to where they were. They are indicators only: a click shows what is in use ("Camera in use", "Microphone in use") and Indicator Settings…, and Sanduhr never mutes or changes a device. Sanduhr learns only that a camera or the default microphone is in use, never which app or anything captured; no permission is asked, nothing is recorded, logged or saved. The mic follows the default input device as it changes (a headset connecting). They run while Desk does and sit alongside watchers and now playing.
- **Fixed: a failed watcher looked like a camera light.** A failed watcher now shows a red exclamation mark in a triangle instead of a red dot, so the camera indicator is the only red dot in Sanduhr. Waiting on you stays amber; VoiceOver still says "failed".
- **A signed-in account no longer offers "Sign In Again".** On an account's page the button reads Replace Sign-In… while the account works, and Sign In Again… only once its session has expired, next to "Session expired", so a working account never looks signed out.
- **"Share with Claude" is now "Share with your agents".** The old name read as if Sanduhr sends your data to Anthropic. It never does: the choice decides what Claude Code and Claude Desktop sessions on this Mac can read through Sanduhr's MCP server, and its caption now says so. Nothing else changed.
## v2.8.0-mac — 2026-10-07

- **Watchers: live eyes on work in flight.** A watcher is a small live card on the notch or the Desk: a state dot (running, waiting on you, passed, failed), the title, the time so far, the progress when there is a total and a one-line note. Two switches in Settings, Integrations, Watchers, both off by default. **Let agents show watchers** lets Claude Code put one up through the MCP server's new `watch_start`, `watch_update` and `watch_end` (a CI run, a deploy, a long test run), with an https link a click opens; off, the server refuses them. **Show Claude Code's background work** turns a background shell, monitor, subagent or workflow into a watcher on its own, ending when it leaves the session's list; the notch glow hooks carry it (Install updates an older copy, shown as Outdated), handing over only each task's kind, status and short description, never a command or anything from the conversation, and Sanduhr deletes it as it reads it. Place watchers like everything else: Watchers for a notch wing or the strip under the camera in Settings, Notch (the most urgent one: its full line once, scrolling through when it doesn't fit, then a short "PR 140 · 4/12 +1"; the intro plays again when the top watcher or its state changes, never with Reduce Motion; agents can pass `short` to `watch_start` for that name), or the Watchers element in Settings, Desk, Layout (up to four). Waiting on you pulses and glows the notch once; passed shows a check and fades; failed stays until you dismiss it; a watcher that goes quiet greys as lost touch. Two-finger click for Dismiss, Dismiss All and Watcher Settings…. A new **Work account** switch in Settings, Accounts, Data marks an account's Claude Code folder as work: its watchers (and any an agent flags as work) hide in demo mode. Watchers live in memory only. The MCP server is now 0.5.0-mac.
- **Pick the segments you keep when combining statuslines.** Combine no longer means all or nothing. The sheet runs your statusline once against sample data and shows its segments as chips, line by line, cut on the separator it uses (`|`, `·`, `│`, `•`, powerline arrows or wide spaces), which is shown and can be changed per line; Sanduhr's own segments are chips too: session, weekly, weekly reset, and now context and model, read from Claude Code. Click a chip to keep or drop it and the preview shows the final line as it will look. Your segments are recognized by how they start, not where they sit, so one that comes and goes (a git branch outside a repository) never moves the others, and segments your statusline adds later stay unless you turn that off. What remains is rejoined with your own separators and colors (powerline arrows redrawn between new neighbors); a line you drop entirely goes, and Sanduhr's meters always show. When a line can't be split safely, it stays whole. Picks live in the statusline command itself, so Update keeps them and Remove still puts your statusline back exactly as it was; combined statuslines from before keep working unchanged. Each line has its own **Split yours on** choice (how Sanduhr reads your line), apart from **Join with** (the glyph between segments in the final line: same as yours, `│`, `|`, `·`, `•`, powerline arrows or two spaces, applied to Sanduhr's part too), and both update the preview at once. Every control has a short caption and a tooltip, and each of Sanduhr's chips says what it prints. **Test with live data** runs your statusline again with Sanduhr's current numbers, the time, and the model and context of your latest Claude Code session in that folder, refills the chips (new segments appear as new chips) and the preview, and says when it ran ("Tested 12:04 with live numbers"). A **From your mods** section lists the mods the folder loads that draw a status entry; Claude Code draws those beside the statusline, so they are shown read-only, with a "Claude Code's status area" row in the preview. Your segments are named by what they show (Branch, Cost, Model, Context, Session, Weekly, Tokens, Time, Directory, or "Your segment"), each chip with its name, its live text and a tooltip, styled like Sanduhr's and the mods' chips. When two sources show the same thing, both chips get a badge ("Also shown by Sanduhr: Context"), a summary sits above the preview ("2 duplicates: Context, Model"), and yours against Sanduhr's resolves in one click (Keep yours / Keep Sanduhr's); a mod that shows usage (or Sanduhr's own meters mod) is flagged against Sanduhr's meters. Each of your and Sanduhr's chips has a **Style…** popover: keep its own colors, or one color or a 2 to 4 stop gradient (truecolor), bold, italic, dim, underline, and a letter style (bold, italic, bold italic, sans, monospace, double-struck, script, fraktur, small caps); the statusline applies it each refresh, and statuslines can't animate, so there's no shimmer. Powerline arrows are drawn by Sanduhr in menus, chips and the preview (the app's fonts don't have them), and the menus name them "Powerline arrow (needs a Nerd Font)".
- **Combine Sanduhr's statusline with yours.** Claude Code shows one statusline, so installing Sanduhr's into a folder that already has one used to mean replacing yours. Settings, Integrations now asks: Combine (the default), Replace or Cancel, with a preview of both ways to combine drawn from sample data, colors included. Combine keeps your statusline and adds Sanduhr's meters, on a row of their own under yours or on the same row after yours (moving to their own row when the terminal is too narrow); the row then reads "Combined with your statusline". Your line runs first with the same input Claude Code gives it; if it takes over 1.5 seconds or fails, Sanduhr's meters still show and nothing of it is left running, and its own output stays when it exits with an error. Your statusline's padding, refresh interval and vim setting carry over (for Replace too), and Remove puts your statusline back exactly as it was. When the widget hasn't saved fresh numbers for a while, the meters use Claude Code's own limits instead, marked with `*`.

## v2.7.0-mac — 2026-10-06

- **Now playing no longer leaves a blank spot.** A notch wing or the strip under the camera set to Now playing used to go plain black whenever nothing played. Now it shows something else until the next track: by default what that spot shows when Now playing isn't picked there (the next meeting or the time on the left, the Claude meters on the right, the next meeting or the meters under the camera), or whatever you pick in Settings, Desk, Now Playing, When nothing is playing (the time, the meters, your message, or Nothing for the old plain black). It counts while paused with Hide while paused on and for an app you switched off too. The stand-in is the real thing: its own width (no room for Next), and a click on it opens Settings as on any other wing. Settings, Notch says what a wing or the strip on Now playing shows meanwhile. The Desk line still simply hides.
- **A welcome tour for new installs.** After a fresh install's first sign-in, once the first fetch succeeds, "Welcome to Sanduhr" walks through five steps in the What's New window's look: your own session and weekly meters with the pace tick, the Desk (switch it on or off, and Match Desk for the widget), what the menu bar shows (and the notch, on a Mac that has one), more than one account, and Claude Code (the Claude Usage page and Integrations). Each choice is the real setting, saved as you make it; Show me opens the widget or the right page of Settings and leaves the tour open. Next or Return moves on, Back goes back, Skip the Tour (or Escape) closes it with every setting as it was, and Finish ends it. Nothing installs from the tour. It shows once: never after an update or on a Mac that already had a key or accounts, and What's New waits until it is done, then shows only newer cards. Take the Tour… in Settings, About and in the menu bar, widget and Desk clock menus opens it again any time.
- **Sign in to Claude inside Sanduhr.** The welcome sheet, Add Account and each account's page now open claude.ai's own sign-in in a Sanduhr window, and the session key is saved the moment you're signed in: no DevTools, no copying cookies. The window's web view keeps nothing (its cookies are in memory for that one sign-in and gone when it closes), and nothing from it is logged. Google refuses sign-in inside apps, and an account made with Google is sent to Google even from Continue with email, so for those accounts the window shows the steps to sign in in your browser and paste the key (Open claude.ai in Browser, Paste a Key Instead). Paste a Key Instead stays on every sign-in window. An expired session now reads "Session expired — sign in again".
- **Fixed: the now-playing helper could outlive Sanduhr.** If Sanduhr crashed or was force quit, the small helper that reads what is playing kept running in the background. It now runs under a watchdog that stops it within two seconds of Sanduhr going away; a normal quit stops it at once, as before.
- **Fixed: the widget's theme strip lost its theme name.** On macOS 26 it read "Theme:" with the arrow in front and no name; it shows "Theme: Obsidian ⌄" again.

## v2.6.0-mac — 2026-10-04

- **What's New after an update.** After Sanduhr updates, a What's New window shows once, a moment after the widget and Desk are up: one header for the releases it covers ("New in 2.4.0 – 2.6.0", or just "New in 2.6.0" for one), then a card for each big feature since the version you last saw (newest first, at most 8), each with a symbol or a small live preview (the Desk message writing itself in, EsteFont 26, a notch wing, the menu bar) and a Show me button that closes the window and opens the right page of Settings. This update's eight cards cover what arrived since 2.4, related features sharing a card: now playing, Claude writing your Desk messages and themes, the Dock-aware Desk, EsteFont 26, the Claude Usage page, the Claude Code integrations (the notch glow included), more than one account (following included), and the menu bar with limits that come and go. A fresh install never shows it (onboarding covers that), and while onboarding is up it waits for a later launch. Tick Don't show after updates to stop the automatic showing; Settings, About has What's New… any time, and so do the menu bar, widget and Desk clock menus, under Check for Updates….
- **EsteFont 26, built in.** The Desk's handwriting now ships inside Sanduhr: EsteFont 26, Regular and Bold, by Estevan Hernandez, loaded for Sanduhr only (nothing is installed on your Mac). A new install's Desk draws in it with no font installed, the clock's time in the Bold face. If you already picked a Desk font it stays; if you never picked one, the Desk keeps the system font it had; a picked font that is no longer installed falls back to EsteFont 26. It is first in both font lists (Settings, Desk, Look and Settings, Widget, Look); the widget keeps its theme fonts unless you choose it, or use Match Desk. Settings, About credits it, and its license is in the third-party notices.
- **Desk items move clear of the Dock.** Whatever sits in a Desk corner on the Dock's side (the message, the clock, the Claude line or meters, meetings, now playing) no longer hides under it. With the Dock always shown, those corners sit just clear of it with the usual margin, at the bottom or beside a Dock on the left or right, and follow it when it moves or changes size or when screens change. With an auto-hiding Dock they rest at the edge and rise with the Dock: they start the moment it does (after its own reveal delay at the edge) and take as long as its own animation, check that it really came up and drop back if it did not, then settle back in step with it as it hides (they jump with Reduce Motion). Sanduhr only reads the Dock's settings and where its window is, needs no new permission, and checks only while the pointer is at the Dock's edge or over it, so it costs nothing otherwise. A Dock shown by Mission Control while the pointer is elsewhere is followed once the pointer comes near.
- **Claude proposes themes.** With the Sanduhr MCP server installed, Claude Code can design a widget theme for you (`propose_theme`, the Windows tool: a theme JSON, an optional file name, apply or just save). Sanduhr checks it the way Windows does (the fourteen colors, the dials, text contrast on the card, a pace marker that shows on every bar, one accent hue) and refuses a broken one with the fields to fix. By default it waits for you: Settings, Widget, Themes shows "Claude suggested a theme" with a live preview card, the theme's description, and Save, Save and Apply or Dismiss; Themes in the sidebar gets a badge, and while alerts are on a quiet notification says so. Turn on **Let Claude change themes directly** on the same page to skip the question. A saved theme joins your themes with its description; your own themes are never overwritten (a taken name gets `-2`) and the built-ins can't be replaced. Claude is told what happened, with the theme you had before so you can go back. The server is now 0.4.0-mac.
- **Claude writes your Desk messages.** With the Sanduhr MCP server installed, Claude Code can read your Desk messages (`get_desk_messages`: every line, whether one is pinned, the rotation and today's line) and suggest new ones (`propose_desk_messages`, to add lines or replace the list, with a note). Claude never writes the list itself: Sanduhr checks each suggestion (up to 60 lines of 120 characters, the `Mon:` and `10-31:` prefixes, the effects) and shows "Claude suggested N lines" in Settings, Message with the note, Add (or Replace), Review… (each line drawn as the Desk would draw it) and Dismiss; the Message item in the sidebar gets a badge, and while alerts are on a quiet notification says so. Turn on **Let Claude change the messages directly** in Settings, Message to skip the question. Add skips lines already in the list; Replace keeps the notes at the top of the file. The list as it was is kept as `messages.txt.previous`. Claude is told what happened (added, waiting for you, or refused and why). Update the server with Settings, Integrations (or `bash mac/integrations/install.sh`); it is now 0.3.0-mac.
- **Effects for each Desk message.** Start a line's text with tags, in any order: `{ink:#ff2a6d,#05d9e8}` gives it its own ink (one to four colors, a gradient from two), `{glow}` or `{noglow}` turns its glow on or off, `{size:1.3}` makes it larger or smaller (0.5 to 2 times the message size), `{write}` draws it in, left to right like handwriting, once when it appears, and `{shimmer}` sends a slow light across it every 8 seconds. For example `Fri: {ink:#ff2a6d,#05d9e8} {glow} ship it.` A tag Sanduhr doesn't know shows as written, so a typo never hides a line. With Reduce Motion a `{write}` line simply appears and nothing shimmers; the shimmer also rests while the Desk is covered or the screens sleep, and a line without these effects costs nothing. Settings, Desk, Look has a new switch, Glow around the message (on, as before).
- **Now playing on the notch and the Desk.** The song or video playing on your Mac can show as "▶ Title · Artist" wherever you place it, like everything else: pick Now playing for either notch wing or the strip under the camera in Settings, Notch, or give it a corner in Settings, Desk, Layout, where it shows as a line with a thin bar for how far into the track it is. Placing it is all it takes; it is placed nowhere until you do, and it runs only while it is placed somewhere and Desk is on. A title too long for its wing scrolls through once when the track starts, then rests at its beginning (never with Reduce Motion). While paused, a wing shows a Next button at its outer edge: click the title to play, the button to skip. It follows any app that tells macOS what it plays: Music, Spotify, Pandora, and YouTube Music or Spotify in Chrome or Safari, updating within a second or two of a change. Click it to play or pause; two-finger click for Previous, Play/Pause, Next and Now Playing Settings…. Nothing shows while nothing plays, and Hide while paused hides it when you pause. Settings, Desk, Now Playing keeps the rest: Hide while paused, a switch for each app seen playing (so a browser's videos can stay off the notch), and buttons to arrange it on the Notch or the Desk. The page shows where the track comes from (or "Not placed anywhere"): Adapter working, or Fallback (Music and Spotify only) when macOS stops sharing what plays (Sanduhr checks at launch and after each wake, and then listens to Music's and Spotify's own change notices, no permission needed). An extra switch, Ask Music and Spotify directly, also asks them for their track when the fallback starts; macOS asks once per app before allowing that. Titles and artists stay in memory: never saved, logged or sent anywhere. Now playing uses mediaremote-adapter by Jonas van den Berg (BSD-3-Clause), credited in Settings, About, with its license in the app's third-party notices.
- **Fixed: a steady meter drew a solid block in its sparkline.** A meter whose readings barely move (less than 2 points apart) now draws a thin line at its level with a light wash beneath, instead of a block filling the sparkline.

## v2.5.0-mac — 2026-10-04

- **Thirty days of meter history, per account.** Sanduhr now keeps each account's meter readings for 30 days instead of about 2 hours, as the Windows app does; the sparklines on the cards look as before, drawing the last two hours or so. Settings, Accounts has a Meter history choice for each account, Off or 30 days (the default). Off stops recording that account's meters and asks whether to erase what was kept; the meters themselves don't change. Your existing history carries over.
- **A Data section for each account.** Settings, Accounts now groups what Sanduhr keeps for an account and what Claude can see of it under Data: Meter history (moved here), a Claude Code folder, Claude Code activity (Not tracked, Live only, Keep a record), Project names in the record (Names, Hidden, Full paths) and Share with Claude (Off, Meters, Meters and activity). Everything starts as before: no folder linked, nothing tracked, nothing shared. Sanduhr lists the Claude Code folders it finds in your home folder (`~/.claude` and `~/.claude-*` folders that hold a `projects` folder or a `.claude.json`), or you choose one; a folder links to one account and an account to one folder, and moving a folder to another account asks first. When exactly one folder is signed in to the same organization as the account, Sanduhr suggests it ("This folder is signed in to this account. Link it?"); it never links one by itself. The activity, project names and sharing choices are saved now and take effect with the next updates (live activity first, then the record and sharing with Claude).
- **Live Claude Code activity on the cards.** With an account's Claude Code activity set to Live only or Keep a record and a Claude Code folder linked, the widget's cards show a small "+1.5k" before the percent: the tokens Claude Code used in that limit since the last refresh, read from the linked folder's session logs, as the Windows app does. claude.ai's own numbers trail by a few minutes, so this shows what just happened; it starts again from zero at each refresh and updates every 30 seconds. Opus, Sonnet and Haiku work count toward the Opus, Sonnet and All Models weekly cards. Only token counts and model names are read, never what you and Claude wrote, and nothing is kept. Not tracked, the default, reads nothing.
- **A record of Claude Code activity, per account.** With an account's Claude Code activity set to Keep a record and a folder linked, Sanduhr now keeps a summary of each Claude Code session on this Mac (tokens by day, model, project and skill, cache tokens, when it started and ended; never what you and Claude wrote), so your history outlives Claude Code's own 30-day logs. It is recorded for every account that keeps a record, not only the one shown, at launch and after each refresh, in the background, and only new log lines are read each time. The files are the Windows app's usage vault, in the same format, under `~/Library/Application Support/Sanduhr/vault/`, one folder per Claude Code folder named by a short code rather than its path. Project names follow the account's choice: Names, Hidden (a short code per project instead of its name, still grouped by project) or Full paths; a change applies to sessions recorded or still running from then on, and sessions already finished keep the names they were kept with. Leaving Keep a record, or unlinking the folder while recording, asks whether to keep the record or erase it; Settings, Accounts, Data has a new **Erase this account's data** for the meter history and the record together, and Remove Account erases both. Live only and Not tracked never write anything. Nothing is uploaded; the Claude Usage page and sharing with Claude come in later updates.
- **Share with Claude, per account.** Share with Claude in Settings, Accounts, Data now decides what the `sanduhr` MCP server tells Claude Code about each account. Off, the default, answers as if the account weren't there. Meters lets `get_usage` show its meters and `get_usage_history` its daily meter peaks. Meters and activity adds three tools, as on Windows: `get_local_burn_by_project` (Claude Code tokens by project over the last 1, 7 or 30 days), `get_model_usage` (tokens by model beside each model's weekly meter) and `get_usage_history` (tokens per day from the record, with the top projects), read from the account's linked folder and its record. Project names follow the account's choice, now also used for sharing: Hidden gives Claude a short code per project, never the name, and full paths go out only with Full paths. `get_usage` also adds the account's own Claude Code tokens since the last refresh. Sanduhr lists the choices in `mcp-access.json` beside `snapshot.json` (accounts named by a short hash, never their names); without that file nothing is shared. The server stays read-only and offline. Run `bash mac/integrations/install.sh` again to update it.
- **The Claude Usage page.** Settings has a new Claude Usage page, under Accounts, also opened by Claude Usage… in the Tools menu of the widget, the menu bar and Desk. It shows one account at a time, the active one unless you pick another, in three tabs. **Overview**: today's Claude Code tokens (sent and received), the last 30 days as a strip of daily bars, and the top projects and skills; today always comes from the live logs and finished days from the record, and if the record falls behind (no pass in 15 minutes) everything comes from the live logs with a line saying so. With Live only, Overview reads the live logs alone. **Trends**: weekly totals over 4, 12 or 26 weeks with the top projects, the current week hatched as in progress, and weeks before the record began, or with gaps in it, drawn as "no record" rather than as empty bars; the footer says how far back the history goes. **Sessions**: every recorded session, scoped to Today, Yesterday, 7 days (the default) or All, so the token column answers "what used 800k yesterday"; sort by last active, project or tokens, click a row for its span, each day's tokens by model and its skills, and Export CSV… writes the list as shown to a file you choose (the Windows app's columns). Trends and Sessions need Keep a record and say so, with a button to the account's Data settings. Project names show exactly what is kept: with Hidden, the `p-` codes, which Sanduhr can't turn back into names. At the bottom of Overview, **Records on this Mac** lists every record Sanduhr keeps with its size, the oldest day it holds and its account, including records whose folder is no longer linked to any account, each with Show in Finder and Erase…; erasing the record of an account that still keeps one switches that account to Live only first. Open Vault Folder shows them all.
- **Install the Claude Code integrations from Settings.** Settings has a new Integrations page, under Claude Usage, listing your Claude Code folders (`~/.claude`, `~/.claude-*` folders, the ones linked to an account, or any you add) with the MCP server and the statusline for each: Installed, Outdated or Not installed, and Install, Update or Remove. Before installing, a sheet says what it means: for the MCP server, what each account's Share with Claude choice lets Claude read, with a way to Accounts; for the statusline, that Claude Code shows the active account's meters under the prompt. Installing adds one entry to that folder's settings (`mcpServers.sanduhr` in its `.claude.json`, `~/.claude.json` for `~/.claude`; `statusLine` in its `settings.json`) and leaves everything else in the file as it was, byte for byte; a copy of the file as it was is kept beside it with `.sanduhr-backup` added. A statusline of your own is replaced only after the sheet shows it, and comes back when you remove Sanduhr's. Remove takes out exactly what was added. A file that isn't valid JSON is left alone, with a message saying so. No `claude` command is needed. The scripts ship inside the app and are copied to `~/Library/Application Support/Sanduhr/integrations/`; an update to Sanduhr updates them there, without touching Claude Code's settings. They need Python 3.9 or later: Sanduhr uses Apple's when the Command Line Tools are installed, or Homebrew's or python.org's, and otherwise says what is needed rather than starting an install. `install.sh` still works for those who prefer it.
- **Meters above Claude Code's prompt.** Settings, Integrations has a third row per folder, Meters above the prompt: a Claude Code mod that draws the session and weekly bars above the prompt, like `Session ▕█████│▏░░░▏ 61% resets 2h 14m   Weekly ▕███████│█▎▏ 93% ⚠ resets Tue`, with the widget's colors, the pace mark, the reset countdown and a ⚠ when a limit nearly fills while its reset is still far off. It dims with the age when the numbers are a few minutes old, says so when the widget hasn't updated in 15 minutes or you're signed out, and draws nothing without Sanduhr. A short notice shows once when a limit starts warning and when the session limit resets. Choose both meters or one, one line or a line each, and a label of your own in Claude Code's settings for the mod. Installing adds the mod's folder to `env.CLAUDE_CODE_PLUGIN_DIRS` in the folder's `settings.json`, next to any mods you already load; Remove takes out only that. It reads only `snapshot.json`, with no network and nothing added to the conversation, and needs a Claude Code version with mods.
- **The notch glows when Claude Code needs you.** Settings, Integrations has a fourth row per folder, Notch glow when Claude needs you: two Claude Code hooks that tell Sanduhr when a session waits on you (a permission prompt, a question, the idle reminder) and when a turn finishes, by opening `sanduhr://claude-code?event=waiting` or `?event=done`. The link carries only that word, nothing about the conversation, and the hooks do nothing while Sanduhr isn't running. Turn the glow on in Settings, Notch, Glow for Claude Code: "When Claude Code is waiting on you" and "When Claude Code finishes" (both off), and "Not while a terminal is in front" (on: no glow while Terminal, iTerm2, Ghostty, Warp, WezTerm, Alacritty, kitty, VS Code, Cursor or Zed is the app in front). At most one glow of each kind every 20 seconds, and no "finished" glow right after a "waiting" one. The glow goes around the island or the plain notch like the others, and screens without a notch get it at the top center. Installing adds one entry to each of `hooks.Notification` and `hooks.Stop` in the folder's `settings.json`, next to any hooks you have; Remove takes out only those.

## v2.4.0-mac — 2026-10-04

- **More than one Claude account.** Settings, Credentials is now Settings, Accounts. Add Account… takes a name (Work, Team, whatever you like) and that account's session key; each account keeps its own key and its own usage history. One account is active at a time: the widget, the menu bar, Desk and the notch show it. With two or more accounts the widget's title shows the active name as a chip (click it for the next account), the widget and menu bar menus gain an Accounts submenu with Manage Accounts…, and Desk's Claude line starts with the name. Switching is instant, no relaunch. Your existing key becomes the Personal account when you update, with its history; nothing else changes.
- **Sign Out or Remove, per account.** Sign Out removes an account's key from this Mac and keeps the account and its history, ready for a new key. Remove Account deletes its key and its usage history and takes it off the list, after its own confirmation. Rename keeps the key and history with the new name.
- **Follow the account you're using.** With two or more accounts, Settings, Accounts has Follow the account I'm using, off by default. Turn it on and Sanduhr checks your other signed-in accounts every 15 minutes and switches to the one whose session meter is climbing while the active one sits idle. It never switches more than once in 30 minutes, holds off for up to 3 hours after you switch by hand, and stays put when you use both (the menu marks the other "· in use" and the chip shows a dot). After it switches, the chip and Desk read "Work (in use)" for a minute. No notifications.
- **Choose what the menu bar shows.** Settings, General, Menu bar picks the percent beside the hourglass: Session, Weekly, Whichever is higher (the default), or Rotate, which switches between the two every 8 seconds as "S 12%" and "W 96%". Only the session and the weekly all-models limit drive it now, so a model-specific or promo limit that is used up no longer pins the menu bar at 100%. The Desk menu switch moved into the same group.
- **Hide the limits that come and go.** Settings, Desk, Meters has a Show this limit switch for a limit that looks temporary: a promo limit, a limit whose reset is more than 8 days away, or a new limit in its first two weeks. Switch one off and it leaves the widget's cards, the Desk meters and the alerts. It comes back on its own when its window resets or it refills (its usage drops by 10 points or more), and at once if it stops looking temporary. The session, the weekly all-models limit and the model limits (Sonnet, Opus and the like) always show and keep just their warning settings. In compact mode the widget's one card is the fullest limit you still show.
- **A name already in use is flagged as you type.** In Add Account and Rename, a name another account already has (in any mix of upper and lower case) now shows "An account with that label already exists." under the field while you type, like the rule about allowed characters, and the Add Account or Rename button stays off until the name is free. Before, Add Account only said so after you pressed it.
- **Switch accounts from the Desk.** With two or more accounts, the account name at the start of the Desk's Claude line is now clickable: the pointer turns into a hand, the name underlines, and a click switches to the next account, like the widget's chip. The rest of the line lets clicks through to the desktop.
- **Switch, hide and silence from the meters.** Two-finger click a Desk meter or a widget card for that limit's menu: on the Desk, Show Widget (Hide Widget when it shows) at the top, then an Accounts submenu (with two or more accounts) to switch, Hide for a limit that looks temporary, Stop warnings for this limit (or Warn again for this limit when they are off), a Hidden Limits submenu (when something is hidden) to bring one back, and Meter Settings…, which opens Settings, Desk, Meters. The widget's usual items follow underneath. Settings shows each change at once, and a change in Settings shows in the menu. On the Desk the menu opens with any app in front, anywhere over the meters (between the label, the percent and the bar too), and the Finder's own desktop menu never opens there instead.
- **The Desk meters are passive.** A plain click on the meters now does nothing (no pointing hand either), so a stray click on the desktop never pops the widget up. The widget, its history and its tools are one two-finger click (or Control-click) away: Show Widget at the top of the meter's menu brings it back beside the meters. The one-time "Click the meters for history and tools" line under the meters is gone. The account name, meeting rows and the calendar note still take a plain click.
- **The Desk meter menu opens on the first two-finger click.** Move onto the meters and click straight away, or leave the pointer resting there while you switch apps: the meter's menu opens, not the Finder's. Desk now watches the pointer closely only while it is near the meters, the account name or the meetings, and not at all elsewhere.
- **Change the menu bar percent from the menu bar.** Right-click the hourglass for a Menu Bar Shows submenu, under Show or Hide Widget (and Accounts, with two or more): Session, Weekly, Whichever is higher or Rotate, the current one checked. A choice redraws the menu bar at once, and Settings, General, Menu bar shows the same choice.
- **Switching accounts is a crossfade.** The old account's meters fade out gently, over a little more than half a second, on the widget's cards, the Desk meters and the Desk's Claude line, and the new account's fade in as they arrive, in place: the widget keeps its height instead of collapsing and growing back, and nothing goes blank. If the new numbers take longer than the fade, a faint "Switching account…" shows where the meters were. The old numbers never sit beside the new account: the account name on the widget's chip and the Desk's line stays the old one until its numbers have faded out, then crossfades to the new one, the new numbers only show after that, the menu bar percent clears at once and the notch drops them. With Reduce motion on (System Settings, Accessibility, Display) the meters and the name swap without animating.

## v2.3.4-mac — 2026-10-03

- **Themes describe themselves.** Hover a theme in Settings, Widget, Themes to see a line on its look. Your own themes can carry one too: add a `"description"` to the theme file. Tooltips across Sanduhr also come up a little sooner.
- **Test the notch glow.** Settings, Desk, Notch, Glow has a Test Glow button that glows the notch once, whatever the switches say, so you can see the look before turning any of them on.
- **The right meters when your login has more than one organization.** Sanduhr tracked whichever organization claude.ai listed first, so a login with, say, a Max subscription and an API organization could show the API one's usage, or none. It now picks the organization with your Claude subscription, the same way the Windows app does.
- **The notch glow traces only what you can see.** The strip under the camera lives on the desktop layer, so an app window across the top of the screen hides it. The glow used to outline the hidden strip anyway, a halo around nothing. Now, when a window covers the strip as a glow starts, the glow hugs the wings alone; with the strip in view it goes around wings and strip as before.
- **The camera light lets go of the cameras cleanly.** Turning "Light up for the camera" off now removes every camera listener it added, and a listener macOS refuses is noted once in the log instead of going unnoticed.
- **Deleting your current theme's file switches to Obsidian right away.** Sanduhr now watches its themes folder. Delete the file of the theme you're using in Finder (or move it out) and the widget goes back to Obsidian at once, instead of keeping the deleted theme until the next launch; the log says so. Themes you add, edit or delete there also show up in the Theme menu and the Settings gallery without pressing Reload. A file that is still there but fails to load, say half-saved in an editor, keeps its theme until it loads again.

## v2.3.3-mac — 2026-10-03

- **Sign out.** Settings, Credentials has a Sign Out button. After you confirm, Sanduhr deletes your session key and `cf_clearance` from both the Keychain and the old credentials file, stops fetching and clears the meters. The button then reads "Signed Out" and stays greyed out until a key is saved again. The widget says "Signed out — sign in" (a click opens Credentials), Desk and the notch show the sign-in line, and the statusline and MCP server stop showing the old numbers. Your usage history and settings stay. Paste a key and Save to sign in again, no relaunch needed. The notch now also shows "sign in to Sanduhr" when claude.ai refuses the session key, instead of going blank.
- **A session key that doesn't work no longer hides the widget.** Sanduhr used to count any saved key as signed in, so with "Hidden while Desk is on" a relaunch with an expired or mistyped key hid the widget right when you needed it to fix the key. Now the widget shows for sign-in until the key has fetched your usage once, and again after Sign Out or when claude.ai refuses the key. Updating from 2.3.2 shows the widget once, until the first refresh succeeds; after that it follows your choice as before.
- **Choosing "Always shown" brings the widget back.** If an earlier choice had hidden the widget (say it tucked away after sign-in under "Hidden while Desk is on"), picking Always shown in Settings, General, Surfaces left it hidden, on every launch after. It now shows the widget as soon as you pick it.
- **A meter warning shows more than red.** A bar that is nearly full with its reset still far off now carries a small warning triangle before its percent, on the widget and on Desk, in the theme's text color or the Desk ink. Before, at the default 90% threshold a warning bar looked the same as any bar at 90% or more. VoiceOver reads a warning meter as "92%, nearly full" and the others as just the percent.

## v2.3.2-mac — 2026-10-03

- **Your session key moves to the Keychain.** Sanduhr now keeps your `sessionKey` and `cf_clearance` in the macOS Keychain instead of a file in Application Support. Nothing to do: on the first launch after updating, Sanduhr moves them over, checks the Keychain holds them, and only then deletes the old file, with no sign-in and no password prompt. If the move fails for any reason, the file stays and Sanduhr keeps working with it, and tries again next launch.

## v2.3.1-mac — 2026-10-03

- **Updates and About in Settings.** A new Sanduhr group at the bottom of the Settings sidebar. Updates shows the installed version and build, when Sparkle last checked (or Never), a Check Now button, and switches for checking automatically and for downloading and installing automatically. They are Sparkle's own settings, so Check for Updates… in the menus agrees with them, and a link opens this version's release notes. About shows the app icon, version and build, links to the website, GitHub, the release notes, the privacy policy and the license, credits Sparkle, and carries the copyright and the independence line: Sanduhr is an independent third-party tool, not affiliated with Anthropic.

## v2.3.0-mac — 2026-10-02

**The notch does more, and the widget can look like Desk**: choose what the notch shows, a camera light, a glow for Sanduhr's events; a theme gallery and a Match Desk theme; per-meter warnings on the Desk and the widget; and you choose when the widget shows.

- Under the Match Desk theme the widget's sparklines are a thin ink line instead of the horizon chart, which had no card behind it and read as a solid block.

- **The widget warns too.** A limit that is nearly full while its reset is still far off now turns red on the widget as well as on the Desk: its bar and percent go red, with a steady glow in the theme's color around the bar (in Desk's ink with Match Desk). It follows the same per-meter settings in Settings, Desk, Meters, so the two always agree, and a change there shows on both at once.
- **Quit says what it quits**: the menus now offer Show Widget / Hide Widget (just the floating widget) and **Quit Sanduhr für Claude**, which closes everything: the widget, Desk and the notch. Settings, General says the same under its Quit button.

- **One notch glow, and the plain notch glows too.** A Desk pulse no longer outlines the notch island's top edge, which put light along the screen edge beside the camera; it now fires the same soft halo as the Glow switches, down the sides and along the bottom, nothing at the screen edge. With the island off (or Desk off), the glow hugs the notch itself: its width and height, its rounded bottom corners, the same ink and fade. So a Mac that never extends the notch can still have it glow for alerts, meetings and the camera light, and the Glow switches work with the island off.
- **Desk warns when a meter is nearly full too early.** A Desk meter that is nearly full while its reset is still far off draws its bar in red, with a steady glow in the Desk ink around it, so a limit you are about to hit days early stands out. Each meter has its own setting in Settings, Desk, Meters: a switch, the fill that counts as nearly full (50 to 100%) and how far away the reset must still be (15 minutes to 3 days). Weekly limits warn at 90% with more than a day to go; the session meter is off until you turn it on (then 90% with more than an hour to go). Changes show on the desktop at once.
- **A Match Desk theme for the widget.** Pick "Match Desk" in Settings, Widget, Themes (or the widget's Theme menu) and the widget draws like part of your desktop: Desk's font, Desk's ink color or gradient for the text and bars, Desk's drop shadow, and no glass behind it. Change the ink, font or shadow in Desk's settings and the widget follows at once; its gallery card previews the ink you have now. A limit at 75% or more still turns orange, then red, so warnings stay visible. Your own font and subtle mode settings are kept and come back with any other theme. Also, reloading your themes now restyles the widget when the theme in use was edited, without picking it again.
- **You choose when the widget shows.** Settings, General, Surfaces has a Widget picker: "Always shown" (as before, and what an updated install keeps), "Hidden while Desk is on" (the widget steps aside whenever Desk is on and comes back when Desk is off; the default on a new install, which still shows the widget for sign-in and tucks it after the first fetch) and "Only when I open it" (hidden at launch and whenever Desk turns on or off, until a meter click, Tools or Show Sanduhr brings it). Showing or hiding it by hand still works and lasts until Desk next turns on or off or Sanduhr starts again; "Show the widget now" under the picker does it from Settings.
- **The notch glows for Sanduhr's events.** Settings, Desk, Notch, Glow has three switches: "For Sanduhr alerts" (any delivery, banner or Desk pulse), "A minute before a meeting" (once per meeting) and "When the camera light comes on". Each makes a soft halo in the notch text color fade in around the notch island (while Desk shows it) and out again over about three seconds. The island and its text stay as they are, and the glow never takes a click. All three are off by default.
- **The notch as a camera light.** Turn on Settings, Desk, Notch, "Light up for the camera" and, while any app uses a camera (FaceTime, Teams, Zoom, Photo Booth), a soft white light glows around the notch to light your face, above every app, full-screen ones included. It ends when the camera stops, never takes a click, and works with or without Desk or the notch island; on a screen without a notch it sits at the top center. Brightness and reach sliders sit beside the switch, and Tools, Camera Light shows it by hand to try it out. Off by default.
- **You choose what the notch shows.** Settings, Desk, Notch has a picker for the left wing, the right wing and the strip under the camera: the next meeting (or the time, or the Claude meters, when none is due within the hour), the time, the Claude meters, today's message, or nothing for a plain black wing. A wing still grows to fit its text. Until you pick, the notch shows exactly what it did before.
- **Themes you can see.** Settings, Widget, Themes opens on a gallery of every theme, built-in and your own, each a small preview of its background, card, bars and accent with its name. The one in use is marked; click another and the widget changes at once, and its Theme menu agrees. Pasting JSON, the agent prompt, the themes folder, Reload and Delete sit below the gallery.
- **Calendar access explains itself.** Click the Desk calendar note to open System Settings at Privacy & Security, Calendars. "Add Events Only" gets its own line saying Full Access is needed, and a grant made in System Settings shows within a minute, meetings and all, with no relaunch.

## v2.2.1-mac — 2026-10-02

- **Meters keep updating.** macOS put Sanduhr into App Nap (its windows sit on the desktop, under every app, so macOS counts them as hidden), which stopped the five-minute refresh. After fifteen minutes Desk dropped the meters from the notch as stale. Sanduhr now opts out of App Nap; idle sleep is unaffected. The refresh also keeps running while a menu is open.

## v2.2.0-mac — 2026-10-02

**Desk becomes home**: the meters live on the desktop, the widget is the toolbox, one Settings window, smarter alerts.

- **Desk meters**: a new `meters` piece draws a bar per Claude limit (session, weekly and any other weekly limits the widget shows) in any corner, in the Desk ink and font with its shadow: the label, the bar with the pace tick where the widget puts it, the percent (bars stop at full, the percent keeps counting past 100) and the reset time. Place it in Desk Settings, Layout ("Claude meters (bars)") or with `meters:br` in the layout. Desk now takes its numbers straight from Sanduhr instead of rereading `snapshot.json`, so the meters, the `claude` line and the notch move with every refresh, widget hidden or not; `snapshot.json` is still written for the statusline and the MCP server.
- **Desk is home on a new install**: the first launch on a Mac that has never run Sanduhr turns Desk on with the meters on the desktop (message top left; clock and meters bottom left). Meetings and the notch start off, so there is no Calendar prompt until you turn meetings on. The widget opens for sign-in and tucks away after the first successful fetch; the menu bar hourglass brings it back. Anyone updating from an earlier Sanduhr, or coming over from Sanduhr Desk, keeps exactly what they had.
- **The toolbox is one click away**: click the Desk meters and the widget comes back beside them (the pointer turns into a hand over them; the rest of the desktop still clicks through). A new **Tools** section in the menu bar hourglass's menu, the widget's two-finger menu and Desk's clock menu: Show or Hide Sanduhr, Deep Work, Pacing Calculators (keeps the cool-down and surplus readouts showing on every card instead of only under the pointer) and Cooldown Snake; each one brings the widget back first if it was hidden. A one-time line under the meters ("Click the meters for history and tools. Option+S for settings.") goes after the first meter click, or three days after it first showed.
- **One Settings window, one menu**: every setting now lives in one window, Sanduhr Settings, with a sidebar: General (which surfaces show: Desk, the notch and the widget; open at login; the shortcuts), Alerts, Credentials, the Desk sections (Layout, Look, Message, Notch) and the widget sections (Look, Themes, Pacing & Focus). It replaces the widget's settings sheet and the separate Desk Settings window, and opens with the widget hidden: Option+S, `sanduhr://settings`, a click on the notch island, the widget's gear, or Settings… in any menu. The menu bar hourglass's menu, the widget's two-finger menu and Desk's clock menu now list the same items in the same order: Show or Hide Sanduhr; Tools (Deep Work, Pacing Calculators, Cooldown Snake, checked while on); Refresh, Settings…, Check for Updates…; Quit. The widget's menu drops Compact Mode and Subtle Mode (the widget's compact button and Settings, Widget, Look have them). "Enable Pacing Calculators", which did nothing on the Mac, is gone; Pacing & Focus pins the calculators on every card, the same switch as the Tools item. Every saved setting carries over.
- **Alerts v2**: Settings, Alerts adds a pace warning ("Session on pace to run out at 3:40 PM", with the reset time), sent once per limit per window when a limit is on course to hit 100% before it resets (not in the first 10% of a window or under 20% used); an alert when a weekly limit resets, beside the session one; **Where alerts show**: a banner, a pulse on the Desk meter for that limit and the notch island, or both (Desk pulses fall back to banners while Desk is off); **Quiet hours** (they may cross midnight) that hold banners and sounds back without saving them for later, while Desk pulses still show; and a **Sound** picker with the macOS system sounds, the default sound or none, and a Preview button. Send a Test uses the chosen delivery and sound. All of it starts off, so alerts behave exactly as before until you change something.

## v2.1.0-mac — 2026-10-02

**Desk**, a second way to see Claude usage: drawn on the desktop under your windows and around the camera notch instead of in a window. Off by default; the widget is unchanged. Turn it on from the widget's menu (two-finger click), Desk Settings, General, Show Desk.

- **Desktop layer**: clock and date (font and size), the Claude meters (from `snapshot.json`, so they show with the widget hidden), today's next meetings with Teams, Zoom, Google Meet and Webex links (click to join, in Teams or Zoom when installed), and a line from `~/Library/Application Support/Desk/messages.txt` that rotates daily, with `Mon:` and `MM-DD:` tags for a weekday or a date. Each piece goes in any of four corners; margins, ink color or gradient, and drop shadow are settings. Click-through except on meeting rows.
- **Notch island** (notched MacBooks, its own switch, off by default): black wings beside the camera with the time or the next meeting within the hour and the Claude meters, above every app and in full screen; an optional strip under the camera on the desktop. Click it for Desk Settings.
- **Shortcuts**: Option+J joins the next meeting, Option+S opens Desk Settings, from any app, registered by Sanduhr (Carbon hotkeys, no Accessibility permission) while Desk runs. Desk Settings, General, Shortcuts turns them off; while on they take ∆ and ß.
- **Privacy**: Calendar access is asked only when meetings are on; join links are found on the Mac, and only a meeting's time, title and service are shown.
- **From Sanduhr Desk**: settings from Sanduhr Desk and the older Desk app are imported once (Desk switched on, notch kept as it was), and a running copy is quit. `sanduhr://` and `estedesk://` (`settings`, `join-next`) open Desk Settings and join the next meeting.

Also:

- **Native on Apple silicon.** Release builds are universal (arm64 and x86_64) and fail without both slices; 2.0.4 went out Intel-only and ran under Rosetta. Built, notarized and Sparkle-signed by `.github/workflows/mac-release.yml` (`docs/mac-release.md`).
- Copy, paste and undo work in every Sanduhr text field (an Edit menu now exists, unseen).
- Hiding the widget sticks across launches; Sanduhr keeps fetching, alerting and writing `snapshot.json` while hidden. Opening the app again while it runs toggles the widget.
- Claude Code integrations (`mac/integrations/`): a statusline segment and the `sanduhr` MCP server (`get_usage`, `ping`), Mac ports of the Windows ones with the same output and tool shapes. Both read only `snapshot.json`. Install with `bash mac/integrations/install.sh`.
- `snapshot.json` error kinds now use the shared closed set (`session_expired`, `cloudflare`, `network`).

**Platform:** macOS (SwiftUI).

### Added

- **Pick the widget's font.** Settings ▸ Font lists every font family installed for the user (handwriting fonts included) and applies the choice live, behind the open sheet. Text set through `Font.app(size:weight:design:)` follows the choice; monospaced readouts (Matrix digits, theme JSON) stay on the system font so columns keep their alignment, and a family that is later removed falls back to SF Pro without an error. Stored under the `fontFamily` default (`defaults write com.626labs.sanduhr fontFamily "<family>"` sets it from a script). The settings and onboarding sheets keep the system font.
- **Subtle mode.** Right-click ▸ Subtle Mode (or Settings ▸ Look) hides the glass panel, card fills, borders, accent strip and theme strip, leaving the numbers and bars over the desktop with a tight text shadow so they read on any wallpaper. Stored under the `subtleMode` default. The Font tab is now Look and holds both settings.
- **Pin to desktop in subtle mode.** With subtle mode on, Pin sets the widget on the desktop (below every app window, above the wallpaper, on every Space) instead of floating it on top. Outside subtle mode Pin floats as before.
- **Alerts.** Settings ▸ Alerts turns on macOS notifications: the session (5 hr) and weekly meters each warn at a threshold you set (50 to 95%, default 80), optionally again at 100% of the session and when the session resets. Each alert fires once per tier per reset window. Includes a test button and a shortcut to System Settings, Notifications. The old "Show reminder at 100% of session" toggle, which saved a setting nothing read, now drives the 100% alert.
- **snapshot.json on the Mac.** After every fetch the widget writes `~/Library/Application Support/Sanduhr/snapshot.json` in the Windows schema (version 1: status, error_kind, captured_at, tiers with key, utilization and resets_at), atomically, keeping the last good tiers on a failed fetch. Other tools on the Mac can show the meters from it without a login of their own. It never holds the session key.

## v3.5.0 — 2026-10-12

**Platform:** Windows (.NET 10 / WPF). The Windows parity cycle: the Windows app catches up with the Mac's features (PRs #204, #205, #206, #208, #209, #213, #214). `Sanduhr.Mcp` to 3.5.0. The manifest declares `runFullTrust` only, and `TargetDeviceFamily MinVersion` is back to Windows 10 1809 (10.0.17763.0).

### Claude Code files move out of AppData

- **Everything Claude Code reads now lives in `%USERPROFILE%\.sanduhr`.** The Store build keeps a packaged app's new files under `%APPDATA%` in the package's own storage, where Claude Code, `sanduhr-mcp` and the statusline cannot see them. Microsoft denied the capability that turns that off (`rescap:unvirtualizedResources`, 2026-10-20), so the files those processes use moved instead, for both builds: `snapshot.json`, `snapshot.<ref>.json` and `seats.json`; the `publish`, `theme`, `desk-messages` and `watch-request` handoff files; `glow-waiting.signal` and `glow-done.signal`; the statusline script and MCP launcher under `bin\`; the MCP server copy under `mcp\`; and the meters mod under `mods\`. Settings, history, themes, sounds, sign-in profiles, logs, messages, install receipts and backups, and the vault stay private in `%APPDATA%\Sanduhr` and `%LOCALAPPDATA%\Sanduhr`, which on the Store build Windows removes with the app. With `SANDUHR_DEV_PROFILE` set the folder is `<profile>\external`.
- **`mcp-settings.json`.** While the MCP integration is installed, the widget writes a projection of `settings.json` that `sanduhr-mcp` reads: which homes you ticked, and whether publishing is on, an endpoint is set and a credential is ready. Never the endpoint URL, never a token. A missing or unreadable file means nothing is ticked and publishing is off. Consent still lives in `settings.json`.
- **Existing setups move on first launch.** Sanduhr re-points its own Claude Code registrations that still name `%APPDATA%\Sanduhr` (the statusline, the MCP server, the meters mod and the glow hooks) to the new folder, only while they are still Sanduhr's, with a backup of each file and the receipts updated. An entry you changed is left alone. The old copies in `%APPDATA%\Sanduhr\{bin,mcp,mods}` stay (a running session may still use them); Reset removes them. It runs once in the background, never blocks startup, and retries up to three launches.
- **`sanduhr-mcp` reads the vault where the widget keeps it**, including package storage on the Store build.
- **`~\.sanduhr` is shared ground.** Other tools keep their own files there. Sanduhr creates, reads and deletes only its own names in it, never the folder wholesale.

### Reset, About and the Store uninstall

- **Reset Sanduhr…** now takes out Sanduhr's files in `~\.sanduhr` and the old copies in `%APPDATA%\Sanduhr`, per part, and removes `~\.sanduhr` only if nothing else is in it.
- **Settings ▸ About ▸ Where settings live** gains a **Claude Code files** row for `~\.sanduhr`, and shows the folder your data is really in on the Store build.
- **A Store uninstall removes the private data and leaves `~\.sanduhr`** and Sanduhr's entries in your Claude Code folders. Run Reset before uninstalling, or follow the steps in `PRIVACY.md`.

### Store manifest

- **The virtualization opt-out is withdrawn.** 3.4.3 asked for `rescap:unvirtualizedResources`; Microsoft denied it, and 3.4.3 never shipped to the Store. 3.5.0 declares only `runFullTrust`, with no `desktop6` or `virtualization` entries, and the minimum Windows version returns to 10.0.17763.0 (1809). 3.4.3's one-time copy out of the package (`PackagedDataMigration`) is removed.

### What's New and the welcome tour

- **What's New after an update.** A themed window of cards, each with a live preview and a **Show me** button that opens the right Settings page or shows the widget. A **Don't show after updates** checkbox turns it off; it opens any time from the tray menu and Settings ▸ About. It carries the trademark notice.
- **Welcome tour.** On a fresh install the tour opens after the first successful fetch: your limits and pacing, the tray readout (you pick it in the tour), more than one account, and Claude Code. Back, Next, Skip (Escape) and Finish (Enter). **Take the tour…** is in the tray menu and Settings ▸ About.
- **Signed-out first run.** The first-run card gains **Not now**, which leaves a "Not signed in · Sign in" line for the rest of that launch.
- **Demo mode** (`--demo` or `SANDUHR_DEMO=1`) shows two sample accounts with made-up numbers, labelled as samples on the widget, the tray, the tour and Settings. It never writes the snapshot, history, alerts or the vault, so the MCP server and the statusline never see sample data.

### Shortcuts and the tray

- **A global shortcut opens Settings from any app.** Off until you turn it on; the default is Ctrl+Alt+S. It has a recorder and a Reset link, and names the conflict when another app holds the keys. Shortcuts are now saved as a per-action map; the old single value moves over once, on first launch.
- **Choose what the tray shows:** the highest of any limit (the default, as before), Session, Weekly, whichever is higher, or Rotate (every 8 seconds). From a tray submenu or Settings ▸ General, with a live preview. The tooltip says what the number is.
- **Limits that come and go.** "Hide until it resets" for temporary limits, which come back on a new window or a refill; "Stop warnings for this limit"; and a **Hidden limits** submenu, the first way on Windows to un-hide a limit.
- **Steady sparklines.** A series that moves by 2 points or less draws as a level line instead of magnified noise.

### Settings v2

- **A grouped sidebar with search.** General, Accounts, Alerts; Usage (History, Claude Usage, Publish usage); Claude Code (Claude Code, Mods & Config); Desk; Widget (Themes); Help (About). Search finds pages, sections and controls by name or synonym ("percent", "vault", "csv", "hotkey"); Enter jumps to the best hit and outlines it.
- **One name for each control**, used the same way across the widget, the tray and Settings.
- **About** holds the version, What's New…, Take the tour…, the trademark notice word for word, where settings live (Show in Explorer), and third-party notices with each shipped package's license, the bundled EsteFont fonts and the weather data credits.

### The Claude Code page and Mods & Config

- **Every Claude Code folder counts.** Sanduhr finds every `.claude` and `.claude-*` folder in your profile (and `CLAUDE_CONFIG_DIR`) for local burn and model usage. A newly found folder starts **off** in the vault and publish lists, so nothing new is stored or published without your say.
- **Settings ▸ Claude Code** (new): your folders (plus Add folder… and Forget folder), a linked account per folder, whether the MCP server may read it, and Install and Remove for the statusline, the MCP server, the meters mod and the glow hooks, each behind a consent dialog. The statusline and MCP sections moved here from Claude Usage.
- **Edits you can undo exactly.** Sanduhr changes only the one entry it owns in a Claude Code file and keeps every other byte, keeps a backup in `%APPDATA%\Sanduhr\backups` (never beside the file), and records a receipt so Remove and Reset put things back.
- **Statusline: Replace or Combine.** Combine runs your own statusline command first, then Sanduhr's line; a segment picker chooses what Sanduhr shows.
- **The meters mod.** The Mac's `sanduhr-meters` mod for Claude Code now ships with the Windows app and installs from the Claude Code page.
- **Settings ▸ Mods & Config** (new, read-only): one folder's settings, statusline, hooks, plugins, mods, MCP server names, `CLAUDE.md` and log retention, with a warning when retention is 30 days or less. The meters mod switch (On, Off, Update, Remove) lives here.

### The glow

- **The glow when Claude needs you.** Optional Claude Code hooks light the top edge of the window you are working in: the theme's accent while Claude waits for you, its success color when it is done, and the taskbar button flashes (three times at most). Rate-limited, skipped while a terminal or editor is in front, and off by default.
- **Where the glow shows:** the window (the default), a screen edge you pick, the widget (taskbar flash only), or a spot on the Desk.

### Account follow and per-folder meters

- **Follow the account I'm using** (Settings ▸ Accounts, off by default) checks your other signed-in accounts every 15 minutes and switches the widget to the one whose session meter is climbing, at most once every 30 minutes, with " · in use" marks in the tray and Settings. Switching by hand pauses it for up to 3 hours.
- **Per-folder meters.** Once a folder is linked to an account, Sanduhr writes that account's meters for it, so the statusline and the meters mod in each folder show the right account. Each account now signs in through its own WebView2 profile (`%APPDATA%\Sanduhr\webview2-<account>`).

### Reset

- **Reset Sanduhr…** (Settings ▸ About) removes, in five parts that start checked: the Claude Code entries Sanduhr installed (undone through their receipts), your accounts with the publish token and every sign-in profile, history with the snapshots, the usage vault and the logs, your themes, and your settings with the Desk messages. It warns about Claude Code entries left unchecked, keeps the backups, then quits; nothing is written after it runs.

### The Desk

The Mac's Desk comes to Windows: Sanduhr draws on your desktop, behind your windows. **Off by default**; turn it on in Settings ▸ Desk.

- **Clock and date**, in the bundled EsteFont faces, with a clock size setting.
- **Your meters:** the Claude line (session and week with their reset time) and bars with a pace tick, turning red at 90%.
- **Messages.** Your own lines from `messages.txt`, with weekday and date lines, daily or hourly rotation, pinned lines, special days, and effects such as ink, glow, size, write, shimmer and sweep. **Settings ▸ Message** edits them as rows or as text.
- **Now playing.** The track from any app using Windows media controls, with a position bar; click to play or pause. Also available as an optional line on the widget (Settings ▸ Now playing). Titles stay in memory.
- **Bars** beside now playing that move with your audio's output level, only while a track plays. Nothing is recorded.
- **System readings:** CPU, memory and disk, every 5 seconds.
- **Weather** from Open-Meteo for a city you look up (Settings ▸ Weather). Only the city name (to look it up) and coordinates rounded to about 1 km (for the forecast) are sent, at most every 30 minutes. No location permission is used. The credit sits on the Desk and links to open-meteo.com.
- **Ink:** Automatic picks light or dark from your wallpaper image behind each piece (never the screen), or choose Light, Dark, the theme's color or a custom color.
- **Arrange by dragging.** Arrange Desk… (Settings ▸ Desk or the tray) dims the screen and lets you drag each piece to one of eight places; Done saves, Escape cancels. Sizes, margins and the font stay in Settings ▸ Desk, which shows a live map of the layout.
- **Desk clicks.** Now playing and the weather credit take clicks; right-click the clock, message or Claude line for the Desk menu (Edit messages…, Desk settings…, Arrange Desk…, Turn off the Desk). Clicks everywhere else pass through to the desktop. "Clock and message take clicks" turns the right-click menu off.
- **Pieces pause when covered.** A piece hidden behind a window stops its motion, bars and readings until it shows again.
- **Just the Desk.** No Claude account? The first-run card offers **Just the Desk**: the Desk on its own, the widget hidden (the tray icon brings it back). Signing in later brings the widget back on its own. Settings ▸ Alerts has "Sign-in reminders on the Desk".
- The Desk keeps clear of the taskbar (including an auto-hiding one), follows Show desktop, and redraws after an Explorer restart or a display change. Idle cost at steady state is under 0.5% of one core.

### MCP

- **Consent-gated folders.** The MCP server and both installers now offer every Claude Code folder Sanduhr finds, not just `.claude` and `.claude-personal`. The server reads a folder only after you tick it on the Claude Code page, and never reads a folder you added by hand.
- `publish_usage` writes its request to a temp file and swaps it in, so the widget never reads half a request.

### Fixed

- Settings no longer leaks an event handler each time it opens.
- The shortcut note used a fixed yellow that was hard to read on light themes; it now uses the theme's warning color.
- The Warn at and Urgent at boxes and the History account picker have accessible names.
- Installing the MCP server refuses a `.claude.json` whose `mcpServers` is not an object, and a `.claude.json` with a byte order mark round-trips byte for byte.
- Two flaky tests fixed at the root (a registry race between test classes, and a file-open race in the publish tests).

### Note on going back

Going back to a version before 3.5 turns the Settings shortcut off; your keys are kept and come back when you update again.

## v3.4.3 — 2026-10-11

**Platform:** Windows (.NET 10 / WPF). Store (MSIX) build only; the Setup.exe build is unchanged.

**Superseded: 3.4.3 never shipped to the Store.** Microsoft denied the `rescap:unvirtualizedResources` request (2026-10-20). The entries below record what was built and tested on sideloaded machines; 3.5.0 replaces the approach by moving the files Claude Code reads out of AppData, declares only `runFullTrust`, and removes the one-time copy.

### Fixed

- **The Store build writes its files where Claude Code can read them.** `runFullTrust` does not turn off MSIX AppData write virtualization, so files and folders the packaged app created under `%APPDATA%\Sanduhr` and `%LOCALAPPDATA%\Sanduhr` landed in `%LOCALAPPDATA%\Packages\626LabsLLC.SanduhrfrClaude_wz1chhb2h2v4a\LocalCache`, invisible outside the package. Folders that already existed were written in place, which split the MCP install: `bin\sanduhr-mcp.cmd` at the real path pointed at an `mcp\v…\sanduhr-mcp.exe` that had been redirected, so Claude Code could not start the server, and `sanduhr-mcp` and the statusline could not see `snapshot.json`, history or settings. The manifest now declares `rescap:unvirtualizedResources` with `desktop6:FileSystemWriteVirtualization` = `disabled` (Windows 10 1903 and up) and `virtualization:ExcludedDirectories` limited to the two Sanduhr folders (build 20348 and up, where it takes precedence). Registry virtualization stays on. `TargetDeviceFamily MinVersion` rises from 10.0.17763.0 to 10.0.18362.0, the first build that honors the opt-out. `PackageManifestTests` pins all of it.

### Added

- **One-time move of Store data out of the package.** On first start, a Store install copies what earlier versions left in the package LocalCache to the real folders (`PackagedDataMigration`, Core): per file, only where the real copy is missing or older, timestamps kept; `bin\` and `mcp\` skipped because the widget regenerates them at start; WebView2 profiles copied whole through a staging folder only when no real profile exists, and skipped with a log line otherwise. The originals stay in LocalCache as a rollback. A marker (`%APPDATA%\Sanduhr\.packaged-migration`) makes it one-shot; a run with failures retries for up to three launches. It never blocks startup and logs counts and exception types only.

### Docs

- `PRIVACY.md`: uninstalling the Store build leaves `%APPDATA%\Sanduhr` and `%LOCALAPPDATA%\Sanduhr` behind; how to remove them.

## v3.4.2 — 2026-09-14

**Platform:** Windows (.NET 10 / WPF).

### Added

- **A waiting Store update is announced instead of failing in silence.** An MSIX cannot replace files the running process holds, so a Store update attempted while the widget runs fails (0x80073D02) and leaves the old build running with nothing said; it installs the moment the app is quit. The Store build now asks the Store at most every six hours (`StoreContext.GetAppAndOptionalStorePackageUpdatesAsync`, off the UI thread, riding the existing 30-second tick), and on a waiting update writes the widget's status slot and raises a toast whose button opens the Store's downloads page and quits cleanly. Mentioned again at most every twelve hours while it still waits. The cadence lives in `StoreUpdate` (Core) away from WinRT so it is testable; a clock that moved backwards counts as due, so a resumed laptop cannot park the check. Every Store call is guarded: no Store identity, no network, or a Store hiccup all mean no notice rather than a broken tick, which also makes the whole service inert on the Velopack and dev builds. `INSTALL.md` says to quit before updating.

### Fixed

- **Burn attribution listed a repository's subfolder as its own project.** A session whose cwd sat in a subfolder of a repository (`<repo>/functions`) counted as a separate project in `get_local_burn_by_project`, the publish record, the vault, and the Claude Usage tab — the 2026-09-14 daily bulletin carried a "functions" line for exactly that reason. `ProjectDisplayName` now walks up to the nearest ancestor holding a `.git` entry (a directory in a clone, a file in a linked worktree or submodule) and names that repository. The worktree rule still runs first, so a worktree rolls up to the outermost repository; the nearest repository wins, so a submodule keeps its own name; a cwd outside any repository still answers with its basename. Only display names merge — the vault still keys rows by cwd hash and `full_paths` is untouched.
- **The theme editor's Save button could sit below the window.** The Themes tab is a grid and a grid does not scroll, so at the default window height the studio's token list pushed "Save & apply" past the bottom edge and the only way to reach it was to drag the window taller. The paste box and studio editor now scroll inside the tab's flexible row; installed user themes and their buttons stay pinned below.

## v3.4.1 — 2026-09-13

**Platform:** Windows (.NET 10 / WPF).

### Added

- **One-click MCP install.** Settings ▸ Claude Usage ▸ "Install MCP server…" registers `sanduhr-mcp` with Claude Code after a consent dialog that asks two things and pre-answers neither: which Claude Code home gets the registration (one radio per detected home), and which homes the burn tool may read (one checkbox per home, all off). The install copies the server into a stamped folder under `%APPDATA%\Sanduhr\mcp\`, points the one launcher `%APPDATA%\Sanduhr\bin\sanduhr-mcp.cmd` at it, and writes a `sanduhr` entry under `mcpServers` in that home's `.claude.json` (timestamped backup beside it first; a file that does not parse is never touched; an existing `sanduhr` entry is re-owned and the status line names what it replaced). The widget refreshes the server files and launcher on every start, so an app update reaches new Claude Code sessions while running ones keep the folder they pinned. "Remove MCP server" reverts the entry (only if it still points at Sanduhr's launcher) and deletes the files. The per-home read consents stay editable in the same tab. (#55)
- The app payload now carries the server as a self-contained single-file `mcp\sanduhr-mcp.exe` on both the Store and Velopack channels, so the install works on a machine with no .NET runtime.
- **Two more MCP tools, and deeper pacing.** `get_model_usage` answers "which model is burning the budget": per-model local Claude Code token totals over 1, 7, or 30 days across the consented homes, each model joined with its weekly meter utilization from the live snapshot (with the snapshot's own status and age alongside, so meter freshness is never implied; unmapped models stay visible with a null tier). `get_usage_history` reads the durable usage vault, which outlives Claude Code's ~30-day log cleanup: tokens per local calendar day with the sent/received split, window totals, and the top five projects by display name over 7, 30, or 90 days; days without a record are omitted, never reported as zero. `get_usage`'s per-tier `pace` now carries `cooldown_seconds` (idle time to fall back onto pace when ahead), `surplus_pct` (banked headroom when under), and `projected_final_pct` (where the meter lands at reset on current momentum, capped at 200). Both new tools sit behind the same per-home `mcp_roots` consent as the burn tool. The server's source-link allowlist widens to the vault reader for reads only; `TrustBoundaryTests` pins the list. (#56)
- The vault files are serialized through a compile-time System.Text.Json context (`VaultJsonContext`), which the trimmed MCP server needs and the widget gets for free.
- **Theme lint.** Every theme entry point (the Themes tab paste box, drop-in files, the MCP tool) now runs one validator: the schema (all fourteen `#rrggbb` colors, dial ranges) as errors, and the agent prompt's design rules as measured warnings (dark base by luminance, `text` at 4.5:1 or better on the composited card, a monochrome text ramp, a pace marker visible on every bar fill, one accent hue, the Mica opt-out). Findings name the field and the fix. A malformed hex in a drop-in file is now skipped with a reason instead of crashing the apply. The six built-ins lint clean.
- **Theme Studio.** Settings ▸ Themes ▸ "Studio" turns the paste box into a token editor: fourteen swatch-and-hex rows (each with the role's job as a tooltip), glass and border alpha sliders, a name, and the lint's findings updating as you type. The widget itself is the live preview: every valid edit re-tints it at once without touching the saved theme; Revert, Save, switching back to Paste, or closing Settings puts the saved theme back. "Start from" loads any built-in or installed theme; the dials the studio does not show (bloom, highlight, Matrix-style extras) ride along untouched. Save & apply writes `themes\<key>.json` and applies it; Copy JSON hands the draft to an agent for the next pass. The Paste box now shows the same findings before Save & apply.
- **`propose_theme` MCP tool.** Claude Code can hand the widget a palette: the server lints it first (a rejected palette comes back with findings and nothing written), then the widget lints again, saves it under `%APPDATA%\Sanduhr\themes\<key>.json`, applies it (or just saves with `apply: false`), shows "Theme 'X' applied from Claude Code" in the status line, and answers with the previous theme's key. The widget watches for the request file, so a proposal from the terminal lands within a second; requests older than ten minutes are ignored. A built-in's name is reserved. The server stays network-free and never writes a theme itself.

### Changed

- **`sanduhr-mcp` requires widget 3.4.0 or later**, and now says so instead of "widget not polling" (#63). A widget older than 3.4.0 polls and appends `history.<account>.json` but has no snapshot writer, so `snapshot.json` is missing or a dead leftover from a dev build. `get_usage` and `ping` read the history file beside the snapshot (a local file read only; the account label in the file name is hashed, never returned) and classify:
  - snapshot missing or older than 15 minutes, history point within 15 minutes → `status: degraded`, `reason: widget_too_old`, remedy "update it (3.4.0 or later)". The per-tier fields come from the latest history point (utilization, reset time, pace, projection; `used`, `limit` and `plan` are null because history does not record them), with `data_source: "history"` and a `data_lag_note` that says so.
  - snapshot older than 15 minutes, no fresh history, `writer_version` below 3.4.0 (or missing / `1.0.0`) → `status: stale`, `reason: widget_too_old`: the file is a dev-build or pre-3.4.0 leftover the installed widget cannot refresh.
  - snapshot older than 15 minutes, no fresh history, written by 3.4.0 or later → `status: stale`, `reason: widget_not_polling`, as before.
- `ping` gains `required_widget_version`, `snapshot_writer_meets_floor`, `history_found` / `history_age_seconds` / `history_fresh`, and `usage_status` / `usage_reason` / `remedy` (the same diagnosis `get_usage` returns). The `get_usage` and `ping` tool descriptions state the floor.

### Fixed

- **Burn attribution listed Claude Code worktrees as their own projects.** A session running under `<repo>/.claude/worktrees/<name>` or `<repo>/.worktrees/<name>` (a subagent in its own checkout) now counts toward the repo in `get_local_burn_by_project`, the publish record, the vault, and the Claude Usage tab, so the parent stops being under-counted and the top-ten list stops filling with `agent-*` entries. `full_paths` still shows the worktree itself.
- **Settings dropdowns showed the option's type name when closed.** The Publish usage Preset and Auth boxes (and the History account selector) rendered `PublishPresetOption { Value = ...` instead of the label once the list was closed; the open list was fine. The themed ComboBox template now honors `DisplayMemberPath` in the closed box the way the stock WPF template does.
- **Publish usage "Next:" named a slot that had already fired.** Right after a successful publish the status line said "Next: today at 06:45" when the scheduler would not run again until tomorrow. The scheduler now reports when it actually fires next (tomorrow's slot after today's day is out; today's slot before the publish time; "due now" once it has passed) and the status line prints that.

## v3.4.0 — 2026-09-13

**Platform:** Windows (.NET 10 / WPF).

### Added

- **Claude Code statusline bridge.** Settings ▸ Claude Usage ▸ "Install statusline…" puts your usage percentages and reset times under the Claude Code prompt of the one home you pick, after a consent dialog and a timestamped backup of that home's `settings.json`; "Remove statusline" reverts the entry (only if it still points at Sanduhr's script) and deletes the snapshot. After each fetch the widget writes `%APPDATA%\Sanduhr\snapshot.json` atomically (percentages, reset times, plan, a short account hash; never keys or labels); on a failed fetch it keeps the last-good tiers so "stale" stays actionable.
- **`sanduhr-mcp`.** A read-only stdio MCP server (`get_usage`, `get_local_burn_by_project`, `ping`) over the same snapshot and your local Claude Code logs, built from `windows-dotnet/src/Sanduhr.Mcp`. It source-links four Core files and has no project or package references, so it cannot touch credentials or the network; `TrustBoundaryTests` pins that.
- **Publish usage (opt-in, off by default).** Nothing about your usage comes back to us. If you want it somewhere, send it to yourself: once a day Sanduhr can post token counts per project name (folder names only, never paths) to an endpoint you choose. Settings ▸ Publish usage has a Preset dropdown (Custom endpoint, or the 626 Labs dashboard preset, which fills the URL and auth for you and points you at your dashboard's Agents panel for the key), an Endpoint URL, an Auth scheme (bearer token, a header you name, or none), a masked "Set token" entry (Windows Credential Manager slot `publish:token`, never in a file), one "share" checkbox per detected Claude Code home (every home off until you tick it), a "Publish daily at" switch with the time (default 06:45 local), "Publish now", and a status line. Nothing is sent unless the switch is on, an endpoint is set, and at least one home is ticked. What goes out for a day: the date, your machine name, which homes you ticked, one token count per project name, a per-model-tier split, and the widget's current quota percentages (an explicit stale/no-data marker when they are not fresh, never stale numbers). Failed attempts retry no more than once per 15 minutes.
- **`publish_usage` MCP tool.** Queues the same upload through the widget (request/result files under `%APPDATA%\Sanduhr`); the MCP server itself holds no token and makes no network calls. Typed refusals `disabled` / `no_endpoint` / `no_token`, each with a remedy that names the setting, and `queued` when the widget is not running.
- **`writer_version` surfaced by `get_usage` and `ping`** so a dead snapshot can be told apart from a dev-build leftover; the widget now stamps its own version into `snapshot.json` instead of Core's "1.0.0".

### Changed

- **Two body formats.** `sanduhr` (the default for a custom endpoint) posts the snapshot object as-is: `date`, `source`, `machine`, `homes`, `totals`, `byTier`, `byProject`, `quota`, `caveat`. `626labs` (set by the preset) wraps the same fields the way the 626 Labs dashboard expects.
- `settings.json` gains a `publish` group (`enabled`, `roots`, `time`, `endpoint_url`, `auth_scheme`, `auth_header_name`, `body_format`, `preset`, `token_stored`, `last_*`). A `publish_626` group from an earlier build migrates on first launch to the 626 Labs preset with its settings intact, including which homes you had ticked; a `626labs:agentKey` credential moves to `publish:token` on first use.
- `docs/PRIVACY.md` and `SECURITY.md` describe Publish usage as an optional, user-configured outbound publish with the 626 Labs dashboard as one preset, and list the exact payload.

## v3.3.0 — 2026-07-19

**Platform:** Windows (.NET 10 / WPF). The Fable release: model-scoped weekly meters that appear on their own, email-code sign-in for Google users, quieter per-model alerts.

### Added

- **Model-scoped weekly limit meters.** When the claude.ai usage API publishes a per-model weekly allowance (the Claude Fable 5 allowance came first), a "Weekly - Fable" meter appears alongside your other limits. Scoped tiers are synthesized generically from the API's `limits[]` array, so a limit for any new model shows up without an app update. Local Claude Code burn for `claude-fable` models is attributed to the Fable tier.
- **Email-code sign-in guidance for Google users.** Google blocks OAuth inside embedded windows; the sign-in window now detects the bounce and walks you to claude.ai's own "Continue with email" login, where you enter the one-time code Anthropic emails you, right inside the app. The manual session-key paste stays as a fallback.
- **Reconnecting status** for the transient window right after an account switch, instead of a bare error.

### Changed

- Per-model weekly limit alerts are visual-only by default; one checkbox in Settings ▸ Alerts restores their chime. Aggregate limit alerts are unchanged.
- Unregistered usage keys and unhandled limit kinds are logged once per process, so a new API field is visible in `sanduhr.log` without spamming it.

### Fixed

- **GitHub-channel installer no longer collides with the data folder.** The Velopack package id is now `626Labs.Sanduhr`, so Setup.exe installs to `%LOCALAPPDATA%\626Labs.Sanduhr`. With the old id a fresh install over existing data renamed and then deleted `%LOCALAPPDATA%\Sanduhr`, taking the usage vault with it.
- One automatic retry after a failed first fetch following an account switch (Cloudflare re-clearance raced the cold transport), armed on the add-account path too.
- Two-org accounts select the `claude_max` / chat organization instead of riding `orgs[0]` ordering luck; non-string `capabilities` entries are guarded.
- A Cloudflare challenge served on a 2xx is classified as Blocked and the wedged WebView2 page re-navigates; the prior WebView2 host is disposed on re-init (a hidden window leaked per wedged cycle).
- Junk entries in the usage response skip instead of darkening the whole fetch.

## v3.2.0 — 2026-07-13

**Platform:** Windows (.NET 10 / WPF). The Claude Usage release: a local usage vault that outlives Claude Code's own log deletion, threshold alerts with toasts, and an accounts overhaul.

### Added

- **Claude Usage tab (Settings).** Overview with today and last-30-days totals split into sent and received tokens, a 30-day bar strip and a rolling five-week calendar (click a day to jump to its sessions). Trends with weekly bars up to 26 weeks back. A Sessions Ledger with scope chips, per-project stacking, sortable columns and CSV export. Agent (subagent) runs fold into the session that spawned them, so subagent burn counts.
- **Usage history vault (opt-in).** Claude Code deletes its own session logs after about 30 days. With per-folder consent at first use (changeable any time), Sanduhr summarizes those logs into token totals per day, model and project under `%LOCALAPPDATA%\Sanduhr\vault`. Never conversation content, never uploaded. Pause per folder or erase the whole archive from Settings; the erase dialogs say what each button does. Checkpointed, atomic writes with quarantine for torn files, and a one-shot re-ingest when the walk format changes.
- **Threshold alerts.** Settings ▸ Alerts: per-tier thresholds (floor lowered from 50% to 1%), Windows toast notifications that focus the widget when clicked (MSIX and GitHub installs alike), Do-Not-Disturb-aware chimes (warn, urgent, and an opt-in snake sting), and a Test alert button. Alerts re-arm on recovery and on account switch.
- **Sign-in recovery routed by origin.** An expired session shows a recovery card that matches how the account was added: embedded sign-in accounts re-authenticate in place, manual-key accounts get the paste dialog in place. Settings ▸ Accounts gains a per-account "Update sign-in"; Remove deletes everything for that account (credentials and history) and Rename carries the history file along.
- **Vector identity rebuild.** Same hourglass, sharper glass: a new icon set across the exe, tray and window.

### Changed

- Alert chimes retuned to short chirps; the snake sting is a measured square-wave contour, with user sound drop-ins under `%APPDATA%\Sanduhr\sounds`.
- Tier-card percentages sit on a backplate chip so they stay readable over the sparkline on every theme.
- `sanduhr.log` never carries account labels (PRIVACY.md); best-effort cleanup failures are logged by operation and exception type only.

### Fixed

- Vault data paints instantly, with a single Loading state on Today while the first live walk runs; the calendar anchors from today's week and covers the full grid; the day-scope chip stays visible after a section hop.
- The live fallback says so when the vault is off instead of impersonating the archive; ledger CSV always exports session rows.
- Recovery-card copy re-renders when switching between accounts that failed for the same reason.

## v3.1.0-windows — 2026-06-25

**Platform:** Windows (.NET 10 / WPF). The first feature release on the native base — and the .NET app's Microsoft Store debut (the Store was on Python v2.3; v3.0.0 was never submitted).

### Added

- **Consolidated tool strip.** Every top-level action now lives on one visible bottom icon strip — 🎨 Theme · ⚙ Settings · 📊 Graph · ↕ Compact · ⏳ Focus · 🐍 Snake · 🔄 Refresh · 📌 Pin — each with an accessible name + tooltip. Quiet at rest, brightens on hover; nothing hides behind a right-click menu.
- **Graph cycle (📊).** Toggle the tier sparklines between a Classic line and a layered Horizon band view (normalized to the data so low/flat usage still reads). Persisted across launches.
- **Compact mode (↕ / Ctrl+D / double-click).** Collapse the widget to its busiest tier and auto-size the window to it.
- **Themed in-app dialogs.** A glass dialog that follows the active theme and plays a soft procedural chime replaces every native Windows MessageBox — no system chrome, no system ding.
- **Theme swatch flyout** from the toolbar, plus a **taskbar button that tracks pin state** — pinned (always-on-top) hides it, unpinned shows it so a buried widget stays findable.

### Changed

- **One-click in-place session recovery.** An expired or Cloudflare-challenged session now shows an actionable "Sign in again" card that re-authenticates the active account **in place** — history preserved, no duplicate account — instead of a dead status line.
- **Google-SSO guidance.** Google blocks OAuth inside embedded windows; the sign-in window now detects the bounce and routes Google users to the quick key-paste path.
- **Legacy migration wired at startup**, so a pre-v2.2.0 upgrader keeps their account and history.
- **Native close button** restored, with the window content clipped to the rounded corner so the window shape crops the caption button (like Win11's own).

### Fixed

- Stale account / plan badge / cards are wiped on session expiry **and** explicit sign-out.
- Sign-in window timeout + error escape hatch; **Esc reliably exits** the cooldown snake.

## v3.0.0-windows — 2026-06-22

**Platform:** Windows (.NET 10 / WPF rebuild). The native foundation — rebuilt from Python/PySide6, feature-for-feature. (Prepped for the Store but superseded by v3.1.0 before submitting.)

### Added

- **Native .NET 10 / WPF rebuild** from Python/PySide6 — Win11 Mica backdrop, tray-resident, with a pure `Sanduhr.Core` (fully xUnit-covered) split from the WPF shell.
- **Embedded "Sign in to Claude"** WebView2 window — sign in on the real `claude.ai` page; Sanduhr reads the `sessionKey` cookie off its own app-owned jar and stores it in the Windows Credential Manager (DevTools paste retained as a fallback).
- **Subscription-tier badge in the footer.** Shows which Claude plan the tracked account is on (Pro / Team / Max / Max ×20), read from `rate_limit_tier` off the org response (corroborated by `billing_type` + `capabilities`); a rotating tongue-in-cheek hover tooltip; hidden for API/prepaid orgs so it never shows a wrong label.

### Changed

- Reads the **same** `%APPDATA%\Sanduhr\` files and Credential Manager slots as the Python build — zero migration for v2.2.0+ users.

## v2.3.0-windows — 2026-05-06

**Platform:** Windows
**Feature release — Routines daily-quota tier, Local CC tab reading session JSONLs for live token-burn deltas, drag-reorder tier cards, custom dialog sound chimes, theme apply across all open dialogs, and a Win11 taskbar-icon binding fix.**

### Added

- **Routines (Daily Routines) tier.** Wires the `/v1/code/routines/run-budget` endpoint discovered via Cowork DevTools — needs `x-organization-uuid` + `anthropic-version` headers. Renders as a count card (e.g. `3/15`) instead of a percentage since it's a daily run-quota, not subscription utilization. Was parked at v2.2.0 with "different shape, undiscovered endpoint" — both unblocked.
- **Local CC settings tab.** Read-only view of token consumption from local Claude Code session JSONLs in `~/.claude*/projects/`. Side-by-side prominent numbers for Today vs Last 30 Days, a 30-day daily-bar strip, and per-project / per-skill breakdown tables (top 10 each). Show/hide breakdown toggle persists. Anthropic's `/usage` endpoint lags actual consumption by minutes — this is the canonical local view of what's actually being burned.
- **Local CC token-burn delta on tier cards + footer.** Each tier card overlays a live "+1.2k since fetch" badge and the footer shows " · CC +X" — both source from the local session logs and reset to zero on every successful API fetch (~5 min). Hover tooltips explain the semantics.
- **Cards tab — drag-and-drop tier reorder.** Settings → Cards (renamed from Pacing) uses a checkable `QListWidget` with internal-move drag-drop. Reorder by dragging; uncheck to hide. Saves `tier_order` alongside `hidden_tiers`. Tiers added in future releases fall in at the end automatically.
- **Speculative-tier "future use" tag.** Codename / null-returning tiers (`seven_day_cowork`, `seven_day_omelette`, `seven_day_oauth_apps`, `iguana_necktie`) carry an inline `· future use` label and a tooltip explaining they'll auto-render when Anthropic surfaces data. Leaving them checked is a free discovery cue.
- **Custom sound chimes.** Replaced every Windows system beep on dialog confirmations with four short PCM-WAV tones — success: C4-E4-G4 ascending; error: D4-B3-G3 descending; info: E4 two-beat; toggle: A4 single tap. Files lazy-built to `%APPDATA%\Sanduhr\sounds\*.wav` on first use, played via `winsound.PlaySound` with `SND_FILENAME | SND_ASYNC`. Disabled via `SANDUHR_SILENT_SOUNDS=1` for tests.
- **Apply Selected button on Themes tab.** Pick any installed theme + click Apply Selected → live theme switch without restart. Double-click on the list item also applies.
- **History tab visual polish.** Gridlines at 25/50/75/100%, area fills under each line, time-axis ticks, right-edge stacked label showing "X% left" + "resets in Yd Zh". Per-tier line is the theme accent in single-account mode; one colored line per account in All-accounts mode.
- **Auto-save on Pacing / Cards toggles.** Save button removed — toggles persist instantly with a click chime for confirmation.

### Changed

- **Settings tab: Pacing → Cards.** New name better reflects the tab's contents (visible tier cards + drag-reorder + pacing-tools toggle). Old `TAB_PACING` constant kept as an alias for backwards compat.
- **`extra_usage` tier label: "API Credits" → "Capped Extra Usage".** Clearer labeling for what the tier actually tracks.
- **Tier-card label collision on narrow widgets.** Width-responsive: secondary rows hide when the card width drops below 360 px so labels don't overlap.

### Fixed

- **Themes apply across child dialogs.** Qt stylesheets don't cross window boundaries by default; `apply_theme` now iterates `findChildren(QDialog)` and pushes the stylesheet at the source. Previously, applying a theme via Settings → Themes → Apply Selected updated the widget but left the open settings dialog stale until reopened.
- **Win11 taskbar icon binds at startup on frameless + topmost windows.** The `FramelessWindowHint + WindowStaysOnTopHint` combo on Win11 dropped the small-icon variant for the taskbar button at first show — neither Qt's `setWindowIcon` nor a direct `WM_SETICON` was enough; only an actual HWND recreation via `setWindowFlag` bound it. Widget now starts unpinned (clean HWND), forces a one-time recreation 150 ms after init, and replays the user's saved pin preference. Cosmetic side effects batched at the end so launch doesn't visibly flicker. Pin choice now persists across launches via a new `pinned` settings key.
- **Pin / Float footer label updates immediately on pin toggle** instead of waiting up to 30 s for the next tick.
- **Local CC tab no longer freezes on first open.** Aggregation moved to a `QThread` worker; tab shows "Loading…" placeholder until the disk walk returns. Subsequent ticks hit the warm 30 s cache and stay instant.
- **Local CC table no longer shows duplicate project rows** when the same project is accessed via different `cwd` paths (e.g. via symlink + directly). Tokens are summed under the display basename before the table renders.
- **Local CC totals split: Today + Last 30 days side-by-side.** Earlier single "Today's local CC" headline got read as the 30-day total because the bar strip's "Last 30 days" caption sat right next to it.
- **Error chime now audible.** Earlier `SND_NODEFAULT` flag interfered with `SND_MEMORY` payloads; switched to file-based playback for reliable audio across Windows configs.
- **Settings dialog re-styles on Apply.** Apply-theme on a paste no longer leaves the dialog stale; theme propagates to all open dialog windows.
- **History chart axis labels no longer clipped** by parent layout — `axis_h=22` reservation.

### Performance

- **Local CC mtime filter + single-pass aggregation + 30 s in-process cache.** Heavy CC users with hundreds of session JSONL files: sub-100 ms refresh after the first fetch (was multi-second freeze).

### Tests

- **Total: 273 / 273 tests pass** (up from 251 in v2.2.0).
- **+20 `test_cc_logs.py`** — discovery, parsing, mtime filter, model→tier mapping, by-day / by-project / by-skill aggregations, cache TTL, project_display_name normalization.
- **+6 `test_sounds.py`** — file-based playback, env-var silence, lazy WAV build, tone palette stability, soft-fail on platform without `winsound`.

### Known limitations

- The `/usage` endpoint Sanduhr fetches still lags actual consumption by minutes — same upstream property as before. The Local CC tab + per-tier delta badges are the live-burn workaround. Future PR may cross-reference Anthropic's `ccusage` data shape for sharper attribution.
- Mac parity for the new features (Routines, Local CC, drag reorder, custom sounds, taskbar icon fix) is deferred to a separate Mac-side release.

## v2.2.0-windows — 2026-05-05

**Platform:** Windows
**Feature release — multi-account support, per-account history, aggregated overlay views, plus the API Credits (`extra_usage`) tier and a sign-out flow that keeps your other accounts intact.**

### Added

- **Multi-account registry.** Track multiple Claude accounts in one Sanduhr install (e.g. Personal + Work). Per-account credentials in Windows Credential Manager under named slots (`sessionKey:{label}`, `cf_clearance:{label}`); a registry slot tracks the active account. Subscription usage, history, and CSV exports follow whichever account is active.
- **Settings → Accounts tab** between Pacing and History. List view of registered accounts with the active one marked. Buttons for `Add…` (name + sessionKey + cf_clearance), `Rename…`, `Set Active`, and `Remove…` (with confirmation). Empty-state hint walks first-time users through their first add.
- **Active-account label in the widget**, just below the status text. Renders the bare account name when only one is configured; renders `⇆ Name` when multiple are configured to indicate that clicking cycles through them. Hidden entirely when signed-out.
- **History tab — per-account / All-accounts toggle.** New combo box selects either a single account (theme-accent line per tier, identical to the existing single-account view) or "All accounts" (one colored line per account per tier, overlaid). Legend strip shows colored swatches when in All-accounts mode. CSV export honors the selection — per-account exports keep the original 3-column shape (`timestamp, tier, util_pct`); All-accounts exports add a 4th `account` column.
- **`extra_usage` (API Credits) tier.** The claude.ai usage endpoint returns API credit-spend tracking with `is_enabled / monthly_limit / used_credits / utilization / currency` — Sanduhr now records and renders the `utilization` value alongside the other tiers, with the label "API Credits".
- **Account-scoped sign-out.** Saving a blank sessionKey now removes only the active account (not your entire registry) and wipes only its history file. If other accounts remain, the widget switches to the next one and refreshes ("Switched to {Account}"). If the signed-out account was the last one, the existing signed-out flow runs.

### Changed

- **`history.json` is per-account.** Files now live at `%APPDATA%\Sanduhr\history.{Account}.json` so per-account wipes are atomic and aggregation happens at chart-render time. **Migration is automatic on first v2.2.0 launch:** any existing single-slot keyring credentials become a "Personal" account, and the legacy `history.json` is renamed to `history.Personal.json`. No data loss, no user prompt.
- **Settings tab order.** Themes · Pacing · **Accounts (NEW)** · History · Help · Credentials. The Credentials tab still operates on the active account, so single-account users see no UX change.

### Tests

- **+18 `test_accounts.py`** — registry CRUD (add, remove, rename, set-active), validation (label rules, duplicates), legacy migration (promote single-slot creds to "Personal"), edge cases (empty registry, unknown account, last-account removal).
- **+9 `test_history_per_account.py`** — per-account routing, isolation, explicit-account override, legacy `history.json` migration with idempotency, aggregate window, no-active-account no-op.
- **+8 `test_accounts_dialog.py`** — UI tests via pytest-qt: empty state, add-first-account becomes active, add-second doesn't change active, invalid name surfaces error, set-active emits credentials, rename, remove of active advances pointer, remove of last emits empty creds.
- **+5 `test_aggregated_chart.py`** — color stability (same label → same color), unknown-label fallback, aggregate `_data` shape, single-account filter, account round-trip.
- **+2 `test_csv_export.py`** — all-accounts CSV includes `account` column.
- **+1 `test_clear_credentials.py`** — multi-account sign-out leaves other accounts intact.
- **Updated** `test_credentials.py` keyring fixture (now patches the `keyring` module globally instead of the `credentials` module attribute, since `credentials.py` delegates to `accounts.py`).

**Total: 251 / 251 tests pass.**

### Known limitations

- The `/usage` endpoint Sanduhr fetches lags actual consumption by minutes — known property of the upstream API. Community tool [`ccusage`](https://www.npmjs.com/package/ccusage) reads local Claude Code logs for a more real-time view; a hybrid local-logs data source is a candidate for a future PR.
- Routines (Claude Code's cloud-hosted scheduled / API / GitHub-triggered runs, shipped 2026-04-14) have a daily quota that surfaces on `claude.ai/settings/usage` as `0/15` (Max plan) but is **not** returned by the `/usage` endpoint. Routines tracking is parked for v2.3.0 — different shape (count-based) and lives at a different (undiscovered) endpoint.

## v2.0.4-windows — 2026-04-19

**Platform:** Windows + macOS
**Feature release — advanced pacing, deep-work focus timer, cooldown snake game, hourglass physics tightening, and sign-out flow restoration.**

### Added

- **Always-on pace ghost.** A faint vertical tick on every tier card showing where pace says usage should be right now. Actual fill sits to the left (under pace), at (on pace), or to the right (ahead). Replaces the previous Projection graph mode + the bright `_pace_tick` widget that used to double-render at the same x-position. Ghost alpha tunable per theme via `ghost_alpha` (default 0.35, Matrix overrides brighter for CRT feel).
- **Horizon sparkline.** The pulse-histogram mode is replaced by a 4-band Heer/Tufte horizon chart — all bands render from the widget bottom with ascending alpha, so peaks pile up four-way overlap at the base and step down one band at a time as they reach the top. Denser information than a line chart, visually distinct enough that the graph-cycle button does real work. Cycle is now Classic / Horizon only.
- **Breathing glass.** Usage bars pulse with a 2.8s sine-wave alpha shimmer toward the theme's `accent` color, so the widget feels alive at rest. Amplitude 0.08 — subliminal, not flickery. Period tunable per theme via `breath_period_ms` (Matrix drops to 1800ms for a more CRT-alive cadence). 15fps timer, effectively free on CPU.
- **Edge-drag resize.** Hover any edge or corner of the frameless window → cursor changes → click-drag to resize. Minimum size dynamically computed from `QFontMetrics` of the longest user-facing strings (status messages, burn projections, tier labels) so text never clips. Resized geometry persists across launches via the `geom` key in `settings.json` (legacy `window` key migrated transparently on first save). Resize is disabled while the focus timer or snake overlay owns the window.
- **Advanced pacing tools.** Cards now surface **Cooldown required** (how long at zero usage to get back on pace) and **Surplus** (burn-rate delta when under pace) as deep-math metrics. Hover-to-reveal, not click, so you can glance and move on without stacking extra clicks.
- **Deep-work focus timer** (`⏳` in the tool strip). Replaces the tier cards with a 31×31 digitised hourglass overlay that drains in proportion to the remaining block. Inline minute-picker inside the overlay — no digging through Settings. Mac port renders via SwiftUI `Canvas` + `TimelineView`; Windows via `QPainter` + `QTimer`. Zero external dependencies on either platform.
- **Cooldown snake game** (`🐍` in the tool strip). A pure-Qt / pure-SwiftUI snake game for the wait state when you've blown through your budget and need to kill a few minutes. High score persists to `%APPDATA%\Sanduhr\settings.json` / macOS `UserDefaults`.
- **Graph-mode cycling** (`📊`). Cycles the tier-card graph between Classic / Projection / Pulse. `pacing.velocity_projection()` does the linear extrapolation for the Projection mode.
- **Tool strip** between content and footer. Consolidates Themes, Settings, Graph-mode, Compact, Focus, and Snake into persistent tooltip-bearing buttons with explicit `setAccessibleName` so screen readers — and MS Store review tooling — can identify every control by name, not by emoji glyph.
- **Sign out / clear credentials from the Credentials tab.** (Originally intended for v2.0.3 — see errata below.) Saving the Credentials form with an empty sessionKey triggers a confirmation dialog; confirming calls `credentials.clear()`, wipes `sessionKey` and `cf_clearance` from Windows Credential Manager, stops the fetcher, tears down tier cards, and sets the status to *"Signed out — paste sessionKey in Settings to resume."* Hint label under the sessionKey field advertises the behaviour so users discover it.

### Fixed

- **Hourglass sand-fall was drifting out of sync with wall-clock.** Two bugs in `focus._physics_tick`: (1) `elapsed` was derived from the integer-second `_remaining` counter, so the 30Hz physics tick had no sub-second resolution → sand stalled between 1Hz timer ticks and then dropped in clumps; (2) the bottleneck throttle only guarded the centre cell `(cy-1, cx)`, so diagonal falls from `(cy-1, cx±1)` into the bottom half bypassed the rate limit and the bottom half would outpace the timer over long focus blocks. Now uses `QElapsedTimer` for millisecond-resolution elapsed and throttles the entire `y == cy-1` row. Sand visibly drips in proportion to the fraction of the timer that's elapsed at all times.
- **Compact mode now actually shrinks the window.** Previously it only hid child widgets; the frame stayed the original size, wasting desktop space. Windows: `setFixedHeight(sizeHint.height())` after `adjustSize()`. Mac: SwiftUI `fixedSize` bounding.
- **Heartbeat pace marker is no longer clipped by the progress-bar container.** Moved from an inside-the-bar overlay to an absolute draw that protrudes a pixel above and below the bar, so it's visible at a glance regardless of fill level.

### Changed

- **Settings dialog tab order.** Themes first (quick win, low-stakes onboarding), Pacing + Help in the middle, Credentials last (the "spooky" one). Also dropped the `focus_minutes` option — the Focus overlay has its own inline minute-picker now — and replaced the *Auto-trigger snake* checkbox with a *Session 100% reminder* preference.
- **Title bar chrome simplified.** Settings and Key buttons removed from the top bar, now accessible from the tool strip. Cleaner native title-bar look.

### Tests

- **+8 `test_focus_physics.py`** — construction, start/stop lifecycle, float-vs-int regression guard for `expected_passed`, zero-duration edge case, pre-start tick, snake construction, snake wall/self-collision.
- **+4 `test_clear_credentials.py`** (restored from stranded commit `0a3b3d6`) — happy path, cancellation, non-blank regression, hint-label visibility.
- **+4 `test_pace_ghost.py`** — ghost position tracks `pace_frac`, ghost absent without reset data, theme `ghost_alpha` override, sane default alpha.
- **+5 `test_horizon_sparkline.py`** — horizon mode recognized, renders without crash, short-history no-op, line mode regression guard, peaks-render-darker-than-lulls pixel test.
- **+5 `test_breathing_glass.py`** — timer runs on construct, phase advances on tick, theme `breath_period_ms` override, sane default period, paint-doesn't-crash smoke test.
- **+6 `test_edge_resize.py`** — dynamic minimum size, zone detection (left / bottom-right corner / interior), minimum clamp, geometry persistence.
- **+11 Swift `UsageMathTests`** — new `mac/Tests/SanduhrTests/` target in `Package.swift` with baseline coverage for `parseISO`, `timeUntil`, `paceFrac`, `paceInfo`. Was zero Mac test coverage before — this is the scaffold to build on.
- Full Windows suite: **193 passed**, up from 161 on the pre-v2.0.4 state.

### Errata for v2.0.3

The v2.0.3 CHANGELOG and Notes-to-Publisher referred to a **sign out / clear credentials** feature. That commit (`0a3b3d6`) was pushed to the `fix/dialog-light-mode-readability` branch **44 minutes after PR #14 squash-merged**, so the feature was never in the main branch and never in the `v2.0.3-windows` tag or the MSIX that was uploaded to Microsoft Partner Center. The v2.0.3 shipped artifact contains only the light-mode dialog fix. The sign-out feature lands properly in this release (v2.0.4).

---

## v2.0.3-windows — 2026-04-17

**Platform:** Windows
**Patch release — Microsoft Store resubmission (light-mode dialog legibility).**

### Fixed

- **Dialogs unreadable on light-mode Windows.** Microsoft Store review (device: HP 17-bs011dx) caught the first-run welcome dialog and Settings dialog rendering as dark theme text on Windows' default *light* background — because the root stylesheet scoped its background to `SanduhrWidget` only, while cascading a light text color through `QWidget { color: ... }` to every widget including dialogs. On a light-mode host, the system filled the dialog background in white, producing light-on-white invisible text. Fix: explicit `QDialog`, `QMessageBox`, `QTabWidget`, `QTabBar`, `QLineEdit`, `QTextEdit`, `QListWidget`, `QDialogButtonBox`, and `QScrollBar` rules in the main stylesheet, all bound to the active theme's `bg` / `glass` / `text` / `border` / `accent` tokens. `_open_settings_dialog` now explicitly applies the root stylesheet to the dialog before `exec_()` — QDialog is a separate top-level window so it doesn't inherit QSS from its parent automatically. The `cf_clearance` help label in the Credentials tab no longer hardcodes its grey color (was invisible on Matrix theme and on light-mode Windows).

This was the root cause of the **10.1.4.4 App Quality / "Navigation of the product is poor"** finding in the last Store rejection. First-run setup is now legible regardless of the host system theme.

> **Errata:** the original v2.0.3 CHANGELOG also claimed a *Sign out / clear credentials* feature in an `### Added` section. That feature's commit was stranded on the branch after squash-merge and never shipped in the v2.0.3 MSIX. It lands in v2.0.4. See the v2.0.4 errata note for the full story.

---

## v2.0.2-windows — 2026-04-17

**Platform:** Windows
**Patch release — Microsoft Store resubmission (navigation + content policy).**

### Added

- **Windows-native close button.** Replaced the plain lowercase `x` with the
  proper heavy-multiplication glyph (×), widened to 46px to match Explorer /
  Settings title bars, and styled with the standard Win11 red hover
  (`#c42b1c`) + darker pressed state. Button order rearranged so close sits
  rightmost, matching every other Windows title bar.
- **Keyboard shortcuts.** `Ctrl+R` refresh, `Ctrl+,` open Settings,
  `Ctrl+D` toggle compact mode, `Ctrl+H` jump straight to the Help tab,
  `Alt+F4` close (stock). Surfaced in tooltips and the Help tab.
- **Settings dialog → Help tab.** Full keybinding list, widget interaction
  reference (drag anywhere, double-click title, right-click menu, theme
  strip, tier-card elements), and quick links to the source repo + privacy
  policy. Scrollable, rich-text, with real `<a>` hyperlinks.
- **First-run tip banner.** Dismissible one-liner below the theme strip on
  first launch: *"💡 Drag anywhere to move · double-click title for compact
  · right-click for menu."* Dismissal persists to
  `%APPDATA%\Sanduhr\settings.json`.
- **Tooltips on chrome buttons.** Settings / Refresh / Pin / × / title bar
  each get a short hover tooltip including the relevant keyboard shortcut.
  Deliberately kept off internal elements — no tooltip spam.
- **Accessible names** on every chrome button so screen readers and Store
  review tooling can identify controls.

### Fixed

- N/A (all additions).

### Why

Microsoft Store review rejected v2.0.1 under policy **10.1.4.4** with three
specific concerns: (a) "Content" / trademark disclosure, (b) "unique lasting
value," (c) "navigation is poor." This release targets (c) directly with
real affordance work: explicit Help surface, keyboard shortcuts, native
close-button styling, and a discoverable first-run tip. (a) and (b) are
addressed in parallel via an updated Store listing description — no code
changes needed for those. Ships alongside the Store resubmission.

## v2.0.1-windows — 2026-04-16

**Platform:** Windows
**Patch release — cosmetic + CI quality-of-life + Microsoft Store scaffold.**

### Added

- Inno Setup installer wizard now uses real 626 Labs artwork on both the
  Welcome/Finish banner (164×314) and the interior-pages small banner (55×58),
  generated by `windows/installer/make-banners.py` from the same
  `icon/source.png` as the `.exe` icon.
- MSIX packaging scaffold under `windows/msix/`:
  `Package.appxmanifest.template` with 626Labs LLC identity (reserved in
  Microsoft Partner Center), `make-msix-images.py` generating the required
  tile/logo PNGs, and `make-msix.ps1` producing a Store-ready unsigned MSIX
  from the PyInstaller output. Release workflow now publishes both
  `Sanduhr-Setup-vX.Y.Z.exe` (direct download) and `Sanduhr-vX.Y.Z.0.msix`
  (upload to Partner Center — MS Store signs on ingestion).

### Fixed

- `.github/workflows/windows-release.yml` installed Inno Setup via chocolatey
  with a pinned `--version=6.2.2`, which failed on `windows-latest` runners
  because they ship a newer (6.7.1) pre-install. Replaced with an idempotent
  presence check that only installs when missing.
- `Sanduhr.iss` hardcoded `#define MyAppVersion "2.0.0"` would override
  the `/DMyAppVersion=X.Y.Z` flag that `build.ps1` passes from
  `pyproject.toml`, producing `Sanduhr-Setup-v2.0.0.exe` regardless of the
  real version. Wrapped in `#ifndef` so `/D` wins.

## v2.0.0-windows — 2026-04-16

**Platform:** Windows
**Breaking change:** Full rewrite. v1 `sanduhr.py` still works on `main` for users who prefer running from source.

### Added

- PySide6 rewrite -- native Qt 6 widget, proper DPI awareness, Segoe UI Variable throughout
- Win11 Mica backdrop -- real translucent system material, with Win10 solid-color fallback
- Glass-stacking visuals -- per-theme glass tuning (Obsidian densest, Mint airiest, Matrix opaque with phosphor glow)
- Windows Credential Manager storage via `keyring` (service `com.626labs.sanduhr`, matching Mac Keychain)
- `cf_clearance` fallback field in credentials dialog
- Right-click context menu: Refresh / Compact / Credentials / Quit
- Drag anywhere to move (not just the title bar)
- Window position persistence in `%APPDATA%\Sanduhr\settings.json`
- Inno Setup installer -- `Sanduhr-Setup-v2.0.0.exe` from GitHub Releases
- Matrix theme: Cascadia Code monospace, phosphor glow, Mica opt-out
- Silent v1 migration: session key, theme, history carry over on first v2 run
- GitHub Actions: pytest on every push, release workflow on `v*.*.*-windows` tags

### Removed

- `--break-system-packages` pip shim (replaced by pinned dependencies in the installer)
- Hardcoded initial window position (replaced by last-known-position / centered default)

## v1.1 — 2026-04-15

### Added
- **Matrix theme** — green-on-black terminal aesthetic
- **Burn rate projection** — warns when current pace will exhaust usage before the reset period ends
- **Sparklines** — inline trend charts showing usage velocity over the last 2 hours (24 data points at 5-min intervals)
- **Pace markers** — colored tick on each progress bar showing where "on pace" is right now
- `.gitignore` — excludes config, docs, and Python cache from repo

### Changed
- Theme selector moved from title bar button to a dedicated strip below the title bar with all themes visible
- Burn rate framing revised: only warns when exhaustion happens before reset, not raw "hits 100% in X hours"

## v1.0 — 2026-04-15

### Added
- Real-time usage bars for all active Claude.ai tiers (Session 5hr, Weekly All Models, Sonnet, Opus, Cowork, Routines)
- Linear pacing engine with "On pace" / "X% ahead" / "X% under" indicators
- Reset countdown ("3d 5h 44m") and reset date/time ("Sun 1:00 AM") display
- 4 themes: Obsidian, Aurora, Ember, Mint
- Compact mode (double-click title bar)
- Always-on-top with pin/unpin toggle
- Draggable frameless window with custom title bar
- Extra usage / overage credit tracking
- "Use Sonnet" quick link in footer
- Auto-refresh every 5 minutes, countdown tick every 30 seconds
- Graceful in-place UI updates (no flicker)
- Auto-install of cloudscraper dependency on first run
- Session key setup dialog on first launch
