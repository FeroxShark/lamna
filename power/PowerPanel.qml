import QtQuick
import qs.motion
import qs.theme

// La vista del menú de apagado: tres filas (apagar, reiniciar, cerrar
// sesión). No tiene vidrio propio: lo dibuja la pastilla de la maqueta A,
// que crece hasta el tamaño de esto, y vive adentro de un item recortado al
// vidrio, así que el vidrio lo va descubriendo. Las filas están instanciadas
// de antemano: abrir es mover resortes.
//
// Teclado (mientras la ventana tiene el foco exclusivo): flechas y Tab
// mueven la selección con vuelta al principio, Enter ejecuta, Esc cierra.
// Click en una fila ejecuta. La selección viaja entre filas con un resorte.
Item {
    id: panel

    // Radio del vidrio que lo contiene; las filas van concéntricas.
    property real radius: Theme.radius.xl
    readonly property int pad: Theme.space.sm
    readonly property int rowHeight: Theme.hitTarget + Theme.space.sm
    readonly property real rowRadius: Theme.innerRadius(radius, pad)
    readonly property int iconSize: Theme.space.xl
    readonly property real maxHeight: pad * 2 + Power.count * rowHeight
    readonly property bool animating: selY.running

    implicitHeight: maxHeight
    focus: true

    // Al abrirse en esta pastilla toma el teclado (el launcher, en la misma
    // ventana, lo pide igual cuando le toca).
    onEnabledChanged: {
        if (enabled)
            forceActiveFocus();
    }

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Down:
        case Qt.Key_Tab:
            Power.down();
            break;
        case Qt.Key_Up:
        case Qt.Key_Backtab:
            Power.up();
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            Power.activate(-1);
            break;
        case Qt.Key_Escape:
            Power.hide();
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    // La selección viaja entre filas.
    Spring {
        id: selY
        objectName: "power.seleccion"
        token: Motion.snappy
        to: panel.pad + Power.selected * panel.rowHeight
    }

    // La fila elegida: hover + press apilados, igual que un Pressable
    // apretado.
    Item {
        x: panel.pad
        y: selY.running ? selY.value : Math.round(selY.value)
        width: parent.width - panel.pad * 2
        height: panel.rowHeight

        Rectangle {
            anchors.fill: parent
            radius: panel.rowRadius
            color: Theme.hoverTint
        }
        Rectangle {
            anchors.fill: parent
            radius: panel.rowRadius
            color: Theme.pressTint
        }
    }

    Repeater {
        model: Power.options

        PowerRow {
            id: row

            required property var modelData

            label: row.modelData.label
            icon: row.modelData.icon
            radius: panel.rowRadius
            pad: panel.pad
            iconSize: panel.iconSize
            x: panel.pad
            y: panel.pad + row.index * panel.rowHeight
            width: panel.width - panel.pad * 2
            height: panel.rowHeight
            onPicked: i => Power.activate(i)
        }
    }
}
