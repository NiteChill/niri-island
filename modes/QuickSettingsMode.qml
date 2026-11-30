pragma ComponentBehavior: Bound

import QtQuick

import "../services"
import "../island"
import "../widgets"

// Quick settings dropdown (the bar's Control Center icon, Mod+S = `qs ipc call island toggle quickSettings`,
// or the launcher), laid out like macOS Tahoe's Control Center (measured on Apple's support screenshot,
// 2026-11-30; the user chose it over the row of round switches kept since 2026-11-25): floating pieces of
// glass with no card behind them (its own surface, ControlCenter.qml; each a CcModule, blurred on its own), on a grid of 4 columns of
// quickSettings.cc.cell with cc.gap between:
//   Wi-Fi      (2 wide)  | Now Playing (2 x 2: the cover, the title, previous / play / next)
//   Bluetooth  (2 wide)  |
//   Focus      (2 wide)  | microphone (round) | energy mode (round)
//   Display    (4 wide slider, only with a backlight)
//   Sound      (4 wide slider; the button at its right end unfolds the outputs under it)
// A wide tile: a circle with the glyph (white with the glyph in the accent when on, glass when off: a
// click on it toggles), the name in bold over its state in grey (a click there opens the Wi-Fi / Bluetooth
// menu; Focus toggles). The microphone button is white while live; the energy mode button shows the mode
// in use and opens the battery menu (its Energy Mode list).
// Keyboard: one spot lit at a time (a light wash on its piece): arrows / Tab move through the pieces in
// reading order (Left / Right change the level on a slider), Space toggles (on Sound: mute), Enter opens
// what a click on the text opens. Keys go through handleKey(event) (a test drives it with plain
// { key, accepted } objects: never real keys).
IslandMode {
    id: mode

    readonly property var layout: Config.quickSettings
    readonly property var cc: Config.quickSettings.cc
    launcher: Config.quickSettings.launcher
    trOverride: Config.quickSettings.transition
    keyTarget: mode
    // no card: the pieces are the glass (it has its own surface, ControlCenter.qml)
    // the bar's Control Center icon, in this mode's coordinates (the surface sets it): the pieces pop out of
    // it and are drawn back into it (CcModule)
    readonly property point iconOrigin: island && island.iconPoint !== undefined ? island.iconPoint : Qt.point(width / 2, 0)
    onActiveChanged: {
        if (!active)
            return;
        keySpot = 0;
        // opened from the keyboard (launcher, shortcut): the first piece is lit at once
        keyShown = !!island && island.keyboardOpened;
    }
    onOnScreenChanged: {
        if (onScreen)
            return;
        keyShown = false;
        outputsOpen = false;
    }

    // ---- the grid ----
    readonly property real unit: cc.cell
    readonly property real gap: cc.gap
    function colX(c) {
        return c * (unit + gap);
    }
    function rowY(r) {
        return r * (unit + gap);
    }
    function span(n) {
        return n * unit + (n - 1) * gap;
    }
    readonly property bool hasDisplay: Sys.brightness.ready
    readonly property int sliderRows: hasDisplay ? 2 : 1
    // the sound outputs, unfolded under the Sound slider
    property bool outputsOpen: false
    readonly property var outputs: Sys.audioOutputs
    readonly property real outputsHeight: outputsOpen && outputs.length > 0 ? gap + 2 * cc.outputsPadding + outputs.length * layout.outputs.rowHeight : 0
    readonly property real gridHeight: rowY(3 + sliderRows) - gap

    implicitWidth: span(4)
    implicitHeight: gridHeight + outputsHeight

    // ---- keyboard ----
    readonly property var spots: ["wifi", "bluetooth", "media", "focus", "mic", "power"].concat(hasDisplay ? ["brightness"] : [], ["volume"])
    property int keySpot: 0
    property bool keyShown: false
    readonly property string spot: keyShown ? spots[Math.min(keySpot, spots.length - 1)] : ""
    function nudge(kind, dir) {
        const moved = kind === "volume" ? Sys.changeVolume(dir) : Sys.changeBrightness(dir);
        if (!moved)
            Activity.bumped(kind, dir);
    }
    function toggle(name) {
        if (name === "wifi")
            Sys.setWifiEnabled(!Sys.wifi.enabled);
        else if (name === "bluetooth" && Sys.bluetooth.available)
            Sys.setBluetoothEnabled(!Sys.bluetooth.enabled);
        else if (name === "focus")
            Activity.setDoNotDisturb(!Activity.doNotDisturb);
        else if (name === "mic" && Sys.audio.micReady)
            Sys.toggleMicMute();
        else if (name === "media")
            Sys.mediaPlayPause();
        else if (name === "volume")
            Sys.toggleMute();
        else if (name === "power")
            openMenu("battery");
    }
    function openMenu(name) {
        mode.holdKeyboard();
        mode.requestState(name);
    }
    function enter(name) {
        if (name === "wifi" || name === "bluetooth")
            openMenu(name);
        else if (name === "volume")
            outputsOpen = !outputsOpen;
        else
            toggle(name);
    }
    Keys.onPressed: event => handleKey(event)
    function handleKey(event) {
        const k = event.key;
        const nav = [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Tab, Qt.Key_Backtab].indexOf(k) >= 0;
        if (nav && !keyShown) {
            keyShown = true;
            event.accepted = true;
            return;
        }
        const slider = spot === "volume" || spot === "brightness";
        if ((k === Qt.Key_Left || k === Qt.Key_Right) && slider)
            nudge(spot, k === Qt.Key_Left ? -1 : 1);
        else if (k === Qt.Key_Right || k === Qt.Key_Down || k === Qt.Key_Tab)
            keySpot = (keySpot + 1) % spots.length;
        else if (k === Qt.Key_Left || k === Qt.Key_Up || k === Qt.Key_Backtab)
            keySpot = (keySpot + spots.length - 1) % spots.length;
        else if (k === Qt.Key_Space && keyShown)
            toggle(spot);
        else if ((k === Qt.Key_Return || k === Qt.Key_Enter) && keyShown)
            enter(spot);
        else
            return;
        event.accepted = true;
    }

    // ---- a wide tile: the circle (toggles), the name over its state (opens / toggles) ----
    component Tile: CcModule {
        id: tile
        property string icon
        property string title
        property string state
        property bool on: false
        property bool available: true
        property color glyphOn: Config.colors.accent
        signal circleClicked
        signal textClicked
        Rectangle {
            id: circle
            x: (tile.height - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            width: tile.look.circle
            height: width
            radius: width / 2
            color: tile.on ? Config.colors.text : Qt.alpha(Config.colors.text, tile.look.circleOffOpacity)
            opacity: tile.available ? 1 : Config.panel.menu.disabledOpacity
            Behavior on color {
                ColorAnimation {
                    duration: Config.motion.colorFade
                }
            }
            Icon {
                anchors.centerIn: parent
                width: tile.look.glyph
                height: width
                name: tile.icon
                color: tile.on ? tile.glyphOn : Config.colors.text
            }
            HoverHandler {
                cursorShape: tile.available ? Qt.PointingHandCursor : Qt.ArrowCursor
            }
            TapHandler {
                enabled: tile.available
                onTapped: tile.circleClicked()
            }
        }
        Item {
            anchors.left: circle.right
            anchors.leftMargin: tile.look.textGap
            anchors.right: parent.right
            anchors.rightMargin: tile.look.textEnd
            height: parent.height
            StyledText {
                id: tileTitle
                width: parent.width
                y: (parent.height - implicitHeight - tileState.implicitHeight) / 2
                // a long name takes two lines, like Apple's "Do Not / Disturb"
                wrapMode: Text.WordWrap
                maximumLineCount: tile.look.titleLines
                lineHeight: tile.look.titleLineHeight
                elide: Text.ElideRight
                font.pixelSize: tile.look.titleSize
                font.weight: tile.look.titleWeight
                text: tile.title
            }
            StyledText {
                id: tileState
                anchors.top: tileTitle.bottom
                width: parent.width
                elide: Text.ElideRight
                font.pixelSize: tile.look.stateSize
                color: palette.placeholderText
                text: tile.state
            }
            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
                onTapped: tile.textClicked()
            }
        }
    }

    // ---- a round button ----
    component Round: CcModule {
        id: round
        property string icon
        property bool on: false
        property bool available: true
        signal clicked
        solid: on
        Icon {
            anchors.centerIn: parent
            width: round.look.glyph
            height: width
            name: round.icon
            color: round.on ? Config.colors.accent : Config.colors.text
            opacity: round.available ? 1 : Config.panel.menu.disabledOpacity
        }
        HoverHandler {
            cursorShape: round.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        }
        TapHandler {
            enabled: round.available
            onTapped: round.clicked()
        }
    }

    // ---- a level: the name over a slider, a glyph at each end ----
    component Level: CcModule {
        id: level
        property string kind: "volume"
        property string title
        property string lowIcon
        property string highIcon
        // room at the right end (the outputs button)
        property real endRoom: 0
        readonly property bool isVolume: kind === "volume"
        StyledText {
            x: level.look.sliderPadding
            y: level.look.sliderTitleTop
            font.pixelSize: level.look.titleSize
            font.weight: level.look.titleWeight
            text: level.title
        }
        Item {
            x: level.look.sliderPadding
            width: level.width - 2 * level.look.sliderPadding - level.endRoom
            y: level.look.sliderRowTop
            height: level.look.glyphSmall
            Icon {
                id: low
                anchors.verticalCenter: parent.verticalCenter
                width: level.look.glyphSmall
                height: width
                name: level.lowIcon
                color: Config.colors.text
            }
            LevelSlider {
                anchors.left: low.right
                anchors.leftMargin: level.look.sliderGlyphGap
                anchors.right: high.left
                anchors.rightMargin: level.look.sliderGlyphGap
                anchors.verticalCenter: parent.verticalCenter
                height: level.look.sliderHeight
                value: level.isVolume ? Sys.audio.volume : Sys.brightness.level
                maximum: level.isVolume ? Config.volume.max : 1
                step: level.isVolume ? Config.volume.step : Config.brightness.step
                dimmed: level.isVolume && Sys.audio.muted
                onMoved: v => {
                    if (level.isVolume)
                        Sys.setVolume(v);
                    else
                        Sys.setBrightness(v);
                    Activity.feedback(level.kind);
                }
            }
            Icon {
                id: high
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: level.look.glyphSmall
                height: width
                name: level.highIcon
                color: Config.colors.text
            }
        }
    }

    // ---- the pieces ----
    Tile {
        shown: mode.active
        origin: mode.iconOrigin
        x: mode.colX(0)
        y: mode.rowY(0)
        width: mode.span(2)
        height: mode.unit
        lit: mode.spot === "wifi"
        icon: mode.layout.wifi.icon
        title: mode.cc.wifiTitle
        state: !Sys.wifi.enabled ? mode.layout.offText : Sys.wifi.connected ? Sys.wifi.ssid : mode.layout.onText
        on: Sys.wifi.enabled
        onCircleClicked: mode.toggle("wifi")
        onTextClicked: mode.requestState("wifi")
    }
    Tile {
        shown: mode.active
        origin: mode.iconOrigin
        x: mode.colX(0)
        y: mode.rowY(1)
        width: mode.span(2)
        height: mode.unit
        lit: mode.spot === "bluetooth"
        icon: mode.layout.bluetooth.icon
        title: mode.cc.bluetoothTitle
        state: !Sys.bluetooth.available ? mode.layout.missingText : !Sys.bluetooth.enabled ? mode.layout.offText : Sys.bluetooth.connected ? Sys.bluetooth.name : mode.layout.onText
        available: Sys.bluetooth.available
        on: Sys.bluetooth.enabled
        onCircleClicked: mode.toggle("bluetooth")
        onTextClicked: mode.requestState("bluetooth")
    }
    // Now Playing: the cover, the title (or "Not Playing"), the controls
    CcModule {
        shown: mode.active
        origin: mode.iconOrigin
        id: nowPlaying
        x: mode.colX(2)
        y: mode.rowY(0)
        width: mode.span(2)
        height: mode.span(2)
        lit: mode.spot === "media"
        MediaCover {
            x: mode.cc.nowPlaying.padding
            y: mode.cc.nowPlaying.padding
            width: mode.cc.nowPlaying.cover
            height: width
            iconSize: width * Config.nowPlaying.noteScale
            radius: Config.inner(nowPlaying.corner, mode.cc.nowPlaying.padding, width)
            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
                onTapped: Activity.open("media")
            }
        }
        StyledText {
            x: mode.cc.nowPlaying.padding
            width: parent.width - 2 * mode.cc.nowPlaying.padding
            y: mode.cc.nowPlaying.titleTop
            elide: Text.ElideRight
            font.pixelSize: mode.cc.titleSize
            font.weight: mode.cc.titleWeight
            text: Sys.media.active && Sys.media.title !== "" ? Sys.media.title : mode.cc.nowPlaying.nothingText
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - mode.cc.nowPlaying.padding - height
            spacing: mode.cc.nowPlaying.controlsGap
            Repeater {
                model: [
                    { "icon": mode.cc.nowPlaying.previousIcon, "flip": false, "act": "previous", "able": Sys.media.canPrevious },
                    { "icon": Sys.media.playing ? Config.media.icons.pause : Config.media.icons.play, "flip": false, "act": "play", "able": Sys.media.canPlayPause },
                    { "icon": mode.cc.nowPlaying.nextIcon, "flip": false, "act": "next", "able": Sys.media.canNext }
                ]
                delegate: Item {
                    id: control
                    required property var modelData
                    width: mode.cc.nowPlaying.controlSize
                    height: width
                    Icon {
                        anchors.fill: parent
                        name: control.modelData.icon
                        color: Config.colors.text
                        opacity: control.modelData.able ? 1 : Config.media.controls.unavailableOpacity
                        // previous: the skip glyph turned around
                        transform: Scale {
                            origin.x: control.width / 2
                            xScale: control.modelData.flip ? -1 : 1
                        }
                    }
                    HoverHandler {
                        cursorShape: control.modelData.able ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }
                    TapHandler {
                        enabled: control.modelData.able
                        onTapped: control.modelData.act === "previous" ? Sys.mediaPrevious() : control.modelData.act === "next" ? Sys.mediaNext() : Sys.mediaPlayPause()
                    }
                }
            }
        }
    }
    Tile {
        shown: mode.active
        origin: mode.iconOrigin
        x: mode.colX(0)
        y: mode.rowY(2)
        width: mode.span(2)
        height: mode.unit
        lit: mode.spot === "focus"
        icon: mode.layout.focus.icon
        title: mode.cc.focusTitle
        state: Activity.doNotDisturb ? mode.layout.onText : mode.layout.offText
        on: Activity.doNotDisturb
        glyphOn: mode.cc.focusColor
        onCircleClicked: mode.toggle("focus")
        onTextClicked: mode.toggle("focus")
    }
    // the microphone: white while live, glass when muted (its glyph crossed out)
    Round {
        shown: mode.active
        origin: mode.iconOrigin
        x: mode.colX(2)
        y: mode.rowY(2)
        width: mode.unit
        height: mode.unit
        lit: mode.spot === "mic"
        icon: Sys.audio.micMuted ? Config.microphone.mutedIcon : Config.microphone.icon
        on: Sys.audio.micReady && !Sys.audio.micMuted
        available: Sys.audio.micReady
        onClicked: mode.toggle("mic")
    }
    // the energy mode in use; opens the battery menu (its Energy Mode list)
    Round {
        shown: mode.active
        origin: mode.iconOrigin
        x: mode.colX(3)
        y: mode.rowY(2)
        width: mode.unit
        height: mode.unit
        lit: mode.spot === "power"
        icon: Sys.battery.profile === "powerSaver" ? mode.layout.power.saverIcon : Sys.battery.profile === "performance" ? mode.layout.power.performanceIcon : mode.layout.power.balancedIcon
        on: Sys.battery.profile !== "balanced"
        onClicked: mode.openMenu("battery")
    }
    Level {
        shown: mode.active
        origin: mode.iconOrigin
        visible: mode.hasDisplay
        x: mode.colX(0)
        y: mode.rowY(3)
        width: mode.span(4)
        height: mode.unit
        lit: mode.spot === "brightness"
        kind: "brightness"
        title: mode.cc.displayTitle
        lowIcon: mode.cc.displayLowIcon
        highIcon: mode.cc.displayHighIcon
    }
    Level {
        shown: mode.active
        origin: mode.iconOrigin
        id: sound
        x: mode.colX(0)
        y: mode.rowY(3 + mode.sliderRows - 1)
        width: mode.span(4)
        height: mode.unit
        lit: mode.spot === "volume"
        kind: "volume"
        title: mode.cc.soundTitle
        lowIcon: mode.cc.soundLowIcon
        highIcon: mode.cc.soundHighIcon
        endRoom: mode.outputs.length > 0 ? mode.cc.outputsButton + mode.cc.sliderGlyphGap : 0
        // the outputs: a round button at the right end, unfolding them under the slider
        Rectangle {
            visible: mode.outputs.length > 0
            anchors.right: parent.right
            anchors.rightMargin: (sound.height - height) / 2
            anchors.verticalCenter: parent.verticalCenter
            width: mode.cc.outputsButton
            height: width
            radius: width / 2
            color: mode.outputsOpen ? Config.colors.text : Qt.alpha(Config.colors.text, mode.cc.circleOffOpacity)
            Icon {
                anchors.centerIn: parent
                width: mode.cc.glyphSmall
                height: width
                name: mode.cc.outputsIcon
                color: mode.outputsOpen ? Config.colors.accent : Config.colors.text
            }
            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
                onTapped: mode.outputsOpen = !mode.outputsOpen
            }
        }
    }
    // the outputs, one row each (a click picks it; a blue check on the one in use)
    CcModule {
        shown: mode.active
        origin: mode.iconOrigin
        visible: mode.outputsHeight > 0
        y: mode.gridHeight + mode.gap
        width: mode.span(4)
        height: Math.max(0, mode.outputsHeight - mode.gap)
        Repeater {
            model: mode.outputsOpen ? mode.outputs : []
            delegate: Item {
                id: output
                required property int index
                required property var modelData
                x: mode.cc.outputsPadding
                y: mode.cc.outputsPadding + index * mode.layout.outputs.rowHeight
                width: parent.width - 2 * mode.cc.outputsPadding
                height: mode.layout.outputs.rowHeight
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: palette.windowText
                    opacity: outputHover.hovered ? Config.panel.list.selectedOpacity : 0
                }
                StyledText {
                    x: mode.layout.outputs.indent
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 2 * mode.layout.outputs.indent - Config.panel.list.checkSize
                    elide: Text.ElideMiddle
                    text: output.modelData.description
                }
                Icon {
                    visible: output.modelData.active
                    anchors.right: parent.right
                    anchors.rightMargin: mode.layout.outputs.indent
                    anchors.verticalCenter: parent.verticalCenter
                    width: Config.panel.list.checkSize
                    height: width
                    name: Config.panel.list.checkIcon
                    color: Config.colors.accent
                }
                HoverHandler {
                    id: outputHover
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler {
                    onTapped: Sys.setAudioOutput(output.modelData.name)
                }
            }
        }
    }
}
