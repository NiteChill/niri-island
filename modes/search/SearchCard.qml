pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell

import "../../services"
import "../../services/system" as Sys
import "../../island"
import "../../widgets"

// The launcher's card under the notch (SearchMode; Apple's Spotlight card): it bounces out of the notch
// (split, springing; joined to it by a liquid neck until it snaps), black at the top fading to see-through
// over niri's blur, a glass rim; inside, the grid (nothing typed: SearchGrid) or the chips and the results
// (SearchResultList), crossfading. Hung under the notch out of its clip (Island.below, set by shell.qml).
// Moved out of SearchMode on 2026-12-02; its id there is still `pane`, and `grid` / `view` are its own.
Item {
    id: pane
    required property var mode
    required property var field
    required property var splitAnim
    property alias grid: grid
    property alias view: view
    parent: pane.mode.island && pane.mode.island.below ? pane.mode.island.below : mode
    x: -width / 2
    y: pane.mode.layout.gap
    width: pane.mode.layout.width
    height: h

    readonly property var look: pane.mode.layout.panel
    // 0 = merged into the notch, 1 = at its place (a little past it while it bounces)
    property real split: 0
    // hidden once the body is back behind the notch (the rest of the merge spring settles out of sight)
    visible: pane.splitAnim.running || (split > 0 && bodyY + bodyHeight > notchBottom + 0.5)

    // the notch, in the pill's coordinates (underNotch rides its bottom centre)
    readonly property Item notch: pane.mode.island
    readonly property real notchWidth: notch ? notch.width : width
    readonly property real notchHeight: notch ? notch.height : 0
    readonly property real notchCorner: notch ? (notch.attached ? notch.attachedCorner : notch.corner) : 0
    readonly property real notchBottom: -y

    // the body now: born look.birthWidth of its width (never wider than the notch's flat bottom) and
    // look.birthHeight tall, hidden just above the notch's bottom edge; at split 1, the pane itself.
    // Opening, it moves out and grows as one. Closing (`merging`, 2026-11-25, the user: "more like one
    // eating the other while shrinking", not two shapes heading to one point): its top rises into the
    // notch first (by look.mergeGapAt, so the liquid joins them from the start), and its bottom edge
    // rises after it, the pill swallowed by the notch, on a quicker spring than the notch's (merge)
    property bool merging: false
    readonly property real birthWidth: Math.max(0, Math.min(width * look.birthWidth, notchWidth - 2 * notchCorner))
    readonly property real birthY: notchBottom - look.birthHeight
    readonly property real bodyWidth: Math.max(0, birthWidth + (width - birthWidth) * split)
    readonly property real topShown: merging ? Math.max(0, Math.min(1, (split - look.mergeGapAt) / Math.max(0.001, 1 - look.mergeGapAt))) : split
    readonly property real bodyY: birthY + (0 - birthY) * topShown
    readonly property real bodyBottom: merging ? notchBottom + (height - notchBottom) * split : bodyY + look.birthHeight + (height - look.birthHeight) * split
    readonly property real bodyHeight: Math.max(0, bodyBottom - bodyY)
    readonly property real bodyX: (width - bodyWidth) / 2
    readonly property real bodyCorner: Math.min(Config.corner("island", bodyHeight), bodyHeight / 2)
    // the content: fades in over the last part of the split (and out first when merging)
    readonly property real contentShown: Math.max(0, Math.min(1, (split - look.contentFrom) / Math.max(0.001, 1 - look.contentFrom)))

    // the height: jumps when it appears, springs while it's shown (direction set before the value, so
    // the Behavior picks the right spring)
    property real h: 0
    property bool shrinking: false
    property bool jumping: false
    readonly property var motion: Config.spring(shrinking ? Config.island.shrink : Config.island.expand)
    function jumpTo(v) {
        jumping = true;
        h = v;
        jumping = false;
    }
    function springTo(v) {
        if (v === h)
            return;
        shrinking = v < h;
        h = v;
    }
    Behavior on h {
        enabled: !pane.jumping
        SpringAnimation {
            spring: pane.motion.spring
            damping: pane.motion.damping
            epsilon: 0.5
        }
    }

    // white on the dark card (it isn't inside the notch, so it doesn't inherit its colors). The window color
    // is see-through like the card, so its list's edge fades mask the list (ScrollFade)
    palette.window: Qt.alpha(Config.island.color, tintMid)
    palette.windowText: Config.colors.text
    // secondary text on the glass: translucent white (Apple's vibrancy), readable over any background
    palette.placeholderText: Qt.alpha(Config.colors.text, look.secondaryOpacity)

    // ---- the liquid between the notch and the pill ----
    // The smooth union of the two shapes (signed distances joined by a polynomial smooth-min of reach
    // look.goo): it fills the corner where the pill comes out from under the notch, then stretches into
    // a neck that thins and snaps once they're look.goo / 2 apart, the way Liquid Glass shapes split.
    // Solved row by row (each row's edge found by bisection) only while they're that close; elsewhere
    // the union is just the two shapes, already drawn. Both shapes are taken a hair inside their drawn
    // outline (look.gooInset), so only the liquid itself shows.
    function boxDistance(px, py, cx, cy, hw, hh, r) {
        const qx = Math.abs(px - cx) - hw + r, qy = Math.abs(py - cy) - hh + r;
        return Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - r;
    }
    readonly property real gap: bodyY - notchBottom
    readonly property bool liquid: visible && notch !== null && look.goo > 0 && gap < look.goo / 2 && bodyHeight > 0
    readonly property string gooPath: {
        if (!liquid)
            return "";
        const k = look.goo, inset = look.gooInset, cx = width / 2;
        // the notch: a box reaching far up (only its bottom matters), its bottom corners rounded
        const nHalfW = notchWidth / 2 - inset, nR = Math.max(0, Math.min(notchCorner - inset, nHalfW));
        const nHalfH = Math.max(notchHeight, k) * 4, nCy = notchBottom - inset - nHalfH;
        const bHalfW = bodyWidth / 2 - inset, bHalfH = bodyHeight / 2 - inset;
        if (bHalfW <= 0 || bHalfH <= 0)
            return "";
        const bR = Math.max(0, Math.min(bodyCorner - inset, bHalfW, bHalfH)), bCy = bodyY + bodyHeight / 2;
        const field = (x, y) => {
            const a = boxDistance(x, y, cx, nCy, nHalfW, nHalfH, nR);
            const b = boxDistance(x, y, cx, bCy, bHalfW, bHalfH, bR);
            const hh = Math.max(k - Math.abs(a - b), 0) / k;
            return Math.min(a, b) - hh * hh * k / 4;
        };
        // the rows where the two can blend: from the notch's corners to below the pill's top corners
        const top = notchBottom - Math.max(nR, k), bottom = Math.min(bodyY + bodyHeight, bodyY + Math.max(bR, k) + k);
        const maxHalf = Math.max(nHalfW, bHalfW) + k;
        const step = look.gooStep;
        const n = v => v.toFixed(2);
        let path = "", left = [];
        const flush = () => {
            if (left.length > 1) {
                path += "M " + n(cx - left[0][0]) + " " + n(left[0][1]);
                for (let i = 1; i < left.length; i++)
                    path += " L " + n(cx - left[i][0]) + " " + n(left[i][1]);
                for (let i = left.length - 1; i >= 0; i--)
                    path += " L " + n(cx + left[i][0]) + " " + n(left[i][1]);
                path += " Z ";
            }
            left = [];
        };
        for (let y = top; y <= bottom + step / 2; y += step) {
            if (field(cx, y) >= 0) {
                flush();
                continue;
            }
            let lo = 0, hi = maxHalf;
            for (let i = 0; i < 14; i++) {
                const mid = (lo + hi) / 2;
                if (field(cx + mid, y) < 0)
                    lo = mid;
                else
                    hi = mid;
            }
            left.push([lo, y]);
        }
        flush();
        return path;
    }
    // (cut off at the card's top edge: both are see-through, and where the neck overlapped the card the
    // two tints stacked into a dark band across it, 2026-11-30)
    Item {
        id: neckClip
        readonly property real topEdge: pane.notchBottom
        y: topEdge
        width: pane.width
        height: Math.max(0, pane.bodyY - topEdge)
        clip: true
        visible: pane.liquid
        Shape {
            y: -neckClip.topEdge
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                // the card's top tint: where the neck meets it, it's that dark
                fillColor: pane.tintTop
                strokeColor: "transparent"
                strokeWidth: -1
                PathSvg {
                    path: pane.gooPath
                }
            }
        }
    }

    // ---- the card's own shape: Apple's Spotlight / Siri card, black at the top fading to see-through at
    // the bottom (look.tint's stops) over niri's blur (Frost); with the blur off
    // (panel.blur.enabled), the island's solid black ----
    readonly property bool glassy: Config.panel.blur.enabled
    // the tint comes in as the card comes out (it was born at full darkness: a dark flash over a light
    // screen as it opened, 2026-11-30), over the first look.tintFrom of the split
    readonly property real tintShown: Math.max(0, Math.min(1, split / Math.max(0.01, look.tintFrom)))
    // the tint drawn: a smooth curve through look.tint's stops (16 samples: straight between a few stops,
    // each showed a line)
    readonly property var tintCurve: Config.smoothCurve(look.tint.positions, look.tint.opacities.map(o => (glassy ? o : 1) * tintShown), 16)
    // the card's top (where the liquid neck meets it) and its middle (the list's window color)
    readonly property color tintTop: Qt.alpha(Config.island.color, tintCurve[0][1])
    readonly property real tintMid: tintCurve[Math.floor(tintCurve.length / 2)][1]
    function tintPos(i) {
        return tintCurve[i][0];
    }
    function tintColor(i) {
        return Qt.alpha(Config.island.color, Math.max(0, Math.min(1, tintCurve[i][1])));
    }

    // Everything of the card is cut at the field's bottom edge: it's born behind the field and goes back
    // into it, and since the field is glass (clear at its bottom), the card's dark top and the neck showed
    // through it as the card came out or went back in (2026-12-01, "a little visual glitch")
    Item {
        id: belowField
        y: pane.notchBottom
        width: pane.width
        height: Math.max(0, pane.height - pane.notchBottom + pane.look.birthHeight)
        clip: true
        Item {
            y: -pane.notchBottom
            width: pane.width
            height: pane.height
            // the glass stops look.glassGap under the field: niri joins blur rows that touch into one
            // shape, and since its glass draws that shape (not our drawing), the card going back in became
            // one slab as wide as the field with its bottom rising (2026-12-03, "it just becomes the size
            // of the input and slides up")
            Item {
                id: glassClip
                y: pane.notchBottom + pane.look.glassGap
                width: pane.width
                height: Math.max(0, pane.height - y)
            }
            Frost {
                x: pane.bodyX
                y: pane.bodyY
                width: pane.bodyWidth
                height: pane.bodyHeight
                radius: pane.bodyCorner
                active: pane.visible && pane.bodyHeight > 0
                clipTo: glassClip
                // Spotlight's own blur window (neutral, no vibrancy: Frost.group)
                blurGroup: "spotlight"
            }
            Rectangle {
                x: pane.bodyX
                y: pane.bodyY
                width: pane.bodyWidth
                height: pane.bodyHeight
                visible: Config.island.cornerSmoothing <= 0
                radius: pane.bodyCorner
                gradient: Gradient {
                    GradientStop {
                        position: pane.tintPos(0)
                        color: pane.tintColor(0)
                    }
                    GradientStop {
                        position: pane.tintPos(1)
                        color: pane.tintColor(1)
                    }
                    GradientStop {
                        position: pane.tintPos(2)
                        color: pane.tintColor(2)
                    }
                    GradientStop {
                        position: pane.tintPos(3)
                        color: pane.tintColor(3)
                    }
                    GradientStop {
                        position: pane.tintPos(4)
                        color: pane.tintColor(4)
                    }
                    GradientStop {
                        position: pane.tintPos(5)
                        color: pane.tintColor(5)
                    }
                    GradientStop {
                        position: pane.tintPos(6)
                        color: pane.tintColor(6)
                    }
                    GradientStop {
                        position: pane.tintPos(7)
                        color: pane.tintColor(7)
                    }
                    GradientStop {
                        position: pane.tintPos(8)
                        color: pane.tintColor(8)
                    }
                    GradientStop {
                        position: pane.tintPos(9)
                        color: pane.tintColor(9)
                    }
                    GradientStop {
                        position: pane.tintPos(10)
                        color: pane.tintColor(10)
                    }
                    GradientStop {
                        position: pane.tintPos(11)
                        color: pane.tintColor(11)
                    }
                    GradientStop {
                        position: pane.tintPos(12)
                        color: pane.tintColor(12)
                    }
                    GradientStop {
                        position: pane.tintPos(13)
                        color: pane.tintColor(13)
                    }
                    GradientStop {
                        position: pane.tintPos(14)
                        color: pane.tintColor(14)
                    }
                    GradientStop {
                        position: pane.tintPos(15)
                        color: pane.tintColor(15)
                    }
                }
            }
            Shape {
                x: pane.bodyX
                y: pane.bodyY
                width: pane.bodyWidth
                height: pane.bodyHeight
                visible: Config.island.cornerSmoothing > 0
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: -1
                    // laid along the card's final height, not the body's growing one (that stretched the
                    // gradient as the card came out)
                    fillGradient: LinearGradient {
                        x1: 0
                        y1: -pane.bodyY
                        x2: 0
                        y2: pane.height - pane.bodyY
                        GradientStop {
                            position: pane.tintPos(0)
                            color: pane.tintColor(0)
                        }
                        GradientStop {
                            position: pane.tintPos(1)
                            color: pane.tintColor(1)
                        }
                        GradientStop {
                            position: pane.tintPos(2)
                            color: pane.tintColor(2)
                        }
                        GradientStop {
                            position: pane.tintPos(3)
                            color: pane.tintColor(3)
                        }
                        GradientStop {
                            position: pane.tintPos(4)
                            color: pane.tintColor(4)
                        }
                        GradientStop {
                            position: pane.tintPos(5)
                            color: pane.tintColor(5)
                        }
                        GradientStop {
                            position: pane.tintPos(6)
                            color: pane.tintColor(6)
                        }
                        GradientStop {
                            position: pane.tintPos(7)
                            color: pane.tintColor(7)
                        }
                        GradientStop {
                            position: pane.tintPos(8)
                            color: pane.tintColor(8)
                        }
                        GradientStop {
                            position: pane.tintPos(9)
                            color: pane.tintColor(9)
                        }
                        GradientStop {
                            position: pane.tintPos(10)
                            color: pane.tintColor(10)
                        }
                        GradientStop {
                            position: pane.tintPos(11)
                            color: pane.tintColor(11)
                        }
                        GradientStop {
                            position: pane.tintPos(12)
                            color: pane.tintColor(12)
                        }
                        GradientStop {
                            position: pane.tintPos(13)
                            color: pane.tintColor(13)
                        }
                        GradientStop {
                            position: pane.tintPos(14)
                            color: pane.tintColor(14)
                        }
                        GradientStop {
                            position: pane.tintPos(15)
                            color: pane.tintColor(15)
                        }
                    }
                    PathSvg {
                        path: pane.bodyWidth > 0 && pane.bodyHeight > 0 ? Config.roundedRectPath(pane.bodyWidth, pane.bodyHeight, pane.bodyCorner, Config.island.cornerSmoothing) : ""
                    }
                }
            }

            // a light veil over it: Apple's card reads lighter than the screen beside it, not darker
            Shape {
                x: pane.bodyX
                y: pane.bodyY
                width: pane.bodyWidth
                height: pane.bodyHeight
                visible: pane.look.lift > 0
                opacity: pane.tintShown
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: -1
                    fillColor: Qt.alpha(Config.colors.text, pane.look.lift)
                    PathSvg {
                        path: pane.bodyWidth > 0 && pane.bodyHeight > 0 ? Config.roundedRectPath(pane.bodyWidth, pane.bodyHeight, pane.bodyCorner, Config.island.cornerSmoothing) : ""
                    }
                }
            }
            GlassRim {
                x: pane.bodyX
                y: pane.bodyY
                width: pane.bodyWidth
                height: pane.bodyHeight
                radius: pane.bodyCorner
                opacity: pane.tintShown
                // Spotlight's own edge (search.rim): no dark ring outside, unlike the menus'
                look: Config.search.rim
            }

            // the content, at its place in the pane, cut to the body while it splits
            Item {
                id: bodyClip
                x: pane.bodyX
                y: pane.bodyY
                width: pane.bodyWidth
                height: pane.bodyHeight
                clip: pane.split < 1
                opacity: pane.contentShown
                visible: opacity > 0
                Item {
                    x: -bodyClip.x
                    y: -bodyClip.y
                    width: pane.width
                    height: pane.height

                    // the content, clipped to the pill while its height springs
                    Item {
                        id: paneContent
                        x: pane.mode.layout.cardPadding
                        y: pane.mode.layout.cardPadding
                        // a soft shadow under everything in it, so white text stays readable on the clear glass
                        // over a light screen (Apple's glass adapts to what's behind it; a shell can't see that)
                        layer.enabled: pane.look.textShadow > 0 && pane.visible
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: Config.colors.shadow
                            shadowOpacity: pane.look.textShadow
                            shadowBlur: pane.look.textShadowBlur
                            shadowVerticalOffset: pane.look.textShadowOffset
                            shadowHorizontalOffset: 0
                        }
                        width: pane.mode.contentWidth
                        height: Math.max(0, pane.height - 2 * pane.mode.layout.cardPadding)
                        clip: true

                        // ---- the grid: nothing typed ----
                        Item {
                            id: gridLayer
                            width: parent.width
                            height: pane.mode.gridViewHeight
                            opacity: pane.mode.showGrid ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity {
                                NumberAnimation {
                                    duration: pane.mode.layout.panel.swap
                                    easing.type: Easing.OutCubic
                                }
                            }

                            SearchGrid {
                                id: grid
                                mode: pane.mode
                                pinModel: pane.mode.favoriteTiles
                                appModel: pane.mode.appTiles
                                live: gridLayer.visible
                            }
                            ScrollFade {
                                anchors.fill: grid
                                view: grid
                                size: pane.mode.layout.scrollFade
                                active: pane.mode.tileCount > 0
                            }
                        }

                        // ---- results: something typed ----
                        Item {
                            id: resultsLayer
                            width: parent.width
                            height: pane.mode.viewHeight + pane.mode.chipsRoom
                            opacity: pane.mode.showGrid ? 0 : 1
                            visible: opacity > 0
                            Behavior on opacity {
                                NumberAnimation {
                                    duration: pane.mode.layout.panel.swap
                                    easing.type: Easing.OutCubic
                                }
                            }
                            // the chips: one per kind of search, a click searches only that kind
                            Row {
                                visible: pane.mode.chipsRoom > 0
                                x: pane.mode.layout.chips.inset
                                y: pane.mode.layout.chips.top
                                spacing: pane.mode.layout.chips.spacing
                                Repeater {
                                    model: pane.mode.chipKinds
                                    Rectangle {
                                        id: chip
                                        required property string modelData
                                        width: chipText.implicitWidth + 2 * pane.mode.layout.chips.padding
                                        height: pane.mode.layout.chips.height
                                        radius: Config.corner("pill", height)
                                        color: Qt.alpha(palette.windowText, chipHover.hovered ? pane.mode.layout.chips.hoverOpacity : pane.mode.layout.chips.opacity)
                                        StyledText {
                                            id: chipText
                                            anchors.centerIn: parent
                                            font.pixelSize: pane.mode.layout.chips.textSize
                                            font.weight: pane.mode.layout.titleWeight
                                            color: Qt.alpha(palette.windowText, pane.mode.layout.chips.textOpacity)
                                            text: Config.search[chip.modelData].label
                                        }
                                        HoverHandler {
                                            id: chipHover
                                            cursorShape: Qt.PointingHandCursor
                                        }
                                        TapHandler {
                                            onTapped: {
                                                pane.mode.scope = chip.modelData;
                                                pane.field.input.forceActiveFocus();
                                            }
                                        }
                                    }
                                }
                            }
                            SearchResultList {
                                id: view
                                mode: pane.mode
                                rows: pane.mode.resultRows
                            }

                            // edges fade into the island when there's more to scroll that way (a mask when blurred)
                            ScrollFade {
                                id: edgeFade
                                anchors.fill: view
                                view: view
                                size: pane.mode.layout.scrollFade
                                active: pane.mode.results.length > 0
                            }
                        }
                    }
                }
            }
        }
    }
}
