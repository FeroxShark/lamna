pragma ComponentBehavior: Bound
import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// Una notificación a la vista: vidrio con el logo (NotifArt: la imagen, el
// ícono de la app o el del sistema), la app, el título, el cuerpo (hasta
// tres líneas) y los botones de las
// acciones. Es un delegate del Repeater de NotifsWindow sobre Notifs.popups.
//
// Nace de la pastilla (Ferox 2026-11-19): debajo de ella, centrada, sale una
// gotita de vidrio que se despega hacia abajo (`fall`) y se expande a
// tarjeta (`grow`, el vidrio crece de la gotita al tamaño de la tarjeta; el
// contenido, de tamaño fijo, aparece al final dentro de un recorte). Un solo
// resorte `smooth` de 0 a 1 (`presence`, con dos tramos: Motion.notifDropStage);
// sale con `smoothExit`, sin rebote, el mismo recorrido al revés (se encoge
// a gotita y vuelve a la pastilla) y al terminar pide que la saquen del
// modelo. Si se interrumpe (sale mientras entra), el resorte da la vuelta
// desde donde está. Con reducedMotion salta al tamaño final y queda el fade.
// El alto que ocupa en la pila lo mide la ventana; la y viaja con `smooth`,
// así las de abajo se corren en vez de saltar.
//
// Deslizar de izquierda a derecha (ui/Deslizar) la descarta: la tarjeta
// sigue al dedo, se apaga a medida que se va y, pasado el umbral, sale.
//
// Click en la tarjeta: corre la acción "default" si la app la ofrece, y la
// descarta. Con el mouse encima no expira (al irse, vuelve a contar), ni ella
// ni las de su pila. Las críticas duran el doble y llevan el borde del lado
// crítico.
//
// Pila (NotifsWindow decide el `slot` de cada una): la de adelante muestra el
// chip "+N" (o "Contraer" si la pila está abierta); las de atrás son placas
// de vidrio sin contenido, corridas `peek` hacia abajo, más chicas (se
// achican desde abajo) y más tenues. Todo sale de un resorte `depth` (0 =
// adelante, 1 y 2 = asoman, 3 = escondida) que sigue su lugar: si la de
// adelante se va, la siguiente sube a 0 con resorte, y al desplegar las
// placas se abren y recuperan su contenido. Con la pila cerrada, el click en
// la de adelante la despliega; los botones siguen andando.
//
// Responder (solo si la app ofrece inline-reply, `canReply`): "Responder" va
// con los botones; al tocarlo la fila de botones hace crossfade a un campo de
// texto (Enter manda, Esc cancela, "Enviar" también manda) y la tarjeta no
// expira mientras se escribe. El teclado lo pide la ventana (Notifs.replyKey).
Item {
    id: card

    required property int index
    required property int key
    required property string appName
    required property string summary
    required property string body
    required property string image
    required property string icon
    required property bool system
    required property int urgency
    required property string actions
    required property bool hasDefault
    required property bool canReply
    required property string replyHint
    required property int timeout
    required property int serial
    required property bool leaving

    // Su lugar en la pila, que decide la ventana (NotifsWindow.slots), y lo
    // que asoma cada una de atrás.
    property var slot: ({ y: 0, rank: 0, count: 1, stacked: false, first: false, frontH: 0 })
    property int peek: Theme.space.sm
    readonly property real targetY: slot.y
    readonly property string group: Notifs.groupKey(appName, urgency, key)
    // Algo de su pila tiene el mouse encima (la ventana lo sabe).
    property bool groupHeld: false
    signal hoverMove(string group, bool on)
    readonly property bool replying: Notifs.replyKey === key
    // Cuánto del sólido del modo gamer (0..1; ui/Surface).
    property real solid: 0
    readonly property bool critical: urgency === 2
    // Las acciones de la app y, al final, "Responder" si lo ofrece.
    readonly property var buttons: JSON.parse(actions || "[]").concat(canReply ? [{ id: "", text: I18n.tr("Reply"), reply: true }] : [])
    // 0 = adelante (o suelta), 1 y 2 = asoman detrás, 3 = escondida.
    readonly property real depth: depthSpring.value
    readonly property real plateScale: 1 - Motion.stackStep * Math.min(depth, Motion.stackPeek)
    readonly property real plateOpacity: Math.max(0, Math.min(1 - Motion.stackFade * Math.min(depth, Motion.stackPeek), Motion.stackPeek + 1 - depth))
    readonly property real contentOpacity: Math.max(0, Math.min(1, 1 - depth))
    readonly property int pad: Theme.space.md
    readonly property int art: Theme.space.xxl + Theme.space.xs
    // La gotita: su tamaño y cuánto se despega de la pastilla (el hueco entre
    // la pastilla y la pila, que lo pone la ventana). `fall` 0..1 (se
    // despega), `grow` 0..1 (se expande) y `reveal` (aparece el contenido).
    readonly property real dropSize: Theme.space.xxl
    readonly property real dropGap: Theme.space.md
    readonly property real pc: Math.max(0, Math.min(1, presence.value))
    readonly property real fall: Math.min(1, pc / Motion.notifDropStage)
    readonly property real grow: Math.max(0, (pc - Motion.notifDropStage) / (1 - Motion.notifDropStage))
    readonly property real reveal: Math.max(0, Math.min(1, (grow - Motion.notifContentFrom) / Motion.notifContentSpan))
    readonly property real glassW: dropSize + (width - dropSize) * grow
    readonly property real glassH: dropSize + (height - dropSize) * grow
    readonly property bool animating: presence.running || presenceFade.running || ySpring.running || depthSpring.running || heightSpring.running

    implicitHeight: content.implicitHeight + pad * 2
    // Las de atrás tienen el alto de la de adelante, para que asomen parejas.
    height: heightSpring.value
    y: ySpring.value
    z: -index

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
    Spring {
        id: depthSpring
        objectName: "notifs.pila.fondo"
        token: Motion.smooth
        to: card.slot.stacked ? Math.min(card.slot.rank, Motion.stackPeek + 1) : 0
    }
    Spring {
        id: heightSpring
        objectName: "notifs.pila.alto"
        token: Motion.smooth
        to: card.slot.stacked ? card.slot.frontH : card.implicitHeight
        precision: 0.05
    }
    onLeavingChanged: {
        // Se va con el mouse encima: el HoverHandler no avisa que salió.
        if (leaving && hover.hovered)
            card.hoverMove(card.group, false);
        Qt.callLater(card._maybeGone);
    }
    function _maybeGone() {
        if (leaving && !presenceFade.running && presenceFade.value <= 0)
            Notifs._drop(key);
    }

    // Tiempo a la vista: el que pidió la app o el adaptativo (más largo con
    // más texto, mínimo de Ajustes.notifSeconds; las críticas, hasta que se
    // descarten). Notifs.holdMs.
    readonly property int holdMs: Notifs.holdMs(timeout, urgency, summary, body, buttons.length > 0)
    // El mouse encima (de ella o de su pila) pausa, pero a lo sumo
    // Motion.notifHoverCapMs: si el HoverHandler nunca avisa que salió, no
    // queda trabada.
    readonly property bool held: hover.hovered || groupHeld
    property bool capped: false
    onHeldChanged: if (!held)
        capped = false
    Timer {
        interval: Motion.notifHoverCapMs
        running: card.held && !card.capped
        onTriggered: card.capped = true
    }
    Timer {
        id: hold
        interval: Math.max(1, card.holdMs)
        running: card.arrived && !card.leaving && card.holdMs > 0 && (!card.held || card.capped) && !card.replying
        onTriggered: Notifs.expire(card.key)
    }
    // Reemplazada por la app: vuelve a contar.
    onSerialChanged: {
        if (hold.running)
            hold.restart();
    }

    HoverHandler {
        id: hover

        onHoveredChanged: card.hoverMove(card.group, hovered)
    }
    // Destruida con el mouse encima, el HoverHandler nunca avisa que salió:
    // sin esto la pausa del grupo queda trabada y las próximas tarjetas de
    // la app no se van solas.
    Component.onDestruction: {
        if (hover.hovered)
            card.hoverMove(card.group, false);
    }

    Item {
        id: visual

        width: card.width
        height: card.height
        x: swipe.offset
        opacity: Math.max(0, Math.min(1, presenceFade.value)) * (1 - swipe.progress)
        visible: opacity > 0

        // Las placas de una pila solo muestran su borde de abajo (`peek`): un
        // recorte rectangular que sube con `depth` hasta tomar la tarjeta
        // entera cuando está adelante. Así lo de adentro de la de adelante
        // (vidrio translúcido) no deja ver los bordes de las de atrás. El
        // recorte deja entrar la sombra de la tarjeta (`m`).
        Item {
            id: plate

            readonly property real m: Theme.shadowMargin
            readonly property real near: Math.min(1, card.depth)
            readonly property real shown: card.height * (1 - near) + card.peek * near
            readonly property real cutTop: card.height - shown - m * (1 - near)

            x: -m
            y: cutTop
            width: card.width + m * 2
            height: card.height - cutTop + m
            clip: true

            // En una pila, las de atrás se achican desde abajo (así asoma
            // su borde de abajo) y se aclaran.
            Surface {
                id: glass

                x: plate.m + (card.width - width) / 2
                y: -plate.cutTop - card.dropGap * (1 - card.fall)
                width: card.glassW
                height: card.glassH
                scale: card.plateScale
                transformOrigin: Item.Bottom
                opacity: card.plateOpacity
                material: Theme.material.thick
                radius: Theme.radius.lg
                outline: card.critical ? Theme.criticalOutline : Theme.outline
                sheen: Theme.sheen
                // La crítica conserva su contorno.
                solid: card.solid
                solidOutline: card.critical ? Theme.criticalOutline : Theme.gamerOutline

                // El contenido se apaga en las de atrás (una placa vacía) y
                // aparece al final de la expansión. Es de tamaño fijo, un
                // recorte del tamaño del vidrio lo acompaña mientras crece.
                Item {
                    anchors.fill: parent
                    clip: true
                    opacity: card.contentOpacity * card.reveal
                    visible: opacity > 0
                    enabled: card.depth < 0.5 && card.reveal > 0.99

                    Item {
                        id: face

                        x: (glass.width - card.width) / 2
                        width: card.width
                        height: card.height

                        // Toda la tarjeta: descarta (y corre "default" si hay).
                        // Con la pila cerrada, la de adelante la despliega; con
                        // el campo de respuesta abierto, lo cierra.
                        Pressable {
                            anchors.fill: parent
                            radius: Theme.radius.lg
                            padding: 0
                            objectName: "notifs.tarjeta"
                            enabled: !card.leaving
                            onClicked: {
                                if (card.replying)
                                    Notifs.stopReply();
                                else if (card.slot.stacked && card.slot.first)
                                    Notifs.toggleStack(card.group);
                                else if (card.hasDefault)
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
                            implicitHeight: Math.max(card.art, text.implicitHeight) + (lower.visible ? Theme.space.sm + Theme.hitTarget : 0)

                            // La imagen, el ícono de la app o el logo del sistema.
                            NotifArt {
                                id: art

                                size: card.art
                                radius: Theme.innerRadius(Theme.radius.lg, card.pad)
                                image: card.image
                                icon: card.icon
                                system: card.system
                                critical: card.critical
                                appName: card.appName
                            }

                            Column {
                                id: text

                                x: card.art + card.pad
                                width: parent.width - x
                                spacing: Theme.space.xs

                                Text {
                                    id: appText

                                    // Deja lugar al chip de la pila.
                                    width: parent.width - chipOn.value * (stackChip.width + Theme.space.sm)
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

                            // Abajo: los botones de las acciones (con "Responder")
                            // y, en el mismo lugar, el campo de respuesta.
                            Item {
                                id: lower

                                y: Math.max(card.art, text.implicitHeight) + Theme.space.sm
                                width: parent.width
                                height: Theme.hitTarget
                                visible: card.buttons.length > 0

                                Row {
                                    id: buttonRow

                                    anchors.fill: parent
                                    spacing: Theme.space.xs
                                    opacity: 1 - replyOn.value
                                    visible: opacity > 0
                                    enabled: !card.replying

                                    Repeater {
                                        model: card.buttons

                                        Pressable {
                                            id: button

                                            required property var modelData

                                            width: (buttonRow.width - buttonRow.spacing * (card.buttons.length - 1)) / card.buttons.length
                                            height: Theme.hitTarget
                                            radius: Theme.innerRadius(Theme.radius.lg, card.pad)
                                            objectName: button.modelData.reply ? "notifs.responder" : "notifs.accion"
                                            enabled: !card.leaving
                                            onClicked: {
                                                if (button.modelData.reply)
                                                    Notifs.startReply(card.key);
                                                else
                                                    Notifs.invoke(card.key, button.modelData.id);
                                            }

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

                                // El campo de respuesta: Enter manda, Esc cancela.
                                Item {
                                    id: replyRow

                                    anchors.fill: parent
                                    opacity: replyOn.value
                                    visible: opacity > 0 || card.replying
                                    enabled: card.replying

                                    function send() {
                                        Notifs.reply(card.key, input.text);
                                    }

                                    Rectangle {
                                        id: field

                                        anchors.left: parent.left
                                        anchors.right: sendButton.left
                                        anchors.rightMargin: Theme.space.xs
                                        height: parent.height
                                        radius: Theme.innerRadius(Theme.radius.lg, card.pad)
                                        color: Theme.hoverTint
                                        border.width: input.activeFocus ? Theme.focusWidth : 0
                                        border.color: Theme.accent

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.IBeamCursor
                                            onClicked: input.forceActiveFocus()
                                        }
                                        TextInput {
                                            id: input

                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.margins: Theme.space.sm
                                            anchors.verticalCenter: parent.verticalCenter
                                            font: Theme.type.body
                                            color: Theme.text
                                            renderType: Theme.textRenderType
                                            selectByMouse: true
                                            selectionColor: Theme.accent
                                            selectedTextColor: Theme.accentText
                                            clip: true
                                            objectName: "notifs.respuesta"

                                            Keys.onPressed: event => {
                                                if (event.key === Qt.Key_Escape) {
                                                    Notifs.stopReply();
                                                    event.accepted = true;
                                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                                    replyRow.send();
                                                    event.accepted = true;
                                                }
                                            }
                                        }
                                        Text {
                                            anchors.left: input.left
                                            anchors.right: input.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: card.replyHint !== "" ? card.replyHint : I18n.tr("Write your reply")
                                            visible: input.text === ""
                                            font: Theme.type.body
                                            color: Theme.textMuted
                                            renderType: Theme.textRenderType
                                            elide: Text.ElideRight
                                        }
                                    }
                                    Pressable {
                                        id: sendButton

                                        anchors.right: parent.right
                                        width: sendText.implicitWidth + Theme.space.md * 2
                                        height: Theme.hitTarget
                                        radius: Theme.innerRadius(Theme.radius.lg, card.pad)
                                        padding: 0
                                        objectName: "notifs.enviar"
                                        enabled: input.text.trim() !== ""
                                        opacity: enabled ? 1 : Theme.mutedOpacity
                                        onClicked: replyRow.send()

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: sendButton.radius
                                            color: Theme.hoverTint
                                        }
                                        Text {
                                            id: sendText

                                            anchors.centerIn: parent
                                            text: I18n.tr("Send")
                                            font: Theme.type.label
                                            color: Theme.text
                                            renderType: Theme.textRenderType
                                        }
                                    }
                                }
                            }

                            // El chip de la pila, en la línea de la app, a la derecha.
                            StackChip {
                                id: stackChip

                                x: content.width - width
                                y: Math.round((appText.implicitHeight - height) / 2)
                                extra: card.slot.count - 1
                                expanded: !card.slot.stacked
                                opacity: chipOn.value
                                visible: opacity > 0
                                enabled: card.slot.first && !card.leaving
                                onToggled: Notifs.toggleStack(card.group)
                            }
                            Spring {
                                id: chipOn
                                token: Motion.snappy
                                to: card.slot.first ? 1 : 0
                                fade: true
                            }
                        }
                    }
                }
            }
        }
    }

    // Deslizar hacia la derecha la descarta (Ferox 2026-11-19); un click
    // normal sigue andando.
    Deslizar {
        id: swipe

        anchors.fill: parent
        preview: Notifs.swipePreview
        active: !card.leaving && card.depth < 0.5 && !card.replying
        onSwiped: Notifs.dismiss(card.key)
    }

    // Respuesta abierta: los botones dan paso al campo, que toma el teclado.
    Spring {
        id: replyOn
        token: card.replying ? Motion.snappy : Motion.snappyExit
        to: card.replying ? 1 : 0
        fade: true
    }
    onReplyingChanged: {
        if (replying) {
            input.text = "";
            Qt.callLater(() => input.forceActiveFocus());
        }
    }
}
