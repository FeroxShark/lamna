import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Un aviso corto arriba al centro ("Imagen copiada", "No se pudo..."): la
// misma cápsula que el del volumen. Entra y sale con un resorte (fade + 8 px);
// lo esconde la escena a los `Motion.osdHoldMs`.
Surface {
    id: root

    property bool show: false
    property string text: ""
    property string icon: "check"
    property bool bad: false

    width: Math.ceil(row.implicitWidth) + Theme.space.lg * 2
    height: Theme.hitTarget + Theme.space.sm
    anchors.horizontalCenter: parent.horizontalCenter
    y: Theme.space.xl - Motion.offsetAt(vis.value)
    material: Theme.material.opaque
    radius: height / 2
    outline: Theme.outline
    sheen: Theme.sheen
    opacity: vis.value
    visible: opacity > 0

    Spring {
        id: vis
        token: root.show ? Motion.smooth : Motion.smoothExit
        to: root.show ? 1 : 0
        fade: true
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: Theme.space.md

        Icono {
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: Theme.space.xl - Theme.space.xs
            color: root.bad ? Theme.critical : Theme.text
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font: Theme.type.label
            color: Theme.text
            renderType: Theme.textRenderType
        }
    }
}
