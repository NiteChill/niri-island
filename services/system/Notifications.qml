pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

import ".."

// The shell is the notification server: each notification goes out as `notified` (Inbox keeps them), with
// its actions, its dismissal, and the click: the app's default action, a Settings page for a system
// sender, else the sender's own window (its process chain, read at arrival) brought forward.
Singleton {
    id: root

    // NOTIFICATIONS
    // ==========================================

    // The shell is the notification daemon (org.freedesktop.Notifications). Each new notification is
    // emitted once through `notified`; Activity decides when the island shows it. The object stays live
    // (an app replacing it updates it in place) until it's dismissed, expires, or the app closes it.
    signal notified(var notification)

    // notification fields used by the UI, as plain values
    // { appName, summary, body, icon (url or ""), image (url or ""), urgency: "low"|"normal"|"critical",
    //   actions: [{ id, text }], hasDefault, timeout: ms (0 = the app didn't say) }
    function notificationInfo(n) {
        if (!n)
            return null;
        const icon = n.appIcon === "" ? "" : n.appIcon.startsWith("/") || n.appIcon.includes("://") ? n.appIcon : Quickshell.iconPath(n.appIcon, true);
        return {
            "appName": n.appName,
            "summary": n.summary,
            "body": n.body,
            "icon": icon || (n.desktopEntry !== "" ? Quickshell.iconPath(n.desktopEntry, true) : ""),
            "image": n.image,
            "urgency": n.urgency === NotificationUrgency.Critical ? "critical" : n.urgency === NotificationUrgency.Low ? "low" : "normal",
            "actions": (n.actions || []).filter(a => a.identifier !== "default").map(a => ({
                        "id": a.identifier,
                        "text": a.text
                    })),
            "hasDefault": (n.actions || []).some(a => a.identifier === "default"),
            "timeout": n.expireTimeout > 0 ? n.expireTimeout : 0
        };
    }
    // run one of the notification's actions ("default" = clicking the notification itself)
    function notificationAction(n, id) {
        const a = n ? (n.actions || []).find(x => x.identifier === id) : null;
        if (a)
            a.invoke();
    }
    // the user closed it (an already-closed notification has tracked = false, or is gone: nothing to do)
    function dismissNotification(n) {
        if (n && n.tracked)
            n.dismiss();
    }
    NotificationServer {
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: n => {
            n.tracked = true;
            root._noteSender(n);
            root.notified(n);
        }
    }

    // ---- clicking a notification: back to whatever sent it ----
    // 1. its own main action, if it has one (the app opens the conversation, the tab...);
    // 2. a system sender (notifications.open.systemApps: NetworkManager, printers...) without one: the
    //    Settings app on that page;
    // 3. the sender's window to the front (niri): the window of the process that sent it or of one of its
    //    parents (a terminal for a command run in it, like Claude Code's notify-send), else a window of
    //    the same app (its id / desktop entry / name);
    // 4. no window: the app itself is started (only for a known desktop app, without a main action).
    // The sender's process chain is read at arrival (sender-pid hint, /proc/<pid>/stat, synchronously:
    // ~1 ms; a notify-send has exited by the time you click). Plain values only, kept until it closes.
    property var _senders: ({})
    function _noteSender(n) {
        const o = Config.notifications.open;
        const pid = Number(n.hints ? n.hints["sender-pid"] : 0) || 0;
        if (!o.focusApp || pid <= 1)
            return;
        const chain = [];
        let p = pid;
        for (let i = 0; i < o.ancestors && p > 1; i++) {
            const f = statFile.createObject(root, { "path": "/proc/" + p + "/stat" });
            const t = f.text() || "";
            f.destroy();
            if (t === "")
                break;
            chain.push(p);
            // "pid (name) state ppid ...": the name can hold spaces and parentheses
            p = Number(t.slice(t.lastIndexOf(")") + 2).split(" ")[1]) || 0;
        }
        const id = n.id;
        _senders[id] = chain;
        n.closed.connect(() => delete root._senders[id]);
    }
    Component {
        id: statFile
        FileView {
            blockLoading: true
            printErrors: false   // the sender (a notify-send) may already be gone: the chain just ends there
        }
    }
    // the Settings page for a system sender, "" if it's not one
    function _systemPage(names) {
        const map = Config.notifications.open.systemApps || {};
        for (const n of names) {
            const page = map[Niri.appKey(n)];
            if (page)
                return page;
        }
        return "";
    }
    function openNotification(n) {
        if (!n)
            return;
        const o = Config.notifications.open;
        const hasDefault = (n.actions || []).some(a => a.identifier === "default");
        const names = [n.desktopEntry, n.appName].filter(x => !!x);
        const pids = (_senders[n.id] || []).slice();
        if (hasDefault)
            notificationAction(n, "default");
        const page = o.systemSettings && !hasDefault ? _systemPage(names) : "";
        if (page !== "") {
            Launcher.openSettings(page, "");
            return;
        }
        if (!o.focusApp)
            return;
        const entry = Launcher.entryFor(names);
        Niri.withWindows(windows => {
            const w = Niri.windowFor(windows, pids, names, entry);
            if (w)
                Niri.focusWindow(w.id);
            else if (!hasDefault && o.launchApp && entry)
                entry.execute();
        });
    }

    // ==========================================
}
