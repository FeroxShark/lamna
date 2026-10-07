import QtQuick
import Quickshell.Widgets
import qs.maquetas
import qs.motion
import qs.theme
import qs.ui

// Una fila del portapapeles: el texto en una o dos líneas, la miniatura de
// una imagen, o un secreto tapado; y a la derecha el botón de borrar, que
// aparece con el hover o con la fila elegida. Las filas están instanciadas
// de antemano y se reciclan al scrollear (como las del launcher); cada una
// muestra la entrada de su índice o se apaga con un fade si no hay. La
// última entrada se conserva mientras se apaga.
Item {
    id: root

    property int index: 0
    // Una entrada de Portapapeles.results, o null.
    property var entry: null
    property bool selected: false
    property real radius: Theme.radius.md
    property int pad: Theme.space.sm
    // Lado de la caja de la miniatura (alto) y su ancho máximo.
    property int thumbH: Theme.space.xxl
    property int thumbMaxW: thumbH * 2

    signal picked(int index)
    signal deleteRequested(int index)

    property var shown: null
    onEntryChanged: {
        if (entry)
            shown = entry;
    }
    readonly property string kind: shown ? shown.kind : ""
    readonly property string thumb: kind === "image" ? (Portapapeles.thumbs[shown.id] ?? "") : ""

    readonly property bool animating: presence.running || thumbFade.running || closeFade.running

    opacity: Math.max(0, Math.min(1, presence.value))
    visible: opacity > 0
    enabled: entry !== null

    Spring {
        id: presence
        objectName: "portapapeles.fila"
        token: root.entry ? Motion.snappy : Motion.snappyExit
        to: root.entry ? 1 : 0
        fade: true
    }
    Spring {
        id: thumbFade
        token: Motion.snappy
        to: image.status === Image.Ready ? 1 : 0
        fade: true
    }
    Spring {
        id: closeFade
        token: hover.hovered || root.selected ? Motion.snappy : Motion.hoverLeave
        to: hover.hovered || root.selected ? 1 : 0
        fade: true
    }
    HoverHandler {
        id: hover
    }

    Pressable {
        anchors.fill: parent
        radius: root.radius
        padding: 0
        onClicked: root.picked(root.index)

        Item {
            id: body

            anchors.fill: parent
            anchors.leftMargin: root.pad * 2
            anchors.rightMargin: root.pad * 2 + closeButton.width

            // Texto: hasta dos líneas, cortadas con "…".
            Text {
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                visible: root.kind === "text"
                text: root.kind === "text" ? root.shown.preview : ""
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            // Secreto: el principio y el resto tapado.
            Column {
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                visible: root.kind === "secret"

                Text {
                    width: parent.width
                    text: root.kind === "secret" ? root.shown.masked : ""
                    font: Theme.type.body
                    color: Theme.text
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: "Parece una clave: no se muestra completa"
                    font: Theme.type.caption
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                }
            }

            // Imagen: la caja ya tiene el tamaño final mientras carga (sin
            // pop-in), y la miniatura entra con un fade.
            Item {
                anchors.fill: parent
                visible: root.kind === "image"

                readonly property real fit: root.kind === "image" ? Math.min(1, root.thumbMaxW / Math.max(1, root.shown.w), root.thumbH / Math.max(1, root.shown.h)) : 1

                ClippingRectangle {
                    id: box

                    width: root.kind === "image" ? Math.max(1, Math.round(root.shown.w * parent.fit)) : 0
                    height: root.kind === "image" ? Math.max(1, Math.round(root.shown.h * parent.fit)) : 0
                    anchors.verticalCenter: parent.verticalCenter
                    radius: Theme.radius.xs
                    color: Theme.track

                    Image {
                        id: image

                        anchors.fill: parent
                        source: root.thumb ? "file://" + root.thumb : ""
                        sourceSize: Qt.size(box.width, box.height)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        smooth: true
                        opacity: thumbFade.value
                    }
                }
                Text {
                    x: box.width + root.pad * 2
                    width: parent.width - x
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.kind === "image" ? `Imagen · ${root.shown.ext.toUpperCase()} ${root.shown.w}×${root.shown.h} · ${root.shown.size}` : ""
                    font: Theme.type.label
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                }
            }
        }
    }

    // Borrar del historial. Va encima de la fila: su click no la elige.
    Pressable {
        id: closeButton

        objectName: "portapapeles.borrar"
        width: Theme.hitTarget
        height: Theme.hitTarget
        x: parent.width - width - root.pad
        anchors.verticalCenter: parent.verticalCenter
        radius: Theme.innerRadius(root.radius, root.pad)
        opacity: closeFade.value
        enabled: root.entry !== null && closeFade.value > 0
        activeFocusOnTab: false
        onClicked: root.deleteRequested(root.index)

        Icon {
            name: "close"
            color: Theme.textMuted
            anchors.centerIn: parent
        }
    }
}
