pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import ".."

// The wallpaper picker's pictures (wallpaper.folders) and the wallpaper in use, read and set through
// bin/wallpaper: the Settings app's way (its swaybg line in niri's settings.kdl), so the two agree.
Singleton {
    id: root

    // WALLPAPER (the wallpaper panel)
    // ==========================================

    // wallpapers: the pictures in wallpaper.folders (paths, sorted by name); wallpaper: the one shown now.
    // Both read by bin/wallpaper when the panel opens (two short processes, nothing while it's closed).
    // Applied the desktop Settings app's way (its swaybg line in niri's settings.kdl), so the app agrees.
    property var wallpapers: []
    property string wallpaper: ""
    readonly property string _wallpaperTool: Desktop.shellFile("bin/wallpaper")
    function refreshWallpapers() {
        if (!listWallpapers.running)
            listWallpapers.running = true;
        if (!readWallpaper.running)
            readWallpaper.running = true;
    }
    // shown as the one in use right away; read back once the tool is done, so a failed save doesn't stay
    function setWallpaper(path) {
        wallpaper = path;
        applyWallpaper.command = [_wallpaperTool, "set", path];
        applyWallpaper.running = true;
    }
    Process {
        id: applyWallpaper
        onExited: readWallpaper.running = true
    }
    Process {
        id: listWallpapers
        command: [root._wallpaperTool, "list", Config.wallpaper.extensions.join(","), String(Config.wallpaper.depth)].concat(Config.wallpaper.folders)
        stdout: StdioCollector {
            onStreamFinished: {
                const next = text.split("\n").filter(l => l);
                // replaced only when it changed: the panel keeps its cards otherwise
                if (next.join("\n") !== root.wallpapers.join("\n"))
                    root.wallpapers = next;
            }
        }
    }
    Process {
        id: readWallpaper
        command: [root._wallpaperTool, "current"]
        stdout: StdioCollector {
            onStreamFinished: root.wallpaper = text.trim()
        }
    }

    // ==========================================
}
