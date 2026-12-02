pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

import "../services"
import "../services/system" as Sys
import "../widgets"

// The dock, macOS's (Tahoe's Liquid Glass one), along the bottom of the screen: the apps kept in it, then
// the running ones that aren't, a separator and the Trash (Sys.Dock), on a strip of frosted glass with a
// light rim (the "reflection" of light on its edge, glass.rim.*) and the icons mirrored faintly in it
// (dock.reflection). Fills its window (shell.qml's dockWindow, the whole screen tall: the menus and the
// click outside them need the room); it takes the pointer only where it's drawn (`zone`, `menuArea`,
// `outside`, `edge`).
//  - magnification (dock.magnification): the icons near the pointer grow, along a raised cosine of their
//    distance from it (dock.magnification.reach icons away = no growth), and push the others apart; the
//    point under the pointer stays under it (the growth left of it goes left, the rest right)
//  - a click: the app's last window comes forward, or it launches and bounces until its window shows;
//    middle click = a new window; a right click or a long press = its menu (DockMenu)
//  - drag an icon along the dock to move it (a running app dropped among the kept ones is kept); drag a
//    kept one up out of the dock ("Remove" above it) and let go: it's removed (a running app stays, in the
//    running part); files dropped on the Trash go to the trash
//  - a running dot under each running app; a hop to say an app wants attention (a window marked urgent)
//  - hidden: slides down off the screen over a fullscreen window (dock.hideInFullscreen) or always
//    (dock.autohide); resting the pointer on the screen's bottom edge brings it back (dock.reveal.*)
Item {
    id: dock

    readonly property var look: Config.dock

    // ---- sizes ----
    readonly property real base: look.iconSize
    readonly property real big: look.magnification.enabled ? Math.max(base, look.magnification.size) : base
    readonly property real pitch: base + look.gap
    readonly property real barHeight: base + 2 * look.padding
    // the glass's bottom edge and the icons' baseline, while shown
    readonly property real barBottom: height - look.margin
    readonly property real iconLine: barBottom - look.padding
    readonly property real reach: Math.max(1, look.magnification.reach * pitch)
    readonly property real corner: Config.corner("dock", barHeight)
    // what the dock keeps free at the bottom of the screen (shell.qml's exclusiveZone)
    readonly property real reserved: look.autohide ? 0 : barHeight + look.margin
    // its window's height (shell.qml): at rest, the glass, the magnified icons, an attention hop and the
    // name above them; the whole screen while the menu shows, an icon is dragged or poofs away
    readonly property real neededHeight: Math.ceil(look.margin + look.padding + big + look.bounce.attentionHeight + look.label.gap + look.label.height)
    readonly property bool needsScreen: menu.shown > 0 || dragKey !== "" || Object.keys(poofs).length > 0

    // ---- hiding: over a fullscreen window, or always (autohide); back from the bottom edge ----
    readonly property bool autoHide: look.autohide || (look.hideInFullscreen && Sys.Niri.fullscreen)
    property bool edgeHovered: false
    property bool revealed: false
    readonly property bool hidden: autoHide && !revealed
    function _updateReveal() {
        if (!autoHide) {
            showTimer.stop();
            hideTimer.stop();
            revealed = false;
            return;
        }
        const keep = edgeHovered || (revealed && (zoneHover.hovered || menu.open || dragKey !== ""));
        if (keep) {
            hideTimer.stop();
            if (!revealed && !showTimer.running)
                showTimer.restart();
        } else {
            showTimer.stop();
            if (revealed && !hideTimer.running)
                hideTimer.restart();
        }
    }
    onAutoHideChanged: _updateReveal()
    onEdgeHoveredChanged: _updateReveal()
    Timer {
        id: showTimer
        interval: dock.look.reveal.showDelay
        onTriggered: {
            dock.revealed = true;
            dock._updateReveal();
        }
    }
    Timer {
        id: hideTimer
        interval: dock.look.reveal.hideDelay
        onTriggered: dock.revealed = false
    }
    // slides down through the screen's bottom edge at full opacity, like the macOS Dock
    property real shownLevel: hidden ? 0 : 1
    Behavior on shownLevel {
        NumberAnimation {
            duration: dock.look.hideDuration
            easing.type: Easing.OutCubic
        }
    }
    readonly property real hideShift: (1 - shownLevel) * (barHeight + look.margin + look.glass.shadowBlur)

    // ---- the pointer ----
    property real px: width / 2
    readonly property bool magnifying: zoneHover.hovered && !menu.open && shownLevel === 1 && look.magnification.enabled
    property real mag: magnifying ? 1 : 0
    Behavior on mag {
        NumberAnimation {
            duration: dock.look.magnification.duration
            easing.type: Easing.OutCubic
        }
    }

    // ---- the icons: a ListModel kept in Sys.Dock.items' order, updated in place (each icon keeps its own
    // bounce, and grows in / shrinks out: `grows`) ----
    ListModel {
        id: apps
    }
    // its rows' keys (and leaving) as a plain array, for the layout
    property var rows: []
    // key -> how far it has grown in (0-1); missing = 1
    property var grows: ({})
    // keys poofing away (dropped out of the dock): left out of the layout
    property var poofs: ({})
    // false until the first icons are in: those appear at once, later ones grow in
    property bool settled: false
    function setGrow(key, g) {
        const n = Object.assign({}, grows);
        if (g >= 1)
            delete n[key];
        else
            n[key] = g;
        grows = n;
    }
    function setPoof(key, on) {
        const n = Object.assign({}, poofs);
        if (on)
            n[key] = true;
        else
            delete n[key];
        poofs = n;
    }
    function _index(key) {
        for (let r = 0; r < apps.count; r++)
            if (apps.get(r).key === key)
                return r;
        return -1;
    }
    function _mirror() {
        const out = [];
        for (let r = 0; r < apps.count; r++)
            out.push({ "key": apps.get(r).key, "leaving": apps.get(r).leaving, "pinned": apps.get(r).pinned });
        rows = out;
    }
    function sync() {
        const items = Sys.Dock.items;
        const want = items.map(i => i.key);
        for (let r = 0; r < apps.count; r++) {
            const row = apps.get(r);
            const live = want.includes(row.key);
            if (row.leaving === live)
                apps.setProperty(r, "leaving", !live);
        }
        let prev = -1, moved = false;
        for (const it of items) {
            let r = _index(it.key);
            const at = prev + 1;
            const roles = {
                "key": it.key,
                "name": it.name,
                "icon": it.icon,
                "pinned": it.pinned,
                "running": it.running,
                "launching": it.launching,
                "urgent": it.urgent,
                "leaving": false
            };
            if (r < 0) {
                apps.insert(at, roles);
                r = at;
            } else {
                if (r > at) {
                    apps.move(r, at, 1);
                    r = at;
                    moved = true;
                } else if (r < at) {
                    apps.move(r, at - 1, 1);
                    r = at - 1;
                    moved = true;
                }
                const row = apps.get(r);
                for (const k in roles)
                    if (row[k] !== roles[k])
                        apps.setProperty(r, k, roles[k]);
            }
            prev = r;
        }
        if (moved)
            glideTimer.restart();
        _mirror();
        if (!settled && items.length > 0)
            Qt.callLater(() => dock.settled = true);
    }
    // an icon done leaving (shrunk out, or poofed away)
    function drop(key) {
        const r = _index(key);
        if (r >= 0 && apps.get(r).leaving)
            apps.remove(r, 1);
        setGrow(key, 1);
        setPoof(key, false);
        _mirror();
    }
    Connections {
        target: Sys.Dock
        function onItemsChanged() {
            dock.sync();
        }
    }
    Component.onCompleted: sync()

    // ---- where everything goes: { tiles: { key: { x, s } }, sepX, bgX, bgW, left0 } in this item ----
    // Every slot (an icon, the hole a dragged icon would drop into, the Trash) is `base` wide plus `gap`,
    // times how far it has grown in; the separator dock.separator.space. Magnified, each grows by
    // (big - base) * mag * (1 + cos(pi * d)) / 2, d = its distance from the pointer in `reach`s (0 past
    // one), and the row moves left by the growth left of the pointer.
    readonly property var layout: {
        const b = base, g = look.gap;
        const slots = [];
        for (const r of rows) {
            if (r.key === dragKey || poofs[r.key])
                continue;
            slots.push({ "key": r.key, "f": grows[r.key] === undefined ? 1 : grows[r.key] });
        }
        if (dragKey !== "" && !dragOutside)
            slots.splice(Math.min(holeIndex, slots.length), 0, { "key": "", "f": 1 });
        if (look.trash.show) {
            slots.push({ "sep": true });
            slots.push({ "key": "trash", "f": 1 });
        }
        let x = 0;
        const x0 = [];
        for (const s of slots) {
            x0.push(x);
            x += s.sep ? look.separator.space : (b + g) * s.f;
        }
        const last = slots[slots.length - 1];
        const content0 = Math.max(0, x - (last && !last.sep ? g * last.f : 0));
        const left0 = (width - content0) / 2;
        const extra = big - b;
        const sizes = [];
        let offset = 0;
        for (let i = 0; i < slots.length; i++) {
            const s = slots[i];
            if (s.sep) {
                sizes.push(0);
                continue;
            }
            const w = b * s.f;
            const d = Math.abs(px - (left0 + x0[i] + w / 2)) / reach;
            const e = d < 1 ? extra * s.f * mag * (1 + Math.cos(Math.PI * d)) / 2 : 0;
            sizes.push(w + e);
            offset += e * Math.max(0, Math.min(1, (px - (left0 + x0[i])) / Math.max(1, w)));
        }
        const tiles = {};
        let cur = left0 - offset, sepX = 0;
        const start = cur;
        for (let i = 0; i < slots.length; i++) {
            const s = slots[i];
            if (s.sep) {
                sepX = cur + look.separator.space / 2;
                cur += look.separator.space;
                continue;
            }
            tiles[s.key] = { "x": cur, "s": sizes[i] };
            cur += sizes[i] + g * s.f;
        }
        const right = cur - (last && !last.sep ? g * last.f : 0);
        return { "tiles": tiles, "sepX": sepX, "bgX": start - look.sidePadding, "bgW": Math.max(0, right - start) + 2 * look.sidePadding, "left0": left0 };
    }
    // the icon under the pointer (its name shows above it), "" = none
    readonly property string hoveredKey: {
        if (!zoneHover.hovered || menu.open || dragKey !== "")
            return "";
        for (const k in layout.tiles) {
            const t = layout.tiles[k];
            if (k !== "" && px >= t.x - look.gap / 2 && px < t.x + t.s + look.gap / 2)
                return k;
        }
        return "";
    }

    // ---- dragging an icon ----
    property string dragKey: ""
    property bool dragPinned: false
    property real dragX: 0
    property real dragY: 0
    property real grabX: 0
    property real grabY: 0
    property real dragSize: 0
    property int holeIndex: 0
    // dragged up out of the dock (a kept icon only): let go = removed
    property bool dragOutside: false
    // the icons glide to their new places (a drop, a reorder), not while they follow magnification
    readonly property bool glide: dragKey !== "" || glideTimer.running
    Timer {
        id: glideTimer
        interval: dock.look.drag.glideTime
    }
    function startDrag(key, pinned, size, gx, gy) {
        dragPinned = pinned;
        dragSize = size;
        grabX = gx;
        grabY = gy;
        dragKey = key;
        menu.open = false;
    }
    function moveDrag(x, y) {
        dragX = x;
        dragY = y;
        px = x;
        dragOutside = dragPinned && y < barBottom - barHeight - look.drag.removeDistance;
        const count = rows.filter(r => r.key !== dragKey && !poofs[r.key]).length;
        holeIndex = Math.max(0, Math.min(count, Math.floor((x - layout.left0 + look.gap / 2) / pitch)));
    }
    function endDrag() {
        const key = dragKey;
        const it = Sys.Dock.items.find(i => i.key === key);
        glideTimer.restart();
        if (dragOutside) {
            if (it && !it.running)
                setPoof(key, true);
            dragKey = "";
            dragOutside = false;
            Sys.Dock.unpin(key);
            return;
        }
        // its place among the kept ones (the kept ones come first)
        const kept = Sys.Dock.items.filter(i => i.pinned && i.key !== key).length;
        const at = holeIndex;
        dragKey = "";
        if (dragPinned)
            Sys.Dock.movePin(key, Math.min(at, kept));
        else if (at <= kept)
            Sys.Dock.pin(key, at);
    }

    // ---- the menu ----
    property string menuKey: ""
    function openMenu(key) {
        const t = layout.tiles[key];
        if (!t)
            return;
        Activity.closeAll();
        menuKey = key;
        menu.rows = menuRows(key);
        menu.anchorX = t.x + t.s / 2;
        menu.open = true;
    }
    function menuRows(key) {
        const m = look.menu;
        if (key === "trash")
            return [{ "title": look.trash.openText, "action": "trashOpen" }, { "separator": true }, { "title": look.trash.emptyText, "confirm": true, "confirmTitle": look.trash.confirmText, "danger": true, "action": "trashEmpty" }];
        const it = Sys.Dock.items.find(i => i.key === key);
        if (!it)
            return [];
        const out = [];
        if (it.running) {
            for (const id of it.windows.slice(0, m.maxWindows))
                out.push({ "title": Sys.Niri.windowTitle(id) || it.name, "action": { "focus": id } });
            out.push({ "separator": true });
        }
        if (!key.startsWith("window:")) {
            out.push({ "title": it.pinned ? m.removeText : m.keepText, "action": it.pinned ? "unpin" : "pin" });
            out.push({ "title": it.running ? m.newWindowText : m.openText, "action": "open" });
        }
        if (it.running) {
            out.push({ "separator": true });
            out.push({ "title": m.quitText, "action": "quit" });
        }
        while (out.length && out[out.length - 1].separator)
            out.pop();
        return out;
    }
    function pick(action) {
        const key = menuKey;
        menu.open = false;
        if (action === "trashOpen")
            Sys.Dock.openTrash();
        else if (action === "trashEmpty")
            Sys.Dock.emptyTrash();
        else if (action === "pin")
            Sys.Dock.pin(key);
        else if (action === "unpin")
            Sys.Dock.unpin(key);
        else if (action === "open")
            Sys.Dock.launch(key);
        else if (action === "quit")
            Sys.Dock.quit(key);
        else if (action && action.focus !== undefined)
            Sys.Dock.focusWindow(action.focus);
    }
    // a dropdown opening closes it (one thing open at a time)
    Connections {
        target: Activity
        function onAnyOpenChanged() {
            if (Activity.anyOpen)
                menu.open = false;
        }
    }

    // ---- what takes the pointer (shell.qml's mask) ----
    // a press outside the open menu closes it. First: under everything
    MouseArea {
        id: outside
        width: menu.open ? dock.width : 0
        height: menu.open ? dock.height : 0
        acceptedButtons: Qt.AllButtons
        onPressed: menu.open = false
    }
    // the glass, and the band above it the magnified icons reach into
    Item {
        id: zone
        readonly property real rise: (dock.big - dock.base) * dock.mag
        x: dock.layout.bgX
        y: dock.barBottom - dock.barHeight - rise + dock.hideShift
        width: dock.shownLevel > 0 ? dock.layout.bgW : 0
        height: dock.barHeight + rise
        HoverHandler {
            id: zoneHover
            onPointChanged: if (dock.dragKey === "")
                dock.px = point.scenePosition.x
            onHoveredChanged: dock._updateReveal()
        }
    }
    // the bottom edge while hidden: resting the pointer there brings it back
    Item {
        id: edge
        y: dock.height - height
        width: dock.hidden ? dock.width : 0
        height: dock.hidden ? dock.look.reveal.edge : 0
        HoverHandler {
            onHoveredChanged: dock.edgeHovered = hovered
        }
    }
    readonly property Item zoneItem: zone
    readonly property Item edgeItem: edge
    readonly property Item outsideItem: outside
    readonly property rect menuRect: menu.open ? menu.card : Qt.rect(0, 0, 0, 0)
    // what niri blurs: the glass, the name above an icon, the menu (shell.qml's blurRegion)
    readonly property rect glassRect: Qt.rect(layout.bgX, barBottom - barHeight + hideShift, layout.bgW, barHeight)
    readonly property rect labelRect: label.opacity > Config.panel.blur.showAbove ? Qt.rect(label.x, label.y, label.width, label.height) : Qt.rect(0, 0, 0, 0)
    readonly property real menuCardHeight: menu.cardHeight
    readonly property real menuPopScale: menu.popScale
    readonly property rect menuBlurRect: menu.shown > Config.panel.blur.showAbove ? menu.blurRect : Qt.rect(0, 0, 0, 0)

    // ---- drawing ----
    Item {
        id: body
        width: dock.width
        height: dock.height
        visible: dock.shownLevel > 0
        transform: Translate {
            y: dock.hideShift
        }

        // the glass
        Item {
            id: glass
            x: dock.layout.bgX
            y: dock.barBottom - dock.barHeight
            width: dock.layout.bgW
            height: dock.barHeight
            RectangularShadow {
                anchors.fill: parent
                radius: dock.corner
                blur: dock.look.glass.shadowBlur
                color: Qt.alpha(Config.colors.shadow, dock.look.glass.shadowOpacity)
                visible: dock.look.glass.shadowOpacity > 0
            }
            Rectangle {
                anchors.fill: parent
                radius: dock.corner
                color: Qt.alpha(Config.theme.surface, Config.panel.blur.enabled ? dock.look.glass.opacity : 1)
            }
            // the icons' reflections, in the glass under them, fading out downwards
            Item {
                id: reflections
                anchors.fill: parent
                visible: dock.look.reflection.enabled
                layer.enabled: visible
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: reflectionMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1
                }
            }
            Rectangle {
                id: reflectionMask
                anchors.fill: parent
                radius: dock.corner
                visible: false
                layer.enabled: true
                gradient: Gradient {
                    GradientStop {
                        position: 1 - (dock.look.padding + dock.look.reflection.gap) / Math.max(1, dock.barHeight)
                        color: "white"
                    }
                    GradientStop {
                        position: 1
                        color: "transparent"
                    }
                }
            }
            GlassRim {
                anchors.fill: parent
                radius: dock.corner
                look: dock.look.rim
            }
        }
        // the line between the apps and the Trash
        Rectangle {
            visible: dock.look.trash.show
            x: dock.layout.sepX - width / 2
            width: dock.look.separator.width
            height: dock.look.separator.height
            y: dock.barBottom - dock.barHeight / 2 - height / 2
            color: Config.theme.text
            opacity: dock.look.separator.opacity
        }

        Repeater {
            model: apps
            DockTile {
                id: tile
                required property string key
                required property string name
                required property string icon
                required property bool pinned
                required property bool running
                required property bool launching
                required property bool urgent
                required property bool leaving

                readonly property var slot: dock.layout.tiles[key] || null
                readonly property bool dragged: dock.dragKey === key
                readonly property bool poofing: dock.poofs[key] === true
                property real grow: 1
                property real poof: 0
                property point poofAt: Qt.point(0, 0)

                source: icon
                isRunning: running
                isLaunching: launching
                isUrgent: urgent
                pressed: press.pressed && !dragged
                reflectionLayer: reflections
                reflectionX: x - glass.x
                iconLine: dock.iconLine - glass.y
                dotY: dock.barBottom - dock.look.indicator.bottom - y
                z: dragged || poofing ? 1 : 0

                width: dragged ? dock.dragSize : poofing ? dock.dragSize : slot ? slot.s : dock.base * grow
                height: width
                x: dragged ? dock.dragX - dock.grabX : poofing ? poofAt.x : slot ? slot.x : 0
                y: dragged ? dock.dragY - dock.grabY : poofing ? poofAt.y : dock.iconLine - height
                opacity: poofing ? 1 - poof : leaving ? grow : 1
                scale: 1 + (dock.look.drag.poofScale - 1) * poof
                Behavior on x {
                    enabled: dock.glide && !tile.dragged
                    SpringAnimation {
                        spring: Config.spring(dock.look.drag.glide).spring
                        damping: Config.spring(dock.look.drag.glide).damping
                    }
                }
                Behavior on y {
                    enabled: dock.glide && !tile.dragged
                    SpringAnimation {
                        spring: Config.spring(dock.look.drag.glide).spring
                        damping: Config.spring(dock.look.drag.glide).damping
                    }
                }

                // growing in when it comes, shrinking out when it goes
                NumberAnimation {
                    id: growIn
                    target: tile
                    property: "grow"
                    to: 1
                    duration: dock.look.appear.duration
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    id: growOut
                    target: tile
                    property: "grow"
                    to: 0
                    duration: dock.look.appear.duration
                    easing.type: Easing.OutCubic
                    onFinished: if (tile.leaving && !poofAnim.running)
                        dock.drop(tile.key)
                }
                NumberAnimation {
                    id: poofAnim
                    target: tile
                    property: "poof"
                    from: 0
                    to: 1
                    duration: dock.look.drag.poofDuration
                    easing.type: Easing.OutCubic
                    onFinished: if (!growOut.running)
                        dock.drop(tile.key)
                }
                onGrowChanged: dock.setGrow(key, grow)
                onLeavingChanged: {
                    if (leaving) {
                        growIn.stop();
                        growOut.restart();
                    } else {
                        growOut.stop();
                        growIn.restart();
                    }
                }
                onPoofingChanged: if (poofing) {
                    poofAt = Qt.point(x, y);
                    poofAnim.restart();
                }
                Component.onCompleted: {
                    if (dock.settled) {
                        grow = 0;
                        growIn.restart();
                    }
                }

                MouseArea {
                    id: press
                    anchors.fill: parent
                    enabled: !tile.leaving
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    pressAndHoldInterval: dock.look.menu.holdDelay
                    property point from: Qt.point(0, 0)
                    property bool held: false
                    onPressed: mouse => {
                        held = false;
                        from = tile.mapToItem(dock, mouse.x, mouse.y);
                        // a press on the dock closes the bar's dropdowns, like a click anywhere else
                        if (Activity.anyOpen)
                            Activity.closeAll();
                        if (mouse.button === Qt.RightButton)
                            dock.openMenu(tile.key);
                    }
                    onPressAndHold: mouse => {
                        if (mouse.button === Qt.LeftButton && !tile.dragged) {
                            held = true;
                            dock.openMenu(tile.key);
                        }
                    }
                    onPositionChanged: mouse => {
                        if (!(mouse.buttons & Qt.LeftButton) || held)
                            return;
                        const p = tile.mapToItem(dock, mouse.x, mouse.y);
                        if (!tile.dragged && Math.hypot(p.x - from.x, p.y - from.y) > dock.look.drag.threshold)
                            dock.startDrag(tile.key, tile.pinned, tile.width, mouse.x, mouse.y);
                        if (tile.dragged)
                            dock.moveDrag(p.x, p.y);
                    }
                    onReleased: mouse => {
                        if (tile.dragged) {
                            dock.endDrag();
                            return;
                        }
                        if (held || !containsMouse)
                            return;
                        if (mouse.button === Qt.LeftButton) {
                            menu.open = false;
                            Sys.Dock.activate(tile.key);
                        } else if (mouse.button === Qt.MiddleButton)
                            Sys.Dock.launch(tile.key);
                    }
                }
            }
        }

        // the Trash
        DockTile {
            id: trash
            readonly property var slot: dock.layout.tiles["trash"] || null
            visible: dock.look.trash.show && slot !== null
            source: Sys.Dock.trashFull ? Sys.Dock.trashFullIcon : Sys.Dock.trashIcon
            pressed: trashPress.pressed || trashDrop.containsDrag
            reflectionLayer: reflections
            reflectionX: x - glass.x
            iconLine: dock.iconLine - glass.y
            width: slot ? slot.s : dock.base
            height: width
            x: slot ? slot.x : 0
            y: dock.iconLine - height
            MouseArea {
                id: trashPress
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                pressAndHoldInterval: dock.look.menu.holdDelay
                property bool held: false
                onPressed: mouse => {
                    held = false;
                    if (Activity.anyOpen)
                        Activity.closeAll();
                    if (mouse.button === Qt.RightButton)
                        dock.openMenu("trash");
                }
                onPressAndHold: mouse => {
                    if (mouse.button === Qt.LeftButton) {
                        held = true;
                        dock.openMenu("trash");
                    }
                }
                onReleased: mouse => {
                    if (!held && containsMouse && mouse.button === Qt.LeftButton) {
                        menu.open = false;
                        Sys.Dock.openTrash();
                    }
                }
            }
            DropArea {
                id: trashDrop
                anchors.fill: parent
                onEntered: drag => drag.accept(Qt.MoveAction)
                onDropped: drop => {
                    Sys.Dock.trashFiles(drop.urls);
                    drop.accept(Qt.MoveAction);
                }
            }
        }

        // the name above the icon under the pointer ("Remove" above one dragged out)
        Item {
            id: label
            readonly property string key: dock.dragOutside ? dock.dragKey : dock.hoveredKey
            readonly property var slot: dock.layout.tiles[key] || null
            property string text: ""
            property real anchorX: 0
            property real topY: 0
            readonly property bool on: key !== "" && (dock.dragOutside || slot !== null) && dock.look.label.show
            onKeyChanged: _place()
            onSlotChanged: _place()
            function _place() {
                if (key === "")
                    return;
                if (dock.dragOutside) {
                    text = dock.look.drag.removeText;
                    anchorX = dock.dragX - dock.grabX + dock.dragSize / 2;
                    topY = dock.dragY - dock.grabY;
                } else if (slot) {
                    const it = Sys.Dock.items.find(i => i.key === key);
                    text = key === "trash" ? dock.look.trash.title : it ? it.name : "";
                    anchorX = slot.x + slot.s / 2;
                    topY = dock.iconLine - slot.s;
                }
            }
            Connections {
                target: dock
                function onDragXChanged() {
                    label._place();
                }
                function onDragYChanged() {
                    label._place();
                }
            }
            width: name.implicitWidth + 2 * dock.look.label.padding
            height: dock.look.label.height
            x: Math.max(dock.look.label.screenMargin, Math.min(dock.width - dock.look.label.screenMargin - width, anchorX - width / 2))
            y: topY - dock.look.label.gap - height
            opacity: on ? 1 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: dock.look.label.fade
                    easing.type: Easing.OutCubic
                }
            }
            visible: opacity > 0
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Config.frosted(Config.theme.surface)
            }
            GlassRim {
                anchors.fill: parent
                radius: height / 2
            }
            StyledText {
                id: name
                anchors.centerIn: parent
                text: label.text
                color: Config.theme.text
                font.pixelSize: dock.look.label.size
            }
        }
    }

    DockMenu {
        id: menu
        anchors.fill: parent
        screenWidth: dock.width
        bottomY: dock.barBottom - dock.barHeight - dock.look.menu.gap
        onPicked: action => dock.pick(action)
        onOpenChanged: dock._updateReveal()
    }
}
