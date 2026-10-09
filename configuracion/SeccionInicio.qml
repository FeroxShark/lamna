pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.services as Services

// "Apps de inicio": las units de usuario que arrancan con la sesión (con su
// interruptor: systemctl --user enable|disable), y de solo lectura lo que
// arranca Hyprland y el autostart de XDG. Las filas son por índice (el
// Repeater solo se rehace si cambia cuántas hay): releer la lista
// actualiza los textos, no crea filas.
Flickable {
    id: root

    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column

        width: root.width

        Text {
            width: parent.width
            text: Services.Inicio.lastError
            visible: text !== ""
            bottomPadding: Theme.space.sm
            font: Theme.type.caption
            color: Theme.critical
            renderType: Theme.textRenderType
            wrapMode: Text.Wrap
        }

        Encabezado {
            text: "Con la sesión gráfica"
        }
        Repeater {
            model: Services.Inicio.sessionUnits.length

            UnitRow {
                required property int index
                unit: Services.Inicio.sessionUnits[index] ?? null
            }
        }

        Encabezado {
            text: "Con el usuario"
            visible: Services.Inicio.userUnits.length > 0
        }
        Repeater {
            model: Services.Inicio.userUnits.length

            UnitRow {
                required property int index
                unit: Services.Inicio.userUnits[index] ?? null
            }
        }

        Encabezado {
            text: "Al arrancar Hyprland (hyprland.lua)"
            visible: Services.Inicio.hyprland.length > 0
        }
        Repeater {
            model: Services.Inicio.hyprland.length

            Fila {
                required property int index
                readonly property var entry: Services.Inicio.hyprland[index] ?? null

                width: column.width
                name: entry?.nombre ?? ""
                detail: entry?.comando ?? ""
                status: "Solo lectura"
            }
        }

        Encabezado {
            text: "Autostart de XDG"
            visible: Services.Inicio.xdg.length > 0
        }
        Repeater {
            model: Services.Inicio.xdg.length

            Fila {
                required property int index
                readonly property var entry: Services.Inicio.xdg[index] ?? null

                width: column.width
                name: entry?.nombre ?? ""
                detail: [entry?.detalle ?? "", entry?.archivo ?? ""].filter(t => t !== "").join(" · ")
                status: entry?.arranca ? "Arranca" : "No arranca"
            }
        }
    }

    component Encabezado: Text {
        width: column.width
        topPadding: Theme.space.lg
        bottomPadding: Theme.space.xs
        font: Theme.type.label
        color: Theme.textMuted
        renderType: Theme.textRenderType
    }

    component UnitRow: Fila {
        id: row

        property var unit: null
        readonly property string id_: unit?.unit ?? ""

        width: column.width
        name: unit?.nombre ?? ""
        detail: [unit?.detalle ?? "", id_, unit?.activa ? "corriendo" : ""].filter(t => t !== "").join(" · ")
        status: unit?.protegida ? "Siempre" : ""

        Interruptor {
            objectName: `inicio.${row.id_}`
            visible: !(row.unit?.protegida ?? true)
            checked: Services.Inicio.pending[row.id_] ?? (row.unit?.habilitada ?? false)
            onToggled: on => Services.Inicio.setEnabled(row.id_, on)
        }
    }
}
