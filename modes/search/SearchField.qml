pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell

import "../../services"
import "../../services/system" as Sys
import "../../island"
import "../../widgets"

// The launcher's field, in the notch (SearchMode): the text input (`input`: the keyboard never leaves it), the
// pill a prefix turns into (`pill`: the kind's icon and name; Backspace on an empty field removes it), the
// placeholder, the completion ("— Open") and the top hit's icon. Moved out of SearchMode on 2026-12-02; its
// id there is still `content`.
Item {
    id: content
    required property var mode
    property alias input: input
    property alias pill: pill
    x: content.mode.layout.padding
    y: content.mode.layout.fieldPadding
    width: content.mode.implicitWidth - 2 * content.mode.layout.padding
    height: content.mode.layout.inputHeight

    // pill for the current scope ("Files"), in front of the text. Appears: the text slides aside
    // (room spring), then the pill pops in (scale spring + fade). Removed: the reverse.
    property real pillRoom: content.mode.scope !== "" ? pill.width + Config.search.pill.gap : 0
    Behavior on pillRoom {
        SpringAnimation {
            spring: Config.spring(Config.search.pill.room).spring
            damping: Config.spring(Config.search.pill.room).damping
            epsilon: 0.25
        }
    }
    Icon {
        id: magnifier
        anchors.left: parent.left
        anchors.verticalCenter: input.verticalCenter
        // Apple's Spotlight field has none: the text starts at the edge's padding
        visible: content.mode.layout.showSearchIcon
        width: visible ? content.mode.layout.searchIconSize : 0
        height: content.mode.layout.searchIconSize
        name: content.mode.layout.searchIcon
        color: palette.placeholderText
    }
    Item {
        id: pill
        anchors.left: magnifier.right
        anchors.leftMargin: magnifier.visible ? content.mode.layout.searchIconGap : 0
        anchors.verticalCenter: input.verticalCenter
        width: pillRow.implicitWidth + 2 * Config.search.pill.padding
        height: Config.search.pill.height
        transformOrigin: Item.Left
        opacity: content.mode.scope !== "" ? 1 : 0
        scale: content.mode.scope !== "" ? 1 : Config.search.pill.pop.from
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation {
                duration: Config.search.pill.fade
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            SpringAnimation {
                spring: Config.spring(Config.search.pill.pop).spring
                damping: Config.spring(Config.search.pill.pop).damping
                epsilon: 0.001
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Config.corner("pill", height)
            color: palette.windowText
            opacity: Config.search.pill.opacity
        }
        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: Config.search.pill.spacing
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: Config.search.pill.iconSize
                height: Config.search.pill.iconSize
                name: Config.search[content.mode.pillKind].pillIcon
                color: palette.windowText
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: Config.search[content.mode.pillKind].label
                font.pixelSize: Config.search.pill.textSize
            }
        }
    }

    TextInput {
        id: input
        objectName: "searchInput"
        anchors.left: magnifier.right
        anchors.leftMargin: (magnifier.visible ? content.mode.layout.searchIconGap : 0) + content.pillRoom
        anchors.right: parent.right
        anchors.rightMargin: topHit.visible ? topHit.width + content.mode.layout.searchIconGap : 0
        anchors.top: parent.top
        height: content.mode.layout.inputHeight
        verticalAlignment: TextInput.AlignVCenter
        color: palette.windowText
        selectionColor: Qt.alpha(palette.windowText, content.mode.layout.textSelectionOpacity)
        selectedTextColor: palette.windowText
        font.family: Config.font.family
        font.variableAxes: Config.axes(content.mode.layout.inputSize, Config.font.weight)
        font.weight: Config.font.weight
        font.pixelSize: content.mode.layout.inputSize
        clip: true
        onTextChanged: {
            // a prefix typed (or pasted) at the start becomes the pill
            const p = content.mode.scope === "" ? search.prefixOf(text) : null;
            if (p) {
                content.mode.scope = p.kind;
                text = text.slice(p.prefix.length).replace(/^\s+/, "");   // re-enters here with the rest
                return;
            }
            content.mode.query = text;
        }
        // every key goes through handleKey (a test drives it with plain { key, modifiers } objects)
        Keys.onPressed: event => content.mode.handleKey(event)

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text.length === 0
            text: content.mode.scope !== "" ? Config.search[content.mode.scope].placeholder : content.mode.layout.placeholder
            color: palette.placeholderText
            font.pixelSize: content.mode.layout.inputSize
        }

        // Apple's completion: right after what's typed, "— Open" (what Enter does to the selected result)
        // in grey on a soft highlight (search.completion)
        Rectangle {
            id: completion
            readonly property var hit: content.mode.showGrid ? null : content.mode.results[content.mode.selected] || null
            visible: content.mode.layout.completion.show && input.text.length > 0 && hit !== null
            x: input.contentWidth + content.mode.layout.completion.gap
            anchors.verticalCenter: parent.verticalCenter
            width: completionText.implicitWidth + 2 * content.mode.layout.completion.padding
            height: completionText.implicitHeight + 2 * content.mode.layout.completion.paddingY
            radius: Config.corner("small", height)
            color: Qt.alpha(palette.windowText, content.mode.layout.completion.opacity)
            StyledText {
                id: completionText
                anchors.centerIn: parent
                color: palette.placeholderText
                font.pixelSize: content.mode.layout.inputSize
                text: completion.hit ? "— " + (content.mode.layout.verbs[completion.hit.kind] || "") : ""
            }
        }
    }

    // the selected result's icon at the field's right end (Apple's top hit)
    Item {
        id: topHit
        readonly property var hit: content.mode.showGrid ? null : content.mode.results[content.mode.selected] || null
        visible: content.mode.layout.topHitSize > 0 && input.text.length > 0 && hit !== null
        anchors.right: parent.right
        anchors.verticalCenter: input.verticalCenter
        width: content.mode.layout.topHitSize
        height: content.mode.layout.topHitSize
        Image {
            anchors.fill: parent
            visible: !!(topHit.hit && topHit.hit.app)
            source: topHit.hit && topHit.hit.app ? Sys.Launcher.appIcon(topHit.hit.app.icon) || Quickshell.iconPath(topHit.hit.app.icon, "application-x-executable") : ""
            sourceSize.width: width * 2
            sourceSize.height: height * 2
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }
        Rectangle {
            anchors.fill: parent
            visible: !!(topHit.hit && !topHit.hit.app)
            radius: Config.corner("tile", height)
            color: Qt.alpha(palette.windowText, Config.activity.badgeOpacity)
            Icon {
                anchors.centerIn: parent
                width: parent.width * content.mode.layout.panelIconScale
                height: width
                color: palette.windowText
                name: topHit.hit && !topHit.hit.app && topHit.hit.icon ? topHit.hit.icon : ""
            }
        }
    }
}
