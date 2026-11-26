import QtQuick
import qs.i18n
import qs.motion
import qs.theme

// La vista del launcher: campo de búsqueda arriba (a la altura de la
// pastilla, que es lo que se transforma) y la lista de resultados abajo. No
// tiene vidrio propio: lo dibuja la pastilla de la maqueta A, que crece
// hasta el tamaño de esto. Vive adentro de un item recortado al vidrio, así
// que el vidrio lo va descubriendo.
//
// El alto sigue a la cantidad de filas visibles con un resorte: escribir
// hace que la lista crezca o se achique, nunca que salte. `maxHeight` es lo
// que la ventana tiene que dejarle.
//
// Scroll: la lista muestra Launcher.visibleRows filas a partir de
// Launcher.offset (en filas). Un resorte lleva ese destino a píxeles y las
// filas se reciclan: hay una más que las visibles, y cada ranura muestra el
// resultado cuyo índice le toca (índice ≡ ranura, módulo ranuras), así que
// al correr una fila solo cambia de contenido la que ya salió por arriba y
// vuelve a entrar por abajo, fuera de la vista. La ruedita y el touchpad
// mueven el destino; las flechas corren la lista lo justo para que la
// selección quede visible.
Item {
    id: root

    // Alto de la fila del campo: el de la pastilla en reposo.
    property real fieldHeight: Theme.hitTarget
    // Radio del vidrio que lo contiene; las filas van concéntricas.
    property real radius: Theme.radius.xl
    readonly property int pad: Theme.space.sm
    readonly property int rowHeight: Theme.hitTarget + Theme.space.sm
    readonly property real rowRadius: Theme.innerRadius(radius, pad)
    readonly property int iconSize: Theme.space.xl
    // Donde arranca el texto de una fila (después de la columna del ícono):
    // el campo se alinea a eso, y de paso queda con aire respecto del radio.
    readonly property int textX: pad * 2 + iconSize + pad
    readonly property int slots: Launcher.visibleRows + 1
    readonly property real maxHeight: fieldHeight + Launcher.visibleRows * rowHeight + pad

    readonly property int rows: Launcher.results.length
    readonly property int shownRows: Math.min(rows, Launcher.visibleRows)
    readonly property bool animating: listH.running || selY.running || selFade.running || scroll.running || rowsAnimating
    property bool rowsAnimating: false

    implicitHeight: fieldHeight + Math.max(0, listH.value)

    // Al abrirse en esta pastilla el campo toma el teclado (el menú de
    // apagado, en la misma ventana, lo pide igual cuando le toca).
    onEnabledChanged: {
        if (enabled)
            field.forceActiveFocus();
    }

    Spring {
        id: listH
        objectName: "launcher.lista"
        token: Motion.smooth
        to: root.rows > 0 ? root.shownRows * root.rowHeight + root.pad : 0
    }
    // Desplazamiento de la lista, en píxeles.
    Spring {
        id: scroll
        objectName: "launcher.scroll"
        token: Motion.snappy
        to: Launcher.offset * root.rowHeight
    }
    // La selección viaja entre filas (en el espacio de la lista, sin
    // descontar el scroll: eso se hace al dibujar, así van sincronizados).
    Spring {
        id: selY
        objectName: "launcher.seleccion"
        token: Motion.snappy
        to: Launcher.selected * root.rowHeight
    }
    Spring {
        id: selFade
        token: Motion.snappy
        to: root.rows > 0 ? 1 : 0
        fade: true
    }

    // La ruedita y el touchpad sobre el panel scrollean la lista. (La
    // ruedita de volumen de la ventana está apagada mientras el launcher
    // tiene el teclado.)
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (event.pixelDelta.y !== 0)
                Launcher.scrollBy(-event.pixelDelta.y / root.rowHeight);
            else
                Launcher.wheel(event.angleDelta.y / 120);
        }
    }

    // Campo de búsqueda. El texto va a Launcher.query y vuelve de ahí (el
    // IPC también lo escribe).
    Item {
        id: fieldRow

        width: parent.width
        height: root.fieldHeight

        TextInput {
            id: field

            x: root.textX
            width: parent.width - x - root.textX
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
                if (Launcher.query !== text)
                    Launcher.query = text;
            }
            Connections {
                target: Launcher

                function onQueryChanged() {
                    if (field.text !== Launcher.query)
                        field.text = Launcher.query;
                }
            }

            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Down:
                case Qt.Key_Tab:
                    Launcher.down();
                    break;
                case Qt.Key_Up:
                case Qt.Key_Backtab:
                    Launcher.up();
                    break;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    Launcher.activate(-1);
                    break;
                case Qt.Key_Escape:
                    Launcher.hide();
                    break;
                default:
                    return;
                }
                event.accepted = true;
            }

            Text {
                anchors.fill: parent
                text: I18n.tr("Search for an app")
                font: field.font
                color: Theme.textMuted
                renderType: Theme.textRenderType
                visible: field.text === "" && !field.preeditText
            }
        }
    }

    // La lista, recortada a las filas visibles: lo que scrollea desaparece
    // bajo el campo o por abajo, y el pad de abajo queda vacío (ninguna
    // fila asoma a medias).
    Item {
        id: list

        y: root.fieldHeight
        width: parent.width
        height: Math.max(0, listH.value - root.pad)
        clip: true

        // La fila elegida: hover + press apilados, igual que un Pressable
        // apretado.
        Item {
            readonly property real raw: selY.value - scroll.value

            x: root.pad
            y: selY.running || scroll.running ? raw : Math.round(raw)
            width: parent.width - root.pad * 2
            height: root.rowHeight
            opacity: selFade.value

            Rectangle {
                anchors.fill: parent
                radius: root.rowRadius
                color: Theme.hoverTint
            }
            Rectangle {
                anchors.fill: parent
                radius: root.rowRadius
                color: Theme.pressTint
            }
        }

        // Primera fila que toca dibujar. Acotada a la lista, así el rebote
        // del resorte en los extremos no le cambia el contenido a ninguna
        // ranura.
        readonly property int base: Math.max(0, Math.min(Math.floor(scroll.value / root.rowHeight), root.rows - Launcher.visibleRows))

        Repeater {
            model: root.slots

            LauncherRow {
                id: row

                required property int modelData
                // El resultado de esta ranura: el primer índice >= base que
                // cae en ella.
                readonly property int at: list.base + (((row.modelData - list.base) % root.slots) + root.slots) % root.slots

                index: row.at
                app: Launcher.results[row.at] ?? null
                selected: Launcher.selected === row.at
                radius: root.rowRadius
                pad: root.pad
                iconSize: root.iconSize
                x: root.pad
                y: row.at * root.rowHeight - scroll.value
                width: root.width - root.pad * 2
                height: root.rowHeight
                onPicked: i => Launcher.activate(i)
                onAnimatingChanged: root._pollRows()
            }
        }
    }

    function _pollRows() {
        let any = false;
        for (const child of list.children)
            if (child.animating === true)
                any = true;
        rowsAnimating = any;
    }
}
