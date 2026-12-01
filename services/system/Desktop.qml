pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import ".."

// The desktop around the shell: the settings it follows (gsettings: accent color, clock format, Focus),
// the distribution (os-release, the bar's logo), and the ways out of the shell: running a command, copying
// to the clipboard, opening a file or a link (then bringing the browser forward), showing a file in Files.
Singleton {
    id: root

    // ==========================================
    // DESKTOP SETTINGS (gsettings org.gnome.desktop.interface)
    // ==========================================

    // the few desktop-wide settings the island follows, as written by the settings app (or GNOME, or
    // `gsettings set`): { accent: "blue" | "teal" | ... | "" (unknown), clockFormat: "24h" | "12h" | "" }.
    // (Not the color scheme: there's one glass look, no light theme.)
    // Read once at startup, then from `gsettings monitor`, which prints a line per change (nothing polls).
    // Replaced only when one of these values changes.
    property var _desktop: ({ "accent": "", "clockFormat": "" })
    // "24h" | "12h" | "" (not known): Clock.hour24 follows it
    readonly property string clockFormat: _desktop.clockFormat
    readonly property var _desktopKeys: ({ "accent-color": "accent", "clock-format": "clockFormat" })
    // one line of `gsettings get`/`list-recursively` ("org.gnome.desktop.interface accent-color 'blue'")
    // or `gsettings monitor` ("accent-color: 'blue'")
    function _desktopLine(line) {
        const m = line.match(/(?:^|\s)([a-z-]+):?\s+'([^']*)'\s*$/);
        if (!m || !(m[1] in _desktopKeys))
            return;
        const field = _desktopKeys[m[1]];
        if (_desktop[field] === m[2])
            return;
        const next = Object.assign({}, _desktop);
        next[field] = m[2];
        _desktop = next;
    }
    // the desktop's accent name, for Config.colors (which maps it to a color: colors.systemAccents)
    Binding {
        target: Config
        property: "systemAccent"
        value: root._desktop.accent
    }
    Process {
        id: desktopRead
        command: ["gsettings", "list-recursively", "org.gnome.desktop.interface"]
        running: true
        stdout: SplitParser {
            onRead: line => root._desktopLine(line)
        }
    }
    Process {
        id: desktopEvents
        command: ["gsettings", "monitor", "org.gnome.desktop.interface"]
        running: true
        stdout: SplitParser {
            onRead: line => root._desktopLine(line)
        }
        onExited: desktopEventsRestart.start()
    }
    Timer {
        id: desktopEventsRestart
        interval: Config.system.restartDelay
        // a change made while the monitor was down would be missed: read everything again too
        onTriggered: {
            desktopEvents.running = true;
            desktopRead.running = true;
        }
    }

    // Do not disturb (the Focus switch) is the desktop's: gsettings org.gnome.desktop.notifications
    // show-banners (false = Focus on), like GNOME. The settings app and the island both follow it, and it
    // survives restarts. systemFocus: true while it's on; null until read.
    property var systemFocus: null
    function _focusLine(line) {
        const m = line.match(/(?:^|\s)show-banners:?\s+(true|false)\s*$/);
        if (m)
            systemFocus = m[1] === "false";
    }
    function setSystemFocus(on) {
        systemFocus = on;
        run(["gsettings", "set", "org.gnome.desktop.notifications", "show-banners", on ? "false" : "true"]);
    }
    Process {
        id: focusRead
        command: ["gsettings", "get", "org.gnome.desktop.notifications", "show-banners"]
        running: true
        stdout: SplitParser {
            onRead: line => root._focusLine("show-banners " + line)
        }
    }
    Process {
        id: focusEvents
        command: ["gsettings", "monitor", "org.gnome.desktop.notifications", "show-banners"]
        running: true
        stdout: SplitParser {
            onRead: line => root._focusLine(line)
        }
        onExited: focusEventsRestart.start()
    }
    Timer {
        id: focusEventsRestart
        interval: Config.system.restartDelay
        onTriggered: {
            focusEvents.running = true;
            focusRead.running = true;
        }
    }

    function prettyPath(path) {
        return path === home || path.startsWith(home + "/") ? "~" + path.slice(home.length) : path;
    }

    // command from config with {path} / {uri} filled in (uri: file:// address, safe inside quotes)
    function withPath(command, path) {
        const uri = "file://" + encodeURI(path).replace(/'/g, "%27");
        return command.map(a => a.replace("{path}", path).replace("{uri}", uri));
    }
    // open in the default app (folders: the file manager)
    function openFile(path) {
        run(withPath(Config.search.files.openCommand, path));
    }
    function openUrl(url) {
        run(Config.search.web.command.map(a => a.replace("{url}", url)));
        if (Config.search.web.focusBrowser)
            _focusBrowser();
    }
    function _focusBrowser() {
        read(Config.search.web.browserCommand, out => {
            const id = String(out || "").trim();
            if (id === "")
                return;
            const entry = Launcher.entryFor([id]);
            Niri.withWindows(windows => {
                const w = Niri.windowFor(windows, [], [id], entry);
                if (w)
                    Niri.focusWindow(w.id);
            });
        });
    }
    // show in the file manager, selected
    function revealFile(path) {
        run(withPath(Config.search.files.revealCommand, path));
    }

    // ---- running things ----
    readonly property string home: Quickshell.env("HOME")
    // "~/Pictures" -> "/home/you/Pictures" (a leading ~ only)
    function expandHome(path) {
        return String(path).replace(/^~(?=\/|$)/, home);
    }
    // a file shipped with the shell (relative to its folder: "bin/shelf", "assets/sounds/x.wav"), as a path
    function shellFile(rel) {
        return decodeURIComponent(Qt.resolvedUrl("../../" + rel).toString().replace(/^file:\/\//, ""));
    }
    // run a command (list: program then arguments) detached from the shell
    function run(command) {
        Quickshell.execDetached(command);
    }
    // run a command and hand its output (stdout, whole) to done(text)
    function read(command, done) {
        const p = readProc.createObject(root, {
            "command": command,
            "done": done
        });
        p.running = true;
    }
    Component {
        id: readProc
        Process {
            id: proc
            property var done
            stdout: StdioCollector {
                onStreamFinished: {
                    proc.done(text);
                    proc.destroy();
                }
            }
        }
    }

    // ---- the clipboard ----
    function copyText(text) {
        Quickshell.execDetached(["wl-copy", text]);
    }
    // a picture, as an image (shelf.copyCommand)
    function copyImage(path) {
        run(withPath(Config.shelf.copyCommand, path));
    }

    // ---- the distribution's id ("fedora", "arch"...: /etc/os-release ID), for the bar's logo; "" = unknown ----
    readonly property string distro: {
        const m = /^ID="?([^"\n]*)"?$/m.exec(osRelease.text() || "");
        return m ? m[1] : "";
    }
    FileView {
        id: osRelease
        path: "/etc/os-release"
        blockLoading: true
        printErrors: false
    }
}
