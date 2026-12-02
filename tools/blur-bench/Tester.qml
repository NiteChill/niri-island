import QtQuick
import Quickshell
import Quickshell.Wayland
import "services"
// Stuck-blur bench: a checkerboard under the dropdowns, double-click-speed open / close of battery and
// Wi-Fi, the checkerboard redrawing (inverting) around each close like a window losing / regaining the
// keyboard, and a screencopy before each opening and after each closing (no clipboard involved).
Item {
    id: t
    property string out: ""
    property int cycles: 60
    property int cycle: 0
    property bool invert: false
    property var delays: [80, 100, 120, 140, 160, 180, 200, 220, 240, 260, 280, 300, 90, 110, 130, 150, 170, 190, 210, 230]
    PanelWindow {
        screen: Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "test-checker"
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; right: true }
        margins.top: 40
        implicitWidth: 420
        implicitHeight: 380
        color: "white"
        mask: Region {}
        Grid {
            columns: 42
            Repeater {
                model: 42 * 38
                Rectangle { required property int index; width: 10; height: 10; color: ((index % 42 + Math.floor(index / 42)) % 2 === 0) !== t.invert ? "black" : "white" }
            }
        }
    }
    PanelWindow {
        screen: Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "test-capture"
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; left: true }
        implicitWidth: 1
        implicitHeight: 1
        color: "transparent"
        mask: Region {}
        ScreencopyView { id: view; width: Quickshell.screens[0].width; height: Quickshell.screens[0].height; captureSource: Quickshell.screens[0]; live: false }
    }
    function shot(name, then) {
        view.captureFrame();
        grabLater.name = name; grabLater.then = then; grabLater.restart();
    }
    Timer { id: grabLater; property string name; property var then; interval: 250
        onTriggered: view.grabToImage(r => { r.saveToFile(t.out + name + ".png"); if (then) then(); }) }
    // the screen's logical width, for the measurement (the captures are in device pixels)
    Timer { interval: 3500; running: true; onTriggered: { console.warn("BENCH-SCREEN", Quickshell.screens[0].width); t.step(); } }
    function step() {
        if (cycle >= cycles) { console.warn("TEST done"); return; }
        const c = cycle;
        shot("c" + c + "-before", () => {
            Activity.open(c % 2 ? "wifi" : "battery");
            closeT.interval = t.delays[c % t.delays.length];
            closeT.restart();
            flipOpen.restart();
        });
    }
    Timer { id: flipOpen; interval: 30; onTriggered: t.invert = !t.invert }
    Timer { id: flipClose1; interval: 16; onTriggered: t.invert = !t.invert }
    Timer { id: flipClose2; interval: t.cycle % 3 === 0 ? 60 : t.cycle % 3 === 1 ? 120 : 200; onTriggered: t.invert = !t.invert }
    Timer { id: closeT; onTriggered: { Activity.open("idle"); flipClose1.restart(); flipClose2.restart(); afterT.restart(); } }
    Timer { id: afterT; interval: 500; onTriggered: t.shot("c" + t.cycle + "-after", () => { t.cycle++; t.step(); }) }
}
