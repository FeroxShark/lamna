import QtQuick
import Quickshell.Widgets
import qs.settings
import qs.motion
import qs.services as Services
import qs.theme
import qs.ui

// A launcher row: icon, name and generic name. The rows are instantiated in
// advance (one more than visible, fixed, and recycled when scrolling); each one
// shows the result of its index or fades out if there is none. The last text is
// kept while it fades out, so it doesn't turn empty halfway through the fade.
Item {
    id: root

    // Index of the result it shows (the one picked sends).
    property int index: 0
    // Row of the Applications index, or null if there is no result here.
    property var app: null
    property bool selected: false
    property real radius: Theme.radius.md
    property int pad: Theme.space.sm
    // Icon size: the text starts after the icon column.
    property int iconSize: Theme.space.xl

    signal picked(int index)

    // What is shown: the last app there was.
    property var shown: null
    onAppChanged: {
        if (app)
            shown = app;
    }
    // The icon path is resolved in the handler and not in a binding: iconOf
    // stores it in the app the first time, and writing from a binding makes Qt
    // take it for a binding loop.
    onShownChanged: refreshIcon()
    function refreshIcon() {
        // A result from Services.Search (count, emoji, file) has no app icon:
        // it gets its symbol or its emoji on the tile.
        icon.source = shown && !shown.kind ? Services.Applications.iconOf(shown) : "";
        searching = shown && !shown.kind ? shown.iconPending : false;
    }
    // Applications is still looking up the icon on disk: neither icon nor
    // generic until it answers (happens on startup, before opening).
    property bool searching: false
    Connections {
        target: Services.Applications
        function onIconsResolved() {
            root.refreshIcon();
        }
    }
    // No icon found, or one that doesn't load: the generic one.
    readonly property bool generic: shown !== null && !searching && (icon.source.toString() === "" || icon.status === Image.Error)

    readonly property bool animating: presence.running || iconFade.running || genericFade.running

    opacity: Math.max(0, Math.min(1, presence.value))
    visible: opacity > 0
    enabled: app !== null

    Spring {
        id: presence
        objectName: "launcher.fila"
        token: root.app ? Motion.snappy : Motion.snappyExit
        to: root.app ? 1 : 0
        fade: true
    }
    // The icon fades in when it finishes loading: no pop-in.
    Spring {
        id: iconFade
        token: Motion.snappy
        to: icon.status === Image.Ready ? 1 : 0
        fade: true
    }
    Spring {
        id: genericFade
        token: Motion.snappy
        to: root.generic ? 1 : 0
        fade: true
    }

    Pressable {
        anchors.fill: parent
        radius: root.radius
        padding: 0
        onClicked: root.picked(root.index)

        Item {
            anchors.fill: parent

            IconImage {
                id: icon

                x: root.pad
                y: Math.round((parent.height - height) / 2)
                implicitSize: root.iconSize
                asynchronous: true
                opacity: iconFade.value
            }
            // The generic one: the tile with the apps symbol, like the Settings rows.
            Rectangle {
                anchors.fill: icon
                radius: Theme.radius.sm
                color: Theme.tile
                opacity: genericFade.value
                visible: opacity > 0

                SymbolIcon {
                    anchors.centerIn: parent
                    visible: !(root.shown?.glyph)
                    name: root.shown?.symbol ?? "apps"
                    size: root.iconSize - Theme.space.sm
                    color: root.shown?.kind === "calc" || root.shown?.kind === "unidad" ? Theme.accent : Theme.textMuted
                }
                Text {
                    anchors.centerIn: parent
                    visible: !!(root.shown?.glyph)
                    text: root.shown?.glyph ?? ""
                    font.pixelSize: root.iconSize - Theme.space.sm
                    renderType: Theme.textRenderType
                }
            }
            Text {
                id: name

                x: icon.x + icon.width + root.pad
                y: Math.round((parent.height - height) / 2)
                text: root.shown ? root.shown.name : ""
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
                elide: Text.ElideRight
                width: Math.min(implicitWidth, parent.width - x - root.pad)
            }
            Text {
                x: name.x + name.width + root.pad
                y: name.y + name.baselineOffset - baselineOffset
                text: root.shown ? root.shown.generic : ""
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                elide: Text.ElideRight
                width: Math.max(0, parent.width - x - root.pad)
                visible: width > 0
            }
        }
    }
}
