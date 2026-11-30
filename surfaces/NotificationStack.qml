pragma ComponentBehavior: Bound

import QtQuick

import "../services"
import "../widgets"

// The notifications (Inbox), as frosted cards:
//  - banners, under the notch (notifications.position "center", Apple's Mac island: notifications come
//    "at the top center" since macOS 27): a new one comes out of the island, born small at its middle
//    (notifications.birthScale; the notch is drawn above the cards, so it hides it) and springing down to
//    its place on the island's own grow spring (notifications.arrive); newest on top, the others make
//    room, springing down (notifications.maxVisible at once). Each goes back up into the island after its
//    time (Inbox keeps it for the center). "right": the older macOS way, at the top right, sliding in
//    from the screen's edge and back out to it. Swiping one right deletes it, up takes it off the screen.
//  - the center (Activity.center: it comes with the calendar, a click on the clock): under the calendar's
//    card, as wide as it: a header of two chips in the cards' color ("Notifications", Clear all), then
//    every notification in two groups under small chips, NEW (since the center was last closed) and OLD;
//    it scrolls past what fits.
// Hovering the cards pauses their time (Inbox.hovered).
Item {
    id: stack

    // a header chip: the cards' color and edge, a word in it (an inline component: at the root, and it
    // can't see this file's ids)
    component Chip: Rectangle {
        property alias text: chipLabel.text
        property alias label: chipLabel
        // a Translate moving it from above (the center's drop-in), for the blur behind it
        property real shiftY: 0
        // how far along its pop out of the clock it is (the blur waits until it's whole: it can't scale)
        property real popValue: 1
        width: chipLabel.implicitWidth + 2 * Config.notifications.center.chipPadding
        height: Config.notifications.center.headerHeight
        radius: Config.corner("pill", height)
        color: Config.frosted(Config.theme.card)
        // Apple's glass edge (GlassRim) like every frosted surface; the flat hairline only with it off
        border.width: Config.glass.rim.width > 0 ? 0 : Config.notifications.edgeWidth
        border.color: Qt.alpha(Config.theme.border, Config.notifications.edgeOpacity)
        Frost {
            width: parent.width
            height: parent.height
            radius: parent.radius
            dy: parent.shiftY
            active: parent.popValue >= Config.notifications.center.pop.blurAbove
        }
        GlassRim {
            anchors.fill: parent
            radius: parent.radius
        }
        StyledText {
            id: chipLabel
            anchors.centerIn: parent
            font.pixelSize: Config.notifications.center.titleSize
        }
    }

    // a key that closes the center: shell.qml keeps the keyboard until it's released
    signal holdKeyboard()

    // Escape closes the center (it has the keyboard while open)
    Item {
        id: keys
        Keys.onEscapePressed: {
            stack.holdKeyboard();
            Activity.closeAll();
        }
    }
    Connections {
        target: Activity
        function onCenterChanged() {
            if (Activity.center)
                keys.forceActiveFocus();
        }
    }

    // ---- in (shell.qml) ----
    // the calendar's card, in the window: the center hangs under it
    property rect under: Qt.rect(0, 0, 0, 0)
    property real windowHeight: 0
    // the notch's middle, in the window: where banners come out of (position "center")
    property point source: Qt.point(0, 0)
    readonly property var layout: Config.notifications
    readonly property bool fromIsland: layout.position === "center"
    width: layout.width
    // as tall as the cards on screen: the hover below (which pauses their time) only feels the pointer
    // inside this item, and with no height it never did (cards vanished under the pointer)
    height: Math.max(1, banners.contentHeight)
    palette.windowText: Config.theme.text
    palette.placeholderText: Config.theme.secondary

    // the area that takes the pointer
    readonly property rect inputRect: Activity.center || centerPresence > 0 ? Qt.rect(x + centerBox.x, y + centerBox.y, centerBox.width, centerBox.height) : banners.count > 0 ? Qt.rect(x, y, width, banners.contentHeight) : Qt.rect(0, 0, 0, 0)

    Binding {
        target: Inbox
        property: "hovered"
        value: stackHover.hovered
    }
    HoverHandler {
        id: stackHover
        onHoveredChanged: Inbox.pointerMoves++
    }
    MovedHover {
        onMoved: Inbox.pointerMoves++
    }
    // Swiping a card with two fingers (NotificationCard.scrollEvent): the stack takes the scroll events and
    // sends the whole swipe to the card under the pointer when it began, wherever that card has slid to
    // since (the pointer doesn't move: a card's own handlers lost it, and its end, once it slid away).
    // In the history, scrolling up and down that isn't a card's swipe goes on to the list. A touchpad
    // counts: WheelHandler takes only mice by default. Two handlers (each takes one direction; the
    // end-of-swipe event has no movement and only reaches the vertical one).
    property var swiped: null
    property bool _routing: false
    function cardAt(pos) {
        const view = Activity.center ? list : banners;
        const p = view.mapFromItem(stack, pos.x, pos.y);
        const item = view.itemAt(p.x + view.contentX, p.y + view.contentY);
        return !item ? null : item.card !== undefined ? item.card : item;
    }
    function route(handler, event) {
        // (one event offered to both handlers, a diagonal one: used once; the flag lasts until this delivery
        // is over. Not the event object: Qt reuses it from one event to the next)
        if (_routing)
            return;
        _routing = true;
        Qt.callLater(() => stack._routing = false);
        if (!swiped || !swiped.swiping)
            swiped = cardAt(stack.mapFromItem(null, handler.point.scenePosition.x, handler.point.scenePosition.y));
        if (!swiped || !swiped.scrollEvent) {
            swiped = null;
            event.accepted = false;
            return;
        }
        swiped.scrollEvent(event);
        if (!swiped.swiping)
            swiped = null;
    }
    WheelHandler {
        id: wheelX
        orientation: Qt.Horizontal
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => stack.route(wheelX, event)
    }
    WheelHandler {
        id: wheelY
        orientation: Qt.Vertical
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => stack.route(wheelY, event)
    }


    // Clear all: the cards on screen slide out right one after the other (notifications.center.clearStagger),
    // the chips fade, and once the last one is out the history is emptied (no snap)
    property bool clearing: false
    function clearAll() {
        if (clearing)
            return;
        clearing = true;
        let n = 0;
        for (let i = 0; i < Inbox.model.count; i++) {
            const item = list.itemAtIndex(i);
            if (item)
                item.card.sweep(n++ * layout.center.clearStagger);
        }
        clearDone.interval = Math.max(0, n - 1) * layout.center.clearStagger + layout.leaveDuration;
        clearDone.restart();
    }
    Timer {
        id: clearDone
        onTriggered: {
            Inbox.clearAll();
            stack.clearing = false;
        }
    }

    // ---- banners ----
    ListView {
        id: banners
        width: parent.width
        height: Math.max(contentHeight, 1)
        interactive: false
        spacing: stack.layout.gap
        model: Inbox.banners
        visible: !Activity.center
        // from past the screen's right edge (the stack's right edge is notifications.margin from it)
        readonly property real outside: stack.width + stack.layout.margin + stack.layout.shadow.blur
        // (the card's own required `uid` takes the row's)
        delegate: NotificationCard {
            fromIsland: stack.fromIsland
            transformOrigin: Item.Top
        }
        add: stack.fromIsland ? fromIslandAdd : fromSideAdd
        Transition {
            id: fromSideAdd
            SpringAnimation {
                property: "x"
                from: banners.outside
                spring: Config.spring(stack.layout.arrive).spring
                damping: Config.spring(stack.layout.arrive).damping
                epsilon: 0.5
            }
        }
        // out of the island: from its middle (its top edge there, scaled to birthScale around it), down to
        // its place and its size on one spring
        Transition {
            id: fromIslandAdd
            ParallelAnimation {
                SpringAnimation {
                    property: "y"
                    from: stack.source.y - stack.y
                    spring: Config.spring(stack.layout.arrive).spring
                    damping: Config.spring(stack.layout.arrive).damping
                    epsilon: 0.5
                }
                SpringAnimation {
                    property: "scale"
                    from: stack.layout.birthScale
                    to: 1
                    spring: Config.spring(stack.layout.arrive).spring
                    damping: Config.spring(stack.layout.arrive).damping
                    epsilon: 0.002
                }
            }
        }
        displaced: Transition {
            NumberAnimation {
                property: "y"
                duration: stack.layout.moveDuration
                easing.type: Easing.OutCubic
            }
        }
    }

    // ---- the center ----
    // Its pieces pop out of the bar's clock (Liquid Glass: a menu "pops open" out of its button; 2026-12-01,
    // like Control Center's), each on its own: the two header chips, then each row (its NEW / OLD chip and
    // its card), the nearest first (notifications.center.pop.*: PopIn), and are drawn back into it on
    // closing. The calendar's card above them pops out of the same clock (Dropdown).
    // the clock's middle, in the window (shell.qml)
    property point iconPoint: Qt.point(0, 0)
    readonly property var popLook: layout.center.pop
    property real centerPresence: Activity.center ? 1 : 0
    Behavior on centerPresence {
        NumberAnimation {
            duration: stack.layout.center.fade
            easing.type: Easing.OutCubic
        }
    }
    // what the center's drop-in Translate adds (the blur behind its cards and chips follows it: Frost)
    readonly property real centerShift: 0
    // where it was last shown (kept while it fades out, the card being gone already)
    property rect _under: Qt.rect(0, 0, 0, 0)
    onUnderChanged: if (under.width > 0)
        _under = under
    Item {
        id: centerBox
        width: stack._under.width > 0 ? stack._under.width : parent.width
        x: stack._under.x + stack._under.width - width - stack.x
        y: stack._under.y + stack._under.height + stack.layout.center.gapAbove - stack.y
        height: Math.min(stack.windowHeight - stack._under.y - stack._under.height - stack.layout.center.gapAbove - stack.layout.center.bottomMargin, header.height + stack.layout.gap + list.contentHeight)
        // (shown until its pieces are drawn back in: centerPresence lasts center.fade)
        visible: stack.centerPresence > 0

        // the header: two chips in the cards' color, the title at the left, Clear all at the right
        Item {
            id: header
            width: parent.width
            height: stack.layout.center.headerHeight
            Chip {
                shiftY: stack.centerShift
                text: stack.layout.center.title
                label.font.weight: Config.panel.header.titleWeight
                PopIn {
                    id: titlePop
                    shown: Activity.center
                    source: stack.iconPoint
                    from: stack.popLook.from
                    spring: stack.popLook.spring
                    stagger: stack.popLook.stagger
                    retract: stack.popLook.retract
                    fadeBy: stack.popLook.fadeBy
                }
                popValue: titlePop.value
                opacity: titlePop.popOpacity
                transform: Scale {
                    origin.x: titlePop.origin.x
                    origin.y: titlePop.origin.y
                    xScale: titlePop.popScale
                    yScale: titlePop.popScale
                }
            }
            Chip {
                id: clearChip
                shiftY: stack.centerShift
                visible: Inbox.count > 0
                PopIn {
                    id: clearPop
                    shown: Activity.center
                    source: stack.iconPoint
                    from: stack.popLook.from
                    spring: stack.popLook.spring
                    stagger: stack.popLook.stagger
                    retract: stack.popLook.retract
                    fadeBy: stack.popLook.fadeBy
                }
                popValue: clearPop.value
                opacity: clearPop.popOpacity
                transform: Scale {
                    origin.x: clearPop.origin.x
                    origin.y: clearPop.origin.y
                    xScale: clearPop.popScale
                    yScale: clearPop.popScale
                }
                // (placed, not anchored: its Frost reads its x, and reading an anchored x mid-layout looped)
                x: parent.width - width
                text: stack.layout.center.clearText
                label.color: clearHover.hovered ? palette.windowText : palette.placeholderText
                HoverHandler {
                    id: clearHover
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler {
                    onTapped: stack.clearAll()
                }
            }
        }

        // nothing yet
        StyledText {
            visible: Inbox.count === 0
            anchors.top: header.bottom
            anchors.topMargin: stack.layout.gap
            anchors.horizontalCenter: parent.horizontalCenter
            color: Config.colors.text
            style: Text.Raised
            styleColor: Qt.alpha(Config.colors.shadow, stack.layout.shadow.opacity)
            text: stack.layout.center.emptyText
            PopIn {
                id: emptyPop
                shown: Activity.center
                source: stack.iconPoint
                from: stack.popLook.from
                spring: stack.popLook.spring
                stagger: stack.popLook.stagger
                retract: stack.popLook.retract
                fadeBy: stack.popLook.fadeBy
            }
            opacity: emptyPop.popOpacity
            transform: Scale {
                origin.x: emptyPop.origin.x
                origin.y: emptyPop.origin.y
                xScale: emptyPop.popScale
                yScale: emptyPop.popScale
            }
        }

        ListView {
            id: list
            // the shadows and the cards' × reach past the cards: room around them inside the clip
            readonly property real room: stack.layout.center.overhang
            anchors.top: header.bottom
            anchors.topMargin: stack.layout.gap - room
            x: -room
            width: parent.width + 2 * room
            height: parent.height - header.height - stack.layout.gap + 2 * room
            leftMargin: room
            topMargin: room
            bottomMargin: room
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            spacing: stack.layout.gap
            model: Activity.center || stack.centerPresence > 0 ? Inbox.model : null
            // NEW / OLD: a chip on top of the first card of each section, drawn as part of its row (ListView's
            // section headers can't animate: the chip vanished and everything jumped up). While that card
            // leaves with others in its section, the chip stays where it is and the card folds under it;
            // the next card then takes the chip at the same spot. The section's last card folds the chip
            // away with it.
            delegate: Item {
                id: row
                required property string uid
                required property bool leaving
                required property string section
                required property int index
                width: list.width - 2 * list.room
                // (a row being taken out can briefly have a stale index: -1, or past the end)
                function sectionAt(i) {
                    const r = i >= 0 && i < Inbox.model.count ? Inbox.model.get(i) : null;
                    return r ? r.section : "";
                }
                readonly property bool headed: {
                    Inbox.revision;
                    return sectionAt(index - 1) !== section;
                }
                readonly property bool alone: {
                    Inbox.revision;
                    return sectionAt(index + 1) !== section;
                }
                // it pops out of the clock with the rest (the rows the opening creates; later ones are there)
                PopIn {
                    id: rowPop
                    shown: Activity.center
                    // made while the center is still appearing (the opening creates the rows): they pop too
                    animateAtStart: stack.centerPresence < 1
                    source: stack.iconPoint
                    from: stack.popLook.from
                    spring: stack.popLook.spring
                    stagger: stack.popLook.stagger
                    retract: stack.popLook.retract
                    fadeBy: stack.popLook.fadeBy
                }
                readonly property bool whole: rowPop.value >= stack.popLook.blurAbove
                opacity: rowPop.popOpacity
                transform: Scale {
                    origin.x: rowPop.origin.x
                    origin.y: rowPop.origin.y
                    xScale: rowPop.popScale
                    yScale: rowPop.popScale
                }
                readonly property real chipRoom: headed ? stack.layout.center.chipHeight + stack.layout.gap : 0
                // the chip folds with the card only when it's the section's last
                readonly property real chipShown: headed && alone ? card.fold : 1
                height: chipRoom * chipShown + card.height
                Rectangle {
                    visible: row.headed
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (row.chipShown - 1) * row.chipRoom / 2
                    width: chipText.implicitWidth + 2 * stack.layout.center.chipPadding
                    height: stack.layout.center.chipHeight
                    radius: Config.corner("pill", height)
                    color: Qt.alpha(Config.theme.card, stack.layout.center.chipOpacity)
                    // Clear all fades it (its own value, always animated: a Behavior switched on by the same
                    // change never ran, the chip vanished at once)
                    property real clearFade: stack.clearing ? 0 : 1
                    Behavior on clearFade {
                        NumberAnimation {
                            duration: stack.layout.leaveDuration
                            easing.type: Easing.OutCubic
                        }
                    }
                    opacity: row.chipShown * clearFade
                    Frost {
                        anchors.fill: parent
                        radius: parent.radius
                        clipTo: list
                        dy: stack.centerShift
                        active: row.whole
                    }
                    GlassRim {
                        anchors.fill: parent
                        radius: parent.radius
                    }
                    StyledText {
                        id: chipText
                        anchors.centerIn: parent
                        font.pixelSize: stack.layout.center.chipSize
                        font.letterSpacing: stack.layout.center.chipSpacing
                        text: row.section === "new" ? stack.layout.center.newText : stack.layout.center.oldText
                    }
                }
                property alias card: card
                NotificationCard {
                    id: card
                    y: row.chipRoom * row.chipShown
                    uid: row.uid
                    leaving: row.leaving
                    inCenter: true
                    clipTo: list
                    shiftY: stack.centerShift
                    width: parent.width
                    blurBlocked: !row.whole
                }
            }
            // (a card leaving plays its own exit, NotificationCard.away: the list's remove transitions never
            // ran here, the cards snapped up). When it's taken out it's already folded to nothing: the rows
            // below are where they belong (a chip handed to the next row moves its card down inside the row
            // by exactly as much), so a removal moves nothing
            removeDisplaced: Transition {}
            // the history's own swipe handlers: the list (a Flickable) takes scroll events before the stack
            // would, so sideways swipes never reached it (declared here, they sit on the list's contentItem,
            // ahead of it). Up / down stays the list's, except during a card's swipe (its end has no
            // movement and only reaches a vertical handler).
            WheelHandler {
                id: listWheelX
                orientation: Qt.Horizontal
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => stack.route(listWheelX, event)
            }
            WheelHandler {
                id: listWheelY
                orientation: Qt.Vertical
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                enabled: stack.swiped !== null
                onWheel: event => stack.route(listWheelY, event)
            }
            displaced: Transition {
                NumberAnimation {
                    property: "y"
                    duration: stack.layout.moveDuration
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}
