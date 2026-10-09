import QtQuick
import Quickshell.Services.Pipewire
import qs.maquetas
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// Una fila de placa en la cabecera del mixer: [ícono + nombre] (click cicla
// a la siguiente placa) [slider 0..max] [%] [mute]. El volumen viene de
// `node` (el micrófono) o de `value`/`muted` (la salida por defecto, que
// services/Audio ya sigue). No guarda nada: avisa y el dueño escribe.
Item {
    id: root

    property string icon: "speaker"
    property string label: ""
    property real radius: Theme.radius.md
    // Micrófono: el nodo manda. Salida: `value` y `muted` de afuera.
    property PwNode node: null
    property real value: 0
    property bool muted: false
    // Tope del slider: una placa, 100 %; la salida por defecto,
    // Audio.volumeMax (150 %, el tramo de más de 100 % de advertencia).
    property real max: Services.Audio.deviceMax

    signal moved(real value)
    signal wheel(int steps)
    signal muteToggled()
    signal cycle()

    // Copia local del volumen del nodo (UI optimista: el slider no vuelve
    // atrás mientras PipeWire confirma).
    property real nodeVolume: 0
    property bool nodeMuted: false
    readonly property real shownVolume: node ? nodeVolume : value
    readonly property bool shownMuted: node ? nodeMuted : muted

    onNodeChanged: pull()
    Connections {
        target: root.node?.audio ?? null
        function onVolumeChanged() { root.pull(); }
        function onMutedChanged() { root.pull(); }
    }
    function pull() {
        if (!node?.audio)
            return;
        nodeVolume = Math.max(0, Math.min(root.max, node.audio.volume));
        nodeMuted = node.audio.muted;
    }
    function emit(v: real) {
        if (node)
            nodeVolume = v;
        moved(v);
    }

    Spring {
        id: muteFade
        token: Motion.snappy
        to: root.shownMuted ? 1 : 0
        fade: true
    }

    // Ícono y nombre: el ciclador.
    Pressable {
        id: picker

        objectName: root.objectName + ".ciclar"
        x: 0
        width: Theme.space.xxl * 4
        height: parent.height
        radius: root.radius
        padding: 0
        enabled: root.enabled
        onClicked: root.cycle()

        Item {
            anchors.fill: parent

            Icon {
                x: Theme.space.sm
                y: Math.round((parent.height - height) / 2)
                name: root.icon
            }
            Text {
                x: Theme.space.sm + Theme.space.xl
                y: Math.round((parent.height - height) / 2)
                width: parent.width - x - Theme.space.sm
                text: root.label
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
                elide: Text.ElideRight
            }
        }
    }

    Slider {
        id: slider

        objectName: root.objectName + ".slider"
        x: picker.width + Theme.space.sm
        width: percent.x - x - Theme.space.sm
        anchors.verticalCenter: parent.verticalCenter
        from: 0
        to: root.max
        warnAbove: root.max > 1 ? 1 : NaN
        step: 0.01
        value: root.shownVolume
        opacity: 1 - muteFade.value * (1 - Theme.tuning.text.disabled)
        onMoved: v => root.emit(v)

        WheelHandler {
            onWheel: event => {
                const steps = notches.feed(event.angleDelta.y);
                if (steps !== 0)
                    root.wheel(steps);
            }
        }
        WheelNotches {
            id: notches
        }
    }

    Text {
        id: percent

        x: mute.x - width - Theme.space.sm
        width: Math.ceil(widest.advanceWidth)
        height: parent.height
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        text: Math.round(slider.shownValue * 100)
        font: Theme.type.label
        color: Theme.textMuted
        renderType: Theme.textRenderType

        TextMetrics {
            id: widest
            font: Theme.type.label
            text: "100"
        }
    }

    IconButton {
        id: mute

        objectName: root.objectName + ".mute"
        x: parent.width - width
        anchors.verticalCenter: parent.verticalCenter
        icon: root.shownMuted ? "volumeOff" : "volume"
        checked: root.shownMuted
        enabled: root.enabled
        onClicked: {
            if (root.node)
                root.nodeMuted = !root.nodeMuted;
            root.muteToggled();
        }
    }
}
