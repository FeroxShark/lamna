pragma ComponentBehavior: Bound
import QtQuick
import qs.cursorfx
import qs.motion
import qs.theme
import qs.services as Services

// La vista previa de "Cursor entre monitores": el borde compartido de dos
// monitores y un cursor que lo cruza, con el efecto de verdad
// (cursorfx/Efecto.qml, el mismo de la pantalla real) a escala. Cada panel es
// una ventana a la pantalla de `screenW` × `screenH` px, reducida por `zoom`
// y pegada a su borde interno: la costura, la onda y la membrana guardan sus
// proporciones y se ven (una pantalla entera a escala 1:16 dejaría la línea
// en menos de un píxel). Con modo, color, intensidad y tamaño vivos:
// `replay()` cruza otra vez (de ida y de vuelta, así el cursor nunca se
// teletransporta).
//
//     VistaCursor { width: parent.width; screenW: 1920; screenH: 1080 }
Rectangle {
    id: root

    property real screenW: 1920
    property real screenH: 1080
    // A qué monitor va el próximo cruce.
    property bool toRight: false

    readonly property bool off: Services.Settings.cursorMode === "off"
    readonly property real gap: Theme.space.sm
    readonly property real monW: Math.floor((width - Theme.space.md * 2 - gap) / 2)
    // Escala del efecto (pantalla real → vista) y alto de cada panel.
    readonly property real zoom: 0.6
    readonly property real monH: Math.round(monW * 0.65)
    // A qué altura de la pantalla cruza el cursor (como `Services.CursorFx.test`).
    readonly property real along: 0.4
    readonly property real startX: Theme.space.md + monW * 0.55
    readonly property real endX: Theme.space.md + monW + gap + monW * 0.45
    readonly property real crossFrac: (Theme.space.md + monW + gap / 2 - startX) / (endX - startX)

    property bool _fired: true

    function replay() {
        toRight = !toRight;
        _fired = false;
    }

    function _fire() {
        if (off)
            return;
        const px = screenH * along;
        const echo = Services.Settings.cursorMode === "seam" || Services.Settings.cursorMode === "mixed";
        if (toRight) {
            rightFx.fire(0, px, false);
            if (echo)
                leftFx.fire(1, px, true);
        } else {
            leftFx.fire(1, px, false);
            if (echo)
                rightFx.fire(0, px, true);
        }
    }

    height: monH + Theme.space.md * 2
    radius: Theme.radius.sm
    color: Theme.scrim

    Spring {
        id: travel
        token: Motion.smooth
        to: root.toRight ? 1 : 0
        onValueChanged: {
            if (root._fired)
                return;
            if (root.toRight ? value >= root.crossFrac : value <= root.crossFrac) {
                root._fired = true;
                root._fire();
            }
        }
    }
    Spring {
        id: dim
        token: Motion.snappy
        to: root.off ? Theme.mutedOpacity : 1
        fade: true
    }

    Monitor {
        x: Theme.space.md
        y: Theme.space.md
        hostX: root.monW - root.screenW * root.zoom

        EdgeEffect {
            id: leftFx

            areaWidth: root.screenW
            areaHeight: root.screenH
        }
    }
    Monitor {
        x: Theme.space.md + root.monW + root.gap
        y: Theme.space.md
        hostX: 0

        EdgeEffect {
            id: rightFx

            areaWidth: root.screenW
            areaHeight: root.screenH
        }
    }

    // El cursor.
    Rectangle {
        x: root.startX + (root.endX - root.startX) * travel.value - width / 2
        y: Theme.space.md + root.monH / 2 - height / 2
        width: Theme.space.md
        height: width
        radius: width / 2
        color: Theme.text
        opacity: dim.value
    }

    // Un monitor: un marco con la pantalla adentro, a escala. Lo que se
    // declara adentro (el Efecto) vive en coordenadas de la pantalla real.
    component Monitor: Rectangle {
        default property alias screen: host.data
        // Dónde queda la esquina de la pantalla real dentro del panel; el
        // cruce (`along`) cae a media altura.
        property real hostX

        width: root.monW
        height: root.monH
        radius: Theme.radius.xs
        color: Theme.tile
        border.width: Theme.outlineWidth
        border.color: Theme.divider
        opacity: dim.value
        clip: true

        Item {
            id: host

            x: hostX
            y: root.monH / 2 - root.screenH * root.along * root.zoom
            width: root.screenW
            height: root.screenH
            scale: root.zoom
            transformOrigin: Item.TopLeft
        }
    }
}
