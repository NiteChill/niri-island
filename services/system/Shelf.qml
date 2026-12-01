pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import ".."

// The notch's shelf (shelf.folder, bin/shelf): its files with their previews, adding (dropped files,
// links), keeping screenshots, removing; finding a screenshot's file from niri's notification; and handing
// files to other apps by drag and drop (file transfer portal keys, for sandboxed apps).
Singleton {
    id: root

    // SCREENSHOTS (niri's "Screenshot captured": the screenshot card, the shelf)
    // ==========================================

    // screenshots: the pictures in screenshot.folder, newest first: [{ path, time (ms since 1970), width,
    // height (0 = unknown) }], read when the panel opens by bin/screenshots (one short process: sizes from
    // the files' headers, nothing decoded; nothing while it's closed). Replaced only when it changed.
    // ---- the shelf: the folder the notch holds files in (shelf.folder; bin/shelf) ----
    // shelf: [{ path, name, time (ms), width, height (the preview's), preview (a picture path, "" = none:
    // the file type's icon), mime, icon (the file type's theme icon) }], newest first. Read when the shelf
    // opens and after each change made here (nothing watches the folder).
    property var shelf: []
    readonly property string shelfFolder: Desktop.expandHome(Config.shelf.folder)
    readonly property string _shelfTool: Desktop.shellFile("bin/shelf")
    property bool _shelfAgain: false
    function refreshShelf() {
        if (listShelf.running)
            _shelfAgain = true;
        else
            listShelf.running = true;
    }
    // things dropped on the notch (file:// or http(s):// addresses): copied / downloaded into the folder;
    // once there, shelfFocus names the first one (the shelf opens on it) and shelfAdded is emitted
    property string shelfFocus: ""
    signal shelfAdded(string path)
    // when something was last put on the shelf (ms; a drop or a screenshot): a click on the notch opens
    // the shelf for a little while after (Activity.openNotch)
    property double shelfTouched: 0
    function shelfAdd(urls) {
        const list = (urls || []).map(u => String(u)).filter(u => /^(file|https?):\/\//.test(u));
        if (list.length === 0)
            return;
        const proc = shelfProc.createObject(root, {
            "command": [_shelfTool, "add", shelfFolder].concat(list),
            "reports": true
        });
        proc.running = true;
    }
    // a screenshot (shelf.keepScreenshots): hard-linked into the folder
    function shelfKeep(path) {
        if (!Config.shelf.keepScreenshots || !path)
            return;
        const proc = shelfProc.createObject(root, {
            "command": [_shelfTool, "keep", shelfFolder, path]
        });
        proc.running = true;
    }
    // off the shelf: to the trash (shelf.removeCommand), never deleted outright
    function shelfRemove(path) {
        // off the list at once (the trash and the next read take a moment)
        shelf = shelf.filter(s => s.path !== path);
        const proc = shelfProc.createObject(root, {
            "command": Desktop.withPath(Config.shelf.removeCommand, path)
        });
        proc.running = true;
    }
    Component {
        id: shelfProc
        Process {
            id: sp
            property bool reports: false
            stdout: StdioCollector {
                onStreamFinished: {
                    const first = text.split("\n").find(l => l.startsWith("/")) || "";
                    if (first !== "")
                        root.shelfTouched = Date.now();
                    if (sp.reports && first !== "") {
                        // on the shelf at once (its type's icon comes with the next read, its preview after)
                        if (!root.shelf.some(s => s.path === first))
                            root.shelf = [{
                                    "path": first,
                                    "name": first.slice(first.lastIndexOf("/") + 1),
                                    "time": Date.now(),
                                    "width": 0,
                                    "height": 0,
                                    "preview": "",
                                    "mime": "",
                                    "icon": ""
                                }].concat(root.shelf);
                        root.shelfFocus = first;
                        root.shelfAdded(first);
                    }
                    root.refreshShelf();
                    sp.destroy();
                }
            }
        }
    }
    // The list comes at once with the thumbnails already made (--cached); the missing ones are made
    // afterwards (bin/shelf thumbnails, a PDF's takes a second), then the folder is read again. Waiting for
    // them left a just-dropped file off the shelf for that second.
    Process {
        id: shelfThumbnails
        command: [root._shelfTool, "thumbnails", root.shelfFolder]
        stdout: StdioCollector {
            onStreamFinished: {
                if (Number(text) > 0)
                    root.refreshShelf();
            }
        }
    }
    Process {
        id: listShelf
        command: [root._shelfTool, "list", root.shelfFolder, "--cached"]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = [];
                for (const l of text.split("\n")) {
                    const f = l.split("\t");
                    if (f.length < 7)
                        continue;
                    const path = f[3];
                    next.push({
                        "path": path,
                        "name": path.slice(path.lastIndexOf("/") + 1),
                        "time": Math.round(Number(f[0]) * 1000),
                        "width": Number(f[1]) || 0,
                        "height": Number(f[2]) || 0,
                        "preview": f[4],
                        "mime": f[5],
                        // the file type's icon, found by bin/shelf in the icon theme (Quickshell's own lookup
                        // doesn't know the desktop's theme: it found no type icons)
                        "icon": f[6] !== "" ? "file://" + f[6].split("/").map(encodeURIComponent).join("/") : ""
                    });
                }
                if (JSON.stringify(next) !== JSON.stringify(root.shelf))
                    root.shelf = next;
            }
        }
        onExited: {
            if (root._shelfAgain) {
                root._shelfAgain = false;
                Qt.callLater(() => listShelf.running = true);
            } else if (!shelfThumbnails.running)
                shelfThumbnails.running = true;
        }
    }
    Component.onCompleted: refreshShelf()

    // Handing a file to another app by drag and drop (a picture dragged out of the island): sandboxed apps
    // (a Flatpak browser, which can only read Downloads) can't open a path we give them, so the file also
    // goes through the desktop's file transfer portal, like Files does: offerFile(path) gets a key for it
    // (transferKeys[path], a moment later), dropped as application/vnd.portal.filetransfer; the app gets
    // its own readable copy of the file. bin/shelf transfer runs only while `fileTransfer` (the shelf
    // binds it while on screen); the keys last as long as it runs.
    property bool fileTransfer: false
    property var transferKeys: ({})
    property var _transferQueue: []
    function offerFile(path) {
        if (!path || transferKeys[path] || _transferQueue.indexOf(path) >= 0)
            return;
        _transferQueue.push(path);
        if (transferProc.running && transferProc.ready)
            _flushTransfers();
    }
    function _flushTransfers() {
        for (const path of _transferQueue)
            transferProc.write(path + "\n");
        _transferQueue = [];
    }
    Process {
        id: transferProc
        property bool ready: false
        command: [root._shelfTool, "transfer"]
        running: root.fileTransfer
        stdinEnabled: true
        onStarted: {
            ready = true;
            root._flushTransfers();
        }
        onRunningChanged: if (!running) {
            ready = false;
            root.transferKeys = {};
            root._transferQueue = [];
        }
        stdout: SplitParser {
            onRead: line => {
                const tab = line.indexOf("\t");
                if (tab <= 0 || line.startsWith("error"))
                    return;
                const keys = Object.assign({}, root.transferKeys);
                keys[line.slice(tab + 1)] = line.slice(0, tab);
                root.transferKeys = keys;
            }
        }
    }

    // ---- screenshots: niri says "Screenshot captured" with a notification (screenshot.summaries) ----
    // the picture's path from the notification (its image, else an icon given as a file path), "" if none
    function screenshotPath(n) {
        if (!n || Config.screenshot.summaries.indexOf(n.summary) < 0)
            return "";
        for (const s of [n.image || "", n.appIcon || ""]) {
            // a file:// address is percent-encoded; a plain path is used as it is (a "%" in a name stays)
            const f = s.startsWith("file://") ? decodeURIComponent(s.slice(7)) : s;
            if (f.startsWith("/"))
                return f;
        }
        return "";
    }
    // done(path, width, height): the screenshot's file (the notification's, else the newest file saved in
    // screenshot.folder in the last screenshot.recent seconds; "" = none: show it as a plain notification)
    // and its size in pixels (0 x 0 when unknown), read from its header by `file` (one short process, no
    // decoding: the island takes the picture's shape before it opens)
    function findScreenshot(n, done) {
        const proc = shotProc.createObject(root, {
            "command": ["sh", "-c", "p=$1; [ -n \"$p\" ] || p=$(find \"$2\" -maxdepth 1 -type f -newermt \"-$3 seconds\" -printf '%T@ %p\\n' 2>/dev/null | sort -n | tail -n 1 | cut -d' ' -f2-); [ -f \"$p\" ] || exit 0; echo \"$p\"; file -b -- \"$p\"", "sh", screenshotPath(n), Desktop.expandHome(Config.screenshot.folder), String(Config.screenshot.recent)],
            "done": done
        });
        proc.running = true;
    }
    Component {
        id: shotProc
        Process {
            id: p
            property var done
            stdout: StdioCollector {
                onStreamFinished: {
                    const lines = text.split("\n");
                    const m = /(\d+)\s*x\s*(\d+)/.exec(lines[1] || "");
                    p.done(lines[0] || "", m ? Number(m[1]) : 0, m ? Number(m[2]) : 0);
                    p.destroy();
                }
            }
        }
    }

    // open a web address in the default browser (the launcher's web search)
    // Opens a link in the browser, then brings the browser forward (search.web.focusBrowser): a running
    // browser opens it in a tab of a window that may sit on another workspace or behind, so it looked like
    // nothing had happened. The default browser (search.web.browserCommand: its desktop file) is matched
    // against niri's windows like a notification's app (windowFor); not running = its new window
    // takes the focus by itself.
}
