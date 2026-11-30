import QtQuick

import "../services"

// One piece of the Control Center (QuickSettingsMode), macOS Tahoe's look: a floating piece of glass of its
// own (niri blurs behind it: Frost; frosted fill; GlassRim edge), no card behind the pieces. Its corner:
// a capsule for anything one cell tall (the tiles, the round buttons, the sliders), quickSettings.cc.corner
// for the bigger ones (Now Playing). `lit`: the keyboard's spot is on it (a light wash). Content: children.
// It pops out of the bar's icon (Liquid Glass: a menu "pops open" out of its button): `shown` going true,
// after a delay growing with its distance from `origin` (the icon, in its parent's coordinates;
// quickSettings.cc.pop.stagger), it springs from pop.from around that point (pop.spring); going false,
// it's drawn back in (pop.retract ms, no bounce). Its blur only once it's whole (the blur can't scale).
Item {
    id: module

    property bool lit: false
    // a solid white fill instead of the glass (a round button that's on)
    property bool solid: false
    default property alias content: holder.data
    readonly property var look: Config.quickSettings.cc
    // ---- popping out of the icon ----
    property bool shown: true
    property point origin: Qt.point(0, 0)
    property real pop: 0
    readonly property real delay: Math.hypot(x + width / 2 - origin.x, y + height / 2 - origin.y) * look.pop.stagger / 100
    onShownChanged: {
        retract.stop();
        grow.stop();
        if (shown) {
            wait.interval = delay;
            wait.restart();
        } else {
            wait.stop();
            retract.start();
        }
    }
    Component.onCompleted: if (shown)
        pop = 1
    Timer {
        id: wait
        onTriggered: grow.start()
    }
    SpringAnimation {
        id: grow
        target: module
        property: "pop"
        to: 1
        spring: Config.spring(module.look.pop.spring).spring
        damping: Config.spring(module.look.pop.spring).damping
        epsilon: 0.002
    }
    NumberAnimation {
        id: retract
        target: module
        property: "pop"
        to: 0
        duration: module.look.pop.retract
        easing.type: Easing.OutCubic
    }
    transform: Scale {
        origin.x: module.origin.x - module.x
        origin.y: module.origin.y - module.y
        xScale: module.look.pop.from + (1 - module.look.pop.from) * module.pop
        yScale: module.look.pop.from + (1 - module.look.pop.from) * module.pop
    }
    opacity: Math.min(1, module.pop / module.look.pop.fadeBy)
    readonly property real corner: height <= look.cell + 0.5 ? height / 2 : Math.min(look.corner, height / 2)

    Frost {
        anchors.fill: parent
        radius: module.corner
        active: module.pop >= module.look.pop.blurAbove
    }
    Rectangle {
        anchors.fill: parent
        radius: module.corner
        color: module.solid ? Config.colors.text : Config.frosted(Config.theme.surface)
        Behavior on color {
            ColorAnimation {
                duration: Config.motion.colorFade
            }
        }
    }
    GlassRim {
        anchors.fill: parent
        radius: module.corner
    }
    Rectangle {
        anchors.fill: parent
        radius: module.corner
        color: palette.windowText
        opacity: module.lit ? Config.panel.list.selectedOpacity : 0
        Behavior on opacity {
            NumberAnimation {
                duration: Config.motion.hoverFade
            }
        }
    }
    Item {
        id: holder
        anchors.fill: parent
    }
}
