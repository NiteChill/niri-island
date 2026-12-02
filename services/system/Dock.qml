pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import ".."

// The dock's data (surfaces/Dock.qml draws it): the apps kept in it (pins, saved in dock.json; the first
// time, dock.apps), the apps running (from niri's windows, grouped by their desktop entry), which one is
// launching (bounces until its first window shows) or asks for attention (a window marked urgent), and
// the Trash (empty or not, watched with `gio monitor`). Actions: activate (focus or launch), open a new
// window, quit, keep / remove / move, the Trash's open, empty and drop.
Singleton {
    id: root

    // ---- what the dock shows ----
    // [{ key, name, icon (a path, "" = none), pinned, running, focused, urgent, launching, windows: [ids,
    // most recently focused first] }]: the pins in their order, then the running apps that aren't pinned
    // (in the order they were first seen). Replaced only when something shown changes.
    property var items: []
    property string _itemsSignature: ""

    // the pins: desktop entry ids in the user's order (dock.json in the shell's state folder; no file yet =
    // dock.apps, the ones installed)
    property var pins: []
    property bool _pinsRead: false

    // apps launched from the dock and not showing a window yet: { key: Date.now() at the click }
    property var _launching: ({})
    // the order the dock shows its apps in: the pins and the running apps, mixed (a drag along the dock
    // moves an app without keeping it: a running app can sit among the kept ones until it quits). The
    // pins' own order (saved) follows it
    property var _order: []

    // an app id from niri ("org.gnome.Nautilus", "zen") -> its desktop entry (cached; null = none)
    property var _entries: ({})
    function _entryFor(appId) {
        if (appId in _entries)
            return _entries[appId];
        let e = Launcher.entryFor([appId, Niri.lastPart(appId)]);
        if (!e) {
            const k = Niri.appKey(appId);
            e = Launcher.apps.find(a => Niri.appKey(a.startupClass) === k || Niri.appKey(a.id) === k) || null;
        }
        _entries[appId] = e;
        return e;
    }
    function _keyFor(appId) {
        const e = _entryFor(appId);
        return e ? e.id : "window:" + appId;
    }
    // an app's icon: Launcher.appIcon (harmonized on Apple's icon template, appIcons.*)
    function _iconFor(entry, appId) {
        return Launcher.appIcon(entry ? entry.icon : appId);
    }
    Connections {
        target: Launcher
        function onAppIconsChanged() {
            root._rebuild();
        }
    }

    function _rebuild() {
        if (!_pinsRead)
            return;
        // the windows of each app, most recently focused first
        const byKey = {};
        const appIds = {};
        for (const w of Niri.windows) {
            const k = _keyFor(w.appId);
            (byKey[k] = byKey[k] || []).push(w);
            appIds[k] = w.appId;
        }
        for (const k in byKey)
            byKey[k].sort((a, b) => b.ts - a.ts);
        // launching apps whose window came, or that took too long, stop bouncing
        const now = Date.now();
        let launching = _launching, changedLaunch = false;
        for (const k in launching)
            if (byKey[k] || now - launching[k] > Config.dock.launch.timeout) {
                if (!changedLaunch)
                    launching = Object.assign({}, launching);
                delete launching[k];
                changedLaunch = true;
            }
        if (changedLaunch)
            _launching = launching;
        // the shown order: kept (installed) or running apps, as last arranged; a new pin goes after the
        // pin before it in `pins` (at startup: the pins in their order), a new running app at the end
        const shown = k => byKey[k] || (pins.includes(k) && DesktopEntries.byId(k));
        let order = _order.filter(shown);
        for (let i = 0; i < pins.length; i++) {
            const k = pins[i];
            if (order.includes(k) || !shown(k))
                continue;
            let at = 0;
            for (let j = i - 1; j >= 0; j--) {
                const o = order.indexOf(pins[j]);
                if (o >= 0) {
                    at = o + 1;
                    break;
                }
            }
            order.splice(at, 0, k);
        }
        for (const k in byKey)
            if (!order.includes(k))
                order.push(k);
        _order = order;

        const make = (k, pinned) => {
            const e = k.startsWith("window:") ? null : DesktopEntries.byId(k);
            const wins = byKey[k] || [];
            const appId = appIds[k] || k.replace(/^window:/, "");
            return {
                "key": k,
                "name": e ? e.name : appId,
                "icon": _iconFor(e, appId),
                "pinned": pinned,
                "running": wins.length > 0,
                "focused": wins.some(w => w.focused),
                "urgent": wins.some(w => w.urgent),
                "launching": !!_launching[k],
                "windows": wins.map(w => w.id)
            };
        };
        const list = order.map(k => make(k, pins.includes(k)));
        const sig = JSON.stringify(list);
        if (sig !== _itemsSignature) {
            _itemsSignature = sig;
            items = list;
        }
    }
    Connections {
        target: Niri
        function onWindowsChanged() {
            root._rebuild();
        }
    }
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            root._entries = {};
            root._rebuild();
        }
    }
    onPinsChanged: _rebuild()
    on_LaunchingChanged: _rebuild()
    // a launch that never shows a window stops bouncing after dock.launch.timeout
    Timer {
        interval: Config.dock.launch.timeout
        running: Object.keys(root._launching).length > 0
        repeat: true
        onTriggered: root._rebuild()
    }

    // ---- actions ----
    // a click: the app's most recently focused window comes forward; not running = launch it (it bounces)
    function activate(key) {
        const it = items.find(i => i.key === key);
        if (!it)
            return;
        if (it.running) {
            if (!it.focused || Config.dock.click.cycleWindows)
                focusWindow(it.focused && it.windows.length > 1 ? it.windows[it.windows.length - 1] : it.windows[0]);
            return;
        }
        launch(key);
    }
    // start the app (a new window if it's running; it bounces only if it wasn't)
    function launch(key) {
        const e = DesktopEntries.byId(key);
        if (!e)
            return;
        const it = items.find(i => i.key === key);
        if (!it || !it.running) {
            const l = Object.assign({}, _launching);
            l[key] = Date.now();
            _launching = l;
        }
        e.execute();
    }
    function focusWindow(id) {
        Niri.focusWindow(id);
    }
    // close every window of the app (dock.quitCommand per window: niri has no "quit the app")
    function quit(key) {
        const it = items.find(i => i.key === key);
        if (!it)
            return;
        for (const id of it.windows)
            Desktop.run(Config.dock.quitCommand.map(a => a.replace("{id}", String(id))));
    }

    // ---- pins and order ----
    function isPinned(key) {
        return pins.includes(key);
    }
    // move an app to `to` in the dock (an index among the other apps shown; undefined = where it is). It
    // isn't kept by this: only pin() keeps
    function move(key, to) {
        const rest = _order.filter(k => k !== key);
        if (to === undefined) {
            if (_order.includes(key))
                return;
            to = rest.length;
        }
        rest.splice(Math.max(0, Math.min(rest.length, to)), 0, key);
        _order = rest;
        _syncPins(pins);
        _rebuild();
    }
    // keep an app in the dock (at `to` among the apps shown; undefined = where it is, or at the end)
    function pin(key, to) {
        if (key.startsWith("window:") || !DesktopEntries.byId(key))
            return;
        const next = pins.includes(key) ? pins : pins.concat([key]);
        if (to !== undefined || !_order.includes(key)) {
            const rest = _order.filter(k => k !== key);
            const at = to === undefined ? rest.length : Math.max(0, Math.min(rest.length, to));
            rest.splice(at, 0, key);
            _order = rest;
        }
        _syncPins(next);
        _rebuild();
    }
    // stop keeping it: a running app stays where it is until it quits
    function unpin(key) {
        if (pins.includes(key))
            _setPins(pins.filter(k => k !== key));
    }
    // the pins laid out in the shown order (pins not shown, apps not installed, keep their place)
    function _syncPins(next) {
        const shownPins = _order.filter(k => next.includes(k));
        let n = 0;
        const out = next.map(k => shownPins.includes(k) ? shownPins[n++] : k);
        if (JSON.stringify(out) !== JSON.stringify(pins))
            _setPins(out);
    }
    function _setPins(next) {
        pins = next;
        pinsSave.restart();
    }
    Timer {
        id: pinsSave
        interval: Config.system.saveDelay
        onTriggered: pinsFile.setText(JSON.stringify(root.pins))
    }
    Component.onDestruction: if (pinsSave.running)
        pinsFile.setText(JSON.stringify(root.pins))
    FileView {
        id: pinsFile
        path: Quickshell.statePath("dock.json")
        printErrors: false
        onLoaded: {
            try {
                const v = JSON.parse(text());
                root.pins = Array.isArray(v) ? v.filter(k => typeof k === "string") : [];
            } catch (e) {
                root.pins = [];
            }
            root._pinsRead = true;
            root._rebuild();
        }
        // no file yet: dock.apps, saved once the user changes them
        onLoadFailed: {
            // (not filtered by what's installed here: the app list may not be read yet; missing ones are
            // skipped when shown)
            root.pins = Config.dock.apps.filter((k, i, all) => all.indexOf(k) === i);
            root._pinsRead = true;
            root._rebuild();
        }
    }

    // ---- the Trash ----
    // something in it (its icon shows paper); watched with `gio monitor` on the folder, counted again after
    // each burst of changes (dock.trash.debounce)
    property bool trashFull: false
    readonly property string _trashFolder: Desktop.expandHome(Config.dock.trash.folder)
    function _countTrash() {
        Desktop.read(["ls", "-A", _trashFolder], out => root.trashFull = out.trim() !== "");
    }
    Process {
        id: trashWatch
        running: Config.dock.trash.show
        command: ["gio", "monitor", root._trashFolder]
        stdout: SplitParser {
            onRead: trashCount.restart()
        }
        onRunningChanged: if (running)
            root._countTrash()
        onExited: trashRestart.start()
    }
    Timer {
        id: trashCount
        interval: Config.dock.trash.debounce
        onTriggered: root._countTrash()
    }
    Timer {
        id: trashRestart
        interval: Config.system.restartDelay
        onTriggered: trashWatch.running = Config.dock.trash.show
    }
    // its two icons, files of the desktop's icon theme (bin/icon: Quickshell's own lookup doesn't know
    // the theme; an SVG comes back drawn as a PNG, Qt can't draw theme icons' filters), found once;
    // "" = not found (the dock draws dock.fallbackIcon)
    property string trashIcon: ""
    property string trashFullIcon: ""
    function _findTrashIcons() {
        // drawn at the largest it's shown (magnified), in device pixels at most twice over
        const size = String(Math.ceil(2 * Math.max(Config.dock.iconSize, Config.dock.magnification.size)));
        Desktop.read([Desktop.shellFile("bin/icon"), "--size", size, Config.dock.trash.icon, Config.dock.trash.fullIcon], out => {
            const lines = out.split("\n");
            root.trashIcon = lines[0] ? "file://" + lines[0] : "";
            root.trashFullIcon = lines[1] ? "file://" + lines[1] : root.trashIcon;
        });
    }
    readonly property string _trashNames: Config.dock.trash.icon + "/" + Config.dock.trash.fullIcon + "/" + Config.dock.iconSize + "/" + Config.dock.magnification.size
    on_TrashNamesChanged: if (Config.dock.trash.show)
        _findTrashIcons()
    Component.onCompleted: if (Config.dock.trash.show)
        _findTrashIcons()
    function openTrash() {
        Desktop.run(Config.dock.trash.openCommand);
    }
    function emptyTrash() {
        Desktop.run(Config.dock.trash.emptyCommand);
    }
    // files dropped on the Trash (file:// urls)
    function trashFiles(urls) {
        for (const u of urls) {
            const path = decodeURIComponent(String(u).replace(/^file:\/\//, ""));
            if (path.startsWith("/"))
                Desktop.run(Desktop.withPath(Config.dock.trash.trashCommand, path));
        }
    }
}
