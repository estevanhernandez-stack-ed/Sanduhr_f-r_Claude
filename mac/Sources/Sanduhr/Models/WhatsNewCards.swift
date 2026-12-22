import Foundation

/// The release highlights What's New shows (item 57), one small typed array per release so Swift
/// 6.0 and 6.1 type-check them quickly. A later release adds its own array and joins it to
/// `table`; nothing else changes. Write them in the app's voice: short, plain, second person,
/// sentence case, periods. Related features share one card: it sits in the array of the
/// newest release it covers and lists every release it spans (`versions:`).
extension WhatsNew {
    static var table: [WhatsNewCard] {
        release2530 + release2520 + release2510 + release2500 + release2490 + release2480 + release2470 + release2460 + release2450 + release2440 + release2430 + release2420 + release2410 + release2400 + release2390 + release2380 + release2370 + release2360 + release2350 + release2340 + release2330 + release2320 + release2310 + release2300 + release2290 + release2280 + release2270 + release2260 + release2250 + release2240 + release2230 + release2220 + release2210 + release2200 + release2190 + release2180 + release2170 + release2160 + release2150 + release2140 + release2130 + release2120 + release2110 + release2100 + release290 + release280 + release270 + release260 + release250 + release240
    }

    static let release2530: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.53.0", id: "launcher",
            title: "The Launcher",
            body: "Big Desk buttons that open an app or a link. Give one a sprite and it can walk the Desk, or run from your pointer while Claude Code works until you catch it.",
            art: .symbol("square.grid.3x3"), destination: .launcher),
        WhatsNewCard(
            version: "2.53.0", id: "saved-designs",
            title: "Your Desk designs, kept",
            body: "Every design Claude applies is saved, and so is the Desk it replaced. Save this Desk keeps one you tuned by hand, and Settings, Desk, Designs switches between them.",
            art: .symbol("square.stack.3d.up"), destination: .deskLayout),
    ]

    static let release2520: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.52.0", id: "privacy-disclosure",
            title: "What leaves your Mac",
            body: "Settings, Privacy now lists every place Sanduhr connects to and what it sends, and every change an agent can make through Sanduhr, with what is on and where to turn it off.",
            art: .symbol("network.badge.shield.half.filled"), destination: .privacy),
    ]

    static let release2510: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.51.0", id: "streamer-mode",
            title: "Streamer mode",
            body: "One switch turns your accounts, folders and projects into codenames everywhere Sanduhr draws them, and meeting titles read Meeting. Live numbers stay, and you can rename any codename.",
            art: .symbol("eye.slash"), destination: .privacy),
    ]

    static let release2500: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.50.0", id: "sanduhr-desk",
            title: "Sanduhr für Claude is now Sanduhr Desk",
            body: "Same app, same settings, a new name to match Windows. Two more looks join the gallery: Ice, handwriting in a cold gradient, and Dashboard, rings and watchers on plates.",
            art: .symbol("sparkles"), destination: .deskLayout),
    ]

    static let release2490: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.49.0", id: "desk-looks",
            title: "Ready-made Desk looks",
            body: "Five complete looks for your Desk, from a slanted fold to a quiet corner: one click applies one, it fits your wallpaper, and Put my Desk back undoes it. A neon glow can light the ink too.",
            art: .symbol("paintpalette"), destination: .deskLayout),
    ]

    static let release2480: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.48.0", id: "codex-everywhere",
            title: "Codex, in more places",
            body: "Codex cards get a sparkline, a Codex limit pulses the Desk meters that show it, and Combine can add it to your statusline. Trends now counts every agent.",
            art: .symbol("chart.xyaxis.line"), destination: .usage),
    ]

    static let release2470: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.47.0", id: "agent-notifications",
            title: "Know when your agent is done",
            body: "A macOS notification, a Desk card or a notch glow tells you when Claude Code or Codex finishes a long turn, or Claude Code waits on you. Turn them on in Settings, Notifications.",
            art: .symbol("bell.badge"), destination: .notifications),
    ]

    static let release2460: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.46.0", id: "codex-limits",
            title: "Codex limits, beside Claude's",
            body: "Turn on Codex in Settings, Usage, Sources and the widget shows its 5-hour and weekly limits under Claude's. Sanduhr reads Codex's own logs on this Mac, so there's no sign-in.",
            art: .symbol("gauge.with.dots.needle.67percent"), destination: .usage),
        WhatsNewCard(
            version: "2.46.0", id: "every-agents-burn",
            title: "Every agent's burn on the Usage page",
            body: "Codex and the Antigravity CLI join Claude Code on the Usage page and in the widget footer. Antigravity counts activity only, and both are read from files on this Mac.",
            art: .symbol("chart.bar.xaxis"), destination: .usage),
    ]

    static let release2450: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.45.0", id: "desk-every-display-finished",
            title: "The Desk on every display, finished",
            body: "The companion lives on the display you put it on. Every display's Desk keeps clear of its Dock and notch, and every copy of a piece takes clicks, slanted stacks included.",
            art: .symbol("display.2"), destination: .deskLayout),
    ]

    static let release2440: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.44.0", id: "desk-per-display",
            title: "The Desk on every display",
            body: "Each Desk piece can sit on your main display, on all of them or on one you pick. Open Settings, Desk, Layout, or drag a piece across displays in Arrange Desk.",
            art: .symbol("display.2"), destination: .deskLayout),
    ]

    static let release2430: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.43.0", id: "sprites-in-and-out",
            title: "Sprites in and out",
            body: "A GIF or an Aseprite export becomes a sprite, Use my own art has a column for each growth stage, and Export saves a pack made here as a zip. Open Settings, Widgets.",
            art: .symbol("square.and.arrow.up"), destination: .widgets),
    ]

    static let release2420: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.42.0", id: "widget-from-file",
            title: "Install a widget from a file",
            body: "A widget pack from a pack maker such as SpriteForge installs from its zip, and a sprite becomes your companion. Open Settings, Widgets and choose Install widget from file.",
            art: .symbol("shippingbox"), destination: .widgets),
    ]

    static let release2410: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.41.0", id: "choose-what-shows",
            title: "Choose what Sanduhr shows",
            body: "Set up Sanduhr turns the Desk's pieces, Drawers and usage tracking on or off in one place. Open it from the menu bar item or Settings, General.",
            art: .symbol("checklist"), destination: .general, opensSetup: true),
    ]

    static let release2400: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.40.0", id: "drawers",
            title: "Drawers for your Desktop",
            body: "Turn on Drawers in Settings and your Desktop sorts into folders that sit on the Desk, once you approve a review. Every move can be undone, and turning Drawers off puts every file back.",
            art: .symbol("tray.2"), destination: .drawers),
    ]

    static let release2390: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.39.0", id: "new-sprite",
            title: "A sprite from your own art",
            body: "In Settings, Widgets, choose New sprite from an image, set the cell size and tag which cells walk, sit, nap, cheer and worry. Your PNG is copied into the sprite's folder and goes nowhere else.",
            art: .symbol("photo.badge.plus"), destination: .widgets),
        WhatsNewCard(
            version: "2.39.0", id: "sprite-motion",
            title: "Claude maps its motion",
            body: "With the Sanduhr MCP server installed, Claude can suggest how a sprite you made moves, from its frame size and cell count and never the picture. Preview it on the Desk, then Apply or Decline.",
            art: .symbol("figure.walk"), destination: .widgets),
        WhatsNewCard(
            version: "2.39.0", id: "live-bars",
            title: "Now playing bars that move",
            body: "Turn on Live audio bars in Settings, Now Playing, and the Desk's bars move with how loud the playing app is. macOS asks once; Sanduhr keeps one level in memory and never records audio.",
            art: .symbol("waveform"), destination: .nowPlaying),
    ]

    static let release2380: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.38.0", id: "system-piece",
            title: "CPU, memory and disk on the Desk",
            body: "A new System piece shows how hard your Mac is working. It reads locally every few seconds while the Desk shows, and nothing is sent or saved.",
            art: .symbol("cpu"), destination: .deskLayout),
        WhatsNewCard(
            version: "2.38.0", id: "weather-piece",
            title: "Weather on the Desk",
            body: "Look up a city in Settings, Weather and place the piece. Only the city name and rounded coordinates go to Open-Meteo, no account or Location Services, and you can give the place a nickname.",
            art: .symbol("cloud.sun"), destination: .weather),
        WhatsNewCard(
            version: "2.38.0", id: "ci-runners",
            title: "CI runners as watchers",
            body: "Turn on Show my CI runners' jobs in Settings, Watchers and every job a GitHub Actions runner in Docker runs gets a card. Off by default, local to this Mac.",
            art: .symbol("shippingbox"), destination: .watchers),
    ]

    static let release2370: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.37.0", id: "claude-desk",
            title: "Claude shapes your Desk",
            body: "With the Sanduhr MCP server installed, Claude can read your Desk and suggest a whole look. Preview it, then Apply or Dismiss; Put my Desk back undoes an Apply.",
            art: .symbol("sparkles"), destination: .deskLayout),
        WhatsNewCard(
            version: "2.37.0", id: "slant-and-styles",
            title: "Slant and meter styles",
            body: "In Settings, Desk, slant a whole place from -20 to 20 degrees and give the Claude meters a Slim, Ring or Ticks look.",
            art: .symbol("gauge.with.dots.needle.33percent"), destination: .deskLayout),
        WhatsNewCard(
            version: "2.37.0", id: "font-packs",
            title: "Font packs",
            body: "Font packs from the catalog join the Desk and widget font lists. They load for Sanduhr only and never install on your Mac.",
            art: .symbol("textformat"), destination: .widgets),
    ]

    static let release2360: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.36.0", id: "claude-widgets",
            title: "Claude can make you a widget",
            body: "With the Sanduhr MCP server installed, Claude can design a sprite or a palette. Preview it on the Desk, then Apply or Dismiss; nothing installs until you say.",
            art: .symbol("wand.and.stars"), destination: .widgets),
        WhatsNewCard(
            version: "2.36.0", id: "own-art",
            title: "Use your own art",
            body: "On a sprite you made here, pick your own PNG for each stage. It's copied into the widget and stays on this Mac.",
            art: .symbol("photo"), destination: .widgets),
    ]

    static let release2350: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.35.0", id: "widgets-catalog",
            title: "Widgets, from a catalog",
            body: "Settings, Widgets lists signed widget packs: themes, palettes and sprites. Sanduhr verifies every pack before it installs it.",
            art: .symbol("square.grid.2x2"), destination: .widgets),
        WhatsNewCard(
            version: "2.35.0", id: "desk-companion",
            title: "A companion on the Desk",
            body: "Install a sprite pack, then place the Companion in Settings, Desk. It grows with the days you code and reacts to your limits.",
            art: .symbol("pawprint"), destination: .deskLayout),
        WhatsNewCard(
            version: "2.35.0", id: "oled-care",
            title: "OLED care",
            body: "In Settings, Desk, off until you turn it on: the Desk drifts a few points every few minutes, dims when you're away and never holds pure white.",
            art: .symbol("display"), destination: .deskLayout),
    ]

    static let release2340: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.34.0", id: "plan-label",
            title: "Your plan on the widget",
            body: "The footer shows your plan, Max \u{00D7}20, Max, Team or Pro. Settings, Accounts shows each account's.",
            art: .symbol("person.crop.circle.badge.checkmark"), destination: .credentials),
    ]

    static let release2330: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.33.0", id: "lock-screen-line",
            title: "A line on the lock screen",
            body: "Settings, Lock Screen puts your Claude usage, its reset time and any watcher waiting for you under the clock. Only counts, percents and times are shown.",
            art: .symbol("lock.display"), destination: .lockScreen),
    ]

    static let release2320: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.32.0", id: "session-card-up",
            title: "What a session starts with, up top",
            body: "Mods & Config shows what a new Claude Code session loads above the tabs, on every tab. Search Settings finds it too.",
            art: .symbol("text.below.photo"), destination: .mods),
    ]

    static let release2310: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.31.0", id: "breath-layer",
            title: "The glass breathes for free",
            body: "The widget's pulse now runs on the graphics layer instead of redrawing fifteen times a second. Idle CPU drops to well under one percent of a core.",
            art: .symbol("leaf"), destination: .general),
    ]

    static let release2300: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.30.0", id: "pill-indicators",
            title: "Camera and mic on the pill",
            body: "On a Mac without a notch the camera and mic indicators draw beside the pill's text instead of in a tab underneath it. The pill also keeps clear of the status items.",
            art: .symbol("camera"), destination: .notch),
        WhatsNewCard(
            version: "2.30.0", id: "idle-cpu",
            title: "Lighter when idle",
            body: "The local Claude Code scan reads each folder's file times in one pass instead of a call per transcript. Sanduhr idles on a fraction of the CPU it used.",
            art: .symbol("leaf"), destination: .usage),
    ]

    static let release2290: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.29.0", id: "desk-only-tour",
            title: "A tour for the Desk on its own",
            body: "Choose Just the Desk on the welcome sheet and a three-step tour shows the desktop, the menu bar and the notch, then where sign-in lives. Take the Tour… shows it again any time.",
            art: .symbol("map"), destination: .deskLayout),
    ]

    static let release2280: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.28.0", id: "no-notch-pill",
            title: "The island, on any screen",
            body: "A Mac without a notch can draw the island's wing text as a pill over the middle of the menu bar. Switch it on under Settings, Desk, Notch.",
            art: .symbol("capsule"), destination: .notch),
    ]

    static let release2270: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.27.0", id: "desk-under-files",
            title: "The Desk under your files",
            body: "Keep the Desk under desktop icons puts files on top of its text, and a plate behind each piece keeps it readable. Meeting rows and watchers still take their clicks.",
            art: .symbol("square.3.layers.3d.down.right"), destination: .deskLayout),
        WhatsNewCard(
            version: "2.27.0", id: "mods-first-run",
            title: "Mods & Config, from the top",
            body: "The page opens on Meters above the prompt, one row per folder, and keeps the rest under More until you have a mod to manage.",
            art: .symbol("list.bullet.rectangle"), destination: .mods),
    ]

    static let release2260: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.26.0", id: "carry-more",
            title: "Packs carry more, and say what they don't",
            body: "Plugins from a folder and switch values now travel, every pack lists what to carry by hand, and Claude can propose config for you to review.",
            art: .symbol("suitcase"), destination: .mods),
    ]

    static let release2250: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.25.0", id: "typed-name-blue",
            title: "The name to type, in blue",
            body: "Keeping or trying a high-risk mod asks for its name. The name now shows in blue, and the field is ready for it.",
            art: .symbol("character.cursor.ibeam"), destination: .mods),
    ]

    static let release2240: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.24.0", id: "marketplace",
            title: "A marketplace of your own",
            body: "Publish a kept mod to your own git repo. Any machine adds it once with claude plugin marketplace add and installs your mods by name.",
            art: .symbol("shippingbox"), destination: .mods),
    ]

    static let release2230: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.23.0", id: "watch-words",
            title: "Watch words for work",
            body: "List the names that mean work. Export Config flags a work folder's rows that hold one and leaves them out unless you check them.",
            art: .symbol("eye.trianglebadge.exclamationmark"), destination: .mods),
    ]

    static let release2220: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.22.0", id: "any-agent",
            title: "A config for any coding agent",
            body: "Export Config can add a folder for Codex, Gemini CLI, Cursor and VS Code: your skills, agents and commands as skills, an AGENTS.md, and MCP servers in each one's format.",
            art: .symbol("person.2.badge.gearshape"), destination: .mods),
    ]

    static let release2210: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.21.0", id: "share-mod",
            title: "Share a mod",
            body: "Export a kept mod to one pack file. Opened on another Mac, it waits for Check and Try before it runs.",
            art: .symbol("shippingbox"), destination: .mods),
        WhatsNewCard(
            version: "2.21.0", id: "config-pack",
            title: "Carry a Claude Code config",
            body: "Export Config on By Folder packs a folder's agents, skills, plugins, MCP servers and settings, never a secret value. Open it into another folder, with Undo Import to take it back.",
            art: .symbol("square.and.arrow.up.on.square"), destination: .mods),
        WhatsNewCard(
            version: "2.21.0", id: "try-proposal",
            title: "Try a proposed mod",
            body: "A mod Claude proposed can run in one session once Check passes, before you keep it.",
            art: .symbol("play.rectangle"), destination: .mods),
    ]

    static let release2200: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.20.0", id: "new-mod",
            title: "Build a mod with Claude",
            body: "New Mod writes the prompt for your idea. Keep a mod Claude made in a session, or review one Claude proposes, before it runs anywhere.",
            art: .symbol("wand.and.stars"), destination: .mods),
        WhatsNewCard(
            version: "2.20.0", id: "mod-studio",
            title: "Mod Studio",
            body: "Preview the band above the prompt in every state with demo numbers, then pick its meters, style, label and motion per folder.",
            art: .symbol("paintpalette"), destination: .mods),
        WhatsNewCard(
            version: "2.20.0", id: "compact-catalog",
            title: "A shorter Catalog",
            body: "One line per item with a dot per folder. Search marks what matched, groups and runs fold, and By Folder opens on your mods and plugins.",
            art: .symbol("list.bullet.rectangle"), destination: .mods),
        WhatsNewCard(
            version: "2.20.0", id: "notch-keeps-settings",
            title: "The notch keeps your place",
            body: "With Settings open, a click on the notch brings it forward on the page you were on.",
            art: .symbol("macbook"), destination: .notch),
    ]

    static let release2190: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.19.0", id: "account-folder",
            title: "Each account knows its folder",
            body: "On Accounts, link an account to its Claude Code folder and mark it Work or Personal. Mods & Config names the folder after it.",
            art: .symbol("link"), destination: .credentials),
        WhatsNewCard(
            version: "2.19.0", id: "seat-statusline",
            title: "Every folder's statusline",
            body: "By Folder shows each folder's statusline, led by its account's name, with segments to pick and style and a live preview.",
            art: .symbol("terminal"), destination: .mods),
        WhatsNewCard(
            version: "2.19.0", id: "hide-hourglass",
            title: "Hide the hourglass",
            body: "Sanduhr can leave the menu bar. Open it again to get the widget, and quit from the foot of any Settings page.",
            art: .symbol("hourglass"), destination: .general),
    ]

    static let release2180: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.18.0", id: "mods-catalog",
            title: "Everything your Claude Code loads",
            body: "Mods & Config opens on a Catalog of every plugin, skill, agent, command and MCP server, grouped, with what needs a look first.",
            art: .symbol("square.grid.2x2"), destination: .mods),
        WhatsNewCard(
            version: "2.18.0", id: "session-load",
            title: "What a session starts with",
            body: "Each folder shows about how many tokens its skill listing takes, and turns orange when Claude Code would cut descriptions.",
            art: .symbol("gauge.with.dots.needle.67percent"), destination: .mods),
        WhatsNewCard(
            version: "2.18.0", id: "compare-seats",
            title: "Compare two folders",
            body: "The Compare tab shows what only one folder has, what differs and what matches, side by side.",
            art: .symbol("rectangle.split.2x1"), destination: .mods),
    ]

    static let release2170: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.17.0", id: "reset-sanduhr",
            title: "Reset Sanduhr",
            body: "About can now remove everything Sanduhr wrote, one checkbox per part. Claude Code folders go back to how they were before Sanduhr.",
            art: .symbol("arrow.counterclockwise"), destination: .about),
        WhatsNewCard(
            version: "2.17.0", id: "signed-out-clarity",
            title: "Clear when you're signed out",
            body: "Accounts walks you through a first sign-in, Usage says when it shows saved history, and empty notch wings fold away.",
            art: .symbol("person.crop.circle.badge.exclamationmark"), destination: .credentials),
        WhatsNewCard(
            version: "2.17.0", id: "mods-folders",
            title: "Your Claude Code folders",
            body: "Add Folder… on Mods & Config keeps a folder Sanduhr didn't find. Sanduhr now reads the settings file Claude Code actually uses.",
            art: .symbol("folder.badge.plus"), destination: .mods),
    ]

    static let release2160: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.16.0", id: "per-seat-meters",
            title: "Each Claude Code folder, its own meters",
            body: "Link an account to each Claude Code folder in Accounts, and sessions there show that account's meters, whichever one Sanduhr shows.",
            art: .symbol("person.2"), destination: .credentials),
    ]

    static let release2150: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.15.0", id: "just-the-desk",
            title: "Just the Desk",
            body: "No Claude account? The welcome sheet can set Sanduhr up as the Desk on its own. Sign in any time to add your meters.",
            art: .preview(.deskMessage), destination: .deskLayout),
    ]

    static let release2140: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.14.0", id: "shortcut-app-menus",
            title: "Shortcuts that check your apps",
            body: "Turn on Also check other apps' menus and General names the app and menu item a new shortcut would take keys from.",
            art: .symbol("menubar.rectangle"), destination: .general),
        WhatsNewCard(
            version: "2.14.0", id: "sign-in-reminders",
            title: "Quiet the sign-in reminder",
            body: "Using the Desk without Claude? Alerts has a switch for the sign-in line on the Desk and notch.",
            art: .symbol("person.crop.circle.badge.questionmark"), destination: .alerts),
    ]

    static let release2130: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.13.0", id: "meter-history",
            title: "Your meters over time",
            body: "Claude Usage has a Meters tab: a week or a month of each limit, for one account or all of them, and Export CSV.",
            art: .symbol("chart.xyaxis.line"), destination: .usage),
    ]

    static let release2120: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.12.0", id: "shortcut-awareness",
            title: "Shortcuts that check with macOS",
            body: "Keys macOS already uses are named before they're saved, and Test It tells you whether your keys reach Sanduhr.",
            art: .symbol("keyboard.badge.ellipsis"), destination: .general),
    ]

    static let release2110: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.11.0", id: "settings-pages",
            title: "Settings, sorted by task",
            body: "Sixteen pages in five groups, every control in one place, and every Settings… button names the page it opens. Your choices carried over.",
            art: .symbol("sidebar.left"), destination: .general),
        WhatsNewCard(
            version: "2.11.0", id: "settings-search",
            title: "Find any setting",
            body: "Search over the sidebar, or press Command-F. Pick a match and the page opens scrolled to it, lit for a moment.",
            art: .symbol("magnifyingglass"), destination: .general),
        WhatsNewCard(
            version: "2.11.0", id: "shortcut-keys",
            title: "Pick your own shortcuts",
            body: "On General, click a shortcut's keys and press new ones. Reset puts ⌥S or ⌥J back.",
            art: .symbol("keyboard"), destination: .general),
        WhatsNewCard(
            version: "2.11.0", id: "account-status",
            title: "See that you're signed in",
            body: "Accounts shows Active and Signed in in green beside each name, and keeps sign-in tools folded while an account works.",
            art: .symbol("person.crop.circle.badge.checkmark"), destination: .credentials),
    ]

    static let release2100: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.10.0", id: "arrange-desk",
            title: "Arrange the Desk on the desktop",
            body: "Choose Arrange Desk… and drag pieces to any of eight places, reorder them and resize them right on the desktop. Return keeps it, Escape puts it back.",
            art: .symbol("hand.draw"), destination: .deskLayout),
        WhatsNewCard(
            version: "2.10.0", id: "above-the-prompt",
            title: "Meters and watchers above the prompt",
            body: "In Claude Code, Sanduhr's meters can sit above the prompt with your styles and real motion, and watchers can show there as rows.",
            art: .symbol("rectangle.topthird.inset.filled"), destination: .mods),
        WhatsNewCard(
            version: "2.10.0", id: "song-looks",
            title: "A look for every song",
            body: "Now playing can wear a gradient and letter style per song, suggested by Claude and approved by you. Themes can style the widget's title too.",
            art: .preview(.nowPlaying), destination: .nowPlaying),
        WhatsNewCard(
            version: "2.10.0", id: "desk-clicks",
            title: "The clock and message answer clicks",
            body: "Two-finger click the clock or the message for Sanduhr's menu and their settings. A switch on the Desk page lets clicks through instead.",
            art: .symbol("cursorarrow.click"), destination: .deskLayout),
        WhatsNewCard(
            version: "2.10.0", id: "mod-switches",
            title: "Switch Sanduhr's mod per folder",
            body: "Meters above the prompt, at the top of Mods & Config, turns Sanduhr's meters mod on or off for each folder, and removes it cleanly.",
            art: .symbol("cube"), destination: .mods),
    ]

    static let release290: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.9.0", id: "message-editor",
            title: "Desk messages without the tags",
            body: "Add lines by day or date and style them with buttons: colors, palettes, letter styles, write-in and sweep. Birthdays add to the day instead of replacing it.",
            art: .preview(.deskMessage), destination: .message),
        WhatsNewCard(
            version: "2.9.0", id: "desk-layout",
            title: "Arrange the Desk your way",
            body: "Eight places to put each piece, the order you want in each, and a size for every piece, with a live map of the screen.",
            art: .symbol("rectangle.3.group"), destination: .deskLayout),
        WhatsNewCard(
            version: "2.9.0", id: "settings-previews",
            title: "See it before you set it",
            body: "Every Settings page that changes something you see now shows a live preview of it, drawn the way the real thing draws.",
            art: .symbol("eye.square"), destination: .notch),
        WhatsNewCard(
            version: "2.9.0", id: "estefont-pro",
            title: "EsteFont Pro",
            body: "A cleaner cut of the Desk's handwriting, now the default for new installs. EsteFont 26 stays in the list.",
            art: .preview(.font), destination: .deskLook),
        WhatsNewCard(
            version: "2.9.0", id: "mods-page",
            title: "Your Claude Code mods, in one place",
            body: "Mods & Config lists what each Claude Code folder loads and what every mod can touch. Check runs Claude Code's own validation without running the mod.",
            art: .symbol("cube"), destination: .mods),
        WhatsNewCard(
            version: "2.9.0", id: "camera-mic",
            title: "Camera and mic on the notch",
            body: "A mic glyph while any app listens, and a red dot for cameras whose own light you can't see. Indicators only: Sanduhr never mutes or records.",
            art: .symbol("video.fill"), destination: .notch),
    ]

    static let release280: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.8.0", id: "watchers",
            title: "Watchers on the notch and the Desk",
            body: "When an agent waits on a build, a release or a long task, a live card shows its progress, glows when it needs you and fades when it passes. Turn it on in Watchers.",
            art: .symbol("eye"), destination: .watchers),
        WhatsNewCard(
            version: "2.8.0", id: "combine-statusline",
            title: "Your statusline and Sanduhr's, combined",
            body: "Keep your own statusline and add Sanduhr's meters, choosing each segment you keep and styling it with colors, gradients and letter styles.",
            art: .symbol("terminal"), destination: .integrations),
    ]

    static let release270: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.7.0", id: "sign-in",
            title: "Sign in inside Sanduhr",
            body: "Sign in to Claude in Sanduhr's own window, with no DevTools and no cookies to copy. An account made with Google gets the steps to paste its key instead.",
            art: .symbol("person.badge.key"), destination: .credentials),
        WhatsNewCard(
            version: "2.7.0", id: "tour",
            title: "A tour of Sanduhr",
            body: "A short tour of the widget, the Desk, the menu bar, accounts and Claude Code, with your own numbers. Take it any time from About or the menus.",
            art: .symbol("map"), destination: .about),
        WhatsNewCard(
            versions: ["2.6.0", "2.7.0"], id: "now-playing",
            title: "Now playing on the notch and the Desk",
            body: "The song or video playing on your Mac can show on a notch wing or in a Desk corner. Click it to play or pause; when nothing plays, the spot shows your meters or the time.",
            art: .preview(.nowPlaying), destination: .nowPlaying),
    ]

    static let release260: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.6.0", id: "claude-suggests",
            title: "Claude writes your messages and themes",
            body: "With the Sanduhr MCP server installed, Claude Code can suggest Desk messages, with effects like {glow} and {write}, and widget themes with a live preview. Nothing changes until you approve it.",
            art: .preview(.deskMessage), destination: .message),
        WhatsNewCard(
            version: "2.6.0", id: "dock-aware-desk",
            title: "The Desk moves clear of the Dock",
            body: "Whatever sits in a corner on the Dock's side stays just clear of it, and rises with a Dock that hides.",
            art: .symbol("dock.rectangle"), destination: .deskLayout),
        WhatsNewCard(
            version: "2.6.0", id: "estefont",
            title: "EsteFont 26, built in",
            body: "The Desk's handwriting now ships inside Sanduhr, so it draws the same on any Mac. You can pick it for the widget too.",
            art: .preview(.font), destination: .deskLook),
    ]

    static let release250: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.5.0", id: "usage-page",
            title: "The Usage page",
            body: "See each account's Claude Code tokens by day, week and session, with its top projects. You choose what Sanduhr keeps for each account.",
            art: .symbol("chart.bar.xaxis"), destination: .usage),
        WhatsNewCard(
            version: "2.5.0", id: "integrations",
            title: "Claude Code integrations",
            body: "Install the MCP tools, the statusline, the meters above the prompt and the Claude Code hook, which lights the notch when Claude needs you. Each one says what it adds before it installs.",
            art: .symbol("puzzlepiece.extension"), destination: .integrations),
    ]

    static let release240: [WhatsNewCard] = [
        WhatsNewCard(
            version: "2.4.0", id: "accounts",
            title: "More than one Claude account",
            body: "Add each account with its own key and history, switch from the name chip or the Accounts menu, or let Sanduhr follow the account you're using.",
            art: .symbol("person.2"), destination: .credentials),
        WhatsNewCard(
            version: "2.4.0", id: "menu-bar",
            title: "The menu bar and limits that come and go",
            body: "Choose what the menu bar shows: session, weekly, whichever is higher, or both in turn. Hide a promo limit; it comes back when it resets or refills.",
            art: .preview(.menuBar), destination: .general),
    ]
}
