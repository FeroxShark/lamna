pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.i18n
import qs.maquetas
import qs.motion
import qs.theme
import qs.ui

// La vista del portapapeles en un monitor: una capa centrada (namespace
// portapapeles-shell, fuera de la regla de vidrio ^shell-.*$ a propósito:
// sin blur, como la captura), mapeada desde el arranque, transparente y sin
// input hasta que Portapapeles se abre acá (Portapapeles.screenName).
//
// Entra y sale con un fundido lineal de Motion.quickFade (150 ms), sin
// escala ni desplazamiento. Interrumpido a mitad, sigue desde donde está a
// la misma velocidad.
//
// Arriba el campo de búsqueda (filtra en vivo) y "Vaciar todo", que pide
// confirmación en el mismo lugar. Abajo la lista: filas fijas que se
// reciclan al scrollear, una selección que viaja con `snappy` y un scroll
// con `snappy` (como el launcher). Las entradas no se borran sueltas: solo
// se vacía todo.
//
// Click derecho en una fila (o la tecla Menú sobre la elegida) abre su menú,
// un Popup que nace al lado del mouse con una sola opción: "Fijar" o
// "Desfijar" (Portapapeles.pin / unpin). Las fijadas van arriba con un pin.
//
// Teclado (OnDemand solo abierta; el foco lo da el HyprlandFocusGrab):
// flechas y Tab mueven, Enter copia (o elige la opción del menú), Esc
// cierra (o suelta el menú o la confirmación). Click afuera cierra.
PanelWindow {
    id: win

    readonly property bool here: Portapapeles.screenName === screen.name
    readonly property bool on: Portapapeles.open && here

    readonly property int pad: Theme.space.sm
    readonly property int fieldH: Theme.hitTarget + Theme.space.lg
    readonly property int rowH: Theme.hitTarget + Theme.space.xl
    readonly property int textX: pad * 3
    readonly property int slots: Portapapeles.visibleRows + 1
    readonly property real rowRadius: Theme.innerRadius(Theme.radius.xl, pad)
    // Ancho del panel (provisorio hasta que lo vea Ferox).
    readonly property int panelW: Theme.space.xxl * 18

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
            scroll.jump(Portapapeles.offset * rowH);
            selY.jump(Portapapeles.selected * rowH);
            field.forceActiveFocus();
        }
    }

    // Desplazamiento de la lista y posición de la selección, en píxeles.
    Spring {
        id: scroll
        objectName: "portapapeles.scroll"
        token: Motion.snappy
        to: Portapapeles.offset * win.rowH
    }
    Spring {
        id: selY
        objectName: "portapapeles.seleccion"
        token: Motion.snappy
        to: Portapapeles.selected * win.rowH
    }
    Spring {
        id: selFade
        token: Motion.snappy
        to: Portapapeles.results.length > 0 ? 1 : 0
        fade: true
    }
    // La confirmación de "Vaciar todo", en crossfade con el botón.
    Spring {
        id: confirmFade
        token: Portapapeles.confirmingWipe ? Motion.snappy : Motion.snappyExit
        to: Portapapeles.confirmingWipe ? 1 : 0
        fade: true
    }
    Spring {
        id: emptyFade
        token: Motion.snappy
        to: Portapapeles.results.length === 0 ? 1 : 0
        fade: true
    }

    Binding {
        target: Portapapeles
        property: "animating"
        value: fader.running || scroll.running || selY.running || confirmFade.running || menu.animating
        when: win.here
    }
    FrameAnimation {
        property real last: 0
        running: win.here && fader.running
        onTriggered: {
            Portapapeles.maxStep = Math.max(Portapapeles.maxStep, Math.abs(win.reveal - last));
            last = win.reveal;
        }
    }

    color: "transparent"
    mask: Region {
        item: win.on ? panel : null
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "portapapeles-shell"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: win.on ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: panel.width + Theme.shadowMargin * 2
    implicitHeight: panel.height + Theme.shadowMargin * 2

    HyprlandFocusGrab {
        windows: [win]
        active: win.on
        onActiveChanged: console.log(`grab portapapeles ${win.screen.name}: ${active ? "activo" : "inactivo"}`) // i18n: no
        onCleared: {
            console.log(`grab portapapeles ${win.screen.name}: cleared (click afuera o foco perdido)`);
            if (win.on) {
                Portapapeles.outsideClicks += 1;
                Portapapeles.hide();
            }
        }
    }

    Surface {
        id: panel

        x: Theme.shadowMargin
        y: Theme.shadowMargin
        width: Math.min(win.panelW, win.screen.width - Theme.space.xxl * 2)
        height: win.fieldH + Portapapeles.visibleRows * win.rowH + win.pad
        opacity: win.reveal
        visible: opacity > 0
        enabled: win.on
        material: Theme.material.opaque
        radius: Theme.radius.xl

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                if (event.pixelDelta.y !== 0)
                    Portapapeles.scrollBy(-event.pixelDelta.y / win.rowH);
                else
                    Portapapeles.wheel(event.angleDelta.y / 120);
            }
        }

        // --- Campo y "Vaciar todo" ------------------------------------------

        Item {
            id: header

            width: parent.width
            height: win.fieldH

            TextInput {
                id: field

                x: win.textX
                width: wipeArea.x - x - win.pad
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
                    if (Portapapeles.query !== text)
                        Portapapeles.query = text;
                }
                Connections {
                    target: Portapapeles

                    function onQueryChanged() {
                        if (field.text !== Portapapeles.query)
                            field.text = Portapapeles.query;
                    }
                }

                Keys.onPressed: event => {
                    switch (event.key) {
                    case Qt.Key_Down:
                    case Qt.Key_Tab:
                        Portapapeles.down();
                        break;
                    case Qt.Key_Up:
                    case Qt.Key_Backtab:
                        Portapapeles.up();
                        break;
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        Portapapeles.enter();
                        break;
                    case Qt.Key_Escape:
                        Portapapeles.back();
                        break;
                    case Qt.Key_Menu:
                        Portapapeles.openMenu(-1, -1);
                        break;
                    default:
                        return;
                    }
                    event.accepted = true;
                }

                Text {
                    anchors.fill: parent
                    text: I18n.tr("Search clipboard")
                    font: field.font
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                    visible: field.text === "" && !field.preeditText
                }
            }

            // El botón y la pregunta ocupan el mismo lugar: el ancho es el
            // de la pregunta, así el campo no cambia al confirmar.
            Item {
                id: wipeArea

                width: confirmRow.implicitWidth
                height: Theme.hitTarget
                x: parent.width - width - win.pad * 2
                anchors.verticalCenter: parent.verticalCenter

                TextButton {
                    objectName: "portapapeles.vaciar"
                    anchors.right: parent.right
                    label: I18n.tr("Clear all")
                    tone: Portapapeles.entries.length > 0 ? Theme.textMuted : Theme.textDisabled
                    opacity: 1 - confirmFade.value
                    visible: opacity > 0
                    enabled: !Portapapeles.confirmingWipe && Portapapeles.entries.length > 0
                    onClicked: Portapapeles.askWipe()
                }

                Row {
                    id: confirmRow

                    anchors.right: parent.right
                    height: parent.height
                    opacity: confirmFade.value
                    visible: opacity > 0
                    enabled: Portapapeles.confirmingWipe

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        rightPadding: win.pad
                        text: I18n.tr("Clear everything?")
                        font: Theme.type.label
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                    TextButton {
                        objectName: "portapapeles.confirmar"
                        label: I18n.tr("Clear")
                        tone: Theme.critical
                        onClicked: Portapapeles.wipe()
                    }
                    TextButton {
                        objectName: "portapapeles.cancelar"
                        label: I18n.tr("Cancel")
                        tone: Theme.textMuted
                        onClicked: Portapapeles.cancelWipe()
                    }
                }
            }
        }

        // --- Lista ------------------------------------------------------------

        Item {
            id: list

            y: win.fieldH
            width: parent.width
            height: Portapapeles.visibleRows * win.rowH
            clip: true

            // La fila elegida: hover + press apilados, como en el launcher.
            Item {
                readonly property real raw: selY.value - scroll.value

                x: win.pad
                y: selY.running || scroll.running ? raw : Math.round(raw)
                width: parent.width - win.pad * 2
                height: win.rowH
                opacity: selFade.value

                Rectangle {
                    anchors.fill: parent
                    radius: win.rowRadius
                    color: Theme.hoverTint
                }
                Rectangle {
                    anchors.fill: parent
                    radius: win.rowRadius
                    color: Theme.pressTint
                }
            }

            readonly property int rows: Portapapeles.results.length
            readonly property int base: Math.max(0, Math.min(Math.floor(scroll.value / win.rowH), rows - Portapapeles.visibleRows))

            Repeater {
                model: win.slots

                PortapapelesRow {
                    id: row

                    required property int modelData
                    readonly property int at: list.base + (((row.modelData - list.base) % win.slots) + win.slots) % win.slots

                    index: row.at
                    entry: Portapapeles.results[row.at] ?? null
                    radius: win.rowRadius
                    pad: win.pad
                    x: win.pad
                    y: row.at * win.rowH - scroll.value
                    width: list.width - win.pad * 2
                    height: win.rowH
                    onPicked: i => Portapapeles.choose(i)
                    onMenuRequested: (i, mx) => Portapapeles.openMenu(i, mx < 0 ? -1 : row.x + mx)
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - win.textX * 2
                horizontalAlignment: Text.AlignHCenter
                text: Portapapeles.total === 0 ? I18n.tr("Nothing copied yet") : I18n.tr("Nothing matches «{query}»", { query: Portapapeles.query })
                font: Theme.type.body
                color: Theme.textMuted
                renderType: Theme.textRenderType
                elide: Text.ElideRight
                opacity: emptyFade.value
                visible: opacity > 0
            }
        }

        // --- Menú de la fila ---------------------------------------------------

        // Con el menú abierto, un click en cualquier otro lado del panel
        // solo lo cierra.
        MouseArea {
            anchors.fill: parent
            enabled: Portapapeles.menuIndex >= 0
            acceptedButtons: Qt.AllButtons
            onPressed: Portapapeles.closeMenu()
        }

        // De dónde nace el menú: el punto del click, en su fila. Se queda
        // ahí mientras el menú se cierra.
        Item {
            id: menuAnchor

            property int at: 0
            property real px: -1
            readonly property real maxX: panel.width - menu.width - menu.gap * 2

            x: Math.round(px < 0 ? maxX : Math.max(0, Math.min(px, maxX)))
            y: win.fieldH + at * win.rowH - scroll.value
            height: win.rowH

            Connections {
                target: Portapapeles

                function onMenuIndexChanged() {
                    if (Portapapeles.menuIndex < 0 || !win.here)
                        return;
                    menuAnchor.at = Portapapeles.menuIndex;
                    menuAnchor.px = Portapapeles.menuX;
                }
            }
        }
        Popup {
            id: menu

            objectName: "portapapeles.menu"
            origin: menuAnchor
            edge: Qt.RightEdge
            gap: win.pad
            padding: Theme.space.xs
            material: Theme.material.opaque
            radius: Theme.radius.md
            open: win.on && Portapapeles.menuIndex >= 0

            Pressable {
                objectName: "portapapeles.fijar"
                width: menuRow.implicitWidth + Theme.space.md * 2
                height: Theme.hitTarget
                radius: Theme.innerRadius(menu.radius, menu.padding)
                onClicked: Portapapeles.menuAct()

                Row {
                    id: menuRow

                    anchors.centerIn: parent
                    spacing: Theme.space.sm

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "pin"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Portapapeles.menuPinned ? I18n.tr("Unpin") : I18n.tr("Pin")
                        font: Theme.type.label
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                }
            }
        }
    }

    // Un botón de texto del encabezado.
    component TextButton: Pressable {
        id: button

        property string label
        property color tone: Theme.text

        width: buttonText.implicitWidth + Theme.space.md * 2
        height: Theme.hitTarget
        radius: Theme.radius.sm

        Text {
            id: buttonText

            anchors.centerIn: parent
            text: button.label
            font: Theme.type.label
            color: button.tone
            renderType: Theme.textRenderType
        }
    }
}
