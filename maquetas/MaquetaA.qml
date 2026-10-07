import QtQuick
import Quickshell.Hyprland
import qs.motion
import qs.theme
import qs.ui
import qs.launcher
import qs.power
import qs.services as Services

// Maqueta A: píldora arriba que crece a barra, una por monitor.
//
// En reposo, una píldora de vidrio fino pegada al borde de arriba, al
// centro, con los workspaces de ese monitor (siempre los primeros del bloque
// del monitor, con los íconos de las ventanas de cada uno; ver
// services/Workspaces y Workspaces.qml). En el monitor principal lleva
// además la bandeja del sistema a la izquierda (Tray) y la hora y la fecha a
// la derecha, y al pasar el mouse el mismo vidrio se estira hacia la derecha
// hasta ser una barra flotante, y se espesa; los controles (volumen y
// apagado) ya están en su lugar y el vidrio los va descubriendo. El ancho en
// reposo es el del contenido: un ícono de la bandeja o un workspace que
// llega o se va lo cambia por resorte. En los laterales no se revela: solo
// los workspaces. El alto es el mismo en todas, así la reserva es igual y
// las ventanas quedan alineadas entre pantallas.
//
// En cualquier monitor, la pastilla es el launcher: al abrirlo
// (Launcher.open, en el monitor que diga Launcher.screenName) el mismo
// vidrio crece hacia abajo y a los costados hasta ser el panel del buscador,
// y el reloj y los workspaces se apagan mientras aparecen el campo y la
// lista; al cerrar vuelve a la pastilla. Lo mismo con el menú de apagado
// (Power.open): la pastilla se transforma en las tres opciones. La ventana
// ya tiene el alto del panel más alto desde el arranque, así que abrir es
// solo mover resortes. Los dos no conviven: abrir uno cierra el otro.
//
// En el principal, además, la pastilla convive con las ventanas según el
// modo de `Barra` (los laterales no cambian):
//
// - flotante: no reserva nada, las ventanas suben hasta arriba. Si alguna
//   del workspace activo cruza la pastilla (Services.Clients, por eventos),
//   la pastilla se repliega a una rayita pegada al borde de arriba; vuelve
//   con el mouse sobre la rayita (la zona de input es solo esa), al abrir el
//   launcher o cuando nada la cruza. Al irse el mouse espera
//   Motion.lingerMs y se repliega.
// - muesca: pegada arriba a Theme.notchGap, con menos aire adentro (el
//   texto y los íconos miden lo mismo) y reserva exactamente su alto +
//   notchGap, sin descontar gaps_out: ese se pone en 1 para este monitor en
//   la config de Hyprland.
MaquetaWindow {
    id: root

    edge: Qt.TopEdge
    // Monitor principal: con reloj y reveal. Laterales: solo workspaces.
    property bool main: true
    expands: main

    // --- Modo (solo en el principal) ---------------------------------------

    readonly property bool flotante: main && Barra.flotante
    readonly property bool muesca: main && Barra.muesca

    edgeGap: muesca ? Theme.notchGap : Theme.space.xs
    windowGap: muesca ? 0 : edgeGap
    subtractGaps: !muesca
    reservable: !flotante

    // El cambio de modo mueve la pastilla y le cambia el aire: por resorte,
    // como todo. Lo que reserva no se anima (sería un reconfigure del
    // compositor por frame): usa los destinos.
    readonly property int padVTarget: muesca ? Theme.space.xs : Theme.space.sm
    readonly property int restPadTarget: muesca ? Theme.space.md : Theme.space.lg
    Spring {
        id: padVSpring
        token: Motion.smooth
        to: root.padVTarget
    }
    Spring {
        id: restPadSpring
        token: Motion.smooth
        to: root.restPadTarget
    }
    Spring {
        id: edgeGapSpring
        token: Motion.smooth
        to: root.edgeGap
    }

    // Relleno de la barra a los costados de los controles.
    readonly property int pad: Theme.space.sm
    // Relleno de la píldora arriba y abajo del reloj.
    readonly property real padV: padVSpring.value
    // Relleno de la píldora en reposo, a los costados.
    readonly property real restPad: restPadSpring.value
    // Separación entre la bandeja, los workspaces y el reloj.
    readonly property int wsGap: Theme.space.sm
    // Separación mínima entre lo de reposo y los controles revelados.
    readonly property int gap: Theme.space.xl

    // --- Repliegue (modo flotante) ------------------------------------------

    // La pastilla en reposo, en coordenadas del monitor (la ventana va de
    // borde a borde y está pegada arriba). Es el destino, no lo que se ve:
    // si usara lo dibujado, replegarse la descubriría y volvería a salir.
    readonly property rect restRect: Qt.rect((width - restW) / 2, edgeGap, restW, barH)
    // Alguna ventana del workspace activo cruza la pastilla (con el hueco
    // que debería quedar entre las dos).
    readonly property bool covered: flotante && Services.Clients.covers(screen.name, Qt.rect(restRect.x - windowGap, restRect.y - windowGap, restRect.width + windowGap * 2, restRect.height + windowGap * 2))
    // El mouse está encima o se fue hace menos de Motion.lingerMs.
    property bool linger: false
    collapsed: shown && covered && !linger && !holding && !pinned
    property int collapses: 0

    onHoveredChanged: {
        if (hovered) {
            lingerTimer.stop();
            linger = true;
        } else {
            lingerTimer.restart();
        }
    }
    onCollapsedChanged: {
        if (collapsed)
            collapses += 1;
    }
    Timer {
        id: lingerTimer
        interval: Motion.lingerMs
        onTriggered: root.linger = false
    }

    // 0 = pastilla, 1 = rayita. Replegarse es una salida (sin rebote);
    // volver, una entrada.
    Spring {
        id: collapseSpring
        objectName: "repliegue"
        token: root.collapsed ? Motion.smoothExit : Motion.smooth
        to: root.collapsed ? 1 : 0
    }
    Spring {
        id: collapseFade
        token: collapseSpring.token
        to: collapseSpring.to
        fade: true
    }
    readonly property real cProgress: collapseSpring.value
    readonly property real cFade: Math.max(0, Math.min(1, Motion.reducedMotion ? collapseFade.value : cProgress))
    collapsedZone: edgeRect(restW, Theme.strip + edgeGap)

    Binding {
        target: Barra
        property: "covered"
        value: root.covered
        when: root.main
    }
    Binding {
        target: Barra
        property: "collapsed"
        value: root.collapsed
        when: root.main
    }
    Binding {
        target: Barra
        property: "collapse"
        value: root.cProgress
        when: root.main
    }
    Binding {
        target: Barra
        property: "linger"
        value: root.linger
        when: root.main
    }
    Binding {
        target: Barra
        property: "exclusive"
        value: root.exclusiveZone
        when: root.main
    }
    Binding {
        target: Barra
        property: "pill"
        value: root.restRect
        when: root.main
    }
    Binding {
        target: Barra
        property: "collapses"
        value: root.collapses
        when: root.main
    }

    // Workspaces a mostrar. `wsOverride` reemplaza los reales (para el
    // wsspam de Maquetas); null = los de Hyprland.
    property var wsOverride: null
    readonly property var ws: wsOverride ?? Services.Workspaces.of(root.screen.name)

    // --- Launcher y menú de apagado (en cualquier monitor) -----------------

    // El launcher está (o estuvo) en esta pastilla.
    readonly property bool launcherHere: Launcher.screenName === screen.name
    readonly property bool launcherOn: shown && Launcher.open && launcherHere
    readonly property int launcherW: Theme.space.xxl * 18
    // 0 = pastilla, 1 = panel del launcher. Puede pasarse de 1 por el rebote.
    readonly property real lProgress: launcherSpring.value
    readonly property real lFade: Math.max(0, Math.min(1, Motion.reducedMotion ? launcherFade.value : lProgress))
    readonly property bool launcherAnimating: launcherSpring.running || launcherFade.running || launcherPanel.animating

    Spring {
        id: launcherSpring
        objectName: "launcher"
        token: root.launcherOn ? Motion.smooth : Motion.smoothExit
        to: root.launcherOn ? 1 : 0
    }
    Spring {
        id: launcherFade
        token: launcherSpring.token
        to: launcherSpring.to
        fade: true
    }
    // El menú de apagado está (o estuvo) en esta pastilla.
    readonly property bool powerHere: Power.screenName === screen.name
    readonly property bool powerOn: shown && Power.open && powerHere
    readonly property int powerW: Theme.space.xxl * 7
    // 0 = pastilla, 1 = menú de apagado.
    readonly property real pProgress: powerSpring.value
    readonly property real pFade: Math.max(0, Math.min(1, Motion.reducedMotion ? powerFade.value : pProgress))
    readonly property bool powerAnimating: powerSpring.running || powerFade.running || powerPanel.animating

    Spring {
        id: powerSpring
        objectName: "power"
        token: root.powerOn ? Motion.smooth : Motion.smoothExit
        to: root.powerOn ? 1 : 0
    }
    Spring {
        id: powerFade
        token: powerSpring.token
        to: powerSpring.to
        fade: true
    }

    // Algo tomó la pastilla (el launcher o el menú de apagado).
    readonly property bool holding: launcherOn || powerOn
    // 0 = pastilla, 1 = algún panel: lo que se apaga de la pastilla y lo
    // que cambia de forma usa esto.
    readonly property real panelFade: Math.max(lFade, pFade)
    readonly property real restFade: (1 - lFade) * (1 - pFade)

    held: holding
    heldZone: launcherOn ? edgeRect(launcherW, edgeGap + launcherPanel.implicitHeight) : edgeRect(powerW, edgeGap + powerPanel.implicitHeight)
    extraAnimating: launcherAnimating || powerAnimating || collapseSpring.running || collapseFade.running || padVSpring.running || restPadSpring.running || edgeGapSpring.running

    // Click afuera del launcher o del menú abierto: lo cierra (además de
    // Esc). Mientras está abierto la ventana tiene el foco tomado; apretar
    // fuera de ella lo suelta y eso es `cleared`. El grab se activa un
    // `micro` después de abrir: pedido en el mismo frame que el teclado
    // exclusivo, Hyprland lo limpiaba al instante (medido: con 0 ms se
    // cierra solo, con `micro` no).
    Timer {
        id: grabDelay
        property bool armed: false
        interval: Motion.micro
        onTriggered: armed = root.holding
    }
    onHoldingChanged: { if (holding) grabDelay.restart(); else { grabDelay.stop(); grabDelay.armed = false; } }
    HyprlandFocusGrab {
        windows: [root]
        active: grabDelay.armed
        onCleared: {
            Launcher.hide();
            Power.hide();
        }
    }

    // Le avisa al estado si hay algo moviéndose y mide el salto más grande
    // de progreso entre dos frames (para `launcher status` y el checklist).
    // Con reducedMotion el resorte que mueve salta al destino a propósito:
    // ahí lo que se ve es el fade, y es eso lo que se mide.
    Binding {
        target: Launcher
        property: "animating"
        value: root.launcherAnimating
        when: root.launcherHere
    }
    FrameAnimation {
        property real last: 0

        running: root.launcherHere && root.launcherAnimating
        onTriggered: {
            Launcher.maxStep = Math.max(Launcher.maxStep, Math.abs(root.lFade - last));
            last = root.lFade;
        }
    }
    Binding {
        target: Power
        property: "animating"
        value: root.powerAnimating
        when: root.powerHere
    }
    FrameAnimation {
        property real last: 0

        running: root.powerHere && root.powerAnimating
        onTriggered: {
            Power.maxStep = Math.max(Power.maxStep, Math.abs(root.pFade - last));
            last = root.pFade;
        }
    }

    // Lo que se mide pasa por un resorte: si cambia la fuente o la fecha, la
    // píldora se acomoda en vez de saltar. El ancho de los workspaces ya
    // viene por resorte.
    Spring {
        id: clockW
        token: Motion.smooth
        to: clock.implicitWidth
    }
    Spring {
        id: clockH
        token: Motion.smooth
        to: clock.implicitHeight
    }
    Spring {
        id: sideW
        token: Motion.smooth
        to: right.implicitWidth
    }

    // La bandeja con su separación. Sin ítems no ocupa nada: la separación
    // entra con el primer ícono, al ritmo del ancho de la bandeja.
    readonly property real trayExt: main ? tray.implicitWidth + wsGap * Math.min(1, tray.implicitWidth / Theme.hitTarget) : 0
    readonly property real restW: restPad * 2 + trayExt + workspaces.implicitWidth + (main ? wsGap + clockW.value : 0)
    // Lo que la barra se estira hacia la derecha al revelarse: los controles
    // con su aire. A la izquierda no crece: ahí ya está la bandeja.
    readonly property real ext: main ? pad + sideW.value + gap - restPad : 0
    readonly property real openW: restW + ext
    // Un solo alto, en reposo y revelada, en todos los monitores: el del
    // reloj con su aire, y nunca menos que un control. En los laterales el
    // reloj no se ve pero se mide igual.
    readonly property real barH: Math.max(clockH.value + padV * 2, Theme.hitTarget)
    // Borde izquierdo de la píldora en reposo.
    readonly property real restX: (width - restW) / 2
    // Lo que se ve de la pastilla con el repliegue: de la pastilla (o el
    // launcher) a la rayita, pegada al borde.
    readonly property real stripH: Theme.strip

    // Lo reservado sale de los destinos, no de los resortes.
    restExtent: Math.max(clock.implicitHeight + padVTarget * 2, Theme.hitTarget)
    openExtent: restExtent
    restZone: edgeRect(restW, edgeGap + barH)
    openZone: edgeRectAt(restX - slack, openW + slack * 2, edgeGap + barH + slack)

    // De borde a borde: así la ventana no cambia de tamaño cada vez que
    // aparece o se va un workspace (eso es un reconfigure del compositor
    // por frame). Lo que recibe input lo decide la máscara.
    anchors.left: true
    anchors.right: true
    // Deja lugar al panel más alto (launcher o apagado) desde el arranque:
    // cambiar el tamaño de la ventana al abrir sería un reconfigure del
    // compositor.
    implicitHeight: Math.ceil(edgeGap + Math.max(barH + slack, launcherPanel.maxHeight, powerPanel.maxHeight) + Theme.shadowMargin)

    Surface {
        id: bar

        width: root.lerp(root.lerp(root.lerp(root.lerp(root.restW, root.openW, root.progress), root.launcherW, root.lProgress), root.powerW, root.pProgress), root.restW, root.cProgress)
        height: root.px(root.lerp(root.lerp(root.lerp(root.barH, launcherPanel.implicitHeight, root.lProgress), powerPanel.implicitHeight, root.pProgress), root.stripH, root.cProgress))
        // Revelada crece desde su borde izquierdo; los paneles van centrados.
        x: root.px(root.lerp(root.lerp(root.lerp(root.restX, (root.width - root.launcherW) / 2, root.lProgress), (root.width - root.powerW) / 2, root.pProgress), root.restX, root.cProgress))
        y: root.px(root.lerp(root.fromEdge(edgeGapSpring.value, height), 0, root.cProgress))
        // Pastilla: redonda. Paneles: el radio grande.
        radius: root.lerp(height / 2, Theme.radius.xl, root.panelFade)
        // La rayita va más densa que la pastilla: tiene que verse sobre una
        // ventana.
        material: root.mix(root.mix(root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress), Theme.material.thick, root.panelFade), Theme.material.regular, root.cFade)
    }

    // El launcher, centrado en el vidrio y recortado a él: el vidrio lo
    // descubre al crecer.
    Item {
        x: bar.x
        y: bar.y
        width: bar.width
        height: bar.height
        clip: true

        LauncherPanel {
            id: launcherPanel

            x: Math.round((parent.width - width) / 2)
            y: 0
            width: root.launcherW
            fieldHeight: root.barH
            radius: Theme.radius.xl
            opacity: root.lFade * root.lFade
            enabled: root.launcherOn
        }
    }

    // El menú de apagado, igual que el launcher.
    Item {
        x: bar.x
        y: bar.y
        width: bar.width
        height: bar.height
        clip: true

        PowerPanel {
            id: powerPanel

            x: Math.round((parent.width - width) / 2)
            y: 0
            width: root.powerW
            radius: Theme.radius.xl
            opacity: root.pFade * root.pFade
            enabled: root.powerOn
        }
    }

    // Los controles quedan quietos en su lugar final: el vidrio, al crecer,
    // los descubre.
    Item {
        id: uncover

        x: bar.x
        y: bar.y
        width: bar.width
        height: bar.height
        clip: true
        opacity: root.contentFade
        enabled: root.revealed
        visible: root.main

        // Los controles van en una caja de sideW pegada a la punta derecha
        // de la barra.
        RightControls {
            id: right

            fake: root.fake
            x: Math.round(root.restX + root.restW + root.ext - root.pad - sideW.value) - uncover.x
            y: Math.round((uncover.height - height) / 2)
            // El menú de apagado se abre en esta misma pastilla.
            onPower: Power.show(root.screen.name)
        }
    }

    // La bandeja del sistema, solo en el principal, en la punta izquierda.
    Tray {
        id: tray

        window: root
        visible: root.main
        opacity: root.restFade * (1 - root.cFade)
        enabled: root.main && !root.holding && !root.collapsed
        x: root.px(root.restX + root.restPad)
        y: root.px(bar.y + (bar.height - height) / 2)
        width: implicitWidth
        height: implicitHeight
    }

    Workspaces {
        id: workspaces

        items: root.ws.shown
        current: root.ws.active
        onPicked: id => Services.Workspaces.goTo(id)
        opacity: root.restFade * (1 - root.cFade)
        enabled: !root.holding && !root.collapsed
        x: root.px(root.restX + root.restPad + root.trayExt)
        y: root.px(bar.y + (bar.height - height) / 2)
        width: implicitWidth
        height: implicitHeight
    }

    Clock {
        id: clock

        fake: root.fake
        visible: root.main
        opacity: root.restFade * (1 - root.cFade)
        width: implicitWidth
        height: implicitHeight
        x: root.px(workspaces.x + workspaces.width + root.wsGap)
        y: root.px(bar.y + (bar.height - height) / 2)
    }
}
