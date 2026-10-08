pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui
import qs.notifs

// Una notificación del historial en el panel (NotifPanel): el ícono de la
// app (grande y centrado en el alto de la entrada, para saber de un vistazo
// de dónde vino; Ferox 2026-10-08), la app con la hora relativa, el título, el cuerpo, los botones de las
// acciones (mientras la notificación siga viva) y una cruz para descartarla.
// Las sin leer llevan un punto del acento en el margen. Es un delegate del
// Repeater del panel sobre Notifs.history.
//
// `inView` lo decide el panel (no leídas o todo el historial). Entra con
// `smooth` (escala, corrimiento desde la derecha y fade) y sale al revés con
// `smoothExit`; la y viaja con `smooth`, así las de abajo se corren. Lo que
// no se ve salta a su lugar: al volver a entrar, entra ahí. Si se va del
// historial (`gone`), al terminar de salir le pide a Notifs que la saque.
//
// Click en la entrada: corre la acción "default", si la app la ofrece y la
// notificación sigue viva.
Item {
    id: entry

    required property int index
    required property int key
    required property real time
    required property string appName
    required property string summary
    required property string body
    required property string icon
    required property int urgency
    required property string actions
    required property bool hasDefault
    required property bool read
    required property bool live
    required property bool gone

    // Lo decide el panel.
    property bool inView: false
    property real targetY: 0
    // Hora de referencia para la edad (la refresca el panel).
    property real now: 0

    signal discard()

    readonly property bool critical: urgency === 2
    readonly property var buttons: live ? JSON.parse(actions || "[]") : []
    readonly property int pad: Theme.space.sm
    readonly property int art: Theme.space.xxl + Theme.space.sm
    readonly property real radius: Theme.innerRadius(Theme.radius.lg, Theme.space.sm)
    readonly property bool hasArt: appIcon.status === Image.Ready
    // Se ve algo (entrando, a la vista o saliendo).
    readonly property bool showing: visual.visible
    readonly property bool animating: presence.running || presenceFade.running || ySpring.running

    implicitHeight: content.implicitHeight + pad * 2
    height: implicitHeight
    y: ySpring.value
    enabled: inView

    Spring {
        id: presence
        objectName: "notifs.entrada"
        token: entry.inView ? Motion.smooth : Motion.smoothExit
        to: entry.inView ? 1 : 0
    }
    Spring {
        id: presenceFade
        token: presence.token
        to: presence.to
        fade: true
        onSettled: entry._maybeGone()
    }
    Spring {
        id: ySpring
        objectName: "notifs.lista"
        token: Motion.smooth
        to: entry.targetY
    }
    // Sin verse, no viaja: salta a su lugar.
    onTargetYChanged: {
        if (presenceFade.value <= 0 && !entry.inView)
            ySpring.jump(targetY);
    }
    onInViewChanged: {
        if (inView && presenceFade.value <= 0)
            ySpring.jump(targetY);
    }
    onGoneChanged: Qt.callLater(entry._maybeGone)
    Component.onCompleted: {
        ySpring.jump(targetY);
        Qt.callLater(entry._maybeGone);
    }
    function _maybeGone() {
        if (gone && !presenceFade.running && presenceFade.value <= 0)
            Notifs._purge(key);
    }

    Item {
        id: visual

        width: entry.width
        height: entry.height
        opacity: Math.max(0, Math.min(1, presenceFade.value))
        visible: opacity > 0
        scale: Motion.scaleAt(presence.value)
        transform: Translate {
            x: Motion.offsetAt(presence.value)
        }

        Rectangle {
            anchors.fill: parent
            radius: entry.radius
            color: Theme.hoverTint
            border.width: entry.critical ? Theme.outlineWidth : 0
            border.color: Theme.criticalOutline
        }

        // Toda la entrada: la acción "default".
        Pressable {
            anchors.fill: parent
            radius: entry.radius
            padding: 0
            objectName: "notifs.panel.entrada"
            enabled: entry.inView && entry.live && entry.hasDefault
            onClicked: Notifs.invoke(entry.key, "default")
        }

        // Sin leer: un punto del acento en el margen izquierdo.
        Spring {
            id: unreadDot
            token: entry.read ? Motion.smoothExit : Motion.smooth
            to: entry.read ? 0 : 1
            fade: true
        }
        Rectangle {
            readonly property int size: Theme.space.xs

            width: size
            height: size
            radius: size / 2
            color: Theme.accent
            x: Math.round((entry.pad - size) / 2)
            y: Math.round(entry.pad + (appLine.height - size) / 2)
            opacity: unreadDot.value
            visible: opacity > 0
        }

        Item {
            id: content

            x: entry.pad
            y: entry.pad
            width: parent.width - entry.pad * 2
            // El texto y los botones, a la derecha del ícono.
            readonly property real textH: text.implicitHeight + (buttonRow.visible ? Theme.space.sm + buttonRow.height : 0)

            implicitHeight: Math.max(entry.hasArt ? entry.art : 0, textH)

            IconImage {
                id: appIcon

                y: Math.round((content.implicitHeight - entry.art) / 2)
                implicitSize: entry.art
                source: entry.icon
                asynchronous: true
                opacity: artFade.value
                visible: opacity > 0
            }
            Spring {
                id: artFade
                token: Motion.snappy
                to: entry.hasArt ? 1 : 0
                fade: true
            }

            Column {
                id: text

                x: entry.hasArt ? entry.art + entry.pad : 0
                // La cruz va arriba a la derecha, fuera de la columna.
                width: parent.width - x - close.width
                spacing: Theme.space.xs

                Item {
                    id: appLine

                    width: parent.width
                    height: Math.max(appText.implicitHeight, age.implicitHeight)

                    Text {
                        id: appText

                        width: parent.width - age.width - Theme.space.sm
                        text: entry.appName || "?"
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                        elide: Text.ElideRight
                    }
                    SwapText {
                        id: age

                        x: parent.width - width
                        width: implicitWidth
                        height: implicitHeight
                        text: Notifs.ageText(entry.time, entry.now)
                        font: Theme.type.caption
                        color: Theme.textMuted
                    }
                }
                Text {
                    width: parent.width
                    text: entry.summary
                    visible: text !== ""
                    font: Theme.type.label
                    color: Theme.text
                    renderType: Theme.textRenderType
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: entry.body
                    visible: text !== ""
                    font: Theme.type.body
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
            }

            // Descartar: sin leer, queda leída; en el historial, se va.
            IconButton {
                id: close

                objectName: "notifs.panel.descartar"
                x: parent.width - width + entry.pad
                y: -entry.pad
                icon: "close"
                onClicked: entry.discard()
            }

            // Los botones de las acciones, debajo del texto y repartidos.
            Row {
                id: buttonRow

                x: text.x
                y: text.implicitHeight + Theme.space.sm
                width: parent.width - x
                height: Theme.hitTarget
                spacing: Theme.space.xs
                visible: entry.buttons.length > 0

                Repeater {
                    model: entry.buttons

                    Pressable {
                        id: button

                        required property var modelData

                        width: (buttonRow.width - buttonRow.spacing * (entry.buttons.length - 1)) / entry.buttons.length
                        height: Theme.hitTarget
                        radius: Theme.innerRadius(entry.radius, entry.pad)
                        objectName: "notifs.panel.accion"
                        onClicked: Notifs.invoke(entry.key, button.modelData.id)

                        Rectangle {
                            anchors.fill: parent
                            radius: button.radius
                            color: Theme.hoverTint
                        }
                        Text {
                            anchors.centerIn: parent
                            width: parent.width - Theme.space.sm * 2
                            horizontalAlignment: Text.AlignHCenter
                            text: button.modelData.text
                            font: Theme.type.label
                            color: Theme.text
                            renderType: Theme.textRenderType
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
