import QtQuick
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.services as Services

// El carril de los monitores laterales de la A (decidido 2026-10-07): lo que
// queda de la pastilla en reposo, una cápsula fina de Theme.laneH que reserva
// ese mismo alto (las ventanas bajan solo eso). Adentro, un punto por
// workspace a la vista (el activo y los ocupados; el activo con el acento,
// que viaja de uno a otro) y el ícono de la app activa del monitor, contra
// el borde derecho. Con el aviso de volumen, puntos e ícono se cruzan con
// una barra de nivel chica del color del nivel (Theme.levelColor).
//
// No dibuja el vidrio: va encima del de MaquetaA, del mismo tamaño. Nada se
// crea ni se destruye con los datos: los puntos son una tanda fija que
// aparece y se va por resorte, y el ícono son dos capas que se cruzan.
//
//     Carril { items: ws.shown; current: ws.active; app: ws.app; width: ...; height: ... }
Item {
    id: root

    // [{ id, windows }], ordenados por id: un punto cada uno.
    property var items: []
    // Id del activo.
    property int current: -1
    // Clase de la app activa ("" = ninguna).
    property string app: ""
    // El aviso de volumen: 0 = nada, 1 = a la vista. El nivel y el mute ya
    // vienen por resorte.
    property real osd: 0
    property real level: 0
    property real muted: 0

    // Puntos que entran: más no caben en un vistazo.
    readonly property int maxDots: 10
    readonly property int dot: Theme.laneDot
    readonly property int dotGap: Theme.space.xs
    readonly property int padH: Theme.space.sm
    readonly property int iconGap: Theme.space.sm
    readonly property int count: Math.min(items.length, maxDots)
    readonly property int activeIndex: {
        for (let i = 0; i < count; i++) {
            if (items[i].id === current)
                return i;
        }
        return -1;
    }
    // El ícono de la app activa, resuelto en el handler (iconForClass guarda
    // en caché la primera vez, ver Applications). Sin ícono en el tema no
    // ocupa lugar.
    property string iconSource: ""
    readonly property bool hasIcon: iconSource !== ""
    readonly property real dotsW: count > 0 ? count * dot + (count - 1) * dotGap : 0
    // Ancho destino de la cápsula: para las zonas de input.
    readonly property real targetWidth: padH * 2 + dotsW + (hasIcon ? iconGap + Theme.laneIcon : 0)
    readonly property bool animating: widthSpring.running || activeSpring.running || activeFade.running || layerA.busy || layerB.busy

    implicitWidth: widthSpring.value
    implicitHeight: Theme.laneH

    Spring {
        id: widthSpring
        objectName: "carril.ancho"
        token: Motion.snappy
        to: root.targetWidth
    }
    Spring {
        id: activeSpring
        token: Motion.snappy
        to: Math.max(0, root.activeIndex) * (root.dot + root.dotGap)
    }
    Spring {
        id: activeFade
        token: root.activeIndex >= 0 ? Motion.snappy : Motion.snappyExit
        to: root.activeIndex >= 0 ? 1 : 0
        fade: true
    }

    // Las dos capas del ícono: la que entra toma el ícono nuevo y la otra se
    // va. Así un cambio de app es un cruce, nunca un cambio seco.
    property bool flip: false
    function swapIcon() {
        const src = app !== "" ? Services.Applications.iconForClass(app) : "";
        if (flip)
            layerA.source = src;
        else
            layerB.source = src;
        flip = !flip;
        iconSource = src;
    }
    onAppChanged: swapIcon()
    Component.onCompleted: swapIcon()

    // Lo de siempre: los puntos y el ícono.
    Item {
        anchors.fill: parent
        opacity: 1 - root.osd

        Item {
            x: root.padH
            width: root.dotsW
            height: parent.height

            Repeater {
                model: root.maxDots

                Rectangle {
                    id: dotItem

                    required property int index
                    readonly property bool present: index < root.count

                    x: index * (root.dot + root.dotGap)
                    y: Math.round((parent.height - height) / 2)
                    width: root.dot
                    height: root.dot
                    radius: height / 2
                    color: Theme.textDisabled
                    opacity: presence.value
                    scale: Motion.scaleAt(presence.value)
                    visible: opacity > 0

                    Spring {
                        id: presence
                        token: dotItem.present ? Motion.snappy : Motion.snappyExit
                        to: dotItem.present ? 1 : 0
                        fade: true
                    }
                }
            }
            // El activo: el mismo punto, del acento, que viaja.
            Rectangle {
                x: activeSpring.value
                y: Math.round((parent.height - height) / 2)
                width: root.dot
                height: root.dot
                radius: height / 2
                color: Theme.accent
                opacity: activeFade.value
                visible: opacity > 0
            }
        }

        Item {
            x: parent.width - root.padH - Theme.laneIcon
            y: Math.round((parent.height - height) / 2)
            width: Theme.laneIcon
            height: Theme.laneIcon

            IconLayer {
                id: layerA
                on: !root.flip
            }
            IconLayer {
                id: layerB
                on: root.flip
            }
        }
    }

    // El aviso de volumen: una barra de nivel chica, del alto de un punto.
    Item {
        id: osdBar

        readonly property real range: Math.max(1, root.level)

        x: root.padH
        width: Math.max(0, parent.width - root.padH * 2)
        height: root.dot
        anchors.verticalCenter: parent.verticalCenter
        opacity: root.osd * (1 - root.muted * (1 - Theme.mutedOpacity))
        visible: opacity > 0

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Theme.track
        }
        Rectangle {
            width: parent.width * root.level / osdBar.range
            height: parent.height
            radius: height / 2
            color: Theme.levelColor(root.level, root.muted)
        }
    }

    component IconLayer: IconImage {
        id: layer

        // Es la capa que se ve.
        property bool on: false
        readonly property bool busy: shownSpring.running

        anchors.fill: parent
        asynchronous: true
        opacity: shownSpring.value
        visible: opacity > 0

        Spring {
            id: shownSpring
            token: layer.on ? Motion.snappy : Motion.snappyExit
            to: layer.on && layer.source != "" && layer.status === Image.Ready ? 1 : 0
            fade: true
        }
    }
}
