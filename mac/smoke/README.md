# Mac smoke tools

See and check the running Mac app without clicking through `docs/mac-smoke-test.md` by hand:
window screenshots, the UI tree as YAML, a live watch page, and scenarios that drive the app and
assert on what it shows. Design: [docs/mac-smoke-automation.md](../../docs/mac-smoke-automation.md).
Development tooling only; the hooks do nothing in a build where they are off (the default).

Ruby 2.6 (the system Ruby), stdlib only. Run from anywhere: `mac/smoke/smoke <command>`.

## Quick start

```
cd mac && ./build.sh --debug
# Make sure sanduhr:// links reach this build, not an older copy in /Applications:
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f Sanduhr.app
open Sanduhr.app

smoke/smoke enable             # defaults write com.626labs.sanduhr debugHooks -bool true
smoke/smoke snap               # prints the folder: renders, tree.yaml, state.yaml, screen-*.png
smoke/smoke tree settings      # the Settings window's UI tree (widget, desk, notch, pill, camera, settings, whats-new, sheet)
smoke/smoke state              # Desk, notch, widget, Settings, meters, alerts, menu, version
smoke/smoke do settings notch  # one action, waits for it
smoke/smoke watch 5            # live log + out/watch/index.html refreshing every 5 s; Ctrl-C stops
smoke/smoke run                # every scenario in scenarios/; or name files
smoke/smoke view               # HTML gallery of the newest snapshot or run
smoke/smoke disable            # hooks off again
```

`SANDUHR_DEBUG_HOOKS=1` in the app's environment turns the hooks on without the default
(`SANDUHR_DEBUG_HOOKS=1 Sanduhr.app/Contents/MacOS/Sanduhr`; set it in the CLI's environment too,
so its "hooks are off" check stands down). `SMOKE_TIMEOUT=<seconds>` changes how long the CLI
waits for an answer (default 10).

## How it works

The CLI opens `sanduhr://debug/snapshot?dir=…` or `sanduhr://debug/action?name=…&arg=…&dir=…`
with `open -g` (no activation). The app writes its files into `dir`, then `done` last (or
`error` with the message). In-app code: `mac/Sources/Sanduhr/Debug/`.

- **Renders** (`widget.png`, `desk.png`, `notch.png`, `settings.png`, `sheet.png`) are drawn in
  process; no permission needed. Vibrancy and other compositor effects may draw flat.
- **Screen captures** (`screen-<window>.png`) come from `screencapture -l <window id>`, one per
  Sanduhr window, using the ids in `tree.yaml`. They need Screen Recording permission for the
  terminal; without it the CLI warns and the renders still work.
- **tree.yaml** holds, per window, two kinds of nodes:
  - **`OCRText`**: every line of text actually drawn in the window, read from its render with
    Vision (in process, no permission). `label` is the text, `frame` its place on screen. This is
    what scenarios match on. It also catches text that is clipped or drawn outside its window.
    Settings, in the system font, reads cleanly; the widget and Desk draw in the user's font,
    where recognition is loose ("SessioN (5 hr)"), so match those with case-insensitive
    patterns (`/(?i)^sess?io/`) or check `state.yaml` instead.
  - **Accessibility nodes** (`role`, `subrole`, `label`, `value`, `enabled`, `frame`,
    `children`). SwiftUI builds this tree only for a real assistive client (VoiceOver, or a
    process with Accessibility permission), so in a plain smoke run each window shows just its
    `AXHostingView`. With VoiceOver on, the full tree appears, switch values included.
  Switch on/off values are therefore not in the text nodes: check them in `state.yaml`. The
  `text` match field checks a node's label and value.
- **state.yaml**: `desk_enabled`, `desk_running`, `layout`, `desk_pieces` (item 59: each piece the Desk
  draws, in the layout's order: `piece`, the widget word; `anchor`, `tl`, `tc`, `tr`, `ml`, `mr`, `bl`,
  `bc` or `br`; `order`, its place in that anchor's stack, 0 at the top; `scale`, its size, 0.6 to 1.6),
  `desk_arrange` (item 60: `active`, Arrange mode is on; `changed`, its edit differs from the saved layout;
  `working`, the layout string being edited, null outside Arrange mode; `click_through`, `whole` while the
  Desk window takes clicks over its whole frame, `drawn` when only what is drawn takes them; `bar_visible`,
  the floating panel with Cancel and Done is on screen; `hidden`, the working layout's hidden pieces as
  the Hidden strip lists them, by widget key in Settings' order, `[]` outside Arrange mode),
  `desk` (2.49: `glow`, the saved neon glow, desk suite key `inkGlow`, false when absent; `glow_strength`,
  `inkGlowStrength`, 0.6 when absent; `look`, the id of the ready-made look the Desk is untouched in, or null;
  `look_line`, the status line the last `look` action answered, null until one ran; `designs_count`, how many designs
  Settings, Desk, Designs lists, 0 when none are kept),
  `notch`, `has_notch`,
  `notch_pill` (issue #119, the island as a pill over the middle of the menu bar on a screen without a notch:
  `on`, Settings, Desk, Notch's "Top-center island on screens without a notch", desk suite key `notchPill`, off when
  absent; `forced`, the debug override `notchPillForce` that draws it on a notched Mac too; `shown`, its window is up
  and visible now, which it is not while the pointer is in the menu bar or the bar is hidden; `frame`, `[x, y, w, h]` in
  whole points from the primary screen's top left while the pill is up, null otherwise. The `on` key is quoted in
  the file, so YAML reads a key and not `true`; its window is kind `pill` in tree.yaml),
  `setup` (Set up Sanduhr: `desktop`, `drawers` and `usage`, the three ticks as the screen shows them, and `migrated` and `pending`, whether the first-launch migration ran and whether the screen would open; booleans only), `drawers` (Drawers: `on`, quoted; `drawers`, how many; `files`, the files in each as numbers in drawer order; `permission`, the Desktop Folder permission: `unknown` until the Desktop is read, then `granted` or `denied`; `review_pending`; `journal_open`; never a name or a path), `lock_line` (#137, the lock screen line: `on`, Settings, Lock Screen's switch, desk suite key `lockLine`, quoted in the
  file like `notch_pill`'s; `text`, the line as the writer would compose it now from the live or demo numbers and the
  watchers waiting, the same string the page's preview draws, sanitized counts, percents and times only, so it may
  appear in snapshots; `length`, its character count),
  `notch_left`, `notch_right`, `notch_strip` (what each place on the island shows, a
  `NotchContent` raw value such as `meetingOrTime`, `meters` or `nothing`; the default when unset),
  `camera_in_use` (an app is using a camera; only watched while the camera light switch is on),
  `camera_light` (the camera light shows, for a camera or by hand), `now_playing` (items 53, 53b:
  `enabled`, running (placed somewhere and Desk on); `placed`, a list of `wing_left`, `wing_right`,
  `strip` and `desk`; `source`, `adapter`, `fallback` or `off`; `state`, `playing`, `paused` or
  `none`; never a title, an artist or an app),
  `widgets` (spec 20: `installed`, each installed pack as `id`, `kind` and `source` (`catalog`, `local` or `claude`); `companion_pick`, the saved choice or null; `companion_active`, the sprite the companion draws or null; `file_install`, the last "Install widget from file…" sentence or null before one and after the panel opens. The sentence names the pack, so read a real Mac's, never paste it), `widget_visible`, `widget_visibility` (When the widget shows: `always`, `whileDeskOff` or
  `onRequest`; `always` when unset), `settings_open`, `settings_section`, `settings_anchor` (item 72: the
  section the page was opened at, such as `glow` on `notch`; null for the page's top), `settings_anchor_visible`
  (item 72, slice 3: that section's top line is inside the page's scrolling area; null with no anchor),
  `settings_preview` (item 68: the
  preview card the open section shows, `notch`, `layout`, `look`, `meters`, `message`, `nowPlaying`, `widget`,
  `menuBar`, `integrations` or `mods`; null for none or with Settings closed), `settings_preview_folded` (slice 3:
  the card is folded to its 44 pt strip, as on a window under 600 pt; null for a page without one), `mods_page` (item 64: `open`,
  the Mods page shows; `loaded`, it has read the folders; `folders`, `mods`, `plugins`, `enabled` (on, or a
  session's dev mod) and `missing` counts across folders; `checked`, how many Checks have answered; `cli`,
  `claude` was found; never a mod's name, a path or a report), `mods_config` (item 71, slice 1: `tab`, `catalog` or `seat`;
  `seats`, how many Claude Code folders it read; `cards`, `available` (listed by a marketplace, installed nowhere),
  `needs_look`, `duplicates` and `work_only` (cards only work seats hold, hidden in demo mode) across the Catalog;
  `shown`, the cards the filters and demo mode let through; `selected`, the folder By Folder shows, from 1, 0 before the
  seats are read; `by_seat`, one entry per seat in seat order with `settings` (keys in effect), `warnings`, `unreadable`
  (its settings.json doesn't parse), `instructions` (files in the CLAUDE.md tree), `extensions`, `parity` (plugin
  checks to look at), `hooks`, `mcp`, `history_warning` (the 30-day purge applies), `leftovers`, `drift` (differences
  with the other seats) and `running` (a `claude` of this user runs in it); never a name, a label, a path or a value), `message_editor` (item 69: `open`, Settings,
  Message shows; `mode`, `list` or `text`; `rows`, `styled` and `raw` message lines and `notes`, comments
  and blank lines, in the editor's document; `unsaved`; `today_special`, how many date lines the Desk draws above the
  usual line today; `added`, the line `message-editor add` put in, else
  null; never one of your lines), `hot_keys` (General, Shortcuts: `join` and `settings`, each switch; `registered`, how
  many shortcuts are registered now; `join_keys` and `settings_keys`, each one's keys as the switch's label shows them,
  `⌥J` and `⌥S` unless changed; `join_taken` and `settings_taken`, another app holds those keys so it did not register; `check_app_menus`, "Also check other apps' menus" is on, and `app_menus_trusted`, macOS allows Sanduhr Accessibility, asked without a prompt), `meters` (tier, label, percent, fill,
  pace, reset, `warning`: the row draws red with the ink glow, per Settings, Desk, Meters), `widget_warnings` (the
  widget's tiers drawing red with a glow, same rule and settings, in display order), `meetings_count`, `desk_frames` (every interactive Desk element while Desk runs: `kind` is `meters`, `meter_row`, `account`, `note`, `meeting_row`, `meetings`, `now_playing`, `now_playing_next`, `watcher`, `av_indicators`, `launcher_button` (the Launcher's buttons, key the button's index, always clickable), or, while "Clock and message take clicks" is on, `clock`, `message` and `claude_line` (the account name nests inside the claude line); `key` is the limit's tier for a meter row, the row's index for a meeting row and `desk` or `strip` for now playing, never a title or a label; `clickable`; `frame` as `[x, y, w, h]` in whole points from the Desk window's top left), `desk_frames_ok` (the app's own check of those frames: each drawn element has a non-empty frame inside the Desk window, rows lie within their block, and no two click areas of different kinds overlap, slack included) and `desk_frames_problem` (why not, such as `meters frame empty`; null when ok), `desk_piece_clicks` (Settings, Desk, Look's "Clock and message take clicks", desk suite key `piecesTakeClicks`; `scenarios/desk-layout.yaml` flips it and checks the clock's frame comes and goes), `desk_plate` (Settings, Desk Look's "Plate behind the text", desk suite key `plate`; off when the key is absent, on for a new install), `desk_under_icons` (Settings, Desk, Clicks's "Keep the Desk under desktop icons": the Desk window in the desktop layer under Finder's icons, taking no clicks; an absent key reads false), `oled_care` (Settings, Desk's "OLED care": the Desk drifts, dims while you are away and caps white; desk suite key `deskOledCare`, an absent key reads false), `dock` (item 56: `side` `bottom`, `left` or `right` and `autohide`, the Dock's own settings, read only; `inset`, the points the Desk's corners on that side are moved in now: the Dock's reach when always shown, its depth while an auto-hiding Dock shows, 0 otherwise), `alerts`, `last_fetch`, `active_tool`, `pacing_pinned`,
  `pulse_count`, `glow_count` (notch glows fired so far, drawn or not; a pulse fires one too), `glow_shape` (what the last
  drawn glow outlined: `island`, `plain` for the hardware notch alone, `top` for Claude Code's glow at the top center of a screen without a notch, or `none` yet), `glow_alerts`, `glow_meetings`,
  `glow_camera` (the three Glow switches in Settings, Desk, Notch), `glow_claude_waiting`, `glow_claude_done` (the two Glow for Claude Code switches, item 51), `theme` (the widget theme's id), `menu` (groups with item titles and checkmarks), `menu_submenus` (the submenus every Sanduhr menu shows after Show or Hide Widget, by title: `Accounts` with two or more accounts, then `Menu Bar Shows`), `credentials_store` (`keychain` or `file`: where the session key lives this launch, never the value), `account_ref` (the active account as snapshot.json names it: 8 hex digits of a hash of its label, never the label; null with no accounts), `accounts_count`, `plan` (the active account's plan name as the footer capsule shows it, or null; demo mode reports the sample's; never a riff, tier or billing type), `history_days` (the active account's Meter history: 30, or 0 when off; item 43), `data` (the active account's data choices, item 44: `activity` `off`/`live`/`record`, `names` `names`/`hidden`/`full`, `share` `off`/`meters`/`activity`, and `folder_linked` true or false; never the folder's path or the label), `local_activity` (live Claude Code activity, item 45: `reading` true while the shown account's linked folder is read for the cards, which needs activity Live only or Keep a record and a linked folder, and `events`, the usage events counted since the last refresh; never a path, project or model), `vault` (the active account's record, item 46: `recording` true while its activity is Keep a record with a folder linked, `months` the session-shard months kept, `last_ingest_ok` whether the last cycle for its folder completed this launch; never a path, project, folder id or label), `integrations` (items 49 to 51: `mcp_installed`, `statusline_installed`, `meters_installed` and `hooks_installed`, how many Claude Code folders hold Sanduhr's MCP server, statusline, meters mod and notch glow hook entries, current or outdated; counts only, never a path), `pending_suggestions` (items 54, 55, 2.36.0, 2.37.0: `messages`, `theme`, `widget` and `desk`, whether a suggestion from Claude waits for the user; flags only, never its content, so a widget proposal's id and kind and a Desk design's name stay out), `follow` (Follow the account I'm using), `follow_paused` (a manual switch is holding following back), `snapshots` and `seats` (item 74, per-seat meters: how many `snapshot.<account_ref>.json` files there are and how many rows `seats.json` has; 0 and 0 until an account has a Claude Code folder linked; counts only, never a folder or a ref), `version`, `build`, `whats_new` (item 57: `last_seen`, the version whose cards were last shown or recorded, null before any; `pending`, how many cards the next launch would show, 0 with Don't show after updates on; `open`, the window shows; `hide_after_updates`, that switch), `tour` (item 61: `open`, the window shows;
`step`, its step from 1, 0 when closed; `steps_shown`, how many steps this Mac shows; `done`, finished or
skipped; `pending`, a fresh install's tour waiting for its first successful fetch), `sources` (2.46.0, agent sources: `primary`, the Primary the app resolves, which is Claude unless the saved one has limits and is on; then `claude`, `codex` and `antigravity`, each with `on`, quoted, the Sources switch as the setup and the settings give it, `color`, `#RRGGBB`, and `mcp`, Claude's consent to read that agent's project totals, null for Claude Code), `codex` (what the Codex service holds: `running`; `as_of`, an ISO time or null; `fresh_tiers`, the tiers whose number is current; `empty_state`, `not_installed`, `no_limits_yet`, `could_not_read` or null; `tiers`, `five_hour` and `seven_day` as whole percents or null; no path, plan or session), `widget_sources` (the widget's source layout as the root view builds it: `combined`, the combined bars' windows, `five_hour` and `weekly`, `[]` with one source; `sections`, one per source drawn, each with `source`, `collapsed`, `content` (`cards`, `empty` or `collapsed`), `cards` (how many) and `as_of`, the header's "as of 3:42 PM" text for Codex, null without one; select one as `widget_sources.sections[source=codex].collapsed`), `menu_bar_display` (`text`, the reading beside the hourglass, such as `42%` or `S 12%`, null with none, and `tooltip`, set only with another source further out or a stale Codex primary; `menu_bar` above is the mode), `footer` (the widget footer line, `Updated 4:10 PM · Float` with the agent pieces such as ` · Codex +3.0k`, empty before a first fetch), `vault_agents` (the agent roots the Vault holds, `agent` and the meta's `last_ingest_ts`, null before one; `[]` with none; counts, percents, times and names only, never a path or content in any of these), `agent_notifications` (2.47.0: the settings the rules read, `banner`, `card`, `glow_finished`, `glow_waiting`, `skip_in_front`, `idle`, `threshold` in seconds and `quiet_hours`, then `events`, how many events the notifier has been handed since launch, dropped ones included, and `last`, null until one: its `agent`, `kind`, `banner`, `glow` and `card` flags, `glow_color` (`#RRGGBB`, null without a glow), and the notification's `title` and `body`, null when no banner was posted; no session and no path), `turn_cards` (the agent turn cards on the Desk's watchers board, in board order: `agent`, `project` (null when the card has none), `state` (`running`, `waiting`, `passed`, `failed`, `finished` or `lost_touch`) and whole `seconds` it has run; `[]` with none; the project is a folder's name, so read this block, don't paste it) and `agent_watch` (what the activity watcher follows: `agent`, a `folder` label that is never a path, `codex home` (`codex home 2` for a second), `antigravity cli` or `signals`, and `mode`, `fsevents`, `polling`, or `post` for the signal files read on Claude Code's Darwin post; `[]` while nothing is followed). The Accounts submenu is not in `menu`: its items are labels.

Actions: `show-widget`, `hide-widget`, `settings-link "<Page> Settings…"` (Settings at the page a button with that title opens, as the button opens it; three dots work for the ellipsis; a title that names no sidebar page is an error), `settings [section [anchor]]` (a `SettingsSection` raw value such
as `notch` or `deskLayout`, or a retired one such as `deskMeters`; with an anchor, `notch glow` or `notch#glow`,
the page scrolled to that section, opening its Advanced disclosure when it is under one; an anchor the page lacks is
an error naming the ones it has), `settings-search <words>` (the sidebar search with the words typed and Return
pressed: the best match opened, scrolled to and lit; words that find nothing are an error), `close-settings`, `refresh` (waits for the fetch), `test-alert`,
`pulse [tier]` (`five_hour` by default; it glows the notch too), `tool deep-work|pacing|snake` (as the Tools menu: chosen
again it closes), `desk on|off`, `notch on|off`, `notch-pill on|off|force` (issue #119: the top-center pill's switch,
applied live; `force` also writes the override `notchPillForce`, so this notched Mac draws the pill for the smoke tools,
and `off` clears both. A run puts the switch and the override back as they were), `drawers on|sort|apply|off` (Drawers: turn it on, read the Desktop into a review, apply the review, or put every file back and turn it off; `scenarios/drawers.yaml` needs a debug build started with `SANDUHR_DRAWERS_DESKTOP` pointing at a temp folder you filled with 3 + 2 files the default rules sort into two drawers, the harness makes no files; a run turns it off again), `setup desktop=on|off usage=on|off codex=on|off` (Set up Sanduhr, applied through the setup service as Continue applies it: any of the three ticks, the words `on` and `off` quoted in a scenario like every other arg; `codex` is the Codex tick the Sources group's switch writes, 2.46.0, read back as `sources.codex.on`; `drawers`, or any other word, is refused, so a hook never moves a file; `scenarios/setup.yaml` turns each off and on again and checks `state.yaml`'s `setup`), `sources <words>` (2.46.0, Settings, Usage, Sources, each word through `SourcesSettingsModel` as the group applies it, in order, stopping at the first refusal, which is the action's error: `antigravity=on|off`, `primary=claude|codex`, `color=<source>:<#RRGGBB|reset>` with the source `claude`, `codex` or `antigravity`, and `mcp=<codex|antigravity>:on|off`, Claude's consent to read that agent's project totals, which rewrites the access file as the switch does. Refused as the group refuses: a color that is not `#RRGGBB` ("Use a color like #2FB5A3."), Primary on a source that is off, an mcp word for an agent that is neither on nor holding a Vault record. Quote the arg in a scenario, `#` included: `arg: "primary=codex color=codex:#2255CC"`. Codex's own tick is `setup codex=on|off`; no word here moves a file or reads a folder), `notify <words>` (2.47.0, agent notifications: `agent=claude|codex|antigravity kind=started|finished|stopped|waiting|idle`, then optional `session=<s>` (default `smoke`), `project=<name>` and `duration=<seconds>`, words of key=value in any order, each key once, no spaces inside a value. It feeds a made-up turn event to `AgentNotifier.handle`, the notifier the app's watcher feeds, so the real rules decide: the source's own switch, the idle switch, the threshold, the three surfaces' switches, quiet hours, the front app and the limiter. It is not Try it, which shows a sample whatever the switches say. The other form is `kind=post event=prompt|waiting|done`, the routing a Darwin post from Claude Code's hook takes (`AgentNotificationsWiring.handlePost`, read the signal files, else the legacy glow for a bare waiting or done) without posting a Darwin name; drop a `cc-signal-<unix ms>-<random>.json` into Sanduhr's support folder first to exercise the file path, and with no file the post is a bare one. A duration need only be a number: a negative or day-long one shows the card's clamp. What the action did is `agent_notifications.last` in `state.yaml`. A decision with a banner posts a real macOS notification and plays the alert sound (macOS drops it if Sanduhr's permission is off), so a run that raises one leaves it in Notification Center; `watch-test clear` clears the cards it made; quote the arg in a scenario), `just-the-desk on|off` (BACKLOG #4: `on` does what the welcome sheet's Just the Desk does, the Desk on and the sign-in reminder off, and offers the pending tour a second later; `off` ends it as a sign-in does, without a key. A run that turns it on turns it off again), `launcher-test add-app|add-link|clear` (Launcher part 1: a made-up button saved through the Launcher's store as Settings saves one, `add-app` the system's TextEdit and `add-link` an https link to example.com, up to eight; `clear` removes every button. A run that adds one clears them again; `state.yaml`'s `launcher:` holds `buttons`, `roaming` and `guard`, counts and on/off only; `scenarios/launcher.yaml`), `look <id>|put-back` (2.49: a ready-made Desk look, `fold`, `ice`, `terminal`, `editorial`, `marquee`, `quiet-corner` or `dashboard`, applied through `DeskLookApplier` as its card applies it: fitted to the wallpaper, a pending Claude design dismissed, the Desk switched on when off, and the status line in `desk.look_line`; an unknown id is the action's error. `put-back` presses Put my Desk back. This writes the real Desk's settings, so a run that applies a look puts it back), `camera-light on|off` (the light by hand, as Tools, Camera Fill Light;
its window is kind `camera` in tree.yaml, one node labeled `Camera fill light`), `glow [alert|meeting|camera|claude-waiting|claude-done]`
(the notch glow once, whatever its switches; around the island while Desk runs with it on, else around
the plain hardware notch on a notched screen, in a click-through window of kind `glow` labeled `Notch glow` that fades out after about three seconds),
`theme <id>` (the widget theme by id, as the Theme menu and the gallery pick it, such as `obsidian`
or `match-desk`; an unknown id answers with an error listing the ids), `account next` (switches to the next
account, as a click on the widget's chip; a manual switch, so it pauses following. No action adds, renames,
signs out or removes an account, and no scenario switches one: a smoke run works on your real accounts),
`whats-new` and `close-whats-new` (the What's New window, item 57, with every card up to this version, as About
opens it; window kind `whats-new`. Nothing is recorded as seen), `tour`, `tour-step <n>` and `close-tour` (the
welcome tour, item 61, at step 1 or step n, as Take the Tour… opens it; window kind `welcome-tour`. Nothing is
recorded: the tour's state and What's New's last-seen version stay as they were),
`widget-from-file <zip>` (spec 20: the zip at that path through `WidgetsModel.installFromFile`, as Settings, Widgets, Install widget from file… does after its file panel; the app takes an absolute path and the CLI and a scenario resolve a relative one, a scenario's against `smoke/fixtures`. The sentence it leaves is `widgets.file_install`. `fixtures/widget-packs/build.py` builds the two fixture zips, and `scenarios/widget-from-file.yaml` installs both) and `widget-remove <id>` (a made-here pack out again through `WidgetsModel.uninstall`, refused for a catalog pack or an id that isn't installed; the restore plan runs it for packs a run installed), `message-editor add|revert` (item 69: Settings, Message's editor; add opens it and adds the smoke's own line,
Fridays, "ship it." in a sunset gradient in script with a sweep, as the controls write it; revert drops
unsaved edits. Neither saves, so `messages.txt` is never written; a run reverts what it added),
`desk-arrange start|test|hide|show|done|cancel` (item 60: Arrange mode on the Desk, as Arrange Desk… enters
it; test makes the smoke's own edit, the clock to Top right at 120%, in the working layout only; hide takes
the working layout's first placed piece off as its Hide button does and show puts the Hidden strip's first
piece back as its Show button does, both unsaved and no-ops outside Arrange mode; done ends it writing the
layout once when it changed, cancel ends it writing nothing. A run that leaves it on cancels it),
`hot-key settings|join <keys> [anyway]|default` (General, Shortcuts: a shortcut's keys set as the recorder sets them,
written as `ctrl-opt-s` or `⌃⌥S`; refused with an error, nothing saved, without ⌘, ⌃ or ⌥ or when the other
shortcut has them. Keys macOS also uses (item 73) are refused without an error, as the recorder refuses them:
nothing saved and `hot_keys.<shortcut>_refusal: macos` in state.yaml; `anyway` saves them as Use Anyway does,
and `hot_keys.<shortcut>_clash` then names the macOS shortcut. `default` is never refused for macOS's sake. It writes the desk keys `hotKey<Settings|Join>KeyCode` and `…Modifiers`; a run puts changed
keys back),
`reset --dry-run` (Settings v2, slice 5: the plan About's Reset Sanduhr… would run with every part checked,
read and never run, into state.yaml as `reset_dry_run`: `touched` (always false), `folders` (how many Claude
Code folders hold a Sanduhr entry) and `steps`, in run order, each a `part` (`claude_code`, `accounts`,
`records`, `desk_messages`, `themes`, `settings`), a `kind` and a `count`; never a path, a folder, a label or a
domain's contents. `reset_dry_run` is null until one ran. Any other arg is an error: no hook resets for real,
and the selftest fails a scenario whose `reset` step is anything but `--dry-run`),
`mods-config catalog|seat [n]` (item 71, slice 1: Settings, Mods & Config on its Catalog or By Folder tab, as the tab
bar picks it; `seat 2` opens By Folder at the second folder; the hook's word stays `seat` while the tab says
By Folder since 2026-10-17. Reads only, changes no folder and no preference). `mods-config export` opens the Export
Config sheet on the shown folder, as its button does; `mods-config import-sample` opens Compare on import (the Open
Config Pack sheet) over an invented pack (`SampleConfigPack`: made-up names, no paths, seven rows) whose Into list is
one invented folder, `Sample`, `~/.claude-sample`; `mods-config export-sample` opens Export Config over invented rows
(two that can't travel, an MCP server with a `${NAME}`). A sample's Import and Export close the sheet and write
nothing. The sheets open after the page has read the folders, a beat after the action returns,
so add a `wait` before the snapshot; state.yaml has no key for them.

## Scenarios

```yaml
name: Settings opens at Notch
needs: [desk]                     # desk, notch, credentials, widget, meters; unmet skips with a reason
steps:
  - do: settings
    arg: notch
  - expect:
      window: settings
      contains: { label: Extend the camera notch }   # every given field must match
  - expect:
      window: widget
      missing: { text: "/^Session/" }               # "/regex/" (flags i, m, x) on any field
  - expect_state: { settings_section: notch, meters.0.label: Session (5hr) }
  - defaults: { domain: desk, key: notchWings, type: float, value: 50 }  # desk or widget alias
  - wait: 1
  - snap: notch-settings
```

`expect_state` keys are dotted paths: `meters.0.label` indexes a list, and a part such as
`desk_frames[kind=meter_row]` picks the first list item whose field reads as that text
(`desk_frames[kind=meter_row].frame.3` is that row's height). The `meters` need skips a scenario
when the Desk layout has no meters.

`expect` and `expect_state` retry for up to 3 s (`within: <seconds>` on `expect` changes it),
since the UI settles after an action. A failing step stops the scenario. Either way, at the end
every default the scenario wrote is put back (deleted if it was not set), and Desk, notch, widget,
the tools, the widget theme and the Settings window are put back as they were. `run` prints a line per step and a
summary, writes `out/run-<time>/report.yaml` with the snaps beside it, and exits 1 on a failure.

The shipped scenarios cover the automatable parts of `docs/mac-smoke-test.md`. Fresh-install and
migration checks stay manual: they wipe real defaults. A `settings` or `show-widget` action
brings Sanduhr forward, as clicking would.

## Several copies on one Mac

A dev build, an installed copy and DMG stages all share the bundle id `com.626labs.sanduhr`.

- The CLI talks to the running copy by path and never starts one: if the copy it targets has
  quit, the call fails (a `watch` keeps going and says so) instead of launching it.
- Quit a copy by process id (`kill <pid>`), not `osascript -e 'quit app id "com.626labs.sanduhr"'`:
  with several copies on disk, that can launch whichever one macOS prefers and quit that one.
- `watch` stops on Ctrl-C, TERM or HUP, also when started in the background.

## Privacy

Everything stays local in `mac/smoke/out/` (gitignored). Captures are of Sanduhr's own windows
only, never the full screen, but the Desk renders and tree still show meeting titles and the
message line, and state.yaml has your usage numbers. Don't paste them anywhere public.

## Self-test

`ruby mac/smoke/selftest.rb` runs the matcher, dotted state lookups, defaults restore, the restore
plan, the gallery and whole scenario runs against `fixtures/` with a fake app. No running app,
no real defaults.
