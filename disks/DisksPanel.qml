import QtQuick
import qs.settings
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// The contents of the Disks window: two columns of the same width, "This PC"
// and "Server" (this one only if one is configured), each with its title, a
// status line and its disks (DiskList). The button at the top right rereads
// what is there.
//
// Fixed width (`Disks.colW` per column); the window sets the lists' height
// when it opens (`listH`).
Item {
    id: root

    property real radius: Theme.radius.lg
    property real listH: Disks.listMin
    // The window is in view: what changes is animated.
    property bool animated: false

    readonly property int pad: Disks.pad
    readonly property real cardRadius: Theme.innerRadius(radius, pad)
    readonly property var local: Services.Disks.local
    readonly property var remote: Services.Disks.remote

    width: Services.Disks.hasRemote ? Disks.colW * 2 + Disks.gap : Disks.colW
    height: Disks.titleH + Theme.space.sm + listH

    // --- Esta PC ---------------------------------------------------------------

    Item {
        id: here

        width: Disks.colW
        height: parent.height

        Text {
            id: hereTitle

            height: Disks.titleH
            verticalAlignment: Text.AlignVCenter
            text: I18n.tr("This PC")
            font: Theme.type.title
            color: Theme.text
            renderType: Theme.textRenderType
        }
        Notice {
            anchors.right: parent.right
            // Without the server column, the reread button sits here.
            anchors.rightMargin: Services.Disks.hasRemote ? 0 : Theme.hitTarget + Theme.space.sm
            height: Disks.titleH
            font: Theme.type.caption
            message: {
                if (root.local.length === 0)
                    return "";
                const usb = Services.Disks.usb(root.local);
                const disks = I18n.trn("{n} disk", "{n} disks", root.local.length);
                if (usb <= 0)
                    return disks;
                return disks + " · " + I18n.trn("{n} removable drive", "{n} removable drives", usb);
            }
        }

        DiskList {
            objectName: "disks.local"
            y: Disks.titleH + Theme.space.sm
            width: parent.width
            height: root.listH
            cardRadius: root.cardRadius
            animated: root.animated
            disks: root.local
        }
        Notice {
            x: Theme.space.sm
            y: Disks.titleH + Theme.space.sm
            width: parent.width - x
            height: Disks.titleH
            message: {
                if (Services.Disks.localError !== "")
                    return I18n.tr("Could not read the disks: {error}", { error: Services.Disks.errorText(Services.Disks.localError, Services.Disks.localCause) });
                return Services.Disks.localLoaded && root.local.length === 0 ? I18n.tr("No disks") : "";
            }
        }
    }

    // --- Servidor --------------------------------------------------------------

    Item {
        id: there

        x: Disks.colW + Disks.gap
        width: Disks.colW
        height: parent.height
        visible: Services.Disks.hasRemote

        Text {
            height: Disks.titleH
            verticalAlignment: Text.AlignVCenter
            text: I18n.tr("Server")
            font: Theme.type.title
            color: Theme.text
            renderType: Theme.textRenderType
        }
        Notice {
            anchors.right: parent.right
            anchors.rightMargin: Theme.hitTarget + Theme.space.sm
            height: Disks.titleH
            font: Theme.type.caption
            message: {
                if (Services.Disks.remoteLoading)
                    return I18n.tr("Checking…");
                // If it did not answer, the line below says so.
                if (Services.Disks.remoteError !== "")
                    return "";
                return Services.Disks.remoteAt > 0 ? I18n.tr("Read at {time}", { time: Qt.formatTime(new Date(Services.Disks.remoteAt), "HH:mm") }) : "";
            }
        }
        DiskList {
            objectName: "disks.server"
            y: Disks.titleH + Theme.space.sm
            width: parent.width
            height: root.listH
            cardRadius: root.cardRadius
            animated: root.animated
            disks: root.remote
        }
        // One line if it did not answer: the rest of the window stays the same.
        Notice {
            x: Theme.space.sm
            y: Disks.titleH + Theme.space.sm
            width: parent.width - x
            height: Disks.titleH
            message: {
                if (Services.Disks.remoteError !== "")
                    return I18n.tr("Could not read the server: {error}", { error: Services.Disks.errorText(Services.Disks.remoteError, Services.Disks.remoteCause) });
                return Services.Disks.remoteLoaded && root.remote.length === 0 ? I18n.tr("The server has no disks") : "";
            }
        }
    }

    // Rereads this PC and the server.
    Pressable {
        id: reload

        objectName: "disks.refresh"
        anchors.right: parent.right
        y: (Disks.titleH - height) / 2
        width: Theme.hitTarget
        height: Theme.hitTarget
        radius: Theme.hitTarget / 2
        onClicked: Services.Disks.refresh()

        SymbolIcon {
            anchors.centerIn: parent
            name: "refresh"
            size: Theme.space.lg + Theme.space.xs
            color: Theme.textMuted
        }
    }

    // A status line. When the message changes, the old one leaves with a fade
    // and only then the new one comes in: never an abrupt change.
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

        // Invisible and still (or with the window closed): nothing to wait for.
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
            // When it comes to rest, not when it arrives: a message that changes
            // twice in the same instant stops the spring without it having moved.
            // After this notice, the change starts it again.
            onRunningChanged: {
                if (!running)
                    Qt.callLater(notice.swap);
            }
        }
    }
}
