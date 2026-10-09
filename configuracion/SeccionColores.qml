pragma ComponentBehavior: Bound
import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.maquetas
import qs.services as Services

// "Colores": el acento. Muestras (Theme.accentSwatches), uno sacado de la
// pantalla con el gotero (hyprpicker, Configuracion.pickAccent) y volver al
// de siempre. El elegido lleva un anillo que viaja con `snappy`; el cambio
// de color se cruza en todo el shell (Services.Ajustes).
Column {
    id: root

    readonly property int swatch: Theme.hitTarget
    readonly property int swatchGap: Theme.space.md
    readonly property string current: Services.Ajustes.accent
    readonly property int currentIndex: {
        const list = Theme.accentSwatches;
        for (let i = 0; i < list.length; i++)
            if (Qt.colorEqual(list[i], current || Theme.accentDefault))
                return i;
        return -1;
    }

    spacing: Theme.space.lg

    Fila {
        width: root.width
        name: "Acento"
        detail: Services.Ajustes.accent ? "Elegido" : "El neutro de siempre"
        status: (Services.Ajustes.accent || String(Theme.accentDefault)).toUpperCase()
    }

    Item {
        width: root.width
        height: root.swatch

        // El anillo del elegido: viaja de muestra en muestra.
        Spring {
            id: ringX
            token: Motion.snappy
            to: Math.max(0, root.currentIndex) * (root.swatch + root.swatchGap)
        }
        Spring {
            id: ringFade
            token: Motion.snappy
            to: root.currentIndex >= 0 ? 1 : 0
            fade: true
        }
        Rectangle {
            x: ringX.value
            width: root.swatch
            height: root.swatch
            radius: width / 2
            color: "transparent"
            border.width: Theme.outlineWidth * 2
            border.color: Theme.text
            opacity: ringFade.value
        }

        Repeater {
            model: Theme.accentSwatches

            Pressable {
                id: sw

                required property color modelData
                required property int index

                objectName: `colores.${index}`
                x: index * (root.swatch + root.swatchGap)
                width: root.swatch
                height: root.swatch
                radius: width / 2
                padding: 0
                onClicked: Services.Ajustes.setAccent(sw.index === 0 ? "" : String(sw.modelData))

                Rectangle {
                    anchors.centerIn: parent
                    width: root.swatch - Theme.space.sm
                    height: width
                    radius: width / 2
                    color: sw.modelData
                }
            }
        }
    }

    Row {
        spacing: Theme.space.sm

        BotonTexto {
            objectName: "colores.gotero"
            icon: "picker"
            label: "Elegir de la pantalla"
            onClicked: Configuracion.pickAccent()
        }
        BotonTexto {
            objectName: "colores.restablecer"
            label: "Restablecer"
            enabled: Services.Ajustes.accent !== ""
            onClicked: Services.Ajustes.setAccent("")
        }
    }
}
