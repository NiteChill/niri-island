import QtQuick

import "../services"
import "../island"
import "../widgets"

// Island mode (an activity, put up by Activity): output volume, like Apple's Mac island HUD: the notch grows
// into a volume.width x volume.height pill (reaching below the bar) with the speaker at the left (dimmed full
// speaker, the waves for the level bright on top; crossed out when muted; click mutes) and the level as
// volume.segments short dashes (drag or scroll them; past 100 % in red; they bump at the ends). No
// percentage by default (volume.showPercent). Not shown while quick settings is (it has the same row).
IslandMode {
    id: mode

    readonly property var layout: Config.volume

    implicitWidth: layout.width
    implicitHeight: layout.height

    LevelRow {
        x: mode.layout.edge
        width: mode.implicitWidth - mode.layout.edge - mode.layout.endEdge
        gap: mode.layout.gap
        anchors.verticalCenter: parent.verticalCenter
        kind: "volume"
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
