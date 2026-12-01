pragma Singleton
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io

import "svg.js" as Reader

// The SVG files the shell draws as vector Shapes: icons (widgets/Icon) and handwritings (GoodbyeMode).
// Each file is read once (synchronously: a dozen small files at startup) and parsed by svg.js, which
// takes ordinary SVGs: shapes, fills and strokes, groups, transforms (see svg.js for the list and the
// result's form). Anything it can't draw is warned about here and failed by tools/check-config.py.
Singleton {
    id: root

    // icon file name from the config (relative to assets/icons, subfolders allowed), or a full path
    // ("/…/mouse-fill.svg": icons another app provides, like the Settings app's page icons in the launcher)
    function icon(name) {
        return _read("icons", name);
    }
    // a handwriting from assets/handwriting (GoodbyeMode's "bye bye"): its `path` is drawn as one stroke
    function handwriting(name) {
        return _read("handwriting", name);
    }

    property var _cache: ({})
    function _read(folder, name) {
        if (!name)
            return null;
        const key = folder + "/" + name;
        if (key in _cache)
            return _cache[key];
        const file = fileView.createObject(root, {
            "path": name.startsWith("/") ? "file://" + name : Qt.resolvedUrl("../assets/" + key)
        });
        const g = Reader.parse(file.text());
        file.destroy();
        if (!g)
            console.warn("Svg: " + key + " has no viewBox (or size) or nothing to draw");
        else if (g.layers.length > 2)
            console.warn("Svg: " + key + " mixes " + g.layers.length + " paint styles; Icon draws the first two");
        if (g && g.unsupported.length)
            console.warn("Svg: " + key + " uses " + g.unsupported.join(", ") + ", not drawn");
        // what each ShapePath needs, worked out once per file instead of in every Icon's bindings
        if (g)
            for (const l of g.layers) {
                l.capStyle = l.cap === "round" ? ShapePath.RoundCap : l.cap === "square" ? ShapePath.SquareCap : ShapePath.FlatCap;
                l.joinStyle = l.join === "round" ? ShapePath.RoundJoin : l.join === "bevel" ? ShapePath.BevelJoin : ShapePath.MiterJoin;
                l.fillRule = l.evenOdd ? ShapePath.OddEvenFill : ShapePath.WindingFill;
            }
        _cache[key] = g;
        return g;
    }
    Component {
        id: fileView
        FileView {
            blockLoading: true
        }
    }
}
