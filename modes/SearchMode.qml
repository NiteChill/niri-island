pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell

import "../services"
import "../services/system" as Sys
import "../island"
import "../widgets"
import "search"

// Spotlight-style search: type to find island panels, actions (trash, reboot, power off...) and apps
// (Enter opens/runs/launches) or a calculation (Enter copies the result). Actions come from
// config search.actions; ones marked "confirm" need Enter twice. Panels are every mode with a `launcher` entry, so new ones show up automatically.
// Kinds of results with a mode each (search.<kind>.mode): calculator (calc), files, settings (the
// desktop Settings app's own list, Sys.Launcher.settingsIndex; Enter opens the app on that page) and the web.
// "always" = mixed into the results (files and settings: their best few, search.<kind>.mixedResults),
// "prefix" = only after one of its prefixes, "off" = never. Typing a prefix (search.<kind>.prefixes: f:,
// s:, =, w:...) at the start turns into that kind's pill and searches only it, whatever its mode;
// Backspace on an empty field removes the pill. Files: Enter opens, Shift+Enter shows in the file manager.
// Like Spotlight on Apple's Mac island (2026-11-30, measured on apple.com's render; two pills were first
// built on 2026-11-24): the notch grows into the search field only (it lives in the notch: Mod+Space,
// `qs ipc call island toggle search`, the logo's menu), and a card hangs search.gap under it, as wide
// (Island.below, out of the notch's clip): black at the top fading to see-through lower down
// (search.panel.tintTop / Middle / Bottom) over niri's blur. It holds everything else:
//  - nothing typed: the pane.grid. Favorites first (Sys.Launcher.pins: panels, apps, commands; each row centred), then
//    "All apps" (every app by name, a GridView: only the tiles on screen exist). One selection across
//    both; arrows move (Up / Down: the tile above / below), Page Up / Down a screenful, Home / End, Tab;
//    Enter opens; Ctrl+P (search.pins.key) or a right-click adds / removes a favorite; Ctrl+Left / Right
//    or dragging moves a favorite (the others slide aside)
//  - something typed: the results. Raycast-style: grouped under small grey section titles (Calculator,
//    Island, Commands, Applications; groups ordered by their best match), icons in rounded tiles, the
//    result's kind in grey at the right, and on the selected row what Enter does ("Open ↵"); favorites
//    show a pin. Up to search.maxResults; past search.visibleRows rows it scrolls (wheel, drag, or the
//    keys, which keep the selection in view), edges fading. A ListView (only the rows on screen exist)
//    whose model only carries each row's group, updated in place; rows read their result by index.
// The keyboard never leaves the field (typing always types); the two contents crossfade as you type or
// clear it, the card's height springing like the notch. It bounces out of the notch once that's
// search.panel.startAt open (Apple's "bounces out of the Dynamic Island"), joined to it by a liquid neck
// until it snaps, and is drawn back into it when the launcher closes.
IslandMode {
    id: mode

    readonly property var layout: Config.search
    // the field (the island itself) is glass like Apple's: solid where the camera is, fading down its height
    // to nearly clear at its bottom edge (search.field.fade, measured), over niri's blur
    fillStops: layout.field.fade.positions.map((p, i) => [p, layout.field.fade.opacities[i]])
    // the field is a full pill (Apple's: measured, its ends are half circles)
    pill: layout.fieldPill
    glassRim: true
    rimLook: Config.search.rim
    // keyboard-driven: stays open until Escape / an action, even when the mouse leaves
    autoClose: false
    keyTarget: content.input

    // ---- results: the search itself is search/SearchResults (kinds, prefixes, calculator, web, the list) ----
    SearchResults {
        id: search
        query: mode.query
        scope: mode.scope
        island: mode.island
    }
    readonly property var kinds: search.kinds
    readonly property var calc: search.calc
    readonly property var web: search.web
    readonly property var results: search.results
    property string scope: ""
    // the pill keeps the last kind's look while it fades out
    property string pillKind: "files"
    onScopeChanged: {
        if (scope !== "")
            pillKind = scope;
        if (scope === "files")
            Sys.Launcher.refreshFiles();
    }

    property string query: ""
    property int selected: 0
    // title of the action waiting for a second Enter (confirm: true), "" = none
    property string pendingConfirm: ""
    onQueryChanged: pendingConfirm = ""
    onSelectedChanged: pendingConfirm = ""







    // ---- the grid (nothing typed): the favorites (Sys.Launcher.pins: panels, apps, commands), then every app ----
    function pinKindOf(r) {
        return r.panel ? "panel" : r.app ? "app" : r.action ? "action" : "";
    }
    function pinIdOf(r) {
        return r.panel ? r.panel.name : r.app ? r.app.id : r.action ? r.action.title : "";
    }
    // Sys.Launcher.pins resolved to launcher entries (an app or panel that's gone is skipped)
    readonly property var pinned: {
        const out = [];
        const modes = island ? island.modeList.concat(island.extraModes) : [];
        const actions = layout.actions || [];
        for (const p of Sys.Launcher.pins) {
            if (p.kind === "panel") {
                const m = modes.find(x => x.name === p.id && x.launcher);
                if (m)
                    out.push({ "kind": "panel", "panel": m, "name": m.launcher.title, "icon": m.launcher.icon });
            } else if (p.kind === "app") {
                const a = Sys.Launcher.apps.find(x => x.id === p.id);
                if (a)
                    out.push({ "kind": "app", "app": a, "name": a.name });
            } else if (p.kind === "action") {
                const a = actions.find(x => x.title === p.id);
                if (a)
                    out.push({ "kind": "action", "action": a, "name": a.title, "icon": a.icon });
            }
        }
        return out;
    }
    // every app, by name (Sys.Launcher.apps only changes when an app is installed or removed)
    readonly property var allApps: layout.apps.show ? Sys.Launcher.apps.slice().sort((a, b) => String(a.name).localeCompare(String(b.name))) : []
    // nothing typed (and no pill): the grid shows instead of results
    readonly property bool showGrid: query.trim() === "" && scope === "" && layout.showFavorites
    readonly property int favCount: pinned.length
    readonly property int tileCount: favCount + allApps.length
    // the selected tile: the favorites first, then the apps (index - favCount)
    property int tileSelected: 0
    onTileSelectedChanged: pendingConfirm = ""
    function tileEntry(i) {
        if (i < favCount)
            return pinned[i] || null;
        const a = allApps[i - favCount];
        return a ? {
            "kind": "app",
            "app": a,
            "name": a.name
        } : null;
    }

    // ---- the grid's layout, in grid coordinates (0 = the favorites' top) ----
    readonly property real contentWidth: implicitWidth - 2 * layout.cardPadding
    readonly property int columns: layout.pins.columns
    readonly property real pinTileWidth: contentWidth / columns
    readonly property real cellHeight: layout.pins.tileHeight + layout.pins.rowGap
    readonly property int pinRows: Math.ceil(favCount / columns)
    readonly property real pinsHeight: pinRows * layout.pins.tileHeight + Math.max(0, pinRows - 1) * layout.pins.rowGap
    readonly property int appRows: Math.ceil(allApps.length / columns)
    readonly property int gridRows: pinRows + appRows
    // the "All apps" title, between the favorites and the apps (none without favorites: it would title
    // the only thing there)
    readonly property bool appsTitled: favCount > 0 && allApps.length > 0
    // above the apps: the favorites, then the gap and the title
    readonly property real headerHeight: favCount === 0 ? 0 : pinsHeight + (appsTitled ? layout.pins.rowGap + layout.apps.titleHeight : 0)
    readonly property real gridFullHeight: headerHeight + appRows * cellHeight
    // what's shown: all of it, up to search.apps.visibleRows rows of tiles (+ the title), then it scrolls
    function gridHeightFor(full) {
        return Math.min(full, layout.apps.visibleRows * cellHeight + (appsTitled ? layout.apps.titleHeight : 0));
    }
    readonly property real gridViewHeight: gridHeightFor(gridFullHeight)
    // where grid coordinates start in the GridView's content (its header, the favorites, sits above the
    // first cell, at a negative y)
    readonly property real gridTop: pane.grid.headerItem ? pane.grid.headerItem.y : -headerHeight

    // favorites: each row centred (a short last row sits in the middle)
    function rowCount(row) {
        return Math.max(0, Math.min(columns, favCount - row * columns));
    }
    function rowLeft(row) {
        return (columns - rowCount(row)) * pinTileWidth / 2;
    }
    function slotX(i) {
        return rowLeft(Math.floor(i / columns)) + (i % columns) * pinTileWidth;
    }
    function slotY(i) {
        return Math.floor(i / columns) * (layout.pins.tileHeight + layout.pins.rowGap);
    }
    // the favorite slot under a point of the favorites (dragging)
    function slotAt(x, y) {
        const row = Math.max(0, Math.min(pinRows - 1, Math.floor(y / (layout.pins.tileHeight + layout.pins.rowGap))));
        const col = Math.max(0, Math.min(rowCount(row) - 1, Math.floor((x - rowLeft(row)) / pinTileWidth)));
        return Math.min(favCount - 1, row * columns + col);
    }
    // the favorite under a point, or -1 beside a short row (hovering the empty space selects nothing)
    function tileAt(x, y) {
        const i = slotAt(x, y);
        return x >= slotX(i) && x < slotX(i) + pinTileWidth ? i : -1;
    }
    // any tile: where it is in the grid, its row (favorites' rows, then the apps')
    function tileX(i) {
        return i < favCount ? slotX(i) : ((i - favCount) % columns) * pinTileWidth;
    }
    function tileY(i) {
        return i < favCount ? slotY(i) : headerHeight + Math.floor((i - favCount) / columns) * cellHeight;
    }
    function rowOf(i) {
        return i < favCount ? Math.floor(i / columns) : pinRows + Math.floor((i - favCount) / columns);
    }
    function rowStart(r) {
        return r < pinRows ? r * columns : favCount + (r - pinRows) * columns;
    }
    function rowEnd(r) {
        return r < pinRows ? Math.min(favCount, (r + 1) * columns) : Math.min(tileCount, favCount + (r - pinRows + 1) * columns);
    }
    // the tile under a point of the window (scene coordinates), or -1 (a gap, the title, beside a row)
    function tileAtScene(p) {
        const c = pane.grid.contentItem.mapFromItem(null, p.x, p.y);
        const gx = c.x, gy = c.y - gridTop;
        if (gy < 0 || gx < 0 || gx >= contentWidth)
            return -1;
        const step = layout.pins.tileHeight + layout.pins.rowGap;
        if (gy < headerHeight) {
            if (gy >= pinsHeight || gy - Math.floor(gy / step) * step > layout.pins.tileHeight)
                return -1;   // the title, or the gap between two rows
            return tileAt(gx, gy);
        }
        const ay = gy - headerHeight;
        const row = Math.floor(ay / cellHeight);
        if (ay - row * cellHeight > layout.pins.tileHeight)
            return -1;
        const j = row * columns + Math.floor(gx / pinTileWidth);
        return j < allApps.length ? favCount + j : -1;
    }

    // ---- the grid's keyboard ----
    // Left / Right (and Tab): the next tile in reading order, across rows and from the favorites into the apps
    function gridMove(dir) {
        if (tileCount === 0)
            return;
        tileSelected = Math.max(0, Math.min(tileCount - 1, tileSelected + dir));
        revealTile(tileSelected);
    }
    // Up / Down (count rows; Page Up / Down: a screenful): the tile right above / below, the one nearest in
    // x (favorites' rows are centred, the apps' aren't), staying put at the first / last row
    function gridMoveRow(dir, count) {
        if (tileCount === 0)
            return;
        const from = rowOf(tileSelected);
        const r = Math.max(0, Math.min(gridRows - 1, from + dir * count));
        if (r === from)
            return;
        const centre = tileX(tileSelected) + pinTileWidth / 2;
        let best = rowStart(r);
        for (let k = rowStart(r); k < rowEnd(r); k++)
            if (Math.abs(tileX(k) + pinTileWidth / 2 - centre) < Math.abs(tileX(best) + pinTileWidth / 2 - centre))
                best = k;
        tileSelected = best;
        revealTile(tileSelected);
    }
    // Home / End
    function gridEdge(last) {
        if (tileCount === 0)
            return;
        tileSelected = last ? tileCount - 1 : 0;
        revealTile(tileSelected);
    }
    // scroll just enough to show the tile (the first row: up to the very top; the first row of apps: with
    // the title above it). Worked out from the layout (GridView only knows the cells it created).
    function revealTile(i) {
        const y0 = tileY(i);
        let top = y0;
        if (rowOf(i) === 0)
            top = 0;
        else if (appsTitled && i >= favCount && i - favCount < columns)
            top = pinsHeight + layout.pins.rowGap;
        const bottom = y0 + layout.pins.tileHeight;
        const h = gridViewHeight;
        let y = (pane.grid.scroll.running ? pane.grid.scroll.to : pane.grid.contentY) - gridTop;
        if (top < y)
            y = top;
        else if (bottom > y + h)
            y = bottom - h;
        y = Math.max(0, Math.min(y, gridFullHeight - h));
        if (y + gridTop === pane.grid.contentY && !pane.grid.scroll.running)
            return;
        pane.grid.scroll.stop();
        pane.grid.scroll.to = y + gridTop;
        pane.grid.scroll.start();
    }

    // ---- favorites: pin / unpin, reorder ----
    // the card's lists, handed to it (search/SearchCard can't see this file's ids)
    readonly property ListModel favoriteTiles: pinModel
    readonly property ListModel appTiles: appModel
    readonly property ListModel resultRows: rows
    // the tiles' models: one entry per favorite / app, by key, moved in place when the order changes (a
    // favorite keeps its delegate and slides to its new slot instead of being rebuilt there)
    ListModel {
        id: pinModel
    }
    ListModel {
        id: appModel
    }
    function pinKey(r) {
        return pinKindOf(r) + ":" + pinIdOf(r);
    }
    function syncModel(model, keys) {
        for (let i = 0; i < keys.length; i++) {
            let j = -1;
            for (let k = i; k < model.count; k++)
                if (model.get(k).key === keys[i]) {
                    j = k;
                    break;
                }
            if (j < 0)
                model.insert(i, {
                    "key": keys[i]
                });
            else if (j !== i)
                model.move(j, i, 1);
        }
        if (model.count > keys.length)
            model.remove(keys.length, model.count - keys.length);
    }
    // pin / unpin: the selected tile, or the selected result (files and calculations can't be pinned). The
    // selection stays on the same thing: an app stays selected among the apps as the favorites above it
    // grow or shrink; an unpinned favorite's place goes to the next one
    function togglePinSelected() {
        const r = showGrid ? tileEntry(tileSelected) : results[selected];
        if (!r || pinKindOf(r) === "")
            return;
        const inFavs = tileSelected < favCount;
        const appIndex = tileSelected - favCount;
        Sys.Launcher.togglePin(pinKindOf(r), pinIdOf(r));
        if (!showGrid)
            return;
        tileSelected = inFavs ? Math.min(tileSelected, Math.max(0, tileCount - 1)) : favCount + appIndex;
        revealTile(tileSelected);
    }
    // Ctrl+Left / Right: move the selected favorite
    function movePinSelected(step) {
        if (tileSelected >= favCount)
            return;
        const r = pinned[tileSelected];
        const target = Math.max(0, Math.min(favCount - 1, tileSelected + step));
        Sys.Launcher.movePin(pinKindOf(r), pinIdOf(r), target - tileSelected);
        tileSelected = target;
    }
    onPinnedChanged: {
        syncModel(pinModel, pinned.map(pinKey));
        refit();
    }
    onAllAppsChanged: {
        syncModel(appModel, allApps.map(a => a.id));
        refit();
    }

    // ---- results: where each row goes (a section title before each group; none in a pill's search) ----
    readonly property bool showHeaders: scope === "" && layout.sectionTitles
    readonly property var placed: {
        const rows = [], headers = [], sections = [];
        let y = 0, prev = "";
        for (let i = 0; i < results.length; i++) {
            const k = results[i].kind;
            const section = k === "folder" ? "file" : k;
            if (showHeaders && section !== prev) {
                headers.push({
                    "title": layout.sections[section],
                    "y": y
                });
                y += layout.headerHeight;
            }
            prev = section;
            sections.push(showHeaders ? section : "");
            rows.push(y);
            y += layout.rowHeight;
        }
        return {
            "rows": rows,
            "headers": headers,
            "sections": sections,
            "height": y
        };
    }
    // what's shown: all of it, up to visibleRows rows (plus a group title), then it scrolls
    function viewHeightFor(listHeight) {
        return Math.min(listHeight, layout.visibleRows * layout.rowHeight + layout.headerHeight);
    }
    readonly property real viewHeight: viewHeightFor(placed.height)

    // the ListView's model: one row per result, carrying only its group (for the group titles)
    ListModel {
        id: rows
    }
    function syncRows() {
        const sections = placed.sections;
        for (let i = 0; i < sections.length; i++) {
            if (i >= rows.count)
                rows.append({
                    "section": sections[i]
                });
            else if (rows.get(i).section !== sections[i])
                rows.setProperty(i, "section", sections[i]);
        }
        if (rows.count > sections.length)
            rows.remove(sections.length, rows.count - sections.length);
    }

    // keyboard: move the selection, scrolling just enough to keep it in view (with its group title if
    // it's the first of its group). Positions come from `placed` (exact; ListView only estimates rows it
    // hasn't created yet).
    function step(dir) {
        selected = Math.max(0, Math.min(results.length - 1, selected + dir));
        revealRow(selected);
    }
    function revealRow(i) {
        const rowTop = placed.rows[i];
        if (rowTop === undefined)
            return;
        const titled = placed.headers.some(h => h.y + layout.headerHeight === rowTop);
        const top = rowTop - (titled ? layout.headerHeight : 0);
        const bottom = rowTop + layout.rowHeight;
        let y = pane.view.scrollAnim.running ? pane.view.scrollAnim.to : pane.view.contentY;
        if (top < y)
            y = top;
        else if (bottom > y + pane.view.height)
            y = bottom - pane.view.height;
        y = Math.max(0, Math.min(y, placed.height - pane.view.height));
        if (y === pane.view.contentY && !pane.view.scrollAnim.running)
            return;
        pane.view.scrollAnim.stop();
        pane.view.scrollAnim.to = y;
        pane.view.scrollAnim.start();
    }
    // the content height the pill under the notch is sized for: grows right away, shrinks only after typing
    // pauses, so it doesn't pump up and down on every keystroke
    property real shownHeight: 0
    onPlacedChanged: {
        syncRows();
        selected = 0;
        pane.view.scrollAnim.stop();
        pane.view.contentY = 0;   // new results start at the top
        refit();
    }
    // the height wanted in the pill: the grid when nothing is typed, else the results. Worked out from the
    // sources (not the showGrid / viewHeight bindings, which may not have caught up yet inside the handler
    // that calls this: Qt doesn't order binding updates)
    function wantedHeight() {
        const empty = query.trim() === "" && scope === "";
        if (empty)
            return layout.showFavorites ? gridHeightFor(gridFullHeight) : 0;
        return viewHeightFor(placed.height) + chipsRoomFor(results.length);
    }
    // ---- the chips over the results (Apple's Spotlight card): the kinds of search there are (files,
    // settings, the calculator, the web: the ones not "off"), a click searches only that kind (its pill) ----
    readonly property var chipKinds: ["files", "settings", "calc", "web"].filter(k => layout[k].mode !== "off")
    function chipsRoomFor(n) {
        return layout.chips.show && scope === "" && n > 0 && chipKinds.length > 0 ? layout.chips.top + layout.chips.height + layout.chips.gap : 0;
    }
    readonly property real chipsRoom: chipsRoomFor(results.length)
    function refit() {
        const target = wantedHeight();
        if (target >= shownHeight) {
            shrinkDebounce.stop();
            shownHeight = target;
        } else {
            shrinkDebounce.restart();
        }
    }
    Timer {
        id: shrinkDebounce
        interval: mode.layout.shrinkDebounce
        onTriggered: mode.shownHeight = mode.wantedHeight()
    }
    onShownHeightChanged: syncPane()

    // fromKey: triggered by Enter, so hold the keyboard until it's released. Only once we know the mode
    // closes/switches: holding moves focus away from the field, which killed the launcher if it stayed open.
    // reveal: Shift+Enter on a file shows it in the file manager instead of opening it
    function activate(i, fromKey, reveal) {
        activateResult(results[i], fromKey, reveal);
    }
    // an app carried toward the dock (a tile of the grid, a result row): Activity.appDrag, in the screen's
    // coordinates (the bar's window starts at the screen's top; the press keeps the pointer there, even
    // past its bottom edge, over the dock). `at` = the pointer in the window, grabX /
    // grabY = the pointer in the icon, `size` = the icon's size; let go over the dock = pinned there
    function carryApp(app, at, grabX, grabY, size) {
        Activity.appDrag = {
            "key": app.id,
            "icon": Sys.Launcher.appIcon(app.icon) || Quickshell.iconPath(app.icon, "application-x-executable"),
            "size": size,
            "x": at.x,
            "y": at.y,
            "grabX": grabX,
            "grabY": grabY
        };
    }
    function dropCarried() {
        const d = Activity.appDrag;
        if (d)
            Activity.appDropped(d.key);
        Activity.appDrag = null;
    }

    function activateResult(r, fromKey, reveal) {
        if (!r)
            return;
        if (r.action && r.action.confirm && pendingConfirm !== r.action.title) {
            pendingConfirm = r.action.title;
            return;
        }
        if (fromKey)
            mode.holdKeyboard();
        if (r.panel) {
            mode.requestState(r.panel.name);
            return;
        }
        if (r.setting) {
            Sys.Launcher.openSettings(r.setting.page, r.setting.title === r.setting.pageLabel ? "" : r.setting.title);
        } else if (r.file) {
            if (reveal)
                Sys.Desktop.revealFile(r.file.path);
            else
                Sys.Desktop.openFile(r.file.path);
        } else if (r.action)
            Sys.Desktop.run(r.action.command);
        else if (r.calc)
            Sys.Desktop.copyText(r.name);
        else if (r.url)
            Sys.Desktop.openUrl(r.url);
        else
            r.app.execute();
        mode.requestState("idle");
    }

    // ---- size: the notch holds only the field; the rest is in the pill under it ----
    implicitWidth: layout.width
    implicitHeight: 2 * layout.fieldPadding + layout.inputHeight

    // ---- reset on open (keyboard focus goes to `input`, see keyTarget) ----
    onActiveChanged: {
        // the pill waits for the field to appear in the notch: cleared first, on every opening and
        // closing (it stayed true from the last opening, and the reset below (refit -> shownHeight ->
        // syncPane) started the pill with the notch still tiny: every opening but the first, 2026-11-24)
        if (active) {
            scope = "";
            content.input.text = "";
            // the lists the results come from, fresh for this search (one short process each)
            Sys.Launcher.refreshSettings();
            if (search.kindMode("files") === "always")
                Sys.Launcher.refreshFiles();
            selected = 0;
            tileSelected = 0;
            pane.grid.hover.lastScene = Qt.point(-1, -1);
            pane.view.hover.lastScene = Qt.point(-1, -1);
            pane.grid.scroll.stop();
            pane.grid.contentY = gridTop;
            shrinkDebounce.stop();
            shownHeight = 0;
            refit();   // the grid (nothing typed)
            // the pill comes once the notch is far enough along (paneReady)
        }
        syncPane();
    }

    // ---- keys ----
    // The keyboard never leaves the field: typing always types, these move the selection in the pill under
    // it (the grid or the results). Sets event.accepted when the key was used.
    //  - Escape closes; Enter opens the selection (Shift+Enter on a file: show it in Files)
    //  - Backspace at the very start removes the pill; Ctrl+P adds / removes a favorite
    //  - the grid: arrows move between tiles (Up / Down: the tile above / below), Ctrl+Left / Right move a
    //    favorite, Home / End the first / last tile (the field is empty there)
    //  - both: Up / Down, Tab / Shift+Tab the next / previous, Page Up / Down a screenful
    function handleKey(event) {
        const ctrl = !!(event.modifiers & Qt.ControlModifier);
        const shift = !!(event.modifiers & Qt.ShiftModifier);
        const grid = showGrid;
        const k = event.key;
        if (k === Qt.Key_Escape) {
            close();
        } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
            if (grid)
                activateResult(tileEntry(tileSelected), true, false);
            else
                activate(selected, true, shift);
        } else if (k === Qt.Key_Backspace && scope !== "" && content.input.cursorPosition === 0 && content.input.selectedText === "") {
            scope = "";
        } else if (ctrl && k === layout.pins.key.toUpperCase().charCodeAt(0)) {
            // (with Ctrl held the event's text is a control character: compare the key; Qt's letter keys
            // are their upper-case character codes)
            togglePinSelected();
        } else if (k === Qt.Key_Up || k === Qt.Key_Down) {
            const dir = k === Qt.Key_Up ? -1 : 1;
            if (grid)
                gridMoveRow(dir, 1);
            else
                step(dir);
        } else if (grid && (k === Qt.Key_Left || k === Qt.Key_Right)) {
            const dir = k === Qt.Key_Left ? -1 : 1;
            if (ctrl)
                movePinSelected(dir);
            else
                gridMove(dir);
        } else if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
            const dir = k === Qt.Key_Backtab || shift ? -1 : 1;
            if (grid)
                gridMove(dir);
            else
                step(dir);
        } else if (k === Qt.Key_PageUp || k === Qt.Key_PageDown) {
            const dir = k === Qt.Key_PageUp ? -1 : 1;
            if (grid)
                gridMoveRow(dir, Math.max(1, layout.apps.visibleRows - 1));
            else
                step(dir * Math.max(1, layout.visibleRows - 1));
        } else if (grid && (k === Qt.Key_Home || k === Qt.Key_End)) {
            gridEdge(k === Qt.Key_End);
        } else {
            return;
        }
        event.accepted = true;
    }

    // ---- the pill under the notch (search.panel.*) ----
    // Like Spotlight's Liquid Glass: the pill isn't faded in, it splits off the notch. It's born small and
    // tucked behind the notch's bottom edge, springs down and out to its place and size (search.panel.split),
    // and while the two are close a liquid neck joins them, thinning until it snaps (pane.goo: the two
    // shapes' smooth union, a metaball). Its content fades in once it's mostly out (contentFrom). Closing
    // plays it backwards, without a bounce (merge): the content goes first, the pill is drawn back into
    // the notch. It comes once the notch is search.panel.startAt of the way to its size (the notch first,
    // but not waiting for it to finish: that read as slow). While shown, its height springs like the
    // notch's (island.expand / island.shrink).
    // the notch is far enough along (the notch's size against the launcher's) for the pill to
    // come out of it. A binding on the opening itself, never a flag left from the last one (one stayed true
    // and started the pill with the notch still tiny, every opening but the first, 2026-11-24)
    // (measured here, not read from IslandMode.progress: that one says 1 while the mode is inactive, and
    // on activation this binding saw it before it updated: a one-instant true that started the pill)
    readonly property bool paneReady: active && !!island && Math.min(island.width / fullWidth, island.height / fullHeight) >= layout.panel.startAt
    onPaneReadyChanged: syncPane()
    function syncPane() {
        const target = 2 * layout.cardPadding + shownHeight;
        if (active && paneReady && shownHeight > 0) {
            // out of sight (merged, or still settling behind the notch from the last closing): take the
            // new height at once, so it doesn't spring between two contents while it splits off
            if (!pane.visible || pane.split <= 0)
                pane.jumpTo(target);
            else
                pane.springTo(target);
            paneMerge.stop();
            if (pane.split < 1 && !paneSplit.running) {
                // a fresh opening takes the opening's path; reopened halfway through a closing, it keeps
                // the closing's path (taking the other at the same split jumped the pill down): the notch
                // spits it back out. Both paths end at the same place
                if (pane.split <= 0)
                    pane.merging = false;
                paneSplit.start();
            }
        } else if ((pane.split > 0 || paneSplit.running) && !paneMerge.running) {
            paneSplit.stop();
            pane.merging = true;
            paneMerge.start();
        }
    }
    SpringAnimation {
        id: paneSplit
        target: pane
        property: "split"
        to: 1
        spring: Config.spring(mode.layout.panel.split).spring
        damping: Config.spring(mode.layout.panel.split).damping
        epsilon: 0.001
    }
    SpringAnimation {
        id: paneMerge
        target: pane
        property: "split"
        to: 0
        spring: Config.spring(mode.layout.panel.merge).spring
        damping: Config.spring(mode.layout.panel.merge).damping
        epsilon: 0.001
    }
    // its part of the window takes the pointer (the gap above it too, so the pointer never crosses
    // "nothing" between the notch and the pill)
    Binding {
        target: mode.island ? mode.island.below : null
        property: "area"
        when: pane.visible
        value: Qt.rect(pane.x, 0, pane.width, pane.y + Math.max(pane.height, pane.bodyY + pane.bodyHeight))
        restoreMode: Binding.RestoreBindingOrValue
    }

    // ---- the field, in the notch ----
    SearchField {
        id: content
        mode: mode
    }

    // ---- the pill: hung under the notch (Island.below, set by shell.qml), out of the notch's clip ----
    // `pane` is its place at rest (the layout, the pointer's area); `body` is the shape drawn now, which
    // the split moves from behind the notch to that place. Drawn behind the notch (underNotch comes before
    // the Island in shell.qml), so whatever is still under it is hidden.
    SearchCard {
        id: pane
        mode: mode
        field: content
        splitAnim: paneSplit
    }
}
