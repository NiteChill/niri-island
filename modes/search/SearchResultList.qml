pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell

import "../../services"
import "../../services/system" as Sys
import "../../island"
import "../../widgets"

// The launcher's results (SearchMode, something typed): a ListView over SearchMode.rows (each row only knows
// its group; it reads its result from mode.results by index), section titles, the springing highlight, the
// selected row's verb + key. Moved out of SearchMode on 2026-12-02; its id there is still `view`.
ListView {
    id: view
    required property var mode
    required property ListModel rows
    property alias hover: listHover
    property alias scrollAnim: scrollAnim
    width: parent.width
    y: view.mode.chipsRoom
    height: view.mode.viewHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    cacheBuffer: view.mode.layout.rowHeight * view.mode.layout.visibleRows
    model: view.rows

    NumberAnimation {
        id: scrollAnim
        target: view
        property: "contentY"
        duration: view.mode.layout.scrollDuration
        easing.type: Easing.OutCubic
    }

    // group titles (none in file search: the section is "" and its title takes no room)
    section.property: "section"
    section.delegate: Item {
        id: sectionItem
        required property string section
        width: view.width
        height: section === "" ? 0 : view.mode.layout.headerHeight
        StyledText {
            visible: sectionItem.section !== ""
            x: view.mode.layout.iconInset
            height: view.mode.layout.headerHeight
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: Config.activity.captionSize
            color: palette.placeholderText
            text: view.mode.layout.sections[sectionItem.section] || ""
        }
    }

    // highlight that springs to the selected row: in the scrolling content, behind the view.rows.
    // `parent` is explicit: an Item declared inside a ListView stays a child of the view itself (it
    // didn't scroll and was clipped away once the list scrolled), unlike pointer handlers
    Rectangle {
        parent: view.contentItem
        z: -1
        width: view.width
        height: view.mode.layout.rowHeight
        radius: Config.corner("row", height)
        color: palette.windowText
        // the same look and spring as every list highlight (panel.list.selectedOpacity / highlight)
        opacity: view.mode.results.length > 0 ? Config.panel.list.selectedOpacity : 0
        y: view.mode.placed.rows.length > 0 ? view.mode.placed.rows[Math.min(view.mode.selected, view.mode.placed.rows.length - 1)] : 0
        Behavior on y {
            SpringAnimation {
                spring: Config.spring(Config.panel.list.highlight).spring
                damping: Config.spring(Config.panel.list.highlight).damping
                epsilon: 0.25
            }
        }
    }

    // The pointer selects the row under it only when it actually moves (typing changes the results
    // under a still pointer; selecting on plain hover made Enter open the row under the mouse instead
    // of the first result). Scrolling with the wheel / a drag does select the row that ends up under
    // the pointer; the keyboard's own scrolling doesn't.
    // A handler declared inside a ListView lands on its contentItem (point.position is in content
    // coordinates and moves with the scroll): work from the scene position, mapped to the view.
    HoverHandler {
        id: listHover
        property point lastScene: Qt.point(-1, -1)
        cursorShape: Qt.PointingHandCursor
        function selectUnderPointer() {
            if (!hovered)
                return;
            const p = view.mapFromItem(null, lastScene.x, lastScene.y);
            const i = view.indexAt(p.x, p.y + view.contentY);
            if (i >= 0 && i !== view.mode.selected)
                view.mode.selected = i;
        }
        onPointChanged: {
            const p = point.scenePosition;
            if (p.x === lastScene.x && p.y === lastScene.y)
                return;   // the view.rows moved, not the mouse
            lastScene = p;
            selectUnderPointer();
        }
    }
    onContentYChanged: {
        if (!scrollAnim.running)
            listHover.selectUnderPointer();
    }

    delegate: Item {
        id: row

        required property int index
        // the result this row shows (the model only carries the group)
        readonly property var modelData: view.mode.results[index] || ({})
        readonly property bool current: index === view.mode.selected
        readonly property bool confirming: !!modelData.action && view.mode.pendingConfirm === modelData.name

        width: view.width
        height: view.mode.layout.rowHeight

        // icon: app icons as they are; everything else a glyph on a soft rounded tile
        // (island panels, calculations and the web tinted with the accent)
        Item {
            id: iconBox
            x: view.mode.layout.iconInset
            width: view.mode.layout.iconSize
            height: view.mode.layout.iconSize
            anchors.verticalCenter: parent.verticalCenter
            readonly property color tint: row.modelData.panel || row.modelData.calc || row.modelData.url ? Config.colors.accent : palette.windowText

            Rectangle {
                anchors.fill: parent
                visible: !row.modelData.app
                radius: Config.corner("tile", height)
                color: Qt.alpha(iconBox.tint, Config.activity.badgeOpacity)
            }
            Image {
                anchors.fill: parent
                visible: !!row.modelData.app
                source: row.modelData.app ? Sys.Launcher.appIcon(row.modelData.app.icon) || Quickshell.iconPath(row.modelData.app.icon, "application-x-executable") : ""
                sourceSize.width: width * 2
                sourceSize.height: height * 2
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            // island panel / action / file: monochrome icon from assets/icons.
            // Only created when the row has one (app view.rows show their own image above)
            Loader {
                anchors.centerIn: parent
                active: !!row.modelData.icon
                sourceComponent: Icon {
                    id: glyph
                    width: iconBox.width * view.mode.layout.panelIconScale
                    height: width
                    color: iconBox.tint
                    // a settings page whose icon the Settings app draws upside down
                    rotation: row.modelData.flip ? 180 : 0
                    // when the row turns into an app, `active` and this may update in either order:
                    // keep the last icon until the Loader drops it (never an undefined name)
                    Binding on name {
                        when: !!row.modelData.icon
                        value: row.modelData.icon
                        restoreMode: Binding.RestoreNone
                    }
                }
            }
            StyledText {
                anchors.centerIn: parent
                visible: !!row.modelData.calc
                text: "="
                color: iconBox.tint
                font.pixelSize: view.mode.layout.iconSize * view.mode.layout.calcSymbolScale
            }
        }

        // the name; its subtitle in grey under it (search.twoLine, Apple's) or after it on the line
        readonly property bool twoLine: view.mode.layout.twoLine && (row.modelData.subtitle || "") !== ""
        StyledText {
            id: name
            anchors.left: iconBox.right
            anchors.leftMargin: view.mode.layout.rowPadding
            anchors.verticalCenter: row.twoLine ? undefined : parent.verticalCenter
            y: (row.height - implicitHeight - subtitle.implicitHeight - view.mode.layout.lineGap) / 2
            width: Math.min(implicitWidth, trailing.x - x - view.mode.layout.rowPadding)
            text: row.modelData.name || ""
            font.pixelSize: view.mode.layout.titleSize
            font.weight: view.mode.layout.titleWeight
            // names keep their end ("report-v3.pdf"), like the Finder
            elide: Text.ElideMiddle
        }
        StyledText {
            id: subtitle
            anchors.left: row.twoLine ? name.left : name.right
            anchors.leftMargin: row.twoLine ? 0 : view.mode.layout.subtitleGap
            anchors.right: trailing.left
            anchors.rightMargin: view.mode.layout.rowPadding
            // under the name, or on its baseline (placed, not anchored: switching between a top
            // and a baseline anchor set both for a moment, and Qt warned)
            y: row.twoLine ? name.y + name.height + view.mode.layout.lineGap : name.y + name.baselineOffset - baselineOffset
            visible: width > 0
            text: row.modelData.subtitle || ""
            // a file's or folder's path keeps both ends (~/…/project); an app's description is a sentence
            elide: row.modelData.kind === "file" || row.modelData.kind === "folder" ? Text.ElideMiddle : Text.ElideRight
            color: palette.placeholderText
            font.pixelSize: view.mode.layout.subtitleSize
        }

        // right: the kind in grey; on the selected row what Enter does + the key;
        // an action waiting for confirmation says so in red
        Item {
            id: trailing
            anchors.right: parent.right
            anchors.rightMargin: view.mode.layout.rowPadding
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            readonly property real keyRoom: keycap.visible ? keycap.width + view.mode.layout.keycapGap : 0
            readonly property bool pinned: Sys.Launcher.pins.length > 0 && view.mode.pinKindOf(row.modelData) !== "" && Sys.Launcher.isPinned(view.mode.pinKindOf(row.modelData), view.mode.pinIdOf(row.modelData))
            readonly property real pinRoom: pinned ? view.mode.layout.pins.markSize + view.mode.layout.keycapGap : 0
            width: label.width + keyRoom + pinRoom

            // pinned: a small pin before the kind
            Icon {
                visible: trailing.pinned
                anchors.right: label.left
                anchors.rightMargin: view.mode.layout.keycapGap
                anchors.verticalCenter: parent.verticalCenter
                width: view.mode.layout.pins.markSize
                height: width
                name: view.mode.layout.pins.markIcon
                color: palette.placeholderText
            }

            Rectangle {
                id: keycap
                visible: row.current && !row.confirming
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(height, keyText.implicitWidth + 2 * view.mode.layout.keycapPadding)
                height: view.mode.layout.keycapHeight
                radius: Config.corner("small", height)
                color: Qt.alpha(palette.windowText, view.mode.layout.keycapOpacity)
                StyledText {
                    id: keyText
                    anchors.centerIn: parent
                    font.pixelSize: view.mode.layout.subtitleSize
                    text: view.mode.layout.enterKey
                }
            }
            StyledText {
                id: label
                anchors.right: parent.right
                anchors.rightMargin: trailing.keyRoom
                anchors.verticalCenter: parent.verticalCenter
                // implicitWidth only depends on the text, so no loop with the row
                width: Math.min(implicitWidth, view.width * view.mode.layout.subtitleMaxWidth - trailing.keyRoom)
                elide: Text.ElideRight
                font.pixelSize: view.mode.layout.subtitleSize
                color: row.confirming ? Config.colors.danger : palette.placeholderText
                // (|| "": a row past the end of new, shorter results is briefly without a result)
                text: (row.confirming ? view.mode.layout.confirmText : row.current ? view.mode.layout.verbs[row.modelData.kind] : view.mode.layout.showKinds ? view.mode.layout.kinds[row.modelData.kind] : "") || ""
            }
        }

        // left: open; right: pin / unpin; an app dragged past search.pins.dragThreshold is carried toward
        // the dock (SearchMode.carryApp; preventStealing: the list would take the drag as a scroll)
        MouseArea {
            anchors.fill: parent
            preventStealing: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: carrying ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            property point pressAt: Qt.point(0, 0)
            property bool carrying: false
            onPressed: mouse => {
                pressAt = Qt.point(mouse.x, mouse.y);
                carrying = false;
            }
            onPositionChanged: mouse => {
                if (!(mouse.buttons & Qt.LeftButton) || !row.modelData.app)
                    return;
                if (!carrying && Math.hypot(mouse.x - pressAt.x, mouse.y - pressAt.y) > view.mode.layout.pins.dragThreshold)
                    carrying = true;
                if (carrying) {
                    const grab = mapToItem(iconBox, pressAt.x, pressAt.y);
                    view.mode.carryApp(row.modelData.app, mapToItem(null, mouse.x, mouse.y), grab.x, grab.y, iconBox.width);
                }
            }
            onCanceled: if (carrying) {
                carrying = false;
                Activity.appDrag = null;
            }
            // the results changed under it (typing, the launcher closing): the carry ends with it
            Component.onDestruction: if (carrying)
                Activity.appDrag = null
            onReleased: mouse => {
                if (carrying) {
                    carrying = false;
                    view.mode.dropCarried();
                    return;
                }
                if (!containsMouse)
                    return;
                if (mouse.button === Qt.RightButton) {
                    view.mode.selected = row.index;
                    view.mode.togglePinSelected();
                } else
                    view.mode.activate(row.index);
            }
        }
    }
}
