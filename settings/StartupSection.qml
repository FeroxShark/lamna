pragma ComponentBehavior: Bound
import QtQuick
import qs.i18n
import qs.theme
import qs.services as Services

// "Startup apps", in two cards as Ferox sees them (Services.Autostart):
// Applications (Spotify, Vesktop, Handy…) and System (the shell, widgets, audio,
// daemons). Each row with the app icon (or a symbol).
//
// User units carry their toggle (systemctl --user enable|disable, without
// --now: turned off it won't start next session, but what runs keeps running)
// and the whole row is the click area. What comes from hyprland.lua and XDG
// autostart is read only: it says where it comes from. Rows are by index (the
// Repeater only rebuilds if the count changes): rereading the list updates the
// texts, it doesn't create rows.
Flickable {
    id: root

    // Names autostart.py makes up (the cliphist watchers): fixed English texts.
    readonly property var scriptNames: [I18n.mark("Clipboard history"), I18n.mark("Clipboard history (images)"), I18n.mark("Clipboard history (text)")]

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

        EntryGroup {
            title: I18n.tr("Applications")
            entries: Services.Autostart.apps
        }
        EntryGroup {
            title: I18n.tr("System")
            entries: Services.Autostart.system
        }
    }

    component EntryGroup: Card {
        id: group

        property var entries: []
        readonly property int on: entries.filter(e => e.kind === "unit" ? Services.Autostart.enabled(e.unit) : e.kind === "hyprland" || e.starts).length

        width: column.width
        visible: entries.length > 0
        note: I18n.tr("{on} of {total} start", { on: on, total: entries.length })

        Repeater {
            model: group.entries.length

            EntryRow {
                required property int index

                entry: group.entries[index] ?? null
                divider: index > 0
            }
        }
    }

    component EntryRow: ListRow {
        id: row

        property var entry: null
        readonly property string kind: entry?.kind ?? ""
        readonly property string unit: entry?.unit ?? ""
        readonly property bool switchable: kind === "unit" && !(entry?.protected ?? true)

        width: column.width
        name: root.scriptNames.includes(entry?.name) ? I18n.tr(entry.name) : (entry?.name ?? "")
        icon: entry?.icon ?? ""
        symbol: entry?.symbol ?? ""
        running: entry?.active ?? false
        detail: {
            // An app with a unit that also starts from hyprland.lua or XDG (autostart.py,
            // its list of extra sources): turning off the unit doesn't remove it from there.
            if (kind === "unit")
                return [entry?.detail ?? "", unit, ...(entry?.also ?? []).map(w => I18n.tr("also in {where}", { where: w }))].filter(t => t !== "").join(" · ");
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
            objectName: `startup.${row.unit}`
            visible: row.switchable
            checked: Services.Autostart.pending[row.unit] ?? (row.entry?.enabled ?? false)
            onToggled: on => Services.Autostart.setEnabled(row.unit, on)
        }
    }
}
