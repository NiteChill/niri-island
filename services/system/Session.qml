pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import ".."

// Shutting down: a logind delay lock so the island can say goodbye (GoodbyeMode) before the system goes,
// released as soon as it's done (or after goodbye.maxWait); a cancelled shutdown gives the island back.
Singleton {
    id: root

    // SHUTDOWN (the island's goodbye)
    // ==========================================

    // shuttingDown: logind announced a power off or a restart (PrepareForShutdown), from anywhere (the
    // launcher, systemctl, the power button). While goodbye.enabled, Sys holds a logind "delay" lock, so the
    // system waits for releaseShutdown() before going down (at most logind's InhibitDelayMaxSec, 5 s by
    // default; goodbye.maxWait releases it earlier in any case). Cancelled shutdowns take the lock again.
    readonly property bool shuttingDown: _shuttingDown
    property bool _shuttingDown: false
    property bool _shutdownReleased: false
    // the lock is held while this is true (set imperatively: a Process stops being `running` by itself
    // when it exits, which would break a binding)
    readonly property bool _holdShutdown: Config.goodbye.enabled && !_shutdownReleased
    on_HoldShutdownChanged: shutdownLock.running = _holdShutdown
    function releaseShutdown() {
        shutdownSafety.stop();
        _shutdownReleased = true;
    }
    // the lock lives as long as this process: `cat` keeps it open and ends when its input closes, so
    // the lock goes away with the shell too (a crashed shell never delays a shutdown)
    Process {
        id: shutdownLock
        command: ["systemd-inhibit", "--what=shutdown", "--mode=delay", "--who=Quickshell", "--why=Saying goodbye in the island", "cat"]
        stdinEnabled: true
        Component.onCompleted: running = root._holdShutdown
        onExited: {
            if (root._holdShutdown)
                shutdownLockRestart.start();
        }
    }
    Timer {
        id: shutdownLockRestart
        interval: Config.system.restartDelay
        onTriggered: shutdownLock.running = root._holdShutdown
    }
    // logind's signals, as they come (one line each):
    //   /org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForShutdown (true,)
    Process {
        id: shutdownEvents
        command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1", "--object-path", "/org/freedesktop/login1"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/\.PrepareForShutdown \((true|false)\b/);
                if (m)
                    root._shutdownAnnounced(m[1] === "true");
            }
        }
        onExited: shutdownEventsRestart.start()
    }
    Timer {
        id: shutdownEventsRestart
        interval: Config.system.restartDelay
        onTriggered: shutdownEvents.running = true
    }
    function _shutdownAnnounced(on) {
        _shuttingDown = on;
        if (on) {
            shutdownSafety.restart();
        } else {
            // cancelled: hold the lock again for next time
            shutdownSafety.stop();
            _shutdownReleased = false;
        }
    }
    // never keep the system waiting longer than goodbye.maxWait, whatever the island is doing
    Timer {
        id: shutdownSafety
        interval: Config.goodbye.maxWait
        onTriggered: root.releaseShutdown()
    }
}
