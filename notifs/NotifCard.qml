pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// Una notificación a la vista: vidrio con la imagen (o el ícono de la app),
// la app, el título, el cuerpo (hasta tres líneas) y los botones de las
// acciones. Es un delegate del Repeater de NotifsWindow sobre Notifs.popups.
//
// Entra desde el borde derecho: `smooth` de 0 a 1 en escala (enterScale),
// desplazamiento (enterOffset, hacia la derecha) y opacidad. Sale al revés
// con `smoothExit`, sin rebote, y al terminar de salir pide que la saquen
// del modelo. Si se interrumpe (sale mientras entra), el resorte da la
// vuelta desde donde está. El alto que ocupa en la pila lo mide la ventana;
// la y viaja con `smooth`, así las de abajo se corren en vez de saltar.
//
// Click en la tarjeta: corre la acción "default" si la app la ofrece, y la
// descarta. Con el mouse encima no expira (al irse, vuelve a contar). Las
// críticas no expiran y llevan el borde del lado crítico.
Item {
    id: card

    required property int index
    required property int key
    required property string appName
    required property string summary
    required property string body
    required property string image
    required property string icon
    required property int urgency
    required property string actions
    required property bool hasDefault
    required property int timeout
    required property int serial
    required property bool leaving

    // La y en la pila, que decide la ventana.
    property real targetY: 0
    readonly property bool critical: urgency === 2
    readonly property var buttons: JSON.parse(actions || "[]")
    readonly property int pad: Theme.space.md
    readonly property int art: Theme.space.xxl + Theme.space.sm
    readonly property bool hasArt: picture.status === Image.Ready || appIcon.status === Image.Ready
    readonly property bool animating: presence.running || presenceFade.running || ySpring.running

    implicitHeight: content.implicitHeight + pad * 2
    height: implicitHeight
    y: ySpring.value

    // Entra un tick después de crearse: el resorte ya está listo y anima.
    property bool arrived: false
    Component.onCompleted: Qt.callLater(() => card.arrived = true)

    Spring {
        id: presence
        objectName: "notifs.tarjeta"
        token: card.leaving ? Motion.smoothExit : Motion.smooth
        to: card.arrived && !card.leaving ? 1 : 0
    }
    Spring {
        id: presenceFade
        token: presence.token
        to: presence.to
        fade: true
        onSettled: card._maybeGone()
    }
    Spring {
        id: ySpring
        objectName: "notifs.pila"
        token: Motion.smooth
        to: card.targetY
    }
    onLeavingChanged: Qt.callLater(card._maybeGone)
    function _maybeGone() {
        if (leaving && !presenceFade.running && presenceFade.value <= 0)
            Notifs._drop(key);
    }

    // Tiempo a la vista. -1 = el de la Configuración (Ajustes.notifSeconds,
    // de entrada Motion.notifHoldMs); 0 = no expira.
    readonly property int holdMs: timeout < 0 ? Services.Ajustes.notifSeconds * 1000 : timeout
    Timer {
        id: hold
        interval: Math.max(1, card.holdMs)
        running: card.arrived && !card.leaving && card.holdMs > 0 && !hover.hovered
        onTriggered: Notifs.expire(card.key)
    }
    // Reemplazada por la app: vuelve a contar.
    onSerialChanged: {
        if (hold.running)
            hold.restart();
    }

    HoverHandler {
        id: hover
    }

    Item {
        id: visual

        width: card.width
        height: card.height
        opacity: Math.max(0, Math.min(1, presenceFade.value))
        visible: opacity > 0
        scale: Motion.scaleAt(presence.value)
        transformOrigin: Item.Right
        transform: Translate {
            x: Motion.offsetAt(presence.value)
        }

        Surface {
            anchors.fill: parent
            material: Theme.material.thick
            radius: Theme.radius.lg
            outline: card.critical ? Theme.criticalOutline : Theme.outline
            sheen: Theme.sheen

            // Toda la tarjeta: descarta (y corre "default" si hay).
            Pressable {
                anchors.fill: parent
                radius: Theme.radius.lg
                padding: 0
                objectName: "notifs.tarjeta"
                enabled: !card.leaving
                onClicked: {
                    if (card.hasDefault)
                        Notifs.invoke(card.key, "default");
                    else
                        Notifs.dismiss(card.key);
                }
            }

            Item {
                id: content

                x: card.pad
                y: card.pad
                width: parent.width - card.pad * 2
                implicitHeight: Math.max(card.hasArt ? card.art : 0, text.implicitHeight) + (buttonRow.visible ? Theme.space.sm + buttonRow.height : 0)

                // La imagen de la notificación o, si no trae, el ícono de la app.
                ClippingRectangle {
                    id: artBox

                    width: card.art
                    height: card.art
                    radius: Theme.innerRadius(Theme.radius.lg, card.pad)
                    color: "transparent"
                    visible: card.hasArt
                    opacity: artFade.value

                    Image {
                        id: picture

                        anchors.fill: parent
                        source: card.image
                        sourceSize.width: card.art
                        sourceSize.height: card.art
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        visible: card.image !== ""
                    }
                    IconImage {
                        id: appIcon

                        anchors.centerIn: parent
                        implicitSize: card.art - Theme.space.sm
                        source: card.image === "" ? card.icon : ""
                        asynchronous: true
                        visible: card.image === ""
                    }
                }
                Spring {
                    id: artFade
                    token: Motion.snappy
                    to: card.hasArt ? 1 : 0
                    fade: true
                }

                Column {
                    id: text

                    x: card.hasArt ? card.art + card.pad : 0
                    width: parent.width - x
                    spacing: Theme.space.xs

                    Text {
                        width: parent.width
                        text: card.appName
                        visible: text !== ""
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: card.summary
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
                        text: card.body
                        visible: text !== ""
                        font: Theme.type.body
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                        textFormat: Text.StyledText
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        maximumLineCount: 3
                        elide: Text.ElideRight
                    }
                }

                // Los botones de las acciones, a lo ancho y repartidos.
                Row {
                    id: buttonRow

                    y: Math.max(card.hasArt ? card.art : 0, text.implicitHeight) + Theme.space.sm
                    width: parent.width
                    height: Theme.hitTarget
                    spacing: Theme.space.xs
                    visible: card.buttons.length > 0

                    Repeater {
                        model: card.buttons

                        Pressable {
                            id: button

                            required property var modelData

                            width: (buttonRow.width - buttonRow.spacing * (card.buttons.length - 1)) / card.buttons.length
                            height: Theme.hitTarget
                            radius: Theme.innerRadius(Theme.radius.lg, card.pad)
                            objectName: "notifs.accion"
                            enabled: !card.leaving
                            onClicked: Notifs.invoke(card.key, button.modelData.id)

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
}
