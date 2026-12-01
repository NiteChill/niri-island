pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray

import ".."

// The apps' status icons (StatusNotifierItem): the list, each one's menu (drawn by the shell: the "tray"
// dropdown), its click, scroll and title.
Singleton {
    id: root

    // ==========================================
    // TRAY (apps' status icons: StatusNotifierItem)
    // ==========================================

    // the live list, for the bar's Repeater only (never kept: an item goes when its app quits)
    readonly property var trayItems: SystemTray.items.values
    // An icon's menu is drawn by the shell (the "tray" dropdown, TrayMenuMode, from trayMenu(id)): the
    // system's own drawing (item.display) needs Quickshell running as a widgets app and did nothing here.
    // Click (left or right): its menu when it has one (like a macOS menu bar extra: many apps, DashBeam
    // for one, do nothing on the plain "activate"), else the app's main action; middle click = the main
    // action. Items are looked up by id each time (an item goes when its app quits).
    function trayItem(id) {
        return SystemTray.items.values.find(i => i.id === id) || null;
    }
    function trayMenu(id) {
        const item = trayItem(id);
        return item && item.hasMenu ? item.menu : null;
    }
    function trayTitle(id) {
        const item = trayItem(id);
        return item ? item.tooltipTitle || item.title || "" : "";
    }
    function trayMain(id) {
        const item = trayItem(id);
        if (item)
            item.activate();
    }
    // a click on it does something: it has a menu, or it isn't only a menu (it has a main action)
    function trayClickable(item) {
        return !!item && (item.hasMenu || !item.onlyMenu);
    }
    function trayScroll(item, delta) {
        if (item)
            item.scroll(delta, false);
    }
}
