pragma ComponentBehavior: Bound

import QtQuick

import "../../services"
import "../../services/system" as Sys
import "../../widgets"

// ---- a round button ----
// (a piece of QuickSettingsMode, macOS Tahoe's Control Center: a CcModule)
CcModule {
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
