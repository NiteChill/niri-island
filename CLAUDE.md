# Quickshell config: macOS-style bar + Dynamic Island notch

QML shell for Quickshell 0.3 on niri (Wayland, Fedora). Entry point: `shell.qml`.
Since 2026-11-23 (built on the `menu-bar` branch, merged into main on 2026-11-24; the previous island-only
design is the `v0.1-island` tag, pushed so the README's pointer works) the shell
is a top bar like macOS's with a notch in the middle like the iPhone's Dynamic Island:
- the **bar**: the focused app and the workspaces at the left; the tray, Wi-Fi, battery, quick
  settings and the clock at the right, white over a black-to-transparent gradient. Each icon opens its
  **dropdown** right under it (Wi-Fi, battery, quick settings, calendar; Bluetooth's from quick settings): calm, Mac-menu-like
  (a title, a switch, the list), frosted glass (one look: no light theme).
- the **notch** shows only what happens *now*: volume / brightness / mic feedback, alerts (low battery,
  charging, Wi-Fi connected, headphones, messages, goodbye) and the music playing (its base layer). A click
  on the music grows it into the media controls; a click on the resting notch opens the notification center.
- the **dock** (since 2026-12-02, the user: "make a macos dock ... take measurement, animation, reflection
  and everything from official macos publishment or reports"): the apps kept, the ones running, the Trash,
  along the bottom; magnification, bounces, menus, drag to reorder / remove. See "The dock" below.
- **notifications** drop in from above the screen's edge as cards under the notch, several at once, and
  stay in a history (the center) saved across reboots. Screenshots are cards that pile up.
Since 2026-11-30 the notch and everything that comes out of it copy **Apple's Mac Dynamic Island** (the
touchscreen MacBook Pro, macOS 27) as closely as can be measured, the user: "make it look the exact same...
really just match it pixel for pixel". See "Apple's Mac island" below for the measured spec and its sources.
Why (the user): discoverability. Everything was hidden behind the island and the launcher; "it's easy
for me because I know all the things. not everyone will". The island-centred design (idle island, calm
mode, panels inside the island, blur) was dropped on purpose: don't bring it back. (A separate "drop"
island + liquid shader existed even before; also removed on purpose.)

## Non-negotiable rules (read first)

1. **Every value is a setting** (described in `config/schema.json`, listed in `config/config.jsonc`). Sizes, paddings, gaps, colors, opacities, durations,
   delays, springs, counts, text sizes, icon names, formats, thresholds: if it's a number, color or string
   that shapes how something looks or behaves, it comes from `Config.<section>.<key>`, never a literal in QML.
   When in doubt, expose it. The user wants everything customizable.
2. **Every setting gets a description in `config/schema.json`, in the same change.** No exceptions, including
   small tweaks and settings added while fixing something else. The entry needs `key`, `label`, a plain-language
   `description` (what the user sees change, written for a non-developer), `type`, `default` (the shipped
   value: the schema holds the defaults), `min`/`max`/`step`/`unit` for numbers, `"advanced": true` for technical knobs, and the
   right section/group. Renaming or removing a setting means updating the schema, then
   `python3 tools/check-config.py --rewrite`.
3. **Run `python3 tools/check-config.py` before you finish.** It must print `OK`. It fails on undocumented
   values, out-of-range values, QML reading a `Config` path that isn't in the schema, a schema section not
   exposed in `services/Config.qml`, a setting missing from config.jsonc (or listed there with a stale commented
   default), an SVG that uses something Icon can't draw (<use>, <image>, <text>, clip-path, mask, dashes), and a
   setting nothing reads (remove it, or wire it up).
4. **Notify the user when you're done** with a task: send a notification to the running island, the
   desktop's notification server (`notify-send -a "Claude Code" "Done" "<one line: what changed>"`). Every
   time, at the very end, after the checks pass.

The only literals allowed in QML: 0 / 1 / 0.5-style maths (centering, halves, full opacity), easing curve
names, and logic constants that are not a preference (e.g. array indexes, 6 degrees per second). Nothing visual.

## Structure

```
shell.qml              entry point: ONE top window (Overlay layer, the whole screen tall, reserves bar.height,
                       takes the pointer only where something is drawn: `mask`), holding Bar, the notification
                       stack, the dropdown card and the notch (Island + AllModes); islandState (= Activity.current,
                       else "rest"), root.open(name, byKeyboard), keyboard focus, IPC; click outside (`outside`)
                       + spotlightWindow / menusWindow (blur-only windows, nothing drawn: Spotlight's blur
                       under topBar, the dock's label and menu under dockWindow; each window its own niri rule)
                       + glassWindow ("quickshell-glass": quick settings' pieces, ControlCenter + ccArea, a
                       full-screen Overlay window of its own above topBar, ignoring exclusive zones so both
                       share coordinates; niri draws it as Liquid Glass and topBar as a plain blur, a layer rule
                       per namespace: see "Two blurs" below; it takes the keyboard while quick settings is open)
                       + dockWindow (the dock, its own full-screen Overlay window, never resized, ignoring exclusive zones,
                       input only where drawn) and dockReserve (a bare window keeping dock.reserved free at
                       the bottom: a full-height window with its own exclusive zone would be laid out under
                       the bar's)
ScreenCorners.qml      rounded screen corners (config screenCorners): 4 click-through overlay windows per screen
surfaces/
  Bar.qml              the bar: gradient, app name + workspace dots (left), tray + status icons + clock (right,
                       BarItems with their dropdown's name); anchorFor(name) = where a dropdown hangs
  Dock.qml             the dock: a ListModel synced in place from Sys.Dock.items (each icon keeps its
                       bounce, grows in / shrinks out), `layout` (one JS pass: slots, magnification, the
                       hole a dragged icon would drop into), the glass + rim + reflections, the separator,
                       the Trash, the name label, DockMenu; hiding (fullscreen / autohide + bottom edge)
  ControlCenter.qml    quick settings' own surface: no card, its pieces pop out of the bar's icon (CcModule)
  Dropdown.qml         the dropdowns' card: an Island (attached false, corner role "menu", theme colors) holding
                       AllDropdowns; hangs under Bar.anchorFor(Activity.dropdown), else under the notch; appears
                       at its size from nothing (fade + panel.appear.scale), springs size + x between dropdowns
  IslandBubble.qml     the second live activity (Activity.bubble), a circle budding off the notch's right end
                       with a liquid neck (island.bubble.*); declared before the Island (born behind it)
  NotificationStack.qml under the notch: the banners (ListView over Inbox.banners: drop in from above the screen,
                       others spring down) and the center (black pill + count + Clear all, NEW / OLD chips,
                       Inbox.model; Escape closes it)
config/
  schema.json          every setting described (section, group, label, type, default...). The defaults ARE
                       the shipped shell
  config.jsonc         the user's values. JSON with comments + trailing commas (Config.jsonc). Lists every
                       setting commented out at its default (`// "radius": 40,`); only the curated ones the
                       desktop settings app exposes are active (island.shape, island.cornerSmoothing,
                       <alert>.enabled...). Object { } lines always stay active, so uncommenting one line works.
                       Prose comments only in the /* */ header (the checker uncomments every `//` line).
                       Regenerate with `python3 tools/check-config.py --rewrite` (keeps active lines; always lays the file
                       out in the schema's order). Its first key "$schema": "./config.schema.json" tells Zed / VS
                       Code that comments and trailing commas are allowed
  config.schema.json   that editor schema (allowComments, allowTrailingCommas). Not the settings' schema
services/              singletons (registered in services/qmldir)
  Config.qml           schema defaults + config.jsonc; Config.<section>.<key>. Also the corner helpers
                       (Config.corner / inner / restCorner / restHeight / attached), the glass's colors (Config.theme =
                       colors.glass; Config.frosted(color) = see-through over the blur) and the font's axes
                       (Config.axes(size, weight)). Each section is a `readonly property var foo: data.foo` line
  system/Dock.qml      the dock's data: pins (dock.json in statePath; no file = dock.apps), running apps
                       grouped by desktop entry from Sys.Niri.windows, launching (until a window shows,
                       dock.launch.timeout), urgent, the Trash (gio monitor; its icons via bin/icon);
                       activate / launch / quit / move / pin / unpin / openTrash / emptyTrash / trashFiles
  system/              ALL system data and actions, one singleton per area (split out of the 2300-line Sys.qml
                       on 2026-12-02), imported as a namespace: `import "../services/system" as Sys`, read as
                       `Sys.Power.battery`, `Sys.Wifi.connectWifi(...)`. In their own folder (own qmldir) so
                       their names can't clash with Quickshell's types (Bluetooth.qml imports Quickshell.Bluetooth
                       `as Qs`). Power (battery, power profile, saver, auto performance), Clock (time, 12 / 24 h,
                       today, calendarMonth, weekdayNames), Desktop (gsettings accent / clock format / Focus,
                       distro, run / read / copyText / copyImage / openFile / openUrl / revealFile, home,
                       shellFile), Niri (event stream: workspaces, focusedApp, overview, fullscreen; window menu
                       commands; withWindows / windowFor / focusWindow / appKey; the screen corners), Tray, Launcher
                       (apps, entryFor, pins, files, the Settings index), Wallpapers, Shelf (+ screenshots, file
                       transfer keys), Wifi, Bluetooth, Audio (output, mic, micUsers, outputs, playSound), Media
                       (MPRIS, timeline anchor, cava levels, cover color, mediaFocused), Brightness, Notifications
                       (the server, `notified`, opening their window), Session (the shutdown goodbye)
  Activity.qml         what is open (one at a time: `dropdown`, the notification `center`, the notch `panel`
                       "media" / "shelf" / "search"; open / toggle / isOpen / closeAll; unknown names ignored, "time" =
                       "calendar")
                       and what the notch shows: one queue, priorities (island.priority), timers, the music as
                       the base layer, sounds, `osd` IPC, do not disturb (gsettings show-banners)
  Inbox.qml            the notifications: history (ListModel `model`, newest first, saved in
                       Quickshell.statePath("notifications.json"), historyLimit), the cards on screen (ListModel
                       `banners`, each with its own paused-on-hover time), NEW / OLD (lastSeen), the screenshot
                       pile, open / action / dismiss / clearAll; `revision` bumps on any change
  Svg.qml + svg.js     the SVG files drawn as Shapes (Svg.icon(name), Svg.handwriting(name)): read once,
                       parsed by svg.js (plain JS, tested under node by tools/test-svg.js), cached
  Glass.qml            the frosted surfaces (every widgets/Frost) and `rects`, what niri blurs (shell.qml's
                       Regions): collected once per event loop turn, replaced only when a whole pixel changed;
                       by Frost.group: `rects` (topBar), `liquidRects` (glassWindow: ControlCenter),
                       `spotlightRects` (spotlightWindow, blur-only, under topBar)
island/
  Island.qml           the springing surface (notch and dropdown card): a path shape (continuous corners,
                       attached = notch flares), the active mode's size, the palette its content inherits
                       (fill / text / secondary), keepSize (the card fading out), jumping (no spring)
  IslandMode.qml       base type for modes: active state, requestState, keyboard focus, Escape, transition
modes/                 one file per mode (name = Activity kind / dropdown name)
  AllModes.qml         the notch's modes: RestMode (the small empty notch: hover grows it, click = center, a dot
                       while notifications are new), MediaMode, VolumeMode, BrightnessMode, MicrophoneMode,
                       MessageMode, LowBatteryMode, ChargingMode, WifiConnectedMode, HeadphonesMode,
                       MicInUseMode (an app recording: orange glyph + dot), NowPlayingMode (cover, bars), GoodbyeMode
  AllDropdowns.qml     the dropdowns: WifiMode, BluetoothMode, BatteryMode, CalendarMode, QuickSettingsMode,
                       SearchMode, WallpaperMode, ScreenshotsMode
  search/              SearchMode's parts (split out of its 2035 lines on 2026-12-02; SearchMode keeps the state,
                       the keys, the grid's geometry, the favorites and the sizing, 675 lines): SearchResults (the
                       search itself, no drawing: kinds, prefixes, calculator, web, scoring, `results`),
                       SearchField (the field in the notch: `input`, the pill), SearchCard (the card under the
                       notch: bounce, liquid neck, tint, rim; holds the two below), SearchGrid (favorites + all
                       apps), SearchResultList (chips' list rows, highlight). Each extracted subtree kept its id
                       (`content`, `pane`, `grid`, `view`): the new file's root is the same element, created
                       under the same id, so the mode's own reads didn't change; what it needs from the mode is
                       a required property (`mode`), and the inner ids the mode used are aliases (grid.hover,
                       grid.scroll, view.hover, view.scrollAnim, content.input, pane.grid, pane.view).
                       Checked against the old file: the same results for the same keys and queries, the
                       opening's frames identical pixel for pixel.
  quicksettings/       QuickSettingsMode's pieces: Tile (circle + name / state), Round, Level (a slider pill)
widgets/               reusable pieces
  StyledText  Icon (every assets/icons SVG: `name` + `color`, drawn as a vector Shape)
  LauncherTile (one tile of the launcher's grid: a favorite or an app, icon over name)
  BarItem (a bar item: hover / open highlight, opens its dropdown, hover-switches while one is open)
  PanelHeader (a dropdown's title + something at the right)  Switch (the header's on / off)
  NotificationCard (one card: time, title, message, picture / app icon; urgent = red; screenshot = a pile;
  hover = whole text, buttons, ×; drag / scroll up = away)
  Badge  TitleStack  Battery  Wifi (the bar's icons, always white there)  CutoutBadge (a glyph cut
  into a thing's corner: the battery's bolt)  CornerShape  Speaker  LevelSlider  LevelRow
  CcModule (a Control Center piece: its own glass, pops out of the bar's icon)  RowBadge  MenuSeparator
  SettingsRow  GlassRim  MediaBars  MediaCover  PictureCarousel  PanelList (the Wi-Fi / Bluetooth list chrome)
  RollingName (the carousels' title)  Frost (marks a frosted surface: tracks its rectangle in the window for
  niri's blur, registers in Glass)  ScrollFade (a list's edge fades: a gradient in palette.window, or an alpha mask on a see-through card)
  DockTile (one dock icon: image, pressed darkening, running dot, launch / attention bounces, its reflection
  drawn into the dock's reflection layer)  DockMenu (the dock's shortcut menu: glass card, accent-lit rows,
  confirm rows)
  RowHighlight (a list's lit row: springs while shown, fades out in place, jumps when it shows again)
  MovedHover (a HoverHandler reporting only real pointer moves: a still pointer leaves the keys in charge)
  DropZone (the drop zone's drawing: live in DropMode, muted as the empty shelf)  NotchTabs  Switch
assets/icons/          SVG icons, referenced by file name from the config: Material Symbols Rounded, ALL filled,
                       weight 400, optical size 20, one source so their strokes match:
                       fonts.gstatic.com/s/i/short-term/release/materialsymbolsrounded/<name>/fill1/20px.svg.
                       A new icon: the same URL. History (2026-11-30 / 12-01): Apple's SF Symbols were asked for
                       and refused (Apple platforms only, whatever the use); five free sets were compared (an
                       artifact page), Fluent then Ionicons were tried, and the user went back to Material
                       ("go back to material symbols filled when it looks better"). Every Apple-traced glyph
                       is gone: bluetooth.svg, the Wi-Fi icons are Material again (as on
                       2026-11-24), control-center.svg is page_info, previous / next.svg fast_rewind /
                       fast_forward. The battery is Material's Android battery (the user's call): battery.svg =
                       battery_android_full, viewBox cropped to it (bar.battery.size = its width, 22; 24 since 2026-12-01);
                       battery-body.svg = the same without its nub, drawn while a badge shows
                       (Battery.nub); battery-bolt.svg / battery-plus.svg = the bolt and the plus cut out of
                       battery_android_bolt / _plus (their second subpath, made absolute, viewBox cropped),
                       placed where Material draws them: the bolt 11.6 tall (the body's height), the plus 7.8,
                       bar.battery.badge.chargingOffset / saverOffset from the measured bounds, in the
                       battery's own color. Checked at true size (device pixels, zoomed): no stray nub.
                       Then (2026-12-01, the user: "the 4 corners a bit rounder and the battery a bit less
                       tall... a litttleeee bit"): redrawn from it, body 416 units tall instead of 432 (same
                       width), corners 112 instead of 96, nub 186 tall, viewBox "96 -688 816 416"; bolt 11.2,
                       plus 7.5 (scaled with the body). 416 because Battery snaps the body's height to whole
                       device pixels and scales the width with it: 22 wide at 1.25 = 14.02 device px (the old
                       one drew 15); 400 units rounded to 13 and shrank the width too.
                       Then "a bit wider, so it looks more elongated": the body 795 units long instead of 720
                       (viewBox "96 -688 891 416") and bar.battery.size 24, which keeps it 14.01 device px tall
                       (size * 416 / 891 * 1.25).
                       Kept as they were: skip-triangle.svg (adjusted / derived),
                       volume-level0 / level1.svg (volume-up's speaker at its place), the distro logos.
                       Android first (2026-12-01, the user: "use the icons from material symbols that have
                       android in their names when possible"): the battery was already battery_android_*;
                       Wi-Fi is android_wifi_3_bar: wifi-android-3.svg whole, -2 its middle arc + dot, -1
                       the dot (cut from it, the dot's relative "m" made absolute), -off android_wifi_3_bar_off.
                       The other *_android icons (cell bars, tablet_android, flip_camera_android) have no use
                       here. Tried before that, the same day, and reverted: AOSP's own icons (the GitHub
                       mirror's SystemUI / framework drawables): a decade of mixed styles ("why do they look
                       so ugly"), and not the Pixel's look (that's Material Symbols + Google's closed Pixel
                       builds). Don't fetch AOSP for icons.
                       Drawn by widgets/Icon from ordinary SVGs (since 2026-12-02; before, <path> only, no
                       transforms, no strokes): <path>, <rect>, <circle>, <ellipse>, <line>, <polyline>,
                       <polygon>; fills and strokes (width, caps, joins), inherited through <g> / <svg>
                       (Lucide / Tabler / Feather put stroke="currentColor" on the <svg>); fill-rule; transforms
                       baked in; no viewBox = width / height. Paint colors are ignored (one color). Not drawn
                       (the checker fails): <use>, <image>, <text>, clip-path, mask, dashes. A file mixing
                       more than two paint styles (fill, stroke widths) draws the first two (Svg warns).
assets/fonts/          Inter (InterVariable.ttf, OFL-Inter.txt; the default since 2026-11-30: opsz 14-32, wght) and Allo
                       (AlloVariable.ttf, OFL.txt): axes opsz 9-32, wght 100-900, ROND 0-100
assets/sounds/         the sounds (WAV), generated by tools/make-sounds.py
assets/handwriting/    stroked SVGs written by GoodbyeMode
bin/screenshots        the screenshots picker's helper: `list`, `transfer` (file transfer portal keys)
bin/wallpaper          lists the wallpapers, reads / sets the current one
bin/icon               finds icon-theme icons by name (Quickshell.iconPath(name, true) doesn't know the
                       desktop's theme: "user-trash" came back ""); --size N draws an SVG to a cached PNG
                       with librsvg (GdkPixbuf): Qt's SVG renderer drew Adwaita's Trash as a black square
bin/dock-icon          the dock's icon harmonizer: an app's icon redrawn on Apple's icon template (see "The
                       dock"), cached in ~/.cache/quickshell/dock-icons
tools/make-sounds.py   synthesizes assets/sounds
tools/test-svg.js      node: every SVG in assets/ and tools/svg-fixtures/ rendered as it is and as Icon draws it
                       (svg.js's output), both by librsvg through ImageMagick, compared pixel by pixel
tools/check-config.py  validates config.jsonc against schema.json, QML Config reads, section exposure, settings nothing
                       reads, icons (all folders);
                       RETIRED keys (what niri-settings may still write) only warn
tools/readme-images.py the README's pictures (docs/*.png) from a staged scratch copy: see Release
tools/blur-bench.py    counts stuck blurs (a scratch copy over a checkerboard, screencopy before / after):
                       see "The stuck blur is niri's"
tools/scratch-copy.py  builds a safe test copy (stubbed commands, no keyboard, no reserved space, a grabbable
                       `scene`, an optional Tester.qml): see Testing a change
```

Import paths are relative folders: modes use `import "../services"`, `"../island"`, `"../widgets"`;
surfaces use `"../services"`, `"../island"`, `"../modes"`, `"../widgets"`. Only `services/` has a
hand-written `qmldir` (for the singletons).

## Workflows

### Adding or changing a setting (always all steps)
1. Read it in QML as `Config.<section>.<key>` (never a literal).
2. Add an entry to `config/schema.json` in the right section/group:
   `key`, `label`, `description` (plain language: what it changes, for a non-developer), `type`,
   `default` (the shipped value), and `min`/`max`/`step`/`unit` for numbers.
   Mark technical knobs `"advanced": true`. Types are listed in the schema's `types` block.
3. `python3 tools/check-config.py --rewrite` lists it in config.jsonc, commented out at its default (don't
   hand-add active values there: an active line is the user's override, not a default).
   A corner: never a raw `radius:` or a new radius setting; pick a role, `Config.corner("row", height)`.
   A color of the dropdowns / cards: `colors.glass.x`, read as `Config.theme.x` (white / black things that
   never change: `Config.colors.*`). There is no light theme (2026-11-25, the user: "no light theme. only a
   single glass like ui"): never add a light / dark pair. A frosted surface: `Config.frosted(color)` plus a
   `Frost` in it (widgets/Frost: niri blurs behind it).
4. A brand-new top-level section also needs `readonly property var foo: data.foo` in `services/Config.qml`.
5. Run `python3 tools/check-config.py`; it must print `OK`.

Section/group placement follows what the user would look for, not the code: Appearance (font, colors,
the glass), Bar (+ tray), Notch (`island.*`: shape, rest size, behavior), Animation, Pop-ups
(`activity.*`), Dropdowns (`panel.*`: width, header, switch, lists, opening), then one section per
dropdown / alert. Editing the JSON files with a script: build the whole text first, then write it at once
(temp file + rename; the live shell reloads on save). schema.json is written with indent=2 and
ensure_ascii=False (anything else rewrites the whole file). The live shell's log.log can stop updating
after a flood of warnings: read the whole log with `qs log <by-id dir>/log.qslog`. config.jsonc isn't
plain JSON: parse it with the checker's `jsonc()`.

### Adding a dropdown
1. `modes/FooMode.qml`: root `IslandMode`, `implicitWidth: Config.panel.width`, `implicitHeight` added up
   from its parts (never a positioner), content in an `Item` padded by `Config.panel.padding`. Calm: a
   `PanelHeader` (title + a `Switch` or a value) then the list (`PanelList`) or rows. Colors from the
   palette (`palette.windowText` / `placeholderText` / `window`), the theme (`Config.theme.*`) or the
   accents (`Config.colors.accent`...): never Config.colors.text for text, it's white in light mode too.
   Keyboard: `keyTarget: mode`, Up / Down / Enter / Space; Escape closes by itself.
2. Register it in `modes/AllDropdowns.qml` (`FooMode { name: "foo" }`) and add "foo" to
   `Activity.dropdowns`. `launcher: Config.foo.launcher` lists it in the search.
3. A way in: a `BarItem { dropdown: "foo" }` in Bar.qml (and add it to `anchorFor`, so the card hangs
   under it), and/or IPC (`qs ipc call island toggle foo`). Not from the bar = under the notch.
4. Its settings: a "Foo dropdown" section in schema.json (+ the Config.qml line), then `--rewrite`.

### Adding a notch activity (something the system or a key puts up)
1. `modes/FooMode.qml`: root `IslandMode`. One-line activities are `island.restHeight` tall
   (= island.activityHeight), two-line ones `Config.activity.tallHeight`; something as small as the
   resting notch sets `belowMinimum: true`. Register it in `modes/AllModes.qml`.
   Its own entrance animation starts from `onAppeared`, never `onActiveChanged` (at activation the content
   is still invisible). Before `appeared`, hold the start pose; `hasAppeared` tells whether it's on screen.
   Something the system triggers just before the pop-up (Activity.bumped) is sent after `feedback` and held
   until it's on screen (LevelRow `starting` / `live`).
2. Show it through Activity: `Activity.show("foo", key, cls, data, timeout)`. Same key = updates in place;
   `cls` is its priority class, listed in `island.priority` (config + schema description). Keep user
   interaction above system things, nowPlaying last. Give it a `foo.enabled` setting (default true, active
   in config.jsonc) checked where Activity shows it.
3. Data and actions go through Sys. A mode that shows Activity data latches it on `Activity.onCurrentChanged`
   (see MessageMode), so it stays right while fading out.
4. Keys: niri binds `qs ipc call osd ...` (Activity's IpcHandler). Caps lock was dropped on purpose: only
   polling can see it, and the user won't trade deep CPU idle for it.
Notifications are not notch activities: they go through Inbox (cards + center).

### Testing a change
- The running shell live-reloads on save (it runs whatever is on disk, mid-edit included). A new schema
  section (or a new `readonly property var foo: data.foo` in Config.qml) can reload with the old
  settings: every new Config.foo.* read undefined, and on 2026-11-23 the shell then spun at 100 % CPU,
  frozen (no IPC, no notifications). After adding a section, check the live log; if it says "Cannot read
  property ... of undefined", restart it: `kill <pid>; setsid -f quickshell` (Island now ignores NaN sizes).
  A test copy given a new section while running DID get it (2026-11-24): the trigger of the stale case is
  still unknown, so no "fix" was kept. Its log: the
  newest `/run/user/1000/quickshell/by-id/*/log.log` with "Reloading" in it; `touch shell.qml` triggers a
  clean reload, judge only warnings after it. Editing only an SVG doesn't reload: add then remove a newline
  at the end of shell.qml.
- "Config: schema.json is not valid JSON, keeping the previous values" right after both config files changed at
  once (a `git switch`, a merge): Config rebuilds when either FileView finishes reloading, and the first one
  read the other mid-reload. The last reload sees both whole files and wins, so it heals itself (checked
  2026-11-25: touching each alone reloads silently). Merge without rewriting the working files: commit on the
  branch, `git branch -f main <branch>`, then `git switch main`. Worse, after that `git switch` + merge the
  live shell stopped reloading at all (no "Reloading" for any later edit; the files were replaced and its
  watches didn't follow): it ran the old code until restarted (`kill <pid>; setsid -f quickshell`). After any
  git operation that rewrites files, check the live log shows a reload.
- Quick load check: `timeout -s INT 4 qs -p . 2>&1 | grep -E "WARN|ERROR"` (SIGINT so the output flushes;
  "Could not register notification server" is expected for a second instance).
- **Scratch copy** (the default way to test): `python3 tools/scratch-copy.py <scratchpad>/copy --tester
  T.qml [--shelf DIR]` builds it: every command stubbed (search actions, files, the bar menus,
  the shelf's trash / clipboard), the system services' sounds / wallpaper / opening / volume / brightness / power mode stubbed (they log
  "TEST ..."), the
  user's config.jsonc left out, its own shelf folder, `exclusiveZone: 0` (else the user's windows move)
  AND `keyboardFocus: None` (an open dropdown takes the keyboard exclusively: on 2026-11-23 the user's
  typing reached a test copy's Wi-Fi dropdown and Space switched their Wi-Fi off and on), the visual
  children in `Item { id: scene }`, and T.qml as a `Tester {}` (Timers: `Activity.open("wifi")`, `Activity.feedback(...)`, `Activity.show(...)`,
  `Inbox._insert(row) + Inbox._showBanner(uid, 0)` for fake notifications, `Inbox._screenshot({ summary },
  path, w, h)` for the pile). Run a step, wait ~1 s, `scene.grabToImage(...)`, run the next step from the
  grab's callback (grabbing then changing state in the same handler captures the new state). The grab is
  transparent: composite it over a wallpaper with PIL. A test-copy history / pins live in its own
  `~/.local/state/quickshell/by-shell/<id>`: delete that folder afterwards. Logs: `console.warn`.
- Fake data for stress tests goes in the copy's services/system files. Nothing in a test may connect, run commands or change
  the system. Never `niri msg action screenshot-screen` (it overwrites the user's clipboard).
- Real input: `qs ipc call island toggle <name>` is harmless but a toggle. Never send real keys (`wtype`).
  The real mouse wheel / hover can't be tested from here: test the maths instead and say so.
- Measure before fixing "it feels slow/buggy" (property-change counters, `Date.now()` timings, standalone
  benchmarks). Report before/after numbers.
- Transitions: a Timer switching repeatedly + `grabToImage` every ~30 ms, tiled. Check several switches in
  a row.

## Rules

### Data: always `Sys` (services/system)
- Every piece of system data comes from a `Sys.<Area>` service (`Sys.Power.battery.*`, `Sys.Wifi.wifi.*`, `Sys.Wifi.wifiNetworks`,
  `Sys.Audio.audio.*`, `Sys.Clock.time`, `Sys.Launcher.apps`, `Sys.Launcher.files`...). Running and changing things goes through it
  too (`Sys.Desktop.run`, `Sys.Desktop.openFile`, `Sys.Power.setPowerSaver(true)`, `Sys.Wifi.setWifiEnabled`, `Sys.Wifi.connectWifi(name,
  psk)`). Modes and widgets never import `Quickshell.Services.*`, `Quickshell.Networking`, `Quickshell.Bluetooth`,
  use `DesktopEntries`/`ToplevelManager`, run `Process`es, or call `new Date()`.
- Never hand a service object (a network, a device) to a mode to keep: it can be destroyed between updates. Pass
  plain values and let the service look the live object up when acting (`connectWifi` takes the network's name).
- Derived values shared by several components live in their service once (e.g. `Sys.Power.battery.color`), not recomputed
  in each widget.
- Adding new data: the least CPU possible while staying (almost) instant. In order of preference:
  1. a binding on a Quickshell service (UPower, Pipewire, Networking, Bluetooth, DesktopEntries,
     `SystemClock`...): event-driven, zero cost while nothing changes;
  2. a long-running event stream (`pactl subscribe`, `niri msg --json event-stream`, `udevadm monitor`,
     `dbus-monitor`...) that triggers a one-shot read, debounced with a short Timer
     (`Config.system.*`), and restarted `onExited` (`Config.system.restartDelay`);
  3. polling only if nothing can notify you: the slowest interval that still feels instant, and only
     while something visible needs it (bind `running` to the mode being open).
  Never spawn a process per frame / per keystroke; cache results (e.g. `Sys.Launcher.apps` is filtered once, not
  on every search). Pick the coarsest precision that's enough. Expose only what's used.
- Data a panel needs only while open is switched on by the panel: `Binding { target: Sys; property: "wifiScan"
  (radio scanning) / "bluetoothScan" (Bluetooth discovery) / "timeSeconds" (per-second clock); value: mode.active }`. Never always on.
- Noisy sources: publish only what's shown, and only when it changes. `Sys.Wifi.wifiNetworks` quantizes signal to
  bars, merges same-name access points, sorts stably (connected, saved, bars, name) and is replaced only when
  its JSON signature changes (signal strength moves several times a second while scanning). Anything derived
  from the clock that only changes daily depends on a date string (`Sys.Clock._today`), not on `time`.

### Lists
- A list that can grow is a `ListView`, not a `Repeater` over a JS array: a Repeater creates every delegate up
  front (54 Wi-Fi rows froze the panel for 650 ms), and a new array rebuilds all of them. Feed the ListView a
  `ListModel` updated in place (append / set / remove by index; see `WifiMode.syncRows`). If the model only needs
  a role for sections, the delegate can read its data from the JS array by `index` (see SearchMode).
- Don't cap lists for layout reasons: grow up to a `visibleRows` setting, then scroll (the user wants the free
  Wi-Fi 20 rows down to be reachable). Edge fades (`scrollFade`) show there's more: `widgets/ScrollFade.qml`
  over the ListView: gradients in the surface's color (palette.window) on an opaque surface, an alpha mask
  on the list on a see-through one (the frosted dropdowns: a see-through gradient stacked on the card's
  own fill and read as a dark band, 2026-11-25). The MultiEffect mask needs maskThresholdMin 0.5 +
  maskSpreadAtMin 1 for a smooth ramp.
- Keyboard scrolling: compute row positions yourself (headers, row height, an expanded row) and animate
  `contentY` to them, clamped to the content; ListView only estimates rows it hasn't created. Reveal on keyboard
  moves only, never on hover. Scrolling with the wheel re-selects the row under the pointer; the keyboard's own
  scroll animation doesn't.
- Selection follows the item, not the index: when the list reorders, find the selected name again.
- ListView gotchas: an Item declared inside a ListView stays a child of the view (it doesn't scroll and gets
  clipped: give it `parent: view.contentItem`, like the search highlight), while a pointer handler declared
  inside lands on `contentItem` (its `point.position` already includes the scroll: map `point.scenePosition` to
  the view and add `contentY` once). Setting `currentIndex` doesn't scroll the view; ListView changes it by
  itself on inserts, so set it imperatively instead of binding it.

### Performance
- Icons from assets/icons: always `Icon { name: Config.x.icon; color: ... }`, never `IconImage`/`Image`.
  IconImage (QtQuick.Controls.impl) rasterizes, recolors on the CPU and rescales to the 1.25 screen scale:
  blurry edges, and it never draws larger than the SVG's own size. Icon is a `Shape` (CurveRenderer) built from
  the file's outlines, parsed once and cached by `Svg.icon`: sharp at any size, keeps the SVG's
  proportions, `color` animates. Cost: ~0.04 ms to create, ~0.08 ms more on its first frame (200 icons:
  33 ms vs 16 ms to the next frame), negligible at ~30 on screen. `VectorImage` was sharp too but can't be
  tinted and costs 0.36 ms each. App icons from the theme (`Quickshell.iconPath`) stay `Image`.
  Since 2026-12-02 one Shape with two fixed ShapePaths (a fill and a stroke style: enough for every icon set);
  a Repeater of Shapes was tried first and nearly doubled the creation cost. Measured against the old
  one-path Icon, alternating runs (they swing 0.04-0.08 ms with the machine): no difference beyond the noise.
  The cap / join / fill rule enums are worked out once per file in Svg, not in each Icon's bindings.
  Considered and left: Qt's svgtoqml (offline SVG -> QML; it bakes each file's colors into generated code,
  and our icons are recolored and picked by name from the config). Icon.grow = the glyph pushed out by
  that many pixels (a round stroke around it): CutoutBadge's cut, which was 8 shifted copies.
- Never leave an `IconImage` with an empty `source` in something created often: ~21 ms to create (13 launcher
  rows froze the island for 300 ms). Doesn't apply to Icon (an empty `name` draws nothing, for free).
- A binding that returns a new array/object always notifies, even if equal: compare a signature and assign
  imperatively when only some changes matter.
- The island shape is a path rebuilt while the island springs: ~10% more CPU than a plain rectangle during
  animation, nothing at rest. Fine; don't add per-frame work on top of it.
- Every mode is always instantiated, so anything in a mode that reads `island.width/height` runs on every
  frame of every spring, 15 times over. IslandMode's `progress`, `scale` and `x` return early for a hidden mode
  (not active, faded out) before touching the island's size (2026-11-13: -17 % main-thread CPU while switching
  modes). Keep that order in new per-mode bindings, and skip work for features that are off (`blurCorner`).
- Noisy service values (signal strength, battery %) feed a small int/bool property first (`Sys.Wifi._wifiBars`),
  so the object built from them is only replaced when what's shown changes.
- Every frame the island window draws costs ~2 ms of CPU, whatever changed (2026-11-15: a bare Quickshell
  window with a 2 px rectangle changing 30x/s = 46 ticks per 9 s; ours 55; the window's width didn't
  matter). So what costs is how many frames are drawn: never run an animation for something that only
  moves by sub-pixels, and don't stack an animation on top of a stream that already updates. Fixed then:
  the music bars eased each cava frame with a 60 fps animation (now a per-frame step toward the level,
  same calm look: idle with music 119 -> 57 ticks / 9 s); the media progress was a 60 fps animation to the
  track's end (now a Timer to the next pixel or whole second: 121 -> 14, then half a pixel (media.progress.stepPixels); panel open with music 130 -> 66).
- Measured 2026-11-13 (scratch copy, 26 mode switches in 15 s): ~220 CPU ticks (1/100 s), main thread ~125,
  render ~50; transition blur ~20 % of it. At rest: 0 ticks in 20 s, ~0.3 wake-ups/s. Search: <= 3 ms per
  keystroke. Benchmark copies must be stopped with SIGTERM/SIGKILL and checked (`pgrep -ax qs`): a backgrounded
  `qs` ignores SIGINT and stays on screen.

### Text: always `StyledText`
Allo again since 2026-12-04 (the user: "use the allo font again ... make it a tiny bit rounded. really
not a lot"): font.family "Allo Variable", font.bundled AlloVariable.ttf (the same file as the user's
~/Downloads/Allo-1.0.1 release, byte for byte; OFL.txt replaced by that release's), font.roundness 15
(Allo's ROND: 0 sharp, ~50 its "friendly" static cut), font.opticalMin 9 (Allo's opsz starts there).
What follows describes the Inter period.
The font ships with the shell: Inter since 2026-11-30 (assets/fonts/InterVariable.ttf, OFL, OFL-Inter.txt;
axes opsz 14-32, wght), at macOS's 13 px regular (font.size / weight; titles set their own weight). The
user asked for "the macos font": SF Pro and SF Symbols may only be used on Apple's platforms (their
licence), so they're never downloaded, bundled or extracted; Inter is the free font closest to SF Pro.
Before it: Allo (assets/fonts/AlloVariable.ttf, still bundled, font.family "Allo Variable"; since the bar redesign, 2026-11-23;
Google Sans Flex before; OFL 1.1, assets/fonts/OFL.txt; axes opsz 9-32, wght, ROND), loaded by Config's FontLoader (font.bundled) before any text asks, so
it looks the same without the font installed. A font file loaded by the app registers only its default
weight: every text also sets the variable `wght` axis to its weight, next to `ROND` (StyledText does
it by hand in _syncAxes: a binding reading font.weight into the same font looped; the two TextInputs and
RollingNumber's metrics set both axes). Checked with a fontconfig that hides ~/.local/share/fonts:
(checked 2026-11-17 with Google Sans Flex) the bundled file renders like the installed one; without it,
Noto Sans. The file is a
`fontFile` setting: check-config.py fails if it's missing from assets/fonts.
Never a bare `Text {}`. `widgets/StyledText.qml` applies `Config.font` (family, size, weight, color, and
`roundness` = the font's `ROND` axis via `font.variableAxes`, rounding the letter ends; `opsz` follows the
size: Config.axes(size, weight)). One font everywhere: never give a mode its own font family or roundness (the user
said so); only size/weight/color are overridden per use.
Only override what differs (`font.pixelSize: Config.activity.titleSize`, `color: Config.colors.secondary`).
Never hardcode a font family. (`TextInput` can't use it: set its font from `Config.font` by hand, `variableAxes` included.)
A text bound to data that can be briefly missing gets `|| ""` (assigning undefined to a string warns).
Names (networks, devices, files, paths) elide in the middle (`Text.ElideMiddle`, like the Finder: the end
often tells two apart, "_5G", ".pdf"); sentences (notifications, descriptions) elide at the end.

### Config: nothing tweakable in code
- Sizes, paddings, colors, opacities, durations, icon names, counts, delays, springs: config + schema.
- Reuse `Config.colors.*` (`text`, `secondary`, `accent`, `danger`, `charging`, `powerSaver`...) instead of new
  hex copies. Icons: file name in JSON, shown with `Icon { name: Config.x.icon }`.
- Springs are Apple-style `{ "response": s, "dampingFraction": 0-1 }`, converted with `Config.spring()`.
- Components read `Config` directly; don't pass config down as properties. A shorthand is fine only as
  `readonly property var layout: Config.search` (the checker follows that exact form and validates
  `layout.x`); any other aliasing hides reads from the checker.
- An object setting that overrides another (e.g. `battery.transition` over `island.transition`) gets
  `"overrides": "island.transition"` in the schema, so its keys and values are validated too.

## Design

### References
The user wants Apple's Dynamic Island feel (and NotchNook for the attached-to-top look). References live in
their Cosmos collection https://www.cosmos.so/achille.puissant/solstice-os (Dynamic Island sheets, expanded live
activities, Raycast-style launchers, macOS Control Center, dark lists). Pasted images don't reach us: fetch with
`curl -sL -A "Mozilla/5.0" <url>`, grep `https://cdn.cosmos.so/<uuid>`, download with `?format=jpeg&w=900`
(a single pin `cosmos.so/e/<id>` has its image in `og:image`). Look at them before designing a mode.

### Language
Each piece keeps the layout that suits it, but they all follow these rules.
- The bar: white icons and text (`Config.colors.text`) always, over the
  gradient (bar.gradient: Apple's trick, readable on any wallpaper). The shade follows a curve,
  opacity * (1 - y)^curve over nine stops (0.3 at the top, ~0.2 behind the icons, a long soft tail over
  110 px): a straight two-stop fade ended in a visible line (the user, 2026-11-23). Status icons use the "dim base +
  bright level" look (bar.overlayOpacity: Wifi, Battery). A BarItem lights a pill behind it on hover and
  while its dropdown is open; hovering another item while a dropdown is open switches to its dropdown
  (like the macOS menu bar).
- The notch: black, white text; pop-ups follow the activity language: content hugs both ends, the middle
  stays empty; one-line activities are `island.restHeight` tall, two-line ones `activity.tallHeight`;
  badges concentric with the notch's rounded end (`activity.inset`), soft (tint at `activity.badgeOpacity`)
  or solid ("this is on", glyph from `Config.onColor`); two lines = TitleStack (grey caption over white).
  Each activity has an accent: red = danger / muted, yellow = power saver, green = charging, blue =
  Wi-Fi / info / connected. Never dim text with opacity for "secondary": use the secondary color.
- The dropdowns (2026-11-23, the user: "simpler and calmer, just a little toggle and the list, not a full
  huge icon"): the macOS menu's calm. A title at the left and a switch (or the value) at the right
  (PanelHeader), then the list with small grey group titles, a springing highlight, a blue check on what's
  in use. No big symbols, gauges or pills: the big instruments of the island era (the battery's arc gauge,
  the Wi-Fi and Bluetooth symbols drawn as strokes, the time panel's day arc) were removed with it.
  Frosted glass in one look (colors.glass, Config.frosted; there was a light theme following the desktop
  until 2026-11-25, removed: "only a single glass like ui. it's readable like that").
- The cards (notifications, 2026-11-23, the user's reference: an "Alerts 3" pill under a notch, NEW / OLD
  chips, white cards with the time in grey on top, the title, a picture at the right): the theme's card
  color (white in light mode), a soft shadow, `menu` corners; urgent ones filled red, text white.

### The bar
- bar.height 38 (Apple's Mac menu bar too; the notch at rest is 27 since 2026-11-30, centred in it) with the notch at 32 then (2026-11-23: the notch touching the windows felt wrong while music
  played; the user said "taller bar or smaller notch, pick one": the bar, because a smaller notch would
  shrink the music's cover to a speck).
- Left: the distribution's logo (Sys.Desktop.distro from /etc/os-release, bar.logo.icons -> Simple Icons logos;
  its menu, "system": Files, Settings, Search, Wallpaper, Screenshots, Notifications, then Lock / Log out /
  Restart / Shut down, the last three asking for a second click), the focused app's name (Sys.Niri.focusedApp,
  bold; its menu, "app": the window's title, Fullscreen, Maximize, Float, Center, Close, by niri id {id};
  niri has no minimize). Rows follow the window (2026-11-24, "it stays maximize even when maximized"):
  a menuList row with `state` shows `onTitle` / `onIcon` while Sys.Niri.focusedState[state] is on (Float ->
  Tile, Maximize -> Restore, Fullscreen -> Exit fullscreen). niri gives is_floating; fullscreen and
  maximized are measured (window = output size; column >= bar.appMenu.maximizedShare of its width) and the workspaces (Sys.Niri.workspaces, dots, the active one a longer pill; off by default since 2026-11-25, the user: "remove the workspace visualizer by default": bar.workspaces.show). Both menus
  are MenuMode with a menuList setting (bar.logo.items / bar.appMenu.items).
  Sys.Niri.focusedApp falls back to the focused workspace's active window: while the bar's window has the
  keyboard (a dropdown open) niri reports no focused window, and the app's name vanished (2026-11-23).
- Workspaces: ONE TapHandler (the BarItem's) decides from where the click landed (dots.itemAt(i).contains):
  on a dot = focus-workspace, elsewhere = toggle-overview. A dot's own TapHandler fired and then the item's
  too: it switched, then opened the overview (2026-11-23). Each dot's target includes half the gap.
- Hover only promises what a click does (the user asked, 2026-11-23): BarItem lights its pill and shows the
  hand only when `clickable` (by default: it has a dropdown). Anything passive in the bar must not. Tray
  icons: a click (left or right) opens the app's menu when it has one (macOS menu bar extras; DashBeam did
  nothing on "activate"), else its main action; middle click = the main action; clickable =
  Sys.Tray.trayClickable. The menu is drawn by the shell: the "tray" dropdown (TrayMenuMode, Activity.trayId
  = which app; QsMenuOpener over Sys.Tray.trayMenu(id); submenus with a Back row; mnemonic _ / & stripped),
  under its icon (Bar.anchorFor("tray")), hover-switching between tray icons like the rest
  (BarItem.lit / switchable, Bar.aimTo("tray:<id>")). The system's own drawing (item.display) needs
  `//@ pragma UseQApplication` (Quickshell as a widgets app): without it, it silently did nothing.
- List highlights in every dropdown follow one rule (2026-11-23): shown while the pointer is over the
  list, or after an arrow key (then it stays); when the pointer leaves, it fades out where it is (its
  row is kept: dropping to the first row slid it up while fading), and when it shows again it jumps to
  its row instead of sliding from the old one (the y Behavior is off while invisible). PanelList.keyShown,
  BatteryMode / MenuMode / TrayMenuMode shownRow (MenuBadge, removed 2026-12-01, had its own).
  One selection per list, driven by both: the pointer sets it only when it really moves (its scene
  position changed: HoverHandler.onPointChanged + lastScene, never plain hover), so with the pointer
  resting on a row the arrow keys take over, and its next move takes the highlight back (the user,
  2026-11-23). A key with the pointer inside moves at once; with it outside, the first key only shows the
  highlight (on the first usable row if it sat on a greyed one).
  The tray menu missed this rule until 2026-11-24 (the user: "the tray icon menu doesn't have the
  hover/focus fix"): its rows change under a still pointer (a submenu, Back, the app updating its
  menu, hovering to another app's icon while it's open) and the highlight lit whatever row the old index
  fell on. Now TrayMenuMode.pointerFresh: the pointer lights a row only after it has moved over the rows
  shown now (reset on open, on entries / inSub changes, on trayId changes, which also reset the
  selection like an opening). Any list whose rows can change while the pointer rests on it needs the
  same; check every menu when the rule changes, not only the one being fixed.
  RowHighlight (battery, bar and tray menus) still slid up as it faded (the user, 2026-11-24): a row
  going unlit changes `shown` and `rowY` (row 0's place, the lists' "none") in one go, and when Qt
  applied rowY first the highlight took it while still shown. It now takes a new place only after the
  change is over (Qt.callLater), if still shown: measured, it fades at its row (y 60 throughout).
  PanelList keeps its place by itself (no fallback row).
- Switching dropdowns along the bar waits while the pointer heads into the open card (Bar.aimTo, the
  "menu aim" triangle: from where the pointer came from to the card's top corners widened by bar.aim.slack;
  inside it, wait bar.aim.delay and switch only if the pointer stopped on the other item). Measured in a
  scratch copy: quick settings -> down-left across the battery = aiming (waits); sideways along the bar =
  switches at once. shell.qml also adds the gap between the bar and the card to the window's input
  (bridgeArea), so the pointer never crosses "nothing" on the way down.
- No Bluetooth icon (2026-11-25, the user: "it'll only ever stay in the quick settings"): its dropdown
  opens from quick settings' Bluetooth word and hangs under the quick settings icon (anchorFor).
- Measured on Apple's menu bar (2026-11-30, apple.com's @2x renders): 38 tall, 13 px regular text (the
  app's name bold), status glyphs ~10.5 tall on a ~34 pitch, in the order battery, Wi-Fi, Control
  Center, clock: bar.battery.size 22, wifi.size 15, quickSettings.size 13, item.padding 9. Then
  (2026-12-01, the user: "icons a bit bigger except the battery"): wifi / quickSettings 16 (17 tried), tray.size 18 (the logo tried at 18, back to 16: "distro a bit smaller"). Still white
  over the gradient; the clock still the time only (the user's call, 2026-11-25).
- Right, in order: tray (Sys.Tray.trayItems; click = activate, or the menu for menu-only items; right click =
  the item's own menu via `item.display(window, x, y)`, drawn by the system; tray.monochrome off by
  default: colorizing an icon drawn on a filled square gave a white square), then (battery before Wi-Fi since 2026-11-30, macOS's order) Wi-Fi (bars; wifi-android-off.svg while off), battery (the bolt / plus cut into its end:
  bar.battery.badge; in the alerts' color, Sys.Power.battery.color, percentage included, since 2026-11-24: "make
  the battery icon the same as in the alerts"; bar.battery.colored off = white like the rest), quick settings (settings.svg, the gear, at 15 since 2026-12-01 (16 later that day): the user found page_info "ugly"; settings_applications, a gear in a square, read as a block at bar size), the
  clock: the time only (bar.clock.dateFormat "" since 2026-11-25, "only write the hour"; it was "ddd d MMM"). No volume icon (the user: "no sound slider in the
  top bar"): the volume is in quick settings and the notch.
- Hiding over a fullscreen window slides the bar up through the screen's top edge at full opacity, like
  the macOS menu bar (Bar.shownLevel; only its shade, which reaches below it, fades; bar.hideDuration
  320). Fading the whole bar as it moved read as it vanishing (2026-12-01, "it just disappears";
  measured: 58 % faded after 22 of its 38 px). Tested by forcing Sys.Niri.fullscreen and bar.edgeHovered in
  a copy and logging the slide per frame (the reveal / hide timings themselves were already right).
- macOS 27 on the touchscreen MacBook Pro (2026-12-02, the user: "the time, settings, what icons show,
  how the battery looks ... everything should be as close as possible"), measured on apple.com's
  /macbook-pro/proled-xdr-display/ Dynamic Island renders (1 pt = 2 px: the window buttons 39.5 px apart
  = 20 pt) and /os/macos/'s hero_macbook: right side = battery, Wi-Fi, Control Center, Siri, then the
  clock "Wed Apr 1  9:41 AM"; no Spotlight icon; the bar has no fill but is darker at the top (our
  gradient stays). Ours now: [tray] [Focus moon, only while Focus is on, bar.focus] battery, Wi-Fi,
  quick settings (switches.svg: two switches drawn for us, an outline one with its knob left over a
  filled one with its knob cut out right, Control Center's idea; not traced), search (bar.search, in
  Siri's place: opens the launcher), clock with the date (bar.clock.dateFormat "ddd MMM d": this reverses
  2026-11-25's "only write the hour", at the user's request for macOS's clock; 12 h = "h:mm AP").
  Battery: Apple's body is our body (1.9 : 1, corner 0.27 of the height); its nub is shorter (0.29 of the
  height, 0.5 pt off the body): battery.svg's nub redrawn (viewBox 96 -688 875 416, battery-body.svg
  too), bar.battery.size 22 (= Apple's 20 + nub). Checked side by side with Apple's at 2 px / pt.
- Sizes against macOS 27 screenshots (2026-12-04, the user: "resize the icons in the topbar to be exactly as
  the ones in the screenshot ... the plus and bolt should be at the center"), measured with the clock's
  digits as the ruler (Apple's 17 px, ours 11.6 device px at 1.25), so the icons keep their size next
  to our text: Apple's battery body 39.6 x 20.7 px (1.91 : 1, ours too) = 1.22 digits tall (ours was
  1.12): bar.battery.size 22 -> 24 (a 14 device px body); Wi-Fi 1.18 digits tall: bar.wifi.size 16 -> 18
  (Material's glyph is a little narrower than Apple's: matched on height); Control Center within 3 %
  (13 kept). Apple's charging bolt sits in the body's middle, the nub kept, 1.11 x the body's height
  (it pokes out a pixel above and below): bar.battery.badge.centered (Battery.bodyCenter; a centred
  glyph doesn't widen CutoutBadge: its `centerX`), chargingSize 12.4, saverSize 8.3; the charging
  alert's battery follows the same setting (the user: "the bolt isn't centered on the alert"). Menus have
  no icons, like macOS's (panel.menu.showIcons). A control the player can't do (a browser video has no
  next track: Zen reports CanGoNext false) is greyed at media.controls.unavailableOpacity 0.6 (Apple's
  secondary label; 0.3 looked see-through on quick settings' glass).
- Fullscreen (Sys.Niri.fullscreen: the active window of the active workspace is the output's logical size,
  overview closed): the bar slides up and fades (bar.hideInFullscreen); the notch stays. Resting the
  pointer on the top bar.reveal.edge px (shell.qml's revealEdge, in the input mask only while hidden)
  brings it back after bar.reveal.showDelay (2026-11-24, "so that the top bar is still accessible"); it
  stays while the pointer is on it or a dropdown is open, and leaves bar.reveal.hideDelay after.
- The window reserves bar.height; it is the whole screen tall so the dropdowns and cards hang below
  the bar in the same window (one keyboard focus, z order by declaration: bar < cards < dropdown < notch).

### The notch
- What it is (2026-11-23, second design round): what happens now AND what it holds. Notifications left it
  for the clock (the user agreed: macOS pairs them with the calendar).
- At rest (RestMode): island.rest.width x height, 50 x 27 since 2026-11-30 (Apple's Mac island,
  island.gap 5.5: centred in the 38 bar); before, 90 x 32 then 120 x 28. Compact activities (the music,
  the mic in use, one-line pop-ups) are island.activityHeight 28 tall, only wider (the music 110).
- Opening the notch (2026-11-23, after a peek design was tried and dropped: "no preview mode at all";
  hover opening was dropped too, "click only"): a click on the resting notch or the music opens the real
  player (MediaMode) or the real shelf (ShelfMode), Activity.openNotch: the shelf when something was put
  on it in the last island.tabs.recent s (Sys.Shelf.shelfTouched), else the player when music plays, else the
  shelf. When both have something (Activity.notchTabs), tabs show in a small black pill of their own
  just under the open notch, NookNotch-style (the user's reference, 2026-11-23; a navbar inside the notch
  came first): widgets/NotchTabs in shell.qml, riding the notch's bottom edge (y = island bottom +
  island.tabs.gap), in the window's input mask (tabsArea). The open tab shows its icon and name ("Music",
  "Shelf"), the other its icon. Switching (2026-11-23, "animate the tabs better"): the old name fades out
  at once, widths / the lit pill / the icon's place ease (island.tabs.resize, InOutCubic: springs read as
  jumpy here), the new name fades in after island.tabs.labelDelay (an imperative animation: a Behavior's
  timing can't depend on the change it animates). A click or Tab switches, the notch morphing between
  the two sizes. Chosen over stacking both (a ~450 px slab every click). No hover effect at all
  (a widening on hover was removed: the music's cover and bars snapped to the new width while the notch
  eased).
- The drop area is not the notch (shell.qml's DropArea `dropZone`, 2026-11-23): sized like the notch,
  but while a drag is over it, held at the size the notch had when it came (or the drop zone's, if
  bigger), in the input mask (dropHold), and a drag must stay out island.drop.leaveDelay to count as
  gone. As part of the notch, dragging over the big open shelf looped: the notch shrank to the drop zone,
  out from under the pointer, the drag "left", the shelf grew back under it, the drag "entered"...
- The empty shelf is the drop zone, muted (2026-11-24, "smaller, just the drop area but muted"):
  widgets/DropZone is the zone's drawing, live in DropMode (accent arrow bobbing), muted in ShelfMode when
  empty (grey, still, island.drop.mutedOpacity, at the zone's size).
- The drop zone (DropMode, class "drop", first in island.priority; 2026-11-23: "more inviting, and not as
  big"): while something is dragged over the notch (Activity.dropping) it's a 280 x 92 notch with a
  dashed outline, a bobbing download arrow, "Drop to keep it" and the folder's name. Dropped: bin/shelf
  add, then Sys.Shelf.shelfAdded opens the shelf focused on the new file (Sys.Shelf.shelfFocus).
- The shelf (ShelfMode, notch panel "shelf"; 2026-11-23: "the island holds screenshots. it should have
  a folder dedicated to it"): the files of shelf.folder (~/Island), newest first, in PictureCarousel
  (the old screenshots picker's interface, which it replaced). Two ways in: dropped on the notch (a
  DropArea over the Island in shell.qml: Activity.dropping opens the shelf, "Drop to keep it here";
  bin/shelf add copies files, downloads http(s) addresses, "name 2.ext" for taken names, the copy dated
  now so it sorts as new) and every screenshot (Inbox._screenshot -> Sys.Shelf.shelfKeep -> bin/shelf keep: a
  hard link, no extra space, else a copy). Each card: a picture as itself, else the desktop's thumbnail
  (bin/shelf list runs the installed /usr/share/thumbnailers into ~/.cache/thumbnails/large, the
  freedesktop cache Files uses: PDFs, videos, office files, fonts), else the type's icon + name
  (PictureCarousel previews / icons / names; carousel.file.*). The icon is found by bin/shelf in the
  gsettings icon theme, then Adwaita, hicolor: Quickshell.iconPath(name, true) returned "" for every
  type icon (it doesn't know the desktop's theme; app icons work because they're in hicolor).
  Click / Enter = open, right click / Shift+Enter = show in Files, Ctrl+C = copy a picture, Delete or the
  dark × on the front card (PictureCarousel.removeIcon: drawn in the card, so it moves with it; the
  carousel's own tap ignores it) = shelf.removeCommand. Removing: the card shrinks and fades
  (PictureCarousel.leavingPath, carousel.leave.*), then it's taken off Sys.Shelf.shelf at once (no wait for the
  trash and a re-read), the selection stays at its place and the card taking it slides in from its side
  (PictureCarousel.relocate; before, followNewest jumped back to the newest) (gio trash: never deleted outright), drag the front card
  out = the file (portal key for sandboxed apps, as before). Real drops from other apps onto the notch
  are untested from here (they need a real drag).
  Listing never waits for thumbnails (2026-11-23: the shelf opened "empty", focused on nothing, for the
  second a dropped PDF's preview took): `bin/shelf list --cached` comes at once, `bin/shelf thumbnails`
  then makes the missing ones and the folder is read again; a dropped file is put at the front of
  Sys.Shelf.shelf the moment the copy is done. It grows island.rest.hoverGrow under the pointer (it can be clicked) and a
  click toggles the notification center; a small dot (colors.notificationDot) while some are new.
- The music (NowPlayingMode, 2026-11-23): the base layer, nowPlaying last in island.priority: shown the
  whole time music plays, every alert covers it, then it comes back; paused, it stays nowPlaying.linger s.
  nowPlaying.width x height (110 x 28 since 2026-11-30, Apple's compact), cover (a rounded square) at the left, bars at the right.
  The bars: 6, like Apple's (2026-12-07; the user thought 3, Apple's highlights_dynamic_island render has 6
  pills ~1.5 pt wide on a ~2.6 pt pitch, centred on a line): media.bars / nowPlaying.count 6, width 2, gap 1.5
  (the row as wide as the old 4 x 3 + 2.5). Every bar on whole device pixels (MediaBars: the pitch and width
  in device pixels, halves rounding down, a height of the row's parity centred on its middle, and the whole
  row shifted onto the window's pixel grid, gridDx / gridDy, read again as the bars move): at 1.25 the
  half-pixel ends wobbled as they moved, and a row centred in its parent started half a pixel in. Checked in a
  copy: 2 px bars, 2 px gaps, every bar symmetric round the same row. With cava the first bar (the deepest
  band) mostly stays low: cava's levels, not the drawing. Not while you're in the player (nowPlaying.hideWhenFocused,
  Sys.Media.mediaFocused): the MPRIS player's desktop entry / identity against niri's focused app id; for a
  browser (nowPlaying.browsers) the tab in front must be the playing one, judged from the window's title
  (= the active tab's): it holds the track's title, or a music site's name (nowPlaying.musicSites; Zen on
  YouTube Music titles its window just "YouTube Music — Zen Browser"). Can't tell = keep showing it. Click = the media controls (MediaMode) grow out of the notch.
- Pop-ups (volume, brightness, mic, alerts, messages, goodbye): as before; the notch grows to
  island.activityHeight (38) for them.

### Apple's Mac island (2026-11-30)
The reference for every size and motion of the notch. Sources, in order of trust: apple.com's
/macbook-pro/proled-xdr-display/ "Dynamic Island" gallery (@2x renders: 1 pt = 2 px, checked with the
traffic lights 20 pt apart; curl the page, the images are under /v/macbook-pro/proled-xdr-display/b/
images/overview/dynamic-island/); Apple's tech talk 111467 "Bring Live Activities to Mac" (developer.apple.com
videos, the hd mp4 downloads: a screen recording at 30 fps, ~2.3 px per pt, the island tracked frame by
frame as the bounding box of its black pixels); the HIG's Live Activities page as JSON
(developer.apple.com/tutorials/data/design/human-interface-guidelines/live-activities.json: "macOS
dimensions: Use the provided iOS dimensions", compact 62.33 x 36.67, minimal 36.67-45 x 36.67,
expanded 408 x 84-160); Notebookcheck's review photos (the volume HUD, compact music); reviews (Six Colors,
9to5Mac, Macworld). Apple's own pages render with JavaScript: curl them, don't web-fetch. Our screen is
1536 logical px wide, a 14" MacBook 1512 pt: 1 pt = 1 px here.
- Rest 50 x 27, a full pill, centred in the 38 bar. Compact = rest height (+1), wider. HUD (volume,
  brightness) ~224 x 50, a full pill reaching below the bar: the glyph (21) 13 in, 11 to the bar, the bar
  16 dashes (counted on Notebookcheck's photo: 9 lit, 7 grey) of ~9 x 4 with gaps under 1 and small
  corners (not pills), lit whole (macOS volume has 16 steps), unlit a mid grey, ~21 after it; no
  percentage (LevelSlider.segments / segmentRadius / trackOpacity). Expanded: AirDrop 233 x 145, the music 259 x 138 (45 cover at 14 in, 10 to the text,
  a thin grey 5 px bar, the controls centred); corners ~28; the top edge never moves.
- Shadow (2026-12-04, the user: "the dynamic island I believe has some kind of shadow right?"): measured on
  apple.com's highlights_dynamic_island render (the open music island over vertical streaks; each column
  under it against its own value 140 pt down, the trend of columns far away divided out): what's under
  it is 0.67 as bright right at its edge, 0.73 at 15 pt, 0.82 at 30, 0.91 at 50, 0.95 at 80, clear by
  ~140; columns far away stay flat. Two layers fitted (rms 0.005): close 0.33 / sigma 23 pt / 20 pt down,
  wide 0.19 / sigma 111 / 6 down. RectangularShadow's blur is sigma / 0.41 (calibrated: a render of blur 20
  and 60 fitted to a Gaussian edge, peak 0.88): island.shadow.near* 0.375 / 57 / 20, far* 0.22 / 272 / 6.
  Only the notch (Island.castsShadow), none at rest, growing in up to island.shadow.fullAt (100) tall.
  Ours over flat grey: within 0.01 of Apple's at every distance below; beside it ~0.85 (Apple's sides
  sit on streaks too noisy to read).
- Two live activities: Apple's "minimal" (SupportsIslandMitosis in macOS): one in the notch, the other a
  detached circle beside it. Ours: the music and the mic in use (Sys.Audio.micUsers: Pipewire input streams,
  micInUse.ignore leaves cava out); island.priority picks which takes the notch; anything else covering
  the notch folds the bubble back in.
- Glass: Apple's Liquid Glass shader isn't public; rebuilds agree on blur + refraction strongest at the
  edges (sampling the backdrop through a displacement map) + a Fresnel rim and specular. A shell can't read
  the pixels behind it (only niri can, and it only blurs): we have niri's blur, the tint, and the rim.
- Not copied, and why: the hover "looks like it's being sucked into a black hole" (Six Colors; only that
  sentence exists, and the pointer is niri's: a shell can't move it); fullscreen (Apple letterboxes the app
  under a black menu-bar band the island sits in; a niri fullscreen window covers the whole output, so
  ours keeps hiding the bar, bar.hideInFullscreen, the notch staying); the shrink spring (not recorded).

### Dropdowns
- macOS Tahoe's menus (2026-11-30, the user: "battery, wifi, everything should look like the macos version"),
  measured on Apple's battery menu screenshot (support.apple.com/101613, @2x): 286 wide (panel.width),
  corners 14 (corners.dropdown; the island family keeps 28), rows 30 with a 24 round badge each (RowBadge:
  blue when it's the one in use, no check marks: panel.list.showCheck), group titles 13 bold grey
  ("Known Networks", "Energy Mode"), highlights 6.5 in and concentric, hairline separators
  (MenuSeparator) and a "… Settings…" last row opening the Settings app's page (SettingsRow:
  battery / wifi / bluetooth.settingsText / Command). Apple's guide pages show only glyphs; its support
  article images (cdsassets.apple.com) are the real menus.
- One card (surfaces/Dropdown.qml) hosts them all with the island engine: switching from one to another
  morphs the card (size, and place under the new icon: anchorX spring) while the contents only crossfade
  (Island.plainFade: no scale-to-fit, no pop, no blur; 2026-11-23, the user: "just fade and morph": Wi-Fi
  and the calendar used to pop in with the notch's scale). Opening from nothing jumps to the right size and
  place and fades in; closing fades out in place (Island.keepSize holds the size; the anchor isn't moved
  for "": it slid to the screen's middle as it faded). Centred under its bar item,
  kept panel.margin inside the screen; search / wallpaper / screenshots hang under the notch.
- Closing: Escape, a click outside, clicking its icon again. Click outside (2026-11-25): on the bar's screen,
  topBar's own `outside` MouseArea (declared first: under everything) spans the window and joins its
  input mask while Activity.anyOpen, and closes only for a press on nothing drawn (`missesAll`: a card's
  padding mustn't close it); other screens keep a full-screen "quickshell-dismiss" layer, on Overlay.
  It used to be one layer per screen on the Top layer: niri draws a fullscreen window above Top, so over
  a fullscreen window a click outside did nothing. No auto-close when the mouse leaves (Mac menus don't).
- Wi-Fi / Bluetooth: "Wi-Fi" + switch, then PanelList (saved, then others; Wi-Fi's password field inline
  under its row, Bluetooth's pairing / connecting states, as before). Nothing found yet: "Searching…".
  Scanning / discovery only while open (Binding on Sys.Wifi.wifiScan / bluetoothScan).
- Battery: "Battery" + the percentage (green while charging, red when low), the time left / to full /
  "Fully charged" in grey, then one row, Battery Saver (the leaf, battery.saver.*; click / Enter / Space
  toggles), then the settings row.
- Power modes (2026-12-01, the user: "make the perf mode turn on automatically when plugged in and above
  50. the power mode now just has a toggle for battery saver"): the user only toggles battery saver
  (Sys.Power.setPowerSaver, Sys.Power.battery.saver); the rest is automatic (Sys.Power._applyPowerProfile): performance while
  on the charger (UPower.onBattery false) above battery.autoPerformance.above %, balanced otherwise; saver
  on is never overridden, turning it off hands back to the automatic choice. It acts only when that wish
  changes, after battery.autoPerformance.settle ms (at startup onBattery reads true for a moment), and only
  once power-profiles-daemon has answered (PowerProfiles has no ready flag and reads Balanced before:
  hasPerformanceProfile is the sign; without it nothing switches). The three-mode rows, quickSettings.power.*,
  colors.performance (the user: "no color when perf mode is on. not the ugly red. just a silent boost": performance shows nowhere, no color, icon or pop-up), gauge-balanced.svg and
  speed.svg went. scratch-copy.py stubs `PowerProfiles.profile = p` in the copy's Power.qml (it would switch the
  real profile).
- Calendar (2026-11-23, replaced the time panel): the month (Sys.Clock.calendarMonth(offset)), ‹ › and the wheel /
  Left / Right move months, a click on the title comes back (a tap area over the title only: on the whole
  header it also caught the arrows, and › never left the year); weekday letters; six weeks always (constant
  height); today in a time.accent circle; optional week numbers.
- The wallpaper picker lives in the notch too (2026-11-24, the user's call; it's the shelf's carousel
  sibling): a notch panel, not a tab (it's reached from the logo's menu, the launcher, IPC). Its title
  and the shelf's share panel.nameSize (16).
- Search lives in the notch (2026-11-23, decided with the user over a vertically centred floating card:
  the notch is the place you talk to the system, and it was a notch mode once already): a notch panel
  (Activity.notchPanels), dark like the notch; the notch Island's extraModes = the dropdowns', so the
  launcher still lists them. The tabs pill hides while it's open.
- Two pieces, Apple's Spotlight (2026-11-30, the user: "make the spotlight come from the pill too with the
  separate pill for the result ... a gradient from black to transparent blurry like apple's"): the notch
  grows into the field only (search.width 440, fieldPadding 23: Apple's ~440 x 78; the island's fill
  fades down its height, search.field.fade: IslandMode.fillStops), and the grid or the results sit in a
  card search.gap (10) under it, as wide (Island.below / shell.qml's underNotch): black at the top fading
  to see-through (search.panel.tintTop / Middle / Bottom, measured on Apple's Siri card: ~0.85 / 0.5 /
  0.2) over niri's blur (a Frost), corners like the notch's. It bounces out of the notch
  (search.panel.split = the island's grow spring) joined by a liquid neck in the card's top tint, and
  is drawn back in on closing. History: two black pills 2026-11-24/25, one pill 2026-11-26 ("the
  animations look odd with the two pills"; that removal was reversed with git apply -R), then this.
  Second round (2026-11-30, the user: "remove the favorite app and mimic the real mac second rectangle's
  layout"), measured on the same render: the field is a full pill (IslandMode.pill: its outline fits half
  circles of r = h / 2 within a pixel), no magnifier, "— Open" after the text (search.completion), the top
  hit's icon at its right (search.topHitSize); nothing typed = the field alone (search.showFavorites off;
  Tahoe's empty Spotlight is the bar). The card: chips (one per search kind, search.chips.*, Apple's row of
  pills) then two-line rows (53 tall, 28 icon 21 in, text 66 in, name 15 over a grey 13 line), no group
  titles, nothing at the right but the selected row's verb + key; a glass edge (widgets/GlassRim, glass.rim.*:
  Apple's rim is a 1 pt light line on the top / bottom edges, a dark hairline on the sides). Its tint fades
  in as it comes out (search.panel.tintFrom) and its gradient is laid along its final height; the liquid
  neck is clipped to the gap above it (where it overlapped the see-through card the tints stacked into a
  dark band: the "black flash" over light screens). Width: Apple's field and card are 442 pt, ours 440:
  checked side by side at 1 pt = 1 px (the user found it wide; it's Apple's).
  Third round (2026-11-30, the user: "now its just a black to grey ... the spotlight on mac is transparent
  way faster"), measured against the screen beside them: Apple's field is black only where the camera
  is and as light as the screen at its bottom edge, so it's glass: the island's fill fades down its
  height through measured stops (search.field.fade: positions / opacities, IslandMode.fillStops; row by
  row against the screen beside it: solid to ~0.35, 0.87 halfway, 0.42 at 0.7, ~0.12 at the bottom: it
  starts earlier and fades over a longer stretch than the first two-stop try, the user: "it might fade
  a little slower over a longer length"), niri blurring behind the island (a Frost in Island while a
  glassRim mode is up). The card and its neck are clipped at the field's bottom edge (SearchMode's
  belowField; the card's Frost clipTo it): born behind the field and drawn back into it, they showed
  through its clear bottom ("a little visual glitch", 2026-12-01).
  Smooth, no lines (2026-12-01, the user: "it has all the glitch a normal gradient has"): a gradient
  straight between a few stops shows a faint line at each (the slope jumps: Mach bands). The field's and
  the card's fades are now a monotone cubic through the measured points (Config.smoothCurve: never
  overshoots, no corners), sampled at 32 / 16 stops. Checked on a flat grey screen: inside the field the
  row-to-row brightness step changes by at most 3 levels (8-bit rounding), no kinks. The card isn't
  darkened at all (it reads lighter than the screen beside it): a faint top shade gone by
  search.panel.tintMiddleAt, a light veil (panel.lift), secondary text as translucent white
  (panel.secondaryOpacity, Apple's vibrancy) and a soft shadow under its content (panel.textShadow:
  Apple's glass adapts to what's behind it; a shell can't see that, so on a light screen the shadow
  keeps the white text readable). No recording of Apple's Spotlight opening exists (only "bounces out
  of the Dynamic Island", "emerging from the black blob"): the island's measured spring drives it.
  Fourth round (2026-12-02, the user: "the launcher gradient feels off. really go search a spotlight
  image"), measured on apple.com's MacBook Pro Spotlight render (/macbook-pro/proled-xdr-display/,
  dynamic-island/spotlight__6uaq6qqra0i2_large_2x.jpg; apple.com/os/macos/ has no Spotlight picture),
  against the screen beside it, row by row. The field: solid to ~0.2 of its height, 0.9 at 0.45, 0.73 at
  0.62, 0.55 at 0.72, 0.36 at 0.8, ~0.15 at 0.88, ~0 at the edge (ours had cleared by 0.77, then sat at
  0.12). The card: screen x 0.63 + ~14 levels (a dark tint ~0.33 under a light veil ~0.06), even from
  its top to past the middle, clearing to ~0.06 over its bottom third (search.panel.tint*, lift); its
  heavy blur makes per-row numbers noisy, the fit is over many rows on both sides. "The card isn't
  darkened at all" (third round) was wrong: blur bleeding from the neighbours. Compared side by side
  (ours over Apple's background, blurred where niri would): the field and the card match; Apple's blur
  is wider than niri's (global, not ours to change).
  Nothing typed = the grid: the favorites (the old pins) then "All apps" (search.apps.*: every app by
  name, a GridView whose header holds the favorites and the title; grid coordinates start at
  mode.gridTop = the header's y, negative). One selection across both (tileSelected: favorites, then
  apps); typing crossfades to the results (search.panel.swap), clearing crossfades back to the same
  tile. Only favorites are reordered (all apps stay alphabetical: new installs need a place). Keys all
  go through SearchMode.handleKey(event) (a test drives it with plain { key, modifiers } objects): Up /
  Down the tile above / below (nearest centre: favorites' rows are centred), Left / Right / Tab in
  reading order, Page Up / Down a screenful, Home / End, Enter, Ctrl+P (selection stays on the same
  app as the favorites change), Ctrl+Left / Right; the focus never leaves the field. Tested in a
  scratch copy with key objects and 30 ms frame grabs.
- Search: Raycast-style launcher: magnifier, results grouped under grey section titles (groups ordered
  by best match), icons on soft rounded tiles, kind at the right, "Open ↵" keycap on the selection; scrolls.
  Pins (2026-11-15; "Favorites" in the settings since 2026-11-24): with nothing typed it shows the pinned panels / apps / commands as tiles (icon + name,
  search.pins.columns per row, each row centred (a short last row sits in the middle, 2026-11-19; Up / Down go to the tile visually above / below, SearchMode.gridMoveRow, and hovering the empty space beside a short row selects nothing, tileAt); no title above them: the user asked for just the tiles), with the lists'
  sliding highlight; arrows move, Enter opens, Ctrl+Left / Right or dragging a tile reorders (tiles are a
  ListModel moved in place, so each slides to its new slot with the highlight's spring; the dragged one
  follows the pointer), Ctrl+P (search.pins.key) or a right-click pins / unpins a result or tile; pinned
  results show a small pin. Saved system.saveDelay after the last change. Stored by Sys (Sys.Launcher.pins, pins.json in Quickshell.statePath: per shell
  copy, so a scratch copy has its own; delete the copy's file after a test). Files and calculations can't
  be pinned.
  Kinds (2026-11-16): calculator, files, settings and the web each have search.<kind>.mode: "always"
  (mixed in; files and settings their best search.<kind>.mixedResults, files by name only), "prefix"
  (only after one of search.<kind>.prefixes) or "off". A prefix of any kind that isn't off turns into
  that kind's pill (search.<kind>.label / pillIcon / placeholder) and searches only it. Defaults: files
  prefix, the rest always. Settings come from the desktop Settings app (Sys.Launcher.settingsIndex, read from
  search.settings.indexCommand = `settings --index` each time the search opens; Enter runs
  search.settings.openCommand = `settings <page>`); without the app, none show. Each setting shows its
  page's icon from the Settings app (the index's iconFile, an absolute path: Svg.icon reads a name
  starting with "/" as a file; `flip` = drawn upside down, like the app's sidebar), unless
  search.settings.pageIcons is off (then search.settings.icon).
  Web (2026-11-15): the last result is always a web search for what's typed (search.web.*, Google by
  default, Sys.Desktop.openUrl through xdg-open), or opening it when it looks like an address ("rust-lang.org");
  then the browser comes forward (2026-11-19, search.web.focusBrowser: a running browser opened the tab
  behind or on another workspace, "it seems to have done nothing"): the default browser's desktop file
  (search.web.browserCommand) matched against niri's windows like a notification's sender (_senderWindow),
  its most recently focused window gets niri's focus-window;
  alone, it's what Enter picks. Not pinnable, not in file search.
- Opening and closing follow Liquid Glass's rules (Apple, WWDC25 "Meet Liquid Glass": glass "materializes"
  instead of fading; a menu "pops open" out of its button), since 2026-12-01 (the user: the shared card
  fading out around Control Center's pieces looked "weird"): the dropdown card grows out of its icon
  (panel.appear.popFrom, scaled around the icon's point as it fades in) and is drawn back into it on
  closing; its blur scaled with it (Frost.scaleBy, since 2026-12-02; before, only once it was whole). Quick settings
  has its own surface (surfaces/ControlCenter.qml: an unclipped Island with no fill, never springing its
  size), so for the card, switching to it is closing: the card retracts into its icon while each piece
  (CcModule) springs out of the Control Center icon (quickSettings.cc.pop.*: from 0.2, the island's grow
  spring, stagger by distance, the nearest first) and is drawn back in on closing (pop.retract). Card to
  card (Wi-Fi to battery) still morphs one card. Its anchor is read again on each opening (anchorFor
  notifies nothing; at startup the bar isn't laid out: the pieces sat at the screen's left edge). Testing
  it: the copy's window is live on the screen, so a real pointer resting on the bar hover-switches
  menus mid-test; keep the pointer off the bar, or check it through logged numbers (Activity.dropdown,
  dropdown.presence, the pieces' pop per frame), which the pointer can't fake. The round-switch Control
  Center's widgets (QuickToggle, MenuBadge) and its 43 settings were removed in the review of 2026-12-01.
  Bar.anchorFor reads the rows' widths, so the open card and Control Center follow the bar's items when
  they shift (a tray icon coming, the clock's dot).
- Quick settings is macOS Tahoe's Control Center since 2026-11-30 (the user, asked about reversing the
  2026-11-25 call below: "macOS tiles"): floating glass pieces with no card (IslandMode.bareCard: the
  dropdown card fades away; each widgets/CcModule its own Frost + fill + GlassRim) on a 4 x 54 grid with
  12 gaps (quickSettings.cc.*, measured on Apple's support screenshot): Wi-Fi / Bluetooth / Focus tiles
  (circle toggles, the text opens the menu or toggles Focus; long names wrap to two lines like "Do Not /
  Disturb"), Now Playing 2 x 2, round mic and battery saver buttons (the leaf, battery.saver.icon: a click toggles it, 2026-12-01),
  Display / Sound slider pills (Sound's end button unfolds the outputs). Keys: handleKey, reading order.
  What follows is the history before it.
- Quick settings stays the row of circles (2026-11-25): two redesigns were built that day and reverted at
  the user's request ("bring back the og control panel with the circles but keep the blur"): modules on
  the card after the older macOS Control Center, then macOS Tahoe's floating glass pieces (each blurred on
  its own). What stayed: the frosted card (panel.blur) under it, like every dropdown, and the power menu's
  surface made from Config.theme.surface (palette.window is see-through now). If floating glass comes back:
  a Quickshell Region given an `item` re-reads it only when that item's own geometry changes (it maps with
  mapToScene), not when an ancestor moves: map the rectangles yourself in a binding that follows the card.
- Quick settings dropdown (the bar's quick settings icon; designed 2026-11-14 as an island panel, the
  same inside the dropdown card since 2026-11-23, plus the sound output line). What follows is its
  original description; "panel" = the dropdown, "island" = the card:
  Quick settings (2026-11-14): nothing boxed, like the other panels (a grid of grey Control Center tiles was
  built first; the user found it foreign: cards, equal weights, text everywhere, left-aligned). One centred
  row of round switches (activity-badge look, solid = on): Wi-Fi, Bluetooth, Focus (= do not disturb),
  microphone (solid blue = live; soft white, crossed out = muted), power mode; every "on" is the same blue
  (Focus was purple: changed 2026-11-15); one grey word under each, the state only (the symbol says
  what it is). The power badge is a MenuBadge: it morphs into a dropdown, down and to the left
  (its right edge on the badge's cell, kept inside the panel), and the rest of the panel blurs behind it
  (quickSettings.power.menu.backdropBlur; 2026-11-15, the plain dropdown over a sharp panel didn't look
  right). Escape and clicks elsewhere close it first. Tried and dropped (2026-11-15): the badge spreading
  across the row into three badges while the other switches stepped back (the user preferred a dropdown). Balanced's
  icon was gauge-balanced.svg (removed 2026-12-01 with the three modes). Under the row, brightness (only with a backlight) and volume as the pop-ups'
  own LevelRow (icon left, value right; 2026-11-14: bars, ruler bands and an accent track with a white thumb
  were tried first). While quick settings is on screen, nothing it already shows gets a pop-up
  (`Activity._inQuickSettings`): volume / brightness (the bars bounce instead), mic, Wi-Fi connected,
  Bluetooth headphones. Wired headphones, battery and notifications still pop up. Calm mode will be a sixth switch once it exists.
  Its padding is its own (`quickSettings.padding` 28, more air around small things than `panel.padding`).
  Badge click = toggle; the word under Wi-Fi / Bluetooth opens their panel. Ways in: the bar, Mod+S in niri, the launcher. Chosen over widgets in the empty launcher (two jobs in one place, keyboard
  ambiguity). Fully keyboard-usable (2026-11-15): one focus spot, shown by one grey
  highlight (a switch's whole tile, badge + word, or a level row) that springs from spot to spot like the
  Wi-Fi / Bluetooth lists' (panel.list.highlight / selectedOpacity; rings around the badges were tried and
  dropped; a tile's highlight reaches quickSettings.focus.tileOverhang past its cell, the tiles show no
  edge so it may overlap a neighbour; the power menu's lit row slides the same way); selected on the first switch when opened from the keyboard (island.keyboardOpened, set by
  shell.qml before the panel activates), else shown from the first arrow / Tab; Left / Right move along the
  switches or change a level (bumping at the ends), Up / Down between the switches and the level rows,
  Tab / Shift+Tab through everything, Space toggles (the volume row: mute), Enter also opens Wi-Fi /
  Bluetooth's panel and the power menu (Up / Down / Enter inside it, Escape closes it). Settings
  quickSettings.focus.padding. Keys go through QuickSettingsMode.handleKey(event), so a test copy drives it with
  plain { key, accepted } objects (never real keys). The power menu keeps the badge's soft color (the tint
  over the island, opaque), no outline.
  Sound output (2026-11-23, the bar has no volume icon on purpose): under the volume, "Sound output" and
  the output in use; a click unfolds Sys.Audio.audioOutputs (Pipewire sinks, plain values) to pick another
  (Sys.Audio.setAudioOutput -> Pipewire.preferredDefaultAudioSink). Keyboard (2026-11-24): the line is a spot
  after the level rows (Space / Enter unfold, focus on the output in use; again folds), each output a
  spot while unfolded (Space / Enter pick it); the focus highlight takes the rows' own hover rectangle.
- Media controls (2026-11-14, Apple's expanded "now playing"; since 2026-11-23 the one panel that grows
  out of the notch, from a click on the music playing in it): cover (rounded tile, a note without one), title in white
  over the artist in grey, MediaBars at the far right in the cover's color (Sys.Media.mediaColor: ColorQuantizer,
  local covers only; https covers use media.accent.fallback); progress = elapsed, LevelSlider (drag seeks,
  debounced), "-time left"; previous / play-pause (bigger, glyphs swap with a scale) / next, centred. Previous / next are
  one triangle drawn twice (media.icons.skip): skipping (click or arrow key) grows a new triangle in at the
  back while the front one is pushed out (media.controls.skipDuration; previous mirrored). The
  shown position is read from Sys's anchor at the next device pixel of the fill or the next whole second (a
  Timer, not a per-frame animation), re-armed whenever Sys's
  anchor moves (players only report a seek, play / pause, a new track: nothing polls). Quickshell's own
  position estimate isn't trusted between reports: it jumps when the rate changes, and Zen/Firefox (YouTube
  Music) set Rate 0 for a moment after a seek while "Playing", which froze the bar until pause / play
  (2026-11-15); Sys takes rate 0 while playing as 1. Zen's Position property is often 0 or stale; its Seeked
  signals carry the truth. Firefox only knows a length when the site reports it (YouTube Music doesn't) or
  when it can guess from the tab's media element, and it gives up while the tab has more than one (Firefox
  source: MediaPlaybackStatus "Count != 1"; YouTube Music's song-page clip, YouTube's previews): no length,
  Position 0, no signals. A track that had a length keeps it (Sys.Media._knownLength, same player + title +
  artist) and Sys counts the time itself, no seeking (media.lengthGuessed); a track that never had one has
  no timing (MediaMode.hasTimeline). Tested with a fake player (2026-11-15).
  Untimed (2026-11-19, "broken half the time"): Firefox / Zen build both Position and mpris:length from
  the page's navigator.mediaSession.setPositionState (GetPositionSeconds is 0 and the length key is left
  out without it); YouTube Music in Zen often sends none, even across track changes (checked with
  busctl). The row then stayed hidden and the panel changed height whenever the timing came or went,
  which read as broken. Now the progress row is always there and the panel never changes height (iOS
  shows --:--, Plasma disables its bar): untimed = empty bar, not draggable, media.progress.unknownTime
  for both times. The old resize-with-the-row animation (resizing / timelineRoom / rowIn / rowOut) is
  gone. Sys prefers a player with a track: one left with no title never hides one that has one.
  Dragging only previews; the seek is sent on release (the wheel: debounced).
  Space / Left / Right. Ways in: the music in the notch, the launcher, IPC.
  Fullscreen (a double-click grew the island to the screen, the cover flying to a big picture over a
  blurred backdrop) was removed on 2026-11-19 with everything it needed (IslandMode.fullscreen,
  Island.expansion, the fullscreen springs, SwapImage): the user found it not worth its complexity.
  Don't bring it back.
  Covers (MediaCover) have smoothed corners (Config.roundedRectPath, island.cornerSmoothing).
  The bars follow the real sound through cava (`sudo dnf install cava`; media.bars.realSound; Fedora's cava
  has no PipeWire input: `method = pulse`, through pipewire-pulse), run by Sys
  only while music plays and a MediaBars is running (Sys.Media.mediaLevelUsers); without cava they dance on their
  own. Tested with a fake cava + fake player; never seek the user's real player to test.
- Wallpaper picker (a dropdown under the notch since 2026-11-23; 2026-11-16, the user's reference: a tilting card carousel): pictures of wallpaper.folders
  (default ~/Pictures/[Ww]allpaper*, the Settings app's folder) as landscape cards in the screen's
  proportions; the selected one in front, side.count neighbours behind on each side (smaller, turned,
  darker), the next fading in from further out. Only 2 * side.count + 3 card items exist; each takes the
  next picture as it leaves one end (`pic` = the window index congruent to its slot). Width and padding are
  the launcher's (search.width / padding, 2026-11-17: the user wanted the same size); the front card's
  width is what the side cards leave (no card width setting). Hover tilt + shine: removed on 2026-11-17
  ("preferred it plain"), brought back on 2026-11-24 at the user's request (the old code was gone, never
  committed): the card under the pointer (any card, 2026-11-24) tilts toward it, each on its own spring
  (carousel.tilt.*: up to 9 degrees, a
  Matrix4x4 with a real perspective, viewer carousel.tilt.depth px away, because Qt's Rotation puts it
  1024 px away and the tilt was invisible; its z row is identity, not rotated (rotated: the card went
  "behind" its neighbours and got cut) and not zero (singular: the vector icons on the card vanished)),
  and a radial shine follows the pointer in the card's outline (carousel.shine.*): on any card the pointer
  is over, not only the front one (each card maps the pointer into itself), wide and faint, a sheen
  rather than a spot ("less shiny neon like": opacity 0.12, radius 1.6, a middle stop at 0.3 at
  half-way, fading in / out over shine.fade; 2026-11-24). Left / Right,
  wheel, drag, click a side card pick; Enter or a click on the front card applies (Sys.Wallpapers.setWallpaper ->
  bin/wallpaper set: same line the Settings app writes, so it agrees; it watches settings.kdl). A check
  badge marks the wallpaper in use (read back after applying, so a failed save doesn't stay); each
  opening starts on it. The name sits on top by default like Wi-Fi / Bluetooth (wallpaper.name.position,
  2026-11-17: the user may prefer it under). The side cards' turn stays (the user likes it: "it's fun").
  The card row is widgets/PictureCarousel (2026-11-17, shared with the screenshots panel; its look moved
  from wallpaper.side / move / bump / drag / apply / current / card / name.position+gap to carousel.*,
  apply -> press, current -> mark).
  Pictures listed folder by folder, sorted by path, wallpaper.depth 3; the Settings app's Appearance
  page lists the same ones with the same rules and these settings (its own copy of the code: change both).
  Ways in: launcher, IPC. Tested in a scratch
  copy with a folder of symlinks and setWallpaper stubbed (never apply a real wallpaper to test).
- Screenshots picker (a dropdown under the notch since 2026-11-23; 2026-11-17, "the same way wallpaper does"): ScreenshotsMode = PictureCarousel over
  Sys.screenshots (removed; bin/screenshots list: screenshot.folder, screenshots.extensions, newest first, sizes
  from the files' headers; read when it opens). Each card takes its picture's proportions held between
  screenshots.card.minRatio / maxRatio (the user: cards flex, but a thin one stays a normal rectangle,
  cropped around its centre); pictures always fill their card (a first version letterboxed them whole:
  rejected). PictureCarousel spaces neighbours so each shows the same strip behind the front card.
  "Today at 19:52" above (screenshots.name.*, Sys.Clock.hour24). Enter / click on the front card copies it as an
  image (Sys.Desktop.copyImage: screenshots.copyCommand, wl-copy with the file's mime type) and tags it with a
  copy glyph + "Copied" (screenshots.copied.*; a bare check didn't say what happened: Badge now takes a
  `label` and widens into a capsule, activity.badgeLabel.*). Shift+Enter or a right click on the front
  card shows it in Files, selected (Sys.Desktop.revealFile; screenshots.revealCloses). Drag the front card up / down (sideways slides the row) out of the island: a real Wayland
  drag (Drag.Automatic) offering application/vnd.portal.filetransfer (+ .files) = a file transfer portal
  key, then text/uri-list; no text/plain (a text field took the path as text). The key is the fix for
  sandboxed apps: Zen is a Flatpak that can read only Downloads, so a file:// path dropped into Gmail
  became a link (the user: "not just the link"); through the portal it gets its own copy, the way Files
  hands files over. Sys.Shelf.offerFile asks bin/screenshots transfer (running only while the panel is on
  screen, Sys.Shelf.fileTransfer) for a key as soon as a picture is in front. Checked: a key retrieved from
  inside Zen's sandbox gives /run/user/1000/doc/<id>/<file> (flatpak run --command=sh ... gdbus
  RetrieveFiles; flatpak document-unexport the test file afterwards). While the drag runs
  Activity.draggingOut keeps the panel from auto-closing and unmaps the click-outside layer (it would
  take the drop). That flag must outlive the DragHandler: the system drag takes the pointer and the
  handler goes inactive at once (the first version bound both to it, so the layer came straight back over
  the browser; the user: "the backdrop is blocking the browser"). Now: lift goes active -> draggingOut,
  the layer unmaps, carousel.dragOut.startDelay later Drag.active = true + Drag.startDrag() (blocks in a
  nested event loop until the drop), then draggingOut goes false and the layer comes back. Never start
  that drag in a test: without a real button held it never ends, and quitting mid-drag aborts Quickshell
  ("destroyed while a signal handler is in progress"; a reload mid-drag would do the same).
  Where drops land (checked with the user, 2026-11-17): native Wayland apps yes (Zed; Figma once run on
  Wayland: FIGMA_USE_WAYLAND=1 in niri's environment block, its launcher defaults to X11). X11 apps
  (through xwayland-satellite: niri lists their window under satellite's pid) get no drops from
  Wayland apps. Zen (Flatpak, native Wayland) refuses file drops from every app, Files included: not
  ours; copy + Ctrl+V works there. Ways in: launcher, IPC `toggle screenshots`. Tested in a scratch copy with fake
  pictures (copy stubbed: never touch the clipboard); the drop itself needs a real pointer.
  Standing out (2026-11-17, "a bit hard to distinguish from the background", outline refused): a faint
  light under every card (carousel.backing.style "lift": a white RectangularShadow at lift.opacity 0.07,
  blur 14, spread 1: "just a little bit so it's distinguishable"). Since 2026-11-24 the default is "glow"
  again, at the user's request, softer (opacity 0.45, side 0.35, brightness 0.15, spread 12). Tried: "glow" (each card's own
  picture blurred and brightened under it; "way too strong", kept as a choice) and a spotlight behind
  the front card (too weak, removed).
  Each opening lands on the newest (followNewest, until you move), also when the list read on opening
  brings a new one. A panel reacting to a new list does it from the carousel's own onPicturesChanged:
  the mode's handler ran before the carousel had the list, and its selection named the old picture
  (both panels, fixed 2026-11-17).

### The dock (2026-12-02)
- Measured on macOS 27 Golden Gate (second round, the user: "the measurements aren't right. check the
  roundness of the corners, the height, the outline, the transparency and blur on the golden gate latest
  mac"): Apple's iMac M6 press images (apple.com/newsroom/2026/10/apple-unveils-new-imac-with-m6/, the
  *_big.jpg.large_2x.jpg: flat front views, the screen 1310 px for 2240 pt, 1 px = 1.71 pt; the
  Messages-Safari one has a plain wallpaper behind the Dock). The first round used the MacBook render,
  whose Dock macOS had shrunk to fit 26 icons: wrong. Measured: icon pitch 67.9 (tiles of 64, macOS's
  default size, + gap 4), glass 86 tall (padding 11 above / below the tiles), 8 from the end tiles to the
  glass's ends (dock.sidePadding), 4 above the screen's bottom, corners ~20 continuous (corners.dock: a
  quarter of the height, not a pill; fitted on the rim's path row by row), dots ~3.5 at ~6 above the
  bottom. Then scaled to the user's 14-inch screen (2026-12-02, "scale everything down a little bit since
  my screen isn't as big as a mac one"): x 0.8125, tiles 52, gap 3, padding 9 / 6.5, margin 3, corner 16,
  magnified 78, dots 3. The glass looked clear there: inside, the wallpaper reads within 1-2 levels of outside
  (superseded 2026-12-03: on a varied wallpaper it's a 0.38 veil, see "Liquid glass in the niri fork"; no
  shadow: shadowOpacity 0); its edge (dock.rim, GlassRim's `look`) is a light
  line all round: +15-20 levels at the top, +25 at the bottom, ~+2 on the sides (glass.rim's dark sides
  are wrong for it). The blur itself can't be read on a plain wallpaper; ours is niri's (global). Inside,
  the wallpaper's colours are ~10 % more saturated (blue +13, red -5, same brightness): niri's blur
  `saturation 1.1` (~/.config/niri/config.kdl, validated). The edge's true strength: the render's pixel
  is 1.71 pt, a 1 pt line reads diluted, so top 0.34 / bottom 0.45 / sides 0.04 (dock.rim; re-measured
  2026-12-03 on niri's glass: 0.3 / 0.3 / 0.2 + a short glow).
- Third round (2026-12-04, the user sent a macOS 27 screenshot of System Settings over the Golden Gate
  wallpaper, the one they use): the wallpaper (~/Pictures/Wallpaper/golden-gate.png) registered onto it by
  ECC (0.990; the colours match within a few levels beside the Dock), so every pixel behind Apple's Dock
  is known; ours rendered over the same wallpaper in a nested niri at Apple's point scale (1.53 px / pt,
  from the 68 pt icon pitch) and measured the same way. Apple: 86 tall, 5.9 above the screen's bottom,
  side padding 10.3 (to the icon's square), top padding 11, corner = a circle of 24.5 (fitted on the
  edge's offset row by row, within 0.9 px), inside = 0.75 x behind + (36, 39, 42), a dark line outside,
  a 2-row rim at the top (+72), a bright bottom line with a glow rising to it, ends barely lit (+8).
  Scaled x 0.8125: corners.dock 16 -> 20, dock.margin 3 -> 5, sidePadding 6.5 -> 8.5, the veil 0.3 of
  #8e8f96 -> 0.21 of #a9aab1 (niri's glass alone measured 0.92-1.0 x behind; a neutral colour fitted
  within 1.7 levels of Apple's, a free one, mauve, only 1.4: not worth tinting for one wallpaper),
  dock.rim.side 0.06 -> 0 (ends were +20). After: corner R 18.5 (the edge within a pixel of Apple's at
  every row), margin 5, inside at 120 behind (126, 130, 135) vs Apple's (128, 129, 136), ends +12.
- Icons are harmonized (appIcons.*, a section of its own since the launcher uses them too: Sys.Launcher.appIcon;
  the user: "make something that takes icons and armonizes them by
  wrapping them in the apple's rounded square's icon template ... for icons like zen or zed, make sure
  they have the correct border radius and are the correct size"): bin/dock-icon finds each icon (bin/icon's
  find: every data folder, Flatpak exports, pixmaps, absolute paths like Zed's) and redraws it on Apple's
  macOS icon grid as an SVG drawn by librsvg (GdkPixbuf): 1024 square, 824 body, continuous corner
  185.4, the template's drop shadow, a light top / bottom edge. An icon whose opaque part is square
  (icons.squareness) and fills its box (icons.fill) is cropped to that part and cut to the corner (its
  own corners and margins thrown away: Zen, Zed, Ghostty, the Settings app); any other shape goes on a
  light plate at plate.scale (Files' cabinet, Calculator), like macOS's "icon jail". Cached PNGs in
  ~/.cache/quickshell/dock-icons (key: file, mtime, size, style); Sys.Launcher.appIcon(name) asks for new
  names in batches (one bin/dock-icon per batch, answers read line by line, published once per event loop
  turn) and returns the theme's icon meanwhile. The dock, the launcher's tiles, its result rows and the
  field's top hit all use it ("the new icon should also live in the launcher so everything is cohesive"). The Trash isn't harmonized (Apple's isn't a square either) and is
  off by default (dock.trash.show, the user: "it's useless for me").
- Apple publishes no Dock numbers: the HIG has none, support.apple.com's Dock page ("Use the Dock on Mac")
  only behaviour: up to three recent apps, a separator, Remove by dragging out, Control-click menus
  (Options > Keep in Dock, Quit). defaults' magnification max is 128 (largesize); magnification is OFF by
  default on macOS. Ours: on, 78 = 1.5x. It maps the pointer onto the resting dock like macOS (the hovered
  icon never escapes it), so the icon you aim at slides the other way (~24 px per icon crossed). 2026-12-07
  the user found that harder to click, turned it off by default, then back on at 1.25x (65), then back to
  1.5x ("a bit small"). A sticky-icon variant was offered and not chosen.
- Magnification: no published curve (only third-party clones: cosine falloffs over ~140 px). Ours: a raised
  cosine (1 + cos(pi d)) / 2 over dock.magnification.reach icons (3 = 141 px), zero slope at both ends; the
  growth left of the pointer goes left, the rest right, so the point under the pointer stays put (the
  glass widens around it, off-centre, like macOS). Grows / settles over magnification.duration on entering /
  leaving; while moving, it follows the pointer with no animation (macOS does).
- "Reflection": Tahoe / Golden Gate have no mirrored icons (that was Leopard-Mavericks' 3D shelf); Liquid
  Glass's reflection is its edge (dock.rim). The mirrored icons exist (dock.reflection, a layer masked by
  a rounded gradient, moving down as an icon hops) but are off by default: next to Apple's they read as
  a smudge under the icons.
- Bounces: launch = hops of bounce.height every bounce.duration until the app's first window (by desktop
  entry) shows or launch.timeout; attention = a niri window turning is_urgent (WindowUrgencyChanged) ->
  attentionCount higher hops. Values estimated from recordings' feel, not measured.
- Running apps: Sys.Niri.windows (published from the event stream, signature without titles: titles
  change all the time) grouped by desktop entry (Launcher.entryFor + StartupWMClass), else "window:<app
  id>" (can't be kept). Click = its most recently focused window (niri focus-window); already focused =
  nothing (macOS), or the next window with dock.click.cycleWindows. Quit = close-window on each window
  (niri has no app quit). No minimize (niri has none: no genie).
- Drag: past drag.threshold an icon follows the pointer, a hole opens where it would land (unmagnified
  geometry: stable), the others glide (drag.glide spring, only during drags / drops: during magnification
  they must follow the pointer at once). A drag only MOVES (2026-12-02, the user: "dragging an app in the
  dock should not pin it ... only the pin to dock pins an app"): Sys.Dock keeps one shown order (`_order`)
  of kept and running apps mixed, `move(key, to)`; the saved pins follow its relative order (_syncPins;
  pins of apps not installed keep their slots). Pinning = the menu's "Pin to Dock" (every app with a
  desktop entry; window:<id> ones can't be launched) or an app carried from the launcher. A kept one
  dragged drag.removeDistance above the glass shows "Remove"; let go: unpinned (a running one stays
  where it is until it quits; one not running poofs: grows to poofScale and fades).
- The dock's window is the whole screen tall, ALWAYS, and never resizes (2026-12-02). A resize does two
  things wrong: (1) niri (Smithay's click grab) keeps the pointer's surface coordinates relative to where
  the surface was at the press, so a window grown at a drag's start drew the icon a screen's height minus
  the old window's too high ("the icon is way up to the top of the screen"); (2) every resize showed a
  frame of the icons near the screen's top (the new-size buffer placed where the old one was): growing
  it on hover made that a flash each time the pointer entered or left ("it flashes icons on top of the
  screen"). The short window (dock.neededHeight, for the stuck blur) is gone: that blur was niri's.
- Dropping: the hole follows the dragged icon's centre (pointer - grab + size / 2), not the pointer
  (grabbed by an edge it landed a slot off), and `releasing` turns the glide on before the icon stops
  following the pointer, so it springs from where it was let go (a Behavior enabled in the same change
  snapped it). Checked with QtTest mouse events (below): icon - pointer constant during the drag (the
  pick-up threshold, 6 px: no jump on pick-up), the drop easing over ~20 frames.
  Picking up: startDrag sets holeIndex to the icon's own slot BEFORE dragKey opens the hole (the glide
  turns on in that same change, so it can't animate it): with the last drag's hole left over, every icon
  between the two snapped a slot over and slid back ("it just snaps to n+1"; only a second drag shows it,
  test with two in a row).
- From the launcher: a result row (SearchResultList; the user's launcher shows no grid: search.showFavorites
  is off, results only once typing), an All apps tile, or a favorite dragged out of the grid, past
  search.pins.dragThreshold, is carried (SearchMode.carryApp -> Activity.appDrag, in screen coordinates:
  the bar's window starts at the screen's top and the press keeps the pointer there even past its bottom
  edge). The bar's window ends ABOVE the dock (the dock's reserved space shrinks it: 849 of 960 px), so
  the carried icon is drawn by the dock (its window is full height, above the bar's), growing to the
  dock's icon size over it. Grabbed off the icon (a row's name), it glides in centred under the pointer
  (carriedIcon.gx / gy, over dock.appear.duration) instead of trailing at the row's left; the hole uses
  that same offset. The dock opens a hole while it's within drag.removeDistance above the glass;
  let go there (Activity.appDropped) = Sys.Dock.pin(key, hole).
  The glass, its blur (glassRect) and the separator glide with the icons (dock.glassX / glassW /
  shownSepX, the drag.glide spring while `glide`): bound to the layout they snapped wide when a hole
  opened ("the icons grow smoothly but the dock doesn't"). The glide is turned on before extKey opens
  the hole (glideTimer), not in the same change.
  Landing (review, 2026-12-02): let go over the dock, the app's tile (new, or the one hidden in the hole)
  starts where the carried icon was, full size (no grow-in), and glides to its slot (dock.landKey /
  landAt; landJump turns the glide off for that first jump, else an existing tile slid hole -> drop
  point -> slot). A cancelled carry glides the hole closed. A launcher row / tile destroyed mid-carry
  (the results changing) clears Activity.appDrag. A drop's hole is turned into Sys.Dock's index by
  _orderAt (tiles still shrinking out are laid out but no longer in its order). Icons' width glides with
  x / y on a drop (it jumped from the dragged size to the slot's).
- Testing drags: `import QtTest` + `TestCase { id: tc; when: false }` in a copy's Tester gives real mouse
  events (tc.mousePress / mouseMove(item, x, y, -1, Qt.LeftButton) / mouseRelease) through the windows'
  normal delivery. Move relative to an item that doesn't move (the dock, the view), not the dragged tile:
  coordinates relative to a moving item compound. grabToImage is asynchronous: release in a later step.
- Hiding: dock.hideInFullscreen (Sys.Niri.fullscreen, which now also runs for the dock) or dock.autohide;
  slides down at full opacity (like the bar slides up); dock.reveal.edge px at the bottom bring it back
  after showDelay. autohide reserves nothing (exclusiveZone 0), like macOS.
  dock.autohideShowsOnEmpty (2026-12-07, tried in the user's config and turned back off the same day; default off):
  with autohide, the dock stays up while the active workspace has no windows (Sys.Niri.workspaces); a
  window opening while the pointer is on the dock (launched from it) keeps it up until the pointer leaves.
- Its window is separate from topBar (bottom anchored, its own blur regions: Frost / Glass are topBar's
  coordinates, so the dock doesn't use Frost). A press on the dock closes the bar's dropdowns
  (Activity.closeAll); a dropdown opening closes the dock's menu. Both are Overlay: the dock window
  (mapped later) is above topBar's click-outside catcher.
- Tested in a scratch copy (Sys.Dock's actions stubbed: scratch-copy.py) driving dock.px / mag,
  Sys.Dock._launching, openMenu, startDrag / moveDrag and Sys.Niri.fullscreen with frame grabs of `dock`.
  Real hover, drags and drops need a real pointer.

### The glass, per surface (2026-12-02)
The user: each surface matches macOS's own version of it ("quicksettings is compared with quicksettings
and the panels with their respective panels"), not the dock. Measured on Apple's support images
(support.apple.com/guide/mac-help, macOS 27: Control Center, Spotlight; en-us/101613, Tahoe: the battery
menu), light mode, over plain wallpaper:
- Menus (the dropdowns, the dock's menu, notification cards and chips: panel.blur.opacity, glass.rim): a
  white veil of ~0.73 in light mode -> ours 0.72 of the dark glass (it was 0.62). The edge is the same all
  round: a thin light line inside, a thin dark line just outside (glass.rim top / side / bottom 0.2,
  outer 0.3); the light top / bottom + dark sides it had came from Tahoe's Spotlight and read wrong on
  menus.
- Spotlight (the field and the card: search.rim; IslandMode.rimLook, latched by Island while the edge
  fades out) has its own since 2026-12-02 (the user: "why is there a black outline under spotlight and
  the result panel"): it shared the menus' look, whose dark outer ring drew a black line under the
  field and the card. Re-measured on Apple's Spotlight render: a light line along the top and bottom
  (~0.2), a faint dark hairline just inside the sides (half a point, ~40 levels), nothing outside (outer 0).
  On niri's glass (2026-12-03) the sides went light (search.rim.side white 0.12, bottom 0.35): the
  hairline read as a dark outline next to Apple's.
- Control Center (quickSettings.cc.opacity, quickSettings.cc.rim): much clearer than the menus: its pieces
  dim the wallpaper by ~0.1 in light mode -> ours 0.4 (dark mode needs more for white text; no dark
  reference found). Edge: a bright top line (~0.33 over 1 pt) with a glow under it fading over ~4 pt
  (rim.glow 0.15), a softer bottom line (0.3), faint light sides (0.12) and a faint dark outer line (0.2).
- GlassRim draws all of these from a `look` (glass.rim, quickSettings.cc.rim, dock.rim): inner ring with
  top / side / bottom, outer ring (outer, outerColor), top glow (glow, glowReach).
- niri's blur is global: every frosted surface gets the same. Since 2026-12-02 (the user: "a blur more
  similar to liquid glass or the old tinted glass"): passes 3, offset 2.5 (~20 px across, between the
  2 / 2 asked for on 2026-11-25 as "more see through" and niri's 3 / 3, "too blurry"), saturation 1.2.

### The stuck blur is niri's (2026-12-02, fixed in the user's niri fork)
The user: a blur left on screen after closing a panel ("it happens consistently when I double click an
icon ... almost every 6 times"). Found:
- The shell is right: `qs ipc call glass dump` showed it sending nothing while the blur stayed, and a
  WAYLAND_DEBUG log of the live shell showed the region removed and 357 commits after it.
- Reproduced in a scratch copy measured by screencopy (Quickshell's ScreencopyView: no clipboard,
  unlike niri's screenshot action): a sharp checkerboard on the Top layer under the dropdowns, its
  sharpness (luminance std dev) before opening and after closing; stuck = blurred = lower. It sticks
  (~3-5 %) when what's behind redraws at the wrong moment around the close (the checkerboard inverting
  once at +16 ms and once later: what a window losing / getting back the keyboard does); a backdrop
  redrawing continuously never sticks. Both niri blur modes stick (xray too: the user saw it).
- Ruled out first: Smithay's damage tracker walking framebuffer effects front to back (fixed in
  Smithay 6054b787, in niri's main branch: the user moved to the yalter/niri-git COPR, niri
  0.0.git.3119.0e0d706c, and the bench still stuck 2 in 60); direct scanout and the cursor plane
  (both turned off in niri's debug block: still stuck); and niri not drawing (with the cursor plane off
  the pointer passed over the stuck blur and it stayed whole: niri was still rendering it). A nested
  niri never stuck (0 in 60): a timing problem of the real output.
- Cause (found 2026-12-02, in niri's src/handlers/background_effect.rs): niri sets the surface's
  `pending_dirty` flag when the set_blur_region request ARRIVES, but re-reads the region in a
  post-commit hook that Smithay runs once per APPLIED transaction. A commit made just before the
  request and still queued (waiting on a dmabuf: what's behind redrawing at that moment) is applied
  first, takes the flag and caches the old region; the commit that carries the new region (none) then
  finds no flag, and the old blur stays until the next blur change ("opening any dropdown clears it").
- Fix: the hook compares the region each commit actually applies with the one it cached, and re-reads it
  when they differ (compared in place, allocating only on a change: the hook runs on every commit of
  every surface that ever set a region, each frame of an animation). Bench on the fork: 0 in 120 (the
  package: 2 in 60, 1 in 120 with the shorter dock window); the user confirmed it by hand. It lives in the user's niri fork, github.com/NiteChill/niri, branch `custom` (the
  default; `main` mirrors upstream; FORK.md lists the changes, each a commit rebased onto upstream),
  cloned in ~/Programming/Personal/niri (remotes: origin = the fork, upstream = niri-wm/niri). Other niri
  customizations go there too, one commit each, before the fork's own commit (FORK.md + niri-update).
  `niri-update` (in the fork's root, linked from ~/.local/bin; FORK.md explains installing and updating) fetches upstream, rebases,
  pushes the fork, builds and installs to /usr/local/bin/niri, which the session runs instead of the
  package's /usr/bin/niri (niri.service runs `niri` through PATH; /usr/local/bin comes first); the
  package stays for niri-session, the service and the login entry. When upstream contains every
  change, it deletes /usr/local/bin/niri; a rebase conflict installs nothing; an unchanged HEAD (niri
  --version names its commit) builds nothing. Built with --locked (upstream's Cargo.lock) and not
  stripped: niri's line tables give readable crash backtraces and cost disk only. Back to the package:
  `sudo rm /usr/local/bin/niri`. Not reported upstream: niri forbids LLM-written issues and code, so
  only the user can report it, in their own words; never file or draft it for them.
- tools/blur-bench.py (+ tools/blur-bench/Tester.qml) is that bench, kept in the repo (the scratchpad is
  wiped at logout): `python3 tools/blur-bench.py [cycles]` prints "stale N of M". Run it before and after
  any blur change; at ~3-5 % a difference needs 60+ cycles per side. Its capture box follows the screen
  (measured from its right edge, scaled by the captures' size), and it runs in whatever session
  WAYLAND_DISPLAY / NIRI_SOCKET point at (a nested niri too).
- Removed, since they changed nothing (2/60 vs 3/60): the 1 px region in the notch (frostRegion is
  empty now; an empty region reaches niri as NULL = no blur), and the extra frames after each change
  (BlurKick). Kept: Frost follows a Scale (scaleBy / scaleOrigin, radius too), so the dropdown card,
  Control Center's pieces and the dock's menu are blurred from the start of their pop instead of once
  whole ("drawn way too late").
- The dock's window was made only as tall as the dock needed (bench: 1 in 120 vs 2 in 60, rarer at
  best: the cause was niri's, above); reverted the same day: resizing it broke drags and flashed the
  icons (see "The dock").
- bar.search.show is off by default (the user: for the Settings app to offer).

### Liquid glass in the niri fork (2026-12-03)
The user: "maybe extending is the best way" (niri, not the protocol); then the dock and Spotlight are
fine-tuned against Apple's look. niri draws a surface's blur region as glass when a layer rule says
`background-effect { glass true }` (the user's overlay rule does); settings in niri's `blur { glass {
thickness bezel ior dispersion specular light-angle frost frost-large } }`, FORK.md. The shell changes
nothing: niri recovers each rounded rect from the region's 1 px rows (Quickshell sends rounded Regions as
stairs: the dock's "blurry outline" was those stairs blurred).
- First version (committed to `custom` and installed the same day; the second replaced it there, folded into the same commit, installed 2026-12-03): an edge band pulled outward plus a
  wide white rim. The user: "it just looks like frutiger aero ... the shader has to bend the content
  behind and refract the color on the edge ... that bubble like feel".
- Second version, from the references: Apple's WWDC25 "Meet Liquid Glass" (session 219: glass "bends,
  shapes, and concentrates light"; bigger elements get "more pronounced lensing and refraction effects,
  and a softer scattering of light"; highlights "respond to geometry"); kube.io's Liquid Glass study
  (a convex squircle bezel h = (1 - (1 - x)^4)^(1/4), Snell's law at IOR 1.5, rim light from the normal
  against a light direction); Apple's apple.com Spotlight / Siri renders (the large panels: heavily
  blurred, colours stretched along the rim, a thin light line over a slightly darker band, no gloss).
  The shader traces each pixel's ray through the slab (it lands inward: content wraps round the edge),
  six wavelengths for the fringes, Fresnel (less through at the rim), light on the rim only (a reflected
  "glint" made a gloss arc ~10 px inside the corner: the Aero look). Physical thickness had to be 40 for
  the bending to show (16: ~2 px, invisible). Size scaling in niri: thickness / bezel x sqrt(short side /
  100), frost from `frost` to `frost-large` between 60 and 240 px.
- Tested in a nested niri (`niri -c <kdl>` from target/release, run with vblank_mode=0 or it hangs in
  eglSwapBuffers while its window isn't visible; then `WAYLAND_DISPLAY=wayland-N qs -p <copy>`; niri
  reloads the .kdl live, but the shader is compiled in: rebuild + restart for shader edits) over a sharp
  grid and Apple's Spotlight render as wallpapers, captured with ScreencopyView, zoomed side by side with
  Apple's at the same points. CPU in the nested niri: the same as the blur (+2 %, noise).
- Shell side tuned on top of it (2026-12-03, the user: "tune the element themselves and their opacity etc
  to align with the screen I sent you"; their reference: Apple's macOS 27 MacBook Pro hero, Spotlight's
  "Search or Ask" + the Dock over the ribbon wallpaper, measured at 0.791 px / pt, our copy in a nested
  niri over that same wallpaper). The Dock IS Liquid Glass, and not clear: inside = 0.62 x outside + 57
  on every channel (fitted over its whole length), a veil of 0.38 toward #9396ab (dock.glass.color /
  opacity; it was 0.03 of the dark surface: "clear" came from the iMac's flat wallpaper). Then toned down
  (2026-12-03, the user: "a bit too whiteish. it almost feels a bit blue ... make it blend more"): 0.3
  toward #8e8f96 (nearly neutral): a dark wallpaper (75) reads 95 through it instead of 106. Its edge: a
  line all round, ~+40 levels top and bottom, ~+15 on the ends, a short glow under the top (dock.rim
  0.3 / 0.3 / 0.2, glow 0.12 over 2). Spotlight's field: solid to ~0.25 of its height, 0.74 at 0.48,
  0.32 at 0.73, then a floor of ~0.17 to the edge (search.field.fade), a light line at its bottom and
  no dark side hairline (search.rim side white 0.12, bottom 0.35). Ours after: within 2-3 levels of the
  fit. Apple's ends lensed more (a wider bright wrap, ~a third of the field's height): niri's defaults
  went from bezel 16 / thickness 40 to 24 / 56 (compared over a grid at 16, 24, 32: 32's fringes got loud
  on the dock's ends), in the fork's Liquid glass commit. The shader reads only the texture frost needs when it's
  fully 0 or 1 (the large panels: half the reads; output identical to the pixel); installed
  v26.04-349-gc05a68cb; the rim / fourth-root round (below) is v26.04-350-gbf506e86, the `tint` one v26.04-352-g27a95825.
- Second tuning against a reference with its wallpaper (2026-12-03, the user: "find a dock screenshot
  that's on a background and then find this background without the dock ... the distortion around the
  edge is maybe not dramatic enough"): apple.com/macos/'s Siri render (the Dock over macOS 27's Golden
  Gate wallpaper, 0.82 px / pt) and its design close-up (a Liquid Glass toolbar 148 px tall over the same
  ribbons), with the native wallpaper (9to5mac's 4480 x 3088 Gold-Gate-wallpaper.png) registered onto the
  render by ECC (correlation 0.988) and drawn by a Tester in a nested niri in Apple's point space. Found:
  the bending matched Apple's at 148 px (the ribbon behind the toolbar's end folds into the same loop),
  but niri's Fresnel term drew a dark ring ~5 px wide inside every glass edge (-50 levels) where Apple has
  a bright line, hiding the bend. The fork's shader now draws a thin rim line (the outer device pixel,
  0.68 and 0.21 over the next two), Fresnel dims only a trace, the light is straight above (light-angle
  0), specular 0.21 (the faintest rim of any surface: each surface's GlassRim adds the rest), and size
  scales by the fourth root (a 70 px Dock gets 0.91 of the 100 px lens instead of 0.84; bezel 26 /
  thickness 62 keep the 148 px match). The Dock's top edge, row by row against the bare wallpaper: Apple
  -15 / +36 / +35 over the veil, ours -8 -8 / +35 / +31 (dock.rim width 2, top / bottom 0.15, side 0.06,
  outer 0.08, glow 0). niri's light shows only through a surface's see-through part, so the menus'
  (glass.rim), Control Center's and Spotlight's rims were each lowered until their edges, captured over
  flat grey, read as before within 1-4 levels (minus the dark ring). More frost was tried (0.5: the
  ribbon 13 px wide at a third of its contrast inside the Dock, Apple's 6 px at half): frost stays 0.25.
  These shell values assume that niri: with an older one the edges read dimmer.
- The curved band's width (2026-12-04, the user, from iOS: a box sliding under the glass first doesn't
  show at the edge, then appears a little way in and grows; ours appeared too far in, "the max gap is
  thinner" on iOS). Each pixel of the bezel shows content its ray lands on further in, so content
  entering from the edge first shows where (distance in + inward shift) is smallest. At the defaults
  (bezel 26 / thickness 62) that was 13.5 px in on the 70 px Dock; bezel 12 / thickness 48 (set in the
  user's ~/.config/niri/config.kdl `blur { glass { } }`, live, the fork's defaults untouched) makes it
  7.8 px (computed with the shader's own profile; 40 / 10: 6.5; 62 / 8: 6.0).
- niri joins blur rows that touch into one glass shape (shapes_from_rects), and its glass draws that
  shape, not ours: two frosted surfaces must never touch. The Spotlight card's region was clipped at
  the field's bottom edge, so going back in it touched the field's and the two became one slab as wide
  as the field, its bottom rising (2026-12-03, "it just becomes the size of the input and slides up").
  Its glass now stops search.panel.glassGap (2) under the field (SearchCard's glassClip): logged per
  frame, 1-2 px apart after Glass's rounding.

### Two blurs: the menus' and quick settings' Liquid Glass (2026-12-04)
The user, with two macOS 27 screenshots over the Golden Gate wallpaper (a dark Notes menu, Spotlight):
"make the panels blur the exact same and the spotlight the exact same ... they all need to have the same
blur except quick settings which uses liquid glass".
- niri chooses glass or plain blur per layer surface (a layer rule on its namespace); ext-background-effect
  has no per-region flag. So quick settings moved to a window of its own, glassWindow ("quickshell-glass",
  shell.qml), and the user's ~/.config/niri/config.kdl has: overlay layer = plain blur, `match
  namespace="^quickshell-(glass|dock)$"` = glass true. Frost.liquid (an ancestor with liquidGlass: true)
  routes a rectangle to Glass.liquidRects. topBar drops the keyboard while quick settings is open
  (glassWindow takes it), and takes it back to hold a closing key (keyHeld). The user confirmed the keyboard
  navigation works there (2026-12-04). The dock window (its glass,
  its name label, its menu) stays Liquid Glass. tools/scratch-copy.py finds topBar's end at glassWindow's
  comment and turns off the keyboard of every window.
- The menus, against Apple's dark Notes menu over Notes' yellow selected row (the row's colour and the
  sidebar's read beside the menu): inside = 0.38 x behind + 56 (brightness), the yellow's edges spread over
  26 pt (10-90 %, a Gaussian of ~10 pt). Ours were 0.26 x behind + 28 and 33 pt. Now niri's blur offset
  2.0 (was 2.5; the user's config.kdl), panel.blur.opacity 0.62 (was 0.72), colors.glass.surface #5b5b5d
  (was #262628), card #616163 (was #2c2c2e): 0.376 x behind + 56.3, 26.4 pt (measured in a nested niri at
  the user's 1.25 scale: niri's blur is in device pixels). Apple keeps more colour (its vibrancy: the
  yellow reads 163 / 124 / 43 through it, ours 153 / 125 / 61); a stronger blur saturation (1.5, 1.6) moved
  it 3 levels, the veil dominates: left at 1.2. Over a light wallpaper the menus get light and their grey
  secondary text faint (Apple's text vibrancy can't be copied by a colour).
- Spotlight, against the screenshot: its wallpaper is the dynamic Golden Gate at 9:15 AM, lit (and its
  ribbons placed: edge correlation 0.64, a 40 px shift) unlike both files, so no clean background; each
  piece measured as inside / the screen beside its right end, row by row, ours as inside / the known
  wallpaper behind. The field: 0.08 of the screen near its top rising evenly to ~0.5 at 90 % (dark glass
  that never clears; the apple.com render's "clearing to nearly nothing" was wrong): search.field.fade
  [0, 0.15, 0.3, 0.5, 0.7, 0.9, 1] -> [0.95, 0.92, 0.85, 0.75, 0.64, 0.51, 0.45]; ours within 0.01-0.03.
  The card: ~0.62 over its top 40 % (the apps), 0.81-0.85 in the middle, 0.90-0.94 at the bottom,
  neutral, no light veil: search.panel.tint (stops, replacing tintTop / Middle / MiddleAt / Bottom)
  [0, 0.36, 0.46, 0.7, 0.85, 1] -> [0.39, 0.36, 0.17, 0.16, 0.1, 0.05], search.panel.lift 0 (0.06 made it
  lighter than the screen in its lower half). Ours after: 0.61-0.64 / 0.84-0.85 / 0.89-0.94.
- Second round (the same day, the user: "make the things that don't match match"):
  - Vibrancy: Apple's menu = 0.38 x (behind saturated 1.5x) + 56 (the three channels agree, 1.48-1.6).
    niri saturates before our veil and clips (a vivid yellow's blue would be -36), so the fork got a
    background-effect `tint` (FORK.md, in its Liquid glass commit): 0.3 of #5a5a5c mixed in before the
    saturation, the shell drawing the rest (panel.blur.opacity 0.46 of #5a5a5c; card #606062). The bar
    window's rule (`match namespace="^quickshell-bar$"`: saturation 1.5, tint "#5a5a5c4d") goes into the
    user's config.kdl (installed 2026-12-04, v26.04-352; an older niri rejects `tint`; saturation alone on
    it would saturate the whole screen while no menu is open). Measured: 162 / 124 / 44 over the yellow
    (Apple 163 / 124 / 43), 0.380 x behind + 55.9. A `tint` rule acts only where the surface is blurred
    (an empty region tinted the whole screen in the first build: caught on the plain wallpaper, 203 -> 172).
    The uniform is `backdrop_tint` (Smithay's shader template declares `tint` for its debug overlay: the
    clash failed the whole program silently, read niri's log after a shader change).
  - Secondary text: Apple's dimmed text is white at a fixed 0.29 over any background (its tertiary
    label), its secondary 0.6: colors.glass.secondary #99ebebf5 (#aarrggbb), readable over a light screen.
  - Spotlight now has its own blur-only window under the bar (spotlightWindow, "quickshell-spotlight",
    Frost.blurGroup "spotlight" on the field's Island Frost and the card's), neutral (saturation 1.0),
    so the menus' vibrancy doesn't reach it; its numbers held (field 0.05 -> 0.47, card 0.61 / 0.84 /
    0.92). The dock's name label and menu are blurred by menusWindow ("quickshell-menus", blur-only,
    under the dock's window, ignoring reserved space: the bar's window ends above the dock, so its regions
    there were cut off; the review caught it), with the bar's rule (`^quickshell-(bar|menus)$`); the
    dock's window keeps only the dock's Liquid Glass.
- Window corners: Apple's light window fitted at 30.5 px = 20 pt (1.53 px / pt, within 0.8 px; the dark
  window's edge runs into its shadow, 22-23): niri's geometry-corner-radius 16 -> 20 in settings.kdl (the
  Settings app's file, which wins over config.kdl's 26); the screen corners follow (20 + gaps 12).

### Notifications
- From the island (2026-11-30, notifications.position "center", the user: "make the notification pop from
  the middle too"; macOS 27 shows notifications "at the top center"): banners centred under the bar, each
  born at the notch's middle at notifications.birthScale (the notch hides it: it's drawn above the
  cards), springing down to its place on the island's grow spring; newest on top, the others spring
  down; a timed-out one goes back up. Its Frost waits until it's full size (the blur can't follow a
  scale). The history stays under the clock (macOS' Notification Center: unchanged there).
  "right" = the macOS look of 2026-11-23 ("come from the right and be dismissed right too"): banners at
  the top right under the bar (notifications.margin), sliding in from the right edge and out to it.
  Swipes (2026-11-24, the user's rule): right (drag, or scroll sideways) DELETES it, out of the history
  too; up (a banner only: drag, or scroll up) only takes it off the screen, kept in the history. The drag
  locks to the way it starts (notifications.swipe.lock). A timed-out banner slides right but is kept.
  Two fingers on a touchpad (2026-11-24, "the same way, in history and pop-up") move the card like a
  drag: pixel deltas follow the content's direction, ScrollEnd (or notifications.swipe.scrollEnd ms of
  quiet) decides like a drag release; momentum events are ignored. A mouse wheel's notch (angle delta
  only) sends it at once (swipe.wheel). Two WheelHandlers: Horizontal always, Vertical only on banners
  (in the center up / down scrolls the list); the old single handler was Horizontal, so up never fired.
  AND a WheelHandler takes only mice by default: without `acceptedDevices: PointerDevice.Mouse |
  PointerDevice.TouchPad` the user's touchpad (device type 4) never reached it ("I'm swiping and it doesn't
  do anything", found with a log while they swiped). Every WheelHandler sets it; a touchpad sends many
  small steps, so anything stepping (the calendar's months) adds up angleDelta and steps per 120.
  Throws (2026-11-24, "it doesn't feel like you threw it but it stayed"): a drag or two-finger swipe is
  judged where it would land, not where it was let go: NotificationCard.track() keeps a running speed
  (each move weighs exp(-dt / (swipe.velocityWindow / 3)), so a pull back at the end shows in a few
  events), release() goes when position + speed * swipe.projection passes swipe.distance, unless it's
  moving back faster than swipe.backSpeed; a pointer resting longer than the window before letting go
  throws nothing. A touchpad ends on ScrollEnd (holding still waits for it); the quiet timer
  (swipe.scrollEnd) is only for scrolling without phases. Tested with timed fake events: a 32 px flick
  at ~450 px/s deletes, a slow 20 px push and a throw pulled back stay, fast-then-held stays.
  Smoothness (2026-11-24, "jittery", "doesn't keep the velocity", measured per frame in a test copy): the
  input sets a target (_toX / _toY) and a FrameAnimation chases it (swipe.follow, 25 ms): moved on each
  touchpad event it stepped (events don't fall on frames): now ~5.5 px every frame. The exit starts at
  the throw's speed: a cubic Bezier (0,0) (1/3, m/3) (2/3, 1) (1,1), duration 3 * distance / speed held
  in [swipe.minLeave, leaveDuration], m = speed * duration / distance (unthrown m = 3 = OutCubic); a
  fixed OutCubic took a 360 px/s throw to 3600 px/s at once, now 360 -> 386 -> rising; a 1250 px/s
  flick leaves at 1250. An open card stays open while swiped (_keepOpen): sliding out from under a still
  pointer collapsed it mid-swipe.
  The stack routes two-finger swipes (2026-11-24, found with a log of the user's real swipes: cards froze
  mid-swipe, half transparent, and a hard swipe slid off screen but was never deleted): two fingers
  don't move the pointer, so a card sliding away left it behind, and the rest of the swipe, its end
  (ScrollEnd, no movement) included, went to whatever was under it; a Horizontal WheelHandler never gets
  the end either. Now NotificationStack's two WheelHandlers pick the card under the pointer when a swipe
  starts (cardAt) and send it every event (NotificationCard.scrollEvent) until it's done; the card has
  none of its own. In the history the list (a Flickable) takes scroll events before the stack, so it
  has its own pair inside it (on its contentItem, ahead of it): sideways always, vertical only while a
  card is being swiped (else up / down is the list's). Checked with a log of the user's swipes. A swipe whose end never comes is judged after swipe.lostEnd ms (no throw). Made-up
  events never showed this: test input paths with the user's real events (a log) when it's input.
  Hover opens a card only on real pointer moves (Inbox.pointerMoves, bumped by the stack's MovedHover):
  cards gliding up under a still pointer after a dismissal opened and closed as they passed ("they
  jitter a bit when going up"); the glide itself measured smooth per frame. The card: app icon at the left (a soft glyph
  tile without one; urgent = a red tile and a red title, not a red card), bold title with a relative age
  at the right ("now", "5m ago", notifications.age.*), grey message, picture at the right, hairline edge
  (notifications.edge*) + shadow. The center's header: two chips in the cards' color ("Notifications",
  Clear all), not the black pill ("it feels weird just being full black"); the dark theme's surfaces
  were lightened (#262628 / #2c2c2e) and the dropdowns got a hairline edge (panel.edge*).
- The center pops out of the clock (2026-12-01, "a similar animation than the quick settings for the clock
  panel"): each piece (the two header chips, the empty text, each row: its NEW / OLD chip and its card)
  has a widgets/PopIn (notifications.center.pop.*: from 0.3 around the clock's point, the island's grow
  spring, stagger by distance) and is drawn back in on closing; the calendar's card pops out of the same
  clock (Dropdown). PopIn measures the point a frame after it starts and again on every step: the center
  is placed under the calendar's card only once that card appears (measured at once: 1800 px, 200 ms
  delays). Rows made while the center is still appearing pop too; their blur waits until they're whole
  (NotificationCard.blurBlocked, Chip.popValue). CcModule uses the same PopIn (it had its own copy
  until 2026-12-02; PopIn.sourceIn takes its point in the parent's coordinates).
- The center lives under the clock (2026-11-23): Activity.center = the calendar dropdown being open;
  NotificationStack hangs the center under the calendar's card (`under`, its width, right-aligned), the
  banners still drop in under the notch. A dot after the clock while some are new (bar.clock.unseenDot).
  IPC "notifications" (and "time") open the calendar; "screenshots" opens the shelf.
- A card's height follows its content through an eased `shownHeight` (notifications.hoverDuration), so
  hover opening (the whole message, the buttons) grows and shrinks smoothly; its text is clipped to the
  card meanwhile.
- The history's NEW / OLD chips (2026-11-24, "everything animated"): not ListView sections (they can't
  animate: the chip vanished, everything jumped). Each center row is an Item drawing a chip above its card
  when it's the first of its section (`headed`, from the neighbours' section, guarded for the stale
  index of a row being removed). A headed card leaving with others in its section keeps the chip still
  while it folds under it; once removed, the next row is headed at the very same spot (removeDisplaced
  is empty: nothing moves on a removal, the fold already did it). The section's last card folds the chip
  with it (chipShown = card.fold). Clear all cascades: the cards on screen sweep() out right
  notifications.center.clearStagger apart, the chips fade (clearFade, always animated), then Inbox.clearAll.
- Leaving cards play their own exit (2026-11-23: "the history doesn't animate well when something is
  deleted, it just snaps up"; the ListView's remove / removeDisplaced transitions never ran): a banner
  whose time is up gets `leaving` in Inbox.banners, a swipe or the × call NotificationCard.away: it slides
  out right from where it is (mid-swipe included), then `fold`s its height to minus the list's gap so the
  cards below glide up, then Inbox._dropBanner (off the screen) or Inbox.dismiss (gone). Every row of
  both models has the `leaving` role (the card requires it).
- Hovering the cards pauses their time (Inbox.hovered, from the stack's HoverHandler). The stack item
  must be as tall as the cards (height = banners.contentHeight): a HoverHandler only feels the pointer
  inside its own item, and the stack had no height, so nothing ever paused and cards vanished under the
  pointer (2026-11-24).
- Banner timing (Inbox._elapse): the time since the last tick is charged to the cards already there
  BEFORE a new one is added. Charged to the new card too, it was hours after a quiet spell, so every
  notification expired the moment it came and went straight to the center (2026-11-23; tests never saw it:
  a test shell is always freshly started; to test, set Inbox._tickedAt an hour back).
- The shell is the notification server (Sys.Notifications' NotificationServer -> notified -> Inbox). Each notification
  becomes a plain row in Inbox.model (newest first) and, unless Focus is on (critical ones still drop in,
  dndAllowsCritical) or it's low urgency (showLowUrgency), a banner: it drops in from above the screen's
  edge (ListView add transition from `above`) and settles under the notch; the others spring down
  (displaced); after its time it slides back up (Inbox keeps it). notifications.maxVisible at once.
  Hovering the cards pauses every banner's time (Inbox.hovered); leaving gives each at least
  island.leaveDelay. Drag / scroll a card up: a banner leaves the screen, a center card is dismissed.
- The center (Activity.center; a click on the clock or `toggle calendar`): the banners go,
  a black pill ("Notifications", Clear all, the count, a dot while new), then NEW (time > lastSeen) and
  OLD chips over the cards; it scrolls. Closing it marks everything seen (lastSeen = now). Escape closes it.
- Saved across reboots (the user asked): notifications.json, plain values; a picture that came as data
  (not a file) is dropped when saved. Live notification objects are kept by uid while the app has them
  (actions, the window that sent it); after a restart, a click brings up the app by its name / entry.
  An app closing its notification (CloseRequested) removes it; one updating it updates the card.
- Screenshots (niri's "Screenshot captured", screenshot.summaries): Sys.Shelf.findScreenshot finds the file;
  the latest screenshot card still in the history gets it on top of its pile (the card comes back on top,
  banner again), else a new card. The user: "bring up the latest unclosed screenshot notification and add
  the current image to it in a pile". Clicking it opens the screenshots picker. niri's own notification is
  closed at once (the card holds the file).
- Clicking a notification (2026-11-17, "bring you to the page who issued them"): Sys.Notifications.openNotification:
  its default action if any; a system sender without one (notifications.open.systemApps: normalized app
  name -> Settings page) opens the Settings app there; else the sender's window comes to the front (niri
  windows JSON + focus-window): the window of the sender's process or one of its parents (sender-pid hint,
  /proc chain read synchronously at arrival in Sys.Notifications._noteSender, since notify-send is gone by the click:
  Claude Code's notify-send -> bash -> claude -> zed = Zed's window), else a window whose app id matches
  the desktop entry / app name / entry's StartupWMClass (most recently focused); no window and no default
  action: the app is started (DesktopEntry.execute, exact desktop id or name only). Tested 2026-11-17 in a
  scratch copy with the real window list. A test of openNotification must stub DesktopEntry.execute too
  (it started a real Files window once).

### Shape (the notch, the dropdowns, the cards)
- Screen corners: niri only rounds windows (`geometry-corner-radius`), so the shell paints the screen's corners
  (`ScreenCorners.qml`, Overlay layer, empty input mask, reserves no space), smoothed like the notch's
  (screenCorners.smoothing; the corner maths, Config.cornerParams / cornerSvg, is shared with Island).
  Matched to a Mac (2026-12-01): niri's geometry-corner-radius 26 (macOS Tahoe's windows with a
  toolbar; Apple publishes no number, it's the commonly cited one). Then the user's rule: "if the window
  has a certain radius, add the padding to it to get the screen radius": screenCorners.radius = window
  radius + niri's layout gaps, concentric. Then "less radius, like half" (13), then "a little larger, like
  1.25 times": windows 16, screen 16 + 12 = 28. Since the review the same day the rule is live, not
  copied by hand: Sys.Niri.screenCornerRadius reads geometry-corner-radius (a window-rule without match) and
  `gaps` (layout) from screenCorners.niriFiles (config.kdl, then settings.kdl: the Settings app's,
  included last, so it wins), watched; screenCorners.matchWindows off or nothing found =
  screenCorners.radius. Sys.Niri.screenCorner = the shape (it was Config.screenCorner). Smoothing 0.6 keeps
  it concentric within 0.3 px (the gap's narrowest point 11.7 instead of 12, computed), so it stays.
- Drawn as an SVG path (`Island.shapePath`) in a `Shape` with the CurveRenderer: Figma-style corner smoothing
  (`island.cornerSmoothing`); smoothing gives way when space is short, so the resting pill keeps half circles.
  Smoothing 0 (and not attached) = a plain `Rectangle` instead (`Island.plain`): measured 14.8 % vs 18.6 % of
  a core while the island springs nonstop, same at rest. For older laptops.
- The notch's corners follow its size like a MacBook's notch (2026-11-24, the user: "mimic the official
  notch from Apple"): `attached` is corners.notch (10, small, not a pill) up to a one-line pop-up's
  height, growing to corners.attached by corners.notchOpenAt (60) (Config.corner), so they round out as
  it springs open. Badges and the music's cover are concentric with it (rounded squares, not circles).
- Corners: one size per role, `corners.*` (2026-11-23: the four corner styles island.shape / shapes were
  removed, "this makes the code clearer"). Since 2026-11-30 one radius for every surface, the user: "follow
  the same border radius for all elements": the notch (corners.island), the dropdowns, the cards, the
  search card (corners.menu) are all 28 (Apple's Mac island measured), never more than half the height,
  so small things are pills. Before: the open notch 32 (18 was tried: "nahhh more border radius");
  dropdowns and cards 18. Before that, 4 hand-tuned styles (square / soft / round / full)
  each gave
  a corner per role: `island`, `attached`, `flare`, `pill` (buttons, slider, search field, the center's
  pill, bar highlights; 100 = always a pill), `row` (list/search highlights), `menu` (the dropdowns'
  card and the notification cards, 2026-11-23), `tile` (launcher tiles, pictures), `small` (keycaps, and
  the floor below). Code reads `Config.corner(role, size)` = the style's value,
  at most half the size. Never add a per-widget radius setting: pick a role. Intent: square = small but never
  0; soft = a bit more, the resting island's ends slightly squared; round = resting island a pill, panels
  not fully round; full = pills everywhere.
  Things hugging the island's edge are concentric with it instead: `Config.inner(outer, inset, size)` =
  outer corner minus the gap, never below `small`, at most half the size: activity badges (Badge:
  `restCorner`, `activity.inset` by default; `outerCorner` / `inset` override it, e.g. the Wi-Fi password
  field's × badge), a card's picture. Circles by meaning stay circles (today in the calendar, battery
  ticks, the switch's knob); screen corners (screenCorners.radius) are the display's. Rejected before: a
  0-1 roundness slider (scaling every corner; in-between values couldn't all be checked).
- `island.style` (2026-11-23; default "pill" since 2026-11-26, the user: "the pill looks better"; it was
  "notch"): flat top glued to the screen edge, concave flares (the
  style's `flare` corner) joining it to the edge, bottom corners the style's `attached` corner; "pill" floats
  island.gap below the edge with `island` corners all round. The flares are drawn outside the island's
  bounds (not clickable). (It replaced island.attachToTop.)
- Content is clipped to the island's rectangle (`host`), not to the curved path.
- The shape is drawn with each edge on the nearest device pixel (`Island.drawnX/Y/Width/Height`): at 1.25
  the 3 px gap and 38 px island put both edges mid-pixel, a faint row above and below that small corners
  (Square style) made obvious. Each edge snaps on its own (not position + size), so the content stays centred.
  Layout and transitions keep the exact size. Corner smoothing and blur weren't the cause (tested).
- Every frosted surface has Apple's glass edge since 2026-12-01 (the user: "apply the one px fix for all blur
  interface"): widgets/GlassRim (glass.rim.*: a 1 px line brighter along the top and bottom, a faint dark
  hairline down the sides) on the menu card (Island.glassEdge), Control Center's pieces, the search field
  and card, the notification cards and both kinds of chips. The flat hairlines (panel.edge*,
  notifications.edge*) only with glass.rim.width 0.
- Frosted dropdowns (2026-11-25, the user asked whether blur should come back "instead of grey panels"):
  real compositor blur, not the old in-shell one. niri 26.04 implements ext-background-effect; Quickshell
  0.3's `BackgroundEffect.blurRegion: Region { item; radius }` (Quickshell.Wayland) asks for it on part of
  a window. Every frosted surface (the dropdown card, the notification cards, the history's chips, all
  "same everywhere") holds a widgets/Frost: it works out its rectangle in the window by walking up its
  parents (x / y / opacity; not `visible` of each parent: that looped, its own `visible` already includes
  them; not transforms: not bindable, so owners pass a Translate as dx / dy: a card's swipe, the history's
  drop-in), clipped to a list it scrolls in (clipTo), and registers in the Glass singleton; shell.qml keeps
  one Region per shown rectangle (an Instantiator filling frostRegion.regions). Quickshell's own `item`
  regions re-read only the item's own geometry, not its parents'. Fills are Config.frosted(color)
  (panel.blur.opacity); a frosted card has no shadow (its dark middle showed through). The notch stays solid
  black (it pretends to be the screen's notch). Cost, measured 2026-11-25 (a scratch copy, a pop-up sliding
  in every 1.5 s, 12 s, three runs each, noisy): blur off 108 / 116 / 133 CPU ticks, on 121 / 143 / 191
  (median +23 %); none at rest. Rebuilding the regions on every sub-pixel step was worse (149 vs 112 in one
  pair): Glass coalesces (15 s: 1107 Frost changes -> 706 refreshes -> 321 updates sent). The blur can't fade,
  so it's there only while presence > panel.blur.showAbove. "The blur gets stuck after a panel closes" (2026-11-26, again 2026-11-30 over a still YouTube page): the shell sent set_blur_region(nil) and kept committing (WAYLAND_DEBUG), yet niri 26.04 left the last blur on screen until something behind redrew (noctalia-dev/noctalia#4729 reports the same). That 1 px workaround was removed on 2026-12-02 (see "The stuck blur is niri's"). `qs ipc call glass dump` shows what the shell sends. The user's niri config has a `blur` block and
  an overlay layer-rule with background-effect (xray false). "Too blurry, make it more see through"
  (2026-11-25): niri's blur went from 3 passes / offset 3 to 2 / 2 (~/.config/niri/config.kdl, `niri
  validate`), the card's tint from 0.68 / 0.72 (dark / light) to 0.5 (panel.blur.opacity, one since the light theme went), then 0.62 (2026-11-26, "a bit more dim, so
  the text is more readable"). It can't be captured from here (no grim;
  never niri's screenshot action: the clipboard): preview pictures simulate it with a Gaussian blur.
- No blur in the notch (2026-11-23: island.blur was removed, "against the design"). niri-settings may still write
  island.blur / blurOpacity / attachToTop into config.jsonc: check-config.py lists them as RETIRED (a
  note, not a failure) and --rewrite drops them.

## Behaviour

### Transitions (IslandMode: the notch and the dropdown card)
- Every mode is always instantiated; the leaving and the incoming mode coexist during a switch.
- Leaving: fades/blurs over `transition.fadeOut`, shrinks toward `outScale`, loosely follows the island (`outFit`).
- Incoming: waits until the leaving one is below `transition.handoff` and the island is `fadeInStart` grown,
  then fades in over `fadeIn` (opacity first, blur clears last) with a bouncy `pop` if it's opening.
- `minScale` (the smallest incoming content looks) maps the island's growth onto minScale -> 1; it must
  not clamp (`max(fit, minScale)` held the content still, then it jumped into motion: a mid-opening pause).
- Once open, content stops scaling with the island (`fitWeight`), so a mode resizing itself (search results)
  just reveals/clips instead of shrinking its content.
- A leaving mode is frozen (2026-11-15): nothing it shows may change while it animates out (the time
  panel's seconds jumped to :00 when the per-second clock switched off, the Wi-Fi list's highlight jumped and
  the list collapsed). On `active` going false a mode freezes its data (WifiMode.networks,
  BluetoothMode.devices, MediaMode.media + position: `x = x` breaks the binding, `Qt.binding` restores it on
  open) and keeps its look; resets, menus closing, animations stopping wait for `onScreen` (IslandMode:
  active or still fading) to go false. Moving things (music bars, the low battery pulse, ripples) keep
  moving until then. New modes follow the same rule.
- Springs since 2026-11-30: island.expand 0.37 s / 0.75, fitted to Apple's Mac island growing (six
  curves from a 30 fps recording, error < 0.002: ~2 % overshoot); island.shrink 0.37 / 0.92 (no
  recording of it shrinking: an estimate, no overshoot); niri mirrors them (stiffness 288). Content:
  the old content blurs away at once, the new one stretches in blurred and is sharp in ~0.17 s (fadeIn
  200, no pop: the shape's overshoot is the bounce). Before: made a touch smoother on 2026-11-23 ("make
  all animation a bit smoother"): island.expand
  0.55 s / 0.84, shrink 0.42 / 0.88 (niri's window-open / close mirrored: stiffness 131 / 224), list
  highlight 0.42 / 0.84, fades +20-40 ms (fadeIn 300, fadeOut 280, colorFade 300, hoverFade 160).
- Closing must react on the first frame (Apple-style): fast-start curves (OutCubic, springs from rest) for
  anything leaving, never an ease-in, and `shrinkDelay` stays 0 by default. A hold or an ease-in at the start
  reads as lag.
- Closing (2026-11-19): a scripted closing bounce was built and tuned at length (a quick dip under the
  idle width, a spring out past it, the idle content fading in and scaling with it; island.exit.*), then
  removed: compared side by side, the plain spring won (Apple's island settles more than it bounces,
  closing happens on every pop-up so a flourish gets old, and it was ~250 ms slower). island.shrink stays at 0.85 (QML's SpringAnimation doesn't overshoot there): a landing overshoot was
  tried at 0.7 (3 px under in width and height) and the user found the scale-down too noticeable;
  0.75 was ~1 px, 0.65 dipped the height 7.5 px.
- Island: grow and shrink use different springs per axis; the `shrinkDelay` hold applies only within 150 ms
  of a mode switch, not to a mode resizing itself. A mode whose size follows its content (search) grows at once
  and shrinks after a short debounce (`search.shrinkDebounce`) so the island doesn't pump while typing.

### Conventions
- A key that closes a mode or hands focus back (Escape, Enter in search) must call `mode.holdKeyboard()` right
  before `requestState`/acting (`mode.close()` does both). shell.qml then keeps keyboard focus (on `keyCatcher`)
  until that key is released: niri passes keys still held at a focus change to the next window (Escape made
  fullscreen videos exit fullscreen). Only hold it when the mode really closes/switches.
- Keyboard focus of the window (shell.qml `keyboardFocus`): opened from the keyboard (launcher, IPC) =
  Exclusive; opened with the mouse = Exclusive too when `island.clickTakesKeyboard`, else OnDemand; nothing
  open = None. Notch activities and cards never take it. "From the keyboard" = `keyHeld` at the moment of
  `requestState`, or an IPC toggle.
- One thing open at a time (Activity.open): a dropdown, the center or the media controls.
- Handlers that react to a change must read the changed value itself, not a binding derived from it (it
  may not have updated yet): Dropdown.onNameChanged read `shown` and faded the card the wrong way
  (2026-11-23).
- niri's window open/close animations mirror the notch springs (`~/.config/niri/config.kdl`, `animations`
  block): window-open = `island.expand`, window-close = `island.shrink`, with stiffness = (2π / response)²,
  damping-ratio = dampingFraction. When either spring changes, update niri too (and run `niri validate`).
  The camera/travel animations stay on niri's defaults (the user tried island-style springs there).
- Battery color priority: charging (green) > battery saver (yellow) > low battery (red) > normal (white,
  colors.balanced; performance has no color since it became automatic, 2026-12-01). Computed once in `Sys.Power.battery.color` (the alerts and the bar's battery, unless bar.battery.colored is off).
- Each file starts with a short comment saying what it is. Keep it accurate when you change the file.

### System settings (2026-11-16)
- The planned desktop settings app writes the system's settings (gsettings, logind...), never the island's
  config for shared values: the island follows the system. Today: the accent (gsettings accent-color, a
  name, mapped to a color by colors.systemAccents; Config.colors.accent returns it while
  colors.followSystemAccent) and the 12 / 24-hour clock (clock-format -> Sys.Clock.hour24, used by every clock;
  time.followSystemClock; the bar's clock has bar.clock.timeFormat and timeFormat12h); not the color
  scheme (one glass look since 2026-11-25; check-config lists colors.scheme / colors.light.* as RETIRED). One `gsettings
  monitor` stream + a read at start, nothing polls. Focus (do not disturb) is GNOME's
  org.gnome.desktop.notifications show-banners (false = Focus on): Sys.Desktop.systemFocus / setSystemFocus. Fedora's default clock-format is 12h (locale default,
  not user-set): set to 24h on 2026-11-16 to keep the user's island. Test with an isolated dconf db
  (DCONF_PROFILE=<file containing `user-db:test`> for both qs and gsettings; delete ~/.config/dconf/test
  afterwards), never the user's.

### Sounds (2026-11-15)
- Only for what's worth hearing when you're not looking: notifications and alerts (Activity.sound, called
  by show() for a new notch activity, not an update in place, and by Inbox for a card that drops in). Never clicks, panels, toggles or the music controls
  (desktop clicks are silent; a skip sound would play over the music). Defaults: notification, low battery,
  charging on; headphones, Wi-Fi connected off. Quiet during Focus except low battery; one sound per
  sounds.minGap (a burst of notifications = one sound); nothing while the output is muted.
- Played by Sys.Audio.playSound(file): `pw-play --volume sounds.volume` (detached, one short process per sound).
- The sounds are our own (tools/make-sounds.py, no license questions). Retuned after studying bencho.dev
  (the user's reference for good UI sound; it synthesizes its sounds live with Web Audio, credits no source,
  free ones MIT / the rest a Pro licence, so nothing copied): pure sines, a faint octave "sparkle" on
  the last note, a soft gliding triangle body under some, every layer quiet; 0.6-0.9 s. Then made flatter
  ("it really wakes you up"): an octave lower, then 3 semitones more (notes ~260-660 Hz), low-passed ~1.1-1.4 kHz, no sparkle, 24-30 ms attacks,
  even note levels, under half the first loudness, sounds.volume 0.45. They should just exist, not startle. Soft, short, never a beep; each
  alert a recognisable motif (notification: rising fourth; low battery: falling third, mellower; charging:
  rising arpeggio; headphones: rising fifth; Wi-Fi: one high note). Tests: stub playSound in the copy (log
  instead of playing); `pw-play --volume 0 file` checks a file plays without a sound.

### Goodbye (power off / restart, 2026-11-13)
- The user didn't like the instant shutdown (it could freeze the launcher mid-close). Sys holds a logind
  *delay* lock on shutdown (`systemd-inhibit --what=shutdown --mode=delay ... cat`, stdin kept open: the lock
  dies with the shell, so a crash never delays a shutdown) and listens to `gdbus monitor --system` for
  `PrepareForShutdown (true,)`. That catches every shutdown that goes through logind (launcher, systemctl,
  power button). Activity then clears the queue and closes whatever is open and refuses any other activity; GoodbyeMode
  writes "bye bye" (iOS "hello"-style: one round stroke revealed with ShapePath `trim.end`), holds, and calls
  `Sys.Session.releaseShutdown()`. logind waits at most InhibitDelayMaxSec (5 s default): delay + duration + hold
  must stay under it; `goodbye.maxWait` releases anyway. `PrepareForShutdown (false,)` (cancelled) gives the
  island back and takes the lock again.
- The handwriting (assets/handwriting/byebye.svg) was drawn for this after Apple's "hello" (the user's
  reference): thin monoline (stroke ~1/6 of the x-height, goodbye.strokeWidth 3.5 at size 64), ~11° slant,
  round wide bowls, tall narrow ascender loops, short descenders, long low lead-ins; one stroke per word
  (a joined "byebye" read as one word). The first version (upright, fat stroke, 2.2 s) felt slow and heavy. Tested only in a scratch copy (`Sys.Session._shutdownAnnounced(true)`, lock
  command swapped for `cat`); never trigger a real shutdown to test.

## Release (2026-11-17)
v0.2.0 (2026-11-24) is the bar + notch redesign (on main since that day); v0.1.0 is the island-only
version, and the `v0.1-island` tag its last state. Release notes follow v0.1.0's shape: what's in it,
niri-settings, what you need, install (gh release create, the tag on main).
Published as https://github.com/NiteChill/niri-island (public, GPL-3.0-or-later, release v0.1.0), with
the Settings app as https://github.com/NiteChill/niri-settings. README.md is for users: what it does,
how it works with niri-settings, what it needs (Fedora / Arch packages), install (clone into
~/.config/quickshell, niri spawn + binds). Keep it true when a dependency, a panel or an IPC call
changes. THIRD-PARTY.md credits Material Symbols. Commits use GitHub's noreply address.
docs/hero.png, panels.png and shelf.png (the README's pictures) are made here since 2026-11-24:
`python3 tools/readme-images.py` (a scratch copy staged with made-up data: 9:41 on Tue 9 June, "Home" /
"Buds", a made-up song from the start (a real one leaked into a first run when the demo song was toggled
per scene), made-up notifications and shelf photos, no tray, "Files"; each scene set up only after the
previous grab is saved; composed over a generated wallpaper). The frosted surfaces are composed over the wallpaper blurred under Glass.rects (a grab can't see niri's
blur). Look at every picture for anything
private before it's committed. (2026-12-02: its search staging read the old `input` id, gone since SearchMode's
split: now `content.input`; the notifications tile is cropped from the middle, where they come from.) Remake them when the look changes. (The Settings app's own
tools/capture-island.py still stages the island-only version for its showcase: not ours.)

## Reviews (the user's way, 2026-11-17)
When asked to review something (a mode, a change, the day's work): first give it a grade out of 10 with
the reasons in a few lines (what works, what holds it back), then rewrite / fix what holds it back to raise
the grade, and end with the new grade and what changed. Not a list of suggestions left for later: do the
work that augments the grade (checks, tests, CLAUDE.md, notify as usual).

## QML gotchas (each one caused a real bug here)
- `visible` reads the *effective* visibility: every child of a hidden item reads false. Never lay out from a
  child's `visible` when the parent can be hidden (MediaMode's title block, once hidden, centred the
  title as if there were no artist).
  Use the condition itself (`artist.text !== ""`).
- Never size a mode from a positioner (`column.implicitHeight`, `childrenRect`): a Column skips hidden
  children, and a mode is hidden until it fades in, so the island sprang to a smaller size, then changed
  course mid-opening (quick settings: 153 -> 189 px; notifications: 66 -> 82 px; a visible jolt). Add up the
  content's sizes instead (see BatteryMode, QuickSettingsMode, NotificationMode.textHeight).
- Never give a `Behavior` a `duration` (or any setting) that depends on the same state change that triggers it,
  e.g. `duration: active ? 0 : 300`. Qt doesn't guarantee update order: works on the first switch, then uses the
  stale value. Drive such animations imperatively from `on<Prop>Changed` (see `IslandMode.presence`). To jump
  without animating, disable the Behavior, assign, re-enable (see TimeMode, HeadphonesMode).
- Same root cause: inside `onFooChanged`, another binding that depends on `foo` may not have updated yet.
  Compute what you need from `foo` itself (SearchMode reads `viewHeightFor(placed.height)`, not `viewHeight`;
  reading the binding left the launcher closed on its first results).
- When `island.current` changes, the incoming and leaving modes' `onActiveChanged` run in an order Qt picks.
  Nothing may decide from the other mode's state synchronously there: IslandMode arms the incoming fade-in
  from `Qt.callLater` (`appearArmed`). Before that, volume -> brightness crossfaded at once while brightness ->
  volume waited for the handoff (2026-11-14).
- Animate only the normal step; jump on anything bigger. The time panel's second hand animated the gap between
  the per-minute clock (:00) and the first per-second tick, spinning round in a second. Same idea after suspend.
- A parent `TapHandler` also fires for taps on its children's TapHandlers: a parent that does something else
  (dismiss, open a panel) must ignore taps on its controls (`child.contains(child.mapFromItem(mode, pos))`, see
  LowBatteryMode, NotificationMode).
- Names that clash: a property named `enabled` on an Item shadows Item.enabled (WifiMode uses `wifiOn`); an id
  named `text` is asking for trouble; a function named `onSomething` looks like a signal handler.
  Inside a delegate/child that has a property of the same name, an id is shadowed: Icon has `glyph`, so
  `glyph.x` inside an Icon read the Icon's own (a CutoutBadge cut drew nothing; its id is now `mark`).
- Item already has `top` / `bottom` / `left` / `right` (anchor lines, FINAL) and `data`: don't name
  properties after them (a test's `property int left` failed to load: "Cannot override FINAL property").
- A `point` (or other value type) read from a property can stay tied to it: `const v = _speed; _speed =
  Qt.point(0, 0)` and v.x read 0 (every throw was judged motionless). Copy the numbers out first.
- Inline components (`component Hand: Rectangle {}`) go at the document root and can't see ids of the enclosing
  file: pass what they need as properties. Inside a `Rotation`, `angle: angle` binds the Rotation to itself:
  qualify (`hand.turn`).
- Don't read `host.children` in a binding that affects rendering: a blur layer adds children and causes a
  binding loop. `Island.modeList` is captured once at startup instead.
- A `SpringAnimation` inside a `SequentialAnimation` jumps straight to its end (it has no fixed duration). For
  "push, then spring back", start the spring from the first animation's `onFinished` (see LevelSlider.bump).
  Inside a `Behavior` it's fine.
- When a value must be updated only after a flag (e.g. spring direction), set the flag first and then the
  animated property imperatively (see `Island._w/_h`), instead of binding both.
- `Screen.devicePixelRatio` reports 2 on the 1.25 laptop output; the real ratio is
  `Window.window.devicePixelRatio` (1.25). Battery snaps its body to device pixels with it (Icon `fixedScale`,
  body bounds from `Svg.icon(...).parts`). Never draw a dim copy of an icon under a bright one: the two
  antialiased edges stack into a dark fringe; clip each part of a single copy instead.
- Selecting on plain hover is wrong whenever rows change under a still pointer (typing, scan updates): select
  only when the pointer's scene position actually moved (see the HoverHandlers in SearchMode / widgets/PanelList).
