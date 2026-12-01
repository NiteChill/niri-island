pragma ComponentBehavior: Bound

import QtQuick

import "../../services"
import "../../services/system" as Sys
import "../../widgets"

// ---- a level: the name over a slider, a glyph at each end ----
// (a piece of QuickSettingsMode, macOS Tahoe's Control Center: a CcModule)
CcModule {
    id: level
    property string kind: "volume"
    property string title
    property string lowIcon
    property string highIcon
    // room at the right end (the outputs button)
    property real endRoom: 0
    readonly property bool isVolume: kind === "volume"
    StyledText {
        x: level.look.sliderPadding
        y: level.look.sliderTitleTop
        font.pixelSize: level.look.titleSize
        font.weight: level.look.titleWeight
        text: level.title
    }
    Item {
        x: level.look.sliderPadding
        width: level.width - 2 * level.look.sliderPadding - level.endRoom
        y: level.look.sliderRowTop
        height: level.look.glyphSmall
        Icon {
            id: low
            anchors.verticalCenter: parent.verticalCenter
            width: level.look.glyphSmall
            height: width
            name: level.lowIcon
            color: Config.colors.text
        }
        LevelSlider {
            anchors.left: low.right
            anchors.leftMargin: level.look.sliderGlyphGap
            anchors.right: high.left
            anchors.rightMargin: level.look.sliderGlyphGap
            anchors.verticalCenter: parent.verticalCenter
            height: level.look.sliderHeight
            value: level.isVolume ? Sys.Audio.audio.volume : Sys.Brightness.brightness.level
            maximum: level.isVolume ? Config.volume.max : 1
            step: level.isVolume ? Config.volume.step : Config.brightness.step
            dimmed: level.isVolume && Sys.Audio.audio.muted
            onMoved: v => {
                if (level.isVolume)
                    Sys.Audio.setVolume(v);
                else
                    Sys.Brightness.setBrightness(v);
                Activity.feedback(level.kind);
            }
        }
        Icon {
            id: high
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: level.look.glyphSmall
            height: width
            name: level.highIcon
            color: Config.colors.text
        }
    }
}
