import QtQuick
import Quickshell.Widgets
import qs.motion
import qs.theme

// The logo of a notification, on the card (NotifCard) and in the panel
// (NotifEntry), the same in both:
//
//   - with an image (the sender's photo, a screenshot): the image clipped
//     with the concentric radius and the app logo in a small circle at the
//     bottom right;
//   - without an image: the app icon (Notifs._iconOf: app_icon, the .desktop
//     of desktop-entry or the one for the app name);
//   - system ones (notify-send without an app, uwsm, systemd, the shell itself;
//     Notifs._isSystem) or with no icon to be found: a glass tile with the
//     symbol of its piece (Notifs.symbolFor: the camera for capture, the video
//     camera for recording; the bell if it has none); the one of an unknown
//     app carries its initial. Critical ones, in the critical color.
//
// Everything comes in with a `snappy` fade once the image finishes loading
// (async): never a gap that jumps.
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

    // The symbol of a system app (Notifs.symbolFor): the one of its piece,
    // the bell if it has none.
    readonly property string systemSymbol: Notifs.symbolFor(appName)
    readonly property bool hasPicture: picture.status === Image.Ready
    readonly property bool hasIcon: !system && appIcon.status === Image.Ready
    // What goes big: the image, the icon or the tile.
    readonly property string mode: hasPicture ? "picture" : hasIcon ? "icon" : "tile"
    readonly property color glyphColor: critical ? Theme.critical : Theme.text
    readonly property int badge: Math.round(size * 0.45)
    // Where the circle goes: barely peeking out of the corner.
    readonly property real badgeAt: size - badge + Theme.space.xs / 2

    implicitWidth: size
    implicitHeight: size

    // The notification image, clipped.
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

    // The app icon, big (or in the circle, when there is an image).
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

    // The tile: system, or an app without an icon (its initial).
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

    // With an image: the app logo in a circle at the bottom right (the icon
    // goes on top, z: 2); for system ones, the symbol.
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
