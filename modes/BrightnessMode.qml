import QtQuick

import "../services"
import "../island"
import "../widgets"

// Island mode (an activity, put up by Activity): screen brightness, like Apple's Mac island HUD: the notch
// grows into a brightness.width x brightness.height pill with a sun at the left (it turns as the level rises)
// and the level as brightness.segments short dashes (drag or scroll them; they bump at the ends). No
// percentage by default (brightness.showPercent). Not shown while quick settings is (it has the same row).
IslandMode {
    id: mode

    readonly property var layout: Config.brightness

    implicitWidth: layout.width
    implicitHeight: layout.height

    LevelRow {
        x: mode.layout.edge
        width: mode.implicitWidth - mode.layout.edge - mode.layout.endEdge
        gap: mode.layout.gap
        anchors.verticalCenter: parent.verticalCenter
        kind: "brightness"
        live: mode.hasAppeared
        starting: mode.active && !mode.hasAppeared
        iconSize: mode.layout.iconSize
        showValue: mode.layout.showPercent
        valueSize: mode.layout.percentSize
        barHeight: mode.layout.barHeight
        segments: mode.layout.segments
        segmentGap: mode.layout.segmentGap
        segmentRadius: mode.layout.segmentRadius
        trackOpacity: mode.layout.trackOpacity
    }
}
