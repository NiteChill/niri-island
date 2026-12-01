pragma ComponentBehavior: Bound

import QtQuick

import "../services"
import "../services/system" as Sys
import "../island"
import "../widgets"

// Battery dropdown (under the bar's battery), laid out like macOS Tahoe's battery menu (measured on Apple's
// support screenshot, 2026-11-30):
//  - "Battery" and the percentage on top; under it in grey, "Full in 1h 20m" while charging, "3h 10m left"
//    on battery, "Fully charged" once full (each its own minute-rounded number, Sys.Power.batteryTimeToFull /
//    ToEmpty); a separator
//  - one row: Battery Saver (battery.saver: the leaf in a round badge, blue while on); a click, Enter or
//    Space toggles it. Since 2026-12-01 the user picks nothing else: performance comes by itself on the
//    charger (Sys.Power._applyPowerProfile, battery.autoPerformance), balanced the rest of the time
//  - a separator, then "Battery Settings…" (battery.settingsText: the Settings app's power page)
IslandMode {
    id: mode

    readonly property var layout: Config.battery
    readonly property var rowsLook: Config.panel.list
    launcher: Config.battery.launcher

    // "Full in 1h 20m" / "3h 10m left" / "Fully charged" / nothing yet
    readonly property int estimate: Sys.Power.battery.charging ? Sys.Power.batteryTimeToFull : Sys.Power.batteryTimeToEmpty
    readonly property string estimateText: {
        if (Sys.Power.battery.full)
            return layout.fullText;
        if (estimate <= 0)
            return "";
        const minutes = Math.round(estimate / 60);
        const h = Math.floor(minutes / 60), m = minutes % 60;
        const t = h > 0 ? layout.hoursFormat.arg(h).arg(m) : layout.minutesFormat.arg(m);
        return (Sys.Power.battery.charging ? layout.fullInText : layout.leftText).arg(t);
    }

    // keyboard: Enter / Space toggle battery saver; the row lights after a key (or under the pointer)
    keyTarget: mode
    property bool keyShown: false
    onActiveChanged: {
        if (active)
            keyShown = !!island && island.keyboardOpened;
    }
    Keys.onReturnPressed: toggle()
    Keys.onEnterPressed: toggle()
    Keys.onSpacePressed: toggle()
    Keys.onUpPressed: keyShown = true
    Keys.onDownPressed: keyShown = true
    function toggle() {
        Sys.Power.setPowerSaver(!Sys.Power.battery.saver);
    }

    implicitWidth: Config.panel.width
    readonly property real separatorHeight: Config.panel.menu.separatorHeight
    implicitHeight: 2 * Config.panel.padding + Config.panel.header.height + (estimateText !== "" ? layout.estimateHeight : 0) + separatorHeight + rowsLook.rowHeight + separatorHeight + rowsLook.rowHeight

    Item {
        id: content
        x: Config.panel.padding
        y: Config.panel.padding
        width: mode.implicitWidth - 2 * Config.panel.padding
        height: mode.implicitHeight - 2 * Config.panel.padding

        PanelHeader {
            id: header
            title: mode.layout.title
            StyledText {
                font.pixelSize: Config.panel.header.titleSize
                font.features: {
                    "tnum": 1
                }
                color: Sys.Power.battery.charging ? Config.theme.charging : Sys.Power.battery.low ? Config.colors.danger : palette.windowText
                text: Sys.Power.battery.percentage + "%"
            }
        }
        StyledText {
            id: estimateLine
            visible: mode.estimateText !== ""
            anchors.top: header.bottom
            x: mode.rowsLook.rowPadding
            height: mode.layout.estimateHeight
            verticalAlignment: Text.AlignTop
            color: palette.placeholderText
            text: mode.estimateText
        }

        MenuSeparator {
            id: topSeparator
            y: header.height + (mode.estimateText !== "" ? mode.layout.estimateHeight : 0)
        }
        Item {
            id: saverRow
            anchors.top: topSeparator.bottom
            width: parent.width
            height: mode.rowsLook.rowHeight

            MovedHover {
                id: hover
                cursorShape: Qt.PointingHandCursor
                onMoved: mode.keyShown = false
            }
            RowHighlight {
                height: mode.rowsLook.rowHeight
                rowY: 0
                shown: hover.hovered || mode.keyShown
            }
            RowBadge {
                id: saverIcon
                x: mode.rowsLook.rowPadding
                anchors.verticalCenter: parent.verticalCenter
                icon: mode.layout.saver.icon
                on: Sys.Power.battery.saver
            }
            StyledText {
                anchors.left: saverIcon.right
                anchors.leftMargin: mode.rowsLook.badgeGap
                anchors.verticalCenter: parent.verticalCenter
                text: mode.layout.saver.text
            }
            TapHandler {
                onTapped: mode.toggle()
            }
        }
        MenuSeparator {
            id: bottomSeparator
            anchors.top: saverRow.bottom
        }
        SettingsRow {
            anchors.top: bottomSeparator.bottom
            text: mode.layout.settingsText
            command: mode.layout.settingsCommand
        }
    }
}
