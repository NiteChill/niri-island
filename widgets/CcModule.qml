import QtQuick

import "../services"

// One piece of the Control Center (QuickSettingsMode), macOS Tahoe's look: a floating piece of glass of its
// own (niri blurs behind it: Frost; frosted fill; GlassRim edge), no card behind the pieces. Its corner:
// a capsule for anything one cell tall (the tiles, the round buttons, the sliders), quickSettings.cc.corner
// for the bigger ones (Now Playing). `lit`: the keyboard's spot is on it (a light wash). Content: children.
// It pops out of the bar's icon (Liquid Glass: a menu "pops open" out of its button) through PopIn:
// `shown` going true, after a delay growing with its distance from `origin` (the icon, in its parent's
// coordinates; quickSettings.cc.pop.stagger), it springs from pop.from around that point (pop.spring);
// going false, it's drawn back in (pop.retract ms, no bounce). Its blur follows the pop's scale (Frost.scaleBy).
Item {
    id: module

    property bool lit: false
    // a solid white fill instead of the glass (a round button that's on)
    property bool solid: false
    default property alias content: holder.data
    readonly property var look: Config.quickSettings.cc
    // ---- popping out of the icon (widgets/PopIn, quickSettings.cc.pop.*) ----
    property bool shown: true
    // the icon, in the parent's coordinates
    property point origin: Qt.point(0, 0)
    PopIn {
        id: pop
        target: module
        shown: module.shown
        source: module.origin
        sourceIn: module.parent
        from: module.look.pop.from
        spring: module.look.pop.spring
        stagger: module.look.pop.stagger
        retract: module.look.pop.retract
        fadeBy: module.look.pop.fadeBy
    }
    transform: Scale {
        origin.x: pop.origin.x
        origin.y: pop.origin.y
        xScale: pop.popScale
        yScale: pop.popScale
    }
    opacity: pop.popOpacity
    readonly property real corner: height <= look.cell + 0.5 ? height / 2 : Math.min(look.corner, height / 2)

    Frost {
        anchors.fill: parent
        radius: module.corner
        // scaled with the piece as it pops (PopIn's Scale): blurred from the start of the pop
        scaleBy: pop.popScale
        scaleOrigin: pop.origin
    }
    Rectangle {
        anchors.fill: parent
        radius: module.corner
        // clearer than the menus: macOS 27's Control Center pieces barely dim what's behind them
        color: module.solid ? Config.colors.text : Qt.alpha(Config.theme.surface, Config.panel.blur.enabled ? module.look.opacity : 1)
        Behavior on color {
            ColorAnimation {
                duration: Config.motion.colorFade
            }
        }
    }
    GlassRim {
        anchors.fill: parent
        radius: module.corner
        look: module.look.rim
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
