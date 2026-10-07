import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.ui

// La ventana del mixer: una capa propia (namespace shell-mixer, así le
// aplica el blur de ^shell-.*$) en el monitor derecho, centrada, de tamaño
// fijo. Mapeada desde el arranque y transparente, con la máscara de input
// vacía y sin teclado hasta abrir (el patrón de shell-lab: mapear cuesta
// unos 40 ms y pierde frames). Abrir es mover un resorte: fade más escala
// 0,96 → 1 con `gentle`, sale con `gentleExit`. No nace de ningún origen
// visual porque vive en otro monitor que la pastilla.
//
// Esc cierra (teclado OnDemand solo abierto); click afuera cierra con el
// mismo HyprlandFocusGrab del launcher (OnDemand, no Exclusive: ver
// MaquetaWindow).
Scope {
    id: root

    required property ShellScreen screen

    Spring {
        id: reveal
        objectName: "mixer"
        token: Mixer.open ? Motion.gentle : Motion.gentleExit
        to: Mixer.open ? 1 : 0
        fade: true
    }

    Binding {
        target: Mixer
        property: "animating"
        value: reveal.running
    }
    // Salto más grande de progreso entre dos frames (checklist).
    FrameAnimation {
        property real last: 0
        running: reveal.running
        onTriggered: {
            Mixer.maxStep = Math.max(Mixer.maxStep, Math.abs(reveal.value - last));
            last = reveal.value;
        }
    }

    PanelWindow {
        id: win

        screen: root.screen
        color: "transparent"
        mask: Region {
            item: Mixer.open ? panel : null
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "shell-mixer"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: Mixer.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        // Sin anclas: centrada en el monitor. El alto incluye el recorrido
        // de la entrada.
        implicitWidth: panel.width + Theme.shadowMargin * 2
        implicitHeight: panel.height + Theme.shadowMargin * 2 + Motion.enterOffset

        Component.onCompleted: Mixer.mapped = true

        HyprlandFocusGrab {
            id: grab
            windows: [win]
            active: Mixer.open
            onActiveChanged: console.log(`grab mixer: ${active ? "activo" : "inactivo"}`)
            onCleared: {
                console.log("grab mixer: cleared (click afuera o foco perdido)");
                if (Mixer.open)
                    Mixer.outsideClicks += 1;
                Mixer.hide();
            }
        }

        Surface {
            id: panel

            x: Theme.shadowMargin
            y: Theme.shadowMargin + Motion.offsetAt(reveal.value)
            width: content.width + content.pad * 2
            height: content.height + content.pad * 2
            opacity: Math.max(0, Math.min(1, reveal.value))
            scale: Motion.scaleAt(reveal.value)
            visible: opacity > 0
            enabled: Mixer.open
            focus: true
            material: Theme.material.thick
            radius: Theme.radius.xl

            Keys.onEscapePressed: Mixer.hide()

            MixerPanel {
                id: content
                x: pad
                y: pad
                radius: panel.radius
            }
        }
    }
}
