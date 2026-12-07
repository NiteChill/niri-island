pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window

import "../services"
import "../services/system" as Sys

// The "now playing" bars (Apple's little waveform): a few rounded bars, centred, that follow the music while it
// plays (Sys.Media.mediaLevels, from cava: bass at the left, treble at the right) and settle low when it's paused.
// Without cava they dance on their own. They only move while `running`: the owner sets it to "playing and on
// screen"; each running MediaBars counts itself in Sys.Media.mediaLevelUsers, so cava runs only while one is shown.
// Each bar sits on whole device pixels (x, width, and a height centred on the middle line): no wobble, no
// bar blurrier than its neighbours.
// Settings: media.bars (the media controls), nowPlaying.* (the music in the notch).
Item {
    id: bars

    property int count: Config.media.bars.count
    property real barWidth: Config.media.bars.width
    property real gap: Config.media.bars.gap
    property real barHeight: Config.media.bars.height
    property color tint: Sys.Media.mediaColor
    Behavior on tint {
        ColorAnimation {
            duration: Config.motion.colorFade
        }
    }
    property bool running: false
    onRunningChanged: {
        Sys.Media.mediaLevelUsers += running ? 1 : -1;
        realign();
    }
    Component.onCompleted: if (running) Sys.Media.mediaLevelUsers += 1
    Component.onDestruction: if (running) Sys.Media.mediaLevelUsers -= 1

    // real levels: bar i takes the band at the same place across the spectrum
    readonly property bool live: running && Sys.Media.mediaLevelsLive
    onLiveChanged: {
        if (live || running)
            return;
        for (let i = 0; i < row.count; i++) {
            const bar = row.itemAt(i);
            if (bar)
                bar.level = Config.media.bars.restLevel;
        }
    }
    // per cava frame, the share of the way a bar moves toward its band: 95 % of the way (3 time constants)
    // within media.bars.ease
    readonly property real follow: 1 - Math.exp(-3 * 1000 / Config.media.bars.framerate / Math.max(1, Config.media.bars.ease))
    function band(i) {
        const ls = Sys.Media.mediaLevels, n = ls.length;
        if (n === 0)
            return 0;
        return ls[count > 1 ? Math.round(i * (n - 1) / (count - 1)) : Math.floor(n / 2)];
    }

    // the window's own ratio (Screen.devicePixelRatio says 2 on the 1.25 output)
    readonly property real dpr: Window.window && Window.window.devicePixelRatio > 0 ? Window.window.devicePixelRatio : 1
    // a bar height in whole device pixels, of the same parity as the row's own height, so the bar's top and
    // bottom both land on whole pixels around the row's middle
    // how far this item sits off the window's pixel grid, undone by the bars (centred in its parent, the row
    // started half a pixel in, and every bar smeared over three pixels). Read again whenever the bars move
    // (a moving ancestor sends nothing); while the notch scales they can't be on whole pixels anyway
    property real gridDx: 0
    property real gridDy: 0
    function realign() {
        if (!Window.window)
            return;
        const p = mapToItem(null, 0, 0);
        const dx = (Math.round(p.x * dpr) - p.x * dpr) / dpr, dy = (Math.round(p.y * dpr) - p.y * dpr) / dpr;
        if (Math.abs(dx - gridDx) > 0.001)
            gridDx = dx;
        if (Math.abs(dy - gridDy) > 0.001)
            gridDy = dy;
    }
    onWidthChanged: realign()
    onHeightChanged: realign()
    onVisibleChanged: realign()
    function snapped(h) {
        const total = Math.round(height * dpr);
        const steps = Math.max(0, Math.round((h * dpr - total % 2) / 2));
        return Math.min(total, 2 * steps + total % 2) / dpr;
    }

    // the pitch and a bar's width in whole device pixels (halves round down: a 2.5 px bar draws 2, keeping a
    // gap), so every bar and every gap is the same on screen
    readonly property int pitchPx: Math.max(2, Math.round((barWidth + gap) * dpr))
    readonly property int widthPx: Math.max(1, Math.min(pitchPx - (gap > 0 ? 1 : 0), Math.ceil(barWidth * dpr - 0.5)))
    implicitWidth: ((count - 1) * pitchPx + widthPx) / dpr
    implicitHeight: barHeight

    Timer {
        id: beat
        running: bars.running && !bars.live
        repeat: true
        triggeredOnStart: true
        interval: Config.media.bars.beat
        onTriggered: {
            for (let i = 0; i < row.count; i++) {
                const bar = row.itemAt(i);
                if (bar)
                    bar.level = Config.media.bars.minLevel + Math.random() * (1 - Config.media.bars.minLevel);
            }
            bars.realign();
        }
        onRunningChanged: {
            if (running || bars.live)
                return;
            for (let i = 0; i < row.count; i++) {
                const bar = row.itemAt(i);
                if (bar)
                    bar.level = Config.media.bars.restLevel;
            }
        }
    }

    Repeater {
        id: row
        model: bars.count
        delegate: Rectangle {
            required property int index
            id: bar
            property real level: Config.media.bars.restLevel
            // live: the band, never below the paused height; each of cava's frames moves the bar part of the
            // way toward it (bars.follow: most of the way within media.bars.ease = calmer). Done per frame
            // instead of an animation: an animation kept the window redrawing at 60 fps on top of cava's
            // frames (measured 2026-11-15: 119 -> 55 CPU ticks per 9 s with the idle bars dancing)
            readonly property real liveLevel: Config.media.bars.restLevel + bars.band(index) * (1 - Config.media.bars.restLevel)
            onLiveLevelChanged: if (bars.live) {
                if (index === 0)
                    bars.realign();
                level += (liveLevel - level) * bars.follow;
            }
            Behavior on level {
                enabled: !bars.live
                NumberAnimation {
                    duration: bars.live ? Config.media.bars.ease : Config.media.bars.beat
                    easing.type: bars.live ? Easing.OutQuad : Easing.InOutSine
                }
            }
            // x and width on whole device pixels too (pitchPx / widthPx): at 1.25, 2 px bars on a 3.5 px pitch
            // fell differently on the pixel grid, some sharp and some smeared over three pixels
            x: bars.gridDx + index * bars.pitchPx / bars.dpr
            width: bars.widthPx / bars.dpr
            // whole device pixels, the same number above and below the middle line: a height in between left
            // the ends on half pixels, and the bars wobbled as they moved
            height: bars.snapped(Math.max(width, level * bars.barHeight))
            y: bars.gridDy + (Math.round(bars.height * bars.dpr) / bars.dpr - height) / 2
            radius: width / 2
            antialiasing: true
            color: bars.tint
        }
    }
}
