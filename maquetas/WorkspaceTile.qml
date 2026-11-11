pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.motion
import qs.theme

// La miniatura en vivo de un workspace: lo que muestra la tira de la vista de
// Super (`overview/OverviewStrip`). El monitor entero achicado a
// `width` x `height` (la proporción del monitor, la fija quien la usa), con
// las ventanas del workspace en su lugar y el número arriba a la izquierda.
// Cada ventana es un ScreencopyView que captura solo con `capturing`: con la
// vista cerrada, `captureSource` es null y no cuesta nada. Las ventanas son
// un delegado por dirección (las de este workspace, no todas), que vive
// siempre pero invisible y sin captura: abrir no crea nada.
//
// Sin fondo ni esquinas propias: el recorte redondo lo pone quien la aloja
// (un ClippingRectangle) y el anillo del activo, la tira. El activo lleva el número sobre el acento.
//
//     WorkspaceTile {
//         wsId: 3; addresses: ["0x55…", "0x56…"]; active: true
//         screenName: "DP-1"; screenSize: Qt.size(1920, 1080); dpr: 1
//         width: 178; height: 100; capturing: true
//     }
Item {
    id: root

    property int wsId: 0
    // Direcciones ("0x…") de las ventanas del workspace.
    property var addresses: []
    property string screenName: ""
    // Tamaño lógico del monitor y su densidad: de ahí salen la escala y el
    // tamaño de cada captura.
    property size screenSize: Qt.size(0, 0)
    property real dpr: 1
    property bool active: false
    // Con la vista a la vista: captura en vivo.
    property bool capturing: false

    // Lo que se achica la pantalla en la miniatura.
    readonly property real k: screenSize.width > 0 ? width / screenSize.width : 0

    // La ventana de Hyprland con esa dirección ("0x…" en el servicio,
    // Quickshell la da sin el prefijo), o null. Se rehace cuando cambia la
    // lista de ventanas.
    function toplevelOf(address: string): var {
        const want = address.startsWith("0x") ? address.slice(2) : address;
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].address === want)
                return list[i];
        }
        return null;
    }

    Spring {
        id: activeFade

        token: Motion.snappy
        to: root.active ? 1 : 0
        fade: true
    }

    // El monitor apagado: el fondo de las miniaturas vacías y detrás de las
    // ventanas.
    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
    }

    // Las ventanas del workspace, en su lugar.
    Repeater {
        model: root.addresses

        delegate: Item {
            id: tw

            required property string modelData

            readonly property var tl: root.toplevelOf(modelData)
            readonly property var info: tl ? tl.lastIpcObject : null
            readonly property var mon: tl ? tl.monitor : null
            readonly property bool placed: !!mon && mon.name === root.screenName && !!info && !!info.at && !!info.size

            // El rectángulo de la ventana en el monitor, recortado a él (una
            // flotante puede sobresalir).
            readonly property real rx: placed ? info.at[0] - mon.x : 0
            readonly property real ry: placed ? info.at[1] - mon.y : 0
            readonly property real rw: placed ? info.size[0] : 0
            readonly property real rh: placed ? info.size[1] : 0
            readonly property real cx0: Math.max(0, rx)
            readonly property real cy0: Math.max(0, ry)
            readonly property real cx1: Math.min(root.screenSize.width, rx + rw)
            readonly property real cy1: Math.min(root.screenSize.height, ry + rh)
            readonly property bool inside: placed && cx1 > cx0 && cy1 > cy0
            readonly property real offX: Math.round(cx0 * root.k)
            readonly property real offY: Math.round(cy0 * root.k)

            x: offX
            y: offY
            width: Math.max(1, Math.round(cx1 * root.k) - offX)
            height: Math.max(1, Math.round(cy1 * root.k) - offY)
            // Las flotantes arriba de las que están en mosaico, y entre
            // ellas la más reciente arriba.
            z: (info && info.floating ? 1000 : 0) - (info ? info.focusHistoryID : 0)
            opacity: Math.max(0, Math.min(1, presence.value))
            visible: opacity > 0

            Spring {
                id: presence

                token: Motion.snappy
                to: tw.inside ? 1 : 0
                fade: true
            }

            ClippingRectangle {
                anchors.fill: parent
                radius: Theme.radius.xs
                color: Theme.tile

                ScreencopyView {
                    id: view

                    // Entera aunque la ventana sobresalga: el
                    // ClippingRectangle la recorta.
                    x: Math.round((tw.rx - tw.cx0) * root.k)
                    y: Math.round((tw.ry - tw.cy0) * root.k)
                    width: Math.round(tw.rw * root.k)
                    height: Math.round(tw.rh * root.k)
                    captureSource: root.capturing && tw.inside && tw.tl ? tw.tl.wayland : null
                    live: true
                    paintCursor: false
                    constraintSize: Qt.size(Math.ceil(width * root.dpr), Math.ceil(height * root.dpr))
                    opacity: ready.value

                    Spring {
                        id: ready

                        token: Motion.snappy
                        to: view.hasContent ? 1 : 0
                        fade: true
                    }
                }
            }
        }
    }

    // Las que no son el activo, apagadas: el activo resalta sin buscarlo.
    Rectangle {
        anchors.fill: parent
        z: 2000
        color: Theme.scrim
        opacity: Theme.wsInactiveDim * (1 - Math.max(0, Math.min(1, activeFade.value)))
        visible: opacity > 0
    }

    // El número del workspace; el del activo, sobre el acento.
    Rectangle {
        z: 2001
        x: Theme.space.sm
        y: Theme.space.sm
        width: Math.max(height, label.implicitWidth + Theme.space.md)
        height: label.implicitHeight + Theme.space.xs * 2
        radius: height / 2
        color: Theme.mix(Theme.scrim, Theme.accent, Math.max(0, Math.min(1, activeFade.value)))

        Text {
            id: label

            anchors.centerIn: parent
            text: root.wsId
            font: Theme.type.labelStrong
            color: Theme.mix(Theme.text, Theme.accentText, Math.max(0, Math.min(1, activeFade.value)))
            renderType: Theme.textRenderType
        }
    }
}
