import QtQuick
import QtQuick.Shapes

import "../services"
import "../services/system" as Sys

// One rounded screen corner (config screenCorners): paints the area outside a corner of radius
// Sys.Niri.screenCornerRadius, smoothed like the island's (screenCorners.smoothing: the curve starts further
// along the edges and blends into them; Sys.Niri.screenCorner), drawn for the top-left corner in a `size`
// square (Sys.Niri.screenCorner.p); `rotation` (multiples of 90) turns it into the others.
// Used by ScreenCorners (one overlay window per corner).
Shape {
    id: corner

    property real size: Sys.Niri.screenCorner.p

    width: size
    height: size
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeWidth: -1
        fillColor: Config.screenCorners.color
        // the straight sides start one pixel past the edges, so edge antialiasing never leaves a faint
        // line along the screen border (the overflow is clipped by the window). The curve runs from the
        // left edge (0, size) up to the top edge (size, 0).
        PathSvg {
            path: {
                const q = Sys.Niri.screenCorner, n = v => v.toFixed(2);
                return "M -1 " + n(q.p) + " L 0 " + n(q.p) + Config.cornerSvg(q, 3) + " L " + n(q.p) + " -1 L -1 -1 Z";
            }
        }
    }
}
