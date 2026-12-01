pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import ".."

// The screen's backlight: read once, then kept by our own changes (written through brightnessctl).
Singleton {
    id: root

    // BRIGHTNESS
    // ==========================================

    // brightness: { ready: bool, level: real 0-1 }
    // Read once at startup, then kept by our own changes (writes go through brightnessctl, which
    // works without root via logind). sysfs can't notify, so a change made by another program shows
    // up the next time brightness changes here; nothing polls.
    readonly property var brightness: ({
            "ready": _backlightMax > 0,
            "level": _backlightMax > 0 ? _backlightRaw / _backlightMax : 0
        })
    property string _backlight: Config.brightness.device
    property real _backlightRaw: 0
    property real _backlightMax: 0
    property real _backlightPending: -1

    // set the level (0-1), clamped to brightness.min - 1. Returns false if it was already at that limit.
    function setBrightness(level) {
        if (_backlightMax <= 0)
            return false;
        const target = Math.round(Math.max(Config.brightness.min, Math.min(1, level)) * _backlightMax);
        if (target === Math.round(_backlightRaw))
            return false;
        _backlightRaw = target;      // the UI follows right away; the write catches up
        _backlightPending = target;
        if (!setBacklight.running)
            _flushBrightness();
        return true;
    }
    function changeBrightness(direction) {
        const step = Config.brightness.step;
        return setBrightness((Math.round(brightness.level / step) + direction) * step);
    }
    // one brightnessctl at a time: a burst of key repeats / slider moves only writes the latest value
    function _flushBrightness() {
        if (_backlightPending < 0 || _backlight === "")
            return;
        setBacklight.command = ["brightnessctl", "-q", "-d", _backlight, "set", String(_backlightPending)];
        _backlightPending = -1;
        setBacklight.running = true;
    }
    Process {
        id: setBacklight
        onExited: root._flushBrightness()
    }
    // device: brightness.device, or the first backlight the kernel lists
    Process {
        id: findBacklight
        running: root._backlight === ""
        command: ["ls", "/sys/class/backlight"]
        stdout: StdioCollector {
            onStreamFinished: {
                const first = text.split("\n").find(l => l.trim() !== "");
                if (first)
                    root._backlight = first.trim();
            }
        }
    }
    FileView {
        path: root._backlight !== "" ? "/sys/class/backlight/" + root._backlight + "/max_brightness" : ""
        onLoaded: root._backlightMax = parseInt(text()) || 0
    }
    FileView {
        path: root._backlight !== "" ? "/sys/class/backlight/" + root._backlight + "/brightness" : ""
        onLoaded: root._backlightRaw = parseInt(text()) || 0
    }

    // ==========================================
}
