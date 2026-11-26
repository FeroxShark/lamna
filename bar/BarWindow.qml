import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.ui as Ui
import qs.services as Services

// Ventana de una maqueta del elemento siempre visible (CLAUDE.md §6, Fase 3).
// Las tres variantes heredan de acá: la ventana, la zona que recibe el mouse,
// la ruedita del volumen y los dos resortes (reveal y presencia).
//
// Las tres están instanciadas y mapeadas desde el arranque. La que no está
// elegida es transparente, con máscara de input vacía y sin zona exclusiva:
// cambiar de variante y revelar son solo resortes, nada se crea al hover.
//
// La variante pone su contenido como hijos y define `restZone` y `openZone`:
// el rectángulo (en coordenadas de la ventana) que recibe el mouse en reposo
// y revelada. La zona en reposo tiene que llegar hasta el borde de la
// pantalla, así que tirar el mouse contra el borde también revela.
PanelWindow {
    id: root

    required property FakeData fake
    // Es la variante elegida.
    property bool shown: false
    // Revelada aunque el mouse no esté: para probar por IPC.
    property bool pinned: false
    // Revelada como con el mouse encima, sin mouse: Super apretada
    // (Barra.peeking). Es el mismo estado que el hover, no uno aparte.
    property bool peeked: false
    // Reserva la franja del elemento en reposo para que las ventanas no lo tapen.
    property bool reserve: true
    // Lo mismo, pero dicho por la variante: false = este elemento no reserva
    // aunque `reserve` esté (la pastilla flotante de Barra).
    property bool reservable: true
    // Descontar los gaps_out de Hyprland de la reserva (ver `reservation`).
    // false = reservar exactamente edgeGap + alto + windowGap (la muesca).
    property bool subtractGaps: true
    // false = no se revela con el mouse: queda en reposo (los monitores
    // laterales de la A).
    property bool expands: true
    // Borde de la pantalla donde vive: Qt.TopEdge o Qt.BottomEdge.
    property int edge: Qt.TopEdge
    // Lo que ocupa el elemento en reposo y revelado, medido desde su borde
    // de la ventana (de edgeGap hacia adentro).
    property real restExtent: 0
    property real openExtent: restExtent
    property rect restZone
    property rect openZone
    // Otra cosa tomó el elemento (el launcher creció desde la pastilla): no
    // se revela con el mouse, la zona de input es `heldZone` y la ventana
    // pide el teclado a demanda (OnDemand; el foco se lo da el
    // HyprlandFocusGrab de la variante). Vuelve a None al soltar, así
    // cerrado no roba el foco.
    //
    // No es Exclusive a propósito: Hyprland 0.56 trata a una capa exclusiva
    // como si estuviera debajo del puntero en toda la pantalla (InputManager
    // mouseMoveUnified, "forced above all": si el cursor no está sobre su
    // región de input, foundSurface pasa a ser la capa igual), así que un
    // grab de foco nunca ve un click "afuera" y no se limpia. Además, pasar
    // a Exclusive limpia el grab que hubiera (LayerSurface, "if now
    // exclusive and not previously": setGrab(nullptr)).
    property bool held: false
    property rect heldZone
    // El elemento está replegado (la pastilla flotante, cuando una ventana la
    // cruza): no se revela con el mouse hasta que entra en `collapsedZone`,
    // que es chica para no taparle los clicks al resto del borde.
    property bool collapsed: false
    property rect collapsedZone
    // Un popup nacido de la pastilla revelada está abierto (el selector de
    // salida): sigue revelada aunque el mouse se vaya al popup, la zona de
    // input es la pastilla (`openZone`) más `pickZone` (el rect del popup,
    // solo) y la ventana pide el teclado a demanda, como con `held`. Son dos
    // rectángulos, no su caja envolvente: lo transparente que queda entre el
    // popup y el resto de la pastilla no es de esta ventana, así que un click
    // ahí cae en lo que haya debajo y el HyprlandFocusGrab lo ve como "click
    // afuera" (Ferox, 2026-10-07). Un click en la pastilla misma fuera del
    // popup, sobre algo que no lo toma (el reloj, el vidrio), sale por
    // `pressedOutsidePick`: la variante cierra el popup.
    property bool picking: false
    property rect pickZone
    // Más rectángulos del popup (hasta tres, sueltos: los submenús del menú
    // de la bandeja), que cuentan igual que `pickZone`.
    property var pickExtra: []
    // Un popup que se abre solo con el mouse encima (el slider del volumen):
    // suma su rect a la máscara mientras `hoverZoneOn`, sin pedir teclado ni
    // grab (no es `picking`).
    property bool hoverZoneOn: false
    property rect hoverZone

    // Modo cafeína (Services.Cafeina): además de frenar el apagado y el
    // bloqueo del shell, un inhibidor de idle de Wayland (esta ventana está
    // siempre mapeada) para lo externo que lo respeta, como hypridle.
    IdleInhibitor {
        enabled: root.shown && Services.Caffeine.active
        window: root
    }
    signal pressedOutsidePick()
    // El mouse se fue de la pastilla y del popup hace Motion.lingerMs (la
    // gracia para cruzar el hueco entre los dos): la variante lo cierra.
    // Solo cuenta si el mouse estuvo adentro desde que se abrió (abierto por
    // IPC con el mouse en otro lado, no se cierra solo). Se mira la posición
    // y no solo `hovered`: con el HyprlandFocusGrab activo la ventana tiene
    // el foco del puntero y `hovered` puede quedar en true con el cursor
    // lejos (ver Tray en MaquetaA).
    signal pickLeft()
    readonly property bool pointerInPick: picking && hover.hovered && (inRect(hover.point.position, openZone) || inPick(hover.point.position))
    property bool _pickArmed: false
    onPickingChanged: _pickArmed = picking && pointerInPick
    onPointerInPickChanged: {
        if (pointerInPick)
            _pickArmed = true;
    }
    // Resortes propios de la variante que también cuentan como animación
    // (para alinear al píxel solo cuando todo está quieto).
    property bool extraAnimating: false

    // El mouse está en la zona, o se fue hace menos de Motion.lingerMs.
    property bool linger: false
    // El reveal también espera el linger (la variante lo pide cuando, al
    // irse el mouse, además se va a replegar: la pastilla flotante cubierta).
    // Así el cierre y el repliegue salen en el mismo tick y son un solo
    // movimiento, como la apertura, y no "se achica y después se mete" en
    // dos fases (Ferox, 2026-10-07). Si no se va a replegar, cierra apenas
    // se va el mouse, como siempre.
    property bool lingers: false
    // El mouse encima la revela (Ajustes.hoverReveal: la variante lo apaga
    // en el principal). Apagado, solo Super, un popup o un pin.
    property bool hoverReveals: true
    readonly property bool revealed: shown && expands && !held && ((hoverReveals && (hover.hovered || (lingers && linger))) || pinned || picking || peeked)
    // 0 = reposo, 1 = revelada. Puede pasarse un poco de 1 por el rebote.
    readonly property real progress: reveal.value
    // El mismo progreso para opacidades y colores. Con reducedMotion lo que
    // se mueve salta y esto hace un fade corto.
    readonly property real fadeProgress: Math.max(0, Math.min(1, Motion.reducedMotion ? revealFade.value : progress))
    // Lo revelado que no es vidrio (controles) aparece cuando el vidrio ya
    // les hizo lugar: el cuadrado del progreso tarda en arrancar.
    readonly property real contentFade: fadeProgress * fadeProgress
    // 0 = variante no elegida, 1 = a la vista.
    readonly property real presence: presenceSpring.value
    readonly property bool animating: reveal.running || revealFade.running || presenceSpring.running || extraAnimating
    // Veces que el mouse real entró en la zona: si queda en 0, el input no llega.
    property int hovers: 0
    // El mouse está en la zona.
    readonly property alias hovered: hover.hovered

    readonly property bool top: edge === Qt.TopEdge
    // Separación del elemento con el borde de la pantalla. Chica: cada píxel
    // que el elemento no usa lo ganan las ventanas en alto. La variante puede
    // cambiarla (la muesca va a Theme.notchGap).
    property int edgeGap: Theme.space.xs
    // Separación del elemento con las ventanas: la misma que con el borde,
    // así el elemento queda centrado en su franja (Ferox, 2026-10-06).
    property int windowGap: edgeGap
    // Lo que la zona revelada se estira alrededor del vidrio, para que salir
    // por un pelo no la cierre.
    readonly property int slack: Theme.space.lg

    default property alias content: stage.data

    // y de algo de alto `h` que está a `d` del borde.
    function fromEdge(d: real, h: real): real {
        return top ? d : height - d - h;
    }
    // Zona de ancho `w` centrada, que va desde el borde de la pantalla hasta
    // `depth` hacia adentro.
    function edgeRect(w: real, depth: real): rect {
        return edgeRectAt((width - w) / 2, w, depth);
    }
    // La misma zona, con el borde izquierdo en `x` (para una que no está
    // centrada: la pastilla que se revela hacia un solo lado).
    function edgeRectAt(x: real, w: real, depth: real): rect {
        return Qt.rect(Math.round(x), top ? 0 : height - depth, Math.round(w), Math.ceil(depth));
    }
    function inRect(p: point, r: rect): bool {
        return p.x >= r.x && p.x < r.x + r.width && p.y >= r.y && p.y < r.y + r.height;
    }
    // Dentro del popup: `pickZone` o alguno de `pickExtra`.
    function inPick(p: point): bool {
        if (inRect(p, pickZone))
            return true;
        for (let i = 0; i < pickExtra.length; i++) {
            if (inRect(p, pickExtra[i]))
                return true;
        }
        return false;
    }
    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }
    function mix(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(lerp(a.r, b.r, k), lerp(a.g, b.g, k), lerp(a.b, b.b, k), lerp(a.a, b.a, k));
    }
    // Para las capturas (`ipc call barra capturar RUTA`): lo que dibuja la
    // ventana, con fondo transparente.
    function capturar(path: string) {
        stage.grabToImage(r => r.saveToFile(path));
    }
    // Alineado al píxel solo cuando está quieto (SMOOTHNESS §5).
    function px(v: real): real {
        return animating ? v : Math.round(v);
    }

    // Hyprland suma sus gaps_out a lo reservado, así que se descuentan. Si
    // gaps_out ya es más grande que edgeGap + alto + windowGap, la zona
    // exclusiva no puede ser negativa: queda en 0 y el hueco de abajo lo
    // decide Hyprland (sale más grande que windowGap).
    readonly property int reservation: Math.max(0, Math.ceil(edgeGap + restExtent + windowGap - (subtractGaps ? HyprlandGaps.at(edge) : 0)))

    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: !shown || !reserve ? 0 : reservable && (HyprlandGaps.ready || !subtractGaps) ? reservation : 0
    mask: Region {
        item: root.shown ? zone : null
        regions: [
            Region {
                item: root.shown && root.picking ? pickItem : null
            },
            Region {
                item: root.shown && root.picking && root.pickExtra.length > 0 ? pickExtra0 : null
            },
            Region {
                item: root.shown && root.picking && root.pickExtra.length > 1 ? pickExtra1 : null
            },
            Region {
                item: root.shown && root.picking && root.pickExtra.length > 2 ? pickExtra2 : null
            },
            Region {
                item: root.shown && root.hoverZoneOn ? hoverItem : null
            }
        ]
    }
    WlrLayershell.namespace: "shell-maqueta"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: held || picking ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    anchors.top: top
    anchors.bottom: !top

    Spring {
        id: reveal
        token: root.revealed ? Motion.smooth : Motion.smoothExit
        to: root.revealed ? 1 : 0
    }
    Spring {
        id: revealFade
        token: reveal.token
        to: reveal.to
        fade: true
    }
    Spring {
        id: presenceSpring
        token: root.shown ? Motion.gentle : Motion.gentleExit
        to: root.shown ? 1 : 0
        fade: true
    }

    Item {
        id: body

        anchors.fill: parent

        // La máscara deja entrar el mouse solo en la zona, así que esto es
        // "el mouse está en la zona". La zona crece apenas se revela y se
        // achica apenas se cierra: no depende de cómo va la animación.
        HoverHandler {
            id: hover
            onHoveredChanged: {
                if (hovered) {
                    root.hovers += 1;
                    lingerTimer.stop();
                    root.linger = true;
                } else {
                    lingerTimer.restart();
                }
            }
        }
        Timer {
            id: lingerTimer
            interval: Motion.lingerMs
            onTriggered: root.linger = false
        }
        // El gesto firma: la ruedita sobre el shell mueve el volumen (se
        // apaga en la Configuración, Ajustes.wheelVolume). Un paso por muesca
        // aunque llegue en pedacitos (ui/WheelNotches).
        WheelHandler {
            enabled: !root.held && Services.Settings.wheelVolume
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const steps = volumeNotches.feed(event.angleDelta.y);
                if (steps !== 0)
                    Services.Audio.nudgeVolume(steps);
            }
        }
        Ui.WheelNotches {
            id: volumeNotches
        }

        Item {
            id: zone

            readonly property rect r: root.held ? root.heldZone : root.revealed ? root.openZone : root.collapsed ? root.collapsedZone : root.restZone

            x: r.x
            y: r.y
            width: r.width
            height: r.height
        }
        // El popup abierto, sumado a la máscara mientras `picking`.
        Item {
            id: pickItem

            x: root.pickZone.x
            y: root.pickZone.y
            width: root.pickZone.width
            height: root.pickZone.height
        }
        Item {
            id: hoverItem

            x: root.hoverZone.x
            y: root.hoverZone.y
            width: root.hoverZone.width
            height: root.hoverZone.height
        }
        PickRect {
            id: pickExtra0
            index: 0
        }
        PickRect {
            id: pickExtra1
            index: 1
        }
        PickRect {
            id: pickExtra2
            index: 2
        }
        // Debajo de todo el contenido: un press que ningún control tomó
        // (reloj, vidrio) con el popup abierto. Dentro del popup no cuenta.
        MouseArea {
            anchors.fill: parent
            enabled: root.picking
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                if (root.inPick(Qt.point(mouse.x, mouse.y))) {
                    mouse.accepted = false;
                    return;
                }
                root.pressedOutsidePick();
            }
        }
        Timer {
            interval: Motion.lingerMs
            running: root.picking && root._pickArmed && !root.pointerInPick && !root.pinned
            onTriggered: root.pickLeft()
        }

        // Al elegirla entra desde su borde; al dejarla vuelve a él.
        Item {
            id: stage

            anchors.fill: parent
            opacity: Math.max(0, Math.min(1, root.presence))

            transform: Translate {
                y: (root.top ? -1 : 1) * Motion.offsetAt(root.presence)
            }
        }
    }

    // Uno de `pickExtra`, para la máscara.
    component PickRect: Item {
        property int index
        readonly property rect r: root.pickExtra[index] ?? Qt.rect(0, 0, 0, 0)

        x: r.x
        y: r.y
        width: r.width
        height: r.height
    }
}
