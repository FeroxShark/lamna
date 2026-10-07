import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Volumen: ícono, slider y el número. No guarda el valor: avisa con `moved`.
// Si el valor cambia desde afuera (la ruedita), el pulgar viaja hasta el lugar
// nuevo y el número lo acompaña.
//
// Click derecho en cualquier parte del control (del parlante al número) avisa
// con `secondary`: la pastilla abre ahí el selector de salida (OutputPicker),
// anclado a `sliderItem`. Click izquierdo en el parlante avisa con `mute`:
// el sistema entero (la salida por defecto) se silencia o vuelve. Con `muted`
// el parlante se tacha y el slider y el número se atenúan (Theme.mutedOpacity),
// por resorte `snappy` con fade. `highlight` (0..1) es el resalte del aviso
// de volumen (Barra.volumeShown): un tinte detrás de todo el control cuando
// el volumen cambia desde afuera (el teclado, el mixer) con la pastilla
// revelada, y lo llenado del slider va hacia el color del nivel
// (Theme.levelColor). Con `max` por encima de 1 (Audio.volumeMax, 150 %)
// el slider llega hasta ahí y el tramo que pasa de 100 % va de advertencia
// (Slider.warnAbove); el riel no se alarga.
//
//     VolumeControl { value: algo.volume; muted: algo.muted; onMoved: v => algo.volume = v; onMute: algo.toggleMuted() }
Item {
    id: root

    // De 0 a `max`.
    property real value: 0
    // Hasta dónde llega el slider (1 = 100 %).
    property real max: 1
    // El sistema está en silencio.
    property bool muted: false
    // El resalte del aviso de volumen, ya por resorte.
    property real highlight: 0
    // El slider, para anclarle un popup.
    readonly property alias sliderItem: slider

    signal moved(real value)
    signal secondary()
    signal mute()

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Spring {
        id: mutedFade
        token: Motion.snappy
        to: root.muted ? 1 : 0
        fade: true
    }
    readonly property real dim: 1 - mutedFade.value * (1 - Theme.mutedOpacity)

    // El resalte: el mismo aire a los dos lados del contenido (del parlante
    // al número), no de la caja: el parlante tiene aire adentro de su botón
    // y el número llega al borde (Ferox 2026-10-07: quedaba corrido).
    Rectangle {
        readonly property real pad: Theme.space.xs

        x: speaker.x + speaker.parent.x - pad
        width: parent.width - x + pad
        height: parent.height
        radius: height / 2
        color: Theme.hoverTint
        opacity: root.highlight
        visible: opacity > 0
    }
    Row {
        id: row

        spacing: Theme.space.xs

        Pressable {
            objectName: "mute"
            width: Theme.hitTarget
            height: Theme.hitTarget
            radius: Theme.hitTarget / 2
            onClicked: root.mute()

            // Los dos íconos se cruzan: nunca cambia de golpe.
            Icon {
                id: speaker
                anchors.centerIn: parent
                name: "volume"
                opacity: 1 - mutedFade.value
            }
            Icon {
                anchors.centerIn: parent
                name: "volumeOff"
                opacity: mutedFade.value
            }
        }
        Slider {
            id: slider

            width: Theme.space.xxl * 3
            to: root.max
            warnAbove: root.max > 1 ? 1 : NaN
            value: root.value
            fill: Theme.mix(Theme.accent, Theme.levelColor(shownValue, mutedFade.value), root.highlight)
            opacity: root.dim
            onMoved: v => root.moved(v)
        }
        Text {
            // Ancho reservado para el número más largo: no empuja a los vecinos.
            width: Math.ceil(widest.advanceWidth)
            height: Theme.hitTarget
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            text: Math.round(slider.shownValue * 100)
            font: Theme.type.label
            color: Theme.textMuted
            opacity: root.dim
            renderType: Theme.textRenderType

            TextMetrics {
                id: widest
                font: Theme.type.label
                text: "150"
            }
        }
    }
    // El botón derecho, sobre todo el control. El Pressable del parlante y el
    // slider solo toman el izquierdo, que pasa por esta capa sin tocarla.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: root.secondary()
    }
}
