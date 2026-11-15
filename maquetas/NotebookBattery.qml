import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// La batería de la notebook (Services.BateriaPropia) junto a la fecha, en
// reposo y revelada (Ferox 2026-11-15, la C de cuatro): una pila chica con
// su relleno y el porcentaje en el tono de la fecha, con el ancho reservado
// para "100 %" (cambiar de número no mueve a los vecinos).
//
// Tono: el de la fecha (`baseColor`); descargando con 20 % o menos,
// Theme.warning, y con 5 % o menos, Theme.critical; cargando, el acento.
// Ícono: la pila con su nivel; cargando, el rayo; enchufada sin cargar, el
// enchufe. Todo se cruza por resorte, nada cambia seco.
//
// Click: el perfil de energía siguiente (BateriaPropia.cambiarPerfil). El
// tiempo y el perfil no van acá: van en el cartelito que sale con el mouse
// encima (MaquetaA, `nbTip`).
//
//     NotebookBattery { baseColor: clock.dateColor; onClicked: ... }
Pressable {
    id: root

    property color baseColor: Theme.textMuted
    // Modo gamer: el mismo peso que la fecha.
    property bool strong: false

    readonly property var bp: Services.BateriaPropia
    readonly property bool low: !bp.enchufada && bp.porcentaje <= bp.bajo
    readonly property bool crit: !bp.enchufada && bp.porcentaje <= bp.critico
    readonly property bool plugged: bp.enchufada && !bp.cargando
    readonly property font textFont: strong ? Theme.type.bodyStrong : Theme.type.body

    radius: height / 2
    padding: 0
    implicitWidth: Theme.space.sm * 2 + glyph.width + Theme.space.xs + widest.implicitWidth
    implicitHeight: Theme.hitTarget
    onClicked: bp.cambiarPerfil()

    Spring {
        id: lowK
        token: Motion.smooth
        to: root.low ? 1 : 0
        fade: true
    }
    Spring {
        id: critK
        token: Motion.smooth
        to: root.crit ? 1 : 0
        fade: true
    }
    Spring {
        id: chargeK
        token: Motion.smooth
        to: root.bp.cargando ? 1 : 0
        fade: true
    }
    Spring {
        id: plugK
        token: Motion.smooth
        to: root.plugged ? 1 : 0
        fade: true
    }
    Spring {
        id: fill
        token: Motion.smooth
        to: root.bp.nivel
    }
    readonly property color tone: Theme.mix(Theme.mix(Theme.mix(baseColor, Theme.warning, lowK.value), Theme.critical, critK.value), Theme.accent, chargeK.value)

    // La pila, el rayo y el enchufe, uno encima del otro: se cruzan.
    Item {
        id: glyph

        x: Theme.space.sm
        y: (root.height - height) / 2
        width: battery.width
        height: battery.height

        Icon {
            id: battery

            name: "battery"
            color: root.tone
            opacity: (1 - chargeK.value) * (1 - plugK.value)

            Rectangle {
                readonly property rect well: battery.batteryWell

                x: well.x
                y: well.y
                width: Math.max(well.height / 4, well.width * Math.max(0, Math.min(1, fill.value)))
                height: well.height
                radius: well.height / 4
                color: root.tone
            }
        }
        Icon {
            name: "bolt"
            color: root.tone
            opacity: chargeK.value
        }
        Icon {
            name: "plug"
            color: root.tone
            opacity: plugK.value * (1 - chargeK.value)
        }
    }
    // Reserva el ancho del más largo.
    Text {
        id: widest

        visible: false
        text: "100 %"
        font: root.textFont
    }
    SwapText {
        x: glyph.x + glyph.width + Theme.space.xs
        y: (root.height - height) / 2
        width: implicitWidth
        height: implicitHeight
        text: `${root.bp.porcentaje} %`
        font: root.textFont
        color: root.tone
    }
}
