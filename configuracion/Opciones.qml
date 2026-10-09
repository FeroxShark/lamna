pragma ComponentBehavior: Bound
import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Una elección entre pocas opciones: la elegida, llena del acento (se
// cruza con `snappy`). En la Barra y en Comportamiento.
//
//     Opciones { options: ["", "DP-1"]; labels: ({ "": "Automático" }); current: …; onPicked: name => … }
Row {
    id: op

    property var options: []
    property var labels: ({})
    property string current
    signal picked(string name)

    spacing: Theme.space.xs
    opacity: enabled ? 1 : Theme.mutedOpacity

    Repeater {
        model: op.options

        Pressable {
            id: chip

            required property string modelData
            readonly property bool selected: op.current === modelData

            Spring {
                id: sel
                token: Motion.snappy
                to: chip.selected ? 1 : 0
                fade: true
            }

            objectName: `${op.objectName}.${modelData === "" ? "auto" : modelData}`
            width: chipText.implicitWidth + Theme.space.lg * 2
            height: Theme.hitTarget
            radius: height / 2
            padding: 0
            onClicked: op.picked(modelData)

            Rectangle {
                anchors.fill: parent
                radius: chip.radius
                color: Theme.tile
            }
            Rectangle {
                anchors.fill: parent
                radius: chip.radius
                color: Theme.accent
                opacity: sel.value
            }
            Text {
                id: chipText

                anchors.centerIn: parent
                text: op.labels[chip.modelData] ?? chip.modelData
                font: Theme.type.label
                color: Theme.mix(Theme.text, Theme.accentText, sel.value)
                renderType: Theme.textRenderType
            }
        }
    }
}
