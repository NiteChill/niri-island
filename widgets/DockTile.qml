import QtQuick
import QtQuick.Effects

import "../services"

// One icon of the dock (surfaces/Dock.qml places it and gives it its size, which magnification changes):
// the app's icon, darkened while pressed (dock.pressDim), the running dot under it (dock.indicator.*), its
// bounce (dock.bounce.*: hops while the app launches, a few higher ones when it asks for attention) and its
// reflection in the glass under it (dock.reflection.*: a mirrored copy drawn into `reflectionLayer`, which
// clips and fades it).
Item {
    id: tile

    readonly property var look: Config.dock

    // the icon's file ("" = dock.fallbackIcon, drawn in white)
    property string source: ""
    property bool isRunning: false
    property bool isLaunching: false
    property bool isUrgent: false
    property bool pressed: false
    // where the running dot's middle sits, in this item's coordinates (just above the glass's bottom edge)
    property real dotY: height
    // the reflections' layer (an item clipped to the glass under the icons) and the icons' baseline in it
    property Item reflectionLayer: null
    property real iconLine: 0
    // this tile's x in the reflections' layer
    property real reflectionX: 0

    readonly property real decodeSize: Math.ceil(Math.max(look.iconSize, look.magnification.size) * (Window.window ? Window.window.devicePixelRatio : 1))
    // how high it is off the dock now (px)
    property real bounce: 0

    // ---- the icon ----
    Image {
        id: icon
        width: tile.width
        height: tile.height
        y: -tile.bounce
        visible: tile.source !== "" && status !== Image.Error
        source: tile.source
        // decoded once at the magnified size, in device pixels (sharp at every size in between)
        sourceSize.width: tile.decodeSize
        sourceSize.height: tile.decodeSize
        smooth: true
        mipmap: true
        asynchronous: true
        layer.enabled: tile.pressed && tile.look.pressDim > 0
        layer.effect: MultiEffect {
            brightness: -tile.look.pressDim
        }
    }
    Icon {
        visible: !icon.visible
        name: tile.look.fallbackIcon
        color: Config.colors.text
        width: tile.width * tile.look.fallbackScale
        height: width
        x: (tile.width - width) / 2
        y: (tile.height - height) / 2 - tile.bounce
    }

    // ---- running ----
    Rectangle {
        width: tile.look.indicator.size
        height: width
        radius: width / 2
        x: (tile.width - width) / 2
        y: tile.dotY - height / 2
        color: tile.look.indicator.color
        opacity: tile.isRunning ? tile.look.indicator.opacity : 0
        Behavior on opacity {
            NumberAnimation {
                duration: tile.look.indicator.fade
                easing.type: Easing.OutCubic
            }
        }
    }

    // ---- its reflection: the icon upside down under the baseline, moving down as the icon hops up ----
    Image {
        parent: tile.reflectionLayer
        visible: tile.look.reflection.enabled && icon.visible && tile.reflectionLayer !== null && tile.visible
        opacity: tile.look.reflection.opacity * tile.opacity
        source: tile.source
        sourceSize: icon.sourceSize
        smooth: true
        mipmap: true
        asynchronous: true
        width: tile.width
        height: tile.height
        x: tile.reflectionX
        y: tile.iconLine + tile.bounce + tile.look.reflection.gap
        // flipped in place (around its middle)
        transform: Scale {
            origin.y: tile.height / 2
            yScale: -1
        }
    }

    // ---- bounces ----
    // launching: hops until the first window shows (each hop ends where it started: alwaysRunToEnd)
    SequentialAnimation {
        running: tile.isLaunching
        loops: Animation.Infinite
        alwaysRunToEnd: true
        NumberAnimation {
            target: tile
            property: "bounce"
            from: 0
            to: tile.look.bounce.height
            duration: tile.look.bounce.duration / 2
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: tile
            property: "bounce"
            to: 0
            duration: tile.look.bounce.duration / 2
            easing.type: Easing.InQuad
        }
    }
    // asking for attention (a window marked urgent): dock.bounce.attentionCount higher hops
    SequentialAnimation {
        id: attention
        loops: tile.look.bounce.attentionCount
        NumberAnimation {
            target: tile
            property: "bounce"
            from: 0
            to: tile.look.bounce.attentionHeight
            duration: tile.look.bounce.attentionDuration / 2
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: tile
            property: "bounce"
            to: 0
            duration: tile.look.bounce.attentionDuration / 2
            easing.type: Easing.InQuad
        }
    }
    onIsUrgentChanged: if (isUrgent && !isLaunching)
        attention.restart()
}
