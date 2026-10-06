import QtQuick
import qs.motion
import qs.theme

// La vista del launcher: campo de búsqueda arriba (a la altura de la
// pastilla, que es lo que se transforma) y la lista de resultados abajo. No
// tiene vidrio propio: lo dibuja la pastilla de la maqueta A, que crece
// hasta el tamaño de esto. Vive adentro de un item recortado al vidrio, así
// que el vidrio lo va descubriendo.
//
// El alto sigue a la cantidad de resultados con un resorte: escribir hace
// que la lista crezca o se achique, nunca que salte. `maxHeight` es lo que
// la ventana tiene que dejarle.
Item {
    id: root

    // Alto de la fila del campo: el de la pastilla en reposo.
    property real fieldHeight: Theme.hitTarget
    // Radio del vidrio que lo contiene; las filas van concéntricas.
    property real radius: Theme.radius.xl
    readonly property int pad: Theme.space.sm
    readonly property int rowHeight: Theme.hitTarget + Theme.space.sm
    readonly property real rowRadius: Theme.innerRadius(radius, pad)
    readonly property real maxHeight: fieldHeight + Launcher.maxResults * rowHeight + pad

    readonly property int rows: Launcher.results.length
    readonly property bool animating: listH.running || selY.running || selFade.running || rowsAnimating
    property bool rowsAnimating: false

    implicitHeight: fieldHeight + Math.max(0, listH.value)

    Spring {
        id: listH
        objectName: "launcher.lista"
        token: Motion.smooth
        to: root.rows > 0 ? root.rows * root.rowHeight + root.pad : 0
    }
    // La selección viaja entre filas.
    Spring {
        id: selY
        objectName: "launcher.seleccion"
        token: Motion.snappy
        to: root.fieldHeight + Launcher.selected * root.rowHeight
    }
    Spring {
        id: selFade
        token: Motion.snappy
        to: root.rows > 0 ? 1 : 0
        fade: true
    }

    // Campo de búsqueda. El texto va a Launcher.query y vuelve de ahí (el
    // IPC también lo escribe).
    Item {
        id: fieldRow

        width: parent.width
        height: root.fieldHeight

        TextInput {
            id: field

            x: root.pad * 2
            width: parent.width - x - root.pad * 2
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
                text: "Buscar una app"
                font: field.font
                color: Theme.textMuted
                renderType: Theme.textRenderType
                visible: field.text === "" && !field.preeditText
            }
        }
    }

    // La fila elegida: hover + press apilados, igual que un Pressable apretado.
    Item {
        x: root.pad
        y: selY.running ? selY.value : Math.round(selY.value)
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

    Repeater {
        model: Launcher.maxResults

        LauncherRow {
            required property int modelData

            index: modelData
            app: Launcher.results[modelData] ?? null
            selected: Launcher.selected === modelData
            radius: root.rowRadius
            pad: root.pad
            x: root.pad
            y: root.fieldHeight + modelData * root.rowHeight
            width: root.width - root.pad * 2
            height: root.rowHeight
            onPicked: i => Launcher.activate(i)
            onAnimatingChanged: root._pollRows()
        }
    }

    function _pollRows() {
        let any = false;
        for (const child of children)
            if (child.animating === true)
                any = true;
        rowsAnimating = any;
    }
}
