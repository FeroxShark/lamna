import QtQuick
import qs.settings
import qs.i18n
import qs.motion
import qs.theme
import qs.services as Services

// Un disco: la cabecera (qué es, cómo está conectado, cuánto mide) y un
// renglón doble por cada partición con formato: la etiqueta y dónde está
// montada, y abajo lo ocupado (barra y números) o, sin montar, el tamaño.
//
// Un extraíble (pendrive, disco USB, tarjeta) lleva el ícono sobre el acento
// y la tarjeta más clara: es lo que Ferox viene a buscar. Uno que no
// responde o está vacío se muestra igual, con su aviso.
//
// `disk` es un disco de Services.Discos. El alto lo calcula Discos.cardHeight.
Rectangle {
    id: card

    property var disk: ({ id: "", name: "", connection: "", removable: false, size: 0, state: "ok", detail: "", partitions: [] })

    readonly property bool removable: disk.removable
    readonly property int pad: Disks.cardPad
    readonly property int chip: Theme.hitTarget
    readonly property int textX: pad + chip + Theme.space.md
    // Ancho reservado para "931,5 GB de 931,5 GB": los números no corren la barra.
    readonly property int numbersW: Theme.space.xxl * 4

    readonly property string kind: {
        const link = disk.connection;
        if (removable)
            return link === "USB" || link === "" ? "USB" : I18n.tr("Removable · {link}", { link: link });
        return link === "" ? I18n.tr("Internal") : I18n.tr("Internal · {link}", { link: link });
    }
    readonly property string icon: {
        if (disk.connection === "Card") // i18n: no
            return "sd_card";
        return removable ? "usb" : "hard_drive";
    }

    color: removable ? Theme.tile : Theme.card

    // --- Cabecera --------------------------------------------------------------

    Rectangle {
        id: badge

        x: card.pad
        y: card.pad + (Disks.headH - height) / 2
        width: card.chip
        height: card.chip
        radius: height / 2
        color: card.removable ? Theme.accent : Theme.tile

        SymbolIcon {
            anchors.centerIn: parent
            name: card.icon
            size: Theme.space.lg + Theme.space.xs
            filled: card.removable
            color: card.removable ? Theme.accentText : Theme.textMuted
        }
    }

    Text {
        id: size

        anchors.right: parent.right
        anchors.rightMargin: card.pad
        y: card.pad
        height: Disks.headH / 2
        verticalAlignment: Text.AlignVCenter
        text: card.disk.size > 0 ? Services.System.bytes(card.disk.size) : ""
        font: Theme.type.bodyStrong
        color: Theme.text
        renderType: Theme.textRenderType
    }
    Text {
        x: card.textX
        y: card.pad
        width: size.x - Theme.space.sm - x
        height: Disks.headH / 2
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: card.disk.name || I18n.tr("Unnamed disk")
        font: Theme.type.bodyStrong
        color: Theme.text
        renderType: Theme.textRenderType
    }
    Text {
        x: card.textX
        y: card.pad + Disks.headH / 2
        width: card.width - card.pad - x
        height: Disks.headH / 2
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: `${card.kind} · ${card.disk.id}`
        font: Theme.type.caption
        color: Theme.textMuted
        renderType: Theme.textRenderType
    }

    // --- Aviso: no responde o está vacío ---------------------------------------

    Item {
        id: note

        readonly property bool dead: card.disk.state === "unresponsive"
        readonly property color tone: dead ? Theme.critical : Theme.warning

        x: card.textX
        y: card.pad + Disks.headH
        width: card.width - card.pad - x
        height: Disks.noteH
        visible: card.disk.state !== "ok"

        SymbolIcon {
            id: noteIcon
            anchors.verticalCenter: parent.verticalCenter
            name: note.dead ? "error" : "warning"
            size: Theme.space.lg
            color: note.tone
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            x: noteIcon.width + Theme.space.xs
            width: parent.width - x
            elide: Text.ElideRight
            text: note.dead ? I18n.tr("Not responding: plugged in but unreadable") : I18n.tr("Empty: {detail}", { detail: card.disk.detail })
            font: Theme.type.label
            color: note.tone
            renderType: Theme.textRenderType
        }
    }

    // --- Particiones -----------------------------------------------------------

    // Por cantidad y no por lista: la fila sigue viva cuando cambia lo
    // ocupado, y la barra llega con su resorte en vez de rearmarse.
    Repeater {
        model: card.disk.partitions.length

        Item {
            id: part

            required property int index
            readonly property var info: card.disk.partitions[index] ?? null
            readonly property bool mounted: info !== null && info.total > 0
            readonly property string where: {
                if (info === null)
                    return "";
                if (info.shared !== "")
                    return I18n.tr("with {what}", { what: info.shared });
                if (info.mount === "")
                    return I18n.tr("not mounted");
                return info.others > 0 ? `${info.mount}  +${info.others}` : info.mount;
            }

            x: card.textX
            y: card.pad + Disks.headH + (note.visible ? Disks.noteH : 0) + Disks.partH * index
            width: card.width - card.pad - x
            height: Disks.partH

            Text {
                id: mount

                anchors.right: parent.right
                height: parent.height / 2
                verticalAlignment: Text.AlignVCenter
                text: part.where
                font: Theme.type.label
                color: part.info !== null && part.info.mount !== "" ? Theme.text : Theme.textDisabled
                renderType: Theme.textRenderType
            }
            Text {
                id: label

                width: Math.min(implicitWidth, mount.x - Theme.space.sm - fs.implicitWidth - Theme.space.sm)
                height: parent.height / 2
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: part.info === null ? "" : (part.info.label || I18n.tr("No label"))
                font: Theme.type.labelStrong
                color: part.info !== null && part.info.label !== "" ? Theme.text : Theme.textMuted
                renderType: Theme.textRenderType
            }
            Text {
                id: fs

                x: label.width + Theme.space.sm
                height: parent.height / 2
                verticalAlignment: Text.AlignVCenter
                text: part.info === null ? "" : `${part.info.filesystem} · ${part.info.id}`
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }

            // Montada: lo ocupado.
            UsageBar {
                y: parent.height / 2 + (parent.height / 2 - height) / 2
                width: parent.width - card.numbersW
                level: part.mounted ? part.info.used / part.info.total : 0
                visible: part.mounted
            }
            Text {
                anchors.right: parent.right
                y: parent.height / 2
                width: card.numbersW
                height: parent.height / 2
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                text: part.mounted ? I18n.tr("{used} of {total}", { used: Services.System.bytes(part.info.used), total: Services.System.bytes(part.info.total) }) : ""
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                visible: part.mounted
            }
            // Sin montar (o intercambio, o parte del volumen de otra): el tamaño.
            Text {
                y: parent.height / 2
                height: parent.height / 2
                verticalAlignment: Text.AlignVCenter
                text: part.info === null ? "" : Services.System.bytes(part.info.size)
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                visible: !part.mounted
            }
        }
    }

    // El riel y lo ocupado con el acento (Theme.warning pasando el 90 %),
    // igual que las barras de Configuración › Sistema. Se llena con `smooth`.
    component UsageBar: Item {
        id: bar

        property real level: 0

        height: Theme.space.xs + Theme.space.xs / 2

        Spring {
            id: fillTo
            token: Motion.smooth
            to: bar.level
        }

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Theme.track
        }
        Rectangle {
            width: Math.max(height, parent.width * Math.max(0, Math.min(1, fillTo.value)))
            height: parent.height
            radius: height / 2
            color: bar.level > 0.9 ? Theme.warning : Theme.accent
            visible: fillTo.value > 0
        }
    }
}
