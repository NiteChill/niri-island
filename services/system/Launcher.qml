pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import ".."

// What the launcher searches and holds: the installed apps (and an app's desktop entry by its name:
// entryFor), the pinned favorites (saved in pins.json), files under search.files.root (listed on demand),
// and the Settings app's own index of its settings.
Singleton {
    id: root

    // APPS, COMMANDS (for the launcher)
    // ==========================================

    // installed desktop apps that want to be listed (recomputed only when apps are (un)installed)
    readonly property var apps: DesktopEntries.applications.values.filter(a => !a.noDisplay)

    // ==========================================
    // APP ICONS: harmonized on Apple's icon template (appIcons.*), for the dock and the launcher
    // ==========================================

    // an app's icon (its desktop entry's Icon=: a theme name or a path) as an image source: redrawn on
    // Apple's icon template by bin/dock-icon (once: cached in ~/.cache/quickshell/dock-icons), the theme's
    // own icon until that's back, or when it can't be drawn, or with appIcons.harmonize off. "" = none.
    // Reading it in a binding follows the harmonized one coming in (appIcons).
    function appIcon(name) {
        if (!name)
            return "";
        if (Config.appIcons.harmonize) {
            const done = appIcons[name];
            if (done)
                return done;
            if (done === undefined)
                _wantIcon(name);
        }
        return name.startsWith("/") ? "file://" + name : Quickshell.iconPath(name, true);
    }
    // icon name -> "file://...png" ("" = couldn't be drawn)
    property var appIcons: ({})
    property var _iconQueue: []
    property var _iconAsked: ({})
    property var _iconDone: ({})
    function _wantIcon(name) {
        if (_iconAsked[name])
            return;
        _iconAsked[name] = true;
        _iconQueue.push(name);
        Qt.callLater(_askIcons);
    }
    // the icons' size: the largest they're shown (the dock magnified), twice over (device pixels)
    readonly property int _iconPixels: Math.ceil(2 * Math.max(Config.dock.iconSize, Config.dock.magnification.size, Config.appIcons.minPixels / 2))
    function _askIcons() {
        if (!_iconQueue.length)
            return;
        const names = _iconQueue;
        _iconQueue = [];
        const ic = Config.appIcons;
        const style = {
            "corner": ic.corner,
            "smoothing": ic.smoothing,
            "square": ic.squareness,
            "fill": ic.fill,
            "plateFill": ic.plate.scale,
            "plateTop": ic.plate.top,
            "plateBottom": ic.plate.bottom,
            "shadowOpacity": ic.shadow.opacity,
            "shadowY": ic.shadow.y,
            "shadowBlur": ic.shadow.blur,
            "rimTop": ic.rim.top,
            "rimBottom": ic.rim.bottom,
            "rimWidth": ic.rim.width
        };
        // one helper per batch, its answers taken line by line (a first run over every app draws them
        // one after the other: each shows as soon as it's done)
        iconRun.createObject(root, {
            "command": [Desktop.shellFile("bin/dock-icon"), "--size", String(_iconPixels), "--style", JSON.stringify(style)].concat(names),
            "names": names
        }).running = true;
    }
    Component {
        id: iconRun
        Process {
            id: run
            property var names: []
            stdout: SplitParser {
                onRead: line => {
                    const tab = line.indexOf("\t");
                    if (tab > 0)
                        root._iconDone[line.slice(0, tab)] = line.slice(tab + 1) ? "file://" + line.slice(tab + 1) : "";
                    root._flushIcons();
                }
            }
            onExited: {
                // asked but not answered (the helper failed): the theme's icon
                for (const n of names)
                    if (!(n in root._iconDone) && !(n in root.appIcons))
                        root._iconDone[n] = "";
                root._flushIcons();
                run.destroy();
            }
        }
    }
    // answers are published together, once per event loop turn
    property bool _flushPending: false
    function _flushIcons() {
        if (_flushPending)
            return;
        _flushPending = true;
        Qt.callLater(() => {
            root._flushPending = false;
            if (!Object.keys(root._iconDone).length)
                return;
            root.appIcons = Object.assign({}, root.appIcons, root._iconDone);
            root._iconDone = {};
        });
    }
    // the look changed: draw them again
    readonly property string _iconStyle: JSON.stringify(Config.appIcons) + "/" + _iconPixels
    on_IconStyleChanged: {
        _iconAsked = {};
        appIcons = {};
    }

    // ==========================================
    // PINS (the launcher's pinned tiles)
    // ==========================================

    // pins: [{ kind: "app" | "panel" | "action", id }] in the user's order (app = its desktop entry id,
    // panel = the mode's name, action = its title). Kept in the shell's state folder (pins.json), written
    // system.saveDelay after they last changed, read once at startup. The launcher resolves them (a missing app is skipped).
    property var pins: []
    function isPinned(kind, id) {
        return pins.some(p => p.kind === kind && p.id === id);
    }
    function togglePin(kind, id) {
        const next = isPinned(kind, id) ? pins.filter(p => !(p.kind === kind && p.id === id)) : pins.concat([{
                "kind": kind,
                "id": id
            }]);
        pins = next;
        pinsSave.restart();
    }
    // move a pin by `step` places (keyboard reordering in the launcher)
    function movePin(kind, id, step) {
        const i = pins.findIndex(p => p.kind === kind && p.id === id);
        const j = i + step;
        if (i < 0 || j < 0 || j >= pins.length)
            return;
        const next = pins.slice();
        next.splice(j, 0, next.splice(i, 1)[0]);
        pins = next;
        pinsSave.restart();
    }
    // written once the changes pause (dragging a tile moves it many times)
    Timer {
        id: pinsSave
        interval: Config.system.saveDelay
        onTriggered: pinsFile.setText(JSON.stringify(root.pins))
    }
    // a change still waiting when the shell reloads or quits is written right away, not lost
    Component.onDestruction: if (pinsSave.running)
        pinsFile.setText(JSON.stringify(root.pins))
    FileView {
        id: pinsFile
        path: Quickshell.statePath("pins.json")
        printErrors: false   // no file yet = no pins
        onLoaded: {
            try {
                const v = JSON.parse(text());
                root.pins = Array.isArray(v) ? v.filter(p => p && typeof p.kind === "string" && typeof p.id === "string") : [];
            } catch (e) {
                root.pins = [];
            }
        }
    }

    // ==========================================
    // FILES (for the launcher's file search)
    // ==========================================

    // files: [{ path, name, dir: bool, ext: lowercase extension ("" for folders), parent, depth }]
    // Everything under search.files.root, minus skipped folders. Not watched: listed on demand
    // (refreshFiles, called when file search opens), which costs a few ms for a tidy home folder and
    // nothing the rest of the time. Searching then filters this list in memory: instant per keystroke.
    property var files: []
    readonly property string _filesRoot: Desktop.expandHome(Config.search.files.root)

    function refreshFiles() {
        if (!listFiles.running)
            listFiles.running = true;
    }

    // ---- settings: the desktop Settings app's own list of its settings (search.settings.indexCommand,
    // `settings --index`: [{ page, pageLabel, icon, title }]), read when the search opens (one short
    // process, nothing while it's closed). Without the app, the command fails and the list stays empty.
    property var settingsIndex: []
    function refreshSettings() {
        if (Config.search.settings.mode !== "off" && !listSettings.running)
            listSettings.running = true;
    }
    Process {
        id: listSettings
        command: Config.search.settings.indexCommand
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (Array.isArray(d))
                        root.settingsIndex = d.filter(e => e && e.page && e.title);
                } catch (e) {
                    // no app, or not its list: no settings in the results
                }
            }
        }
    }
    // open the Settings app on a page ("mouse"), scrolled to a setting ("Tap to click")
    function openSettings(page, title) {
        Desktop.run(Config.search.settings.openCommand.map(a => a.replace("{page}", page).replace("{title}", title || "")));
    }

    // ==========================================
    Process {
        id: listFiles
        // find <root> -mindepth 1 ( -name .* -o -name node_modules ... ) -prune -o -printf "%y<TAB>%p<NL>"
        command: {
            const cfg = Config.search.files;
            const names = (cfg.showHidden ? [] : [".*"]).concat(cfg.exclude);
            let skip = [];
            for (const n of names)
                skip = skip.concat(skip.length ? ["-o", "-name", n] : ["-name", n]);
            return ["find", root._filesRoot, "-mindepth", "1"].concat(skip.length ? ["("].concat(skip, [")", "-prune", "-o"]) : [], ["-printf", "%y\\t%p\\n"]);
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const base = root._filesRoot.split("/").length;
                const out = [];
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab < 0)
                        continue;
                    const path = line.slice(tab + 1);
                    const slash = path.lastIndexOf("/");
                    const name = path.slice(slash + 1);
                    const dir = line.slice(0, tab) === "d";
                    const dot = name.lastIndexOf(".");
                    out.push({
                        "path": path,
                        "name": name,
                        "dir": dir,
                        "ext": !dir && dot > 0 ? name.slice(dot + 1).toLowerCase() : "",
                        "parent": path.slice(0, slash),
                        "depth": path.split("/").length - base
                    });
                    if (out.length >= Config.search.files.maxEntries)
                        break;
                }
                root.files = out;
            }
        }
    }

    // "~/Documents" style display of a path

    // the desktop entry of an app named `names` (its desktop entry id first, then an exact name)
    function entryFor(names) {
        for (const n of names) {
            const e = DesktopEntries.byId(String(n).replace(/\.desktop$/, ""));
            if (e)
                return e;
        }
        const wanted = names.map(n => String(n).toLowerCase());
        return apps.find(a => wanted.includes(String(a.name).toLowerCase())) || null;
    }
}
