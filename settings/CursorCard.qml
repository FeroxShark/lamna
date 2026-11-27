pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// The I18n.tr("Cursor between displays") card in Behavior (Ferox 2026-10-21):
// the cursor effect when going from one monitor to another (cursorfx/). On
// top, the live preview (CursorPreview: two miniature monitors with the real
// effect) and Try, which also fires it on the real screen; below, the mode in
// tiles with its drawing, the color in swatches and intensity, size and
// duration in sliders. Everything is saved under "cursor" in settings.json
// (Services.Settings) and applied live. Sliders save on release: the file is
// reloaded on save and a save per step could send the slider back mid-drag.
// The preview crosses again every time a setting changes and when the section
// opens.
Card {
    id: card

    readonly property var modeDetails: ({
            seam: I18n.tr("The edge you crossed lights up as a line of light at the cursor's height"),
            membrane: I18n.tr("The edge bends like fabric and bounces as you cross"),
            mixed: I18n.tr("The fabric bounces back as a seam of light"),
            ripple: I18n.tr("Two small rings from the entry point"),
            off: I18n.tr("No effect")
        })
    // White, the shell accent and the rest of the swatches (the first of
    // `accentSwatches` is the neutral, which already is I18n.tr("White")).
    readonly property var colorChoices: {
        const rest = Theme.accentSwatches.slice(1).map(c => ({
                    value: String(c),
                    label: String(c),
                    tone: c,
                    follows: false
                }));
        return [
            {
                value: "white",
                label: I18n.tr("White"),
                tone: Theme.stripLight,
                follows: false
            },
            {
                value: "accent",
                label: I18n.tr("Shell accent"),
                tone: Theme.accent,
                follows: true
            }
        ].concat(rest);
    }
    readonly property var screenInfo: Quickshell.screens.find(s => s.name === SettingsPanel.screenName) ?? Quickshell.screens[0]
    readonly property bool shown: SettingsPanel.open && SettingsPanel.section === "behavior"
    readonly property real dimmed: Services.Settings.cursorMode === "off" ? Theme.mutedOpacity : 1

    title: I18n.tr("Cursor between displays")
    inset: Theme.space.lg

    onShownChanged: {
        if (shown)
            Qt.callLater(preview.replay);
    }

    Connections {
        target: Services.Settings
        enabled: card.shown

        function onCursorModeChanged() {
            Qt.callLater(preview.replay);
        }
        function onCursorColorChanged() {
            Qt.callLater(preview.replay);
        }
        function onCursorIntensityChanged() {
            Qt.callLater(preview.replay);
        }
        function onCursorSizeChanged() {
            Qt.callLater(preview.replay);
        }
        function onCursorDurationChanged() {
            Qt.callLater(preview.replay);
        }
    }

    // --- Preview and Try -------------------------------------------------

    Item {
        width: parent.width
        height: preview.height + Theme.space.md + footer.height + Theme.space.lg

        CursorPreview {
            id: preview

            width: parent.width
            screenW: card.screenInfo?.width ?? 1920
            screenH: card.screenInfo?.height ?? 1080
        }
        Item {
            id: footer

            y: preview.height + Theme.space.md
            width: parent.width
            height: tryButton.height

            Text {
                anchors.left: parent.left
                anchors.right: tryButton.left
                anchors.rightMargin: Theme.space.md
                anchors.verticalCenter: parent.verticalCenter
                text: Services.CursorFx.enabled ? card.modeDetails[Services.Settings.cursorMode] ?? "" : Services.Settings.cursorMode === "off" ? I18n.tr("Pick an effect to try it") : I18n.tr("Off while gamer mode is on")
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            TextButton {
                id: tryButton

                objectName: "cursor.try"
                anchors.right: parent.right
                symbol: "play_arrow"
                label: I18n.tr("Try")
                primary: true
                enabled: Services.CursorFx.enabled
                onClicked: {
                    Services.CursorFx.test(SettingsPanel.screenName);
                    preview.replay();
                }
            }
        }
    }

    // --- The mode, in tiles -----------------------------------------------

    Item {
        width: parent.width
        height: tiles.height + Theme.space.lg

        Row {
            id: tiles

            spacing: Theme.space.sm

            Repeater {
                model: Services.Settings.cursorModes

                ModeTile {
                    required property string modelData

                    mode: modelData
                    width: Math.floor((tiles.parent.width - tiles.spacing * (Services.Settings.cursorModes.length - 1)) / Services.Settings.cursorModes.length)
                }
            }
        }
    }

    // --- Color, intensity and size ----------------------------------------

    FieldRow {
        name: I18n.tr("Color")
        detail: card.colorChoices.find(c => c.value === Services.Settings.cursorColor)?.label ?? Services.Settings.cursorColor
        controlHeight: swatches.height
        opacity: card.dimmed

        Flow {
            id: swatches

            width: parent.width
            spacing: Theme.space.xs

            Repeater {
                model: card.colorChoices

                ColorDot {
                    required property var modelData
                    required property int index

                    objectName: index < 2 ? `cursor.color.${modelData.value}` : `cursor.swatch.${index - 2}`
                    tone: modelData.tone
                    follows: modelData.follows
                    selected: Services.Settings.cursorColor === modelData.value
                    onClicked: Services.Settings.setCursorColor(modelData.value)
                }
            }
        }
    }
    FieldRow {
        name: I18n.tr("Intensity")
        detail: I18n.tr("Brightness and glow")
        opacity: card.dimmed

        SliderRow {
            objectName: "cursor.intensity"
            current: Services.Settings.cursorIntensity
            onCommit: v => Services.Settings.setCursorIntensity(v)
        }
    }
    FieldRow {
        name: I18n.tr("Size")
        detail: I18n.tr("Line length and ripple radius")
        opacity: card.dimmed

        SliderRow {
            objectName: "cursor.size"
            current: Services.Settings.cursorSize
            onCommit: v => Services.Settings.setCursorSize(v)
        }
    }

    FieldRow {
        name: I18n.tr("Duration")
        detail: I18n.tr("How long the effect takes to fade")
        opacity: card.dimmed

        SliderRow {
            objectName: "cursor.duration"
            current: Services.Settings.cursorDuration
            from: Motion.cursorDurationMin
            to: Motion.cursorDurationMax
            step: Motion.cursorDurationStep
            format: v => card.durationText(v)
            onCommit: v => Services.Settings.setCursorDuration(v)
        }
    }

    // The duration (% of today's) as what you see: ms up to one second, and from
    // there in seconds with a decimal.
    function durationText(percent: real): string {
        const ms = Math.round(Motion.cursorFxMs * percent / 100 / 10) * 10;
        return ms < 1000 ? `${ms} ms` : `${I18n.number(ms / 1000, 1)} s`;
    }

    // A field: its top line, the name with its detail on the left and the control
    // in the right column (aligned across the whole card).
    component FieldRow: Item {
        id: fieldRow

        property string name
        property string detail
        property real controlHeight: Theme.hitTarget
        property int labelW: Theme.space.xxl * 4
        default property alias controls: box.data

        width: parent.width
        height: Math.max(labels.implicitHeight, controlHeight) + Theme.space.md * 2

        Rectangle {
            width: parent.width
            height: Theme.outlineWidth
            color: Theme.divider
        }
        Column {
            id: labels

            width: fieldRow.labelW - Theme.space.md
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.space.xs / 2

            Text {
                width: parent.width
                text: fieldRow.name
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
            }
            Text {
                width: parent.width
                text: fieldRow.detail
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                wrapMode: Text.WordWrap
            }
        }
        Item {
            id: box

            x: fieldRow.labelW
            width: parent.width - x
            height: fieldRow.controlHeight
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // A slider (0 to 100 in %, or whatever `from`/`to` ask) with its number on the
    // right. While dragging it shows the draft; saves on release (or right away,
    // with the keyboard).
    component SliderRow: Item {
        id: sliderRow

        property int current
        property int draft
        property bool dirty: false
        property real from: 0
        property real to: 100
        property real step: 5
        property var format: v => `${Math.round(v)} %`
        signal commit(int value)

        function flush() {
            if (dirty && !slider.pressed) {
                dirty = false;
                commit(draft);
            }
        }

        width: parent.width
        height: Theme.hitTarget

        Slider {
            id: slider

            anchors.left: parent.left
            anchors.right: number.left
            anchors.rightMargin: Theme.space.md
            anchors.verticalCenter: parent.verticalCenter
            objectName: sliderRow.objectName
            from: sliderRow.from
            to: sliderRow.to
            step: sliderRow.step
            decimals: 0
            value: slider.pressed || sliderRow.dirty ? sliderRow.draft : sliderRow.current
            // The first `moved` of a click arrives before `pressed` turns on: save only
            // once the event is done.
            onMoved: v => {
                sliderRow.draft = v;
                sliderRow.dirty = true;
                Qt.callLater(sliderRow.flush);
            }
            onPressedChanged: sliderRow.flush()
        }
        Text {
            id: number

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.space.xxl * 2
            horizontalAlignment: Text.AlignRight
            text: sliderRow.format(slider.shownValue)
            font: Theme.type.label
            color: Theme.textMuted
            renderType: Theme.textRenderType
        }
    }

    // A round color swatch, with a ring if chosen. The one that follows the shell
    // accent carries a spark.
    component ColorDot: Pressable {
        id: sw

        property color tone
        property bool follows: false
        property bool selected: false

        width: Theme.hitTarget
        height: Theme.hitTarget
        radius: width / 2
        padding: 0

        Spring {
            id: ring
            token: Motion.snappy
            to: sw.selected ? 1 : 0
            fade: true
        }
        Rectangle {
            anchors.centerIn: parent
            width: Theme.hitTarget - Theme.space.sm
            height: width
            radius: width / 2
            color: sw.tone

            SymbolIcon {
                anchors.centerIn: parent
                visible: sw.follows
                name: "auto_awesome"
                size: Theme.space.md + Theme.space.xs
                color: Theme.accentText
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: Theme.focusWidth
            border.color: Theme.text
            opacity: ring.value
        }
    }
}
