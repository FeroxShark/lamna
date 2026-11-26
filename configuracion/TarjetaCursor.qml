pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// La tarjeta I18n.tr("Cursor between displays") de Comportamiento (Ferox 2026-10-21):
// el efecto del cursor al pasar de un monitor a otro (cursorfx/). Arriba, la
// vista previa en vivo (VistaCursor: dos monitores en miniatura con el efecto
// de verdad) y Probar, que lo dispara también en la pantalla real; debajo, el
// modo en baldosas con su dibujo, el color en muestras y la intensidad, el
// tamaño y la duración en sliders. Todo se guarda en "cursor" de ajustes.json
// (Services.Ajustes) y se aplica en vivo. Los sliders guardan al soltar: el
// archivo se recarga al guardar y un guardado por paso podría volver el
// slider atrás en pleno arrastre. La vista previa vuelve a cruzar cada vez
// que cambia un ajuste y al abrir la sección.
Tarjeta {
    id: card

    readonly property var modeDetails: ({
            costura: I18n.tr("The edge you crossed lights up as a line of light at the cursor's height"),
            membrana: I18n.tr("The edge bends like fabric and bounces as you cross"),
            mixto: I18n.tr("The fabric bounces back as a seam of light"),
            onda: I18n.tr("Two small rings from the entry point"),
            apagado: I18n.tr("No effect")
        })
    // Blanco, el acento del shell y el resto de las muestras (la primera de
    // `accentSwatches` es el neutro, que ya es I18n.tr("White")).
    readonly property var colorChoices: {
        const rest = Theme.accentSwatches.slice(1).map(c => ({
                    value: String(c),
                    label: String(c),
                    tone: c,
                    follows: false
                }));
        return [
            {
                value: "blanco",
                label: I18n.tr("White"),
                tone: Theme.stripLight,
                follows: false
            },
            {
                value: "acento",
                label: I18n.tr("Shell accent"),
                tone: Theme.accent,
                follows: true
            }
        ].concat(rest);
    }
    readonly property var screenInfo: Quickshell.screens.find(s => s.name === Configuracion.screenName) ?? Quickshell.screens[0]
    readonly property bool shown: Configuracion.open && Configuracion.section === "comportamiento"
    readonly property real dimmed: Services.Ajustes.cursorMode === "apagado" ? Theme.mutedOpacity : 1

    title: I18n.tr("Cursor between displays")
    inset: Theme.space.lg

    onShownChanged: {
        if (shown)
            Qt.callLater(preview.replay);
    }

    Connections {
        target: Services.Ajustes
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

    // --- Vista previa y Probar -------------------------------------------

    Item {
        width: parent.width
        height: preview.height + Theme.space.md + footer.height + Theme.space.lg

        VistaCursor {
            id: preview

            width: parent.width
            screenW: card.screenInfo?.width ?? 1920
            screenH: card.screenInfo?.height ?? 1080
        }
        Item {
            id: footer

            y: preview.height + Theme.space.md
            width: parent.width
            height: probar.height

            Text {
                anchors.left: parent.left
                anchors.right: probar.left
                anchors.rightMargin: Theme.space.md
                anchors.verticalCenter: parent.verticalCenter
                text: Services.CursorFx.enabled ? card.modeDetails[Services.Ajustes.cursorMode] ?? "" : Services.Ajustes.cursorMode === "apagado" ? I18n.tr("Pick an effect to try it") : I18n.tr("Off while gamer mode is on")
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            BotonTexto {
                id: probar

                objectName: "cursor.probar"
                anchors.right: parent.right
                symbol: "play_arrow"
                label: I18n.tr("Try")
                primary: true
                enabled: Services.CursorFx.enabled
                onClicked: {
                    Services.CursorFx.test(Configuracion.screenName);
                    preview.replay();
                }
            }
        }
    }

    // --- El modo, en baldosas ---------------------------------------------

    Item {
        width: parent.width
        height: tiles.height + Theme.space.lg

        Row {
            id: tiles

            spacing: Theme.space.sm

            Repeater {
                model: Services.Ajustes.cursorModes

                BaldosaModo {
                    required property string modelData

                    mode: modelData
                    width: Math.floor((tiles.parent.width - tiles.spacing * (Services.Ajustes.cursorModes.length - 1)) / Services.Ajustes.cursorModes.length)
                }
            }
        }
    }

    // --- Color, intensidad y tamaño ---------------------------------------

    Campo {
        name: I18n.tr("Color")
        detail: card.colorChoices.find(c => c.value === Services.Ajustes.cursorColor)?.label ?? Services.Ajustes.cursorColor
        controlHeight: swatches.height
        opacity: card.dimmed

        Flow {
            id: swatches

            width: parent.width
            spacing: Theme.space.xs

            Repeater {
                model: card.colorChoices

                Muestra {
                    required property var modelData
                    required property int index

                    objectName: index < 2 ? `cursor.color.${modelData.value}` : `cursor.muestra.${index - 2}`
                    tone: modelData.tone
                    follows: modelData.follows
                    selected: Services.Ajustes.cursorColor === modelData.value
                    onClicked: Services.Ajustes.setCursorColor(modelData.value)
                }
            }
        }
    }
    Campo {
        name: I18n.tr("Intensity")
        detail: I18n.tr("Brightness and glow")
        opacity: card.dimmed

        Medida {
            objectName: "cursor.intensidad"
            current: Services.Ajustes.cursorIntensity
            onCommit: v => Services.Ajustes.setCursorIntensity(v)
        }
    }
    Campo {
        name: I18n.tr("Size")
        detail: I18n.tr("Line length and ripple radius")
        opacity: card.dimmed

        Medida {
            objectName: "cursor.tamano"
            current: Services.Ajustes.cursorSize
            onCommit: v => Services.Ajustes.setCursorSize(v)
        }
    }

    Campo {
        name: I18n.tr("Duration")
        detail: I18n.tr("How long the effect takes to fade")
        opacity: card.dimmed

        Medida {
            objectName: "cursor.duracion"
            current: Services.Ajustes.cursorDuration
            from: Motion.cursorDurationMin
            to: Motion.cursorDurationMax
            step: Motion.cursorDurationStep
            format: v => card.durationText(v)
            onCommit: v => Services.Ajustes.setCursorDuration(v)
        }
    }

    // La duración (% de lo de hoy) en lo que se ve: ms hasta el segundo, y
    // de ahí en segundos con coma.
    function durationText(percent: real): string {
        const ms = Math.round(Motion.cursorFxMs * percent / 100 / 10) * 10;
        return ms < 1000 ? `${ms} ms` : `${I18n.number(ms / 1000, 1)} s`;
    }

    // Un campo: su línea de arriba, el nombre con su detalle a la izquierda
    // y el control en la columna de la derecha (alineada en toda la tarjeta).
    component Campo: Item {
        id: campo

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

            width: campo.labelW - Theme.space.md
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.space.xs / 2

            Text {
                width: parent.width
                text: campo.name
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
            }
            Text {
                width: parent.width
                text: campo.detail
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                wrapMode: Text.WordWrap
            }
        }
        Item {
            id: box

            x: campo.labelW
            width: parent.width - x
            height: campo.controlHeight
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // Un slider (0 a 100 en %, o lo que pida `from`/`to`) con su número a la
    // derecha. Mientras se arrastra muestra el borrador; guarda al soltar (o
    // de una, con el teclado).
    component Medida: Item {
        id: med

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
            objectName: med.objectName
            from: med.from
            to: med.to
            step: med.step
            decimals: 0
            value: slider.pressed || med.dirty ? med.draft : med.current
            // El primer `moved` de un click llega antes de que `pressed` se
            // prenda: se guarda recién cuando el evento terminó.
            onMoved: v => {
                med.draft = v;
                med.dirty = true;
                Qt.callLater(med.flush);
            }
            onPressedChanged: med.flush()
        }
        Text {
            id: number

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.space.xxl * 2
            horizontalAlignment: Text.AlignRight
            text: med.format(slider.shownValue)
            font: Theme.type.label
            color: Theme.textMuted
            renderType: Theme.textRenderType
        }
    }

    // Una muestra de color redonda, con un anillo si es la elegida. La que
    // sigue al acento del shell lleva una chispa.
    component Muestra: Pressable {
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

            Simbolo {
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
