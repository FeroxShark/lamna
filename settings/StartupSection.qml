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
            text: Services.Autostart.lastError
            visible: text !== ""
            font: Theme.type.caption
            color: Theme.critical
            renderType: Theme.textRenderType
            wrapMode: Text.Wrap
        }

        Grupo {
            title: I18n.tr("Applications")
            entries: Services.Autostart.apps
        }
        Grupo {
            title: I18n.tr("System")
            entries: Services.Autostart.system
        }
    }

    component Grupo: Card {
        id: group

        property var entries: []
        readonly property int on: entries.filter(e => e.kind === "unit" ? Services.Autostart.enabled(e.unit) : e.kind === "hyprland" || e.starts).length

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

    component Entrada: ListRow {
        id: row

        property var entry: null
        readonly property string kind: entry?.kind ?? ""
        readonly property string unit: entry?.unit ?? ""
        readonly property bool switchable: kind === "unit" && !(entry?.protected ?? true)

        width: column.width
        name: entry?.name ?? ""
        icon: entry?.icon ?? ""
        symbol: entry?.simbolo ?? ""
        running: entry?.active ?? false
        detail: {
            // Una app con unit que además arranca desde hyprland.lua o XDG
            // (inicio.py, `tambien`): apagar la unit no la saca de ahí.
            if (kind === "unit")
                return [entry?.detail ?? "", unit, ...(entry?.tambien ?? []).map(w => I18n.tr("also in {where}", { where: w }))].filter(t => t !== "").join(" · ");
            if (kind === "hyprland")
                return `hyprland.lua · ${entry?.command ?? ""}`; // i18n: no
            return [entry?.detail ?? "", `autostart · ${entry?.file ?? ""}`].filter(t => t !== "").join(" · "); // i18n: no
        }
        status: {
            if (kind === "unit")
                return entry?.protected ? I18n.tr("Always") : "";
            if (kind === "xdg" && !entry?.starts)
                return I18n.tr("Doesn't start");
            return I18n.tr("Read only");
        }
        interactive: switchable
        onActivated: Services.Autostart.setEnabled(row.unit, !Services.Autostart.enabled(row.unit))

        Toggle {
            objectName: `inicio.${row.unit}`
            visible: row.switchable
            checked: Services.Autostart.pending[row.unit] ?? (row.entry?.enabled ?? false)
            onToggled: on => Services.Autostart.setEnabled(row.unit, on)
        }
    }
}
