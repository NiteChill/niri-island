import QtQuick

import "../services"

// A hairline between a menu's groups, like macOS's (inset to the rows' text, panel.list.rowPadding from the
// row's edge, centred in panel.menu.separatorHeight).
Item {
    width: parent ? parent.width : 0
    height: Config.panel.menu.separatorHeight
    Rectangle {
        x: Config.panel.list.rowPadding
        width: parent.width - 2 * Config.panel.list.rowPadding
        anchors.verticalCenter: parent.verticalCenter
        height: Config.panel.menu.separatorWidth
        color: palette.windowText
        opacity: Config.panel.menu.separatorOpacity
    }
}
