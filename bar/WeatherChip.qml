import QtQuick
import qs.settings
import qs.motion
import qs.theme
import qs.ui

// El clima compacto de las pastillas divididas (Propuesta): el ícono con el
// tono de lo que pasa afuera (lluvia en el azul del nivel bajo, sol en el
// cálido, nublado en el gris) y los grados, "lluvia 21°". `wide` (0..1, por
// resorte del dueño) suma al lado el nombre del tiempo ("Lluvia") hasta
// donde entre. Click: el pronóstico por horas (ClimaPopup).
//
//     ClimaChip { datos: datos; wide: 1; onClicked: popup.toggle() }
Pressable {
    id: root

    required property ProposalData barData
    // 0 = ícono y grados; 1 = también el nombre del tiempo.
    property real wide: 1
    property bool popupOpen: false

    readonly property color tint: root.barData.tintOf(root.barData.symbol)
    readonly property real textW: Math.ceil(textM.advanceWidth)

    radius: height / 2
    padding: 0
    implicitHeight: Theme.hitTarget
    // Sin el nombre del tiempo y con él (para medir los destinos sin esperar al resorte).
    readonly property real narrowW: lead + icon.width + Theme.space.xs + degrees.implicitWidth + lead
    readonly property real wideW: narrowW + Theme.space.xs + textW
    implicitWidth: narrowW + wide * (Theme.space.xs + textW)
    readonly property real lead: Theme.space.sm

    TextMetrics {
        id: textM
        font: Theme.type.body
        text: root.barData.weatherText
    }

    // El chip queda "apretado" mientras el popup está abierto.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.activeFill
        opacity: root.popupOpen ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Motion.scaled(120)
            }
        }
    }

    SymbolIcon {
        id: icon

        x: root.lead
        y: (root.height - height) / 2
        size: Theme.space.xl - Theme.space.xs
        name: root.barData.symbol
        color: root.tint
        filled: true
    }
    SwapText {
        id: degrees

        x: icon.x + icon.width + Theme.space.xs
        y: (root.height - height) / 2
        width: implicitWidth
        height: implicitHeight
        text: root.barData.weatherReady ? `${root.barData.degrees}°` : "–"
        font: Theme.type.title
        color: Theme.text
    }
    Text {
        x: degrees.x + degrees.width + Theme.space.xs
        y: (root.height - height) / 2
        text: root.barData.weatherText
        font: Theme.type.body
        color: Theme.textMuted
        renderType: Theme.textRenderType
        opacity: Math.max(0, Math.min(1, root.wide))
        visible: opacity > 0.01
    }
}
