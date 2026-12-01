import QtQuick

import "../services"
import "../services/system" as Sys

// A menu's last row, like macOS's "Wi-Fi Settings…": the text, lit under the pointer, a click runs
// `command` (the Settings app on the right page) and closes the menu.
Item {
    id: row

    property string text
    property var command: []

    width: parent ? parent.width : 0
    height: Config.panel.list.rowHeight

    Rectangle {
        anchors.fill: parent
        radius: Config.inner(Config.corner("dropdown", Config.panel.width), Config.panel.padding, height)
        color: palette.windowText
        opacity: hover.hovered ? Config.panel.list.selectedOpacity : 0
        Behavior on opacity {
            NumberAnimation {
                duration: Config.motion.hoverFade
            }
        }
    }
    StyledText {
        x: Config.panel.list.rowPadding
        anchors.verticalCenter: parent.verticalCenter
        text: row.text
    }
    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        onTapped: {
            if (row.command.length > 0)
                Sys.Desktop.run(row.command);
            Activity.closeAll();
        }
    }
}
