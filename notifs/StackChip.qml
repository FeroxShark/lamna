import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// El chip de una pila de notificaciones (NotifCard, NotifEntry): cerrada dice
// cuántas hay detrás ("+3"); desplegada, "Contraer". El cambio es un
// crossfade `snappy` y el ancho lo sigue con resorte. Un click lo da vuelta
// (la señal `toggled`); la zona de click nunca mide menos de Theme.hitTarget,
// aunque la pastilla se vea más chica.
//
//     StackChip { extra: 3; expanded: false; onToggled: Notifs.toggleStack(app) }
Pressable {
    id: chip

    // Cuántas hay detrás de la de adelante.
    property int extra: 0
    property bool expanded: false

    signal toggled()

    readonly property real minWidth: plus.implicitWidth + Theme.space.md * 2
    readonly property real maxWidth: less.implicitWidth + Theme.space.md * 2

    width: Math.round(grow.value)
    height: Theme.space.lg + Theme.space.xs
    radius: height / 2
    padding: 0
    objectName: "notifs.pila"
    onClicked: chip.toggled()

    Spring {
        id: grow
        token: Motion.snappy
        to: chip.expanded ? chip.maxWidth : chip.minWidth
        precision: 0.05
    }
    Spring {
        id: showLess
        token: Motion.snappy
        to: chip.expanded ? 1 : 0
        fade: true
    }

    Rectangle {
        anchors.fill: parent
        radius: chip.radius
        color: Theme.hoverTint
    }
    Text {
        id: plus

        anchors.centerIn: parent
        text: `+${chip.extra}`
        font: Theme.type.caption
        color: Theme.text
        renderType: Theme.textRenderType
        opacity: 1 - showLess.value
    }
    Text {
        id: less

        anchors.centerIn: parent
        text: I18n.tr("Collapse")
        font: Theme.type.caption
        color: Theme.text
        renderType: Theme.textRenderType
        opacity: showLess.value
    }
}
