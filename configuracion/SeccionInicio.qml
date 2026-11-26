pragma ComponentBehavior: Bound
import QtQuick
import qs.i18n
import qs.theme
import qs.services as Services

// "Apps de inicio", en dos tarjetas como las ve Ferox (Services.Inicio):
// Aplicaciones (Spotify, Vesktop, Handy…) y Sistema (el shell, widgets,
// audio, daemons). Cada fila con el ícono de la app (o un símbolo).
//
// Las units de usuario llevan su interruptor (systemctl --user enable|
// disable, sin --now: apagada no arranca la próxima sesión, pero lo que
// corre sigue corriendo) y toda la fila es la zona de click. Lo de
// hyprland.lua y el autostart de XDG es de solo lectura: dice de dónde
// sale. Las filas son por índice (el Repeater solo se rehace si cambia
// cuántas hay): releer la lista actualiza los textos, no crea filas.
Flickable {
    id: root

    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column

        width: root.width
        spacing: Theme.space.xl

        Text {
            width: parent.width
            text: Services.Inicio.lastError
            visible: text !== ""
            font: Theme.type.caption
            color: Theme.critical
            renderType: Theme.textRenderType
            wrapMode: Text.Wrap
        }

        Grupo {
            title: I18n.tr("Applications")
            entries: Services.Inicio.apps
        }
        Grupo {
            title: I18n.tr("System")
            entries: Services.Inicio.sistema
        }
    }

    component Grupo: Tarjeta {
        id: group

        property var entries: []
        readonly property int on: entries.filter(e => e.tipo === "unit" ? Services.Inicio.enabled(e.unit) : e.tipo === "hyprland" || e.arranca).length

        width: column.width
        visible: entries.length > 0
        note: I18n.tr("{on} of {total} start", { on: on, total: entries.length })

        Repeater {
            model: group.entries.length

            Entrada {
                required property int index

                entry: group.entries[index] ?? null
                divider: index > 0
            }
        }
    }

    component Entrada: Fila {
        id: row

        property var entry: null
        readonly property string tipo: entry?.tipo ?? ""
        readonly property string unit: entry?.unit ?? ""
        readonly property bool switchable: tipo === "unit" && !(entry?.protegida ?? true)

        width: column.width
        name: entry?.nombre ?? ""
        icon: entry?.icono ?? ""
        symbol: entry?.simbolo ?? ""
        running: entry?.activa ?? false
        detail: {
            // Una app con unit que además arranca desde hyprland.lua o XDG
            // (inicio.py, `tambien`): apagar la unit no la saca de ahí.
            if (tipo === "unit")
                return [entry?.detalle ?? "", unit, ...(entry?.tambien ?? []).map(w => I18n.tr("also in {where}", { where: w }))].filter(t => t !== "").join(" · ");
            if (tipo === "hyprland")
                return `hyprland.lua · ${entry?.comando ?? ""}`; // i18n: no
            return [entry?.detalle ?? "", `autostart · ${entry?.archivo ?? ""}`].filter(t => t !== "").join(" · "); // i18n: no
        }
        status: {
            if (tipo === "unit")
                return entry?.protegida ? I18n.tr("Always") : "";
            if (tipo === "xdg" && !entry?.arranca)
                return I18n.tr("Doesn't start");
            return I18n.tr("Read only");
        }
        interactive: switchable
        onActivated: Services.Inicio.setEnabled(row.unit, !Services.Inicio.enabled(row.unit))

        Interruptor {
            objectName: `inicio.${row.unit}`
            visible: row.switchable
            checked: Services.Inicio.pending[row.unit] ?? (row.entry?.habilitada ?? false)
            onToggled: on => Services.Inicio.setEnabled(row.unit, on)
        }
    }
}
