import QtQuick

import "../services"

// The dock's shortcut menu (a right click or a long press on an icon, like macOS's Dock menus): a glass
// card above the icon, its rows in a column (an app's windows, then Keep in Dock / Remove from Dock, New
// Window / Open, Quit; the Trash's Open and Empty Trash). A row lights up in the accent color under the
// pointer, like a macOS menu; a `confirm` row asks for a second click (its title becomes `confirmTitle`).
// It pops out of the icon (dock.menu.popFrom, around `anchorX` at its bottom edge) and fades back into it.
// Its size is worked out from its rows (never a positioner): `cardWidth` x `cardHeight`.
Item {
    id: menu

    readonly property var look: Config.dock.menu

    // [{ title, action (any value handed back by picked), separator: true (a line instead of a row),
    // danger, confirm, confirmTitle }]
    property var rows: []
    property bool open: false
    // the icon's middle (x) and the card's bottom edge (y), in the parent's coordinates
    property real anchorX: 0
    property real bottomY: 0
    property real screenWidth: 0

    signal picked(var action)

    // ---- size ----
    readonly property real cardWidth: {
        let w = look.minWidth;
        for (let i = 0; i < measure.count; i++) {
            const t = measure.itemAt(i);
            if (t)
                w = Math.max(w, t.implicitWidth + 2 * look.rowPadding + 2 * look.padding);
        }
        return Math.min(w, look.maxWidth);
    }
    readonly property real cardHeight: {
        let h = 2 * look.padding;
        for (const r of rows)
            h += r.separator ? look.separatorHeight : look.rowHeight;
        return h;
    }
    readonly property rect card: Qt.rect(cardX, bottomY - cardHeight, cardWidth, cardHeight)
    // the card as drawn while it pops (scaled around the icon's point at its bottom edge): what niri blurs
    readonly property real popScale: look.popFrom + (1 - look.popFrom) * shown
    readonly property rect blurRect: Qt.rect(anchorX + (cardX - anchorX) * popScale, bottomY - cardHeight * popScale, cardWidth * popScale, cardHeight * popScale)
    readonly property real cardX: Math.max(look.screenMargin, Math.min(screenWidth - look.screenMargin - cardWidth, anchorX - cardWidth / 2))

    // the row asking for its second click (-1 = none)
    property int confirming: -1
    property int hoveredRow: -1
    onOpenChanged: {
        confirming = -1;
        hoveredRow = -1;
    }

    // ---- appearing: pops out of the icon, fades back into it ----
    property real shown: open ? 1 : 0
    Behavior on shown {
        NumberAnimation {
            duration: menu.open ? Config.panel.appear.fadeIn : Config.panel.appear.fadeOut
            easing.type: Easing.OutCubic
        }
    }
    visible: shown > 0

    Repeater {
        id: measure
        model: menu.rows
        StyledText {
            required property var modelData
            visible: false
            text: modelData.separator ? "" : modelData.confirmTitle && modelData.title.length < modelData.confirmTitle.length ? modelData.confirmTitle : modelData.title || ""
        }
    }

    Item {
        id: cardItem
        x: menu.cardX
        y: menu.bottomY - menu.cardHeight
        width: menu.cardWidth
        height: menu.cardHeight
        opacity: menu.shown
        transform: Scale {
            origin.x: menu.anchorX - menu.cardX
            origin.y: menu.cardHeight
            xScale: menu.popScale
            yScale: xScale
        }

        Rectangle {
            anchors.fill: parent
            radius: Config.corner("dropdown", height)
            color: Config.frosted(Config.theme.surface)
        }
        GlassRim {
            anchors.fill: parent
            radius: Config.corner("dropdown", height)
        }

        Column {
            x: menu.look.padding
            y: menu.look.padding
            width: parent.width - 2 * menu.look.padding
            Repeater {
                model: menu.rows
                Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool clickable: !modelData.separator
                    readonly property bool lit: clickable && menu.hoveredRow === index
                    width: parent.width
                    height: modelData.separator ? menu.look.separatorHeight : menu.look.rowHeight

                    Rectangle {
                        visible: row.modelData.separator === true
                        x: menu.look.rowPadding
                        width: parent.width - 2 * menu.look.rowPadding
                        anchors.verticalCenter: parent.verticalCenter
                        height: Config.panel.menu.separatorWidth
                        color: Config.theme.text
                        opacity: Config.panel.menu.separatorOpacity
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: row.lit
                        radius: Config.inner(Config.corner("dropdown", menu.cardHeight), menu.look.padding, height)
                        color: row.modelData.danger && menu.confirming === row.index ? Config.colors.danger : Config.colors.accent
                    }
                    StyledText {
                        visible: !row.modelData.separator
                        x: menu.look.rowPadding
                        width: parent.width - 2 * menu.look.rowPadding
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideMiddle
                        text: menu.confirming === row.index && row.modelData.confirmTitle ? row.modelData.confirmTitle : row.modelData.title || ""
                        color: row.lit ? Config.onColor(Config.colors.accent) : row.modelData.danger ? Config.colors.danger : Config.theme.text
                    }
                    HoverHandler {
                        enabled: row.clickable && menu.open
                        onHoveredChanged: {
                            if (hovered)
                                menu.hoveredRow = row.index;
                            else if (menu.hoveredRow === row.index)
                                menu.hoveredRow = -1;
                        }
                    }
                    TapHandler {
                        enabled: row.clickable && menu.open
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onTapped: {
                            if (row.modelData.confirm && menu.confirming !== row.index) {
                                menu.confirming = row.index;
                                return;
                            }
                            menu.picked(row.modelData.action);
                        }
                    }
                }
            }
        }
    }
}
