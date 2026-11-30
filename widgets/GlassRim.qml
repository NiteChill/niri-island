import QtQuick
import QtQuick.Shapes

import "../services"

// The edge of a glass surface, like Apple's Liquid Glass (measured on its Spotlight field and card: a 1 pt
// line brighter than the glass along the top and bottom edges, a faint dark hairline down the sides: light
// caught by the rim, the specular part of the material). A ring `width` thick inside the surface's outline
// (the same continuous corners), filled with a vertical gradient: glass.rim.top at the top, glass.rim.side
// halfway down, glass.rim.bottom at the bottom. What it can't do: the refraction near the edges (that
// samples what's behind the surface, which only niri sees).
// Fill its surface with it (anchors.fill) and give it the surface's corner.
Shape {
    id: rim

    property real radius: 0
    property real smoothing: Config.island.cornerSmoothing
    readonly property var look: Config.glass.rim
    property real thickness: look.width

    visible: look.width > 0 && width > 2 * thickness && height > 2 * thickness
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeColor: "transparent"
        strokeWidth: -1
        fillRule: ShapePath.OddEvenFill
        fillGradient: LinearGradient {
            x1: 0
            y1: 0
            x2: 0
            y2: rim.height
            GradientStop {
                position: 0
                color: Qt.alpha(rim.look.topColor, rim.look.top)
            }
            GradientStop {
                position: rim.look.edgeReach
                color: Qt.alpha(rim.look.sideColor, rim.look.side)
            }
            GradientStop {
                position: 1 - rim.look.edgeReach
                color: Qt.alpha(rim.look.sideColor, rim.look.side)
            }
            GradientStop {
                position: 1
                color: Qt.alpha(rim.look.topColor, rim.look.bottom)
            }
        }
        PathSvg {
            path: rim.visible ? Config.roundedRectPath(rim.width, rim.height, rim.radius, rim.smoothing) + " " + Config.roundedRectPath(rim.width - 2 * rim.thickness, rim.height - 2 * rim.thickness, Math.max(0, rim.radius - rim.thickness), rim.smoothing, rim.thickness, rim.thickness) : ""
        }
    }
}
