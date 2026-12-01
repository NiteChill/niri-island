import QtQuick

import "../services"

// A piece of glass popping out of a point and drawn back into it (Liquid Glass: a menu "pops open" out of the
// button it belongs to): put one in the piece, give it the point (`source`: in the window's coordinates,
// the bar icon's middle, or in `sourceIn`'s) and `shown`; the piece then uses `origin`, `popScale`,
// `popOpacity` and `value`:
//     transform: Scale { origin.x: pop.origin.x; origin.y: pop.origin.y; xScale: pop.popScale; yScale: pop.popScale }
//     opacity: pop.popOpacity
// Used by the notification center's pieces and by every Control Center piece (CcModule).
// `shown` going true: after a delay growing with the piece's distance from the point (`stagger` ms per
// 100 px, the nearest first), `value` springs 0 -> 1 (`spring`); going false, it eases back to 0 over
// `retract` ms (no bounce). Created while shown: at once, unless `animateAtStart` (the piece was created by
// the opening itself: a list's rows). A Frost in the piece should wait for value >= blurAbove (the blur
// can't scale with it).
Item {
    id: pop

    property Item target: parent
    property bool shown: false
    property point source: Qt.point(0, 0)
    // the item `source` is given in (null = the window)
    property Item sourceIn: null
    property real from: 0.3
    property var spring: Config.island.expand
    property real stagger: 0
    property real retract: 200
    property real fadeBy: 0.35
    property bool animateAtStart: false

    property real value: 0
    // the point, in the target's own (untransformed) coordinates: worked out when the pop starts
    property point origin: Qt.point(0, 0)
    readonly property real popScale: from + (1 - from) * value
    readonly property real popOpacity: Math.min(1, value / Math.max(0.001, fadeBy))

    visible: false
    function locate() {
        if (!target || !target.parent)
            return;
        // through the parent: the target's own Scale must not bend the mapping
        const p = target.parent.mapFromItem(sourceIn, source.x, source.y);
        origin = Qt.point(p.x - target.x, p.y - target.y);
    }
    // (measured a frame after the opening starts, and again on every step: the piece may not be in its
    // place yet when it begins, e.g. the notification center is placed under the calendar's card once that
    // card appears; measured at once, the distances were ~1800 px and the delays 200 ms, 2026-12-01)
    function begin() {
        retractAnim.stop();
        grow.stop();
        wait.stop();
        settle.restart();
    }
    Timer {
        id: settle
        interval: 16
        onTriggered: {
            pop.locate();
            const d = Math.hypot(pop.origin.x - pop.target.width / 2, pop.origin.y - pop.target.height / 2);
            wait.interval = d * pop.stagger / 100;
            wait.restart();
        }
    }
    onValueChanged: if (value > 0 && value < 1)
        locate()
    onShownChanged: {
        if (shown)
            begin();
        else {
            settle.stop();
            wait.stop();
            grow.stop();
            locate();
            retractAnim.start();
        }
    }
    Component.onCompleted: {
        if (!shown)
            return;
        if (animateAtStart)
            Qt.callLater(begin);
        else
            value = 1;
    }
    Timer {
        id: wait
        onTriggered: grow.start()
    }
    SpringAnimation {
        id: grow
        target: pop
        property: "value"
        to: 1
        spring: Config.spring(pop.spring).spring
        damping: Config.spring(pop.spring).damping
        epsilon: 0.002
    }
    NumberAnimation {
        id: retractAnim
        target: pop
        property: "value"
        to: 0
        duration: pop.retract
        easing.type: Easing.OutCubic
    }
}
