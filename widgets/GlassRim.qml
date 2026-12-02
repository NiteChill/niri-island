import QtQuick
import QtQuick.Shapes

import "../services"

// The edge of a glass surface, like Apple's Liquid Glass: light caught by the rim, the specular part of the
// material. Measured on macOS's own surfaces (2026-12-02): menus have a thin light line inside
// their outline, the same all round, and a thin dark line just outside it (glass.rim); Spotlight a light
// top / bottom line (brighter at the bottom), faint light sides, nothing outside (search.rim); Control Center's
// pieces a bright top line with a soft glow under it, a softer bottom line, faint sides
// (quickSettings.cc.rim); the Dock a light line all round with a short glow under the top (dock.rim).
// Drawn as:
//  - a ring `width` thick inside the surface's outline (the same continuous corners), filled with a
//    vertical gradient: `top` at the top, `side` from edgeReach down to 1 - edgeReach, `bottom` at the
//    bottom (topColor / sideColor)
//  - a ring as thick just outside the outline, `outer` (outerColor): the dark line
//  - under the top edge, a glow fading from `glow` to nothing over glowReach px
// What it can't do: the refraction near the edges (that samples what's behind the surface, which only niri
// sees). Fill its surface with it (anchors.fill) and give it the surface's corner.
Shape {
    id: rim

    property real radius: 0
    property real smoothing: Config.island.cornerSmoothing
    // its look (glass.rim; the dock passes its own, dock.rim: light all round, like macOS's Dock)
    property var look: Config.glass.rim
    property real thickness: look.width
    readonly property real outerAlpha: look.outer || 0
    readonly property real glowAlpha: look.glow || 0
    readonly property string _outline: visible ? Config.roundedRectPath(width, height, radius, smoothing) : ""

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
            path: rim.visible ? rim._outline + " " + Config.roundedRectPath(rim.width - 2 * rim.thickness, rim.height - 2 * rim.thickness, Math.max(0, rim.radius - rim.thickness), rim.smoothing, rim.thickness, rim.thickness) : ""
        }
    }
    // the dark line just outside
    ShapePath {
        strokeColor: "transparent"
        strokeWidth: -1
        fillRule: ShapePath.OddEvenFill
        fillColor: Qt.alpha(rim.look.outerColor || "#000000", rim.outerAlpha)
        PathSvg {
            path: rim.visible && rim.outerAlpha > 0 ? Config.roundedRectPath(rim.width + 2 * rim.thickness, rim.height + 2 * rim.thickness, rim.radius + rim.thickness, rim.smoothing, -rim.thickness, -rim.thickness) + " " + rim._outline : ""
        }
    }
    // the glow under the top edge
    ShapePath {
        strokeColor: "transparent"
        strokeWidth: -1
        fillGradient: LinearGradient {
            x1: 0
            y1: 0
            x2: 0
            y2: rim.height
            GradientStop {
                position: 0
                color: Qt.alpha(rim.look.topColor, rim.glowAlpha)
            }
            GradientStop {
                position: Math.min(1, (rim.look.glowReach || 0) / Math.max(1, rim.height))
                color: Qt.alpha(rim.look.topColor, 0)
            }
        }
        PathSvg {
            path: rim.visible && rim.glowAlpha > 0 ? rim._outline : ""
        }
    }
}
