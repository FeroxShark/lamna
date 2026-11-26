pragma ComponentBehavior: Bound
import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.services as Services

// La rueda de colores de Colores: cualquier acento, no solo las muestras.
// A la izquierda la rueda (tono por ángulo, saturación por radio:
// ui/shaders/hsvwheel.frag); a la derecha el brillo, el código y una
// muestra. Arrastrar la perilla o el brillo sigue al mouse 1:1 y se ve en
// todo el shell en vivo (Services.Ajustes.preview, sin guardar); soltar lo
// guarda. El código se escribe y Enter lo aplica; Esc lo deja como estaba.
// Si el acento cambia por otro lado (una muestra, el gotero), la perilla
// viaja hasta él con `snappy`.
Row {
    id: root

    readonly property int wheel: Theme.hitTarget * 5
    readonly property int knob: Theme.space.lg + Theme.space.xs
    property real hue: 0
    property real sat: 0
    property real val: 1
    readonly property string hex: String(Qt.hsva(hue, sat, val, 1))
    property bool dragging: false

    spacing: Theme.space.xl

    // Lo que guarda el servicio ("" = el neutro), en h, s y v. Un gris no
    // tiene tono: se queda el que había.
    property color _probe
    function load(hex: string) {
        if (Qt.colorEqual(hex, root.hex))
            return;
        _probe = hex;
        if (_probe.hsvHue >= 0)
            hue = _probe.hsvHue;
        sat = _probe.hsvSaturation;
        val = _probe.hsvValue;
    }
    readonly property string saved: Services.Settings.accent || String(Theme.accentDefault)
    onSavedChanged: if (!dragging) load(saved)
    Component.onCompleted: load(saved)

    function drag() {
        Services.Settings.preview = hex;
    }
    function release() {
        dragging = false;
        Services.Settings.commitPreview();
    }

    // --- La rueda ---------------------------------------------------------

    Item {
        id: wheelBox

        width: root.wheel
        height: root.wheel

        ShaderEffect {
            anchors.fill: parent
            readonly property real value: root.val
            readonly property real edge: 1.5 / (width / 2)
            fragmentShader: Qt.resolvedUrl("../ui/shaders/hsvwheel.frag.qsb")
        }

        // La perilla: del color elegido, con un aro claro y otro oscuro
        // para que se vea sobre cualquier tono.
        Spring {
            id: kx
            token: Motion.snappy
            to: wheelBox.width / 2 + Math.sin(root.hue * 2 * Math.PI) * root.sat * wheelBox.width / 2
        }
        Spring {
            id: ky
            token: Motion.snappy
            to: wheelBox.height / 2 - Math.cos(root.hue * 2 * Math.PI) * root.sat * wheelBox.height / 2
        }
        Rectangle {
            x: kx.value - width / 2
            y: ky.value - height / 2
            width: root.knob
            height: width
            radius: width / 2
            color: root.hex
            border.width: Theme.focusWidth
            border.color: Theme.text

            Rectangle {
                anchors.fill: parent
                anchors.margins: -Theme.outlineWidth
                radius: width / 2
                color: "transparent"
                border.width: Theme.outlineWidth
                border.color: Theme.surface
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.CrossCursor
            preventStealing: true

            function pick(mx: real, my: real) {
                const dx = mx - width / 2, dy = my - height / 2;
                const r = Math.sqrt(dx * dx + dy * dy) / (width / 2);
                const a = Math.atan2(dx, -dy) / (2 * Math.PI);
                root.hue = a < 0 ? a + 1 : a;
                root.sat = Math.min(1, r);
                kx.jump(kx.to);
                ky.jump(ky.to);
                root.drag();
            }
            onPressed: mouse => {
                root.dragging = true;
                pick(mouse.x, mouse.y);
            }
            onPositionChanged: mouse => {
                if (pressed)
                    pick(mouse.x, mouse.y);
            }
            onReleased: root.release()
            onCanceled: root.release()
        }
    }

    // --- Brillo, código y muestra -----------------------------------------

    Column {
        width: root.width - root.wheel - root.spacing
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.space.lg

        Column {
            width: parent.width
            spacing: Theme.space.sm

            Text {
                x: Theme.space.xs
                text: I18n.tr("Brightness")
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }
            Item {
                id: bar

                width: parent.width
                height: Theme.hitTarget

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: Theme.space.md
                    radius: height / 2
                    border.width: Theme.outlineWidth
                    border.color: Theme.divider
                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop {
                            position: 0
                            color: Qt.hsva(root.hue, root.sat, 0, 1)
                        }
                        GradientStop {
                            position: 1
                            color: Qt.hsva(root.hue, root.sat, 1, 1)
                        }
                    }
                }
                Spring {
                    id: bx
                    token: Motion.snappy
                    to: root.val * (bar.width - root.knob)
                }
                Rectangle {
                    x: bx.value
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.knob
                    height: width
                    radius: width / 2
                    color: root.hex
                    border.width: Theme.focusWidth
                    border.color: Theme.text
                }
                MouseArea {
                    anchors.fill: parent
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor

                    function pick(mx: real) {
                        root.val = Math.max(0, Math.min(1, (mx - root.knob / 2) / (bar.width - root.knob)));
                        bx.jump(bx.to);
                        root.drag();
                    }
                    onPressed: mouse => {
                        root.dragging = true;
                        pick(mouse.x);
                    }
                    onPositionChanged: mouse => {
                        if (pressed)
                            pick(mouse.x);
                    }
                    onReleased: root.release()
                    onCanceled: root.release()
                }
            }
        }

        Row {
            spacing: Theme.space.md

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.hitTarget + Theme.space.md
                height: width
                radius: width / 2
                color: root.hex
                border.width: Theme.outlineWidth
                border.color: Theme.divider
            }
            // El código: muestra el de la rueda mientras no se escribe.
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.hitTarget * 4
                height: Theme.hitTarget + Theme.space.xs
                radius: height / 2
                color: Theme.tile
                border.width: field.activeFocus ? Theme.focusWidth : 0
                border.color: Theme.accent

                TextInput {
                    id: field

                    objectName: "colores.codigo"
                    anchors.fill: parent
                    anchors.leftMargin: Theme.space.lg
                    anchors.rightMargin: Theme.space.lg
                    verticalAlignment: TextInput.AlignVCenter
                    font: Theme.type.body
                    color: Theme.text
                    selectionColor: Theme.activeFill
                    selectedTextColor: Theme.text
                    renderType: Theme.textRenderType
                    selectByMouse: true
                    maximumLength: 7
                    validator: RegularExpressionValidator {
                        regularExpression: /#?[0-9a-fA-F]{0,6}/
                    }
                    text: root.hex.toUpperCase()

                    readonly property string normalized: (text.startsWith("#") ? text : "#" + text).toLowerCase()
                    readonly property bool valid: Services.Settings.validAccent(normalized)

                    function restore() {
                        text = Qt.binding(() => root.hex.toUpperCase());
                        SettingsPanel.keysBack();
                    }
                    onAccepted: {
                        if (valid)
                            Services.Settings.setAccent(normalized);
                        restore();
                    }
                    Keys.onEscapePressed: restore()
                    onActiveFocusChanged: {
                        if (activeFocus)
                            selectAll();
                    }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: field.activeFocus ? (field.valid ? I18n.tr("Enter applies") : "#RRGGBB") : ""
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }
        }
    }
}
