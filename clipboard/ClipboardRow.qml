import QtQuick
import Quickshell.Widgets
import qs.i18n
import qs.bar
import qs.motion
import qs.theme
import qs.ui

// A row of the clipboard: text in one or two lines, the thumbnail of an
// image, or a masked secret. The rows are instantiated ahead of time and
// recycled while scrolling (like the launcher's); each one shows the entry at
// its index or fades out if there is none. The last entry is kept while it
// fades out. A pinned one carries the pin on the right; right click asks for
// the row's menu (Pin / Unpin).
Item {
    id: root

    property int index: 0
    // One entry of Clipboard.results, or null.
    property var entry: null
    property real radius: Theme.radius.md
    property int pad: Theme.space.sm
    // Thumbnail box side (height) and its max width.
    property int thumbH: Theme.space.xxl
    property int thumbMaxW: thumbH * 2

    signal picked(int index)
    // Right click: the index and the mouse x on the row.
    signal menuRequested(int index, real x)

    property var shown: null
    onEntryChanged: {
        if (entry)
            shown = entry;
    }
    readonly property string kind: shown ? shown.kind : ""
    readonly property bool pinned: shown !== null && shown.pinned === true
    // The thumbnail of a pinned one is its own file.
    readonly property string thumb: kind === "image" ? (pinned ? shown.file : (Clipboard.thumbs[shown.id] ?? "")) : ""
    // Pin place, on the right: the text does not reach there.
    readonly property int pinW: Theme.space.lg + pad * 2

    readonly property bool animating: presence.running || thumbFade.running || pinFade.running

    opacity: Math.max(0, Math.min(1, presence.value))
    visible: opacity > 0
    enabled: entry !== null

    Spring {
        id: presence
        objectName: "clipboard.row"
        token: root.entry ? Motion.snappy : Motion.snappyExit
        to: root.entry ? 1 : 0
        fade: true
    }
    Spring {
        id: thumbFade
        token: Motion.snappy
        to: image.status === Image.Ready ? 1 : 0
        fade: true
    }

    Spring {
        id: pinFade
        token: root.pinned ? Motion.snappy : Motion.snappyExit
        to: root.pinned ? 1 : 0
        fade: true
    }
    // Where the mouse is, so the menu comes out beside it.
    HoverHandler {
        id: pointer
    }

    Pressable {
        anchors.fill: parent
        radius: root.radius
        padding: 0
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.picked(root.index)
        onSecondaryClicked: root.menuRequested(root.index, pointer.hovered ? pointer.point.position.x : -1)

        Item {
            id: body

            anchors.fill: parent
            anchors.leftMargin: root.pad * 2
            anchors.rightMargin: root.pad * 2 + (root.pinned ? root.pinW : 0)

            // Text: up to two lines, cut with "…".
            Text {
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                visible: root.kind === "text"
                text: root.kind === "text" ? root.shown.preview : ""
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            // Secret: the start, and the rest masked.
            Column {
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                visible: root.kind === "secret"

                Text {
                    width: parent.width
                    text: root.kind === "secret" ? root.shown.masked : ""
                    font: Theme.type.body
                    color: Theme.text
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: I18n.tr("Looks like a secret: not shown in full")
                    font: Theme.type.caption
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                }
            }

            // Image: the box already has its final size while loading (no
            // pop-in), and the thumbnail fades in.
            Item {
                anchors.fill: parent
                visible: root.kind === "image"

                readonly property real fit: root.kind === "image" ? Math.min(1, root.thumbMaxW / Math.max(1, root.shown.w), root.thumbH / Math.max(1, root.shown.h)) : 1

                ClippingRectangle {
                    id: box

                    width: root.kind === "image" ? Math.max(1, Math.round(root.shown.w * parent.fit)) : 0
                    height: root.kind === "image" ? Math.max(1, Math.round(root.shown.h * parent.fit)) : 0
                    anchors.verticalCenter: parent.verticalCenter
                    radius: Theme.radius.xs
                    color: Theme.track

                    Image {
                        id: image

                        anchors.fill: parent
                        source: root.thumb ? "file://" + root.thumb : ""
                        sourceSize: Qt.size(box.width, box.height)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        smooth: true
                        opacity: thumbFade.value
                    }
                }
                Text {
                    x: box.width + root.pad * 2
                    width: parent.width - x
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.kind === "image" ? I18n.tr("Image · {ext} {w}×{h} · {size}", { ext: root.shown.ext.toUpperCase(), w: root.shown.w, h: root.shown.h, size: root.shown.size }) : ""
                    font: Theme.type.label
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                }
            }
        }
    }

    // The pin of a pinned one. Outside the Pressable: its content measures the
    // implicit size, and a child placed by width would loop.
    Icon {
        x: root.width - root.pad * 2 - width
        anchors.verticalCenter: parent.verticalCenter
        name: "pin"
        color: Theme.textMuted
        opacity: pinFade.value
        visible: opacity > 0
    }
}
