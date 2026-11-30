import QtQuick

import "../services"

// A list row's round badge, like macOS Tahoe's menus (the battery's energy modes, Wi-Fi networks, Bluetooth
// devices: measured on Apple's battery menu, a 24 pt circle 13 pt in): a soft grey circle with the row's
// glyph, filled with the accent (glyph in the on-color) when the row is the one in use. The glyph is its
// child (an Icon, the Wi-Fi bars...), centred; or set `icon` for a plain Icon.
Item {
    id: badge

    property bool on: false
    property color onFill: Config.colors.accent
    property string icon: ""
    default property alias content: holder.data
    readonly property color glyphColor: on ? Config.onColor(onFill) : palette.windowText
    readonly property var look: Config.panel.list

    width: look.badgeSize
    height: look.badgeSize

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: badge.on ? badge.onFill : Qt.alpha(palette.windowText, badge.look.badgeOpacity)
        Behavior on color {
            ColorAnimation {
                duration: Config.motion.colorFade
            }
        }
    }
    Icon {
        anchors.centerIn: parent
        visible: badge.icon !== ""
        width: badge.look.badgeGlyph
        height: badge.look.badgeGlyph
        name: badge.icon
        color: badge.glyphColor
    }
    Item {
        id: holder
        anchors.fill: parent
    }
}
