pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import ".."

// niri, from its event stream (nothing polls): workspaces, the focused app and window, the overview,
// fullscreen; actions on them (focusWorkspace, toggleOverview, window menu commands); finding an app's
// window (windowFor) and the screen corners' radius, concentric with niri's windows.
Singleton {
    id: root

    // ==========================================
    // NIRI: workspaces, the focused app, fullscreen
    // ==========================================

    // Kept from niri's event stream (windows, their sizes, workspaces) as plain maps: no polling.
    //  - workspaces: the bar's screen's (Quickshell.screens[0], like shell.qml), in order:
    //    [{ id, idx, name, active, windows: bool }]; replaced only when what's shown changes
    //  - focusedApp: the focused window's app name (its desktop entry's, else its app id), "" = none
    //  - fullscreen (bar.hideInFullscreen): niri's JSON has no fullscreen flag, so fullscreen = the active
    //    window of the active workspace on that screen is as big as the screen (a window maximized to the
    //    edges counts too), and the overview is closed
    property var workspaces: []
    property string _workspacesSignature: ""
    property string focusedApp: ""
    // the focused window's niri id (-1 = none: an empty workspace), title and app id
    property int focusedWindow: -1
    property string focusedTitle: ""
    property string focusedAppId: ""
    // what the focused window is now, for the app menu's rows (Float / Tile, Maximize / Restore...):
    // { floating, maximized, fullscreen }. niri says floating; fullscreen = the window is the output's size;
    // maximized = its column takes at least bar.appMenu.maximizedShare of the output's width (niri has no
    // flag for either)
    property var focusedState: ({ "floating": false, "maximized": false, "fullscreen": false })
    property bool overview: false
    property bool fullscreen: false
    // every open window, for the dock: [{ id, appId, urgent, focused, ts (last focused, ns), workspace }],
    // by id; replaced only when one of these changes (not on a title change: titles change all the time)
    property var windows: []
    property string _windowsSignature: ""
    // a window's title, read when asked (the dock's menu): not part of `windows`
    function windowTitle(id) {
        const w = _niriWindows[id];
        return w ? w.title || "" : "";
    }
    property var _niriWindows: ({})
    property var _niriWorkspaces: ({})
    property var _niriOutputs: ({})
    property bool _niriOverview: false
    property bool _niriDown: false
    readonly property bool _fullscreenWatch: Config.bar.hideInFullscreen || Config.dock.hideInFullscreen
    on_FullscreenWatchChanged: _fullscreenCheck()
    Process {
        id: niriEvents
        command: ["niri", "msg", "--json", "event-stream"]
        running: !root._niriDown
        stdout: SplitParser {
            onRead: line => root._niriEvent(line)
        }
        onExited: {
            root._niriDown = true;
            niriEventsRestart.start();
        }
    }
    Timer {
        id: niriEventsRestart
        interval: Config.system.restartDelay
        onTriggered: root._niriDown = false
    }
    // the outputs' logical sizes, read again whenever the workspaces change (outputs come and go with them)
    Process {
        id: niriOutputs
        command: ["niri", "msg", "--json", "outputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root._niriOutputs = JSON.parse(text) || {};
                } catch (e) {
                    root._niriOutputs = {};
                }
                root._fullscreenCheck();
            }
        }
        onExited: {
            if (root._outputsAgain) {
                root._outputsAgain = false;
                Qt.callLater(() => niriOutputs.running = true);
            }
        }
    }
    // a change while a read runs reads again once it's done (the running one may predate the change)
    property bool _outputsAgain: false
    function _readOutputs() {
        if (niriOutputs.running)
            _outputsAgain = true;
        else
            niriOutputs.running = true;
    }
    // the island's screen can change (a monitor plugged in or out)
    Connections {
        target: Quickshell
        function onScreensChanged() {
            root._fullscreenCheck();
            root._publishNiri();
        }
    }
    function _byId(list) {
        const map = {};
        for (const x of list || [])
            map[x.id] = x;
        return map;
    }
    function _niriEvent(line) {
        let ev;
        try {
            ev = JSON.parse(line);
        } catch (e) {
            return;
        }
        const wins = _niriWindows, spaces = _niriWorkspaces;
        if (ev.WorkspacesChanged) {
            _niriWorkspaces = _byId(ev.WorkspacesChanged.workspaces);
            _readOutputs();   // checks once read
            _publishNiri();
            return;
        } else if (ev.WorkspaceActivated) {
            const on = spaces[ev.WorkspaceActivated.id];
            if (!on)
                return;
            for (const id in spaces) {
                if (spaces[id].output === on.output)
                    spaces[id].is_active = spaces[id] === on;
                if (ev.WorkspaceActivated.focused)
                    spaces[id].is_focused = spaces[id] === on;
            }
        } else if (ev.WindowFocusChanged) {
            for (const id in wins)
                wins[id].is_focused = wins[id].id === ev.WindowFocusChanged.id;
        } else if (ev.WorkspaceActiveWindowChanged) {
            const e = ev.WorkspaceActiveWindowChanged, ws = spaces[e.workspace_id];
            if (ws)
                ws.active_window_id = e.active_window_id;
        } else if (ev.WindowsChanged)
            _niriWindows = _byId(ev.WindowsChanged.windows);
        else if (ev.WindowOpenedOrChanged) {
            const w = ev.WindowOpenedOrChanged.window;
            if (w.is_focused)
                for (const id in wins)
                    wins[id].is_focused = false;
            wins[w.id] = w;
        }
        else if (ev.WindowClosed)
            delete wins[ev.WindowClosed.id];
        else if (ev.WindowUrgencyChanged) {
            const w = wins[ev.WindowUrgencyChanged.id];
            if (w)
                w.is_urgent = ev.WindowUrgencyChanged.urgent;
        }
        else if (ev.WindowLayoutsChanged) {
            for (const change of ev.WindowLayoutsChanged.changes)
                if (wins[change[0]])
                    wins[change[0]].layout = change[1];
        } else if (ev.OverviewOpenedOrClosed) {
            _niriOverview = ev.OverviewOpenedOrClosed.is_open;
            overview = _niriOverview;
        } else
            return;
        _fullscreenCheck();
        _publishNiri();
    }
    // what the bar shows, from the maps: replaced only when it changes (window titles change all the time)
    function _publishNiri() {
        const screen = Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
        const busy = {};
        let focused = null;
        for (const id in _niriWindows) {
            const w = _niriWindows[id];
            busy[w.workspace_id] = true;
            if (w.is_focused)
                focused = w;
        }
        // the bar's own window taking the keyboard (a dropdown open) leaves niri with no focused window:
        // the app is still the active window of the focused workspace (an empty workspace has none)
        if (!focused)
            for (const id in _niriWorkspaces) {
                const ws = _niriWorkspaces[id];
                if (ws.is_focused && ws.active_window_id !== null && ws.active_window_id !== undefined)
                    focused = _niriWindows[ws.active_window_id] || null;
            }
        const wl = [];
        for (const id in _niriWindows) {
            const w = _niriWindows[id];
            const ts = w.focus_timestamp ? w.focus_timestamp.secs * 1e9 + w.focus_timestamp.nanos : 0;
            wl.push({ "id": w.id, "appId": w.app_id || "", "urgent": !!w.is_urgent, "focused": w === focused, "ts": ts, "workspace": w.workspace_id });
        }
        wl.sort((a, b) => a.id - b.id);
        const wsig = JSON.stringify(wl);
        if (wsig !== _windowsSignature) {
            _windowsSignature = wsig;
            windows = wl;
        }
        const list = [];
        for (const id in _niriWorkspaces) {
            const ws = _niriWorkspaces[id];
            if (ws.output === screen || screen === "")
                list.push({ "id": ws.id, "idx": ws.idx, "name": ws.name || "", "active": !!ws.is_active, "windows": !!busy[ws.id] });
        }
        list.sort((a, b) => a.idx - b.idx);
        const sig = JSON.stringify(list);
        if (sig !== _workspacesSignature) {
            _workspacesSignature = sig;
            workspaces = list;
        }
        const name = focused ? _appName(focused.app_id) : "";
        if (name !== focusedApp)
            focusedApp = name;
        const id = focused ? focused.id : -1;
        if (id !== focusedWindow)
            focusedWindow = id;
        const title = focused ? focused.title || "" : "";
        if (title !== focusedTitle)
            focusedTitle = title;
        const appId = focused ? focused.app_id || "" : "";
        if (appId !== focusedAppId)
            focusedAppId = appId;
        const out = _niriOutputs[screen];
        const size = focused && focused.layout ? focused.layout.window_size : null;
        const tile = focused && focused.layout ? focused.layout.tile_size : null;
        const full = !!size && !!out && !!out.logical && size[0] >= Math.floor(out.logical.width) && size[1] >= Math.floor(out.logical.height);
        const state = {
            "floating": !!focused && !!focused.is_floating,
            "fullscreen": full,
            "maximized": !full && !!tile && !!out && !!out.logical && !(focused && focused.is_floating) && tile[0] >= out.logical.width * Config.bar.appMenu.maximizedShare
        };
        if (JSON.stringify(state) !== JSON.stringify(focusedState))
            focusedState = state;
    }
    // an app id ("org.gnome.Nautilus", "zen") -> its name ("Files", "Zen Browser"), from its desktop entry
    property var _appNames: ({})
    function _appName(appId) {
        if (!appId)
            return "";
        if (appId in _appNames)
            return _appNames[appId];
        const entry = Launcher.entryFor([appId, lastPart(appId)]);
        const last = lastPart(appId);
        const name = entry ? entry.name : last.charAt(0).toUpperCase() + last.slice(1);
        _appNames[appId] = name;
        return name;
    }

    // ---- the screen corners (ScreenCorners): concentric with niri's windows when
    // screenCorners.matchWindows: the windows' corner radius + the gap around them, read from niri's own
    // files (screenCorners.niriFiles, a later one wins, as niri includes settings.kdl last), watched, so
    // a change made in the Settings app follows at once. Unreadable = screenCorners.radius.
    readonly property real screenCornerRadius: {
        if (!Config.screenCorners.matchWindows)
            return Config.screenCorners.radius;
        let radius = -1, gaps = -1;
        for (let i = 0; i < Config.screenCorners.niriFiles.length; i++) {
            const found = _niriCorners(_niriTexts[i] || "");
            if (found.radius >= 0)
                radius = found.radius;
            if (found.gaps >= 0)
                gaps = found.gaps;
        }
        return radius >= 0 && gaps >= 0 ? radius + gaps : Config.screenCorners.radius;
    }
    // the corner's shape (Config.cornerParams: radius, smoothing, how far it runs along the edges = .p)
    readonly property var screenCorner: Config.cornerParams(screenCornerRadius, Config.screenCorners.smoothing, screenCornerRadius * 2)
    property var _niriTexts: ({})
    // { radius, gaps } in one KDL file, -1 where absent: geometry-corner-radius (its first value) in a
    // top-level window-rule without match (a rule for some apps only isn't the windows' look), gaps in
    // layout. Comments are dropped; the last one in the file wins, like niri.
    function _niriCorners(text) {
        text = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
        let radius = -1, gaps = -1, depth = 0, start = -1, head = "";
        for (let i = 0; i < text.length; i++) {
            const c = text[i];
            if (c === "{") {
                if (depth === 0) {
                    start = i + 1;
                    head = text.slice(text.lastIndexOf("\n", i) + 1, i).trim();
                }
                depth++;
            } else if (c === "}" && depth > 0 && --depth === 0) {
                const body = text.slice(start, i);
                if (head === "window-rule" && !/^\s*match\b/m.test(body)) {
                    const m = /^\s*geometry-corner-radius\s+([\d.]+)/m.exec(body);
                    if (m)
                        radius = parseFloat(m[1]);
                } else if (head === "layout") {
                    const m = /^\s*gaps\s+([\d.]+)/m.exec(body);
                    if (m)
                        gaps = parseFloat(m[1]);
                }
            }
        }
        return { radius: radius, gaps: gaps };
    }
    Instantiator {
        model: Config.screenCorners.matchWindows ? Config.screenCorners.niriFiles : []
        delegate: FileView {
            required property int index
            required property string modelData
            path: Desktop.expandHome(modelData)
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: root._niriSet(index, text())
            onLoadFailed: root._niriSet(index, "")
        }
    }
    function _niriSet(i, text) {
        if (_niriTexts[i] === text)
            return;
        const t = Object.assign({}, _niriTexts);
        t[i] = text;
        _niriTexts = t;
    }
    // run a menu item's command: {id} = the focused window's id, ~ at the start of an argument = home
    function runMenuCommand(command) {
        Desktop.run(command.map(a => Desktop.expandHome(a.replace("{id}", String(focusedWindow)))));
    }

    // switch to the workspace at `idx` (1-based, the bar's screen), open / close the overview
    function focusWorkspace(idx) {
        Desktop.run(Config.bar.workspaces.focusCommand.map(a => a.replace("{idx}", String(idx))));
    }
    function toggleOverview() {
        Desktop.run(Config.bar.workspaces.overviewCommand);
    }
    function _fullscreenCheck() {
        const screen = Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
        const out = _niriOutputs[screen];
        let full = false;
        if (_fullscreenWatch && out && out.logical && !_niriOverview) {
            for (const id in _niriWorkspaces) {
                const ws = _niriWorkspaces[id];
                if (ws.output !== screen || !ws.is_active)
                    continue;
                const win = _niriWindows[ws.active_window_id];
                const size = win && win.layout ? win.layout.window_size : null;
                full = !!size && size[0] >= Math.floor(out.logical.width) && size[1] >= Math.floor(out.logical.height);
            }
        }
        fullscreen = full;
    }

    // letters and digits only, lower case: "org.gnome.Nautilus" ~ "nautilus", "Zen Browser" ~ "zenbrowser"
    function appKey(s) {
        return String(s || "").toLowerCase().replace(/\.desktop$/, "").replace(/[^a-z0-9]/g, "");
    }

    function lastPart(s) {
        const parts = String(s || "").replace(/\.desktop$/, "").split(".");
        return parts[parts.length - 1];
    }

    // niri's window list (notifications.open.windowsCommand: `niri msg --json windows`), parsed, to done(windows);
    // read fresh each time (a click), the event stream's copy has no pids
    function withWindows(done) {
        Desktop.read(Config.notifications.open.windowsCommand, out => {
            let windows = [];
            try {
                windows = JSON.parse(out);
            } catch (e) {
                return;
            }
            done(windows);
        });
    }
    // bring a window forward (notifications.open.focusCommand)
    function focusWindow(id) {
        Desktop.run(Config.notifications.open.focusCommand.map(a => a.replace("{id}", String(id))));
    }
    // the window to bring up, from niri's list: the sender's process (or a parent's), else the app's
    function windowFor(windows, pids, names, entry) {
        for (const pid of pids) {
            const w = windows.find(w => w.pid === pid);
            if (w)
                return w;
        }
        const keys = new Set();
        const add = v => {
            if (v) {
                keys.add(appKey(v));
                keys.add(appKey(lastPart(v)));
            }
        };
        names.forEach(add);
        if (entry) {
            add(entry.id);
            add(entry.startupClass);
            add(entry.name);
        }
        keys.delete("");
        const same = windows.filter(w => keys.has(appKey(w.app_id)) || keys.has(appKey(lastPart(w.app_id))));
        const t = w => w.focus_timestamp ? w.focus_timestamp.secs * 1e9 + w.focus_timestamp.nanos : 0;
        same.sort((a, b) => t(b) - t(a));
        return same[0] || null;
    }
}
