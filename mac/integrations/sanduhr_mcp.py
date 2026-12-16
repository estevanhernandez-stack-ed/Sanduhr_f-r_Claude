#!/usr/bin/env python3
"""sanduhr-mcp for macOS: Claude subscription headroom and Claude Code usage for agents.

Mac port of windows-dotnet/src/Sanduhr.Mcp (stdio JSON-RPC, one message per line).
Same server name, tool names and response shapes as Windows, so an agent calls the
tools the same way on either machine:

  get_usage                  tiers with utilization, headroom, reset countdown, pace and
                             projection, plus local Claude Code burn since the snapshot
  get_local_burn_by_project  local Claude Code tokens by project over 1, 7 or 30 days
  get_model_usage            local Claude Code tokens by model, joined with the weekly meters
  get_usage_history          daily tokens from Sanduhr's record (the vault), and the
                             meters' daily peaks from their history
  ping                       health: snapshot, sharing summary, the tools on this Mac
  get_desk_messages          the Desk's messages.txt lines, the pin and rotation, today's line
  propose_desk_messages      suggests Desk message lines; Sanduhr asks the user (or applies them
                             when the user lets Claude change the messages directly)
  propose_theme              suggests a widget color theme; Sanduhr asks the user (or saves and
                             applies it when the user lets Claude change themes directly)
  watch_start, watch_update, watch_end
                             a live watcher card on the notch or the Desk for work in flight (a CI
                             run, a deploy), when the user lets agents show watchers
  propose_now_playing_looks  suggests a gradient and letter style per song for now playing; Sanduhr
                             asks the user (or saves them when the user lets Claude style songs
                             directly)
  propose_mod, get_mod_status, list_catalog, propose_install
                             hands a Claude Code mod's files to Sanduhr for the user to review and
                             keep, lists the kept mods and where they are on, asks to turn one on in
                             a folder, and reports each decision, when the user lets agents propose mods
  propose_config             hands agents, skills, commands, output styles, settings keys and MCP
                             servers for one Claude Code folder to Sanduhr, which opens them for the
                             user to import or dismiss, under the same switch
  get_desk                   the Desk as it is: layout words with tilt, style and source, ink, plate, shadow, glow, font,
                             the pieces shown, and the limits a design must keep (from desk-state.json)
  propose_desk               suggests a whole Desk design (layout, tilt, style, source, font, ink, plate, shadow, glow);
                             checked here with the app's own rules, then previewed in Settings, Desk and
                             applied only when the user presses Apply (no switch lets Claude skip that)
  propose_widget             builds a sprite, palette or effects pack from data (no PNG, no font),
                             checks it with the catalog's own rules (widgets/validate.py, strict), and
                             hands it to Sanduhr, which previews it on the Desk; it installs only when
                             the user presses Apply (no switch lets Claude skip that)
  propose_sprite_motion      re-times a sprite made here (animations, fps, scale, moods, triggers, roam) from
                             the frame size and cell count get_desk lists, never the art; checked here with
                             the same validator, then previewed and applied only on the user's Apply

What each tool may read is decided per account in Sanduhr (Settings, Accounts, Data, Share
with Claude) and handed over in ~/Library/Application Support/Sanduhr/mcp-access.json. No
file, an unreadable one or an unknown schema means nothing is shared. Off: the account does
not exist here. Meters: get_usage and the meter history. Meters and activity: also the
burn, model and record tools for the account's linked Claude Code folder, with project
names as the account chose (Hidden returns the record's short code, never a name).

Reads snapshot.json (or, in a Claude Code folder seats.json links to an account, that account's
snapshot.<account_ref>.json: item 74), mcp-access.json, the history files and vault folders it names, the
session logs under a folder it names, Desk's messages.txt and desk-messages-state.json (the pin
and rotation, written by Sanduhr). Desk messages are not gated by Share with your agents: they are on
the desktop already, and a proposal only asks (Sanduhr checks it again and the user approves,
unless they chose to let Claude change the messages directly). Never reads Sanduhr's settings,
the Keychain or account names; never calls claude.ai or anything else on the network; never
logs. The files it writes are desk-messages-request.json (propose_desk_messages),
theme-request.json (propose_theme), now-playing-looks-request.json (propose_now_playing_looks) and
watch-request-<ms>-<seq>-<id>.json (the watch tools, only while watchers.json, written by Sanduhr,
says agents may show watchers) and mod-request.json, mod-install-request.json and config-request.json (propose_mod,
propose_install and propose_config, only while mods-agents.json says agents may propose mods) and
widget-request.json (propose_widget, always: a new pack waits for the user's Apply) and desk-request.json
(propose_desk, always: a whole design waits for the user's Apply) and sprite-motion-request.json
(propose_sprite_motion, always: a new motion waits for the user's Apply), atomically and owner-only; get_desk reads
desk-state.json, which the app keeps current with the Desk settings (layout, ink, fonts, plate, shadow and glow, no
usage and no message text) and each sprite made here's id, name, frame size and cell count (never its image); it never writes messages.txt, a theme or
the saved looks. No tool takes a path. Failures are typed results (status/reason/remedy), never protocol
errors. Python 3.9 standard library only.

publish_usage is dropped on the Mac (nothing leaves this Mac).
"""
import hashlib
import json
import math
import os
import re
import sys
import time
import unicodedata
import uuid
from datetime import datetime, timedelta, timezone

SERVER_VERSION = "0.6.0-mac"
PROTOCOL_VERSION = "2025-06-18"
SCHEMA_VERSION = 1
ACCESS_SCHEMA_VERSION = 1
FRESH_SECONDS = 450
DEAD_SECONDS = 900
# Codex's limits are fresh for 30 minutes of Codex idle time by captured_at (the widget's rule).
CODEX_FRESH_SECONDS = 1800
DATA_LAG_NOTE = "claude.ai's own numbers lag consumption by several minutes"
BURN_CAVEAT = (
    "token-count proxy from local Claude Code logs (input+output only, cache excluded); "
    "NOT convertible to utilization %. CC deletes session logs after ~30 days; totals are lower bounds.")
HISTORY_CAVEAT = (
    "Vault rollups cover days the widget has ingested; today may be partial or absent - "
    "use get_usage for live burn. Absent days are no-record, never zero. " + BURN_CAVEAT)
METER_HISTORY_NOTE = (
    "meter_history is each shared account's highest utilization per local day from Sanduhr's "
    "meter history (kept 30 days); days without a reading are omitted.")
LABELS = {
    "five_hour": "Session (5hr)",
    "seven_day": "Weekly - All Models",
    "seven_day_sonnet": "Weekly - Sonnet",
    "seven_day_opus": "Weekly - Opus",
    "seven_day_fable": "Weekly - Fable",
    "seven_day_cowork": "Weekly - Cowork",
    "seven_day_omelette": "Weekly - Design",
    "seven_day_oauth_apps": "Weekly - OAuth Apps",
    "iguana_necktie": "Weekly - Special",
}
TIER_ORDER = list(LABELS)
# More specific prefixes first (CcLogReader.TierForModel). Haiku folds into the weekly tier.
MODEL_TIER_PREFIXES = [
    ("claude-opus", "seven_day_opus"),
    ("claude-sonnet", "seven_day_sonnet"),
    ("claude-fable", "seven_day_fable"),
    ("claude-haiku", "seven_day"),
]
WORKTREE_MARKERS = [[".claude", "worktrees"], [".worktrees"]]

REMEDY_START = "Start Sanduhr (it writes the snapshot after every fetch, every 5 minutes)."
REMEDY_ERROR = {
    "session_expired": "Sanduhr's claude.ai session expired - sign in again in Sanduhr (Settings > Credentials). Tiers below are last-good, not current.",
    "cloudflare": "Sanduhr is blocked by a Cloudflare challenge - paste a fresh cf_clearance in Sanduhr. Tiers below are last-good, not current.",
}
REMEDY_NETWORK = "Sanduhr's last fetch failed (network). Tiers below are last-good, not current."
SETTINGS_PLACE = "Sanduhr's Settings > Accounts > Data"
REMEDY_NOT_SHARED = {
    "missing": "Nothing is shared with your agents. Choose Share with your agents for an account in " + SETTINGS_PLACE + " (Sanduhr writes the choices for this server to mcp-access.json).",
    "unreadable": "Sanduhr's sharing file (mcp-access.json) could not be read, so nothing is shared. Change any Share with your agents choice in " + SETTINGS_PLACE + " to rewrite it.",
    "schema_unsupported": "Sanduhr's sharing file is newer than this server understands, so nothing is shared. Update the Sanduhr integrations (bash mac/integrations/install.sh).",
    "none": "No account is shared with your agents. Choose Share with your agents for an account in " + SETTINGS_PLACE + ".",
}
REMEDY_ACTIVE_NOT_SHARED = (
    "The account Sanduhr shows is not shared with your agents. Set its Share with your agents to Meters "
    "(or Meters and activity) in " + SETTINGS_PLACE + ".")
REMEDY_SEAT_NOT_SHARED = (
    "The account this Claude Code folder is linked to in Sanduhr is not shared with your agents. Set its "
    "Share with your agents to Meters (or Meters and activity) in " + SETTINGS_PLACE + ".")
REMEDY_SEAT_MISSING = (
    "Sanduhr has no reading yet for the account this Claude Code folder is linked to. It fetches that "
    "account while it is the active account, or while following sees it in use (Settings > Accounts, "
    "Follow the account I'm using).")
REMEDY_SEAT_OLD = (
    "This is the reading as of %s ago of the account this Claude Code folder is linked to. Sanduhr "
    "reads an account it doesn't show while following sees it in use (Settings > Accounts, Follow the "
    "account I'm using), or when you make it the active account.")
REMEDY_NO_ACTIVITY = (
    "No account shares Claude Code activity from a folder Sanduhr reads. In " + SETTINGS_PLACE +
    ": link the account's Claude Code folder, set Claude Code activity to Live only or Keep a "
    "record, and Share with your agents to Meters and activity.")

DESK_SYNTAX = (
    "messages.txt syntax, one line each: a plain line shows on any day; 'Mon: text' only on that "
    "weekday (Mon Tue Wed Thu Fri Sat Sun, exactly so); '10-31: text' only on that date (MM-DD); "
    "'# text' is a comment and blank lines are ignored. Each day the Desk shows one usual line: "
    "today's weekday lines if there are any (they replace the plain lines that day, unless the "
    "user's mix_daily switch is on, which lets the plain lines take turns with them), else the "
    "plain lines; it rotates through them once a day (a weekday's lines once a week) or once an "
    "hour (rotate, the user's choice), steady in between. Date lines are special days: they do not "
    "replace the usual line, they add to it, drawn above it, and every line for that date shows "
    "(two birthdays on one date both show; more than 3 take turns hourly, 3 at a time). So "
    "birthdays, anniversaries and holidays are date lines, one per person or occasion, short and "
    "friendly, like '03-14: {ink:#ff7e5f,#feb47b} happy birthday, Sam.'; the user's everyday line "
    "still shows under them. Pinning one line is a user setting (pinned): the pinned line replaces "
    "the usual line every day, so weekday and plain lines don't show while it is pinned (say so "
    "before proposing them), but date lines still stack above the pinned line, so birthdays and "
    "holidays show either way. The user's On special days setting (special_mode) decides how the date's "
    "lines share the Desk with the usual line: stack (all at once, the date's lines on top), turns "
    "(one at a time, crossfading) or scroll (one at a time, gliding up like a slow ticker), each "
    "line shown for special_seconds. ")
DESK_EFFECTS = (
    "Effects: tags at the start of the text, after any prefix, in any order, each in braces: "
    "{ink:#ff2a6d,#05d9e8} this line's ink, 1 to 4 hex colors (2 or more make a left-to-right "
    "gradient); {glow} / {noglow} turn the soft glow on or off for this line; {size:1.3} scales "
    "the line from 0.5 to 2 times the Desk's message size; {write} draws the line in, left to right "
    "like handwriting, once when it first appears; {shimmer} sends a slow light sweep across it "
    "every few seconds; {sweep} runs a three-character light across the line that brightens it "
    "toward white, once when the line appears, and {sweep:20} every 20 seconds (2 to 3600); "
    "{font:small-caps} draws the line in a letter style: bold, italic, bold-italic and small-caps "
    "in the Desk's own handwriting (its Bold face, a slant, capitals at x-height size), sans, mono, "
    "double-struck, script and fraktur as Unicode math letters (A to Z, a to z and, where the "
    "style has them, digits; accents and punctuation stay as written) in the system font. "
    "Examples: '{ink:#ffd08a} showtime.', 'Fri: {ink:#ff2a6d,#05d9e8} {glow} "
    "ship it.', '10-31: {ink:#ff7518,#6b2fa0} {write} happy halloween.', '{size:0.8} {noglow} "
    "breathe.', '{font:small-caps} {sweep} showtime.', '{font:script} {sweep:30} good morning.'. "
    "Good taste: short lines (handwriting reads best under about 40 characters, two "
    "lines at most on screen), lowercase and a period suit the hand, {write}, {shimmer} and {sweep} "
    "sparingly (a few lines, not every line, and one of them per line), {font:...} on short "
    "lines, gradients with 2 or 3 colors that sit near each other, sizes near 1. Reduce Motion "
    "shows {write} at once and skips {shimmer} and {sweep}. ")
DESK_GUIDE_READ = (
    "Read the user's Desk messages: the handwritten line Sanduhr draws on the macOS desktop, picked "
    "from ~/Library/Application Support/Desk/messages.txt. Returns every raw line of the file "
    "(comments and effects included), whether one line is pinned, the rotation (daily or hourly), "
    "mix_daily (whether plain lines take turns with a weekday's own lines), "
    "today: the usual raw line the Desk shows now, and today_special: the date lines it shows above "
    "it today (empty on most days). Call this before propose_desk_messages to match "
    "the user's voice and to avoid repeats. " + DESK_SYNTAX + DESK_EFFECTS)
DESK_GUIDE_PROPOSE = (
    "Suggest lines for the user's Desk messages. Sanduhr checks them and, unless the user lets "
    "Claude change the messages directly, shows them as a suggestion to Add, Review or Dismiss: "
    "pending_approval means the user decides, applied means they are in the list now, rejected "
    "comes with reasons to fix. This server never writes messages.txt. Limits: 1 to 60 lines, "
    "120 characters each, no control characters or line breaks inside a line, at least one line "
    "that is not a comment; prefixes and effects must parse. mode add appends (default), replace "
    "swaps the whole list (the user's previous list is kept as messages.txt.previous); to add "
    "birthdays, anniversaries or holidays use mode add with one date line each (MM-DD:), never "
    "replace, so the user's own lines stay. Read the current list first with get_desk_messages. "
    + DESK_SYNTAX + DESK_EFFECTS)

THEME_GUIDE = (
    "Give the Sanduhr widget a new color theme. Call when the user asks for a theme, a new look, or "
    "colors from an image, a palette, or a vibe. The theme object uses the snake_case fields of "
    "docs/themes/template.json. Required: name (1 to 24 characters; the theme strip shows about "
    "12, so keep it short and Title Case) and fourteen colors, each '#rrggbb' (a hash and six hex "
    "digits; no '#fff', no alpha): bg (window background, the darkest shade), glass (card fill), "
    "glass_on_mica (the card as it sits over the desktop's blur, usually a touch darker than glass), "
    "title_bg, footer_bg, border, bar_bg (the empty part of a bar), text, text_secondary, text_dim, "
    "text_muted (one hue, each darker than the last), accent (the brand color: the top strip, the "
    "readout's glow), sparkline (the history line, the accent's hue) and pace_marker (the tick that "
    "says where usage should be by now). Optional: description (one line, up to 200 characters, "
    "shown when the user hovers the theme in Settings; say what the look is), and the glass dials: "
    "glass_alpha (0 to 1, readable at 0.7 to 0.9), border_alpha (0 to 1, 0.2 to 0.6 is subtle), "
    "border_tint ('#rrggbb' in the accent's hue, or null for the plain border), accent_bloom "
    "({blur: 0 to 20, alpha: 0 to 1}, 3 to 8 and 0.25 to 0.65 read well), inner_highlight "
    "({color: '#rrggbb', alpha: 0.15 to 0.30} or null), card_corner_radius (0 to 24, default 10), "
    "breath_period_ms (500 to 20000, the bar's slow breathing, default 2800), ghost_alpha (0 to 1, "
    "the pace ghost tick), opts_out_of_mica (true makes the cards opaque; then set glass_alpha 1), "
    "monospace_font (any string gives monospaced numbers), and the title's text style: title_ink (2 to "
    "4 '#rrggbb' colors, the widget title's gradient left to right; each stop needs 4.5:1 on the card "
    "like text) and title_style (its letters: bold, italic, bold-italic and small-caps in the widget "
    "font, sans, mono, double-struck, script and fraktur as Unicode letters), so a synthwave theme can "
    "carry its text too. What makes a good theme, measured "
    "by the lint: a dark base (bg, glass and glass_on_mica luminance under 0.25: light glass does "
    "not layer); text at 4.5:1 or better on the card (glass_on_mica at glass_alpha over a mid-gray "
    "desktop) and text_secondary at 3:1; the text ramp one hue at decreasing luminance; one accent "
    "hue shared by accent, sparkline and border_tint; a pace_marker distinct from the accent that "
    "stands out on the green bar fill (#4ade80) and on bar_bg by brightness (1.4:1) or by hue (60 "
    "degrees apart; a complementary hue works). The usage bars themselves stay green, yellow, "
    "orange and red. On the Mac the widget can also wear the built-in Match Desk theme (no glass, "
    "the Desk's own font and ink), and the Desk draws its meters in its own ink on the wallpaper "
    "beside the widget: a theme whose accent and text sit well next to the user's Desk ink reads "
    "as one desktop, and Match Desk itself cannot be replaced. A theme is checked here first: "
    "status rejected with findings (level, field, message) means fix the named fields and call "
    "again, nothing was written; warnings ride along with a theme that goes through. Then Sanduhr "
    "asks the user, who sees a preview card with the description and chooses Save, Save & Apply "
    "or Dismiss: pending_approval means the user decides (the result arrives later; do not "
    "propose the same theme again). When the user lets Claude change themes directly, Sanduhr saves "
    "it to its themes folder and applies it at once (apply: false saves without switching): "
    "applied or saved, with key, previous_key (the theme in use before, so the user can go back) "
    "and saved_path. A built-in's name (Obsidian, Aurora, Ember, Mint, 626 Labs, Matrix, Blueprint, "
    "Match Desk) is refused: pick another name or pass save_as. A theme whose key is taken by a "
    "different theme of the user's is saved under the next free key (ocean-2) and the result names "
    "renamed_from; the user's own theme is never overwritten. queued means Sanduhr did not answer: "
    "it is not running, and picks the request up within ten minutes. This server never writes a "
    "theme itself.")

WATCH_GUIDE_START = (
    "Put up a watcher: a live card on the user's notch or Desk for work you are keeping an eye on "
    "(a CI run, a deploy, a long build or test run, a migration). The notch shows the full line once "
    "(title, time so far, done/total when you pass a total), then rests on '<short> · <done/total>', "
    "so pass short: a name of up to 12 characters such as 'PR 140', 'v2.8.0' or 'deploy' (without "
    "it Sanduhr derives one from the title). The Desk shows the full title and a one-line note; a "
    "click opens the link. "
    "Returns the watcher's id: move it with watch_update (progress, a note, or state waiting when "
    "the user must act: it pulses and glows the notch) and finish it with watch_end (passed or "
    "failed). Without an update for 10 minutes it greys as lost touch, so update long jobs. Limits: "
    "title 1 to 80 characters on one line, short up to 12, link https only, total 1 to 1000000. Pass work: true for "
    "anything from the user's employer, so it hides in demo mode. Refused with reason "
    "watchers_off when the user has not turned on Let agents show watchers in Sanduhr (Settings, "
    "Integrations); then do not retry.")
WATCH_GUIDE_UPDATE = (
    "Move a watcher from watch_start: done (how many of its total are done), note (one line, up to "
    "140 characters, replaces the last), state running or waiting (waiting on the user: it pulses "
    "and glows the notch once; set running again when they have acted). Any update also keeps it "
    "from greying as lost touch.")
WATCH_GUIDE_END = (
    "Finish a watcher from watch_start: result passed (shows a check and fades after a few seconds) "
    "or failed (stays until the user dismisses it), with an optional one-line note (up to 140 "
    "characters) such as what failed.")
WATCH_ANNOTATIONS = {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": False,
                     "openWorldHint": False}
WATCH_ID_SCHEMA = {"type": "string", "pattern": "^w[0-9a-f]{12}$", "description": "The id watch_start returned."}
WATCH_NOTE_SCHEMA = {"type": "string", "maxLength": 140, "description": "One line for the user, up to 140 characters."}

LOOKS_GUIDE = (
    "Suggest a look for songs the user plays: a gradient and a letter style per song, drawn on the "
    "now playing line on the user's notch and Desk while Sanduhr's Style what's playing is on "
    "(Settings, Desk, Now Playing). Until a song has a look it wears one picked from its name out of "
    "eight palettes. Pass looks: 1 to 50 of {artist, title, colors, font, mood}: artist and title "
    "exactly as the player shows them (matched ignoring case and extra spaces), colors 2 to 4 hex "
    "colors left to right (each must read on the black notch: 3:1 or better against black, so no "
    "dark shades), font one letter style (bold, italic, bold-italic, small-caps drawn in the user's "
    "handwriting font; sans, mono, double-struck, script, fraktur as Unicode letters; omit for plain), "
    "mood up to 3 words for the user ('neon night drive'). Pick songs you know the user plays (they "
    "said so, or ask them); a look should feel like the song: its era, its cover, its energy. "
    "Sanduhr checks the looks again and, unless the user lets Claude style songs directly, shows "
    "them as a suggestion to Save or Dismiss: pending_approval means the user decides, applied "
    "means they are saved (looks_saved), rejected comes with reasons. style_on says whether Style "
    "what's playing is on; when it is false, tell the user where to switch it on. A saved look "
    "replaces an older one for the same song. queued means Sanduhr did not answer: it is not "
    "running. This server never writes the saved looks and never reads what is playing.")

MOD_GUIDE = (
    "Propose a Claude Code mod you built for the user: Sanduhr shows its files and what Claude Code's "
    "validator says it can do, and the user decides. Works only while the user lets agents propose "
    "mods (Sanduhr, Mods & Config, New Mod, From Claude); otherwise the answer is rejected with reason "
    "switched_off. Pass name (lowercase letters, digits and hyphens, the same as plugin.json's name), "
    "version, a one-line summary for the user, and files: up to 24 of {path, text}, the mod's own "
    "files inline (a path relative to the mod's folder, such as .claude-plugin/plugin.json, "
    "hooks/hooks.json, hooks/register.tsx; .ts .tsx .js .mjs .json .md only; 64 KB each, 256 KB in "
    "all). .claude-plugin/plugin.json is required. Never a folder on disk: send the text. "
    "pending_review means the user has it; call get_mod_status with request_id to hear the decision. "
    "approved means it is kept in Sanduhr: no Claude Code folder loads it until the user turns it on "
    "there, which Sanduhr asks about separately. rejected comes with reasons. A new proposal under the "
    "same name replaces one still waiting. queued means Sanduhr did not answer: it is not running.")
MOD_STATUS_GUIDE = (
    "Where a mod you proposed with propose_mod stands: pending_review (the user hasn't decided), "
    "approved (kept in Sanduhr; on in no folder until the user turns it on), dismissed, replaced (a "
    "newer proposal under the same name took its place) or rejected with reasons. Pass the request_id "
    "propose_mod returned; it answers for propose_install and propose_config too (kind says which). "
    "Works only while the user lets agents propose mods.")

CATALOG_GUIDE = (
    "The mods the user keeps in Sanduhr (made in their sessions or proposed with propose_mod and "
    "kept), and where each is on: for every Claude Code folder by name (.claude, .claude-work), on, "
    "off or other_version. Nothing else the folders hold is listed. Use it before propose_install. "
    "Works only while the user lets agents propose mods.")
INSTALL_GUIDE = (
    "Ask the user to turn on a mod they keep in Sanduhr (see list_catalog) in one Claude Code folder, "
    "named as list_catalog names it (.claude-personal). Sanduhr shows the request; turning it on asks "
    "the user again and writes that folder's settings.json by receipt, so new sessions there load "
    "the mod. pending_review means the user has it; call get_mod_status with request_id for the "
    "decision (approved, dismissed). rejected comes with reasons. Works only while the user lets "
    "agents propose mods.")

CONFIG_GUIDE = (
    "Propose config for one of the user's Claude Code folders, named as list_catalog names it "
    "(.claude-personal): agents, skills, commands and output styles as files, settings keys, and MCP "
    "servers. Sanduhr opens it as an import the user reviews row by row: only what the folder lacks "
    "can be brought over, nothing it has is replaced, and Undo Import takes it back. Pass folder, a "
    "one-line summary, and any of: files, up to 24 of {path, text} relative to the folder "
    "(agents/<name>.md, commands/<name>.md, output-styles/<name>.md, skills/<name>/SKILL.md and its "
    "files, CLAUDE.md; 64 KB each, 256 KB in all); settings, an object of permissions, model, "
    "outputStyle, hooks, extraKnownMarketplaces, syncClaudeAiSkills, syncClaudeAiPlugins, "
    "disableClaudeAiConnectors or cleanupPeriodDays; mcp_servers, an object of name to its config, "
    "every env and headers value a ${NAME} reference. Never an env value, a token or a path of this "
    "Mac: a line that looks like a secret refuses the proposal. Works only while the user lets agents "
    "propose mods. pending_review means the user has it; get_mod_status with request_id gives the "
    "decision (approved when they imported any of it, dismissed). queued means Sanduhr did not answer.")

WIDGET_GUIDE = (
    "Make a widget for the user's Sanduhr Desk with them: a pixel-art companion sprite, a palette "
    "pack for the Desk ink, or an effects pack. Call when the user asks for a desk pet, a "
    "companion, a sprite, a palette or an effect preset. The pack is data only: never a PNG, "
    "never a font, never code. A widget theme goes through propose_theme instead. Pass kind, pack "
    "{id, name (1-40), description (1-200), version?, author?, license?} and the kind's files. "
    "Sanduhr namespaces the id my-<id>, writes pack.json and a LICENSE (CC0-1.0 by default), "
    "validates the whole pack with the catalog's own rules (strict), and refuses with status "
    "rejected and reasons before anything is sent. Trademark rule: no 'claude' or 'anthropic' "
    "anywhere and no 'opus', 'sonnet', 'haiku' or 'fable' as words, in any name, description, "
    "author, file name or JSON string; original art only, no studio or game characters. SPRITE: "
    "sprite = sprite.json, schema_version 2: frame_w and frame_h (8 to 32 for pixel sheets), "
    "scale 1-4 (nearest neighbour), fps 1-24, either sheet (one .json path) or stages (1-6 of {id "
    "kebab 2-20, name 1-24, min_growth 0 for the first then strictly increasing up to 1, sheet, "
    "frame_w, frame_h}; stage 0's size equals the top-level size; stages grow with the user's "
    "coding days, never tokens), animations (name to 1-64 frame indexes; required: walk, sit, "
    "nap, pop, cheer, worry, focus, sleep, celebrate), moods {content, focused, worried, "
    "exhausted, celebrate} and triggers {needs_you, job_passed, near_limit, idle} each naming an "
    "animation, roam {edges: subset of bottom, left, right; speed_px_s 5-120}. sheets = path to a "
    "pixel sheet: {palette: 1-16 '#rrggbb' colors, never #ffffff (use #f0f0f0), frame_w, frame_h "
    "(equal to the stage's), frames: 1-256 frames, each exactly frame_h strings of exactly "
    "frame_w characters, top row first; '.' is transparent and 0-9, a-f (lowercase) index the "
    "palette}. Frame i is frames[i]; every sheet needs a frame for the highest index any "
    "animation uses. Keep the character on transparency, readable at scale 2, and give walk two "
    "or more frames. PALETTE: palettes = 1-64 of {name: lowercase-kebab 2-24, unique; colors: 1-4 "
    "'#rrggbb' stops left to right; mood? up to 24 characters}. EFFECTS: effects = 1-64 of {name "
    "as for palettes, type glow|sweep|shimmer|pulse, intensity 0-1, period_ms integer 400-10000, "
    "color '#rrggbb' or 'ink'}. Sanduhr checks the pack again and previews it on the Desk (a "
    "sprite as the companion, a palette as the Desk ink) with a review bar: previewing means the "
    "user is looking at it; it installs only when they press Apply (applied, as a local widget "
    "made here, listed in Settings, Widgets; companion true when they made a sprite the "
    "companion), and Dismiss answers rejected with reason dismissed and writes nothing. 'Let "
    "Claude change the Desk directly' does not cover widgets: a new pack always waits for Apply. "
    "queued means Sanduhr did not answer: it is not running. Nothing is uploaded; sharing a pack "
    "is a pull request to the sanduhr-widgets catalog.")

# propose_sprite_motion (2.39.0): how a made-here sprite moves, mapped by Claude without ever seeing the art.
MOTION_GUIDE = (
    "Re-time a sprite the user made here (Settings, Widgets, New sprite, or one Claude made): which cells play "
    "for walk, sit, nap and the rest, how fast, how big, which mood or trigger plays what, and how it roams. "
    "You never see or supply the image: get_desk returns sprites, a list of {id, name, frame_w, frame_h, cells} "
    "for each sprite made here (cells is how many frames the sheet holds, numbered from 0, row by row). Call "
    "get_desk first and map the motion from those numbers and what the user tells you the cells show. Pass "
    "sprite_id (an id from that list; a catalog sprite is not listed and cannot be changed) and sprite.json "
    "fields only: animations (name to 1-64 cell indexes, each below cells; required: walk, sit, nap, pop, "
    "cheer, worry, focus, sleep, celebrate), moods {content, focused, worried, exhausted, celebrate} and "
    "triggers {needs_you, job_passed, near_limit, idle} each naming an animation, and optionally fps 1-24, "
    "scale 1-4 and roam {edges: subset of bottom, left, right; speed_px_s 5-120}; an optional field you leave "
    "out stays as it is. animations, moods and triggers replace the sprite's whole tables, so send them whole. "
    "Any other field (an image, pixels, a sheet, stages, files, a name) is refused with status rejected; the art "
    "never changes. Trademark rule as propose_widget. Sanduhr checks the fields against the cell count and "
    "refuses with status rejected and reasons before anything is sent; then it checks again and shows the user "
    "a review bar with Preview on the Desk and Apply: previewing means the user is looking at it; it changes the "
    "sprite only when they press Apply (applied; the patch version goes up), and Dismiss answers rejected with "
    "reason dismissed and changes nothing. queued means Sanduhr did not answer: it is not running. Nothing is "
    "uploaded.")

# get_desk and propose_desk (2.37.0): Windows' tool names and schemas, with the guide text cut to what the
# Mac Desk has (no wallpaper summary or direct-change switch).
DESIGN_GUIDE_READ = (
    "Read the user's Desk before designing it. The Desk is what Sanduhr draws on the Mac desktop: a clock, Claude "
    "usage, a handwritten message and other pieces, each placed at one of eight anchors (tl tc tr ml mr bl bc br) "
    "with a size, in a font and an ink, optionally on a soft plate. Returns design (the current look as a design: "
    "layout with every piece's anchor, size, hidden, monitor (\"main\", \"all\" or a display id) and tilt (the slant "
    "of its stack in degrees, 0 upright), and "
    "for claude, meters and telemetry its style (bar, slim, ring or ticks; limits.piece_style lists the pieces and "
    "the words), for claude and meters its source (combined, claude or codex; limits.piece_source lists the pieces and "
    "the words), weather.nickname (the name the weather piece shows instead of the place's, \"\" for the place's own), "
    "font, ink, plate, shadow, glow and glow_strength), pieces and anchors (the allowed words), monitors (each display: id, name, width, "
    "height, primary, left, top; the Desk places pieces per display), fonts (installed families, and the "
    "bundled handwriting fonts EsteFont Pro and EsteFont 26), shown (the pieces the Desk draws now), "
    "message_color and notch_text_color (hex colors, read-only: propose_desk does not change them), limits and "
    "sprites (each sprite made here: id, name, frame_w, frame_h and cells, never its image; propose_sprite_motion uses it) "
    "and designs (the saved designs: id, name, pinned and applied_at, newest first, never a design's contents; an empty "
    "list when none are saved), launcher (the user's Launcher: orientation and each button's kind, target, mac_target, image "
    "(a stored image name, which a design may reuse), label, glow, sprite, behavior, runs_away and catch) and sprite_packs "
    "(every installed sprite pack, the catalog's included: id and name; a button's sprite is one of these ids). "
    "The Mac Desk has no wallpaper summary or direct-change switch, so those "
    "keys are never here, and propose_desk cannot judge a hex ink against the wallpaper: choose an ink that reads on "
    "what the user has, or send the word auto. Call this before propose_desk and design from what it says. status no_data with reason "
    "missing means Sanduhr is not running or has not written the Desk state yet.")

DESIGN_GUIDE_PROPOSE = (
    "Propose a look for the user's Desk. The design is PARTIAL: send only the fields to change; everything absent "
    "stays as it is. Fields, all optional: name (up to 40 characters); note (one sentence for the user, up to 200); "
    "layout {piece: {anchor, size, hidden, monitor}}, where piece is a key from get_desk pieces, anchor is tl tc tr ml "
    "mr bl bc br, size is 0.6 to 1.6, hidden removes the piece (the companion piece draws the sprite the user chose "
    "in Settings, Widgets, and draws nothing until a sprite is installed), and monitor puts it on the \"main\" "
    "display (the default), on \"all\" displays or on one display by its id from get_desk monitors (a piece on a "
    "display that is unplugged shows on the main one meanwhile; the companion is one sprite that roams the display "
    "it is on, so \"all\" draws it on the main display only); "
    "tilt in a layout piece slants the piece's whole stack from -20 to 20 degrees (negative rises to the right, "
    "positive falls; 0 upright), so a left stack at -18 and a right stack at 18 read as two faces of a fold; pieces "
    "at one anchor of one display share one slant, so give them the same tilt; "
    "style in a layout piece, only on claude, meters and telemetry, is how its numbers draw so a stack fits its column: bar "
    "(the default, a full-width bar with its label above), slim (label and value on one line over a thin bar, about "
    "half the height; claude becomes a compact two-row line), ring (small arc gauges with the value inside, side by "
    "side in a row), ticks (ten segmented cells, the OLED-friendly one); a Claude limit keeps its pace mark in every "
    "style; source in a layout piece, only on claude and meters, is which agent the piece shows once the user has "
    "turned Codex on: combined (the default, every source that is on in one two-tone bar), claude or codex (that "
    "source's own limits); a design that names no source leaves each piece's own, and with only Claude on every "
    "piece draws as it always has; font (a family from get_desk fonts.installed or the bundled EsteFont Pro or EsteFont 26, or {family, "
    "link} with an https link to get a font the user lacks: Sanduhr never downloads it, the review shows the link "
    "and Apply waits for the font, status needs_font); ink (one of the words auto, light, dark or theme, one "
    "#rrggbb, or a list of 2 to 4 #rrggbb for a left-to-right gradient; light is white, dark is a near-black, "
    "theme is the widget theme's text color, auto is dark on a bright wallpaper and light on a dark one; the "
    "app turns the word into a color when the user previews and applies, and a dark ink gets a dark blue message color); plate and shadow (true or false; the plate is a soft panel behind each stack of "
    "pieces); glow (false is off, true is on at the strength already set, a number from 0.2 to 1.0 is on at that "
    "strength: a neon glow in the ink's own colors, so a gradient glows as its gradient; the glow and the shadow are "
    "one or the other, so glow on with shadow: true in one design is refused, and turning the glow on turns the "
    "shadow off); weather {nickname} (up to 24 characters, shown on the Desk's weather piece instead of the place's "
    "name, \"\" for the place's own name; the city and the unit stay the user's to choose in Settings, Weather). "
    "launcher {orientation: row|column, buttons: up to 8 of {kind: app|link, target, mac_target, image, label, glow, sprite, behavior, runs_away, catch}} "
    "replaces the user's whole Launcher: an app button names its Mac app by mac_target (a bundle id such as com.apple.Notes; "
    "target is a Windows app id and may ride along so one design serves both machines), a link button has an https target; "
    "image must be a stored image name from get_desk launcher, or null (Claude cannot supply a new image); label is up to 24 "
    "characters and glow a #rrggbb color; sprite is an id from get_desk sprite_packs, and behavior (still, alive or active), "
    "runs_away (true) and catch (1 to 5, only with runs_away) need a sprite. The review lists an app button this Mac lacks as "
    "Not installed on this Mac; it draws dimmed and is never a refusal. Place the launcher piece with layout.launcher. "
    "The Mac refuses, with a reason and nothing written, what only Windows has: "
    "the glow piece, the messages, looks and theme fields (send message lines with propose_desk_messages, song "
    "looks with propose_now_playing_looks and a widget theme with propose_theme). The server checks before anything is sent: every field's shape and range, the tilt of "
    "each stack, the style words and that a monitor id is a display connected now. status rejected comes with reasons, each {field, message}: fix those fields "
    "and call again; nothing was written. Otherwise Sanduhr draws the design live on the desktop with a bar on "
    "Settings, Desk where the user chooses Apply or Dismiss: previewing means the user is reviewing it now (do not "
    "send the same look again), applied means it is in place (their previous look is saved), needs_font lists the "
    "fonts (family, link) the user must install first, queued means Sanduhr did not answer and will show it when "
    "it starts. A whole design always waits for the user's Apply: the switch that lets Claude change Desk messages "
    "directly does not cover it. This server never changes the Desk itself.")

READ_ONLY ={"readOnlyHint": True, "destructiveHint": False, "openWorldHint": False}
NO_ARGS = {"type": "object", "properties": {}, "additionalProperties": False}
TOOLS = [
    {
        "name": "get_usage",
        "description": (
            "Check Claude subscription quota headroom (the Sanduhr widget's live snapshot of "
            "claude.ai usage, plus local Claude Code burn since that snapshot when the account "
            "shares its activity). Call BEFORE spawning subagents, launching long autonomous runs, "
            "or choosing a bigger model for a large job. Reflects the account this session's Claude "
            "Code folder is linked to in Sanduhr (scope seat_account); in a folder no account is "
            "linked to, the Sanduhr widget's ACTIVE account (scope active_account_only), which may "
            "not be the account this session bills to - confirm with the user if they run multiple "
            "accounts. Answers only when the user shares that account with "
            "Claude in Sanduhr. A stale, no_data or not_shared result means unknown headroom - "
            "never assume budget. When the user has Codex switched on in Sanduhr, a separate "
            "`codex` block carries Codex's own 5-hour and weekly limits in the same tier shape "
            "(as_of, stale, plan); it is independent of Claude's status and absent when Codex "
            "has no reading."),
        "inputSchema": NO_ARGS,
        "annotations": READ_ONLY,
    },
    {
        "name": "get_local_burn_by_project",
        "description": (
            "Attribute recent local Claude Code token burn to projects: which project ate the "
            "tokens, keyed per shared account (its account_ref). Attribution only - token counts "
            "are a proxy (input+output, cache excluded) and are NOT convertible to quota "
            "percentages; use get_usage for headroom. Scoped to the accounts the user shares "
            "activity for in Sanduhr; every response names the accounts it covered. Project "
            "names follow each account's choice: Hidden returns a short code per project. "
            "When the user has also switched on 'Let Claude read Codex's (or Antigravity's) "
            "project totals' in Sanduhr, an `agents` list carries that agent's total and "
            "projects over whole local days from `agents_from` (read from Sanduhr's record, "
            "so as fresh as its last ingest); an agent without that consent is never read "
            "and `agents` is absent."),
        "inputSchema": {
            "type": "object",
            "properties": {
                "window_days": {"type": "integer", "enum": [1, 7, 30],
                                "description": "Lookback window. Default 7."},
                "full_paths": {"type": "boolean",
                               "description": "Return full project paths instead of basenames, for accounts whose project names are set to Full paths. Default false."},
            },
            "additionalProperties": False,
        },
        "annotations": READ_ONLY,
    },
    {
        "name": "get_model_usage",
        "description": (
            "Which models are burning the budget: per-model local Claude Code token totals over "
            "a window, joined with each model's weekly meter utilization from the live snapshot. "
            "Use when choosing between models for a big job - a model whose per-model weekly "
            "meter is hot is the one to avoid. Token counts are a proxy (input+output, cache "
            "excluded), never convertible to quota %. Scoped to the accounts the user shares "
            "activity for in Sanduhr."),
        "inputSchema": {
            "type": "object",
            "properties": {
                "window_days": {"type": "integer", "enum": [1, 7, 30],
                                "description": "Lookback window. Default 7."},
            },
            "additionalProperties": False,
        },
        "annotations": READ_ONLY,
    },
    {
        "name": "get_usage_history",
        "description": (
            "Daily local Claude Code usage history from Sanduhr's durable record (survives Claude "
            "Code's ~30-day log cleanup): tokens per day with sent/received split, window totals, "
            "top projects; plus each shared account's daily meter peaks from Sanduhr's meter "
            "history. Trend and attribution data, not quota - use get_usage for headroom. Days "
            "without a record are omitted, never fabricated as zero. Scoped to the accounts the "
            "user shares in Sanduhr (the record needs Meters and activity and Keep a record)."),
        "inputSchema": {
            "type": "object",
            "properties": {
                "window_days": {"type": "integer", "enum": [7, 30, 90],
                                "description": "Lookback window in days. Default 30."},
            },
            "additionalProperties": False,
        },
        "annotations": READ_ONLY,
    },
    {
        "name": "ping",
        "description": (
            "Health check and verify anchor: server version, snapshot presence and age, what the "
            "user shares with Claude in Sanduhr (counts only), and the tools on this Mac. Call "
            "this first when get_usage returns no_data or not_shared, to distinguish "
            "server-broken from data-absent from not-shared."),
        "inputSchema": NO_ARGS,
        "annotations": READ_ONLY,
    },
    {
        "name": "get_desk_messages",
        "description": DESK_GUIDE_READ,
        "inputSchema": NO_ARGS,
        "annotations": READ_ONLY,
    },
    {
        "name": "propose_desk_messages",
        "description": DESK_GUIDE_PROPOSE,
        "inputSchema": {
            "type": "object",
            "properties": {
                "lines": {"type": "array", "items": {"type": "string", "maxLength": 120},
                          "minItems": 1, "maxItems": 60,
                          "description": "The lines, exactly as they would sit in messages.txt (prefix first, then effects, then the text)."},
                "mode": {"type": "string", "enum": ["add", "replace"],
                         "description": "add appends the lines (lines already in the list are skipped); replace swaps the whole list for them (the comment block at the top of the file stays). Default add."},
                "note": {"type": "string", "maxLength": 300,
                         "description": "One short sentence for the user on why these lines (shown beside the suggestion)."},
            },
            "required": ["lines"],
            "additionalProperties": False,
        },
        "annotations": {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": False,
                        "openWorldHint": False},
    },
    {
        "name": "propose_theme",
        "description": THEME_GUIDE,
        "inputSchema": {
            "type": "object",
            "properties": {
                "theme": {"type": "object",
                          "description": "The theme JSON: name, the fourteen #rrggbb colors, optional description and dials (docs/themes/template.json)."},
                "save_as": {"type": "string", "pattern": "^[a-z0-9][a-z0-9-]{0,39}$",
                            "description": "File key under the themes folder. Default: the name, slugged."},
                "apply": {"type": "boolean", "description": "Apply after saving. Default true."},
            },
            "required": ["theme"],
            "additionalProperties": False,
        },
        "annotations": {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": False,
                        "openWorldHint": False},
    },
    {
        "name": "watch_start",
        "description": WATCH_GUIDE_START,
        "inputSchema": {
            "type": "object",
            "properties": {
                "title": {"type": "string", "maxLength": 80, "description": "What is being watched, one line (\"PR 140 CI: combine statuslines\")."},
                "short": {"type": "string", "maxLength": 12, "description": "The notch's resting name, up to 12 characters: \"PR 140\", \"v2.8.0\", \"deploy\". Pass one; without it Sanduhr derives one from the title."},
                "link": {"type": "string", "maxLength": 2048, "description": "An https link a click opens (the run's page)."},
                "total": {"type": "integer", "minimum": 1, "maximum": 1000000, "description": "How many steps there are, for done/total."},
                "work": {"type": "boolean", "description": "Work for the user's employer: hidden in demo mode. Default false."},
            },
            "required": ["title"],
            "additionalProperties": False,
        },
        "annotations": WATCH_ANNOTATIONS,
    },
    {
        "name": "watch_update",
        "description": WATCH_GUIDE_UPDATE,
        "inputSchema": {
            "type": "object",
            "properties": {
                "id": WATCH_ID_SCHEMA,
                "done": {"type": "integer", "minimum": 0, "maximum": 1000000, "description": "How many are done."},
                "note": WATCH_NOTE_SCHEMA,
                "state": {"type": "string", "enum": ["running", "waiting"], "description": "waiting: on the user."},
            },
            "required": ["id"],
            "additionalProperties": False,
        },
        "annotations": WATCH_ANNOTATIONS,
    },
    {
        "name": "watch_end",
        "description": WATCH_GUIDE_END,
        "inputSchema": {
            "type": "object",
            "properties": {
                "id": WATCH_ID_SCHEMA,
                "result": {"type": "string", "enum": ["passed", "failed"]},
                "note": WATCH_NOTE_SCHEMA,
            },
            "required": ["id", "result"],
            "additionalProperties": False,
        },
        "annotations": WATCH_ANNOTATIONS,
    },
    {
        "name": "propose_now_playing_looks",
        "description": LOOKS_GUIDE,
        "inputSchema": {
            "type": "object",
            "properties": {
                "looks": {
                    "type": "array", "minItems": 1, "maxItems": 50,
                    "items": {
                        "type": "object",
                        "properties": {
                            "artist": {"type": "string", "maxLength": 100},
                            "title": {"type": "string", "maxLength": 200},
                            "colors": {"type": "array", "minItems": 2, "maxItems": 4,
                                       "items": {"type": "string", "pattern": "^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$"},
                                       "description": "2 to 4 hex colors, left to right, each 3:1 or better on black."},
                            "font": {"type": "string",
                                     "enum": ["bold", "italic", "bold-italic", "sans", "mono", "double-struck",
                                              "script", "fraktur", "small-caps"]},
                            "mood": {"type": "string", "maxLength": 40, "description": "Up to 3 words."},
                        },
                        "required": ["artist", "title", "colors"],
                        "additionalProperties": False,
                    },
                    "description": "One look per song.",
                },
            },
            "required": ["looks"],
            "additionalProperties": False,
        },
        "annotations": {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": True,
                        "openWorldHint": False},
    },
]
TOOLS += [
    {
        "name": "propose_mod",
        "description": MOD_GUIDE,
        "inputSchema": {
            "type": "object",
            "properties": {
                "name": {"type": "string", "pattern": "^[a-z0-9][a-z0-9-]{0,39}$"},
                "version": {"type": "string", "maxLength": 40},
                "summary": {"type": "string", "maxLength": 200, "description": "One line for the user: what it draws or does."},
                "files": {
                    "type": "array", "minItems": 1, "maxItems": 24,
                    "items": {
                        "type": "object",
                        "properties": {
                            "path": {"type": "string", "maxLength": 200},
                            "text": {"type": "string"},
                        },
                        "required": ["path", "text"],
                        "additionalProperties": False,
                    },
                },
            },
            "required": ["name", "summary", "files"],
            "additionalProperties": False,
        },
        "annotations": {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": False,
                        "openWorldHint": False},
    },
    {
        "name": "list_catalog",
        "description": CATALOG_GUIDE,
        "inputSchema": NO_ARGS,
        "annotations": READ_ONLY,
    },
    {
        "name": "propose_install",
        "description": INSTALL_GUIDE,
        "inputSchema": {
            "type": "object",
            "properties": {
                "name": {"type": "string", "pattern": "^[a-z0-9][a-z0-9-]{0,39}$"},
                "folder": {"type": "string", "pattern": "^\\.claude(-[A-Za-z0-9._-]{1,40})?$"},
            },
            "required": ["name", "folder"],
            "additionalProperties": False,
        },
        "annotations": {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": True,
                        "openWorldHint": False},
    },
    {
        "name": "get_mod_status",
        "description": MOD_STATUS_GUIDE,
        "inputSchema": {
            "type": "object",
            "properties": {"request_id": {"type": "string", "pattern": "^[0-9a-f]{32}$"}},
            "required": ["request_id"],
            "additionalProperties": False,
        },
        "annotations": READ_ONLY,
    },
]
TOOLS += [
    {
        "name": "propose_config",
        "description": CONFIG_GUIDE,
        "inputSchema": {
            "type": "object",
            "properties": {
                "folder": {"type": "string", "pattern": "^\\.claude(-[A-Za-z0-9._-]{1,40})?$"},
                "summary": {"type": "string", "maxLength": 200, "description": "One line for the user: what it adds."},
                "files": {
                    "type": "array", "maxItems": 24,
                    "items": {
                        "type": "object",
                        "properties": {"path": {"type": "string", "maxLength": 200}, "text": {"type": "string"}},
                        "required": ["path", "text"],
                        "additionalProperties": False,
                    },
                },
                "settings": {"type": "object"},
                "mcp_servers": {"type": "object"},
            },
            "required": ["folder", "summary"],
            "additionalProperties": False,
        },
        "annotations": {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": False,
                        "openWorldHint": False},
    },
]
TOOLS += [
    {
        "name": "propose_widget",
        "description": WIDGET_GUIDE,
        "inputSchema": {
            "type": "object",
            "properties": {
                "kind": {"type": "string", "enum": ["sprite", "palette", "effects"],
                         "description": "What the pack is. A widget theme goes through propose_theme instead; fonts are never proposed."},
                "pack": {
                    "type": "object",
                    "description": "pack.json's own fields. Sanduhr writes files, kind, schema_version and sanduhr_min, and the LICENSE text.",
                    "properties": {
                        "id": {"type": "string", "pattern": "^[a-z][a-z0-9]*(-[a-z0-9]+)*$",
                               "description": "Lowercase kebab-case; Sanduhr prefixes my- (3 to 40 characters with it)."},
                        "name": {"type": "string", "minLength": 1, "maxLength": 40},
                        "description": {"type": "string", "minLength": 1, "maxLength": 200},
                        "version": {"type": "string", "description": "MAJOR.MINOR.PATCH, default 1.0.0."},
                        "author": {"type": "string", "maxLength": 80, "description": "Default: Made here. Never a brand or model name."},
                        "license": {"type": "string", "enum": ["CC0-1.0", "CC-BY-4.0", "MIT", "Apache-2.0", "BSD-3-Clause", "ISC"],
                                    "description": "Default CC0-1.0. Sanduhr writes the matching LICENSE."},
                    },
                    "required": ["id", "name", "description"],
                    "additionalProperties": False,
                },
                "sprite": {"type": "object",
                           "description": "kind sprite: sprite.json (schema_version 2): frame_w, frame_h, scale, fps, sheet or stages, animations, moods, triggers, roam. Every sheet path ends .json and is a key of sheets."},
                "sheets": {"type": "object",
                           "description": "kind sprite: pixel sheets, path (such as sheet.json or sprites/egg.json) to {palette, frame_w, frame_h, frames}."},
                "palettes": {"description": "kind palette: palettes.json, {schema_version: 1, palettes: [...]} or the list alone."},
                "effects": {"description": "kind effects: effects.json, {schema_version: 1, effects: [...]} or the list alone."},
                "note": {"type": "string", "maxLength": 200,
                         "description": "One short sentence for the user on what you made and why (shown on the review bar)."},
            },
            "required": ["kind", "pack"],
            "additionalProperties": False,
        },
        "annotations": {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": False,
                        "openWorldHint": False},
    },
]
TOOLS += [
    {
        "name": "get_desk",
        "description": DESIGN_GUIDE_READ,
        "inputSchema": NO_ARGS,
        "annotations": READ_ONLY,
    },
    {
        "name": "propose_desk",
        "description": DESIGN_GUIDE_PROPOSE,
        "inputSchema": {
            "type": "object",
            "properties": {
                "design": {
                    "type": "object",
                    "description": "A partial Desk design: only the fields to change. See the tool description for each field.",
                    "properties": {
                        "name": {"type": "string", "maxLength": 40},
                        "note": {"type": "string", "maxLength": 200},
                        "layout": {"type": "object",
                                   "description": "Piece key (from get_desk pieces) to {anchor: tl|tc|tr|ml|mr|bl|bc|br, size: 0.6-1.6, hidden: boolean, monitor: main|all|a display id from get_desk monitors, tilt: -20 to 20 degrees, the slant of the piece's whole stack, style: bar|slim|ring|ticks, only on claude, meters and telemetry, source: combined|claude|codex, only on claude and meters}."},
                        "weather": {"type": "object",
                                    "description": "{nickname: up to 24 characters}: the name the weather piece shows instead of the place's own; \"\" goes back to the place's name. Local only; the forecast keeps the city's coordinates.",
                                    "properties": {"nickname": {"type": "string", "maxLength": 24}},
                                    "additionalProperties": False},
                        "font": {"description": "A font family name, or {family, link} with an https link to get a font the user lacks."},
                        "ink": {"description": "One of the words auto, light, dark or theme, one #rrggbb color, or a list of 2 to 4 #rrggbb colors (gradient). A word is turned into a color when the user previews and applies the design."},
                        "plate": {"type": "boolean"},
                        "shadow": {"type": "boolean"},
                        "glow": {"type": ["boolean", "number"], "minimum": 0.2, "maximum": 1.0,
                                 "description": "The neon glow on the Desk's ink: false is off, true is on at the strength already set, a number from 0.2 to 1.0 is on at that strength. A glow in the ink's own colors, so a gradient glows as its gradient. Not with shadow: true in the same design: send one of them (turning the glow on turns the shadow off)."},
                        "launcher": {"type": "object",
                                     "description": "{orientation: row|column, buttons: up to 8 of {kind: app|link, target, mac_target (a bundle id, for an app), image (a stored image name from get_desk, or null), label (24 characters), glow (#rrggbb), sprite (an id from get_desk sprite_packs), behavior: still|alive|active, runs_away: true, catch: 1-5}}. Replaces the whole Launcher. behavior, runs_away and catch need a sprite; catch needs runs_away."},
                        "messages": {"type": "object", "description": "Not part of a Mac design: refused here with a reason (use propose_desk_messages)."},
                        "looks": {"type": "array", "description": "Not part of a Mac design: refused here with a reason (use propose_now_playing_looks)."},
                        "theme": {"type": "object", "description": "Not part of a Mac design: refused here with a reason (use propose_theme)."},
                    },
                    "additionalProperties": False,
                },
                "name": {"type": "string", "maxLength": 40, "description": "The design's name (overrides design.name)."},
                "note": {"type": "string", "maxLength": 200,
                         "description": "One short sentence for the user on why this look (shown in the review bar; overrides design.note)."},
            },
            "required": ["design"],
            "additionalProperties": False,
        },
        "annotations": {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": False,
                        "openWorldHint": False},
    },
]
TOOLS += [
    {
        "name": "propose_sprite_motion",
        "description": MOTION_GUIDE,
        "inputSchema": {
            "type": "object",
            "properties": {
                "sprite_id": {"type": "string", "description": "A made-here sprite's id from get_desk sprites (my-...)."},
                "animations": {"type": "object",
                               "description": "Animation name to 1-64 cell indexes (0 to cells - 1). walk, sit, nap, pop, cheer, worry, focus, sleep and celebrate are required."},
                "moods": {"type": "object", "description": "{content, focused, worried, exhausted, celebrate}, each an animation name."},
                "triggers": {"type": "object", "description": "{needs_you, job_passed, near_limit, idle}, each an animation name."},
                "fps": {"type": "integer", "minimum": 1, "maximum": 24, "description": "Frames per second. Left out: unchanged."},
                "scale": {"type": "integer", "minimum": 1, "maximum": 4, "description": "Nearest-neighbour scale. Left out: unchanged."},
                "roam": {"type": "object", "description": "{edges: subset of bottom, left, right; speed_px_s 5-120}. Left out: unchanged."},
                "note": {"type": "string", "maxLength": 200,
                         "description": "One short sentence for the user on what you changed and why (shown on the review bar)."},
            },
            "required": ["sprite_id", "animations", "moods", "triggers"],
            "additionalProperties": False,
        },
        "annotations": {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": False,
                        "openWorldHint": False},
    },
]
TOOL_NAMES = [t["name"] for t in TOOLS]
# The Desk messages handoff (item 54). The app mirrors these names (DeskMessageHandoff); a test on
# each side pins them.
DESK_REQUEST_FILE = "desk-messages-request.json"
DESK_RESULT_FILE = "desk-messages-result.json"
DESK_STATE_FILE = "desk-messages-state.json"
DESK_MAX_LINES = 60
DESK_MAX_LINE_CHARS = 120
DESK_MAX_NOTE_CHARS = 300
DESK_MAX_FILE_BYTES = 256 * 1024
DESK_WAIT_SECONDS = 10.0
DESK_POLL_SECONDS = 0.25
TOOLS_NOT_ON_MAC = {
    "publish_usage": "dropped on Mac: nothing leaves this Mac",
}
# The theme handoff (item 55): the Windows propose_theme's file names, mirrored by the app
# (ThemeProposal); a test on each side pins them.
THEME_REQUEST_FILE = "theme-request.json"
THEME_RESULT_FILE = "theme-result.json"
THEME_WAIT_SECONDS = 10.0
THEME_MAX_BYTES = 16 * 1024
# The widget's compiled-in themes (ThemeRegistry.builtIn): a proposal never takes their key.
BUILT_IN_THEME_IDS = ["obsidian", "aurora", "ember", "mint", "626-labs", "matrix", "blueprint", "match-desk"]
# The now playing looks handoff (item 65c). The app mirrors these names and limits
# (NowPlayingLookProposal); a test on each side pins them.
LOOKS_REQUEST_FILE = "now-playing-looks-request.json"
LOOKS_RESULT_FILE = "now-playing-looks-result.json"
LOOKS_FILE = "now-playing-looks.json"
LOOKS_MAX = 50
LOOKS_MAX_ARTIST = 100
LOOKS_MAX_TITLE = 200
LOOKS_MAX_MOOD_WORDS = 3
LOOKS_MAX_MOOD_CHARS = 40
LOOKS_MIN_CONTRAST_ON_BLACK = 3.0
LOOKS_FIELDS = ("artist", "title", "colors", "font", "mood")
LOOKS_WAIT_SECONDS = 10.0
# The widget handoff (2.36.0, propose_widget): Windows' WidgetProposal file names and cap, mirrored by the
# app (WidgetProposal); a test on each side pins them.
WIDGET_REQUEST_FILE = "widget-request.json"
WIDGET_RESULT_FILE = "widget-result.json"
WIDGET_MAX_BYTES = 4 * 1024 * 1024
WIDGET_WAIT_SECONDS = 10.0
# The sprite motion handoff (2.39.0, propose_sprite_motion). The app mirrors these names and limits
# (SpriteMotionProposal); a test on each side pins them.
MOTION_REQUEST_FILE = "sprite-motion-request.json"
MOTION_RESULT_FILE = "sprite-motion-result.json"
MOTION_MAX_BYTES = 256 * 1024
MOTION_WAIT_SECONDS = 10.0
# The Desk design handoff (2.37.0, get_desk and propose_desk). The app mirrors these names and limits
# (DeskDesign, DeskDesignHandoff, DeskStateExport); a test on each side pins them.
DESIGN_REQUEST_FILE = "desk-request.json"
DESIGN_RESULT_FILE = "desk-result.json"
DESIGN_STATE_FILE = "desk-state.json"
DESIGN_MAX_JSON_BYTES = 128 * 1024
DESIGN_MAX_STATE_BYTES = 1024 * 1024
DESIGN_WAIT_SECONDS = 10.0
# The watchers handoff (item 66). The app mirrors these names (WatcherStore); a test on each side
# pins them.
WATCH_SWITCH_FILE = "watchers.json"
WATCH_REQUEST_PREFIX = "watch-request-"
WATCH_MAX_TITLE = 80
WATCH_MAX_SHORT = 12
WATCH_MAX_NOTE = 140
WATCH_MAX_LINK = 2048
WATCH_MAX_TOTAL = 1000000
WATCH_ID_RE = re.compile(r"^w[0-9a-f]{12}$")
# The mod proposals handoff (item 75, slice G). The app mirrors these names and limits
# (ModProposal); a test on each side pins them.
MOD_SWITCH_FILE = "mods-agents.json"
MOD_REQUEST_FILE = "mod-request.json"
MOD_RESULT_FILE = "mod-result.json"
MOD_STATUS_FILE = "mod-proposals.json"
MOD_MAX_FILES = 24
MOD_MAX_FILE_BYTES = 64 * 1024
MOD_MAX_BYTES = 256 * 1024
MOD_MAX_SUMMARY = 200
MOD_MAX_VERSION = 40
MOD_MAX_PATH = 200
MOD_EXTENSIONS = (".ts", ".tsx", ".js", ".mjs", ".json", ".md")
MOD_RESERVED = ("sanduhr-meters",)
MOD_NAME_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,39}$")
MOD_PATH_RE = re.compile(r"^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*$")
MOD_ID_RE = re.compile(r"^[0-9a-f]{32}$")
MOD_WAIT_SECONDS = 10.0
MOD_CATALOG_FILE = "mods-catalog.json"
MOD_INSTALL_REQUEST_FILE = "mod-install-request.json"
MOD_INSTALL_RESULT_FILE = "mod-install-result.json"
MOD_FOLDER_RE = re.compile(r"^\.claude(-[A-Za-z0-9._-]{1,40})?$")
MOD_STATES = ("on", "off", "other_version")
# propose_config (item 76, slice K). The app mirrors these (ConfigProposal); a test on each side pins them.
CONFIG_REQUEST_FILE = "config-request.json"
CONFIG_RESULT_FILE = "config-result.json"
CONFIG_SETTINGS_KEYS = ("permissions", "model", "outputStyle", "hooks", "extraKnownMarketplaces",
                        "syncClaudeAiSkills", "syncClaudeAiPlugins", "disableClaudeAiConnectors", "cleanupPeriodDays")
CONFIG_MAX_SETTINGS_BYTES = 64 * 1024
CONFIG_MAX_SERVERS = 16
CONFIG_SERVER_RE = re.compile(r"^[A-Za-z0-9_-]{1,64}$")
CONFIG_REF_RE = re.compile(r"^\$\{[A-Za-z_][A-Za-z0-9_]{0,127}\}$")
CONFIG_FILE_RE = re.compile(r"^(CLAUDE\.md|(agents|commands|output-styles)/[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*\.md|"
                            r"skills/[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)+)$")


class Paths:
    """Where the server reads. SANDUHR_SUPPORT_DIR (tests, a test folder) moves everything;
    SANDUHR_SNAPSHOT moves the snapshot alone, as before, and skips the seat lookup (item 74)."""

    def __init__(self, support_dir=None, snapshot=None, desk_dir=None):
        self.support_dir = support_dir or os.environ.get("SANDUHR_SUPPORT_DIR") or os.path.expanduser(
            "~/Library/Application Support/Sanduhr")
        named = snapshot or os.environ.get("SANDUHR_SNAPSHOT")
        self.snapshot_named = bool(named)
        self.snapshot = named or os.path.join(self.support_dir, "snapshot.json")
        # Codex's snapshot sits beside the Claude one, a named snapshot's folder included.
        self.codex_snapshot = os.path.join(
            os.path.dirname(os.path.abspath(named)) if named else self.support_dir, "snapshot.codex.json")
        self.access = os.path.join(self.support_dir, "mcp-access.json")
        self.vault = os.path.join(self.support_dir, "vault")
        # Desk's folder sits beside Sanduhr's (Application Support/Desk), so a test folder moves
        # it too and a test never reaches the real messages.txt.
        self.desk_dir = desk_dir or os.path.join(os.path.dirname(os.path.abspath(self.support_dir)), "Desk")
        self.messages = os.path.join(self.desk_dir, "messages.txt")
        self.desk_state = os.path.join(self.support_dir, DESK_STATE_FILE)
        self.desk_request = os.path.join(self.support_dir, DESK_REQUEST_FILE)
        self.desk_result = os.path.join(self.support_dir, DESK_RESULT_FILE)
        self.theme_request = os.path.join(self.support_dir, THEME_REQUEST_FILE)
        self.theme_result = os.path.join(self.support_dir, THEME_RESULT_FILE)
        self.watch_switch = os.path.join(self.support_dir, WATCH_SWITCH_FILE)
        self.looks_request = os.path.join(self.support_dir, LOOKS_REQUEST_FILE)
        self.looks_result = os.path.join(self.support_dir, LOOKS_RESULT_FILE)
        self.mod_switch = os.path.join(self.support_dir, MOD_SWITCH_FILE)
        self.mod_request = os.path.join(self.support_dir, MOD_REQUEST_FILE)
        self.mod_result = os.path.join(self.support_dir, MOD_RESULT_FILE)
        self.mod_status = os.path.join(self.support_dir, MOD_STATUS_FILE)
        self.mod_catalog = os.path.join(self.support_dir, MOD_CATALOG_FILE)
        self.mod_install_request = os.path.join(self.support_dir, MOD_INSTALL_REQUEST_FILE)
        self.mod_install_result = os.path.join(self.support_dir, MOD_INSTALL_RESULT_FILE)
        self.config_request = os.path.join(self.support_dir, CONFIG_REQUEST_FILE)
        self.config_result = os.path.join(self.support_dir, CONFIG_RESULT_FILE)
        self.widget_request = os.path.join(self.support_dir, WIDGET_REQUEST_FILE)
        self.widget_result = os.path.join(self.support_dir, WIDGET_RESULT_FILE)
        self.motion_request = os.path.join(self.support_dir, MOTION_REQUEST_FILE)
        self.motion_result = os.path.join(self.support_dir, MOTION_RESULT_FILE)
        self.design_request = os.path.join(self.support_dir, DESIGN_REQUEST_FILE)
        self.design_result = os.path.join(self.support_dir, DESIGN_RESULT_FILE)
        self.design_state = os.path.join(self.support_dir, DESIGN_STATE_FILE)

    def history_file(self, name):
        return os.path.join(self.support_dir, name)


# -- time and numbers ------------------------------------------------------------------------

def parse(ts):
    if not ts or not isinstance(ts, str):
        return None
    try:
        s = ts.strip().replace("Z", "+00:00").replace("z", "+00:00")
        if "." in s:
            head, rest = s.split(".", 1)
            i = 0
            while i < len(rest) and rest[i].isdigit():
                i += 1
            s = head + "." + (rest[:i] + "000000")[:6] + rest[i:]
        d = datetime.fromisoformat(s)
        return d if d.tzinfo else d.replace(tzinfo=timezone.utc)
    except ValueError:
        return None


def iso_o(t):
    """.NET's round-trip "o" format for a UTC instant: seven fraction digits, +00:00."""
    t = t.astimezone(timezone.utc)
    return t.strftime("%Y-%m-%dT%H:%M:%S.") + "%06d0+00:00" % t.microsecond


def to_int(v):
    if isinstance(v, bool) or v is None:
        return None
    if isinstance(v, (int, float)):
        return int(v)
    return None


def number(v):
    """A token count as Windows reads it: integers as is, fractions truncated, else 0."""
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        return 0
    if isinstance(v, float) and (v != v or abs(v) >= 9.2e18):
        return 0
    return int(v)


def local_date(t):
    return t.astimezone().date()


def no_data(reason, remedy):
    return {"status": "no_data", "reason": reason, "remedy": remedy}


# -- the access file ------------------------------------------------------------------------

REF_RE = re.compile(r"^[0-9a-f]{8}$")
VAULT_ID_RE = re.compile(r"^[0-9a-f]{16}$")
HISTORY_RE = re.compile(r"^history\.[^/\\\x00]+\.json$")
# The agents whose Vault roots (`vault/<name>`) Claude may read when the access file's `agents` object
# switches them on (item 13). These fixed names are the only Vault root names that are not a 16-digit
# hex vault id; nothing else may bypass VAULT_ID_RE.
AGENT_ROOTS = ("codex", "antigravity")


class Account:
    __slots__ = ("ref", "active", "share", "history_file", "names", "vault_id", "live_folder")

    def __init__(self, ref, active, share, history_file, names, vault_id, live_folder):
        self.ref = ref
        self.active = active
        self.share = share
        self.history_file = history_file
        self.names = names
        self.vault_id = vault_id
        self.live_folder = live_folder


def _clean_folder(v):
    if not isinstance(v, str) or not v or "\x00" in v or not v.startswith("/"):
        return None
    if os.path.normpath(v) != v.rstrip("/") or "/../" in v + "/":
        return None
    return v.rstrip("/") or None


def read_access(paths):
    """('ok'|'missing'|'unreadable'|'schema_unsupported', [Account]). Anything but 'ok' shares
    nothing. Entries that don't validate are dropped one by one; the first entry for an
    account_ref wins."""
    try:
        with open(paths.access, encoding="utf-8") as f:
            raw = f.read()
    except FileNotFoundError:
        return "missing", []
    except (OSError, UnicodeDecodeError):
        return "unreadable", []
    try:
        doc = json.loads(raw)
    except ValueError:
        return "unreadable", []
    if not isinstance(doc, dict):
        return "unreadable", []
    schema = doc.get("schema_version")
    if isinstance(schema, bool) or not isinstance(schema, int):
        return "unreadable", []
    if schema != ACCESS_SCHEMA_VERSION:
        return "schema_unsupported", []
    rows = doc.get("accounts")
    if not isinstance(rows, list):
        return "unreadable", []
    out, seen = [], set()
    for row in rows:
        if not isinstance(row, dict):
            continue
        ref, share = row.get("account_ref"), row.get("share")
        if not isinstance(ref, str) or not REF_RE.match(ref) or ref in seen:
            continue
        if share not in ("meters", "activity"):
            continue
        hist = row.get("history_file")
        hist = hist if isinstance(hist, str) and HISTORY_RE.match(hist) else None
        names = vault_id = folder = None
        if share == "activity":
            names = row.get("names")
            if names not in ("names", "hidden", "full"):
                names = "hidden"     # unknown: the safest reading
            v = row.get("vault_id")
            vault_id = v if isinstance(v, str) and VAULT_ID_RE.match(v) else None
            folder = _clean_folder(row.get("live_folder"))
        seen.add(ref)
        out.append(Account(ref, row.get("active") is True, share, hist, names, vault_id, folder))
    return "ok", out


def read_agents(paths):
    """The agents the access file consents to, in AGENT_ROOTS order. A file without `agents`, an
    unreadable one, a newer schema, and any value that is not exactly true all read as off; names
    outside AGENT_ROOTS are never roots."""
    try:
        with open(paths.access, encoding="utf-8") as f:
            doc = json.loads(f.read())
    except (OSError, UnicodeDecodeError, ValueError):
        return []
    if not isinstance(doc, dict) or doc.get("schema_version") != ACCESS_SCHEMA_VERSION \
            or isinstance(doc.get("schema_version"), bool):
        return []
    agents = doc.get("agents")
    if not isinstance(agents, dict):
        return []
    return [name for name in AGENT_ROOTS if agents.get(name) is True]


def not_shared(status):
    return no_data("not_shared", REMEDY_NOT_SHARED.get(status, REMEDY_NOT_SHARED["none"]))


# -- snapshot ------------------------------------------------------------------------------

# -- seats (item 74): the same block in sanduhr_statusline.py and sanduhr_mcp.py; a test pins them --

SEATS_FILE = "seats.json"
SEATS_SCHEMA_VERSION = 1
SEATS_MAX_BYTES = 64 * 1024
SEAT_REF = re.compile(r"\A[0-9a-f]{8}\Z")


def seat_home(path, env):
    """`path` with a leading ~ expanded against env's HOME."""
    if path == "~" or path.startswith("~/"):
        return (env.get("HOME") or os.path.expanduser("~")) + path[1:]
    return path


def seat_key(path):
    """A folder's spelling as two spellings compare when it can't be stat'ed: links followed, no
    trailing slash, NFC, lower case (macOS volumes ignore case and normalization by default)."""
    p = os.path.realpath(path).rstrip("/") or "/"
    return unicodedata.normalize("NFC", p).lower()


def seat_same(a, b):
    """Whether a and b are one folder: by file identity, by spelling when either can't be stat'ed."""
    try:
        sa, sb = os.stat(a), os.stat(b)
    except (OSError, ValueError):
        return seat_key(a) == seat_key(b)
    return (sa.st_dev, sa.st_ino) == (sb.st_dev, sb.st_ino)


def seat_folder(env=None):
    """This session's Claude Code folder: CLAUDE_CONFIG_DIR (unset or empty: ~/.claude), ~
    expanded against HOME; None for a relative path, which reads as an unlinked folder."""
    env = os.environ if env is None else env
    path = seat_home(env.get("CLAUDE_CONFIG_DIR") or "~/.claude", env)
    return path if os.path.isabs(path) else None


def seat_snapshot(support_dir, env=None):
    """(path, ref): the snapshot this session reads. A folder seats.json lists reads its account's
    snapshot.<ref>.json (ref is that account's); any other folder, or no readable seats.json
    (missing, over 64 KB, not JSON, schema_version not 1), reads snapshot.json exactly as before
    (ref None). Reads small files only; never the network."""
    env = os.environ if env is None else env
    default = os.path.join(support_dir, "snapshot.json")
    folder = seat_folder(env)
    if folder is None:
        return default, None
    try:
        with open(os.path.join(support_dir, SEATS_FILE), "rb") as f:
            raw = f.read(SEATS_MAX_BYTES + 1)
        if len(raw) > SEATS_MAX_BYTES:
            return default, None
        doc = json.loads(raw.decode("utf-8"))
        version, rows = doc.get("schema_version"), doc.get("seats")
    except (OSError, ValueError, AttributeError):
        return default, None
    if isinstance(version, bool) or not isinstance(version, (int, float)) or version != SEATS_SCHEMA_VERSION \
            or not isinstance(rows, list):
        return default, None
    for row in rows:
        f = row.get("folder") if isinstance(row, dict) else None
        ref = row.get("account_ref") if isinstance(row, dict) else None
        if not isinstance(f, str) or not isinstance(ref, str) or not SEAT_REF.match(ref):
            continue
        f = seat_home(f, env)
        if os.path.isabs(f) and seat_same(folder, f):
            return os.path.join(support_dir, "snapshot.%s.json" % ref), ref
    return default, None


def seat_age(seconds):
    """A seat reading's age, the way its readers say it: 23m, 3h, 2d."""
    m = max(0, int(seconds)) // 60
    return "%dm" % m if m < 60 else ("%dh" % (m // 60) if m < 48 * 60 else "%dd" % (m // 1440))

# -- end seats --


def read_snapshot(paths, path=None):
    """('missing'|'malformed'|'ok', dict or None), one read, any parse failure = malformed."""
    try:
        with open(path or paths.snapshot, encoding="utf-8") as f:
            raw = f.read()
    except FileNotFoundError:
        return "missing", None
    except (OSError, UnicodeDecodeError):
        return "malformed", None
    try:
        snap = json.loads(raw)
    except ValueError:
        return "malformed", None
    return ("ok", snap) if isinstance(snap, dict) else ("malformed", None)


def band(age):
    if age < FRESH_SECONDS:
        return "fresh"
    return "stale" if age <= DEAD_SECONDS else "dead"


def total_secs(key):
    return 5 * 3600 if key == "five_hour" else 7 * 86400


def build_tier(key, t, now):
    util = to_int(t.get("utilization"))
    resets_at = t.get("resets_at")
    reset = parse(resets_at)
    crossed = reset is not None and reset <= now
    tier = {
        "key": key,
        "label": LABELS.get(key, key),
        "utilization_pct": None if crossed else util,
        "headroom_pct": None if crossed or util is None else max(0, 100 - util),
        "resets_at": resets_at,
        "resets_in_seconds": round(max(0.0, (reset - now).total_seconds())) if reset else None,
        "reset_crossed": crossed,
        "used": to_int(t.get("used")),
        "limit": to_int(t.get("limit")),
        "pace": None,
        "projection": None,
    }
    if crossed or reset is None or util is None:
        return tier
    total = total_secs(key)
    rem = max(0.0, (reset - now).total_seconds())
    f = min(1.0, max(0.0, (total - rem) / total))
    if f <= 0:
        return tier
    delta = util - f * 100
    wait = util / 100.0 - f
    tier["pace"] = {
        "verdict": "on_pace" if abs(delta) < 5 else ("ahead" if delta > 0 else "under"),
        "delta_pct": round(abs(delta)),
        "cooldown_seconds": round(wait * total) if wait > 0 else None,
        "surplus_pct": round(f * 100 - util) if f * 100 - util > 0 else None,
        "projected_final_pct": round(min(200.0, util / f)) if util > 0 and f > 0.01 else None,
    }
    rate = util / f
    if util > 0 and rate > 100:
        until100 = max(0.0, (100 / rate - f) * total)
        before = until100 < rem
        tier["projection"] = {"expires_before_reset": before,
                              "expires_in_seconds": round(until100) if before else None}
    else:
        tier["projection"] = {"expires_before_reset": False, "expires_in_seconds": None}
    return tier


def snapshot_account(snap, accounts):
    """The shared account whose meters the snapshot holds, or None."""
    ref = snap.get("account_ref") if isinstance(snap, dict) else None
    if not isinstance(ref, str):
        return None
    return next((a for a in accounts if a.ref == ref), None)


# -- Claude Code session logs (CcLogReader, per folder) --------------------------------------

def tier_for_model(model):
    if not isinstance(model, str) or not model:
        return None
    for prefix, tier in MODEL_TIER_PREFIXES:
        if model.startswith(prefix):
            return tier
    return None


def log_files(folder):
    """Session JSONLs under one folder's projects/, nested transcripts included; files lying
    directly in projects/ are not sessions."""
    projects = os.path.join(folder, "projects")
    try:
        names = sorted(os.listdir(projects))
    except OSError:
        return []
    out = []
    for name in names:
        d = os.path.join(projects, name)
        if not os.path.isdir(d):
            continue
        for base, dirs, files in os.walk(d):
            dirs.sort()
            for f in sorted(files):
                if f.endswith(".jsonl"):
                    out.append(os.path.join(base, f))
    return out


def iter_events(path):
    """(timestamp, model, tokens, cwd) per assistant line with usage. Malformed lines skip."""
    try:
        f = open(path, "rb")
    except OSError:
        return
    with f:
        for line in f:
            if b'"assistant"' not in line or b'"usage"' not in line:
                continue
            try:
                d = json.loads(line)
            except ValueError:
                continue
            if not isinstance(d, dict) or d.get("type") != "assistant":
                continue
            msg = d.get("message")
            usage = msg.get("usage") if isinstance(msg, dict) else None
            if not isinstance(usage, dict):
                continue
            model = msg.get("model")
            cwd = d.get("cwd")
            yield (parse(d.get("timestamp")),
                   model if isinstance(model, str) else None,
                   number(usage.get("input_tokens")) + number(usage.get("output_tokens")),
                   cwd if isinstance(cwd, str) else None)


def events_since(folder, since, counter=None):
    cutoff = since.timestamp()
    for path in log_files(folder):
        try:
            if os.stat(path).st_mtime < cutoff:
                continue
        except OSError:
            pass   # unreadable mtime: scan the file rather than skip data
        if counter is not None:
            counter[0] += 1
        for ts, model, tokens, cwd in iter_events(path):
            if ts is not None and ts >= since:
                yield ts, model, tokens, cwd


def holds_git(d):
    """Whether an absolute folder holds a .git entry (a folder, or a file in a linked worktree)."""
    return d.startswith("/") and os.path.exists(d + "/.git")


def project_display_name(cwd, dir_holds_git=holds_git):
    """ProjectDisplayName: the worktree's repo, else the nearest enclosing repo, else the
    basename."""
    if not cwd:
        return ""
    parts = cwd.replace("\\", "/").rstrip("/").split("/")
    for i in range(1, len(parts)):
        hit = False
        for marker in WORKTREE_MARKERS:
            if i + len(marker) >= len(parts):
                continue
            if all(parts[i + k].lower() == m for k, m in enumerate(marker)):
                hit = True
                break
        if hit:
            if parts[i - 1]:
                return parts[i - 1]
            break
    depth = len(parts)
    while depth > 1:
        name = parts[depth - 1]
        if name and dir_holds_git("/".join(parts[:depth])):
            return name
        depth -= 1
    last = parts[-1] if parts else cwd
    return last or cwd


def hidden_name(name):
    """The record's code for a project under Hidden (VaultHiddenName): p- and 10 hex digits of
    the SHA-256 of the folded name. Only the code leaves this process."""
    return "p-" + hashlib.sha256(name.encode("utf-8")).hexdigest()[:10]


def project_label(cwd, names, full_paths, dir_holds_git=holds_git):
    if not cwd:
        return "(unknown)"
    if names == "full" and full_paths:
        return cwd
    name = project_display_name(cwd, dir_holds_git)
    return hidden_name(name) if names == "hidden" else name


def activity_accounts(accounts):
    return [a for a in accounts if a.share == "activity" and a.live_folder]


def burn_since(account, since):
    """local_burn_since_snapshot for one account's folder."""
    total, by_tier = 0, {}
    for _, model, tokens, _ in events_since(account.live_folder, since):
        if tokens <= 0:
            continue
        total += tokens
        tier = tier_for_model(model)
        if tier:
            by_tier[tier] = by_tier.get(tier, 0) + tokens
    ordered = dict(sorted(by_tier.items(), key=lambda p: -p[1]))
    return {"total_tokens": total, "by_tier": ordered, "caveat": BURN_CAVEAT}


# -- the vault and the meter history -------------------------------------------------------

def months_between(first, last):
    y, m = first.year, first.month
    out = []
    while (y, m) <= (last.year, last.month):
        out.append("%04d-%02d" % (y, m))
        y, m = (y + 1, 1) if m == 12 else (y, m + 1)
    return out


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError, UnicodeDecodeError):
        return None


def project_name_of(key):
    """The display name in a project_key (api~3f2a91cc is api); Hidden keys have no ~."""
    i = key.rfind("~")
    return key[:i] if i > 0 else key


def read_vault_window(paths, vault_ids, first, last):
    by_day, by_in, by_out, by_project = {}, {}, {}, {}
    for vid in vault_ids:
        # A vault id is 16 hex digits; the agents' fixed root names are the one allowlisted exception.
        if not (VAULT_ID_RE.match(vid) or vid in AGENT_ROOTS):
            continue
        for month in months_between(first, last):
            doc = read_json(os.path.join(paths.vault, vid, "rollups-%s.json" % month))
            days = doc.get("days") if isinstance(doc, dict) else None
            if not isinstance(days, dict):
                continue
            for key, day in days.items():
                try:
                    date = datetime.strptime(key, "%Y-%m-%d").date()
                except (TypeError, ValueError):
                    continue
                if not (first <= date <= last) or not isinstance(day, dict):
                    continue
                by_day[date] = by_day.get(date, 0) + number(day.get("total"))
                by_in[date] = by_in.get(date, 0) + number(day.get("input"))
                by_out[date] = by_out.get(date, 0) + number(day.get("output"))
                projects = day.get("by_project")
                if isinstance(projects, dict):
                    for k, v in projects.items():
                        name = project_name_of(k)
                        by_project[name] = by_project.get(name, 0) + number(v)
    return by_day, by_in, by_out, by_project


def read_meter_history(paths, account, first, last):
    """Per tier, the highest reading per local day in [first, last]."""
    if not account.history_file:
        return []
    doc = read_json(paths.history_file(account.history_file))
    if not isinstance(doc, dict):
        return []
    tiers = []
    keys = sorted(doc, key=lambda k: (TIER_ORDER.index(k) if k in TIER_ORDER else len(TIER_ORDER), k))
    for key in keys:
        series = doc[key]
        if not isinstance(key, str) or not key or not isinstance(series, list):
            continue
        peaks = {}
        for p in series:
            if not isinstance(p, dict):
                continue
            t, v = parse(p.get("t")), p.get("v")
            if t is None or isinstance(v, bool) or not isinstance(v, (int, float)):
                continue
            day = local_date(t)
            if first <= day <= last:
                peaks[day] = max(peaks.get(day, v), v)
        if peaks:
            tiers.append({"key": key, "label": LABELS.get(key, key),
                          "days": [{"date": d.isoformat(), "peak_pct": round(peaks[d])} for d in sorted(peaks)]})
    return tiers


# -- tools -------------------------------------------------------------------------------

def build_usage(now=None, paths=None, env=None):
    """Claude's usage plus, when snapshot.codex.json reads, the independent `codex` block: Codex
    shows whatever state Claude's side is in (not shared, missing, stale), as on Windows. No file,
    no `codex` key, so a Claude-only answer is the one it always was."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    result = build_claude_usage(now, paths, env)
    codex = build_codex_block(now, paths)
    if codex is not None:
        result["codex"] = codex
    return result


def build_codex_block(now, paths):
    """Codex's limits from snapshot.codex.json in the tier shape, or None (no key at all) when the
    file is missing, unreadable, a newer schema or carries no readable captured_at: Codex is an
    extra, never the thing whose absence is an error. `stale` is past 30 minutes by captured_at (the
    Codex event's own time, so it counts Codex idle time, not Claude's 450 s) or a file in error."""
    outcome, snap = read_snapshot(paths, paths.codex_snapshot)
    if outcome != "ok":
        return None
    try:
        if int(snap.get("schema_version")) > SCHEMA_VERSION:
            return None
    except (TypeError, ValueError):
        return None
    captured = parse(snap.get("captured_at"))
    if captured is None:
        return None
    age = round(max(0.0, (now - captured).total_seconds()))
    stale = age >= CODEX_FRESH_SECONDS or snap.get("status") == "error"
    tiers = [build_tier(t["key"], t, now) for t in snap.get("tiers") or []
             if isinstance(t, dict) and isinstance(t.get("key"), str) and t["key"]]
    return {
        "status": "stale" if stale else "ok",
        "stale": stale,
        "as_of": snap.get("captured_at"),
        "age_seconds": age,
        "plan": snap.get("plan"),
        "tiers": tiers,
    }


def build_claude_usage(now, paths, env=None):
    access, accounts = read_access(paths)
    if access != "ok" or not accounts:
        return not_shared(access if access != "ok" else "none")
    # Per-seat meters (item 74): a folder linked to an account answers for that account only,
    # never falling back to another account's numbers; any other folder answers as before.
    path, seat_ref = (paths.snapshot, None) if paths.snapshot_named else seat_snapshot(paths.support_dir, env)
    outcome, snap = read_snapshot(paths, path)
    if outcome == "missing":
        return no_data("missing", REMEDY_SEAT_MISSING if seat_ref else "No usage snapshot. " + REMEDY_START)
    if outcome == "malformed":
        return no_data("malformed", "Usage snapshot unreadable. Restart Sanduhr; if it persists, delete " + path + ".")
    account = snapshot_account(snap, accounts)
    if seat_ref and (account is None or account.ref != seat_ref):
        return no_data("not_shared", REMEDY_SEAT_NOT_SHARED)
    if account is None:
        return no_data("not_shared", REMEDY_ACTIVE_NOT_SHARED)
    try:
        schema = int(snap.get("schema_version"))
    except (TypeError, ValueError):
        return no_data("malformed", "snapshot carries no schema_version")
    if schema > SCHEMA_VERSION:
        return no_data("schema_unsupported",
                       "Snapshot schema v%d is newer than this server supports (v%d). Update the Sanduhr integrations." % (schema, SCHEMA_VERSION))
    captured = parse(snap.get("captured_at"))
    if captured is None:
        return no_data("malformed", "snapshot captured_at is unparseable")

    age = round(max(0.0, (now - captured).total_seconds()))
    b = band(age)
    file_status = snap.get("status")
    error_kind = snap.get("error_kind")
    status = "ok" if b == "fresh" and file_status != "error" else "stale"
    reason = remedy = None
    if b == "dead" and seat_ref:
        reason, remedy = "seat_not_in_use", REMEDY_SEAT_OLD % seat_age(age)
    elif b == "dead":
        reason, remedy = "widget_not_polling", "Snapshot is %d minutes old. %s" % (age // 60, REMEDY_START)
    elif file_status == "error":
        remedy = REMEDY_ERROR.get(error_kind, REMEDY_NETWORK)

    tiers = [build_tier(t["key"], t, now) for t in snap.get("tiers") or []
             if isinstance(t, dict) and isinstance(t.get("key"), str) and t["key"]]
    burn = None
    if account.share == "activity" and account.live_folder:
        burn = burn_since(account, captured)
    return {
        "status": status,
        "reason": reason,
        "remedy": remedy,
        "fetch_error": error_kind if file_status == "error" else None,
        "as_of": snap.get("captured_at"),
        "age_seconds": age,
        "writer_version": snap.get("writer_version"),
        "data_source": "snapshot",
        "scope": "seat_account" if seat_ref else "active_account_only",
        "account": {"ref": account.ref, "plan": snap.get("plan")},
        "data_lag_note": DATA_LAG_NOTE,
        "schema_version": SCHEMA_VERSION,
        "tiers": tiers,
        "local_burn_since_snapshot": burn,
    }


def window_arg(args, default):
    v = (args or {}).get("window_days", default)
    if isinstance(v, bool) or not isinstance(v, int):
        return -1   # non-integer -> typed invalid_params
    return v


def build_burn(window_days=7, full_paths=False, now=None, paths=None, dir_holds_git=holds_git):
    if window_days not in (1, 7, 30):
        return no_data("invalid_params", "window_days must be 1, 7, or 30")
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    access, accounts = read_access(paths)
    if access != "ok":
        return not_shared(access)
    consented = read_agents(paths)
    if not accounts and not consented:
        return not_shared("none")
    scanned = activity_accounts(accounts)
    if not scanned and not consented:
        return no_data("disabled", REMEDY_NO_ACTIVITY)
    since = now - timedelta(days=window_days)
    files = [0]
    roots = []
    for a in scanned:
        total, by_project = 0, {}
        for _, _, tokens, cwd in events_since(a.live_folder, since, files):
            if tokens <= 0:
                continue
            project = project_label(cwd, a.names, full_paths, dir_holds_git)
            total += tokens
            by_project[project] = by_project.get(project, 0) + tokens
        roots.append({
            "root": a.ref,
            "active": a.active,
            "names": "full" if a.names == "full" and full_paths else a.names,
            "total_tokens": total,
            "projects": [{"name": n, "tokens": t} for n, t in sorted(by_project.items(), key=lambda p: -p[1])],
        })
    result = {
        "status": "ok",
        "reason": None,
        "remedy": None,
        "window_days": window_days,
        "since": iso_o(since),
        "full_paths": bool(full_paths),
        "roots_scanned": [a.ref for a in scanned],
        "roots": roots,
    }
    if consented:
        result.update(build_agent_totals(paths, consented, window_days, now))
    result["files_scanned"] = files[0]
    result["caveat"] = BURN_CAVEAT + (AGENT_CAVEAT if consented else "")
    return result


def build_agent_totals(paths, consented, window_days, now):
    """The `agents` list for get_local_burn_by_project: each consented agent's project totals from
    its Vault rollups over whole local days (today and the window_days - 1 before it, the span
    Windows reads), largest project first. Only called with consented names."""
    today = local_date(now)
    first = today - timedelta(days=window_days - 1)
    agents = []
    for name in consented:
        _, _, _, by_project = read_vault_window(paths, [name], first, today)
        agents.append({
            "agent": name,
            "total_tokens": sum(by_project.values()),
            "projects": [{"name": n, "tokens": t} for n, t in sorted(by_project.items(), key=lambda p: (-p[1], p[0]))],
        })
    return {"agents_scanned": list(consented), "agents_from": first.isoformat(), "agents": agents}


AGENT_CAVEAT = " Agent totals come from the Vault and are as fresh as the widget's last ingest."


def build_model_usage(window_days=7, now=None, paths=None):
    if window_days not in (1, 7, 30):
        return no_data("invalid_params", "window_days must be 1, 7, or 30")
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    access, accounts = read_access(paths)
    if access != "ok" or not accounts:
        return not_shared(access if access != "ok" else "none")
    scanned = activity_accounts(accounts)
    if not scanned:
        return no_data("disabled", REMEDY_NO_ACTIVITY)
    since = now - timedelta(days=window_days)
    total, by_model = 0, {}
    for a in scanned:
        for _, model, tokens, _ in events_since(a.live_folder, since):
            if tokens <= 0:
                continue
            m = model or "(unknown)"
            total += tokens
            by_model[m] = by_model.get(m, 0) + tokens

    # The meter join: only the snapshot of an account whose activity is in the totals, so one
    # account's tokens are never set beside another account's meter.
    meter_by_tier = meter_source = None
    outcome, snap = read_snapshot(paths)
    owner = snapshot_account(snap, scanned) if outcome == "ok" else None
    captured = parse(snap.get("captured_at")) if owner else None
    if owner and captured:
        meter_by_tier = {}
        for t in snap.get("tiers") or []:
            if not isinstance(t, dict) or not isinstance(t.get("key"), str) or not t["key"]:
                continue
            u = to_int(t.get("utilization"))
            r = parse(t.get("resets_at"))
            if u is not None and not (r is not None and r <= now):
                meter_by_tier[t["key"]] = u
        meter_source = {"status": snap.get("status"), "as_of": snap.get("captured_at"),
                        "age_seconds": round(max(0.0, (now - captured).total_seconds())),
                        "account_ref": owner.ref}

    models = []
    for model, tokens in sorted(by_model.items(), key=lambda p: -p[1]):
        tier = tier_for_model(model)
        models.append({
            "model": model,
            "tokens": tokens,
            "share_pct": round(tokens * 100.0 / total) if total > 0 else 0,
            "tier_key": tier,
            "tier_label": LABELS.get(tier) if tier else None,
            "meter_utilization_pct": meter_by_tier.get(tier) if tier and meter_by_tier is not None else None,
        })
    return {
        "status": "ok",
        "reason": None,
        "remedy": None,
        "window_days": window_days,
        "since": iso_o(since),
        "roots_scanned": [a.ref for a in scanned],
        "total_tokens": total,
        "models": models,
        "meter_source": meter_source,
        "caveat": BURN_CAVEAT,
    }


def build_history(window_days=30, now=None, paths=None):
    if window_days not in (7, 30, 90):
        return no_data("invalid_params", "window_days must be 7, 30, or 90")
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    access, accounts = read_access(paths)
    if access != "ok" or not accounts:
        return not_shared(access if access != "ok" else "none")
    today = local_date(now)
    first = today - timedelta(days=window_days - 1)
    recorded = [a for a in accounts if a.share == "activity" and a.vault_id]
    by_day, by_in, by_out, by_project = read_vault_window(paths, [a.vault_id for a in recorded], first, today)
    meters = []
    for a in accounts:
        tiers = read_meter_history(paths, a, first, today)
        if tiers:
            meters.append({"account_ref": a.ref, "active": a.active, "tiers": tiers})
    if not by_day and not meters:
        return no_data("missing",
                       "No record or meter history for the shared accounts. Keep a record of Claude Code "
                       "activity (the vault) and keep Meter history in " + SETTINGS_PLACE + ", and let Sanduhr run.")
    total = 0
    days = []
    for date in sorted(by_day):
        total += by_day[date]
        days.append({"date": date.isoformat(), "tokens": by_day[date],
                     # 0/0 alongside a nonzero total is WS-C-era legacy (unsplit), not zero traffic.
                     "sent": by_in.get(date, 0), "received": by_out.get(date, 0)})
    top = sorted(by_project.items(), key=lambda p: -p[1])[:5]
    return {
        "status": "ok",
        "reason": None,
        "remedy": None,
        "window_days": window_days,
        "from": first.isoformat(),
        "to": today.isoformat(),
        "roots_scanned": [a.ref for a in recorded],
        "total_tokens": total,
        "days_recorded": len(days),
        "days": days,
        "top_projects": [{"name": n, "tokens": t} for n, t in top],
        "meter_history": meters,
        "caveat": HISTORY_CAVEAT + " " + METER_HISTORY_NOTE,
    }


def build_ping(now=None, paths=None):
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    access, accounts = read_access(paths)
    outcome, snap = read_snapshot(paths)
    age = b = None
    if outcome == "ok":
        captured = parse(snap.get("captured_at"))
        if captured is not None:
            age = round(max(0.0, (now - captured).total_seconds()))
            b = band(age)
    owner = snapshot_account(snap, accounts) if outcome == "ok" else None
    reason = remedy = None
    if access != "ok" or not accounts:
        status, reason = "no_data", "not_shared"
        remedy = REMEDY_NOT_SHARED.get(access if access != "ok" else "none")
    elif outcome == "missing":
        status, reason, remedy = "no_data", "missing", REMEDY_START
    elif outcome == "ok" and owner is None:
        status, reason, remedy = "no_data", "not_shared", REMEDY_ACTIVE_NOT_SHARED
    elif b == "dead":
        status, reason, remedy = "stale", "widget_not_polling", REMEDY_START
    elif outcome != "ok" or b is None:
        status, reason = "no_data", "malformed"
    else:
        status = "ok" if b == "fresh" and snap.get("status") != "error" else "stale"
        if snap.get("status") == "error":
            remedy = REMEDY_ERROR.get(snap.get("error_kind"), REMEDY_NETWORK)
    active = next((a for a in accounts if a.active), None)
    shown = owner or active
    history_found = bool(shown and shown.history_file
                         and os.path.isfile(paths.history_file(shown.history_file)))
    return {
        "server_version": SERVER_VERSION,
        "platform": "macos",
        "snapshot_schema_supported": SCHEMA_VERSION,
        "snapshot_path": paths.snapshot,
        "snapshot_found": outcome != "missing",
        "snapshot_age_seconds": age,
        "snapshot_writer_version": snap.get("writer_version") if outcome == "ok" else None,
        "history_found": history_found,
        "usage_status": status,
        "usage_reason": reason,
        "remedy": remedy,
        "cc_roots_consented": [a.ref for a in activity_accounts(accounts)],
        "sharing": {
            "access_file": access,
            "access_schema_supported": ACCESS_SCHEMA_VERSION,
            "accounts_shared": len(accounts),
            "meters_only": sum(1 for a in accounts if a.share == "meters"),
            "meters_and_activity": sum(1 for a in accounts if a.share == "activity"),
            "activity_read": len(activity_accounts(accounts)),
            "records_shared": sum(1 for a in accounts if a.share == "activity" and a.vault_id),
            "active_account": active.share if active else "off",
        },
        "tools_available": TOOL_NAMES,
        "tools_not_on_mac": TOOLS_NOT_ON_MAC,
        "watchers_allowed": watchers_allowed(paths),
    }


# -- Desk messages (item 54) -------------------------------------------------------------------
#
# The same grammar as the app's MessageEngine and MessageMarkup (Desk/Message.swift,
# Desk/MessageEffects.swift). The app is the authority: it checks every request again before
# anything reaches messages.txt.

WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
WEEKDAY_LOOKALIKES = {w.lower() for w in WEEKDAYS} | {
    "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday",
    "tues", "thur", "thurs"}
DATE_TAG_RE = re.compile(r"^\d{2}-\d{2}$")
DATE_LIKE_RE = re.compile(r"^\d{1,2}-\d{1,2}$")
HEX_RE = re.compile(r"^#?(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6})$")
SIZE_RE = re.compile(r"^\d+(?:\.\d+)?$")
EFFECT_NAMES = "ink, glow, noglow, size, write, shimmer, sweep, font"
# {font:...}'s letter styles, the statusline's names (sanduhr_statusline.py FONTS), in the app's order.
FONT_STYLES = "bold, italic, bold-italic, sans, mono, double-struck, script, fraktur, small-caps"
# {sweep:<seconds>}'s period, inclusive.
SWEEP_PERIOD = (2, 3600)
DAYS_IN_MONTH = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
ROTATIONS = ("daily", "hourly")


def is_control(c):
    o = ord(c)
    return o < 0x20 or 0x7F <= o <= 0x9F or o in (0x2028, 0x2029)


def split_prefix(line):
    """(kind, tag, body) for a stripped message line: kind is "date", "weekday" or "plain".
    A line whose first colon follows something that is neither a date nor a weekday is plain."""
    colon = line.find(":")
    if colon >= 0:
        tag = line[:colon].strip()
        body = line[colon + 1:].strip()
        if DATE_TAG_RE.match(tag):
            return "date", tag, body
        if tag in WEEKDAYS:
            return "weekday", tag, body
    return "plain", None, line


def parse_effect(tag):
    """(name, value) for one tag's inside, or an error string."""
    name, sep, value = tag.partition(":")
    name = name.strip().lower()
    value = value.strip()
    if name in ("glow", "noglow", "write", "shimmer"):
        if sep:
            return "{%s} takes no value" % name
        return name, None
    if name == "ink":
        colors = [c.strip() for c in value.split(",")] if sep else []
        if not colors or any(not c for c in colors):
            return "{ink:...} needs 1 to 4 hex colors, like {ink:#ff2a6d,#05d9e8}"
        if len(colors) > 4:
            return "{ink:...} takes at most 4 colors"
        bad = [c for c in colors if not HEX_RE.match(c)]
        if bad:
            return "{ink:...} has a color that is not hex (#rgb or #rrggbb)"
        return name, colors
    if name == "size":
        if not sep or not SIZE_RE.match(value) or not 0.5 <= float(value) <= 2:
            return "{size:...} needs a number from 0.5 to 2, like {size:1.3}"
        return name, float(value)
    if name == "font":
        style = font_style(value) if sep else None
        if style is None:
            return "{font:...} needs a letter style: %s" % FONT_STYLES
        return name, style
    if name == "sweep":
        if not sep:
            return name, None
        if not SIZE_RE.match(value) or not SWEEP_PERIOD[0] <= float(value) <= SWEEP_PERIOD[1]:
            return "{sweep:...} takes a period in seconds from 2 to 3600, like {sweep:20}"
        return name, float(value)
    return "unknown effect {%s}; known: %s" % (name[:20], EFFECT_NAMES)


def _style_key(s):
    return "".join(c for c in s.lower() if c not in " -_")


def font_style(value):
    """The letter style a {font:...} value names (case, spaces, hyphens and underscores
    ignored, so smallcaps is small-caps), or None."""
    key = _style_key(value)
    for name in FONT_STYLES.split(", "):
        if _style_key(name) == key:
            return name
    return None


def parse_effects(body):
    """(effects, text, error): the tags at the start of body, strictly. error is None when every
    tag parsed and some text follows."""
    effects = {}
    rest = body.lstrip()
    while rest.startswith("{"):
        end = rest.find("}")
        if end < 0:
            return effects, rest, "an effect tag is not closed with }"
        parsed = parse_effect(rest[1:end])
        if isinstance(parsed, str):
            return effects, rest, parsed
        name, value = parsed
        if name in ("glow", "noglow"):
            effects["glow"] = name == "glow"
        else:
            effects[name] = True if value is None else value
        rest = rest[end + 1:].lstrip()
    if not rest:
        return effects, rest, "the line has effects but no text"
    return effects, rest, None


def check_desk_line(line):
    """None for a good line, else why not (the line number is added by the caller)."""
    if not isinstance(line, str):
        return "is not a string"
    try:
        line.encode("utf-8")
    except UnicodeEncodeError:
        return "is not valid UTF-8"
    if any(is_control(c) for c in line):
        return "has a control character or a line break"
    text = line.strip()
    if len(text) > DESK_MAX_LINE_CHARS:
        return "is %d characters; the limit is %d" % (len(text), DESK_MAX_LINE_CHARS)
    if not text or text.startswith("#"):
        return None
    colon = text.find(":")
    if colon >= 0:
        tag = text[:colon].strip()
        if DATE_LIKE_RE.match(tag):
            month, day = (int(x) for x in tag.split("-"))
            if not DATE_TAG_RE.match(tag) or not 1 <= month <= 12 or not 1 <= day <= DAYS_IN_MONTH[month - 1]:
                return "starts with '%s:', which is not a date; write MM-DD, like 10-31" % tag
        elif tag.lower() in WEEKDAY_LOOKALIKES and tag not in WEEKDAYS:
            return "starts with '%s:'; write the day as Mon, Tue, Wed, Thu, Fri, Sat or Sun" % tag[:12]
    kind, _, body = split_prefix(text)
    if kind != "plain" and not body:
        return "has a prefix but no text"
    _, _, error = parse_effects(body)
    return error


def is_message_line(line):
    text = line.strip() if isinstance(line, str) else ""
    return bool(text) and not text.startswith("#")


def validate_desk_lines(lines):
    """The reasons a proposal is refused, [] when it may go to the app."""
    if not isinstance(lines, list) or not lines:
        return ["lines must be a list of 1 to %d strings" % DESK_MAX_LINES]
    reasons = []
    if len(lines) > DESK_MAX_LINES:
        reasons.append("%d lines; the limit is %d" % (len(lines), DESK_MAX_LINES))
    for i, line in enumerate(lines[:DESK_MAX_LINES * 2], 1):
        why = check_desk_line(line)
        if why:
            reasons.append("line %d %s" % (i, why))
    if not reasons and not any(is_message_line(x) for x in lines):
        reasons.append("no message line: every line is blank or a # comment")
    return reasons[:20]


DESK_MAX_SPECIAL = 3
DESK_SPECIAL_MODES = ("stack", "turns", "scroll")
DESK_SPECIAL_SECONDS = (5, 10, 30, 60, 300)


def desk_today(text, now, hourly, mix=False, pinned=None):
    """MessageEngine.today: (special, usual) at `now` (local time), raw bodies. A pinned line is the
    usual line; the date's lines still stack above it. Otherwise the usual line is
    today's weekday pool if it has lines (with the plain lines too when `mix`), else the plain
    pool; plain rotates by day, a weekday pool by week. Every line for today's date is special,
    up to 3; more take turns hourly, 3 at a time."""
    today = now.strftime("%m-%d")
    weekday = WEEKDAYS[(now.isoweekday()) % 7]
    dated, daily, plain = [], [], []
    for raw in text.splitlines():
        line = raw.strip(" \t")
        if not line or line.startswith("#"):
            continue
        kind, tag, body = split_prefix(line)
        if kind == "date":
            if tag == today and body:
                dated.append(body)
            continue
        if kind == "weekday":
            if tag == weekday and body:
                daily.append(body)
            continue
        plain.append(line)
    day_index = now.date().toordinal()

    def turn(pool, step):
        if not pool:
            return None
        slot = step * 24 + now.hour if hourly else step
        return pool[slot % len(pool)]

    if pinned:
        usual = pinned
    elif daily:
        usual = turn(daily + plain if mix else daily, day_index // 7)
    else:
        usual = turn(plain, day_index)
    special = dated
    if len(dated) > DESK_MAX_SPECIAL:
        start = ((now.year * 24 + now.hour) * DESK_MAX_SPECIAL) % len(dated)
        special = [dated[(start + i) % len(dated)] for i in range(DESK_MAX_SPECIAL)]
    return special, usual


def pick_desk_line(text, now, hourly, mix=False):
    """MessageEngine.pick: the usual line Desk shows at `now` (local time), raw, or None."""
    return desk_today(text, now, hourly, mix)[1]


def read_desk_state(paths):
    """The app's note of the user's settings (pinned, rotation, mix_daily), or the defaults."""
    doc = read_json(paths.desk_state)
    state = {"known": False, "pinned": False, "pinned_line": None, "rotate": "daily", "mix_daily": False,
             "special_mode": "stack", "special_seconds": 10}
    if isinstance(doc, dict) and doc.get("schema_version") == 1:
        state["known"] = True
        state["pinned"] = doc.get("pinned") is True
        line = doc.get("pinned_line")
        state["pinned_line"] = line if state["pinned"] and isinstance(line, str) else None
        if doc.get("rotate") in ROTATIONS:
            state["rotate"] = doc["rotate"]
        state["mix_daily"] = doc.get("mix_daily") is True
        if doc.get("special_mode") in DESK_SPECIAL_MODES:
            state["special_mode"] = doc["special_mode"]
        if doc.get("special_seconds") in DESK_SPECIAL_SECONDS:
            state["special_seconds"] = doc["special_seconds"]
    return state


def build_desk_messages(now=None, paths=None):
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    state = read_desk_state(paths)
    out = {"status": "ok", "file_found": False, "lines": [], "pinned": state["pinned"],
           "rotate": state["rotate"], "mix_daily": state["mix_daily"],
           "special_mode": state["special_mode"], "special_seconds": state["special_seconds"], "today": None, "today_special": [],
           "limits": {"lines_per_proposal": DESK_MAX_LINES, "characters_per_line": DESK_MAX_LINE_CHARS}}
    if not state["known"]:
        out["settings_note"] = "Sanduhr has not reported the pin and rotation yet; shown as the defaults."
    try:
        with open(paths.messages, "rb") as f:
            data = f.read(DESK_MAX_FILE_BYTES + 1)
    except FileNotFoundError:
        out["today"] = state["pinned_line"]
        return out
    except OSError:
        return no_data("unreadable", "Desk's messages.txt could not be read.")
    if len(data) > DESK_MAX_FILE_BYTES:
        return no_data("too_large", "Desk's messages.txt is larger than 256 KB; it is not read.")
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return no_data("not_utf8", "Desk's messages.txt is not UTF-8; it is not read.")
    lines = text.splitlines()
    while lines and not lines[-1].strip():
        lines.pop()
    out["file_found"] = True
    out["lines"] = lines
    local = now.astimezone()
    out["today_special"], out["today"] = desk_today(text, local, state["rotate"] == "hourly", state["mix_daily"],
                                                    pinned=state["pinned_line"] if state["pinned"] else None)
    return out


def read_desk_result(path, request_id):
    doc = read_json(path)
    if isinstance(doc, dict) and doc.get("id") == request_id and isinstance(doc.get("result"), dict):
        return doc["result"]
    return None


def build_propose_desk_messages(args, now=None, paths=None, wait=DESK_WAIT_SECONDS, poll=DESK_POLL_SECONDS,
                                sleep=time.sleep, clock=time.monotonic):
    """Checks the lines here (instant refusals, no file written), then hands a clean proposal to
    the app through desk-messages-request.json and waits briefly for its answer. Never writes
    messages.txt."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    args = args if isinstance(args, dict) else {}
    unknown = sorted(k for k in args if k not in ("lines", "mode", "note"))
    mode = args.get("mode", "add")
    note = args.get("note")
    reasons = []
    if unknown:
        reasons.append("unknown argument(s): " + ", ".join(k[:20] for k in unknown[:5]))
    if mode not in ("add", "replace"):
        reasons.append("mode must be add or replace")
    if note is not None:
        if not isinstance(note, str):
            reasons.append("note must be a string")
        elif len(note) > DESK_MAX_NOTE_CHARS or any(is_control(c) for c in note):
            reasons.append("note must be one line of at most %d characters" % DESK_MAX_NOTE_CHARS)
        else:
            try:
                note.encode("utf-8")
            except UnicodeEncodeError:
                reasons.append("note is not valid UTF-8")
    reasons += validate_desk_lines(args.get("lines"))
    if reasons:
        return {"status": "rejected", "reasons": reasons}

    request_id = uuid.uuid4().hex
    request = {"schema_version": 1, "id": request_id, "requested_at": iso_o(now),
               "lines": [x.strip() for x in args["lines"]], "mode": mode,
               "note": note.strip() if isinstance(note, str) and note.strip() else None}
    try:
        os.makedirs(paths.support_dir, mode=0o700, exist_ok=True)
        tmp = paths.desk_request + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(request, f, ensure_ascii=False)
        os.replace(tmp, paths.desk_request)   # atomic: the app never reads half a file
    except OSError as e:
        return {"status": "error", "reason": "request_write_failed",
                "remedy": "Could not queue the request (%s)." % type(e).__name__}

    deadline = clock() + wait
    while True:
        res = read_desk_result(paths.desk_result, request_id)
        if res is not None:
            out = {k: res[k] for k in ("status", "reasons", "lines_added", "lines_skipped", "mode") if k in res}
            out["request_id"] = request_id
            return out
        if clock() >= deadline:
            break
        sleep(poll)
    return {"status": "queued", "reason": "app_not_responding", "request_id": request_id,
            "remedy": "Sanduhr did not answer within %d seconds. Start Sanduhr: it picks the request up "
                      "within ten minutes of when it was made and shows it as a suggestion." % int(wait)}


# -- propose_theme (item 55) -------------------------------------------------------------------
#
# A port of the Windows ThemeLint (windows-dotnet/src/Sanduhr.Core/ThemeLint.cs): the same rules,
# thresholds and wording, plus the Mac's own fields (description, ghost_alpha, monospace_font) and
# a type check on opts_out_of_mica. The app runs the same lint again (Services/ThemeLint.swift) and
# is the authority.

THEME_MAX_NAME = 24
THEME_MAX_DESCRIPTION = 200
THEME_DARK_BASE_MAX_LUMINANCE = 0.25
THEME_TEXT_CONTRAST_MIN = 4.5
THEME_TEXT_SECONDARY_CONTRAST_MIN = 3.0
THEME_PACE_MARKER_CONTRAST_MIN = 1.4
THEME_PACE_MARKER_HUE_MIN = 60
THEME_HUE_TOLERANCE = 30
THEME_HUE_SATURATION_FLOOR = 0.15
THEME_DESKTOP = (0x80 / 255.0, 0x80 / 255.0, 0x80 / 255.0)
THEME_BAR_FILL_GREEN = "#4ade80"
THEME_COLOR_FIELDS = [
    "bg", "glass", "glass_on_mica", "title_bg", "border",
    "text", "text_secondary", "text_dim", "text_muted",
    "accent", "bar_bg", "footer_bg", "pace_marker", "sparkline",
]
THEME_KEY_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,39}$")
HEX6_RE = re.compile(r"^#[0-9a-fA-F]{6}$")


def theme_hex(s):
    """'#rrggbb' to (r, g, b) in 0..1, or None."""
    if not isinstance(s, str) or not HEX6_RE.match(s):
        return None
    return tuple(int(s[i:i + 2], 16) / 255.0 for i in (1, 3, 5))


def luminance(c):
    def lin(v):
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    return 0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2])


def contrast(l1, l2):
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def composite(top, alpha, under):
    alpha = min(1.0, max(0.0, alpha))
    return tuple(t * alpha + u * (1 - alpha) for t, u in zip(top, under))


def saturation(c):
    mx, mn = max(c), min(c)
    return 0.0 if mx <= 0 else (mx - mn) / mx


def hue(c):
    r, g, b = c
    mx, mn = max(c), min(c)
    d = mx - mn
    if d <= 0:
        return 0.0
    if mx == r:
        h = math.fmod((g - b) / d, 6)
    elif mx == g:
        h = (b - r) / d + 2
    else:
        h = (r - g) / d + 4
    h *= 60
    return h + 360 if h < 0 else h


def hue_distance(a, b):
    """Degrees between two hues, or None when either color is too gray to have one."""
    if saturation(a) < THEME_HUE_SATURATION_FLOOR or saturation(b) < THEME_HUE_SATURATION_FLOOR:
        return None
    d = abs(hue(a) - hue(b)) % 360
    return 360 - d if d > 180 else d


def fmt(v, places):
    """.NET's '0.0' / '0.00': fixed places, half away from zero."""
    q = 10 ** places
    r = math.floor(abs(v) * q + 0.5) / q
    return "%s%.*f" % ("-" if v < 0 and r else "", places, r)


def fmt_trim(v, places):
    """.NET's '0.##' / '0.###': up to `places`, trailing zeros dropped."""
    t = fmt(v, places)
    if "." in t:
        t = t.rstrip("0").rstrip(".")
    return t


def describe_json(v):
    if v is None:
        return "null"
    if isinstance(v, str):
        return '"%s"' % v
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, dict):
        return "an object"
    if isinstance(v, list):
        return "an array"
    return json.dumps(v)


def is_number(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def title_ink(v):
    """title_ink's stops as (r, g, b), or None unless it is 2 to 4 '#rrggbb' strings."""
    if not isinstance(v, list) or not 2 <= len(v) <= 4:
        return None
    stops = [theme_hex(c) for c in v]
    return None if any(c is None for c in stops) else stops


def lint_theme(data):
    """Findings for a theme dict: [{level, field, message}]. Errors block it; warnings ride along."""
    findings = []

    def err(field, message):
        findings.append({"level": "error", "field": field, "message": message})

    def warn(field, message):
        findings.append({"level": "warning", "field": field, "message": message})

    def check_range(o, key, lo, hi, fallback, label=None):
        label = label or key
        if key not in o or o[key] is None:
            return fallback
        v = o[key]
        if not is_number(v):
            err(label, "%s must be a number between %s and %s, got %s." % (label, fmt_trim(lo, 2), fmt_trim(hi, 2), describe_json(v)))
            return fallback
        if v != v or v < lo or v > hi:
            err(label, "%s must be between %s and %s, got %s." % (label, fmt_trim(lo, 2), fmt_trim(hi, 2), fmt_trim(v, 3)))
            return fallback
        return float(v)

    def check_optional_hex(o, key, label=None):
        label = label or key
        if key not in o or o[key] is None:
            return
        if theme_hex(o[key]) is None:
            err(label, "%s must be a #rrggbb color or null, got %s." % (label, describe_json(o[key])))

    if not isinstance(data, dict):
        return [{"level": "error", "field": "json", "message": "Theme JSON must be an object."}]

    name = data.get("name")
    if not isinstance(name, str):
        err("name", "name is required (1 to 12 characters, Title Case).")
    elif not name.strip():
        err("name", "name must not be empty.")
    elif len(name) > THEME_MAX_NAME:
        err("name", "name is %d characters; the strip shows 12, %d is the limit." % (len(name), THEME_MAX_NAME))
    elif any(is_control(c) for c in name):
        err("name", "name must be one line with no control characters.")

    colors = {}
    for field in THEME_COLOR_FIELDS:
        if field not in data or data[field] is None:
            err(field, "%s is required (a #rrggbb color)." % field)
            continue
        rgb = theme_hex(data[field])
        if rgb is None:
            err(field, "%s must be a #rrggbb color (six hex digits), got %s." % (field, describe_json(data[field])))
            continue
        colors[field] = rgb

    glass_alpha = check_range(data, "glass_alpha", 0, 1, 0.80)
    check_range(data, "border_alpha", 0, 1, 0.40)
    check_optional_hex(data, "border_tint")
    if data.get("accent_bloom") is not None:
        ab = data["accent_bloom"]
        if isinstance(ab, dict):
            check_range(ab, "blur", 0, 20, 4, "accent_bloom.blur")
            check_range(ab, "alpha", 0, 1, 0.45, "accent_bloom.alpha")
        else:
            err("accent_bloom", 'accent_bloom must be an object {"blur": 3-8, "alpha": 0.25-0.65}.')
    if data.get("inner_highlight") is not None:
        ih = data["inner_highlight"]
        if isinstance(ih, dict):
            if ih.get("color") is None:
                err("inner_highlight.color", "inner_highlight needs a color (#rrggbb) or the whole field set to null.")
            else:
                check_optional_hex(ih, "color", "inner_highlight.color")
            check_range(ih, "alpha", 0, 1, 0.20, "inner_highlight.alpha")
        else:
            err("inner_highlight", 'inner_highlight must be {"color": "#rrggbb", "alpha": 0.15-0.30} or null.')
    check_range(data, "card_corner_radius", 0, 24, 10)
    check_range(data, "breath_period_ms", 500, 20000, 4000)
    # The Mac's own fields.
    check_range(data, "ghost_alpha", 0, 1, 1.0)
    desc = data.get("description")
    if desc is not None:
        if not isinstance(desc, str) or len(desc) > THEME_MAX_DESCRIPTION or any(is_control(c) for c in desc):
            err("description", "description must be one line of at most %d characters, or null." % THEME_MAX_DESCRIPTION)
    mono = data.get("monospace_font")
    if mono is not None and not isinstance(mono, str):
        err("monospace_font", "monospace_font must be a string (any value turns on monospaced numbers) or null.")
    oom = data.get("opts_out_of_mica")
    if oom is not None and not isinstance(oom, bool):
        err("opts_out_of_mica", "opts_out_of_mica must be true or false, got %s." % describe_json(oom))
    opts_out = oom is True
    # Text style (item 65d).
    if data.get("title_ink") is not None and title_ink(data["title_ink"]) is None:
        err("title_ink", "title_ink must be 2 to 4 #rrggbb colors (the title's gradient, left to right), or null.")
    ts = data.get("title_style")
    if ts is not None and (not isinstance(ts, str) or font_style(ts) is None):
        err("title_style", "title_style must be one of %s, or null." % FONT_STYLES)

    if any(f["level"] == "error" for f in findings):
        return findings

    for field in ("bg", "glass", "glass_on_mica"):
        lum = luminance(colors[field])
        if lum > THEME_DARK_BASE_MAX_LUMINANCE:
            warn(field, "%s is light (luminance %s, keep it under %s); translucent glass layering does not work on light surfaces."
                 % (field, fmt(lum, 2), fmt(THEME_DARK_BASE_MAX_LUMINANCE, 2)))

    card = composite(colors["glass_on_mica"], 1.0 if opts_out else glass_alpha, THEME_DESKTOP)
    card_l = luminance(card)
    ratio = contrast(luminance(colors["text"]), card_l)
    if ratio < THEME_TEXT_CONTRAST_MIN:
        warn("text", "text reads at %s:1 on the card (needs %s:1); pick a brighter text or a darker glass_on_mica."
             % (fmt(ratio, 1), fmt(THEME_TEXT_CONTRAST_MIN, 1)))
    ratio2 = contrast(luminance(colors["text_secondary"]), card_l)
    if ratio2 < THEME_TEXT_SECONDARY_CONTRAST_MIN:
        warn("text_secondary", "text_secondary reads at %s:1 on the card (needs %s:1)."
             % (fmt(ratio2, 1), fmt(THEME_TEXT_SECONDARY_CONTRAST_MIN, 1)))
    for i, stop in enumerate(title_ink(data.get("title_ink")) or []):
        r = contrast(luminance(stop), card_l)
        if r < THEME_TEXT_CONTRAST_MIN:
            warn("title_ink", "title_ink stop %d reads at %s:1 on the card (needs %s:1); brighten it or darken glass_on_mica."
                 % (i + 1, fmt(r, 1), fmt(THEME_TEXT_CONTRAST_MIN, 1)))

    ramp = ["text", "text_secondary", "text_dim", "text_muted"]
    for i in range(1, len(ramp)):
        if luminance(colors[ramp[i]]) >= luminance(colors[ramp[i - 1]]):
            warn(ramp[i], "%s is not darker than %s; the text ramp is one hue at decreasing luminance." % (ramp[i], ramp[i - 1]))
    for i in range(1, len(ramp)):
        d = hue_distance(colors["text"], colors[ramp[i]])
        if d is not None and d > THEME_HUE_TOLERANCE:
            warn(ramp[i], "%s is a different hue from text (%s degrees apart); keep the ramp monochrome." % (ramp[i], fmt(d, 0)))

    green = theme_hex(THEME_BAR_FILL_GREEN)
    marker = colors["pace_marker"]
    hidden_green = (contrast(luminance(marker), luminance(green)) < THEME_PACE_MARKER_CONTRAST_MIN
                    and (hue_distance(marker, green) or 0) < THEME_PACE_MARKER_HUE_MIN)
    hidden_bar = (contrast(luminance(marker), luminance(colors["bar_bg"])) < THEME_PACE_MARKER_CONTRAST_MIN
                  and (hue_distance(marker, colors["bar_bg"]) or 0) < THEME_PACE_MARKER_HUE_MIN)
    if hidden_green or hidden_bar:
        warn("pace_marker", "pace_marker disappears on the %s; it should stand out on every fill by brightness or by a complementary hue."
             % ("green bar fill" if hidden_green else "empty bar"))

    sd = hue_distance(colors["accent"], colors["sparkline"])
    if sd is not None and sd > THEME_HUE_TOLERANCE:
        warn("sparkline", "sparkline is a different hue from accent (%s degrees apart); one accent hue reads as one brand." % fmt(sd, 0))
    tint = theme_hex(data.get("border_tint"))
    if tint is not None:
        td = hue_distance(colors["accent"], tint)
        if td is not None and td > THEME_HUE_TOLERANCE:
            warn("border_tint", "border_tint is a different hue from accent (%s degrees apart); tint borders with the accent or leave it null." % fmt(td, 0))

    if opts_out and glass_alpha < 1.0:
        warn("glass_alpha", "opts_out_of_mica is true, so set glass_alpha to 1.0; cards render translucent on non-Mica fallbacks otherwise.")
    return findings


def theme_slug(name):
    """Display name to file key (ThemeHandoff.Slugify): lowercase ASCII letters and digits, runs of
    anything else one hyphen, at most 40; 'theme' when nothing survives."""
    out = []
    pending = False
    for c in name.strip().lower():
        if ("a" <= c <= "z") or ("0" <= c <= "9"):
            if pending and out:
                out.append("-")
            pending = False
            out.append(c)
        else:
            pending = True
    s = "".join(out)
    if len(s) > 40:
        s = s[:40].rstrip("-")
    return s or "theme"


THEME_RESULT_FIELDS = ("status", "reason", "remedy", "key", "name", "previous_key", "saved_path",
                       "renamed_from", "findings")


def theme_refusal(reason, remedy, findings=None):
    out = {"status": "rejected", "reason": reason, "remedy": remedy}
    if findings is not None:
        out["findings"] = findings
    return out


def build_propose_theme(args, now=None, paths=None, wait=THEME_WAIT_SECONDS, poll=DESK_POLL_SECONDS,
                        sleep=time.sleep, clock=time.monotonic):
    """Lints the theme here (an instant refusal writes nothing), then hands it to the app through
    theme-request.json and waits briefly for theme-result.json. Never writes a theme."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    args = args if isinstance(args, dict) else {}
    unknown = sorted(k for k in args if k not in ("theme", "save_as", "apply"))
    if unknown:
        return theme_refusal("invalid_params", "Unknown argument(s): " + ", ".join(k[:20] for k in unknown[:5]) +
                             ". propose_theme takes theme, save_as and apply.")
    theme = args.get("theme")
    if not isinstance(theme, dict):
        return theme_refusal("invalid_params", "theme must be an object: the theme JSON per docs/themes/template.json.")
    save_as = args.get("save_as")
    if save_as is not None and (not isinstance(save_as, str) or not THEME_KEY_RE.match(save_as)):
        return theme_refusal("invalid_params", "save_as must be 1-40 lowercase letters, digits or hyphens, not starting "
                                               "with a hyphen (omit it to slug the name).")
    apply = args.get("apply", True)
    if not isinstance(apply, bool):
        return theme_refusal("invalid_params", "apply must be true or false.")
    if len(json.dumps(theme, ensure_ascii=False).encode("utf-8")) > THEME_MAX_BYTES:
        return theme_refusal("invalid_params", "theme is larger than %d KB; send only the theme's fields." % (THEME_MAX_BYTES // 1024))

    findings = lint_theme(theme)
    if any(f["level"] == "error" for f in findings):
        return theme_refusal("invalid_theme", "Fix the fields named in findings and call again.", findings)
    key = save_as or theme_slug(theme["name"])
    if key in BUILT_IN_THEME_IDS:
        return theme_refusal("reserved_name", "'%s' is a built-in theme; pick another name or pass save_as." % key, findings)

    request_id = uuid.uuid4().hex
    request = {"schema_version": 1, "id": request_id, "requested_at": iso_o(now), "theme": theme,
               "save_as": save_as, "apply": apply}
    try:
        os.makedirs(paths.support_dir, mode=0o700, exist_ok=True)
        tmp = paths.theme_request + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(request, f, ensure_ascii=False)
        os.replace(tmp, paths.theme_request)   # atomic: the app never reads half a file
    except OSError as e:
        return {"status": "error", "reason": "request_write_failed",
                "remedy": "Could not queue the request (%s)." % type(e).__name__}

    deadline = clock() + wait
    while True:
        res = read_desk_result(paths.theme_result, request_id)
        if res is not None:
            out = {k: res[k] for k in THEME_RESULT_FIELDS if k in res}
            out["request_id"] = request_id
            if "findings" not in out:
                out["findings"] = findings
            return out
        if clock() >= deadline:
            break
        sleep(poll)
    return {"status": "queued", "reason": "app_not_responding", "request_id": request_id, "name": theme["name"],
            "findings": findings,
            "remedy": "Sanduhr did not answer within %d seconds. Start Sanduhr: it picks the request up within "
                      "ten minutes of when it was made." % int(wait)}


# -- propose_now_playing_looks (item 65c) ------------------------------------------------------
#
# The looks are checked here (an instant refusal writes nothing) with the app's rules and wording
# (NowPlayingLookProposal), then handed over in now-playing-looks-request.json. The app checks them
# again, and saves them to now-playing-looks.json when the user approves (or lets Claude style
# songs directly). This server never reads what is playing.

LOOK_HEX_RE = re.compile(r"#?(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6})")


def look_hex(v):
    """'#FF2A6D', 'ff2a6d' or '#f2d' as 'ff2a6d'; None for anything else."""
    if not isinstance(v, str) or not LOOK_HEX_RE.fullmatch(v):
        return None
    h = v.lower().lstrip("#")
    return "".join(c * 2 for c in h) if len(h) == 3 else h


def look_line(v, cap):
    """A one-line string of 1 to `cap` characters, trimmed, or None."""
    if not isinstance(v, str) or any(is_control(c) for c in v):
        return None
    t = v.strip()
    return t if t and len(t) <= cap else None


def check_look(item, n):
    """(look, reasons) for one look; reasons start 'look N'."""
    if not isinstance(item, dict):
        return None, ["look %d must be an object with artist, title and colors" % n]
    reasons = []
    extra = sorted(str(k) for k in item if k not in LOOKS_FIELDS)
    if extra:
        reasons.append("look %d has an unknown field: %s" % (n, extra[0][:20]))
    artist = look_line(item.get("artist"), LOOKS_MAX_ARTIST)
    if artist is None:
        reasons.append("look %d artist must be one line of 1 to %d characters" % (n, LOOKS_MAX_ARTIST))
    title = look_line(item.get("title"), LOOKS_MAX_TITLE)
    if title is None:
        reasons.append("look %d title must be one line of 1 to %d characters" % (n, LOOKS_MAX_TITLE))
    raw = item.get("colors")
    raw = raw if isinstance(raw, list) else []
    colors = [look_hex(c) for c in raw]
    if 2 <= len(raw) <= 4 and all(colors):
        for h in colors:
            ratio = contrast(luminance(theme_hex("#" + h)), 0)
            if ratio < LOOKS_MIN_CONTRAST_ON_BLACK:
                reasons.append("look %d color #%s is too dark for the black notch (%s:1, needs %s:1)"
                               % (n, h, fmt(ratio, 1), fmt(LOOKS_MIN_CONTRAST_ON_BLACK, 1)))
    else:
        reasons.append('look %d colors must be 2 to 4 hex colors, like ["#ff2a6d", "#05d9e8"]' % n)
    font = None
    if item.get("font") is not None:
        font = font_style(item["font"]) if isinstance(item["font"], str) else None
        if font is None:
            reasons.append("look %d font must be one of: %s" % (n, FONT_STYLES))
    mood = None
    if item.get("mood") is not None:
        m = item["mood"]
        t = m.strip() if isinstance(m, str) else None
        if (t is not None and len(t) <= LOOKS_MAX_MOOD_CHARS and len(t.split()) <= LOOKS_MAX_MOOD_WORDS
                and not any(is_control(c) for c in m)):
            mood = t or None
        else:
            reasons.append("look %d mood must be at most %d words and %d characters"
                           % (n, LOOKS_MAX_MOOD_WORDS, LOOKS_MAX_MOOD_CHARS))
    if reasons:
        return None, reasons
    return {"artist": artist, "title": title, "colors": ["#" + h for h in colors], "font": font, "mood": mood}, []


def validate_looks(looks):
    """(looks, reasons): the looks cleaned, and why they are refused ([] when they may go)."""
    if not isinstance(looks, list) or not 1 <= len(looks) <= LOOKS_MAX:
        return [], ["looks must be a list of 1 to %d looks" % LOOKS_MAX]
    out, reasons = [], []
    for i, item in enumerate(looks):
        look, why = check_look(item, i + 1)
        if look is not None:
            out.append(look)
        reasons += why
    return out, reasons[:20]


def build_propose_now_playing_looks(args, now=None, paths=None, wait=LOOKS_WAIT_SECONDS, poll=DESK_POLL_SECONDS,
                                    sleep=time.sleep, clock=time.monotonic):
    """Checks the looks here (an instant refusal writes nothing), then hands them to the app through
    now-playing-looks-request.json and waits briefly for its answer. Never writes the saved looks."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    args = args if isinstance(args, dict) else {}
    unknown = sorted(str(k) for k in args if k != "looks")
    if unknown:
        return {"status": "rejected", "reasons": ["unknown argument(s): " + ", ".join(k[:20] for k in unknown[:5])]}
    looks, reasons = validate_looks(args.get("looks"))
    if reasons:
        return {"status": "rejected", "reasons": reasons}

    request_id = uuid.uuid4().hex
    request = {"schema_version": 1, "id": request_id, "requested_at": iso_o(now), "looks": looks}
    try:
        os.makedirs(paths.support_dir, mode=0o700, exist_ok=True)
        tmp = paths.looks_request + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(request, f, ensure_ascii=False)
        os.replace(tmp, paths.looks_request)   # atomic: the app never reads half a file
    except OSError as e:
        return {"status": "error", "reason": "request_write_failed",
                "remedy": "Could not queue the request (%s)." % type(e).__name__}

    deadline = clock() + wait
    while True:
        res = read_desk_result(paths.looks_result, request_id)
        if res is not None:
            out = {k: res[k] for k in ("status", "reasons", "looks_saved", "style_on") if k in res}
            out["request_id"] = request_id
            return out
        if clock() >= deadline:
            break
        sleep(poll)
    return {"status": "queued", "reason": "app_not_responding", "request_id": request_id,
            "remedy": "Sanduhr did not answer within %d seconds. Start Sanduhr: it picks the request up "
                      "within ten minutes of when it was made and shows it as a suggestion." % int(wait)}


# -- Watchers (item 66) ------------------------------------------------------------------------
#
# watch_start, watch_update and watch_end hand a request to the app through
# watch-request-<ms>-<seq>-<id>.json; the app checks it again, shows the card and deletes the file.
# Nothing is written while watchers.json (Sanduhr's switches) lacks "agents": true. The ids this
# server started are remembered for the session, so an update to an unknown id is refused here.

WATCH_STARTED = set()
WATCH_ENDED = set()
_watch_seq = [0]


def watchers_allowed(paths):
    doc = read_json(paths.watch_switch)
    return isinstance(doc, dict) and doc.get("schema_version") == 1 and doc.get("agents") is True


def watch_refusal(reason, remedy):
    return {"status": "rejected", "reason": reason, "remedy": remedy}


def watch_line(v, field, cap, required=False):
    """(clean, error): one line of at most `cap` characters."""
    if v is None:
        return None, ("%s is required" % field) if required else None
    if not isinstance(v, str):
        return None, "%s must be a string" % field
    s = v.strip()
    if required and not s:
        return None, "%s must not be empty" % field
    if len(s) > cap or any(is_control(c) for c in s):
        return None, "%s must be one line of at most %d characters" % (field, cap)
    return (s or None), None


def watch_int(v, field, lo, hi):
    if v is None:
        return None, None
    if isinstance(v, bool) or not isinstance(v, int) or not lo <= v <= hi:
        return None, "%s must be a whole number from %d to %d" % (field, lo, hi)
    return v, None


def watch_link(v):
    if v is None:
        return None, None
    if not isinstance(v, str) or len(v) > WATCH_MAX_LINK or not re.match(r"^https://[^\s/@:]+(:\d+)?(/\S*)?$", v, re.I):
        return None, "link must be an https:// link of at most %d characters, with no user or password" % WATCH_MAX_LINK
    return v, None


def claude_folder(env=None):
    """The Claude Code folder this session runs with, for the app's work tag."""
    env = os.environ if env is None else env
    v = env.get("CLAUDE_CONFIG_DIR")
    return os.path.abspath(os.path.expanduser(v)) if v else os.path.expanduser("~/.claude")


def write_watch_request(paths, doc, now):
    _watch_seq[0] += 1
    name = "%s%013d-%06d-%s.json" % (WATCH_REQUEST_PREFIX, int(now.timestamp() * 1000), _watch_seq[0], doc["id"])
    try:
        os.makedirs(paths.support_dir, mode=0o700, exist_ok=True)
        tmp = os.path.join(paths.support_dir, "." + name + ".tmp")
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(doc, f, ensure_ascii=False)
        os.replace(tmp, os.path.join(paths.support_dir, name))   # atomic: the app never reads half a file
    except OSError as e:
        return {"status": "error", "reason": "request_write_failed",
                "remedy": "Could not hand the watcher to Sanduhr (%s)." % type(e).__name__}
    return None


def watch_checks(args, allowed, paths):
    """The common refusals: arguments not an object or unknown, the switch off."""
    if not isinstance(args, dict):
        return watch_refusal("invalid_params", "Arguments must be an object.")
    unknown = sorted(k for k in args if k not in allowed)
    if unknown:
        return watch_refusal("invalid_params", "Unknown argument(s): " + ", ".join(str(k)[:20] for k in unknown[:5]) +
                             ". Takes " + ", ".join(allowed) + ".")
    if not watchers_allowed(paths):
        return watch_refusal("watchers_off", "The user has not turned on Let agents show watchers in Sanduhr "
                                             "(Settings, Integrations, Watchers). Do not retry; tell the user "
                                             "if they asked for a watcher.")
    return None


def watch_known(wid):
    if not isinstance(wid, str) or not WATCH_ID_RE.match(wid):
        return watch_refusal("invalid_params", "id must be the id watch_start returned.")
    if wid not in WATCH_STARTED:
        return watch_refusal("unknown_id", "No watcher with that id was started in this session; call watch_start.")
    if wid in WATCH_ENDED:
        return watch_refusal("ended", "That watcher has ended; call watch_start for a new one.")
    return None


def build_watch_start(args, now=None, paths=None, env=None):
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    bad = watch_checks(args, ("title", "short", "link", "total", "work"), paths)
    if bad:
        return bad
    errors = []
    title, e = watch_line(args.get("title"), "title", WATCH_MAX_TITLE, required=True)
    errors.append(e)
    short, e = watch_line(args.get("short"), "short", WATCH_MAX_SHORT)
    errors.append(e)
    link, e = watch_link(args.get("link"))
    errors.append(e)
    total, e = watch_int(args.get("total"), "total", 1, WATCH_MAX_TOTAL)
    errors.append(e)
    work = args.get("work", False)
    if not isinstance(work, bool):
        errors.append("work must be true or false")
    errors = [x for x in errors if x]
    if errors:
        return watch_refusal("invalid_params", "; ".join(errors) + ".")
    wid = "w" + uuid.uuid4().hex[:12]
    doc = {"schema_version": 1, "op": "start", "id": wid, "requested_at": iso_o(now), "title": title,
           "work": work, "folder": claude_folder(env)}
    if short is not None:
        doc["short"] = short
    if link is not None:
        doc["link"] = link
    if total is not None:
        doc["total"] = total
    failed = write_watch_request(paths, doc, now)
    if failed:
        return failed
    WATCH_STARTED.add(wid)
    return {"status": "ok", "id": wid,
            "note": "Sanduhr shows the watcher while it runs. Update it at least every 10 minutes, and end it with watch_end."}


def build_watch_update(args, now=None, paths=None):
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    bad = watch_checks(args, ("id", "done", "note", "state"), paths) or watch_known(args.get("id"))
    if bad:
        return bad
    errors = []
    done, e = watch_int(args.get("done"), "done", 0, WATCH_MAX_TOTAL)
    errors.append(e)
    note, e = watch_line(args.get("note"), "note", WATCH_MAX_NOTE)
    errors.append(e)
    state = args.get("state")
    if state is not None and state not in ("running", "waiting"):
        errors.append("state must be running or waiting")
    errors = [x for x in errors if x]
    if errors:
        return watch_refusal("invalid_params", "; ".join(errors) + ".")
    doc = {"schema_version": 1, "op": "update", "id": args["id"], "requested_at": iso_o(now)}
    if done is not None:
        doc["done"] = done
    if note is not None:
        doc["note"] = note
    if state is not None:
        doc["state"] = state
    return write_watch_request(paths, doc, now) or {"status": "ok", "id": args["id"]}


def build_watch_end(args, now=None, paths=None):
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    bad = watch_checks(args, ("id", "result", "note"), paths) or watch_known(args.get("id"))
    if bad:
        return bad
    errors = []
    result_ = args.get("result")
    if result_ not in ("passed", "failed"):
        errors.append("result must be passed or failed")
    note, e = watch_line(args.get("note"), "note", WATCH_MAX_NOTE)
    errors.append(e)
    errors = [x for x in errors if x]
    if errors:
        return watch_refusal("invalid_params", "; ".join(errors) + ".")
    doc = {"schema_version": 1, "op": "end", "id": args["id"], "requested_at": iso_o(now), "result": result_}
    if note is not None:
        doc["note"] = note
    failed = write_watch_request(paths, doc, now)
    if failed:
        return failed
    WATCH_ENDED.add(args["id"])
    return {"status": "ok", "id": args["id"]}


# -- protocol ----------------------------------------------------------------------------

def write(frame):
    sys.stdout.write(json.dumps(frame, separators=(",", ":")) + "\n")  # ASCII-only by default
    sys.stdout.flush()


def result(mid, res):
    if mid is not None:
        write({"jsonrpc": "2.0", "id": mid, "result": res})


def error(mid, code, message):
    write({"jsonrpc": "2.0", "id": mid, "error": {"code": code, "message": message}})


# -- propose_mod and get_mod_status (item 75, slice G) ------------------------------------------
#
# The files arrive inline (no tool takes a path) and are checked here for shape only; an instant
# refusal writes nothing. A clean proposal goes to the app in mod-request.json; the app checks it
# again, stages the files read-only and asks the user, answering pending_review in mod-result.json
# and each decision in mod-proposals.json (names and statuses, never file contents). Nothing is
# written while mods-agents.json (Sanduhr's switch) lacks "propose": true. This server never
# writes a mod's files anywhere.

def mods_allowed(paths):
    doc = read_json(paths.mod_switch)
    return isinstance(doc, dict) and doc.get("schema_version") == 1 and doc.get("propose") is True


MOD_SWITCHED_OFF = {"status": "rejected", "reason": "switched_off",
                    "remedy": "The user hasn't let agents propose mods. Tell them it is in Sanduhr, Mods & Config, "
                              "New Mod, From Claude: Let agents propose mods."}


def mod_path_problem(path):
    """Why a file path can't be part of a mod, or None."""
    if not isinstance(path, str) or not path or len(path) > MOD_MAX_PATH or not MOD_PATH_RE.match(path):
        return "a path must be relative, of letters, digits, '.', '_', '-' and '/' (at most %d characters)" % MOD_MAX_PATH
    parts = path.split("/")
    if any(p in (".", "..") for p in parts):
        return "a path must not hold '.' or '..'"
    if any(p.startswith(".") and p != ".claude-plugin" for p in parts):
        return "only .claude-plugin may start with a dot"
    if path.startswith(".claude-plugin/types/"):
        return "Claude Code writes .claude-plugin/types itself; leave it out"
    if not path.lower().endswith(MOD_EXTENSIONS):
        return "files must end in " + " ".join(MOD_EXTENSIONS)
    return None


def check_mod(args):
    """The proposal's problems (empty when it is good) and its clean form."""
    reasons = []
    unknown = sorted(k for k in args if k not in ("name", "version", "summary", "files"))
    if unknown:
        reasons.append("unknown argument(s): " + ", ".join(k[:20] for k in unknown[:5]))
    name = args.get("name")
    if not isinstance(name, str) or not MOD_NAME_RE.match(name):
        reasons.append("name must be 1-40 lowercase letters, digits or hyphens, not starting with a hyphen")
        name = None
    elif name in MOD_RESERVED:
        reasons.append("'%s' is Sanduhr's own mod; pick another name" % name)
    version = args.get("version")
    if version is not None and (not isinstance(version, str) or len(version) > MOD_MAX_VERSION
                                or any(is_control(c) for c in version)):
        reasons.append("version must be one line of at most %d characters" % MOD_MAX_VERSION)
    summary = args.get("summary")
    if not isinstance(summary, str) or not summary.strip() or len(summary) > MOD_MAX_SUMMARY \
            or any(is_control(c) for c in summary):
        reasons.append("summary must be one line of 1 to %d characters" % MOD_MAX_SUMMARY)
    files = args.get("files")
    clean = []
    if not isinstance(files, list) or not 1 <= len(files) <= MOD_MAX_FILES:
        reasons.append("files must be a list of 1 to %d {path, text}" % MOD_MAX_FILES)
        files = []
    seen = set()
    total = 0
    for f in files:
        if not isinstance(f, dict) or sorted(f) != ["path", "text"]:
            reasons.append("each file is exactly {path, text}")
            continue
        path, text = f["path"], f["text"]
        problem = mod_path_problem(path)
        if problem:
            reasons.append("%s: %s" % (str(path)[:60], problem))
            continue
        if path.lower() in seen:
            reasons.append("%s is there twice" % path)
            continue
        seen.add(path.lower())
        if not isinstance(text, str) or "\x00" in text:
            reasons.append("%s: text must be a string without NUL characters" % path)
            continue
        try:
            size = len(text.encode("utf-8"))
        except UnicodeEncodeError:
            reasons.append("%s: text is not valid UTF-8" % path)
            continue
        if size > MOD_MAX_FILE_BYTES:
            reasons.append("%s is larger than %d KB" % (path, MOD_MAX_FILE_BYTES // 1024))
            continue
        total += size
        clean.append({"path": path, "text": text})
    if total > MOD_MAX_BYTES:
        reasons.append("the files are larger than %d KB in all" % (MOD_MAX_BYTES // 1024))
    manifest = next((f for f in clean if f["path"] == ".claude-plugin/plugin.json"), None)
    if manifest is None:
        if files:
            reasons.append(".claude-plugin/plugin.json is required")
    else:
        try:
            doc = json.loads(manifest["text"])
        except ValueError:
            doc = None
        if not isinstance(doc, dict):
            reasons.append(".claude-plugin/plugin.json must be a JSON object")
        elif name and doc.get("name") != name:
            reasons.append("plugin.json's name must be '%s'" % name)
    return reasons, {"name": name, "version": version.strip() if isinstance(version, str) and version.strip() else None,
                     "summary": summary.strip() if isinstance(summary, str) else "", "files": clean}


def build_propose_mod(args, now=None, paths=None, wait=MOD_WAIT_SECONDS, poll=DESK_POLL_SECONDS,
                      sleep=time.sleep, clock=time.monotonic, env=None):
    """Checks the proposal here, then hands it to the app through mod-request.json and waits
    briefly for mod-result.json. Never writes a mod's files."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    args = args if isinstance(args, dict) else {}
    if not mods_allowed(paths):
        return dict(MOD_SWITCHED_OFF)
    reasons, mod = check_mod(args)
    if reasons:
        return {"status": "rejected", "reason": "invalid_mod", "reasons": reasons[:20],
                "remedy": "Fix what reasons names and call again."}
    request_id = uuid.uuid4().hex
    request = {"schema_version": 1, "id": request_id, "requested_at": iso_o(now)}
    request.update(mod)
    # The folder whose session proposes it, by name only, so Try in a Session starts Claude Code there.
    folder = os.path.basename(claude_folder(env).rstrip("/"))
    if MOD_FOLDER_RE.match(folder):
        request["folder"] = folder
    try:
        os.makedirs(paths.support_dir, mode=0o700, exist_ok=True)
        tmp = paths.mod_request + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(request, f, ensure_ascii=False)
        os.replace(tmp, paths.mod_request)   # atomic: the app never reads half a file
    except OSError as e:
        return {"status": "error", "reason": "request_write_failed",
                "remedy": "Could not queue the request (%s)." % type(e).__name__}
    deadline = clock() + wait
    while True:
        res = read_desk_result(paths.mod_result, request_id)
        if res is not None:
            out = {k: res[k] for k in ("status", "reason", "reasons", "remedy", "name", "version") if k in res}
            out["request_id"] = request_id
            return out
        if clock() >= deadline:
            break
        sleep(poll)
    return {"status": "queued", "reason": "app_not_responding", "request_id": request_id, "name": mod["name"],
            "remedy": "Sanduhr did not answer within %d seconds. Start Sanduhr: it picks the request up within "
                      "ten minutes of when it was made." % int(wait)}


def read_catalog(paths):
    """The app's mods-catalog.json, cleaned: (folders, mods), or None when it can't be read."""
    doc = read_json(paths.mod_catalog)
    if not isinstance(doc, dict) or doc.get("schema_version") != 1:
        return None
    folders = [f for f in doc.get("folders") or [] if isinstance(f, str) and MOD_FOLDER_RE.match(f)]
    mods = []
    for m in doc.get("mods") or []:
        if not isinstance(m, dict) or not isinstance(m.get("name"), str) or not MOD_NAME_RE.match(m["name"]):
            continue
        where = m.get("folders") if isinstance(m.get("folders"), dict) else {}
        out = {"name": m["name"],
               "origin": m.get("origin") if m.get("origin") in ("session", "proposed") else "session",
               "folders": {f: where[f] for f in folders if where.get(f) in MOD_STATES}}
        for k in ("version", "description"):
            if isinstance(m.get(k), str) and m[k]:
                out[k] = m[k][:300]
        mods.append(out)
    return folders, mods


def build_list_catalog(paths=None):
    paths = paths or Paths()
    if not mods_allowed(paths):
        return dict(MOD_SWITCHED_OFF)
    cat = read_catalog(paths)
    if cat is None:
        return {"status": "ok", "folders": [], "mods": [],
                "remedy": "Sanduhr hasn't listed its kept mods yet: start Sanduhr."}
    folders, mods = cat
    return {"status": "ok", "folders": folders, "mods": mods}


def build_propose_install(args, now=None, paths=None, wait=MOD_WAIT_SECONDS, poll=DESK_POLL_SECONDS,
                          sleep=time.sleep, clock=time.monotonic):
    """Checks the request against the catalog here, then hands it to the app through
    mod-install-request.json. Never writes a settings file."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    args = args if isinstance(args, dict) else {}
    if not mods_allowed(paths):
        return dict(MOD_SWITCHED_OFF)
    name, folder = args.get("name"), args.get("folder")
    if sorted(args) != ["folder", "name"] or not isinstance(name, str) or not MOD_NAME_RE.match(name) \
            or not isinstance(folder, str) or not MOD_FOLDER_RE.match(folder):
        return {"status": "rejected", "reason": "invalid_params",
                "remedy": "Pass name (a kept mod's) and folder (.claude or .claude-<name>), as list_catalog gives them."}
    cat = read_catalog(paths)
    if cat is not None:
        folders, mods = cat
        mod = next((m for m in mods if m["name"] == name), None)
        if mod is None:
            return {"status": "rejected", "reason": "not_kept",
                    "remedy": "The user keeps no mod named '%s'. Propose it with propose_mod first." % name}
        if folder not in folders:
            return {"status": "rejected", "reason": "unknown_folder",
                    "remedy": "Sanduhr knows no Claude Code folder named '%s'; list_catalog names them." % folder}
        if mod["folders"].get(folder) == "on":
            return {"status": "rejected", "reason": "already_on", "remedy": "%s is on in %s already." % (name, folder)}
    request_id = uuid.uuid4().hex
    request = {"schema_version": 1, "id": request_id, "requested_at": iso_o(now), "name": name, "folder": folder}
    try:
        os.makedirs(paths.support_dir, mode=0o700, exist_ok=True)
        tmp = paths.mod_install_request + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(request, f, ensure_ascii=False)
        os.replace(tmp, paths.mod_install_request)
    except OSError as e:
        return {"status": "error", "reason": "request_write_failed",
                "remedy": "Could not queue the request (%s)." % type(e).__name__}
    deadline = clock() + wait
    while True:
        res = read_desk_result(paths.mod_install_result, request_id)
        if res is not None:
            out = {k: res[k] for k in ("status", "reason", "reasons", "remedy", "name", "folder") if k in res}
            out["request_id"] = request_id
            return out
        if clock() >= deadline:
            break
        sleep(poll)
    return {"status": "queued", "reason": "app_not_responding", "request_id": request_id,
            "remedy": "Sanduhr did not answer within %d seconds. Start Sanduhr: it picks the request up within "
                      "ten minutes of when it was made." % int(wait)}


def build_get_mod_status(args, paths=None):
    paths = paths or Paths()
    args = args if isinstance(args, dict) else {}
    if not mods_allowed(paths):
        return dict(MOD_SWITCHED_OFF)
    rid = args.get("request_id")
    if sorted(args) != ["request_id"] or not isinstance(rid, str) or not MOD_ID_RE.match(rid):
        return {"status": "rejected", "reason": "invalid_params",
                "remedy": "Pass request_id: the 32 hex characters propose_mod returned."}
    doc = read_json(paths.mod_status)
    items = doc.get("proposals") if isinstance(doc, dict) and doc.get("schema_version") == 1 else None
    for p in items if isinstance(items, list) else []:
        if isinstance(p, dict) and p.get("id") == rid:
            out = {k: p[k] for k in ("status", "kind", "name", "version", "folder", "reasons", "decided_at") if k in p}
            out["request_id"] = rid
            return out
    return {"status": "unknown", "request_id": rid,
            "remedy": "Sanduhr has no proposal with that id: it was never received, or is old enough to be dropped."}


# -- propose_config (item 76, slice K) ----------------------------------------------------------
#
# Shape only here, as for propose_mod: the app checks again, scans every file and value for secrets,
# and opens it as an import the user reviews. Handed over in config-request.json; the decision is
# listed in mod-proposals.json with kind "config", so get_mod_status answers for it.

def check_config(args):
    """The proposal's problems (empty when it is good) and its clean form."""
    reasons = []
    unknown = sorted(k for k in args if k not in ("folder", "summary", "files", "settings", "mcp_servers"))
    if unknown:
        reasons.append("unknown argument(s): " + ", ".join(k[:20] for k in unknown[:5]))
    folder = args.get("folder")
    if not isinstance(folder, str) or not MOD_FOLDER_RE.match(folder):
        reasons.append("folder must be a Claude Code folder's name, as list_catalog gives it (.claude-personal)")
    summary = args.get("summary")
    if not isinstance(summary, str) or not summary.strip() or len(summary) > MOD_MAX_SUMMARY \
            or any(is_control(c) for c in summary):
        reasons.append("summary must be one line of 1 to %d characters" % MOD_MAX_SUMMARY)
    files = args.get("files", [])
    clean_files = []
    if not isinstance(files, list) or len(files) > MOD_MAX_FILES:
        reasons.append("files must be a list of at most %d {path, text}" % MOD_MAX_FILES)
        files = []
    seen, total = set(), 0
    for f in files:
        if not isinstance(f, dict) or sorted(f) != ["path", "text"]:
            reasons.append("each file is exactly {path, text}")
            continue
        path, text = f["path"], f["text"]
        if not isinstance(path, str) or len(path) > MOD_MAX_PATH or not CONFIG_FILE_RE.match(path) \
                or any(p in (".", "..") or p.startswith(".") for p in path.split("/")):
            reasons.append("%s: a path is CLAUDE.md, agents/<name>.md, commands/<name>.md, output-styles/<name>.md "
                           "or skills/<name>/<file>" % str(path)[:60])
            continue
        if path.lower() in seen:
            reasons.append("%s is there twice" % path)
            continue
        seen.add(path.lower())
        if not isinstance(text, str) or "\x00" in text:
            reasons.append("%s: text must be a string without NUL characters" % path)
            continue
        try:
            size = len(text.encode("utf-8"))
        except UnicodeEncodeError:
            reasons.append("%s: text is not valid UTF-8" % path)
            continue
        if size > MOD_MAX_FILE_BYTES:
            reasons.append("%s is larger than %d KB" % (path, MOD_MAX_FILE_BYTES // 1024))
            continue
        total += size
        clean_files.append({"path": path, "text": text})
    if total > MOD_MAX_BYTES:
        reasons.append("the files are larger than %d KB in all" % (MOD_MAX_BYTES // 1024))
    settings = args.get("settings", {})
    if not isinstance(settings, dict):
        reasons.append("settings must be an object")
        settings = {}
    other = sorted(k for k in settings if k not in CONFIG_SETTINGS_KEYS)
    if other:
        reasons.append("settings may hold only " + ", ".join(CONFIG_SETTINGS_KEYS) + "; not " + ", ".join(k[:30] for k in other[:5]))
    elif len(json.dumps(settings)) > CONFIG_MAX_SETTINGS_BYTES:
        reasons.append("settings are larger than %d KB" % (CONFIG_MAX_SETTINGS_BYTES // 1024))
    servers = args.get("mcp_servers", {})
    if not isinstance(servers, dict) or len(servers) > CONFIG_MAX_SERVERS:
        reasons.append("mcp_servers must be an object of at most %d servers" % CONFIG_MAX_SERVERS)
        servers = {}
    for name, config in servers.items():
        if not CONFIG_SERVER_RE.match(name) or name == "sanduhr":
            reasons.append("%s: a server name is 1-64 letters, digits, '_' or '-', and not sanduhr" % name[:40])
            continue
        if not isinstance(config, dict) or not (isinstance(config.get("command"), str) or isinstance(config.get("url"), str)):
            reasons.append("%s: a server is an object with a command or a url" % name)
            continue
        for key in ("env", "headers"):
            values = config.get(key, {})
            if not isinstance(values, dict) or any(not isinstance(v, str) or not CONFIG_REF_RE.match(v) for v in values.values()):
                reasons.append("%s: every %s value must be a ${NAME} reference, never the value" % (name, key))
    if not reasons and not (clean_files or settings or servers):
        reasons.append("propose at least one file, setting or MCP server")
    return reasons, {"folder": folder, "summary": summary.strip() if isinstance(summary, str) else "",
                     "files": clean_files, "settings": settings, "mcp_servers": servers}


def build_propose_config(args, now=None, paths=None, wait=MOD_WAIT_SECONDS, poll=DESK_POLL_SECONDS,
                         sleep=time.sleep, clock=time.monotonic):
    """Checks the proposal's shape here, then hands it to the app through config-request.json and
    waits briefly for config-result.json. Never writes a Claude Code folder."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    args = args if isinstance(args, dict) else {}
    if not mods_allowed(paths):
        return dict(MOD_SWITCHED_OFF)
    reasons, config = check_config(args)
    if reasons:
        return {"status": "rejected", "reason": "invalid_config", "reasons": reasons[:20],
                "remedy": "Fix what reasons names and call again."}
    if config["folder"] is not None:
        cat = read_catalog(paths)
        if cat is not None and config["folder"] not in cat[0]:
            return {"status": "rejected", "reason": "unknown_folder",
                    "remedy": "Sanduhr knows no Claude Code folder named '%s'; list_catalog names them." % config["folder"]}
    request_id = uuid.uuid4().hex
    request = {"schema_version": 1, "id": request_id, "requested_at": iso_o(now)}
    request.update(config)
    try:
        os.makedirs(paths.support_dir, mode=0o700, exist_ok=True)
        tmp = paths.config_request + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(request, f, ensure_ascii=False)
        os.replace(tmp, paths.config_request)
    except OSError as e:
        return {"status": "error", "reason": "request_write_failed",
                "remedy": "Could not queue the request (%s)." % type(e).__name__}
    deadline = clock() + wait
    while True:
        res = read_desk_result(paths.config_result, request_id)
        if res is not None:
            out = {k: res[k] for k in ("status", "reason", "reasons", "remedy", "folder") if k in res}
            out["request_id"] = request_id
            return out
        if clock() >= deadline:
            break
        sleep(poll)
    return {"status": "queued", "reason": "app_not_responding", "request_id": request_id, "folder": config["folder"],
            "remedy": "Sanduhr did not answer within %d seconds. Start Sanduhr: it picks the request up within "
                      "ten minutes of when it was made." % int(wait)}


# -- propose_widget (2.36.0): widgets made with Claude ---------------------------------------
#
# A port of Windows' WidgetProposal.Build (and its Check) and ToolLogic.BuildProposeWidget; the app's
# Swift WidgetProposal is the third copy, and Tests/SanduhrTests/Fixtures/widget-proposals/ holds the
# arguments both this file and the Swift build are held to. The pack is built in memory from the tool's
# arguments (pack.json from the given fields, the id namespaced my-, a LICENSE text, the kind's JSON
# files), checked with the vendored widgets/validate.py in strict mode (its trademark rule included),
# and only then handed over in widget-request.json. This server never installs anything and never
# touches the network.

WIDGET_ARGS = ("kind", "pack", "sprite", "sheets", "palettes", "effects", "note")
WIDGET_PACK_ARGS = ("id", "name", "description", "version", "author", "license")
WIDGET_KINDS = ("sprite", "palette", "effects")
WIDGET_LICENSES = ("CC0-1.0", "CC-BY-4.0", "MIT", "Apache-2.0", "BSD-3-Clause", "ISC")
WIDGET_STATUSES = ("previewing", "applied", "rejected")
WIDGET_SANDUHR_MIN = "3.8.0"
WIDGET_PACK_ID_RE = re.compile(r"[a-z][a-z0-9]*(-[a-z0-9]+)*")


class WidgetValidatorMissing(Exception):
    """widgets/validate.py is not beside this script (a copy made without it)."""


_widget_validator = []


def widget_validator():
    """The vendored validate.py, loaded once from widgets/validate.py beside this script (the folder
    this file really lives in, so a link to it finds it too). Raises WidgetValidatorMissing."""
    if _widget_validator:
        return _widget_validator[0]
    path = os.path.join(os.path.dirname(os.path.realpath(__file__)), "widgets", "validate.py")
    try:
        import importlib.util
        spec = importlib.util.spec_from_file_location("sanduhr_widget_validate", path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
    except (OSError, ImportError, AttributeError, SyntaxError) as e:
        raise WidgetValidatorMissing(type(e).__name__)
    _widget_validator.append(module)
    return module


def u16(s):
    """UTF-16 code units of s, as bytes (C#'s string order and length)."""
    return s.encode("utf-16-be", "surrogatepass")


def u16len(s):
    return len(u16(s)) // 2


def ordinal(items):
    """Sorted as C#'s StringComparer.Ordinal does: by UTF-16 code units."""
    return sorted(items, key=u16)


def clip16(s, cap):
    """s cut to cap UTF-16 units with '...' after, as the C# prints it."""
    if u16len(s) <= cap:
        return s
    return u16(s)[:2 * cap].decode("utf-16-be", "replace") + "..."


def widget_utf8(text):
    """UTF-8 bytes of text; a lone surrogate becomes U+FFFD, as .NET's encoder does."""
    try:
        return text.encode("utf-8")
    except UnicodeEncodeError:
        return u16(text).decode("utf-16-be", "replace").encode("utf-8")


def widget_quote(s):
    """A JSON string as System.Text.Json's default encoder writes it: every non-ASCII character as
    \\uXXXX (UTF-16 units), and < > & ' + " and the backtick escaped too."""
    out = ['"']
    shorts = {0x08: "\\b", 0x09: "\\t", 0x0A: "\\n", 0x0C: "\\f", 0x0D: "\\r", 0x5C: "\\\\"}
    b = u16(s)
    for i in range(0, len(b), 2):
        unit = (b[i] << 8) | b[i + 1]
        if unit in shorts:
            out.append(shorts[unit])
        elif 0x20 <= unit <= 0x7E and chr(unit) not in "\"&'+<>`":
            out.append(chr(unit))
        else:
            out.append("\\u%04X" % unit)
    out.append('"')
    return "".join(out)


def widget_json(value, indent=None, depth=0):
    """JSON as .NET's JsonObject.ToJsonString writes it: keys in order; compact, or (indent) two
    spaces, ': ' and \\n line ends. A number is written as Python read it (the source text is gone
    after json.loads, so 0.50 comes out 0.5); a number JSON cannot hold raises ValueError."""
    def nl(d):
        return "" if indent is None else "\n" + indent * d
    if value is None:
        return "null"
    if value is True:
        return "true"
    if value is False:
        return "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        if not math.isfinite(value):
            raise ValueError("number out of range")
        return repr(value)
    if isinstance(value, str):
        return widget_quote(value)
    if isinstance(value, list):
        if not value:
            return "[]"
        items = [nl(depth + 1) + widget_json(v, indent, depth + 1) for v in value]
        return "[" + ",".join(items) + nl(depth) + "]"
    if isinstance(value, dict):
        if not value:
            return "{}"
        sep = ":" if indent is None else ": "
        items = [nl(depth + 1) + widget_quote(k) + sep + widget_json(v, indent, depth + 1) for k, v in value.items()]
        return "{" + ",".join(items) + nl(depth) + "}"
    raise ValueError("not JSON")


def widget_reason(field, message):
    return {"field": field, "message": message}


def widget_str(v):
    return v if isinstance(v, str) else None


def widget_namespaced(pack_id):
    return pack_id if pack_id.startswith("my-") else "my-" + pack_id


def widget_license_text(spdx, author, year):
    """The LICENSE a Claude-made pack carries for spdx; each text holds the phrase the validator looks for."""
    holder = "Copyright (c) %d %s" % (year, author)
    if spdx == "MIT":
        return ("MIT License\n\n" + holder + "\n\n"
                "Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated "
                "documentation files (the \"Software\"), to deal in the Software without restriction, including without limitation "
                "the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to "
                "permit persons to whom the Software is furnished to do so, subject to the following conditions:\n\n"
                "The above copyright notice and this permission notice shall be included in all copies or substantial portions of the "
                "Software.\n\n"
                "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE "
                "WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR "
                "COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR "
                "OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.\n")
    if spdx == "ISC":
        return ("ISC License\n\n" + holder + "\n\n"
                "Permission to use, copy, modify, and/or distribute this software for any purpose with or without fee is hereby "
                "granted, provided that the above copyright notice and this permission notice appear in all copies.\n\n"
                "THE SOFTWARE IS PROVIDED \"AS IS\" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL "
                "IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, "
                "INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN "
                "AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR "
                "PERFORMANCE OF THIS SOFTWARE.\n")
    if spdx == "BSD-3-Clause":
        return ("BSD 3-Clause License\n\n" + holder + "\n\n"
                "Redistribution and use in source and binary forms, with or without modification, are permitted provided that the "
                "following conditions are met:\n\n"
                "1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following "
                "disclaimer.\n\n"
                "2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following "
                "disclaimer in the documentation and/or other materials provided with the distribution.\n\n"
                "3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote "
                "products derived from this software without specific prior written permission.\n\n"
                "THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS \"AS IS\" AND ANY EXPRESS OR IMPLIED WARRANTIES, "
                "INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE "
                "DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, "
                "SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF "
                "THE POSSIBILITY OF SUCH DAMAGE.\n")
    if spdx == "Apache-2.0":
        return (holder + "\n\n"
                "Licensed under the Apache License, Version 2.0 (the \"License\"); you may not use this file except in compliance "
                "with the License. You may obtain a copy of the License at\n\n    http://www.apache.org/licenses/LICENSE-2.0\n\n"
                "Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on "
                "an \"AS IS\" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the License for the "
                "specific language governing permissions and limitations under the License.\n")
    if spdx == "CC-BY-4.0":
        return (holder + "\n\n"
                "This work is licensed under the Creative Commons Attribution 4.0 International License (CC BY 4.0). You are free "
                "to share and adapt it for any purpose, provided you give appropriate credit, link to the license and indicate if "
                "changes were made.\n\nThe full license text: https://creativecommons.org/licenses/by/4.0/legalcode\n")
    return ("CC0 1.0 Universal\n\n" + holder + "\n\n"
            "To the extent possible under law, the author has waived all copyright and related or neighboring rights to this "
            "work, dedicating it to the public domain worldwide. This work is distributed without any warranty.\n\n"
            "The full legal code: https://creativecommons.org/publicdomain/zero/1.0/legalcode\n")


def widget_sheet_paths(sprite):
    """Every sheet path sprite.json names (the top-level sheet and each stage's)."""
    out = []
    if widget_str(sprite.get("sheet")) is not None:
        out.append(sprite["sheet"])
    if isinstance(sprite.get("stages"), list):
        for st in sprite["stages"]:
            if isinstance(st, dict) and widget_str(st.get("sheet")) is not None:
                out.append(st["sheet"])
    return out


def widget_build_sprite(args, files, reasons):
    sprite = args.get("sprite")
    if not isinstance(sprite, dict):
        reasons.append(widget_reason("sprite", "must be an object: sprite.json (schema_version 2) with its stages or sheet, animations, moods, triggers and roam"))
        return
    copy = dict(sprite)
    if copy.get("schema_version") is None:
        copy["schema_version"] = 2
    for path in widget_sheet_paths(copy):
        if path.lower().endswith(".png"):
            reasons.append(widget_reason("sprite", "names the PNG sheet %s; Claude never supplies an image. Draw it as a .json pixel sheet in sheets" % clip16(path, 40)))
    files["sprite.json"] = widget_utf8(widget_json(copy, "  ") + "\n")

    sheets = args.get("sheets")
    if not isinstance(sheets, dict) or len(sheets) == 0:
        reasons.append(widget_reason("sheets", "must be an object of pixel sheets: path (ending .json) to {palette, frame_w, frame_h, frames}"))
        return
    if len(sheets) > 6:
        reasons.append(widget_reason("sheets", "at most 6 pixel sheets (one per stage)"))
    validate = widget_validator()
    for path, sheet in sheets.items():
        if not path.endswith(".json") or not validate.safe_rel_path(path) or path == "sprite.json":
            reasons.append(widget_reason("sheets", "%s: a sheet is a .json pixel sheet with a safe relative path (no PNG, no font)" % clip16(path, 40)))
            continue
        if not isinstance(sheet, dict):
            reasons.append(widget_reason("sheets", "%s: must be an object {palette, frame_w, frame_h, frames}" % clip16(path, 40)))
            continue
        files[path] = widget_utf8(widget_json(sheet, "  ") + "\n")


def widget_build_list(given, key, file, files, reasons):
    """palettes.json or effects.json: the object as given, or a bare list wrapped as {schema_version: 1, key: list}."""
    if isinstance(given, list):
        doc = {"schema_version": 1, key: given}
    elif isinstance(given, dict):
        doc = dict(given)
        if doc.get("schema_version") is None:
            doc["schema_version"] = 1
    else:
        reasons.append(widget_reason(key, "must be %s's object {schema_version: 1, %s: [...]} or the list alone" % (file, key)))
        return
    files[file] = widget_utf8(widget_json(doc, "  ") + "\n")


def widget_check(files, expected_id):
    """The rules a Claude-made pack meets, on its files (path to bytes): JSON and the LICENSE only (no PNG,
    no font, nothing else), the id namespaced my- and equal to expected_id, and the vendored validator in
    strict mode (warnings count as errors; the trademark rule is in it). Returns (manifest, reasons).

    The validator reads a folder, so the files go to a temporary one named for the id for the length of
    the check and nothing else is kept. Raises WidgetValidatorMissing."""
    reasons = []
    for rel in ordinal(files):
        if rel in ("pack.json", "LICENSE"):
            continue
        if not rel.endswith(".json"):
            reasons.append(widget_reason("files", "%s: a Claude-made pack holds JSON only; no PNG, no font, nothing else" % clip16(rel, 40)))
    if expected_id is None or not expected_id.startswith("my-"):
        reasons.append(widget_reason("pack.id", "a Claude-made pack's id starts with my-"))
    if reasons:
        return None, reasons

    validate = widget_validator()
    import tempfile
    # The folder is named for the id (the validator compares them); an id that is not a folder-safe
    # kebab string fails the validator's own id rule whatever the folder is called.
    folder = expected_id if len(expected_id) <= 40 and WIDGET_PACK_ID_RE.fullmatch(expected_id) else "pack"
    with tempfile.TemporaryDirectory(prefix="sanduhr-widget-") as tmp:
        root = os.path.join(tmp, folder)
        try:
            for rel in ordinal(files):
                dest = os.path.join(root, *rel.split("/"))
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                with open(dest, "wb") as f:
                    f.write(files[rel])
        except (OSError, ValueError):
            return None, [widget_reason("files", "the pack's file paths clash (a file is also a folder of another)")]
        report = validate.validate_pack(root, label="pack")
    errors = list(report.errors) + list(report.warnings)
    if errors:
        return None, [widget_reason("pack", e) for e in errors[:24]]
    try:
        manifest = json.loads(files["pack.json"].decode("utf-8"))
    except (ValueError, UnicodeDecodeError, KeyError):
        return None, [widget_reason("pack", "pack.json is not readable")]
    if manifest.get("kind") not in WIDGET_KINDS:
        return None, [widget_reason("kind", "a Claude-made pack is a sprite, a palette or effects")]
    return manifest, []


def build_widget(args, now):
    """Builds and validates the pack the tool's arguments describe. Returns {"pack": ..., "reasons": []}
    where pack is {"id", "kind", "name", "files": {path: bytes}, "manifest": {...}}, or pack None and the
    reasons ({field, message}) it was refused with. now stamps the LICENSE year (UTC)."""
    args = args if isinstance(args, dict) else {}
    reasons = []
    unknown = ordinal(k for k in args if k not in WIDGET_ARGS)
    if unknown:
        reasons.append(widget_reason("arguments", "unknown argument(s): " + ", ".join(clip16(k, 24) for k in unknown[:5])
                                     + ". The arguments are kind, pack, sprite, sheets, palettes, effects and note. Claude never supplies a PNG or a font."))

    kind = widget_str(args.get("kind"))
    if kind is None:
        reasons.append(widget_reason("kind", "must be one of sprite, palette, effects"))
    elif kind == "theme":
        reasons.append(widget_reason("kind", "a theme goes through propose_theme (it previews and saves the widget theme the same way); "
                                             "propose_widget makes sprite, palette and effects packs"))
    elif kind == "font":
        reasons.append(widget_reason("kind", "fonts are binaries and are never proposed; the user installs a font pack from the catalog"))
    elif kind not in WIDGET_KINDS:
        reasons.append(widget_reason("kind", "must be one of sprite, palette, effects"))

    if args.get("note") is not None:
        note = widget_str(args["note"])
        if note is None or u16len(note) > 200 or any(unicodedata.category(c) == "Cc" for c in note):
            reasons.append(widget_reason("note", "must be one line of at most 200 characters"))

    # pack.json fields
    pid = name = description = None
    version, author, lic = "1.0.0", "Made here", "CC0-1.0"
    pack = args.get("pack")
    if not isinstance(pack, dict):
        reasons.append(widget_reason("pack", "must be an object: {id, name, description, version?, author?, license?}"))
    else:
        extra = ordinal(k for k in pack if k not in WIDGET_PACK_ARGS)
        if extra:
            reasons.append(widget_reason("pack", "unknown key(s): " + ", ".join(clip16(k, 24) for k in extra[:5])
                                         + ". pack.json's files, kind, schema_version and sanduhr_min are written by Sanduhr."))
        pid = widget_str(pack.get("id"))
        if pid is None:
            reasons.append(widget_reason("pack.id", "must be a lowercase kebab-case string; Sanduhr adds the my- prefix"))
        else:
            pid = widget_namespaced(pid)
        name = widget_str(pack.get("name"))
        if name is None:
            reasons.append(widget_reason("pack.name", "must be a string of 1 to 40 characters"))
        description = widget_str(pack.get("description"))
        if description is None:
            reasons.append(widget_reason("pack.description", "must be a string of 1 to 200 characters"))
        if pack.get("version") is not None:
            version = widget_str(pack["version"])
            if version is None:
                reasons.append(widget_reason("pack.version", "must be MAJOR.MINOR.PATCH"))
        if pack.get("author") is not None:
            author = widget_str(pack["author"])
            if author is None:
                reasons.append(widget_reason("pack.author", "must be a string of 1 to 80 characters"))
        if pack.get("license") is not None:
            lic = widget_str(pack["license"])
            if lic is None or lic not in WIDGET_LICENSES:
                reasons.append(widget_reason("pack.license", "must be one of " + ", ".join(WIDGET_LICENSES) + " (default CC0-1.0)"))

    # the kind's files
    files = {}
    if kind in WIDGET_KINDS:
        for other in ("sprite", "sheets", "palettes", "effects"):
            belongs = ((kind == "sprite" and other in ("sprite", "sheets")) or (kind == "palette" and other == "palettes")
                       or (kind == "effects" and other == "effects"))
            if not belongs and args.get(other) is not None:
                reasons.append(widget_reason(other, "does not belong to a %s pack" % kind))
        try:
            if kind == "sprite":
                widget_build_sprite(args, files, reasons)
            elif kind == "palette":
                widget_build_list(args.get("palettes"), "palettes", "palettes.json", files, reasons)
            else:
                widget_build_list(args.get("effects"), "effects", "effects.json", files, reasons)
        except ValueError:
            reasons.append(widget_reason("arguments", "a number is out of range for JSON"))
    if reasons:
        return {"pack": None, "reasons": reasons}

    manifest = {
        "schema_version": 1, "id": pid, "name": name, "version": version, "author": author, "license": lic,
        "kind": kind, "sanduhr_min": WIDGET_SANDUHR_MIN, "description": description,
        "files": ordinal(files),
    }
    files["pack.json"] = widget_utf8(widget_json(manifest, "  ") + "\n")
    files["LICENSE"] = widget_utf8(widget_license_text(lic, author, now.astimezone(timezone.utc).year))

    checked, why = widget_check(files, pid)
    if checked is None:
        return {"pack": None, "reasons": why}
    return {"pack": {"id": checked["id"], "kind": checked["kind"], "name": checked["name"], "files": files,
                     "manifest": checked}, "reasons": []}


def widget_stamp(t):
    """Windows' Stamp: yyyy-MM-ddTHH:mm:ss.fffZ in UTC."""
    t = t.astimezone(timezone.utc)
    return t.strftime("%Y-%m-%dT%H:%M:%S.") + "%03dZ" % (t.microsecond // 1000)


def widget_request_json(request_id, pack, note, now):
    """The request file: {schema_version, id, requested_at, pack_id, note?, files: {path: text}}. Every
    file is text (JSON, or the LICENSE), so the request is data only."""
    files = {rel: pack["files"][rel].decode("utf-8") for rel in ordinal(pack["files"])}
    request = {"schema_version": 1, "id": request_id, "requested_at": widget_stamp(now), "pack_id": pack["id"]}
    if note is not None and note.strip():
        request["note"] = note
    request["files"] = files
    return widget_json(request)


def widget_answer(result, pack_id, request_id):
    """The widget's answer, passed on: its status (one of the three it may give), reasons, the pack id
    and whether the user made a sprite the companion."""
    word = result.get("status")
    status = word if isinstance(word, str) and word in WIDGET_STATUSES else "rejected"
    answer = {"status": status}
    for key in ("reason", "reasons", "companion"):
        if result.get(key) is not None:
            answer[key] = result[key]
    if status == "rejected" and "reasons" not in answer and "reason" not in answer:
        answer["reason"] = "unexpected_answer"
    answer["pack_id"] = pack_id
    answer["request_id"] = request_id
    return answer


def build_propose_widget(args, now=None, paths=None, wait=WIDGET_WAIT_SECONDS, poll=DESK_POLL_SECONDS,
                         sleep=time.sleep, clock=time.monotonic):
    """Builds and checks the pack here (a refusal returns status rejected with reasons and writes
    nothing), hands it to the app through widget-request.json and waits briefly for widget-result.json.
    Never installs anything: a new pack always waits for the user's Apply."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    args = args if isinstance(args, dict) else {}
    try:
        built = build_widget(args, now)
    except WidgetValidatorMissing:
        return {"status": "error", "reason": "validator_missing",
                "remedy": "This copy of the Sanduhr server has no widgets/validate.py beside it. Update the Sanduhr "
                          "integrations (Settings, Integrations, or bash mac/integrations/install.sh)."}
    pack = built["pack"]
    if pack is None:
        return {"status": "rejected", "reasons": built["reasons"]}

    note = args["note"] if isinstance(args.get("note"), str) else None
    request_id = uuid.uuid4().hex
    try:
        text = widget_request_json(request_id, pack, note, now)
    except ValueError:
        return {"status": "rejected", "reasons": [widget_reason("pack", "is not readable as JSON text")]}
    if len(text) > WIDGET_MAX_BYTES:
        return {"status": "rejected", "reasons": [widget_reason(
            "pack", "is too large for the widget to read (a Claude-made pack is at most 4 MB of JSON)")]}
    try:
        os.makedirs(paths.support_dir, mode=0o700, exist_ok=True)
        tmp = paths.widget_request + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.replace(tmp, paths.widget_request)   # atomic: the app never reads half a file
    except OSError as e:
        return {"status": "error", "reason": "request_write_failed",
                "remedy": "Could not queue the request (%s)." % type(e).__name__}

    deadline = clock() + wait
    while True:
        res = read_desk_result(paths.widget_result, request_id)
        if res is not None:
            return widget_answer(res, pack["id"], request_id)
        if clock() >= deadline:
            break
        sleep(poll)
    # The request stays for the app's next look within its ten-minute window.
    return {"status": "queued", "reason": "widget_not_responding", "pack_id": pack["id"], "request_id": request_id,
            "remedy": "Sanduhr did not answer within %d seconds. Start Sanduhr: it picks the request up within ten "
                      "minutes of when it was made and previews the widget on the Desk for the user to Apply or Dismiss."
                      % int(wait)}


# -- propose_sprite_motion (2.39.0): a made-here sprite's motion, mapped without the art ---------
#
# The app keeps desk-state.json's `sprites` current: id, name, frame size and cell count of each sprite made here,
# never the image or a pixel (the cell count is the app's, from the sheet's size; this server never opens a PNG).
# The fields are checked here with the vendored validator's sprite rules (check_sprite, on no files at all)
# plus the cell count, and handed over in sprite-motion-request.json; the app checks again and the user's Apply
# rewrites sprite.json. This server never installs or reads art and never touches the network.

MOTION_FIELDS = ("animations", "fps", "scale", "moods", "triggers", "roam")
MOTION_REQUIRED = ("animations", "moods", "triggers")
MOTION_ARGS = ("sprite_id",) + MOTION_FIELDS + ("note",)
MOTION_MAX_SPRITES = 64


def motion_sprites(state):
    """The made-here sprites the app listed, as {id: {name, frame_w, frame_h, cells}}; anything malformed is skipped."""
    rows = state.get("sprites") if isinstance(state, dict) else None
    found = {}
    for row in (rows if isinstance(rows, list) else [])[:MOTION_MAX_SPRITES]:
        if not isinstance(row, dict) or not isinstance(row.get("id"), str):
            continue
        nums = [row.get(k) for k in ("frame_w", "frame_h", "cells")]
        if any(isinstance(n, bool) or not isinstance(n, int) or n < 1 for n in nums):
            continue
        found[row["id"]] = {"name": row.get("name") if isinstance(row.get("name"), str) else row["id"],
                            "frame_w": nums[0], "frame_h": nums[1], "cells": nums[2]}
    return found


def motion_check(sprite, fields):
    """The validator's sprite rules on the given fields for a sprite of frame_w x frame_h and `cells` cells.
    Returns reasons ({field, message}). Raises WidgetValidatorMissing."""
    validate = widget_validator()
    from pathlib import Path
    doc = {"schema_version": 2, "frame_w": sprite["frame_w"], "frame_h": sprite["frame_h"], "scale": 2, "fps": 8,
           "sheet": "sheet.png", "roam": {"edges": ["bottom"], "speed_px_s": 30}}
    doc.update(fields)
    rep = validate.Report("sprite.json")
    # No pack folder and no sheet: the rules that read files skip, and the cell count is checked below.
    validate.check_sprite(rep, Path("/nonexistent-sanduhr-motion"), doc, ["sprite.json", "sheet.png"])
    for text in validate.iter_strings(fields):
        validate.check_trademark(rep, "sprite.json", text)
    reasons = [widget_reason("sprite", e.replace("sprite.json: ", "", 1)) for e in (rep.errors + rep.warnings)[:24]]
    anims = fields.get("animations")
    if isinstance(anims, dict):
        for name in ordinal(k for k in anims if isinstance(k, str)):
            frames = anims[name]
            if isinstance(frames, list) and all(isinstance(i, int) and not isinstance(i, bool) and i >= 0 for i in frames):
                over = [i for i in frames if i >= sprite["cells"]]
                if over:
                    reasons.append(widget_reason("animations", "%s uses cell %d, but this sprite's sheet has %d cell%s (0 to %d)"
                                                 % (clip16(name, 24), max(over), sprite["cells"],
                                                    "" if sprite["cells"] == 1 else "s", sprite["cells"] - 1)))
    return reasons[:24]


def build_propose_sprite_motion(args, now=None, paths=None, wait=MOTION_WAIT_SECONDS, poll=DESK_POLL_SECONDS,
                                sleep=time.sleep, clock=time.monotonic):
    """Checks the motion here (a refusal returns status rejected with reasons and writes nothing), hands it
    to the app through sprite-motion-request.json and waits briefly for sprite-motion-result.json. Never
    changes a sprite: the user's Apply does."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    args = args if isinstance(args, dict) else {}
    reasons = []
    unknown = ordinal(k for k in args if k not in MOTION_ARGS)
    if unknown:
        reasons.append(widget_reason("arguments", "unknown argument(s): " + ", ".join(clip16(k, 24) for k in unknown[:5])
                                     + ". The arguments are sprite_id, animations, moods, triggers, fps, scale, roam and note. "
                                       "Claude never supplies or sees an image: the art is not changed here."))
    sprite_id = widget_str(args.get("sprite_id"))
    if sprite_id is None:
        reasons.append(widget_reason("sprite_id", "must be the id of a sprite made here, from get_desk sprites"))
    note = None
    if args.get("note") is not None:
        note = widget_str(args["note"])
        if note is None or u16len(note) > 200 or any(unicodedata.category(c) == "Cc" for c in note):
            reasons.append(widget_reason("note", "must be one line of at most 200 characters"))
            note = None
    for key in MOTION_REQUIRED:
        if key not in args:
            reasons.append(widget_reason(key, "is required: the whole table is sent (get_desk does not return the current one)"))
    if reasons:
        return {"status": "rejected", "reasons": reasons}

    outcome, state = read_design_state(paths)
    if outcome != "ok":
        return no_data(outcome, "Sanduhr has not written its state (or it cannot be read now), so the sprites made here are "
                                "not known. Start Sanduhr, wait a few seconds, call get_desk and try again.")
    sprites = motion_sprites(state)
    sprite = sprites.get(sprite_id)
    if sprite is None:
        return {"status": "rejected", "reasons": [widget_reason(
            "sprite_id", "is not a sprite made here on this Mac (get_desk sprites lists them); a catalog sprite cannot be changed")]}

    fields = {k: args[k] for k in MOTION_FIELDS if k in args}
    try:
        reasons = motion_check(sprite, fields)
    except WidgetValidatorMissing:
        return {"status": "error", "reason": "validator_missing",
                "remedy": "This copy of the Sanduhr server has no widgets/validate.py beside it. Update the Sanduhr "
                          "integrations (Settings, Integrations, or bash mac/integrations/install.sh)."}
    if reasons:
        return {"status": "rejected", "reasons": reasons}

    request_id = uuid.uuid4().hex
    request = {"schema_version": 1, "id": request_id, "requested_at": widget_stamp(now), "sprite_id": sprite_id}
    if note is not None and note.strip():
        request["note"] = note
    request["sprite"] = fields
    try:
        text = widget_json(request)
    except ValueError:
        return {"status": "rejected", "reasons": [widget_reason("sprite", "is not readable as JSON text")]}
    if len(text.encode("utf-8")) > MOTION_MAX_BYTES:
        return {"status": "rejected", "reasons": [widget_reason("sprite", "is too large for the widget to read (a motion is at most 256 KB of JSON)")]}
    try:
        os.makedirs(paths.support_dir, mode=0o700, exist_ok=True)
        tmp = paths.motion_request + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.replace(tmp, paths.motion_request)   # atomic: the app never reads half a file
    except OSError as e:
        return {"status": "error", "reason": "request_write_failed",
                "remedy": "Could not queue the request (%s)." % type(e).__name__}

    deadline = clock() + wait
    while True:
        res = read_desk_result(paths.motion_result, request_id)
        if res is not None:
            return widget_answer(res, sprite_id, request_id)
        if clock() >= deadline:
            break
        sleep(poll)
    # The request stays for the app's next look within its ten-minute window.
    return {"status": "queued", "reason": "widget_not_responding", "pack_id": sprite_id, "request_id": request_id,
            "remedy": "Sanduhr did not answer within %d seconds. Start Sanduhr: it picks the request up within ten "
                      "minutes of when it was made and shows the user the new motion to preview, Apply or Dismiss."
                      % int(wait)}


# -- get_desk and propose_desk (2.37.0): the Desk, read and designed with Claude -------------
#
# A port of the Mac subset of Windows' DeskDesign.Parse and Validate (Core), ToolLogic.Desk.cs and the two
# tools' entries; the app's Swift DeskDesign and DeskDesignValidator are the third copy, and
# Tests/SanduhrTests/Fixtures/desk-designs/ holds the designs both this file and the Swift build are held
# to. Rules and messages are Windows' where the field exists on the Mac. What only Windows has (the glow
# piece, the messages, looks and theme fields) is refused with a reason, never dropped.
# The ink words auto, light, dark and theme are accepted and sent as the one lowercase word; the app resolves
# the word to a hex ink when the design is previewed and applied. This server never
# changes the Desk: it validates, queues desk-request.json and waits for desk-result.json.

DESIGN_ARGS = ("design", "name", "note")
DESIGN_FIELDS = ("name", "note", "layout", "weather", "font", "ink", "plate", "shadow", "glow", "launcher")
DESIGN_GLOW_MIN = 0.2
DESIGN_GLOW_MAX = 1.0
DESIGN_NAME_MAX = 40
DESIGN_NOTE_MAX = 200
DESIGN_FONT_FAMILY_MAX = 64
DESIGN_MAX_PIECES = 16
DESIGN_WEATHER_NICKNAME_MAX = 24
DESIGN_PIECES = ("message", "clock", "claude", "meters", "nowPlaying", "telemetry", "weather", "watchers", "meetings",
                 "companion", "launcher")
DESIGN_ANCHORS = ("tl", "tc", "tr", "ml", "mr", "bl", "bc", "br")
DESIGN_STYLE_PIECES = ("claude", "meters", "telemetry")
DESIGN_STYLES = ("bar", "slim", "ring", "ticks")
# Which source a usage piece draws (2.46, agent sources): the Claude line and the Claude limits, as Windows' DeskSources.
DESIGN_SOURCE_PIECES = ("claude", "meters")
DESIGN_SOURCES = ("combined", "claude", "codex")
DESIGN_MIN_SCALE = 0.6
DESIGN_MAX_SCALE = 1.6
DESIGN_SCALE_STEP = 0.1
DESIGN_MIN_TILT = -20
DESIGN_MAX_TILT = 20
DESIGN_BUNDLED_FONTS = ("EsteFont Pro", "EsteFont 26")
DESIGN_LINK_MAX = 2048
DESIGN_ANSWER_STATUSES = ("previewing", "applied", "rejected", "needs_font")
DESIGN_STATE_KEYS = ("design", "pieces", "anchors", "fonts", "monitors", "shown", "message_color", "notch_text_color",
                     "limits", "sprites", "launcher", "sprite_packs")
DESIGN_MONITOR_ID_MAX = 300
DESIGNS_DIR = "designs"
DESIGNS_MAX_FILES = 200
DESIGNS_MAX_FILE_BYTES = 1024 * 1024
DESIGN_ID_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,39}$")
DESIGN_INK_WORDS = ("auto", "light", "dark", "theme")
DESIGN_WINDOWS_ONLY_FIELDS = {
    "messages": "is not part of a Mac Desk design; send message lines with propose_desk_messages",
    "looks": "is not part of a Mac Desk design; send song looks with propose_now_playing_looks",
    "theme": "is not part of a Mac Desk design; send a widget theme with propose_theme",
}
DESIGN_WINDOWS_ONLY_PIECES = {
    "glow": "is a Windows piece; the Mac Desk has no glow piece",
}


def design_reason(field, message):
    return {"field": field, "message": message}


def design_clip(s, n):
    """s cut to n UTF-16 units (C#'s s[..n])."""
    return s if len(u16(s)) <= 2 * n else u16(s)[:2 * n].decode("utf-16-be", "ignore")


def design_str(v):
    return v if isinstance(v, str) else None


def design_number(v):
    """A finite JSON number as a float, else None (a boolean is not a number)."""
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        return None
    try:
        f = float(v)
    except OverflowError:
        return None
    return f if math.isfinite(f) else None


def design_round(x):
    """Math.Round(x, MidpointRounding.AwayFromZero)."""
    return math.copysign(math.floor(abs(x) + 0.5), x)


def design_clamp_scale(s):
    snapped = design_round(s / DESIGN_SCALE_STEP) * DESIGN_SCALE_STEP
    clamped = min(DESIGN_MAX_SCALE, max(DESIGN_MIN_SCALE, snapped))
    return design_round(clamped * 100) / 100


def design_clamp_tilt(t):
    whole = design_round(min(float(DESIGN_MAX_TILT), max(float(DESIGN_MIN_TILT), t)))
    return 0.0 if whole == 0 else whole


def design_out(x):
    """A whole-number float as an int, so 1.0 is written 1."""
    return int(x) if isinstance(x, float) and x == int(x) else x


def design_has_control(s):
    return any(is_control(c) for c in s)


def design_text(o, key, limit, reasons):
    if o.get(key) is None:
        return None
    raw = design_str(o[key])
    if raw is None:
        reasons.append(design_reason(key, "must be a string"))
        return None
    if len(u16(raw)) // 2 > limit * 4 or len(raw) > limit:
        reasons.append(design_reason(key, "must be at most %d characters" % limit))
        return None
    if design_has_control(raw):
        reasons.append(design_reason(key, "must be one line, with no control characters"))
        return None
    t = raw.strip()
    return t if t else None


def design_bool(o, key, reasons):
    if o.get(key) is None:
        return None
    if isinstance(o[key], bool):
        return o[key]
    reasons.append(design_reason(key, "must be true or false"))
    return None


def design_parse_weather(node, reasons):
    """Windows' ParseWeather: {nickname} with a one-line string of at most 24 characters; "" is kept (it goes back
    to the place's own name). Returns the nickname or None."""
    if node is None:
        return None
    if not isinstance(node, dict):
        reasons.append(design_reason("weather", "must be an object with nickname"))
        return None
    before = len(reasons)
    for bad in sorted((k for k in node if k != "nickname"), key=u16)[:3]:
        reasons.append(design_reason("weather", "unknown member '%s'; use nickname" % design_clip(bad, 20)))
    nn = node.get("nickname")
    if nn is None:
        if len(reasons) == before:
            reasons.append(design_reason("weather.nickname", "is missing; send a name, or an empty string for the place's own name"))
        return None
    raw = design_str(nn)
    if raw is None:
        reasons.append(design_reason("weather.nickname", "must be a string"))
        return None
    if design_has_control(raw):
        reasons.append(design_reason("weather.nickname", "must be one line, with no control characters"))
        return None
    nick = raw.strip()
    if len(u16(nick)) // 2 > DESIGN_WEATHER_NICKNAME_MAX * 4 or len(nick) > DESIGN_WEATHER_NICKNAME_MAX:
        reasons.append(design_reason("weather.nickname", "must be at most %d characters" % DESIGN_WEATHER_NICKNAME_MAX))
        return None
    return None if len(reasons) > before else nick


def design_monitor_word(raw):
    """A design's monitor word: "main" and "all" (any case, trimmed), else an id the Mac layout can carry (no
    spaces, ':', '@' or control characters, at most 300 characters). None when refused."""
    if not isinstance(raw, str):
        return None
    t = raw.strip()
    if not t or len(t) > DESIGN_MONITOR_ID_MAX or any(is_control(c) for c in t):
        return None
    if t.lower() in ("main", "all"):
        return t.lower()
    if any(c in ":@" or c.isspace() for c in t):
        return None
    return t


def design_stack_display(word, monitors):
    """The stack a monitor word belongs to, for the slant rule: the main display's own id is main, and ids
    compare without regard to case."""
    if word in ("main", "all"):
        return word
    for m in monitors or ():
        if m.get("primary") is True and isinstance(m.get("id"), str) and m["id"].lower() == word.lower():
            return "main"
    return "id:" + word.lower()


def design_parse_layout(node, reasons, monitors=None, current=None):
    if node is None:
        return None
    if not isinstance(node, dict):
        reasons.append(design_reason("layout", "must be an object of piece name to {anchor, size, hidden, monitor, tilt, style, source}"))
        return None
    if len(node) > DESIGN_MAX_PIECES:
        reasons.append(design_reason("layout", "names %d pieces; the Desk has %d" % (len(node), len(DESIGN_PIECES))))
        return None
    pieces = []
    before = len(reasons)
    for key, value in node.items():
        field = "layout." + design_clip(key, 24)
        if key not in DESIGN_PIECES:
            if key in DESIGN_WINDOWS_ONLY_PIECES:
                reasons.append(design_reason(field, DESIGN_WINDOWS_ONLY_PIECES[key]))
            else:
                reasons.append(design_reason(field, "is not a Desk piece; the pieces are " + ", ".join(DESIGN_PIECES)))
            continue
        if not isinstance(value, dict):
            reasons.append(design_reason(field, "must be an object with anchor, size, hidden, monitor, tilt, style and source"))
            continue
        for bad in sorted((k for k in value if k not in ("anchor", "size", "hidden", "monitor", "tilt", "style", "source")), key=u16)[:3]:
            reasons.append(design_reason(field, "unknown member '%s'; use anchor, size, hidden, monitor, tilt, style and source" % design_clip(bad, 20)))
        anchor = None
        if value.get("anchor") is not None:
            word = design_str(value["anchor"])
            if word is not None and word.strip().lower() in DESIGN_ANCHORS:
                anchor = word.strip().lower()
            else:
                reasons.append(design_reason(field + ".anchor", "must be one of " + ", ".join(DESIGN_ANCHORS)))
        size = None
        if value.get("size") is not None:
            s = design_number(value["size"])
            if s is not None and DESIGN_MIN_SCALE - 1e-9 <= s <= DESIGN_MAX_SCALE + 1e-9:
                size = design_clamp_scale(s)
            else:
                reasons.append(design_reason(field + ".size", "must be a number from 0.6 to 1.6"))
        hidden = None
        if value.get("hidden") is not None:
            if isinstance(value["hidden"], bool):
                hidden = value["hidden"]
            else:
                reasons.append(design_reason(field + ".hidden", "must be true or false"))
        monitor = None
        if value.get("monitor") is not None:
            monitor = design_monitor_word(value["monitor"])
            if monitor is None:
                reasons.append(design_reason(field + ".monitor", "must be \"all\", \"main\" or a monitor id from get_desk monitors"))
        tilt = None
        if value.get("tilt") is not None:
            t = design_number(value["tilt"])
            if t is not None and DESIGN_MIN_TILT - 1e-9 <= t <= DESIGN_MAX_TILT + 1e-9:
                tilt = design_clamp_tilt(t)
            else:
                reasons.append(design_reason(field + ".tilt", "must be a number of degrees from -20 to 20 (0 is upright)"))
        style = None
        if value.get("style") is not None:
            # A style only on a piece that draws one: a clock with a style is a mistake, not a no-op.
            if key not in DESIGN_STYLE_PIECES:
                reasons.append(design_reason(field + ".style", "only " + ", ".join(DESIGN_STYLE_PIECES) + " have a style"))
            else:
                word = design_str(value["style"])
                if word is not None and word.strip().lower() in DESIGN_STYLES:
                    style = word.strip().lower()
                else:
                    reasons.append(design_reason(field + ".style", "must be one of " + ", ".join(DESIGN_STYLES)))
        source = None
        if value.get("source") is not None:
            # A source only on a piece that takes one: a clock with a source is a mistake, not a no-op.
            if key not in DESIGN_SOURCE_PIECES:
                reasons.append(design_reason(field + ".source", "only " + ", ".join(DESIGN_SOURCE_PIECES) + " take a source"))
            else:
                word = design_str(value["source"])
                if word is not None and word.strip().lower() in DESIGN_SOURCES:
                    source = word.strip().lower()
                else:
                    reasons.append(design_reason(field + ".source", "must be one of " + ", ".join(DESIGN_SOURCES)))
        if hidden is True:
            anchor = size = tilt = style = monitor = source = None
        pieces.append({"piece": key, "anchor": anchor, "size": size, "hidden": hidden, "tilt": tilt, "style": style,
                       "monitor": monitor, "source": source})
    # One slant per stack: two pieces sent to the same anchor of one display with different tilts cannot both be
    # honored. A piece that names no monitor keeps the display it is on now.
    groups = {}
    for p in pieces:
        if p["anchor"] is not None and p["tilt"] is not None:
            word = p["monitor"] or (current or {}).get(p["piece"]) or "main"
            groups.setdefault((design_stack_display(word, monitors), p["anchor"]), []).append(p)
    clashes = [(k[1], g) for k, g in groups.items() if len(set(p["tilt"] for p in g)) > 1]
    for anchor, group in clashes[:3]:
        reasons.append(design_reason("layout." + group[0]["piece"] + ".tilt",
                                     "the pieces at %s share one slant; give %s the same tilt"
                                     % (anchor, " and ".join(p["piece"] for p in group))))
    return None if len(reasons) > before else pieces


def design_font_problem(family):
    """Why a font family name is refused, or None (FontFamilyProblem)."""
    if not family:
        return None   # the system font
    if family != family.strip():
        return "must not start or end with a space"
    if len(family) > DESIGN_FONT_FAMILY_MAX:
        return "must be at most %d characters" % DESIGN_FONT_FAMILY_MAX
    for c in family:
        o = ord(c)
        if is_control(c):
            return "must not contain control characters"
        if o < 0x80 and not (c.isascii() and c.isalnum() or c in " .-_()+&!"):
            return "must be a font family name, not a path, link or list"
        if o >= 0x80:
            cat = unicodedata.category(c)
            if not (cat[0] in "LPS" or cat == "Nd" or c.isspace()):
                return "must be a font family name"
    return None


def design_link_problem(link):
    """Why an https link is refused, or None (LauncherTarget.Validate for a link)."""
    if not link:
        return "Enter a link."
    if len(u16(link)) // 2 > DESIGN_LINK_MAX:
        return "That link is too long."
    if link != link.strip() or any(c.isspace() for c in link) or any(unicodedata.category(c) == "Cc" for c in link):
        return "A link has no spaces."
    if any(c in link for c in "\"'\\`"):
        return "A link has no quotes or backslashes."
    if not link.lower().startswith("https://"):
        return "A link must start with https://."
    authority = re.split(r"[/?#]", link[8:], maxsplit=1)[0]
    userinfo, at, host = authority.rpartition("@")
    port = ""
    if host.startswith("["):
        close = host.find("]")
        if close < 0:
            return "That is not a link."
        rest = host[close + 1:]
        host = host[:close + 1]
        if rest and not rest.startswith(":"):
            return "That is not a link."
        port = rest[1:]
    elif ":" in host:
        host, _, port = host.rpartition(":")
    if port and (not (port.isascii() and port.isdigit()) or int(port) > 65535):
        return "That is not a link."
    if not host:
        return "That link has no site name."
    if at:
        return "A link has no sign-in part."
    return None


def design_parse_font(node, reasons):
    if node is None:
        return None
    link = None
    if isinstance(node, dict):
        for bad in sorted((k for k in node if k not in ("family", "link")), key=u16)[:3]:
            reasons.append(design_reason("font", "unknown member '%s'; use family and link" % design_clip(bad, 20)))
        family = design_str(node.get("family"))
        if family is None:
            reasons.append(design_reason("font.family", "must be a font family name"))
            return None
        if node.get("link") is not None:
            text = design_str(node["link"])
            if text is None:
                reasons.append(design_reason("font.link", "must be an https link"))
            else:
                why = design_link_problem(text)
                if why is not None:
                    reasons.append(design_reason("font.link", why))
                else:
                    link = text
    else:
        family = design_str(node)
        if family is None:
            reasons.append(design_reason("font", "must be a font family name (or {family, link})"))
            return None
    problem = design_font_problem(family)
    if problem is not None:
        reasons.append(design_reason("font.family" if isinstance(node, dict) else "font", problem))
        return None
    return {"family": family, "link": link}


def design_hex(raw):
    """"#9AD7FF" is "9ad7ff", "fff" is "ffffff"; None when it is not a 3 or 6 digit hex color (InkHex.Normalize)."""
    if not isinstance(raw, str):
        return None
    h = raw.strip(" \t").lower()
    if h.startswith("#"):
        h = h[1:]
    if len(h) not in (3, 6) or any(c not in "0123456789abcdef" for c in h):
        return None
    return "".join(c + c for c in h) if len(h) == 3 else h


def design_parse_ink(node, reasons):
    if node is None:
        return None
    help_text = "must be auto, light, dark, theme, one #rrggbb color, or two to four colors for a gradient"
    if isinstance(node, str):
        word = node.strip().lower()
        if word in DESIGN_INK_WORDS:
            return [word]
        if "," not in node and design_hex(node) is not None:
            return ["#" + design_hex(node)]
        reasons.append(design_reason("ink", help_text))
        return None
    if isinstance(node, list):
        if not 1 <= len(node) <= 4:
            reasons.append(design_reason("ink", "a gradient is two to four colors"))
            return None
        colors = []
        for item in node:
            h = design_hex(item)
            if h is None:
                reasons.append(design_reason("ink", "every color must be a #rrggbb hex color"))
                return None
            colors.append("#" + h)
        return colors
    reasons.append(design_reason("ink", help_text))
    return None


def design_parse_glow(node, shadow, reasons):
    """glow: false, true or a number from 0.2 to 1.0. On (true or a number) with shadow: true in the same design is
    refused, naming both fields. A bool is never a number here (Python's bool is an int)."""
    if node is None:
        return None
    if isinstance(node, bool):
        glow = node
    elif isinstance(node, (int, float)) and math.isfinite(node) \
            and DESIGN_GLOW_MIN - 1e-9 <= node <= DESIGN_GLOW_MAX + 1e-9:
        glow = min(max(float(node), DESIGN_GLOW_MIN), DESIGN_GLOW_MAX)
    else:
        reasons.append(design_reason("glow", "must be true, false, or a number from 0.2 to 1.0"))
        return None
    if glow is not False and shadow is True:
        reasons.append(design_reason("glow", "is on while shadow is true; the neon glow and the drop shadow are never on together, so send one of them"))
        return None
    return glow


# -- the launcher in a design: a mirror of the Swift LauncherFormat (Models/Launcher.swift) and of Windows'
# ParseLauncher / ParseButton, with the Mac's members (mac_target, sprite, behavior, runs_away, catch).
LAUNCHER_MAX_BUTTONS = 8
LAUNCHER_MAX_LABEL = 24
LAUNCHER_MEMBERS = ("kind", "target", "mac_target", "image", "label", "glow", "sprite", "behavior", "runs_away", "catch")
LAUNCHER_BUTTON_LIST = "kind, target, mac_target, image, label, glow, sprite, behavior, runs_away and catch"
LAUNCHER_BEHAVIORS = ("still", "alive", "active")
LAUNCHER_DEFAULT_CATCH = 3
LAUNCHER_IMAGE_RE = re.compile(r"^[0-9a-f]{16,64}\.png$")
LAUNCHER_SPRITE_RE = re.compile(r"^[A-Za-z0-9._-]{1,64}$")
LAUNCHER_IMAGE_MESSAGE = "must be the stored image name from get_desk, or null; Claude cannot supply a new image"


def launcher_is_control(c):
    return unicodedata.category(c) == "Cc"


def launcher_bundle_id_problem(bundle_id):
    """LauncherTarget.validateBundleID: None is ok, else the reason."""
    if not bundle_id:
        return "Choose an app."
    if len(bundle_id.encode("utf-8", "surrogatepass")) > 255:
        return "That app ID is too long."
    if not re.fullmatch(r"[A-Za-z0-9.-]+", bundle_id):
        return "An app ID has letters, digits, - and . only."
    parts = bundle_id.split(".")
    if len(parts) < 2:
        return "An app ID has at least two parts, like com.example.app."
    if any(not p for p in parts):
        return "An app ID has no empty part."
    return None


def launcher_windows_target_problem(target):
    if not target:
        return "Choose an app."
    if len(u16(target)) // 2 > 260:
        return "That app ID is too long."
    if any(launcher_is_control(c) for c in target):
        return "An app ID has no control characters."
    return None


def launcher_glow(raw):
    """normalizeGlow: #rrggbb lowercase from 3 or 6 hex digits (with or without #), else None."""
    if not isinstance(raw, str):
        return None
    t = raw.strip()
    if t.startswith("#"):
        t = t[1:]
    if not t or not re.fullmatch(r"[0-9a-fA-F]+", t):
        return None
    t = t.lower()
    if len(t) == 3:
        return "#" + "".join(c * 2 for c in t)
    return "#" + t if len(t) == 6 else None


def launcher_int(v):
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        return None
    if isinstance(v, float) and not (math.isfinite(v) and v == round(v)):
        return None
    return int(v) if abs(v) < 1e9 else None


def launcher_optional_string(node, key, field, r):
    v = node.get(key)
    if v is None:
        return None
    if isinstance(v, str):
        return v
    r.append(design_reason(field, "must be a string"))
    return None


def design_launcher_button(o, field, r, images=None):
    """LauncherFormat.check: the button as the shared format stores it, or None with the reasons added to r."""
    before = len(r)
    for bad in sorted((k for k in o if k not in LAUNCHER_MEMBERS), key=u16)[:3]:
        r.append(design_reason(field, "unknown member '%s'; a button has %s" % (design_clip(bad, 20), LAUNCHER_BUTTON_LIST)))
    kind = o.get("kind") if o.get("kind") in ("app", "link") else None
    if kind is None:
        r.append(design_reason(field + ".kind", "must be app or link"))
    target = launcher_optional_string(o, "target", field + ".target", r)
    mac_target = launcher_optional_string(o, "mac_target", field + ".mac_target", r)
    if kind == "link":
        if o.get("target") is not None:
            why = design_link_problem(target)
            if why:
                r.append(design_reason(field + ".target", why))
        elif target is None:
            r.append(design_reason(field + ".target", "a link needs a target"))
        if mac_target is not None:
            r.append(design_reason(field + ".mac_target", "a link has no mac_target"))
    elif kind == "app":
        if target is None and mac_target is None and o.get("target") is None and o.get("mac_target") is None:
            r.append(design_reason(field + ".target", "an app needs a target, a mac_target or both"))
        if target is not None:
            why = launcher_windows_target_problem(target)
            if why:
                r.append(design_reason(field + ".target", why))
        if mac_target is not None:
            why = launcher_bundle_id_problem(mac_target)
            if why:
                r.append(design_reason(field + ".mac_target", why))
    image = None
    if o.get("image") is not None:
        name = o["image"]
        if isinstance(name, str) and LAUNCHER_IMAGE_RE.match(name) and (images is None or name in images):
            image = name
        else:
            r.append(design_reason(field + ".image", LAUNCHER_IMAGE_MESSAGE))
    label = None
    if o.get("label") is not None:
        raw = o["label"]
        if not isinstance(raw, str):
            r.append(design_reason(field + ".label", "must be a string"))
        elif any(launcher_is_control(c) for c in raw):
            r.append(design_reason(field + ".label", "must be one line, with no control characters"))
        elif len(raw.strip()) > LAUNCHER_MAX_LABEL:
            r.append(design_reason(field + ".label", "must be at most %d characters" % LAUNCHER_MAX_LABEL))
        else:
            label = raw.strip() or None
    glow = None
    if o.get("glow") is not None:
        glow = launcher_glow(o["glow"])
        if glow is None:
            r.append(design_reason(field + ".glow", "must be a #rrggbb color, or null"))
    sprite = None
    if o.get("sprite") is not None:
        if isinstance(o["sprite"], str) and LAUNCHER_SPRITE_RE.match(o["sprite"]):
            sprite = o["sprite"]
        else:
            r.append(design_reason(field + ".sprite", "must be an installed sprite pack id, or null"))
    behavior = "still"
    if o.get("behavior") is not None:
        if isinstance(o["behavior"], str) and o["behavior"] in LAUNCHER_BEHAVIORS:
            behavior = o["behavior"]
        else:
            r.append(design_reason(field + ".behavior", "must be still, alive or active"))
    runs_away = False
    if o.get("runs_away") is not None:
        if isinstance(o["runs_away"], bool):
            runs_away = o["runs_away"]
        else:
            r.append(design_reason(field + ".runs_away", "must be true or false"))
    catch = LAUNCHER_DEFAULT_CATCH
    if o.get("catch") is not None:
        n = launcher_int(o["catch"])
        if n is not None and 1 <= n <= 5:
            catch = n
        else:
            r.append(design_reason(field + ".catch", "must be a whole number from 1 to 5"))
        if not runs_away:
            r.append(design_reason(field + ".catch", "needs runs_away"))
    if sprite is None:
        if behavior != "still":
            r.append(design_reason(field + ".behavior", "needs a sprite"))
        if runs_away:
            r.append(design_reason(field + ".runs_away", "needs a sprite"))
    if len(r) > before or kind is None:
        return None
    b = {"kind": kind}
    if target is not None:
        b["target"] = target
    if mac_target is not None:
        b["mac_target"] = mac_target
    if image is not None:
        b["image"] = image
    if label is not None:
        b["label"] = label
    if glow is not None:
        b["glow"] = glow
    if sprite is not None:
        b["sprite"] = sprite
    if behavior != "still":
        b["behavior"] = behavior
    if runs_away:
        b["runs_away"] = True
        if catch != LAUNCHER_DEFAULT_CATCH:
            b["catch"] = catch
    return b


def design_launcher(node, reasons, images=None):
    """Windows' ParseLauncher on the Mac's format: {orientation, buttons} or None with reasons. images is the list of
    stored image names get_desk returned (None: not known, so the rule is left to the app)."""
    if node is None:
        return None
    if not isinstance(node, dict):
        reasons.append(design_reason("launcher", "must be an object with orientation and buttons"))
        return None
    before = len(reasons)
    for bad in sorted((k for k in node if k not in ("orientation", "buttons")), key=u16)[:3]:
        reasons.append(design_reason("launcher", "unknown member '%s'; use orientation and buttons" % design_clip(bad, 20)))
    orientation = "row"
    if node.get("orientation") is not None:
        word = node["orientation"].strip().lower() if isinstance(node["orientation"], str) else None
        if word in ("row", "column"):
            orientation = word
        else:
            reasons.append(design_reason("launcher.orientation", "must be row or column"))
    known = None if images is None else set(images)
    buttons = []
    raw = node.get("buttons")
    if not isinstance(raw, list):
        reasons.append(design_reason("launcher.buttons", "must be a list of 0 to %d buttons" % LAUNCHER_MAX_BUTTONS))
    elif len(raw) > LAUNCHER_MAX_BUTTONS:
        reasons.append(design_reason("launcher.buttons", "%d buttons; the limit is %d" % (len(raw), LAUNCHER_MAX_BUTTONS)))
    else:
        for i, item in enumerate(raw):
            field = "launcher.buttons[%d]" % i
            if not isinstance(item, dict):
                reasons.append(design_reason(field, "must be an object with " + LAUNCHER_BUTTON_LIST))
                continue
            b = design_launcher_button(item, field, reasons, known)
            if b is not None:
                buttons.append(b)
    if len(reasons) > before:
        return None
    return {"orientation": orientation, "buttons": buttons}



def design_parse(node, monitors=None, current=None, launcher_images=None):
    """(design or None, reasons): shapes, ranges, words and the Mac's refusals. A field that is wrong is a reason
    and the design is None; an unknown field is a reason too, so a typo never silently does nothing."""
    if not isinstance(node, dict):
        return None, [design_reason("design", "must be an object")]
    r = []
    unknown = sorted((k for k in node if k not in DESIGN_FIELDS and k not in DESIGN_WINDOWS_ONLY_FIELDS), key=u16)
    if unknown:
        r.append(design_reason("design", "unknown field(s): " + ", ".join(design_clip(k, 24) for k in unknown[:5])
                               + ". The fields are " + ", ".join(DESIGN_FIELDS) + "."))
    name = design_text(node, "name", DESIGN_NAME_MAX, r)
    note = design_text(node, "note", DESIGN_NOTE_MAX, r)
    layout = design_parse_layout(node.get("layout"), r, monitors, current)
    weather_nickname = design_parse_weather(node.get("weather"), r)
    font = design_parse_font(node.get("font"), r)
    ink = design_parse_ink(node.get("ink"), r)
    plate = design_bool(node, "plate", r)
    shadow = design_bool(node, "shadow", r)
    glow = design_parse_glow(node.get("glow"), shadow, r)
    launcher = design_launcher(node.get("launcher"), r, launcher_images)
    for key in ("messages", "looks", "theme"):
        if node.get(key) is not None:
            r.append(design_reason(key, DESIGN_WINDOWS_ONLY_FIELDS[key]))
    if r:
        return None, r[:40]
    return {"name": name, "note": note, "layout": layout, "font": font, "ink": ink, "plate": plate, "shadow": shadow,
                 "glow": glow, "weather_nickname": weather_nickname, "launcher": launcher}, []


def design_to_json(d):
    """The design as JSON: only the fields that are set, in the contract's shape."""
    o = {}
    if d["name"] is not None:
        o["name"] = d["name"]
    if d["note"] is not None:
        o["note"] = d["note"]
    if d["layout"] is not None:
        lo = {}
        for p in d["layout"]:
            po = {}
            if p["anchor"] is not None:
                po["anchor"] = p["anchor"]
            if p["size"] is not None:
                po["size"] = design_out(p["size"])
            if p["hidden"] is not None:
                po["hidden"] = p["hidden"]
            if p["tilt"] is not None:
                po["tilt"] = design_out(p["tilt"])
            if p["style"] is not None:
                po["style"] = p["style"]
            if p.get("monitor") is not None:
                po["monitor"] = p["monitor"]
            if p.get("source") is not None:
                po["source"] = p["source"]
            lo[p["piece"]] = po
        o["layout"] = lo
    if d.get("weather_nickname") is not None:
        o["weather"] = {"nickname": d["weather_nickname"]}
    if d["font"] is not None:
        o["font"] = d["font"]["family"] if d["font"]["link"] is None else {"family": d["font"]["family"], "link": d["font"]["link"]}
    if d["ink"] is not None:
        o["ink"] = d["ink"][0] if len(d["ink"]) == 1 else list(d["ink"])  # one color or one ink word (lowercase)
    if d["plate"] is not None:
        o["plate"] = d["plate"]
    if d["shadow"] is not None:
        o["shadow"] = d["shadow"]
    if d.get("glow") is not None:
        o["glow"] = design_out(d["glow"])
    if d.get("launcher") is not None:
        o["launcher"] = d["launcher"]
    return o


def design_validate(design, installed_fonts=None, monitors=None, current=None, launcher_images=None):
    """The one gate for a design: {status: ok|needs_font|rejected, reasons, fonts, design}. installed_fonts and
    monitors are the lists get_desk reports, current each placed piece's monitor word now (None: unknown, so the rule
    that needs it is left to the app, which always knows)."""
    if design is not None:
        try:
            size = len(widget_json(design).encode("utf-8"))
        except ValueError:
            size = DESIGN_MAX_JSON_BYTES + 1
        if size > DESIGN_MAX_JSON_BYTES:
            return {"status": "rejected", "reasons": [design_reason("design", "is larger than %d KB" % (DESIGN_MAX_JSON_BYTES // 1024))],
                    "fonts": [], "design": None}
    d, reasons = design_parse(design, monitors, current, launcher_images)
    if d is None:
        return {"status": "rejected", "reasons": reasons, "fonts": [], "design": None}
    # Windows' CheckMonitors: a monitor id must be a display connected now.
    if monitors is not None and d["layout"] is not None:
        ids = set(m["id"].lower() for m in monitors if isinstance(m.get("id"), str))
        for p in d["layout"]:
            if p["monitor"] is not None and p["monitor"] not in ("main", "all") and p["monitor"].lower() not in ids:
                reasons.append(design_reason("layout.%s.monitor" % p["piece"],
                                             "is not a display connected to this Mac; use \"all\", \"main\" or an id from monitors in get_desk."))
        if reasons:
            return {"status": "rejected", "reasons": reasons, "fonts": [], "design": None}
    missing = []
    font = d["font"]
    if font is not None and font["family"] and installed_fonts is not None and font["family"] not in DESIGN_BUNDLED_FONTS:
        if font["family"].lower() not in (f.lower() for f in installed_fonts):
            missing.append({"family": font["family"], "link": font["link"]})
    return {"status": "needs_font" if missing else "ok", "reasons": [], "fonts": missing, "design": d}


def read_design_state(paths):
    """(outcome, state): outcome is ok, missing, unreadable, too_large, malformed or schema_unsupported."""
    path = paths.design_state
    for attempt in range(4):
        try:
            if not os.path.exists(path):
                return "missing", None
            with open(path, "rb") as f:
                raw = f.read(DESIGN_MAX_STATE_BYTES + 1)
            if len(raw) > DESIGN_MAX_STATE_BYTES:
                return "too_large", None
            try:
                doc = json.loads(raw.decode("utf-8"))
            except (ValueError, UnicodeDecodeError):
                return "malformed", None
            if not isinstance(doc, dict):
                return "malformed", None
            version = doc.get("schema_version")
            if isinstance(version, bool) or not isinstance(version, int) or version != SCHEMA_VERSION:
                return "schema_unsupported", None
            return "ok", doc
        except OSError:
            if attempt < 3:
                time.sleep(0.025)
    return "unreadable", None


def design_installed_fonts(state):
    fonts = state.get("fonts") if isinstance(state, dict) else None
    installed = fonts.get("installed") if isinstance(fonts, dict) else None
    if not isinstance(installed, list):
        return None
    return [f for f in installed[:5000] if isinstance(f, str)]


def design_monitors(state):
    """The displays get_desk reports (id and primary are what the rules read), None when the state has none."""
    monitors = state.get("monitors") if isinstance(state, dict) else None
    if not isinstance(monitors, list):
        return None
    return [m for m in monitors[:64] if isinstance(m, dict) and isinstance(m.get("id"), str)]


def design_current_monitors(state):
    """Each placed piece's monitor word in the state's design, {} when it says none."""
    design = state.get("design") if isinstance(state, dict) else None
    layout = design.get("layout") if isinstance(design, dict) else None
    if not isinstance(layout, dict):
        return {}
    out = {}
    for piece, p in layout.items():
        if isinstance(p, dict) and p.get("hidden") is not True and isinstance(p.get("monitor"), str):
            word = design_monitor_word(p["monitor"])
            if word is not None:
                out[piece] = word
    return out


def design_launcher_images(state, paths):
    """The stored image names get_desk returns: the current launcher's and every saved design's. A design's launcher
    image must be one of these (Claude cannot supply a new image)."""
    names = set()
    launcher = state.get("launcher") if isinstance(state, dict) else None
    for b in (launcher.get("buttons") if isinstance(launcher, dict) and isinstance(launcher.get("buttons"), list) else []):
        if isinstance(b, dict) and isinstance(b.get("image"), str):
            names.add(b["image"])
    folder = os.path.join(paths.support_dir, DESIGNS_DIR)
    try:
        files = sorted(n for n in os.listdir(folder) if n.endswith(".json"))[:DESIGNS_MAX_FILES]
    except OSError:
        files = []
    for n in files:
        full = os.path.join(folder, n)
        try:
            if os.path.getsize(full) > DESIGNS_MAX_FILE_BYTES:
                continue
        except OSError:
            continue
        doc = read_json(full)
        design = doc.get("design") if isinstance(doc, dict) else None
        saved = design.get("launcher") if isinstance(design, dict) else None
        for b in (saved.get("buttons") if isinstance(saved, dict) and isinstance(saved.get("buttons"), list) else []):
            if isinstance(b, dict) and isinstance(b.get("image"), str):
                names.add(b["image"])
    return sorted(names)


def read_saved_designs(paths):
    """The saved designs the app keeps (Sanduhr/designs/<id>.json): id, name, pinned and applied_at of each,
    newest first. Never a design's contents. A file that is not JSON, has another schema_version or an id
    outside the design id rule is skipped; no folder is an empty list."""
    folder = os.path.join(paths.support_dir, DESIGNS_DIR)
    try:
        names = sorted(n for n in os.listdir(folder) if n.endswith(".json"))[:DESIGNS_MAX_FILES]
    except OSError:
        return []
    rows = []
    for n in names:
        full = os.path.join(folder, n)
        try:
            if os.path.getsize(full) > DESIGNS_MAX_FILE_BYTES:
                continue
        except OSError:
            continue
        doc = read_json(full)
        if not isinstance(doc, dict) or doc.get("schema_version") != 1:
            continue
        did, name, when = doc.get("id"), doc.get("name"), doc.get("applied_at")
        if not isinstance(did, str) or not DESIGN_ID_RE.match(did) or not isinstance(name, str) \
                or not isinstance(when, str):
            continue
        rows.append({"id": did, "name": name, "pinned": doc.get("pinned") is True, "applied_at": when})
    rows.sort(key=lambda r: (r["applied_at"], r["id"]), reverse=True)
    return rows


def build_get_desk(now=None, paths=None):
    """The app's note of the Desk (desk-state.json), the keys it promises and nothing else. Writes nothing."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    outcome, state = read_design_state(paths)
    if outcome == "missing":
        return no_data("missing", "Sanduhr has not written the Desk state yet. Start Sanduhr; it writes the state at launch "
                                  "and whenever a Desk setting changes, within a few seconds. Then call get_desk again.")
    if outcome == "too_large":
        return no_data("too_large", "The Desk state is larger than 1 MB; it is not read. Restart Sanduhr.")
    if outcome == "schema_unsupported":
        return no_data("schema_unsupported", "The Desk state is from a different Sanduhr version. Update or restart Sanduhr.")
    if outcome == "unreadable":
        return no_data("unreadable", "The Desk state could not be read right now. Try again in a moment.")
    if outcome == "malformed":
        return no_data("malformed", "The Desk state is not readable JSON. Restart Sanduhr to write it again.")
    answer = {"status": "ok"}
    for key in DESIGN_STATE_KEYS:
        if state.get(key) is not None:
            answer[key] = state[key]
    if isinstance(state.get("writer_version"), str):
        answer["writer_version"] = state["writer_version"]
    answer["designs"] = read_saved_designs(paths)
    try:
        age = now.timestamp() - os.path.getmtime(paths.design_state)
        answer["state_age_seconds"] = int(min(2 ** 31 - 1, max(0, round(age))))
    except OSError:
        pass   # the age is a courtesy
    return answer


def design_answer(result, verdict, request_id):
    """The app's answer, passed on: its status (one of the four it may give), reasons, fonts, the what-changed
    lines and warnings; the fonts this server found stand in when the app gave none."""
    word = result.get("status")
    status = word if isinstance(word, str) and word in DESIGN_ANSWER_STATUSES else "rejected"
    answer = {"status": status}
    for key in ("reason", "reasons", "fonts", "changes", "warnings"):
        if result.get(key) is not None:
            answer[key] = result[key]
    if status == "rejected" and "reasons" not in answer and "reason" not in answer:
        answer["reason"] = "unexpected_answer"
    if "fonts" not in answer and verdict["fonts"]:
        answer["fonts"] = verdict["fonts"]
    answer["request_id"] = request_id
    return answer


def build_propose_desk(args, now=None, paths=None, wait=DESIGN_WAIT_SECONDS, poll=DESK_POLL_SECONDS,
                       sleep=time.sleep, clock=time.monotonic):
    """Checks the design here (a refusal returns status rejected with reasons and writes nothing), hands it to
    the app through desk-request.json and waits briefly for desk-result.json. Never changes the Desk: a whole
    design always waits for the user's Apply."""
    now = now or datetime.now(timezone.utc)
    paths = paths or Paths()
    args = args if isinstance(args, dict) else {}
    reasons = []
    unknown = sorted((k for k in args if k not in DESIGN_ARGS), key=u16)
    if unknown:
        reasons.append(design_reason("arguments", "unknown argument(s): " + ", ".join(design_clip(k, 20) for k in unknown[:5])
                                     + ". The arguments are design, name and note."))
    given = args.get("design")
    if not isinstance(given, dict):
        reasons.append(design_reason("design", "must be an object: a partial Desk design (see the tool description)"))
    if reasons:
        return {"status": "rejected", "reasons": reasons}

    # name and note on the call are the design's own, and win over any inside it.
    proposal = dict(given)
    if args.get("name") is not None:
        proposal["name"] = args["name"]
    if args.get("note") is not None:
        proposal["note"] = args["note"]

    _outcome, state = read_design_state(paths)
    verdict = design_validate(proposal, design_installed_fonts(state), design_monitors(state), design_current_monitors(state),
                              design_launcher_images(state, paths))
    if verdict["status"] == "rejected":
        return {"status": "rejected", "reasons": verdict["reasons"]}

    request_id = uuid.uuid4().hex
    request = {"schema_version": 1, "id": request_id, "requested_at": widget_stamp(now),
               "design": design_to_json(verdict["design"])}
    try:
        text = widget_json(request)
    except ValueError:
        return {"status": "rejected", "reasons": [design_reason("design", "is not readable as JSON text")]}
    if len(text.encode("utf-8")) > DESIGN_MAX_JSON_BYTES:
        return {"status": "rejected", "reasons": [design_reason("design", "is too large for the app to read")]}
    try:
        os.makedirs(paths.support_dir, mode=0o700, exist_ok=True)
        tmp = paths.design_request + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.replace(tmp, paths.design_request)   # atomic: the app never reads half a file
    except OSError as e:
        return {"status": "error", "reason": "request_write_failed",
                "remedy": "Could not queue the request (%s)." % type(e).__name__}

    deadline = clock() + wait
    while True:
        res = read_desk_result(paths.design_result, request_id)
        if res is not None:
            return design_answer(res, verdict, request_id)
        if clock() >= deadline:
            break
        sleep(poll)
    # The request stays for the app's next look within its ten-minute window.
    queued = {"status": "queued", "reason": "widget_not_responding", "request_id": request_id,
              "remedy": "Sanduhr did not answer within %d seconds. Start Sanduhr: it picks the request up within ten "
                        "minutes of when it was made and shows the design on Settings, Desk for the user to Apply or Dismiss."
                        % int(wait)}
    if verdict["fonts"]:
        queued["fonts"] = verdict["fonts"]
    return queued


def call_tool(name, args):
    """The payload for a tools/call, or None for an unknown tool."""
    args = args if isinstance(args, dict) else {}
    if name == "get_usage":
        return build_usage()
    if name == "get_local_burn_by_project":
        full = args.get("full_paths", False)
        return build_burn(window_arg(args, 7), full if isinstance(full, bool) else False)
    if name == "get_model_usage":
        return build_model_usage(window_arg(args, 7))
    if name == "get_usage_history":
        return build_history(window_arg(args, 30))
    if name == "ping":
        return build_ping()
    if name == "get_desk_messages":
        return build_desk_messages()
    if name == "propose_desk_messages":
        return build_propose_desk_messages(args)
    if name == "propose_theme":
        return build_propose_theme(args)
    if name == "watch_start":
        return build_watch_start(args)
    if name == "watch_update":
        return build_watch_update(args)
    if name == "watch_end":
        return build_watch_end(args)
    if name == "propose_now_playing_looks":
        return build_propose_now_playing_looks(args)
    if name == "propose_mod":
        return build_propose_mod(args)
    if name == "propose_config":
        return build_propose_config(args)
    if name == "propose_widget":
        return build_propose_widget(args)
    if name == "get_desk":
        return build_get_desk()
    if name == "propose_desk":
        return build_propose_desk(args)
    if name == "propose_sprite_motion":
        return build_propose_sprite_motion(args)
    if name == "get_mod_status":
        return build_get_mod_status(args)
    if name == "list_catalog":
        return build_list_catalog()
    if name == "propose_install":
        return build_propose_install(args)
    return None


def dispatch(msg):
    method, mid = msg.get("method"), msg.get("id")
    if method == "initialize":
        p = msg.get("params") or {}
        result(mid, {
            "protocolVersion": p.get("protocolVersion") or PROTOCOL_VERSION,
            "capabilities": {"tools": {"listChanged": False}},
            "serverInfo": {"name": "sanduhr", "title": "Sanduhr - Claude subscription usage",
                           "version": SERVER_VERSION},
        })
    elif method in ("notifications/initialized", "notifications/cancelled"):
        pass
    elif method == "ping":
        result(mid, {})
    elif method == "tools/list":
        result(mid, {"tools": TOOLS})
    elif method == "tools/call":
        params = msg.get("params") or {}
        name = params.get("name")
        payload = call_tool(name, params.get("arguments"))
        if payload is None:
            error(mid, -32602, "unknown tool")
            return
        result(mid, {"content": [{"type": "text", "text": json.dumps(payload, separators=(",", ":"))}],
                     "isError": False})
    elif mid is not None:
        error(mid, -32601, "method not found")


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except ValueError:
            error(None, -32700, "parse error")
            continue
        if isinstance(msg, dict):
            dispatch(msg)


if __name__ == "__main__":
    main()
