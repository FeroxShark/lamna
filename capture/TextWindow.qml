pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.i18n
import qs.motion
import qs.services as Services
import qs.theme
import qs.ui

// The screenshot selector's right-click popup, on one monitor: the text tesseract
// read (selectable, to copy part of it with Ctrl+C) and "Copy all". It is born from
// the chosen zone (Capture.textRect) and goes back to it.
//
// It is a Popup in a fullscreen layer (namespace shell-captura-texto, with the
// glass of ^shell-.*$), mapped from startup, transparent and without input or
// focus until it opens: the mask is only the popup, so a click outside reaches
// the app below and the HyprlandFocusGrab closes it. Esc too.
// Fixed size (the text scrolls inside): nothing changes size when it arrives.
// It opens on mouse release, while tesseract reads ("Reading…"), and the notice,
// the text or "No text found" arrive with a crossfade.
PanelWindow {
    id: win

    required property Capture capture

    readonly property bool on: capture.textOpen && capture.textOutput === outputName
    // The output name, kept apart: reading `screen` inside `visible` is a binding
    // loop (the window renotifies `screen` when it maps).
    readonly property string outputName: screen?.name ?? ""
    readonly property string state: capture.textState
    readonly property bool ready: state === "done"

    readonly property int gap: Theme.space.sm
    readonly property int bodyW: Theme.space.xxl * 12
    readonly property int bodyH: Theme.space.xxl * 7
    readonly property int footH: Theme.hitTarget

    visible: on || !Services.Clients.fullscreenOn(outputName)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-captura-texto"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: on ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: popup.region

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    HyprlandFocusGrab {
        windows: [win]
        active: win.on
        onCleared: {
            if (win.on)
                win.capture.closeText();
        }
    }

    onOnChanged: {
        if (on)
            stage.forceActiveFocus();
        copiedTimer.stop();
        copied.to = 0;
    }

    // What the body shows: the text, "Reading…" or the notice.
    Spring { id: textFade; token: Motion.snappy; to: win.state === "done" ? 1 : 0; fade: true }
    Spring { id: readingFade; token: Motion.snappy; to: win.state === "reading" ? 1 : 0; fade: true }
    Spring { id: noticeFade; token: Motion.snappy; to: win.state === "empty" || win.state === "error" ? 1 : 0; fade: true }
    // "Copy all" ↔ "Copied": a moment after pressing it.
    Spring { id: copied; token: Motion.snappy; to: 0; fade: true }
    Timer {
        id: copiedTimer
        interval: Motion.scaled(Motion.copiedHoldMs)
        onTriggered: copied.to = 0
    }

    function copyAll() {
        if (!ready)
            return;
        capture.copyAllText();
        copied.to = 1;
        copiedTimer.restart();
    }

    Item {
        id: stage

        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: win.capture.closeText()
        Keys.onPressed: event => {
            if (event.matches(StandardKey.Copy)) {
                win.copyAll();
                event.accepted = true;
            }
        }

        // The chosen zone, local to this window. If neither the popup fits below nor
        // above (a huge zone, the whole monitor), it starts from a line near the
        // bottom of the zone, inside it.
        readonly property rect zone: Qt.rect(win.capture.textRect.x - (win.screen?.x ?? 0), win.capture.textRect.y - (win.screen?.y ?? 0), win.capture.textRect.width, win.capture.textRect.height)
        readonly property real need: popup.height + win.gap * 2
        readonly property bool below: height - (zone.y + zone.height) >= need
        readonly property bool above: zone.y >= need

        Item {
            id: origin

            x: stage.zone.x
            y: stage.below || stage.above ? stage.zone.y : stage.zone.y + stage.zone.height - stage.need - win.gap
            width: stage.zone.width
            height: stage.below || stage.above ? stage.zone.height : 0
        }

        Popup {
            id: popup
            objectName: "capture.text"

            origin: origin
            open: win.on
            edge: !stage.below && stage.above ? Qt.TopEdge : Qt.BottomEdge
            gap: win.gap
            padding: Theme.space.md
            radius: Theme.radius.lg
            material: Theme.material.thick

            Item {
                width: win.bodyW
                height: win.bodyH

                Flickable {
                    id: flick

                    width: parent.width
                    height: parent.height - win.footH - win.gap
                    contentWidth: width
                    contentHeight: edit.height
                    interactive: false
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    TextEdit {
                        id: edit

                        width: flick.width
                        text: win.capture.lastText
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        font: Theme.type.body
                        color: Theme.text
                        renderType: Theme.textRenderType
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.accentText
                        opacity: textFade.value
                        // Ctrl+C with a part selected copies that part; with nothing
                        // selected, everything.
                        Keys.onPressed: event => {
                            if (!event.matches(StandardKey.Copy))
                                return;
                            if (edit.selectedText === "")
                                win.copyAll();
                            else
                                edit.copy();
                            event.accepted = true;
                        }
                    }

                    WheelScroll {
                        flickable: flick
                    }
                }

                Text {
                    anchors.fill: flick
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.tr("Reading…")
                    font: Theme.type.body
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    opacity: readingFade.value
                }
                Text {
                    anchors.fill: flick
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    // What the reader sees is never the old notice: the text does not
                    // change while it fades, because `state` changes with it.
                    text: win.state === "error" ? I18n.tr("Could not read text.") : I18n.tr("No text found.\nTry a tighter area around the letters.")
                    font: Theme.type.body
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    opacity: noticeFade.value
                }

                Item {
                    y: parent.height - win.footH
                    width: parent.width
                    height: win.footH

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.tr("All text is already copied")
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                        opacity: textFade.value
                    }

                    Pressable {
                        id: copyButton

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        padding: Theme.space.md
                        radius: Theme.radius.sm
                        enabled: win.ready
                        opacity: textFade.value
                        onClicked: win.copyAll()

                        Item {
                            anchors.centerIn: parent
                            // The width is that of the longest word: it does not move when it changes.
                            implicitWidth: Math.max(allLabel.implicitWidth, doneLabel.implicitWidth)
                            implicitHeight: allLabel.implicitHeight
                            width: implicitWidth
                            height: implicitHeight

                            Text {
                                id: allLabel

                                anchors.centerIn: parent
                                text: I18n.tr("Copy all")
                                font: Theme.type.labelStrong
                                color: Theme.text
                                renderType: Theme.textRenderType
                                opacity: 1 - copied.value
                            }
                            Text {
                                id: doneLabel

                                anchors.centerIn: parent
                                text: I18n.tr("Copied")
                                font: Theme.type.labelStrong
                                color: Theme.text
                                renderType: Theme.textRenderType
                                opacity: copied.value
                            }
                        }
                    }
                }
            }
        }
    }
}
