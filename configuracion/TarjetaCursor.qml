pragma ComponentBehavior: Bound
import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// La tarjeta "Cursor entre monitores" de Comportamiento (Ferox 2026-10-21):
// el efecto del cursor al pasar de un monitor a otro (cursorfx/). Modo
// (Costura, Membrana, Costura + Membrana, Onda o Apagado), color (blanco,
// el acento del shell o una de sus muestras), intensidad y tamaño, y Probar,
// que dispara el efecto en este monitor sin mover el mouse. Todo se guarda
// en "cursor" de ajustes.json (Services.Ajustes) y se aplica en vivo. Los
// sliders guardan al soltar: el archivo se recarga al guardar y un guardado
// por paso podría volver el slider atrás en pleno arrastre.
Tarjeta {
    id: card

    readonly property var modeDetails: ({
            costura: "El borde que cruzaste se enciende como una línea de luz a la altura del cursor",
            membrana: "El borde se curva como una tela y rebota al cruzar",
            mixto: "La tela rebota y vuelve hecha costura de luz",
            onda: "Dos anillos chicos desde el punto de entrada",
            apagado: "Sin efecto"
        })
    // Desde dónde arrancan las opciones y las muestras: bajo el ícono, no bajo
    // el texto, que si no las muestras no entran en la tarjeta.
    readonly property int indent: Theme.space.md
    // Las muestras: las de acento menos el neutro, que ya es "Blanco".
    readonly property var swatches: Theme.accentSwatches.slice(1)

    title: "Cursor entre monitores"

    Fila {
        width: card.width
        symbol: "animation"
        name: "Efecto al cruzar"
        detail: card.modeDetails[Services.Ajustes.cursorMode] ?? ""
    }
    Item {
        width: card.width
        height: Theme.hitTarget + Theme.space.md

        Opciones {
            x: card.indent
            objectName: "cursor.modo"
            options: Services.Ajustes.cursorModes
            labels: Services.Ajustes.cursorModeLabels
            current: Services.Ajustes.cursorMode
            onPicked: name => Services.Ajustes.setCursorMode(name)
        }
    }

    Fila {
        width: card.width
        divider: true
        symbol: "palette"
        name: "Color"
        detail: Services.Ajustes.cursorColor === "blanco" ? "Blanco" : Services.Ajustes.cursorColor === "acento" ? "El acento del shell" : Services.Ajustes.cursorColor
    }
    Item {
        width: card.width
        height: Theme.hitTarget + Theme.space.md
        opacity: Services.Ajustes.cursorMode === "apagado" ? Theme.mutedOpacity : 1

        Row {
            x: card.indent
            spacing: Theme.space.sm

            Opciones {
                objectName: "cursor.color"
                options: ["blanco", "acento"]
                labels: ({ blanco: "Blanco", acento: "Acento del shell" })
                current: Services.Ajustes.cursorColor
                onPicked: name => Services.Ajustes.setCursorColor(name)
            }
            Repeater {
                model: card.swatches

                Muestra {
                    required property color modelData
                    required property int index

                    objectName: `cursor.muestra.${index}`
                    tone: modelData
                    selected: Services.Ajustes.cursorColor.startsWith("#") && Qt.colorEqual(modelData, Services.Ajustes.cursorColor)
                    onClicked: Services.Ajustes.setCursorColor(String(modelData))
                }
            }
        }
    }

    Fila {
        width: card.width
        divider: true
        symbol: "brightness_6"
        name: "Intensidad"
        detail: "Brillo y resplandor juntos"

        Medida {
            objectName: "cursor.intensidad"
            current: Services.Ajustes.cursorIntensity
            onCommit: v => Services.Ajustes.setCursorIntensity(v)
        }
    }
    Fila {
        width: card.width
        divider: true
        symbol: "aspect_ratio"
        name: "Tamaño"
        detail: "El largo de la línea y el radio de la onda"

        Medida {
            objectName: "cursor.tamano"
            current: Services.Ajustes.cursorSize
            onCommit: v => Services.Ajustes.setCursorSize(v)
        }
    }
    Fila {
        width: card.width
        divider: true
        symbol: "play_arrow"
        name: "Probar"
        detail: Services.CursorFx.enabled ? "Lo dispara en este monitor, sin mover el mouse" : Services.Ajustes.cursorMode === "apagado" ? "Elegí un efecto para probarlo" : "Apagado mientras el modo gamer está prendido"

        BotonTexto {
            objectName: "cursor.probar"
            symbol: "play_arrow"
            label: "Probar"
            primary: true
            enabled: Services.CursorFx.enabled
            onClicked: Services.CursorFx.test(Configuracion.screenName)
        }
    }

    // Un slider de 0 a 100 con su número a la derecha. Mientras se arrastra
    // muestra el borrador; guarda al soltar (o de una, con el teclado).
    component Medida: Row {
        id: med

        property int current
        property int draft
        property bool dirty: false
        signal commit(int value)

        function flush() {
            if (dirty && !slider.pressed) {
                dirty = false;
                commit(draft);
            }
        }

        spacing: Theme.space.md

        Slider {
            id: slider

            anchors.verticalCenter: parent.verticalCenter
            objectName: med.objectName
            from: 0
            to: 100
            step: 5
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
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.space.xxl
            horizontalAlignment: Text.AlignRight
            text: `${Math.round(slider.shownValue)} %`
            font: Theme.type.label
            color: Theme.textMuted
            renderType: Theme.textRenderType
        }
    }

    // Una muestra de color redonda, con un anillo si es la elegida.
    component Muestra: Pressable {
        id: sw

        property color tone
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
