pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell

import "../../services"
import "../../services/system" as Sys
import "../../island"
import "../../widgets"

// The launcher's grid (SearchMode, nothing typed): a GridView of every app, its header holding the favorites
// (pinModel: reordered in place, dragged tiles follow the pointer) and the "All apps" title. Coordinates and
// keys are SearchMode's (gridTop, slotX / slotY, tileAt); `live` = its layer is shown. Moved out of
// SearchMode on 2026-12-02; its id there is still `grid`. An app (a tile of All apps past
// search.pins.dragThreshold, a favorite once dragged out of the grid) can be carried to the dock:
// Activity.appDrag, in the screen's coordinates (this window starts at the screen's top), let go over it = pinned.
GridView {
    id: grid
    required property var mode
    required property ListModel pinModel
    required property ListModel appModel
    required property bool live
    property alias hover: gridHover
    property alias scroll: gridScroll
    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    cellWidth: grid.mode.pinTileWidth
    cellHeight: grid.mode.cellHeight
    cacheBuffer: grid.mode.cellHeight * grid.mode.layout.apps.visibleRows
    model: grid.appModel

    // carrying an app toward the dock (SearchMode.carryApp): `at` = the pointer in this window,
    // `pressAt` = where it took the tile
    function carry(entry, at, pressAt) {
        const look = grid.mode.layout.pins;
        grid.mode.carryApp(entry.app, at, pressAt.x - (grid.mode.pinTileWidth - look.iconSize) / 2, pressAt.y - look.padding, look.iconSize);
    }
    function dropCarried() {
        grid.mode.dropCarried();
    }

    NumberAnimation {
        id: gridScroll
        target: grid
        property: "contentY"
        duration: grid.mode.layout.scrollDuration
        easing.type: Easing.OutCubic
    }

    // the favorites, then the "All apps" title: above the apps, scrolling with them
    header: Item {
        id: header
        width: grid.width
        height: grid.mode.headerHeight

        Item {
            id: pinGrid
            width: parent.width
            height: grid.mode.pinsHeight

            Repeater {
                model: grid.pinModel
                Item {
                    id: fav
                    required property int index
                    required property string key
                    readonly property var entry: grid.mode.pinned[index] || ({})
                    width: grid.mode.pinTileWidth
                    height: grid.mode.layout.pins.tileHeight

                    // its slot, springing there when the order changes (with the highlight:
                    // same spring); while dragged it follows the pointer instead
                    property bool dragging: false
                    property real dragX: 0
                    property real dragY: 0
                    x: dragging ? dragX : grid.mode.slotX(index)
                    y: dragging ? dragY : grid.mode.slotY(index)
                    // the dragged tile above all, the selected one (moving with Ctrl+arrows)
                    // above the one it swaps with
                    z: dragging ? 3 : index === grid.mode.tileSelected ? 2 : 1
                    scale: dragging ? grid.mode.layout.pins.dragScale : 1
                    Behavior on x {
                        enabled: !fav.dragging && grid.live
                        SpringAnimation {
                            spring: Config.spring(Config.panel.list.highlight).spring
                            damping: Config.spring(Config.panel.list.highlight).damping
                            epsilon: 0.25
                        }
                    }
                    Behavior on y {
                        enabled: !fav.dragging && grid.live
                        SpringAnimation {
                            spring: Config.spring(Config.panel.list.highlight).spring
                            damping: Config.spring(Config.panel.list.highlight).damping
                            epsilon: 0.25
                        }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Config.motion.pressDuration
                            easing.type: Easing.OutCubic
                        }
                    }

                    LauncherTile {
                        width: parent.width
                        entry: fav.entry
                        current: fav.index === grid.mode.tileSelected
                        confirming: !!fav.entry.action && grid.mode.pendingConfirm === fav.entry.name
                    }

                    // a click opens it, a right-click unpins it; pressing and dragging past
                    // search.pins.dragThreshold carries it, the others sliding aside as it
                    // passes (preventStealing: the grid would take the drag as a scroll)
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: fav.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                        property point pressGrid: Qt.point(0, 0)
                        property point pressTile: Qt.point(0, 0)
                        property point grab: Qt.point(0, 0)
                        // dragged out of the grid: carried to the dock (an app only); back in, a favorite again
                        property bool carrying: false
                        onPositionChanged: mouse => {
                            const g = mapToItem(pinGrid, mouse.x, mouse.y);
                            if (!pressed || !(mouse.buttons & Qt.LeftButton))
                                return;
                            const inGrid = grid.contains(mapToItem(grid, mouse.x, mouse.y));
                            if (fav.entry.app && (fav.dragging || carrying) && !inGrid) {
                                fav.dragging = false;
                                carrying = true;
                                grid.carry(fav.entry, mapToItem(null, mouse.x, mouse.y), pressTile);
                                return;
                            }
                            if (carrying) {
                                carrying = false;
                                Activity.appDrag = null;
                                fav.dragX = g.x - grab.x;
                                fav.dragY = g.y - grab.y;
                                fav.dragging = true;
                            }
                            if (!fav.dragging && Math.hypot(g.x - pressGrid.x, g.y - pressGrid.y) > grid.mode.layout.pins.dragThreshold) {
                                fav.dragX = fav.x;
                                fav.dragY = fav.y;
                                grab = Qt.point(g.x - fav.x, g.y - fav.y);
                                fav.dragging = true;
                            }
                            if (fav.dragging) {
                                fav.dragX = g.x - grab.x;
                                fav.dragY = g.y - grab.y;
                                const target = grid.mode.slotAt(g.x, g.y);
                                grid.mode.tileSelected = target;
                                if (target !== fav.index)
                                    Sys.Launcher.movePin(grid.mode.pinKindOf(fav.entry), grid.mode.pinIdOf(fav.entry), target - fav.index);
                            }
                        }
                        onPressed: mouse => {
                            pressGrid = mapToItem(pinGrid, mouse.x, mouse.y);
                            pressTile = Qt.point(mouse.x, mouse.y);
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
                                grid.dropCarried();
                                return;
                            }
                            if (fav.dragging) {
                                // drop: back on the slot grid (the springs carry it into its place)
                                fav.dragging = false;
                                return;
                            }
                            if (mouse.button === Qt.RightButton) {
                                grid.mode.tileSelected = fav.index;
                                grid.mode.togglePinSelected();
                            } else
                                grid.mode.activateResult(fav.entry, false, false);
                        }
                    }
                }
            }
        }
        StyledText {
            visible: grid.mode.appsTitled
            x: grid.mode.layout.iconInset
            y: grid.mode.pinsHeight + grid.mode.layout.pins.rowGap
            height: grid.mode.layout.apps.titleHeight
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: Config.activity.captionSize
            color: palette.placeholderText
            text: grid.mode.layout.apps.title
        }
    }

    // the selected tile's highlight: springs from tile to tile, favorites and apps alike (the
    // lists' look and spring). In the scrolling content, behind the tiles
    Rectangle {
        parent: grid.contentItem
        z: -1
        x: grid.mode.tileX(grid.mode.tileSelected)
        y: grid.mode.tileY(grid.mode.tileSelected) + grid.mode.gridTop
        width: grid.mode.pinTileWidth
        height: grid.mode.layout.pins.tileHeight
        radius: Config.corner("row", height)
        color: palette.windowText
        opacity: Config.panel.list.selectedOpacity
        visible: grid.mode.tileCount > 0
        Behavior on x {
            enabled: grid.live
            SpringAnimation {
                spring: Config.spring(Config.panel.list.highlight).spring
                damping: Config.spring(Config.panel.list.highlight).damping
                epsilon: 0.25
            }
        }
        Behavior on y {
            enabled: grid.live
            SpringAnimation {
                spring: Config.spring(Config.panel.list.highlight).spring
                damping: Config.spring(Config.panel.list.highlight).damping
                epsilon: 0.25
            }
        }
    }

    // The pointer selects the tile under it only when it really moves (from its own scene
    // position: the pill scales as it appears, which moves a tile under a still pointer). The
    // first position seen after opening only records where the pointer is. Scrolling (wheel,
    // drag) selects the tile that ends up under it; the keyboard's own scrolling doesn't.
    HoverHandler {
        id: gridHover
        enabled: grid.mode.showGrid
        property point lastScene: Qt.point(-1, -1)
        cursorShape: Qt.PointingHandCursor
        function selectUnderPointer() {
            if (!hovered || lastScene.x < 0)
                return;
            const i = grid.mode.tileAtScene(lastScene);
            if (i >= 0 && i !== grid.mode.tileSelected)
                grid.mode.tileSelected = i;
        }
        onPointChanged: {
            const p = point.scenePosition;
            if (!hovered || (p.x === lastScene.x && p.y === lastScene.y))
                return;
            const first = lastScene.x < 0;
            lastScene = p;
            if (!first)
                selectUnderPointer();
        }
    }
    onContentYChanged: {
        if (!gridScroll.running)
            gridHover.selectUnderPointer();
    }

    // an app: a click opens it, a right-click adds it to the favorites (or takes it off), a drag carries it
    // (to the dock: preventStealing, else the grid would take the drag as a scroll)
    delegate: Item {
        id: cell
        required property int index
        required property string key
        readonly property int tileIndex: grid.mode.favCount + index
        readonly property var entry: grid.mode.tileEntry(tileIndex) || ({})
        width: grid.cellWidth
        height: grid.cellHeight
        LauncherTile {
            width: parent.width
            entry: cell.entry
            current: cell.tileIndex === grid.mode.tileSelected
        }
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
                if (!(mouse.buttons & Qt.LeftButton) || !cell.entry.app)
                    return;
                if (!carrying && Math.hypot(mouse.x - pressAt.x, mouse.y - pressAt.y) > grid.mode.layout.pins.dragThreshold)
                    carrying = true;
                if (carrying)
                    grid.carry(cell.entry, mapToItem(null, mouse.x, mouse.y), pressAt);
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
                    grid.dropCarried();
                    return;
                }
                if (!containsMouse)
                    return;
                if (mouse.button === Qt.RightButton) {
                    grid.mode.tileSelected = cell.tileIndex;
                    grid.mode.togglePinSelected();
                } else
                    grid.mode.activateResult(cell.entry, false, false);
            }
        }
    }
}
