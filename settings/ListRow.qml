import QtQuick
import qs.motion
import qs.theme

// Una fila de la Configuración, dentro de una Tarjeta: ícono, nombre,
// detalle debajo y, a la derecha, lo que se toca (un Interruptor) o un
// texto de estado.
//
//     Fila { name: "Handy"; detail: "dictado por voz"; icon: "/usr/…/handy.png"
//            symbol: "graphic_eq"; running: true; Interruptor { ... } }
//
// El ícono es la imagen de `icon` (ruta en disco, ya resuelta en otro
// proceso: buscarla acá cuesta milisegundos por ícono) o, sin imagen o si
// no carga, `symbol` en una baldosa. `interactive`: el hover tiñe la fila
// (`snappy`) y el click en cualquier parte dispara `activated` (el dueño
// la usa para el interruptor: toda la fila es la zona de click).
Item {
    id: root

    property string name
    property string detail
    // Theme.warning para una advertencia en el detalle.
    property color detailColor: Theme.textMuted
    // Texto a la derecha cuando no hay control (solo lectura).
    property string status
    property string icon
    property string symbol
    // Un punto de Theme.success junto al nombre: está corriendo ahora.
    property bool running: false
    property bool interactive: false
    // Línea arriba: toda fila menos la primera de su tarjeta.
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

    // --- El ícono -------------------------------------------------------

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
        // La imagen carga en otro hilo: entra con un fade, sin pop-in.
        Spring {
            id: loaded
            token: Motion.snappy
            to: image.status === Image.Ready ? 1 : 0
            fade: true
        }
    }

    // --- Los textos -----------------------------------------------------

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
