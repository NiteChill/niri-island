import QtQuick

import "../services"
import "../island"
import "../modes"

// Quick settings' own surface (2026-12-01): its pieces are glass of their own, so it has no card, and it
// isn't hosted in the dropdowns' card any more (that card faded out around the pieces: the user found it
// "weird"). Liquid Glass's rules (Apple, WWDC25 "Meet Liquid Glass"): glass "materializes" instead of
// fading, and a menu "pops open" out of the button it belongs to. So the pieces spring out of the bar's
// Control Center icon (QuickSettingsMode: each its own pop, the nearest first) and are drawn back into it;
// switching from another dropdown, that card retracts into its own icon at the same time (Dropdown).
// An Island only for the mode's wiring (active state, keys, requestState): no fill, no clip (the pieces
// fly in from the icon, above its top), never springing its size. It lives in shell.qml's glassWindow,
// which niri draws as Liquid Glass (the bar's window, the menus, gets a plain blur).
Item {
    id: cc
    // its pieces' Frosts go to the glass window (widgets/Frost.liquid): Liquid Glass, not the menus' blur
    readonly property bool liquidGlass: true

    // ---- in (shell.qml) ----
    property var bar: null
    property real screenWidth: 0
    property bool keyboardOpened: false
    signal requestState(string name)
    signal holdKeyboard()

    readonly property alias surface: surface
    readonly property bool open: Activity.dropdown === "quickSettings"
    // under the icon, kept panel.margin inside the screen
    // (anchorFor follows the bar's rows; read again on each opening too: at startup the bar isn't laid
    // out yet, and the pieces sat at the screen's left edge)
    readonly property real anchorX: {
        const opening = cc.open;
        const a = bar ? bar.anchorFor("quickSettings") : -1;
        return a >= 0 ? a : screenWidth / 2;
    }
    readonly property real surfaceX: Math.max(Config.panel.margin, Math.min(screenWidth - Config.panel.margin - surface.width, anchorX - surface.width / 2))
    // the icon's middle, in the surface's coordinates: where the pieces come from
    readonly property point iconPoint: Qt.point(anchorX - surfaceX, Config.bar.height / 2 - y)

    // the area that takes the pointer while it's on screen (the pieces' box, from the bar's bottom down, so
    // the pointer never crosses "nothing" between the icon and them)
    readonly property bool onScreen: !!surface.activeMode || mode.onScreen
    readonly property rect inputRect: onScreen ? Qt.rect(surface.x, Config.bar.height - y, surface.width, surface.height + y - Config.bar.height) : Qt.rect(0, 0, 0, 0)

    Island {
        id: surface
        current: cc.open ? "quickSettings" : ""
        x: cc.surfaceX
        attached: false
        restHeight: 0
        minWidth: 0
        keepSize: true
        jumping: true
        plainFade: true
        clipContent: false
        fill: "transparent"
        textColor: Config.theme.text
        secondaryColor: Config.theme.secondary
        keyboardOpened: cc.keyboardOpened
        visible: cc.onScreen
        property point iconPoint: cc.iconPoint

        onRequestState: name => cc.requestState(name)
        onHoldKeyboard: cc.holdKeyboard()

        QuickSettingsMode {
            id: mode
            name: "quickSettings"
        }
    }
}
