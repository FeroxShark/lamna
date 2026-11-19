pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.maquetas
import qs.motion
import qs.theme
import qs.ui

// La hoja de atajos en un monitor: una capa centrada (namespace
// atajos-shell, fuera de la regla de vidrio ^shell-.*$ a propósito: sin
// blur, como el portapapeles, porque es una lista de texto y tiene que
// leerse sobre cualquier fondo, de ahí el vidrio opaco), mapeada desde el
// arranque, transparente y sin input hasta que Atajos se abre acá
// (Atajos.screenName).
//
// Entra y sale con un fundido lineal de Motion.quickFade, sin escala ni
// desplazamiento (como el portapapeles). Interrumpido a mitad, sigue desde
// donde está a la misma velocidad.
//
// Arriba el campo de búsqueda (filtra en vivo) y cuántos atajos hay (o
// cuántos coinciden). Abajo la lista: un encabezado por categoría y una fila
// por atajo (el nombre, su descripción y las teclas a la derecha, las
// modificadoras más apagadas que la tecla). Solo se lee: no hay selección ni
// acción al elegir.
//
// Teclado (OnDemand solo abierta; el foco lo da el HyprlandFocusGrab):
// escribir filtra, ↑ ↓ y Re Pág / Av Pág mueven la lista, Esc cierra. Click
// afuera cierra. La ruedita mueve la lista por pasos con `snappy`.
PanelWindow {
    id: win

    readonly property bool here: Atajos.screenName === screen.name
    readonly property bool on: Atajos.open && here

    readonly property int pad: Theme.space.sm
    readonly property int fieldH: Theme.hitTarget + Theme.space.lg
    readonly property int rowH: Theme.hitTarget + Theme.space.lg + Theme.space.xs
    readonly property int catH: Theme.hitTarget + Theme.space.sm
    readonly property int textX: pad * 3
    readonly property int visibleRows: 9
    // Ancho del panel (provisorio hasta que lo vea Ferox).
    readonly property int panelW: Theme.space.xxl * 20

    // Progreso de la entrada: 0 cerrado, 1 abierto. Fundido lineal.
    property real reveal: 0
    NumberAnimation {
        id: fader
        target: win
        property: "reveal"
        easing.type: Easing.Linear
    }
    onOnChanged: {
        fader.stop();
        fader.to = on ? 1 : 0;
        fader.duration = Math.round(Motion.quickFade * Math.abs(fader.to - reveal));
        fader.start();
        if (on) {
            list.contentY = 0;
            wheel.spring.jump(0);
            field.forceActiveFocus();
        }
    }

    // La búsqueda cambia lo que hay: la lista vuelve arriba.
    Connections {
        target: Atajos

        function onQueryChanged() {
            if (win.here) {
                list.contentY = 0;
                wheel.spring.jump(0);
            }
        }
        function onScrolled(px: real) {
            if (win.on)
                win.scrollBy(px);
        }
    }

    // Mover la lista `px` (las teclas y el IPC), con el mismo resorte que la
    // ruedita, sumando si todavía venía en camino.
    function scrollBy(px: real) {
        const spring = wheel.spring;
        const from = spring.running ? spring.to : list.contentY;
        if (!spring.running)
            spring.jump(list.contentY);
        spring.to = wheel.clamp(from + px);
    }

    Binding {
        target: Atajos
        property: "animating"
        value: fader.running || wheel.spring.running || emptyFade.running
        when: win.here
    }
    FrameAnimation {
        property real last: 0
        running: win.here && fader.running
        onTriggered: {
            Atajos.maxStep = Math.max(Atajos.maxStep, Math.abs(win.reveal - last));
            last = win.reveal;
        }
    }

    Spring {
        id: emptyFade
        token: Motion.snappy
        to: Atajos.rows.length === 0 && Atajos.loaded ? 1 : 0
        fade: true
    }

    color: "transparent"
    mask: Region {
        item: win.on ? panel : null
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "atajos-shell"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: win.on ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: panel.width + Theme.shadowMargin * 2
    implicitHeight: panel.height + Theme.shadowMargin * 2

    HyprlandFocusGrab {
        windows: [win]
        active: win.on
        onCleared: {
            if (win.on) {
                Atajos.outsideClicks += 1;
                Atajos.hide();
            }
        }
    }

    Surface {
        id: panel

        x: Theme.shadowMargin
        y: Theme.shadowMargin
        width: Math.min(win.panelW, win.screen.width - Theme.space.xxl * 2)
        height: win.fieldH + win.visibleRows * win.rowH + win.pad
        opacity: win.reveal
        visible: opacity > 0
        enabled: win.on
        material: Theme.material.opaque
        radius: Theme.radius.xl
        outline: Theme.outline
        sheen: Theme.sheen

        // --- Campo y cuenta --------------------------------------------------

        Item {
            id: header

            width: parent.width
            height: win.fieldH

            TextInput {
                id: field

                x: win.textX
                width: count.x - x - win.pad
                anchors.verticalCenter: parent.verticalCenter
                font: Theme.type.title
                color: Theme.text
                renderType: Theme.textRenderType
                selectByMouse: true
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentText
                cursorVisible: true
                focus: true
                clip: true

                onTextChanged: {
                    if (Atajos.query !== text)
                        Atajos.query = text;
                }
                Connections {
                    target: Atajos

                    function onQueryChanged() {
                        if (field.text !== Atajos.query)
                            field.text = Atajos.query;
                    }
                }

                Keys.onPressed: event => {
                    switch (event.key) {
                    case Qt.Key_Down:
                        win.scrollBy(win.rowH);
                        break;
                    case Qt.Key_Up:
                        win.scrollBy(-win.rowH);
                        break;
                    case Qt.Key_PageDown:
                        win.scrollBy(list.height - win.rowH);
                        break;
                    case Qt.Key_PageUp:
                        win.scrollBy(-(list.height - win.rowH));
                        break;
                    case Qt.Key_Escape:
                        Atajos.hide();
                        break;
                    default:
                        return;
                    }
                    event.accepted = true;
                }

                Text {
                    anchors.fill: parent
                    text: "Buscar un atajo"
                    font: field.font
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                    visible: field.text === "" && !field.preeditText
                }
            }

            // "59 atajos", o "3 de 59" mientras se filtra.
            Text {
                id: count

                x: parent.width - width - win.textX
                anchors.verticalCenter: parent.verticalCenter
                text: Atajos.query.trim() === "" ? `${Atajos.entries.length} atajos` : `${Atajos.matches} de ${Atajos.entries.length}`
                font: Theme.type.label
                color: Theme.textDisabled
                renderType: Theme.textRenderType
                visible: Atajos.loaded
            }

            Rectangle {
                anchors.bottom: parent.bottom
                x: win.pad
                width: parent.width - win.pad * 2
                height: 1
                color: Theme.divider
            }
        }

        // --- Lista -------------------------------------------------------------

        Flickable {
            id: list

            y: win.fieldH
            width: parent.width
            height: win.visibleRows * win.rowH
            contentWidth: width
            contentHeight: column.height + win.pad
            clip: true
            boundsBehavior: Flickable.DragOverBounds
            interactive: false

            WheelScroll {
                id: wheel

                flickable: list
            }

            Column {
                id: column

                width: list.width

                Repeater {
                    model: Atajos.rows

                    Item {
                        id: item

                        required property var modelData
                        readonly property bool isCat: modelData.kind === "cat"

                        width: column.width
                        height: isCat ? win.catH : win.rowH

                        // Encabezado de categoría: el nombre y cuántos hay.
                        Text {
                            x: win.textX
                            y: parent.height - height - Theme.space.xs
                            visible: item.isCat
                            text: item.isCat ? item.modelData.name : ""
                            font: Theme.type.label
                            color: Theme.textMuted
                            renderType: Theme.textRenderType
                        }
                        Text {
                            x: parent.width - width - win.textX
                            y: parent.height - height - Theme.space.xs
                            visible: item.isCat
                            text: item.isCat ? String(item.modelData.n) : ""
                            font: Theme.type.caption
                            color: Theme.textDisabled
                            renderType: Theme.textRenderType
                        }

                        // Fila: nombre y descripción a la izquierda, teclas a la derecha.
                        Item {
                            anchors.fill: parent
                            visible: !item.isCat

                            Row {
                                id: caps

                                anchors.right: parent.right
                                anchors.rightMargin: win.textX
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Theme.space.xs

                                Repeater {
                                    model: item.isCat ? [] : item.modelData.keys.split(" + ")

                                    Rectangle {
                                        id: cap

                                        required property string modelData
                                        required property int index

                                        height: Theme.space.xl
                                        width: Math.max(height, capText.implicitWidth + Theme.space.sm * 2)
                                        radius: Theme.radius.xs
                                        color: Theme.tile

                                        Text {
                                            id: capText

                                            anchors.centerIn: parent
                                            text: cap.modelData
                                            font: Theme.type.label
                                            // La tecla es la última; las de antes, modificadoras.
                                            color: cap.index === item.modelData.keys.split(" + ").length - 1 ? Theme.text : Theme.textMuted
                                            renderType: Theme.textRenderType
                                        }
                                    }
                                }
                            }

                            Column {
                                x: win.textX
                                width: caps.x - x - Theme.space.lg
                                spacing: 2
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    width: parent.width
                                    text: item.isCat ? "" : item.modelData.label
                                    font: Theme.type.body
                                    color: Theme.text
                                    renderType: Theme.textRenderType
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    visible: text !== ""
                                    text: item.isCat ? "" : item.modelData.desc
                                    font: Theme.type.caption
                                    color: Theme.textMuted
                                    renderType: Theme.textRenderType
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }
        }

        // Sin coincidencias (afuera del Flickable: ahí `parent` es el
        // contenido, no la vista).
        Text {
            x: win.textX
            y: win.fieldH + (list.height - height) / 2
            width: parent.width - win.textX * 2
            horizontalAlignment: Text.AlignHCenter
            text: `Nada coincide con «${Atajos.query}»`
            font: Theme.type.body
            color: Theme.textMuted
            renderType: Theme.textRenderType
            elide: Text.ElideRight
            opacity: emptyFade.value
            visible: opacity > 0
        }
    }
}
