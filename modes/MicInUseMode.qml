import QtQuick

import "../services"
import "../services/system" as Sys
import "../island"
import "../widgets"

// Island mode (a live activity, put up by Activity while Sys.Audio.micUsers isn't empty): an app is recording from
// the microphone, like Apple's orange privacy capsule. Compact: the notch's height, micInUse.width wide,
// the microphone glyph in micInUse.color at the left, a dot of the same color at the right. With the music
// playing too, the two share the notch: the one first in island.priority here, the other in the bubble
// beside it (IslandBubble). The apps' names ride in Activity's data (latched, so it stays right while
// fading out).
IslandMode {
    id: mode

    readonly property var layout: Config.micInUse
    property var users: []
    Connections {
        target: Activity
        function onCurrentChanged() {
            if (Activity.current && Activity.current.kind === "micInUse")
                mode.users = Activity.current.data.users || [];
        }
    }

    implicitWidth: layout.width
    implicitHeight: island ? island.restHeight : 0

    Icon {
        x: Config.activity.edge
        anchors.verticalCenter: parent.verticalCenter
        width: Config.island.bubble.iconSize
        height: Config.island.bubble.iconSize
        name: mode.layout.icon
        color: mode.layout.color
    }
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: Config.activity.edge
        anchors.verticalCenter: parent.verticalCenter
        width: mode.layout.dotSize
        height: mode.layout.dotSize
        radius: width / 2
        color: mode.layout.color
    }
}
