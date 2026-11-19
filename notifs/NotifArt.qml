import QtQuick
import Quickshell.Widgets
import qs.motion
import qs.theme

// El logo de una notificación, en la tarjeta (NotifCard) y en el panel
// (NotifEntry), igual en los dos:
//
//   - con imagen (la foto del que escribe, una captura): la imagen recortada
//     con el radio concéntrico y el logo de la app en un círculo chico abajo
//     a la derecha;
//   - sin imagen: el ícono de la app (Notifs._iconOf: app_icon, el .desktop
//     de desktop-entry o el del nombre de la app);
//   - del sistema (notify-send sin app, uwsm, systemd, el propio shell;
//     Notifs._isSystem) o sin ícono que se encuentre: una baldosa de vidrio
//     con el símbolo de su pieza (Notifs.symbolFor: la cámara de la captura,
//     la videocámara de la grabación; la campana si no tiene); la de una app
//     desconocida lleva su inicial. Las críticas, del lado crítico.
//
// Todo entra con un fade `snappy` cuando la imagen termina de cargar
// (asíncrona): nunca un hueco que salta.
//
//     NotifArt { size: 40; radius: 10; image: …; icon: …; system: …; appName: … }
Item {
    id: root

    property int size: Theme.space.xxl + Theme.space.sm
    property real radius: Theme.radius.md
    property string image
    property string icon
    property bool system: false
    property bool critical: false
    property string appName

    // El símbolo de una app del sistema (Notifs.symbolFor): el de su pieza,
    // la campana si no tiene.
    readonly property string systemSymbol: Notifs.symbolFor(appName)
    readonly property bool hasPicture: picture.status === Image.Ready
    readonly property bool hasIcon: !system && appIcon.status === Image.Ready
    // Qué va en grande: la imagen, el ícono o la baldosa.
    readonly property string mode: hasPicture ? "picture" : hasIcon ? "icon" : "tile"
    readonly property color glyphColor: critical ? Theme.critical : Theme.text
    readonly property int badge: Math.round(size * 0.45)
    // Dónde va el círculo: asomando apenas de la esquina.
    readonly property real badgeAt: size - badge + Theme.space.xs / 2

    implicitWidth: size
    implicitHeight: size

    // La imagen de la notificación, recortada.
    ClippingRectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        opacity: pictureFade.value
        visible: opacity > 0

        Image {
            id: picture

            anchors.fill: parent
            source: root.image
            sourceSize.width: root.size
            sourceSize.height: root.size
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
        }
    }
    Spring {
        id: pictureFade
        token: Motion.snappy
        to: root.mode === "picture" ? 1 : 0
        fade: true
    }

    // El ícono de la app, en grande (o en el círculo, con imagen).
    IconImage {
        id: appIcon

        x: Math.round(root.mode === "picture" ? root.badgeAt + (root.badge - width) / 2 : (root.size - width) / 2)
        y: Math.round(root.mode === "picture" ? root.badgeAt + (root.badge - height) / 2 : (root.size - height) / 2)
        z: 2
        implicitSize: root.mode === "picture" ? root.badge - Theme.space.xs : root.size - Theme.space.sm
        source: root.system ? "" : root.icon
        asynchronous: true
        opacity: iconFade.value
        visible: opacity > 0
    }
    Spring {
        id: iconFade
        token: Motion.snappy
        to: root.hasIcon ? 1 : 0
        fade: true
    }

    // La baldosa: sistema, o app sin ícono (su inicial).
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.tile
        border.width: root.critical ? Theme.outlineWidth : 0
        border.color: Theme.criticalOutline
        opacity: tileFade.value
        visible: opacity > 0

        Text {
            anchors.centerIn: parent
            visible: root.system
            text: root.systemSymbol
            color: root.glyphColor
            renderType: Text.QtRendering
            font.family: Theme.symbolFamily
            font.pixelSize: Math.round(root.size * 0.6)
            font.variableAxes: ({
                    "FILL": 1,
                    "wght": 400,
                    "opsz": Math.max(20, Math.min(48, Math.round(root.size * 0.6)))
                })
        }
        Text {
            anchors.centerIn: parent
            visible: !root.system
            text: (root.appName.trim()[0] ?? "?").toUpperCase()
            color: root.glyphColor
            renderType: Theme.textRenderType
            font: Theme.type.title
        }
    }
    Spring {
        id: tileFade
        token: Motion.snappy
        to: root.mode === "tile" && (root.system || root.icon === "" || appIcon.status === Image.Error) ? 1 : 0
        fade: true
    }

    // Con imagen: el logo de la app en un círculo abajo a la derecha (el
    // ícono va encima, z: 2); del sistema, el símbolo.
    Rectangle {
        x: root.badgeAt
        y: root.badgeAt
        width: root.badge
        height: root.badge
        radius: root.badge / 2
        color: Theme.surface
        border.width: Theme.outlineWidth
        border.color: Theme.outline
        opacity: badgeFade.value
        visible: opacity > 0

        Text {
            anchors.centerIn: parent
            visible: root.system
            text: root.systemSymbol
            color: root.glyphColor
            renderType: Text.QtRendering
            font.family: Theme.symbolFamily
            font.pixelSize: Math.round(root.badge * 0.62)
            font.variableAxes: ({
                    "FILL": 1,
                    "wght": 400,
                    "opsz": 20
                })
        }
    }
    Spring {
        id: badgeFade
        token: Motion.snappy
        to: root.mode === "picture" && (root.system || root.hasIcon) ? 1 : 0
        fade: true
    }
}
