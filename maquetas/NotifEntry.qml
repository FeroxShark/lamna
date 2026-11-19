pragma ComponentBehavior: Bound
import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.notifs

// Una notificación del historial en el panel (NotifPanel): el logo de la
// app (NotifArt, como en la tarjeta: el ícono o el del sistema; grande y
// centrado en el alto de la entrada, para saber de un vistazo de dónde
// vino; Ferox 2026-10-08), la app con la hora relativa, el título, el
// cuerpo, los botones de las acciones (mientras la notificación siga viva)
// y una cruz para descartarla. Las sin leer llevan un punto del acento en
// el margen. Es un delegate del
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
//
// Pila (NotifPanel decide el `slot` de cada una): las entradas de una misma
// app (las críticas no) se juntan; la de adelante, la más nueva, lleva el chip
// "+N" (o "Contraer" con la pila abierta) junto al nombre de la app, y las de
// atrás son placas sin contenido que solo asoman su borde de abajo (`peek`),
// más chicas y más tenues, como en las tarjetas (notifs/NotifCard). Con la
// pila cerrada, el click en la de adelante la despliega. Todo sale de un
// resorte `depth` (0 = adelante, 1 y 2 = asoman, 3 = escondida).
Item {
    id: entry

    required property int index
    required property int key
    required property real time
    required property string appName
    required property string summary
    required property string body
    required property string icon
    required property string image
    required property bool system
    required property int urgency
    required property string actions
    required property bool hasDefault
    required property bool read
    required property bool live
    required property bool gone

    // Lo decide el panel.
    property bool inView: false
    property var slot: ({ y: 0, rank: 0, count: 1, stacked: false, first: false, frontH: 0 })
    property int peek: Theme.space.sm
    readonly property real targetY: slot.y
    readonly property string group: Notifs.groupKey(appName, urgency, key)
    // Hora de referencia para la edad (la refresca el panel).
    property real now: 0

    signal discard()
    signal toggleStack(string group)

    readonly property bool critical: urgency === 2
    readonly property var buttons: live ? JSON.parse(actions || "[]") : []
    readonly property int pad: Theme.space.sm
    readonly property int art: Theme.space.xxl + Theme.space.sm
    readonly property real radius: Theme.innerRadius(Theme.radius.lg, Theme.space.sm)
    // Se ve algo (entrando, a la vista o saliendo).
    readonly property bool showing: visual.visible
    readonly property bool animating: presence.running || presenceFade.running || ySpring.running || depthSpring.running || heightSpring.running
    readonly property real depth: depthSpring.value
    readonly property real plateScale: 1 - Motion.stackStep * Math.min(depth, Motion.stackPeek)
    readonly property real plateOpacity: Math.max(0, Math.min(1 - Motion.stackFade * Math.min(depth, Motion.stackPeek), Motion.stackPeek + 1 - depth))
    readonly property real contentOpacity: Math.max(0, Math.min(1, 1 - depth))

    implicitHeight: content.implicitHeight + pad * 2
    // Las de atrás tienen el alto de la de adelante, para que asomen parejas.
    height: heightSpring.value
    y: ySpring.value
    z: -index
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
    Spring {
        id: depthSpring
        objectName: "notifs.lista.fondo"
        token: Motion.smooth
        to: entry.slot.stacked ? Math.min(entry.slot.rank, Motion.stackPeek + 1) : 0
    }
    Spring {
        id: heightSpring
        objectName: "notifs.lista.alto"
        token: Motion.smooth
        to: entry.slot.stacked ? entry.slot.frontH : entry.implicitHeight
        precision: 0.05
    }
    // Sin verse, no viaja: salta a su lugar.
    onTargetYChanged: {
        if (presenceFade.value <= 0 && !entry.inView) {
            ySpring.jump(targetY);
            depthSpring.jump(depthSpring.to);
            heightSpring.jump(heightSpring.to);
        }
    }
    onInViewChanged: {
        if (inView)
            swipe.reset();
        if (inView && presenceFade.value <= 0) {
            ySpring.jump(targetY);
            depthSpring.jump(depthSpring.to);
            heightSpring.jump(heightSpring.to);
        }
    }
    onGoneChanged: Qt.callLater(entry._maybeGone)
    Component.onCompleted: {
        ySpring.jump(targetY);
        depthSpring.jump(depthSpring.to);
        heightSpring.jump(heightSpring.to);
        Qt.callLater(entry._maybeGone);
    }
    function _maybeGone() {
        if (gone && !presenceFade.running && presenceFade.value <= 0)
            Notifs._purge(key);
    }

    // Deslizar hacia la derecha la descarta (como la cruz).
    Deslizar {
        id: swipe

        anchors.fill: parent
        active: entry.inView && entry.depth < 0.5
        onSwiped: entry.discard()
    }
    Item {
        id: visual

        width: entry.width
        height: entry.height
        x: swipe.offset
        opacity: Math.max(0, Math.min(1, presenceFade.value)) * (1 - swipe.progress)
        visible: opacity > 0
        scale: Motion.scaleAt(presence.value)
        transform: Translate {
            x: Motion.offsetAt(presence.value)
        }

        // Las placas de una pila solo muestran su borde de abajo (`peek`):
        // un recorte rectangular que sube con `depth` hasta tomar la entrada
        // entera cuando está adelante.
        Item {
            id: plate

            readonly property real near: Math.min(1, entry.depth)
            readonly property real shown: entry.height * (1 - near) + entry.peek * near
            readonly property real cutTop: entry.height - shown

            y: cutTop
            width: entry.width
            height: entry.height - cutTop
            clip: true

            // En una pila, las de atrás se achican desde abajo y se aclaran.
            Item {
                id: face

                y: -plate.cutTop
                width: entry.width
                height: entry.height
                scale: entry.plateScale
                transformOrigin: Item.Bottom
                opacity: entry.plateOpacity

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
                    enabled: entry.inView && entry.depth < 0.5 && (entry.slot.stacked && entry.slot.first || entry.live && entry.hasDefault)
                    onClicked: {
                        // Con la pila cerrada, la de adelante la despliega.
                        if (entry.slot.stacked && entry.slot.first)
                            entry.toggleStack(entry.group);
                        else
                            Notifs.invoke(entry.key, "default");
                    }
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
                    opacity: unreadDot.value * entry.contentOpacity
                    visible: opacity > 0
                }

                Item {
                    id: content

                    x: entry.pad
                    y: entry.pad
                    width: parent.width - entry.pad * 2
                    opacity: entry.contentOpacity
                    enabled: entry.depth < 0.5
                    // El texto y los botones, a la derecha del ícono.
                    readonly property real textH: text.implicitHeight + (buttonRow.visible ? Theme.space.sm + buttonRow.height : 0)

                    implicitHeight: Math.max(entry.art, textH)

                    NotifArt {
                        y: Math.round((content.implicitHeight - entry.art) / 2)
                        size: entry.art
                        radius: Theme.innerRadius(entry.radius, entry.pad)
                        image: entry.image
                        icon: entry.icon
                        system: entry.system
                        critical: entry.critical
                        appName: entry.appName
                    }

                    Column {
                        id: text

                        x: entry.art + entry.pad
                        // La cruz va arriba a la derecha, fuera de la columna.
                        width: parent.width - x - close.width
                        spacing: Theme.space.xs

                        Item {
                            id: appLine

                            width: parent.width
                            height: Math.max(appText.implicitHeight, age.implicitHeight)

                            Text {
                                id: appText

                                width: parent.width - age.width - Theme.space.sm - chipOn.value * (stackChip.width + Theme.space.sm)
                                text: entry.appName || "?"
                                font: Theme.type.caption
                                color: Theme.textMuted
                                renderType: Theme.textRenderType
                                elide: Text.ElideRight
                            }
                            // El chip de la pila, pegado al nombre de la app.
                            StackChip {
                                id: stackChip

                                x: Math.min(appText.contentWidth, appText.width) + Theme.space.sm
                                y: Math.round((appLine.height - height) / 2)
                                extra: entry.slot.count - 1
                                expanded: !entry.slot.stacked
                                opacity: chipOn.value
                                visible: opacity > 0
                                enabled: entry.slot.first && entry.inView
                                onToggled: entry.toggleStack(entry.group)
                            }
                            Spring {
                                id: chipOn
                                token: Motion.snappy
                                to: entry.slot.first ? 1 : 0
                                fade: true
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
    }
}
