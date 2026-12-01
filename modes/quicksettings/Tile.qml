pragma ComponentBehavior: Bound

import QtQuick

import "../../services"
import "../../services/system" as Sys
import "../../widgets"

// ---- a wide tile: the circle (toggles), the name over its state (opens / toggles) ----
// (a piece of QuickSettingsMode, macOS Tahoe's Control Center: a CcModule)
CcModule {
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
