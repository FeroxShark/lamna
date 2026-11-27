import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// La pieza "bateria" de la pastilla revelada (MaquetaA): todos los
// periféricos con batería (Services.Bateria.devices), cada uno un
// BatteryDevice (ícono de su tipo, anillo con el nivel y el porcentaje).
// Hasta `maxInline` (2) van en línea; con más, un botón "…" (zona de click
// Theme.hitTarget, Pressable) los extiende todos en línea y otro click los
// pliega. Al dejar de estar revelada la pastilla (`open`), se pliega sola.
//
// Movimiento (SMOOTHNESS §3, §5): el ancho propio (`implicitWidth`) es el de
// destino y MaquetaA lo sigue con su resorte `batW`: el vidrio descubre lo
// que hay. Adentro, el "…" se corre con un resorte y los que entran nacen
// desde él (se mueven de su lugar a su ranura y suben de opacidad con otro
// resorte); al plegar vuelven a él. Sin relayout por frame: todo es `x` y
// `opacity`. Las ranuras miden lo mismo (un dispositivo con "100 %"
// reservado), así un número que cambia no mueve a nadie.
//
// `growLeft`: la pieza está a la izquierda de la hora; el borde quieto es el
// derecho y la lista se arma desde ahí (el primero junto a la hora).
Item {
    id: root

    // La pastilla está revelada: al dejar de estarlo, se pliega.
    property bool open: true
    property bool growLeft: false
    // Cuántos van en línea sin extender.
    readonly property int maxInline: 2

    readonly property var devices: Services.Batteries.devices
    readonly property int count: devices.length
    readonly property bool overflow: count > maxInline
    property bool expanded: false
    // Extendida de verdad: hace falta que haya algo que extender.
    readonly property bool wide: expanded && overflow

    // Una ranura de dispositivo, y lo que se separa de la siguiente.
    readonly property real devW: probe.devWidth
    readonly property real gap: Theme.space.md
    readonly property real lead: (Theme.hitTarget - probe.ring) / 2
    readonly property int slots: wide ? count : Math.min(count, maxInline)

    // Desde el borde quieto hasta el final de la ranura k (contando k ranuras).
    function endOf(k: int): real {
        return lead + k * (devW + gap) - gap;
    }
    function slotAt(i: int): real {
        return lead + i * (devW + gap);
    }
    // Dónde queda el "…" (su borde cercano) con k ranuras.
    function dotsFor(k: int): real {
        return endOf(k) + Theme.space.xs;
    }
    // El borde cercano de algo de ancho `w` que está a `off` del borde quieto.
    function place(off: real, w: real): real {
        return growLeft ? implicitWidth - off - w : off;
    }

    // Alguno de los resortes de acá adentro se está moviendo (MaquetaA lo suma
    // a `extraAnimating`).
    readonly property bool animating: expand.running || dotsSlide.running || dotsFade.running || dotsOn.running

    // La punta lejana lleva el mismo aire que la quieta (`lead`): en la punta
    // de la pastilla, el anillo queda a la misma distancia del borde que de
    // arriba y abajo (Ferox 2026-11-15).
    implicitWidth: overflow ? dotsFor(slots) + Theme.hitTarget : count > 0 ? endOf(slots) + lead : lead
    implicitHeight: Theme.hitTarget

    onOpenChanged: {
        if (!open)
            expanded = false;
    }
    onOverflowChanged: {
        if (!overflow)
            expanded = false;
    }

    // Para medir una ranura sin depender de que haya dispositivos.
    BatteryDevice {
        id: probe

        visible: false
        width: 0
        height: 0
    }

    // 0 = plegada, 1 = extendida: lo que corre a los que nacen del "…".
    Spring {
        id: expand
        token: root.wide ? Motion.smooth : Motion.smoothExit
        to: root.wide ? 1 : 0
    }
    Spring {
        id: dotsSlide
        token: Motion.smooth
        to: root.dotsFor(root.slots)
        precision: 0.05
    }
    Spring {
        id: dotsFade
        token: Motion.smooth
        to: root.overflow ? 1 : 0
        fade: true
    }
    Spring {
        id: dotsOn
        token: Motion.snappy
        to: root.wide ? 1 : 0
        fade: true
    }

    Repeater {
        model: root.count

        BatteryDevice {
            id: entry

            required property int index
            readonly property bool inline: index < root.maxInline
            // Nace en 0 y sube: ningún dispositivo aparece de golpe.
            property bool born: false
            // Los de adentro, quietos en su ranura; los extendidos nacen del
            // "…" y viajan a la suya.
            readonly property real from: root.dotsFor(root.maxInline)
            readonly property real off: inline ? root.slotAt(index) : from + (root.slotAt(index) - from) * expand.value

            dev: root.devices[index] ?? null
            shown: born && (inline || root.wide)
            x: Math.round(root.place(off, width))
            y: Math.round((root.height - height) / 2)
            width: implicitWidth
            height: implicitHeight
            Component.onCompleted: Qt.callLater(() => entry.born = true)
        }
    }

    Pressable {
        id: more

        objectName: "battery.more"
        visible: dotsFade.value > 0.01
        opacity: dotsFade.value
        x: Math.round(root.place(dotsSlide.value, width))
        y: Math.round((root.height - height) / 2)
        width: Theme.hitTarget
        height: Theme.hitTarget
        radius: Theme.hitTarget / 2
        onClicked: root.expanded = !root.expanded

        // Tres puntos: el color pasa de apagado a texto cuando está extendida.
        Row {
            anchors.centerIn: parent
            spacing: Theme.space.xs - 1

            Repeater {
                model: 3

                Rectangle {
                    width: Theme.space.xs - 1
                    height: width
                    radius: width / 2
                    color: Theme.mix(Theme.textMuted, Theme.text, dotsOn.value)
                }
            }
        }
    }
}
