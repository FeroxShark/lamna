import QtQuick
import Quickshell.Widgets
import qs.i18n
import qs.maquetas
import qs.motion
import qs.theme
import qs.ui

// Una fila del portapapeles: el texto en una o dos líneas, la miniatura de
// una imagen, o un secreto tapado. Las filas están instanciadas
// de antemano y se reciclan al scrollear (como las del launcher); cada una
// muestra la entrada de su índice o se apaga con un fade si no hay. La
// última entrada se conserva mientras se apaga. Una fijada lleva el pin a la
// derecha; click derecho pide el menú de la fila (Fijar / Desfijar).
Item {
    id: root

    property int index: 0
    // Una entrada de Portapapeles.results, o null.
    property var entry: null
    property real radius: Theme.radius.md
    property int pad: Theme.space.sm
    // Lado de la caja de la miniatura (alto) y su ancho máximo.
    property int thumbH: Theme.space.xxl
    property int thumbMaxW: thumbH * 2

    signal picked(int index)
    // Click derecho: el índice y la x del mouse en la fila.
    signal menuRequested(int index, real x)

    property var shown: null
    onEntryChanged: {
        if (entry)
            shown = entry;
    }
    readonly property string kind: shown ? shown.kind : ""
    readonly property bool pinned: shown !== null && shown.pinned === true
    // La miniatura de una fijada es su propio archivo.
    readonly property string thumb: kind === "image" ? (pinned ? shown.file : (Portapapeles.thumbs[shown.id] ?? "")) : ""
    // Lugar del pin, a la derecha: el texto no llega hasta ahí.
    readonly property int pinW: Theme.space.lg + pad * 2

    readonly property bool animating: presence.running || thumbFade.running || pinFade.running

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
        id: pinFade
        token: root.pinned ? Motion.snappy : Motion.snappyExit
        to: root.pinned ? 1 : 0
        fade: true
    }
    // Dónde está el mouse, para que el menú salga al lado.
    HoverHandler {
        id: pointer
    }

    Pressable {
        anchors.fill: parent
        radius: root.radius
        padding: 0
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.picked(root.index)
        onSecondaryClicked: root.menuRequested(root.index, pointer.hovered ? pointer.point.position.x : -1)

        Item {
            id: body

            anchors.fill: parent
            anchors.leftMargin: root.pad * 2
            anchors.rightMargin: root.pad * 2 + (root.pinned ? root.pinW : 0)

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
                    text: I18n.tr("Looks like a secret: not shown in full")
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
                    text: root.kind === "image" ? I18n.tr("Image · {ext} {w}×{h} · {size}", { ext: root.shown.ext.toUpperCase(), w: root.shown.w, h: root.shown.h, size: root.shown.size }) : ""
                    font: Theme.type.label
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                }
            }
        }
    }

    // El pin de una fijada. Fuera del Pressable: su contenido mide el
    // tamaño implícito y un hijo ubicado con el ancho lo pone en loop.
    Icon {
        x: root.width - root.pad * 2 - width
        anchors.verticalCenter: parent.verticalCenter
        name: "pin"
        color: Theme.textMuted
        opacity: pinFade.value
        visible: opacity > 0
    }
}
