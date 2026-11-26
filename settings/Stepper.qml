import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Un número que se elige de a pasos: − el valor con su unidad +. No guarda
// el valor: avisa con `stepped(dir)` y el dueño lo escribe (los pasos los
// conoce el servicio, Services.Ajustes.stepSetting).
//
//     Stepper { value: 30; unit: "min"; zeroText: "Nunca"; onStepped: d => ... }
//
// El texto tiene ancho fijo (dígitos tabulares): cambiar el número no
// empuja a nadie. El número nuevo entra con un fundido `snappy` corto.
Row {
    id: root

    property int value: 0
    property string unit
    // Lo que se lee en 0 en vez de "0 unidad" (el bloqueo: "Nunca").
    property string zeroText
    property bool atMin: false
    property bool atMax: false
    signal stepped(int dir)

    spacing: Theme.space.xs

    Spring {
        id: pulse
        token: Motion.snappy
        to: 1
        fade: true
    }
    onValueChanged: pulse.jump(Theme.mutedOpacity)

    Boton {
        symbol: "remove"
        enabled: !root.atMin
        onClicked: root.stepped(-1)
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.hitTarget * 2
        horizontalAlignment: Text.AlignHCenter
        text: root.value === 0 && root.zeroText !== "" ? root.zeroText : `${root.value} ${root.unit}`
        font: Theme.type.body
        color: Theme.text
        renderType: Theme.textRenderType
        opacity: Math.max(0, Math.min(1, pulse.value))
    }
    Boton {
        symbol: "add"
        enabled: !root.atMax
        onClicked: root.stepped(1)
    }

    component Boton: Pressable {
        id: b

        property string symbol

        width: Theme.hitTarget
        height: Theme.hitTarget
        radius: width / 2
        padding: 0
        opacity: enabled ? 1 : Theme.mutedOpacity

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Theme.tile
        }
        SymbolIcon {
            anchors.centerIn: parent
            name: b.symbol
            size: Theme.space.lg + Theme.space.xs
            color: b.enabled ? Theme.text : Theme.textDisabled
        }
    }
}
