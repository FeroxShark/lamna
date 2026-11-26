import QtQuick
import qs.configuracion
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

    property var disk: ({ id: "", nombre: "", conexion: "", extraible: false, tamano: 0, estado: "ok", detalle: "", particiones: [] })

    readonly property bool removable: disk.extraible
    readonly property int pad: Discos.cardPad
    readonly property int chip: Theme.hitTarget
    readonly property int textX: pad + chip + Theme.space.md
    // Ancho reservado para "931,5 GB de 931,5 GB": los números no corren la barra.
    readonly property int numbersW: Theme.space.xxl * 4

    readonly property string kind: {
        const link = disk.conexion;
        if (removable)
            return link === "USB" || link === "" ? "USB" : I18n.tr("Removable · {link}", { link: link });
        return link === "" ? I18n.tr("Internal") : I18n.tr("Internal · {link}", { link: link });
    }
    readonly property string icon: {
        if (disk.conexion === "Tarjeta") // i18n: no
            return "sd_card";
        return removable ? "usb" : "hard_drive";
    }

    color: removable ? Theme.tile : Theme.card

    // --- Cabecera --------------------------------------------------------------

    Rectangle {
        id: badge

        x: card.pad
        y: card.pad + (Discos.headH - height) / 2
        width: card.chip
        height: card.chip
        radius: height / 2
        color: card.removable ? Theme.accent : Theme.tile

        Simbolo {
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
        height: Discos.headH / 2
        verticalAlignment: Text.AlignVCenter
        text: card.disk.tamano > 0 ? Services.Sistema.bytes(card.disk.tamano) : ""
        font: Theme.type.bodyStrong
        color: Theme.text
        renderType: Theme.textRenderType
    }
    Text {
        x: card.textX
        y: card.pad
        width: size.x - Theme.space.sm - x
        height: Discos.headH / 2
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: card.disk.nombre || I18n.tr("Unnamed disk")
        font: Theme.type.bodyStrong
        color: Theme.text
        renderType: Theme.textRenderType
    }
    Text {
        x: card.textX
        y: card.pad + Discos.headH / 2
        width: card.width - card.pad - x
        height: Discos.headH / 2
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

        readonly property bool dead: card.disk.estado === "no-responde"
        readonly property color tone: dead ? Theme.critical : Theme.warning

        x: card.textX
        y: card.pad + Discos.headH
        width: card.width - card.pad - x
        height: Discos.noteH
        visible: card.disk.estado !== "ok"

        Simbolo {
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
            text: note.dead ? I18n.tr("Not responding: plugged in but unreadable") : I18n.tr("Empty: {detail}", { detail: card.disk.detalle })
            font: Theme.type.label
            color: note.tone
            renderType: Theme.textRenderType
        }
    }

    // --- Particiones -----------------------------------------------------------

    // Por cantidad y no por lista: la fila sigue viva cuando cambia lo
    // ocupado, y la barra llega con su resorte en vez de rearmarse.
    Repeater {
        model: card.disk.particiones.length

        Item {
            id: part

            required property int index
            readonly property var info: card.disk.particiones[index] ?? null
            readonly property bool mounted: info !== null && info.total > 0
            readonly property string where: {
                if (info === null)
                    return "";
                if (info.junto !== "")
                    return I18n.tr("with {what}", { what: info.junto });
                if (info.montaje === "")
                    return I18n.tr("not mounted");
                return info.otros > 0 ? `${info.montaje}  +${info.otros}` : info.montaje;
            }

            x: card.textX
            y: card.pad + Discos.headH + (note.visible ? Discos.noteH : 0) + Discos.partH * index
            width: card.width - card.pad - x
            height: Discos.partH

            Text {
                id: mount

                anchors.right: parent.right
                height: parent.height / 2
                verticalAlignment: Text.AlignVCenter
                text: part.where
                font: Theme.type.label
                color: part.info !== null && part.info.montaje !== "" ? Theme.text : Theme.textDisabled
                renderType: Theme.textRenderType
            }
            Text {
                id: label

                width: Math.min(implicitWidth, mount.x - Theme.space.sm - fs.implicitWidth - Theme.space.sm)
                height: parent.height / 2
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: part.info === null ? "" : (part.info.etiqueta || I18n.tr("No label"))
                font: Theme.type.labelStrong
                color: part.info !== null && part.info.etiqueta !== "" ? Theme.text : Theme.textMuted
                renderType: Theme.textRenderType
            }
            Text {
                id: fs

                x: label.width + Theme.space.sm
                height: parent.height / 2
                verticalAlignment: Text.AlignVCenter
                text: part.info === null ? "" : `${part.info.sistema} · ${part.info.id}`
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }

            // Montada: lo ocupado.
            UsageBar {
                y: parent.height / 2 + (parent.height / 2 - height) / 2
                width: parent.width - card.numbersW
                level: part.mounted ? part.info.usado / part.info.total : 0
                visible: part.mounted
            }
            Text {
                anchors.right: parent.right
                y: parent.height / 2
                width: card.numbersW
                height: parent.height / 2
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                text: part.mounted ? I18n.tr("{used} of {total}", { used: Services.Sistema.bytes(part.info.usado), total: Services.Sistema.bytes(part.info.total) }) : ""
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
                text: part.info === null ? "" : Services.Sistema.bytes(part.info.tamano)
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
