import QtQuick
import qs.motion
import qs.theme

// A Settings row, inside a Card: icon, name, detail below and, on the right,
// what you touch (a Toggle) or a status text.
//
//     ListRow { name: "Handy"; detail: "voice dictation"; icon: "/usr/…/handy.png"
//               symbol: "graphic_eq"; running: true; Toggle { ... } }
//
// The icon is the `icon` image (path on disk, already resolved in another
// process: looking it up here costs milliseconds per icon) or, with no image or
// if it doesn't load, `symbol` in a tile. `interactive`: hover tints the row
// (`snappy`) and a click anywhere fires `activated` (the owner uses it for the
// toggle: the whole row is the click area).
Item {
    id: root

    property string name
    property string detail
    // Theme.warning for a warning in the detail.
    property color detailColor: Theme.textMuted
    // Text on the right when there is no control (read only).
    property string status
    property string icon
    property string symbol
    // A Theme.success dot next to the name: it is running now.
    property bool running: false
    property bool interactive: false
    // Line on top: every row but the first of its card.
    property bool divider: false
    default property alias trailing: trailingBox.data

    signal activated()
    readonly property bool hovered: area.containsMouse

    readonly property int lead: Theme.hitTarget
    readonly property bool hasIcon: icon !== "" || symbol !== ""

    implicitHeight: Theme.hitTarget + Theme.space.lg

    Spring {
        id: hover
        token: area.containsMouse ? Motion.snappy : Motion.hoverLeave
        to: area.containsMouse && root.interactive ? 1 : 0
        fade: true
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: root.interactive
        enabled: root.interactive
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.activated()
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: Theme.space.xs
        radius: Theme.radius.sm
        color: Theme.hoverTint
        opacity: hover.value
        visible: opacity > 0
    }

    Rectangle {
        x: Theme.space.md + (root.hasIcon ? root.lead + Theme.space.md : 0)
        width: parent.width - x - Theme.space.md
        height: 1
        color: Theme.divider
        visible: root.divider
    }

    // --- The icon -------------------------------------------------------

    Item {
        id: leading

        x: Theme.space.md
        anchors.verticalCenter: parent.verticalCenter
        width: root.lead
        height: root.lead
        visible: root.hasIcon

        readonly property bool imageOk: root.icon !== "" && image.status === Image.Ready

        Rectangle {
            anchors.fill: parent
            radius: Theme.radius.sm
            color: Theme.tile
            visible: !leading.imageOk
        }
        SymbolIcon {
            anchors.centerIn: parent
            name: root.symbol || "apps"
            size: Theme.space.lg + Theme.space.xs
            color: Theme.textMuted
            visible: !leading.imageOk
        }
        Image {
            id: image

            anchors.fill: parent
            anchors.margins: Theme.space.xs / 2
            source: root.icon !== "" ? `file://${root.icon}` : ""
            sourceSize.width: width * 2
            sourceSize.height: height * 2
            asynchronous: true
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            opacity: loaded.value
        }
        // The image loads on another thread: it enters with a fade, no pop-in.
        Spring {
            id: loaded
            token: Motion.snappy
            to: image.status === Image.Ready ? 1 : 0
            fade: true
        }
    }

    // --- The texts ------------------------------------------------------

    Column {
        anchors.left: root.hasIcon ? leading.right : parent.left
        anchors.leftMargin: Theme.space.md
        anchors.right: trailingBox.left
        anchors.rightMargin: Theme.space.md
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.space.xs / 2

        Row {
            width: parent.width
            spacing: Theme.space.sm

            Text {
                id: nameText

                width: Math.min(implicitWidth, parent.width - (dot.visible ? dot.width + parent.spacing : 0))
                text: root.name
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
                elide: Text.ElideRight
            }
            Rectangle {
                id: dot

                anchors.verticalCenter: nameText.verticalCenter
                width: Theme.space.xs + Theme.space.xs / 2
                height: width
                radius: width / 2
                color: Theme.success
                visible: root.running
            }
        }
        Text {
            width: parent.width
            text: root.detail
            visible: text !== ""
            font: Theme.type.caption
            color: root.detailColor
            renderType: Theme.textRenderType
            elide: Text.ElideRight
        }
    }

    Row {
        id: trailingBox

        anchors.right: parent.right
        anchors.rightMargin: Theme.space.md
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.space.sm

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.status
            visible: text !== ""
            font: Theme.type.caption
            color: Theme.textMuted
            renderType: Theme.textRenderType
        }
    }
}
