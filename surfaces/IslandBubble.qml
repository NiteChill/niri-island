import QtQuick
import QtQuick.Shapes

import "../services"
import "../services/system" as Sys
import "../widgets"

// The bubble beside the notch: the second live activity while two run at once (Activity.bubble: the music,
// the microphone in use), Apple's "minimal" presentation. A black circle as tall as the compact notch,
// island.bubble.gap to the notch's right, holding that activity's glyph: the music's bars in the cover's
// color, or the orange microphone.
// It buds off the notch ("mitosis", Apple's own name for it): born small inside the notch's right end
// (drawn behind it, shell.qml declares it first), it springs out to its place (island.bubble.split) while a
// liquid neck joins the two (the shapes' smooth union, island.bubble.goo) and thins until it snaps; its
// glyph fades in once it's mostly out (contentFrom). Merging back (the activity ended, or something else
// covers the notch) plays it backwards on island.bubble.merge, the glyph going first.
// A click on the music's bubble opens the player.
Item {
    id: bubble

    // the notch (shell.qml), in this item's coordinates (both sit in the window's content)
    required property Item island
    readonly property var look: Config.island.bubble

    // what it shows: the activity's kind, kept while it merges back so the glyph doesn't change as it goes
    readonly property var wanted: Activity.bubble
    property string kind: ""
    onWantedChanged: sync()
    Component.onCompleted: sync()
    function sync() {
        if (wanted) {
            kind = wanted.kind;
            merge.stop();
            if (split < 1 && !grow.running)
                grow.start();
        } else if ((split > 0 || grow.running) && !merge.running) {
            grow.stop();
            merge.start();
        }
    }
    // 0 = inside the notch, 1 = at its place (a little past it while it bounces)
    property real split: 0
    SpringAnimation {
        id: grow
        target: bubble
        property: "split"
        to: 1
        spring: Config.spring(bubble.look.split).spring
        damping: Config.spring(bubble.look.split).damping
        epsilon: 0.001
    }
    SpringAnimation {
        id: merge
        target: bubble
        property: "split"
        to: 0
        spring: Config.spring(bubble.look.merge).spring
        damping: Config.spring(bubble.look.merge).damping
        epsilon: 0.001
    }

    // ---- where ----
    // as tall as the compact notch, centred on its middle line (its top edge stays put as it grows)
    readonly property real size: Config.restHeight
    readonly property real cy: island.y + size / 2
    readonly property real notchRight: island.x + island.width
    // born at half its size, its centre inside the notch's right end; at split 1, gap to the right of it
    readonly property real d: size * (0.5 + 0.5 * Math.min(1, Math.max(0, split)))
    readonly property real cx: notchRight - size / 2 + (look.gap + size) * split
    readonly property real contentShown: Math.max(0, Math.min(1, (split - look.contentFrom) / Math.max(0.001, 1 - look.contentFrom)))
    // shown once it peeks out of the notch
    readonly property bool out: cx + d / 2 > notchRight + 0.5
    visible: out
    // the part that takes the pointer (shell.qml's input mask), in this item's coordinates
    readonly property rect area: out ? Qt.rect(cx - d / 2, cy - d / 2, d, d) : Qt.rect(0, 0, 0, 0)

    // ---- the liquid neck: the smooth union of the notch (a rounded box) and the circle (signed distances,
    // a polynomial smooth-min of reach look.goo), traced column by column (each column's half-height found
    // by bisection) only while they're close; elsewhere the two shapes are already drawn ----
    function boxDistance(px, py, cx, cy, hw, hh, r) {
        const qx = Math.abs(px - cx) - hw + r, qy = Math.abs(py - cy) - hh + r;
        return Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - r;
    }
    readonly property real gapNow: cx - d / 2 - notchRight
    readonly property bool liquid: out && look.goo > 0 && gapNow < look.goo / 2
    readonly property string gooPath: {
        if (!liquid)
            return "";
        const k = look.goo, inset = look.gooInset, step = look.gooStep;
        // the notch near its right end: a box as tall as the compact notch (its top), rounded as a pill
        const nHalfH = Math.max(0, size / 2 - inset), nHalfW = Math.max(0, island.width / 2 - inset);
        const nCx = island.x + island.width / 2, nR = nHalfH;
        const r = Math.max(0, d / 2 - inset);
        if (r <= 0 || nHalfH <= 0)
            return "";
        const field = (x, y) => {
            const a = bubble.boxDistance(x, y, nCx, bubble.cy, nHalfW, nHalfH, nR);
            const b = Math.hypot(x - bubble.cx, y - bubble.cy) - r;
            const h = Math.max(k - Math.abs(a - b), 0) / k;
            return Math.min(a, b) - h * h * k / 4;
        };
        const left = notchRight - Math.max(nR, k), right = Math.min(cx + r, cx - r + k);
        const n = v => v.toFixed(2);
        let path = "", top = [];
        const flush = () => {
            if (top.length > 1) {
                path += "M " + n(top[0][0]) + " " + n(cy - top[0][1]);
                for (let i = 1; i < top.length; i++)
                    path += " L " + n(top[i][0]) + " " + n(cy - top[i][1]);
                for (let i = top.length - 1; i >= 0; i--)
                    path += " L " + n(top[i][0]) + " " + n(cy + top[i][1]);
                path += " Z ";
            }
            top = [];
        };
        for (let x = left; x <= right + step / 2; x += step) {
            if (field(x, cy) >= 0) {
                flush();
                continue;
            }
            let lo = 0, hi = size;
            for (let i = 0; i < 14; i++) {
                const mid = (lo + hi) / 2;
                if (field(x, cy + mid) < 0)
                    lo = mid;
                else
                    hi = mid;
            }
            top.push([x, lo]);
        }
        flush();
        return path;
    }
    Shape {
        visible: bubble.liquid
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Config.island.color
            strokeColor: "transparent"
            strokeWidth: -1
            PathSvg {
                path: bubble.gooPath
            }
        }
    }

    // ---- the circle and its glyph ----
    Rectangle {
        id: circle
        x: bubble.cx - width / 2
        y: bubble.cy - height / 2
        width: bubble.d
        height: bubble.d
        radius: width / 2
        color: Config.island.color

        Item {
            anchors.centerIn: parent
            width: bubble.size
            height: bubble.size
            scale: circle.width / bubble.size
            opacity: bubble.contentShown
            visible: opacity > 0

            Icon {
                anchors.centerIn: parent
                visible: bubble.kind === "micInUse"
                width: bubble.look.iconSize
                height: bubble.look.iconSize
                name: Config.micInUse.icon
                color: Config.micInUse.color
            }
            MediaBars {
                anchors.centerIn: parent
                visible: bubble.kind === "nowPlaying"
                count: Config.nowPlaying.count
                barHeight: bubble.look.barHeight
                running: bubble.kind === "nowPlaying" && bubble.contentShown > 0 && Sys.Media.media.playing
            }
        }

        HoverHandler {
            enabled: bubble.kind === "nowPlaying"
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            enabled: bubble.kind === "nowPlaying"
            onTapped: Activity.open("media")
        }
    }
}
