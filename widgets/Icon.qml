import QtQuick
import QtQuick.Shapes

import "../services"

// Monochrome icon from assets/icons, drawn as vector paths (Svg.icon reads the file: ordinary SVGs, shapes,
// fills and strokes, groups and transforms; services/svg.js): sharp at any size and screen scale, in one
// `color` (bindable, animatable). Fits inside its box keeping the SVG's proportions, centred.
// Everything with the same paint style is one path (svg.js merges them): a filled icon is one, Lucide's
// stroked ones one, a mix two.
Item {
    id: icon

    // icon file name from the config (e.g. "wifi-android-3.svg"); empty = draws nothing
    property string name
    property color color: palette.windowText
    // viewBox units -> pixels, when the user of the icon picks it (e.g. Battery snapping to device pixels);
    // 0 = fit the box
    property real fixedScale: 0
    // pixels the drawing is grown by on every side (a round stroke around it, in its color): CutoutBadge's
    // cut, the glyph plus a margin. 0 = as drawn
    property real grow: 0

    readonly property var glyph: Svg.icon(name)
    readonly property real gx: glyph ? glyph.x : 0
    readonly property real gy: glyph ? glyph.y : 0
    readonly property real gw: glyph ? glyph.w : 1
    readonly property real gh: glyph ? glyph.h : 1
    // viewBox units -> pixels
    readonly property real k: fixedScale > 0 ? fixedScale : Math.min(width / gw, height / gh)
    // where the viewBox's corner is drawn, in this item (the drawing is centred in the box)
    readonly property real ox: (width - gw * k) / 2 - gx * k
    readonly property real oy: (height - gh * k) / 2 - gy * k

    // the first two paint styles (a filled icon, a stroked one, or one of each: every icon set we know of);
    // a file with more is reported by Svg. Two fixed paths, no Repeater: an Icon costs ~0.08 ms to create,
    // and lists make many (a Repeater here doubled it)
    readonly property var first: glyph && glyph.layers.length > 0 ? glyph.layers[0] : null
    readonly property var second: glyph && glyph.layers.length > 1 ? glyph.layers[1] : null

    component Layer: ShapePath {
        property var layer: null
        readonly property bool filled: !!layer && layer.fill
        fillColor: filled ? icon.color : "transparent"
        strokeColor: !layer || (filled && icon.grow <= 0) ? "transparent" : icon.color
        // `scale` moves the points only: the stroke is sized in pixels (negative = no stroke); growing adds
        // a round stroke 2 * grow wide (half of it lands outside)
        strokeWidth: !layer || (filled && icon.grow <= 0) ? -1 : (filled ? 0 : layer.stroke * icon.k) + 2 * icon.grow
        // (worked out once per file by Svg; round while growing: an even margin all round)
        capStyle: icon.grow > 0 ? ShapePath.RoundCap : layer ? layer.capStyle : ShapePath.FlatCap
        joinStyle: icon.grow > 0 ? ShapePath.RoundJoin : layer ? layer.joinStyle : ShapePath.MiterJoin
        fillRule: layer ? layer.fillRule : ShapePath.WindingFill
        scale: Qt.size(icon.k, icon.k)
        PathSvg {
            path: layer ? layer.path : ""
        }
    }

    Shape {
        visible: !!icon.first
        // the paths are drawn in viewBox coordinates: shift so the viewBox's corner lands on the fitted box
        x: icon.ox
        y: icon.oy
        preferredRendererType: Shape.CurveRenderer

        Layer {
            layer: icon.first
        }
        Layer {
            layer: icon.second
        }
    }
}
