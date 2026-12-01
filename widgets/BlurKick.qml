import QtQuick

import "../services"

// Makes sure niri applies every change of a window's blur regions (shell.qml's topBar and dockWindow hold
// one each, in a screen corner, under the rounded corner's black).
// Why: the blur region is window state niri applies with the window's next frame (a wl_surface commit),
// but Quickshell sends it from the main thread while frames are committed from the render thread. A change
// made just after the last frame of an animation was never committed: a blur removed that way stayed on
// screen (2026-12-02, the user: "I spam swap panels then close with the icon it just doesn't get removed"),
// one added that way came late or never ("the blur has to be strict"). kick() after every change redraws
// one invisible pixel for panel.blur.commitFrames frames, then once more panel.blur.commitLate ms later,
// so a commit always follows the change.
Rectangle {
    id: kicker

    property bool flip: false
    property int framesLeft: 0

    width: 1
    height: 1
    // two colors no one can tell apart (1/255 of black): each flip is a new frame
    color: Qt.rgba(0, 0, 0, flip ? 1 / 255 : 2 / 255)

    function kick() {
        framesLeft = Config.panel.blur.commitFrames;
        frames.restart();
        late.restart();
    }
    Timer {
        id: frames
        interval: Config.panel.blur.commitInterval
        repeat: true
        onTriggered: {
            kicker.flip = !kicker.flip;
            if (--kicker.framesLeft <= 0)
                stop();
        }
    }
    Timer {
        id: late
        interval: Config.panel.blur.commitLate
        onTriggered: kicker.flip = !kicker.flip
    }
}
