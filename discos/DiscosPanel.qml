import QtQuick
import qs.configuracion
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// El contenido de la ventana Discos: dos columnas del mismo ancho, "Esta PC"
// y "Servidor" (esta solo si hay uno configurado), cada una con su título, un
// renglón de estado y sus discos (DiskList). El botón de arriba a la derecha
// relee lo que haya.
//
// Ancho fijo (`Discos.colW` por columna); el alto de las listas lo fija la
// ventana al abrirse (`listH`).
Item {
    id: root

    property real radius: Theme.radius.lg
    property real listH: Discos.listMin
    // La ventana está a la vista: lo que cambia se anima.
    property bool animated: false

    readonly property int pad: Discos.pad
    readonly property real cardRadius: Theme.innerRadius(radius, pad)
    readonly property var local: Services.Discos.local
    readonly property var remote: Services.Discos.remote

    width: Services.Discos.hasRemote ? Discos.colW * 2 + Discos.gap : Discos.colW
    height: Discos.titleH + Theme.space.sm + listH

    // --- Esta PC ---------------------------------------------------------------

    Item {
        id: here

        width: Discos.colW
        height: parent.height

        Text {
            id: hereTitle

            height: Discos.titleH
            verticalAlignment: Text.AlignVCenter
            text: I18n.tr("This PC")
            font: Theme.type.title
            color: Theme.text
            renderType: Theme.textRenderType
        }
        Notice {
            anchors.right: parent.right
            // Sin la columna del servidor, el botón de releer queda acá.
            anchors.rightMargin: Services.Discos.hasRemote ? 0 : Theme.hitTarget + Theme.space.sm
            height: Discos.titleH
            font: Theme.type.caption
            message: {
                if (root.local.length === 0)
                    return "";
                const usb = Services.Discos.usb(root.local);
                const disks = I18n.trn("{n} disk", "{n} disks", root.local.length);
                if (usb <= 0)
                    return disks;
                return disks + " · " + I18n.trn("{n} removable drive", "{n} removable drives", usb);
            }
        }

        DiskList {
            objectName: "discos.local"
            y: Discos.titleH + Theme.space.sm
            width: parent.width
            height: root.listH
            cardRadius: root.cardRadius
            animated: root.animated
            disks: root.local
        }
        Notice {
            x: Theme.space.sm
            y: Discos.titleH + Theme.space.sm
            width: parent.width - x
            height: Discos.titleH
            message: {
                if (Services.Discos.localError !== "")
                    return I18n.tr("Could not read the disks: {error}", { error: Services.Discos.localError });
                return Services.Discos.localLoaded && root.local.length === 0 ? I18n.tr("No disks") : "";
            }
        }
    }

    // --- Servidor --------------------------------------------------------------

    Item {
        id: there

        x: Discos.colW + Discos.gap
        width: Discos.colW
        height: parent.height
        visible: Services.Discos.hasRemote

        Text {
            height: Discos.titleH
            verticalAlignment: Text.AlignVCenter
            text: I18n.tr("Server")
            font: Theme.type.title
            color: Theme.text
            renderType: Theme.textRenderType
        }
        Notice {
            anchors.right: parent.right
            anchors.rightMargin: Theme.hitTarget + Theme.space.sm
            height: Discos.titleH
            font: Theme.type.caption
            message: {
                if (Services.Discos.remoteLoading)
                    return I18n.tr("Checking…");
                // Si no contestó, lo dice el renglón de abajo.
                if (Services.Discos.remoteError !== "")
                    return "";
                return Services.Discos.remoteAt > 0 ? I18n.tr("Read at {time}", { time: Qt.formatTime(new Date(Services.Discos.remoteAt), "HH:mm") }) : "";
            }
        }
        DiskList {
            objectName: "discos.servidor"
            y: Discos.titleH + Theme.space.sm
            width: parent.width
            height: root.listH
            cardRadius: root.cardRadius
            animated: root.animated
            disks: root.remote
        }
        // Una línea si no contestó: el resto de la ventana sigue igual.
        Notice {
            x: Theme.space.sm
            y: Discos.titleH + Theme.space.sm
            width: parent.width - x
            height: Discos.titleH
            message: {
                if (Services.Discos.remoteError !== "")
                    return I18n.tr("Could not read the server: {error}", { error: Services.Discos.remoteError });
                return Services.Discos.remoteLoaded && root.remote.length === 0 ? I18n.tr("The server has no disks") : "";
            }
        }
    }

    // Relee esta PC y el servidor.
    Pressable {
        id: reload

        objectName: "discos.refrescar"
        anchors.right: parent.right
        y: (Discos.titleH - height) / 2
        width: Theme.hitTarget
        height: Theme.hitTarget
        radius: Theme.hitTarget / 2
        onClicked: Services.Discos.refresh()

        Simbolo {
            anchors.centerIn: parent
            name: "refresh"
            size: Theme.space.lg + Theme.space.xs
            color: Theme.textMuted
        }
    }

    // Un renglón de estado. Cuando el mensaje cambia, el viejo se va con un
    // fade y recién ahí entra el nuevo: nunca un cambio seco.
    component Notice: Text {
        id: notice

        property string message: ""
        property string shown: ""

        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: shown
        font: Theme.type.body
        color: Theme.textMuted
        renderType: Theme.textRenderType
        opacity: fade.value
        visible: opacity > 0

        // Invisible y quieto (o con la ventana cerrada): no hay nada que esperar.
        function swap() {
            if (shown !== message && (!root.animated || (!fade.running && fade.value <= 0)))
                shown = message;
        }

        onMessageChanged: swap()
        Component.onCompleted: shown = message

        Spring {
            id: fade

            readonly property bool on: notice.shown !== "" && notice.shown === notice.message

            token: on ? Motion.snappy : Motion.snappyExit
            to: on ? 1 : 0
            fade: true
            // Al quedarse quieto, no al llegar: un mensaje que cambia dos
            // veces en el mismo instante frena el resorte sin haberse movido.
            // Después de este aviso, que el cambio lo vuelve a arrancar.
            onRunningChanged: {
                if (!running)
                    Qt.callLater(notice.swap);
            }
        }
    }
}
