import QtQuick
import Quickshell.Hyprland
import qs.motion
import qs.theme
import qs.ui
import qs.launcher
import qs.power
import qs.services as Services

// Maqueta A: píldora arriba que crece a barra, la misma en cada monitor
// (pedido de Ferox 2026-10-07: antes los laterales tenían solo workspaces).
//
// En reposo, una píldora de vidrio fino pegada al borde de arriba, al
// centro. La hora y la fecha van en el centro exacto del monitor (y de la
// pastilla), siempre: a su izquierda los workspaces de ese monitor (el
// activo y los ocupados, con los íconos de las ventanas de cada uno; ver
// services/Workspaces y Workspaces.qml) y a su derecha la bandeja del
// sistema replegada en un botón (Tray, una vista por monitor del mismo
// servicio). Al pasar el mouse el mismo vidrio crece hacia los dos lados
// por igual y se espesa: a la derecha descubre los controles (volumen y
// apagado), que ya están en su lugar, y a la izquierda hace el mismo lugar.
// Los workspaces vacíos del bloque del monitor son el equilibrador (pedido
// de Ferox 2026-10-07): si el lado derecho es más ancho (la bandeja, o los
// controles revelados), se agregan a la izquierda los vacíos de menor
// número que entren, en orden, y lo que no llena una ranura entera queda
// como aire; así la hora no se mueve. El alto es el mismo en todas, así la
// reserva es igual y las ventanas quedan alineadas entre pantallas. `main`
// es solo la del monitor principal: la que escribe el estado en `Barra` y
// se anota en el checklist; lo que se ve es igual en las tres.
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
// Además, la pastilla convive con las ventanas según el modo de `Barra`
// (el mismo en los tres monitores):
//
// - flotante: no reserva nada, las ventanas suben hasta arriba. Si alguna
//   del workspace activo cruza la pastilla (Services.Clients, por eventos),
//   la pastilla se repliega. En el principal, según Barra.collapseMode: a
//   la rayita de color sólido de StripTone, a Theme.stripGap del borde de
//   arriba (por defecto), o a la pastilla compacta. En los laterales,
//   siempre a la compacta (decidido 2026-10-07): el mismo vidrio, chico,
//   con los workspaces del monitor y la hora con la fecha corta ("05:08
//   mié 7"); la hora sigue en el centro del monitor y los workspaces a su
//   izquierda, así que la compacta no es simétrica. Vuelve con el mouse
//   encima (la zona de input es solo eso), al abrir el launcher o cuando
//   nada la cruza: expandirse es el reveal y la vuelta del repliegue a la
//   vez, un solo movimiento. Al irse el mouse sigue revelada
//   Motion.lingerMs y entonces se cierra y se repliega a la vez.
// El aviso de volumen (Barra.volumeShown, pedido de Ferox 2026-10-07): al
// cambiar el volumen o el mute de la salida por defecto, en el lugar que la
// pastilla ya tiene y sin moverla. Sin revelar (en reposo o compacta), el
// contenido se cruza con VolumeOsd (parlante, barra chica y número); la
// rayita se vuelve la barra de nivel (lo lleno del color de la rayita, el
// resto atenuado); revelada, el control de volumen se resalta. Sin revelar
// (pastilla, compacta o rayita) el vidrio crece un 30 % (Theme.osdScale)
// hacia abajo y a los costados mientras dura: lo que tapa se queda en su
// lugar (su alto sale de `bar.baseH`, sin el crecimiento), así la hora no se
// mueve y vuelve al mismo píxel. Lo lleno va del color del nivel
// (Theme.levelColor).
//
// Los laterales no se repliegan a la compacta sino al carril (Carril,
// decidido 2026-10-07): una cápsula fija de Theme.laneH con un punto por
// workspace y el ícono de la app activa, que reserva ese alto en cualquier
// modo (las ventanas bajan solo eso). Es su reposo, cubierta o no: vuelve a
// la pastilla con el mouse encima (revelada) o con Super apretada.
//
// Super apretada (Barra.peeking): en los tres monitores la pastilla queda
// revelada igual que con el mouse encima (`peeked`, el mismo `revealed` del
// hover: mismo contenido, tamaño y resortes), saliendo de lo replegado si
// hacía falta; al soltar vuelve, como al irse el mouse (Ferox, 2026-10-07).
//
// - muesca: pegada arriba a Theme.notchGap, con menos aire adentro (el
//   texto y los íconos miden lo mismo) y reserva exactamente su alto +
//   notchGap, sin descontar gaps_out: ese se pone en 1 para este monitor en
//   la config de Hyprland.
MaquetaWindow {
    id: root

    edge: Qt.TopEdge
    // La del monitor principal: escribe el estado en `Barra` y se anota en
    // el checklist. Lo que muestra es lo mismo en todas.
    property bool main: true

    // --- Modo (el mismo en todos los monitores) ----------------------------

    readonly property bool flotante: Barra.flotante
    readonly property bool muesca: Barra.muesca

    edgeGap: muesca ? Theme.notchGap : Theme.space.xs
    windowGap: muesca ? 0 : edgeGap
    subtractGaps: !muesca
    reservable: !flotante
    // Los laterales reservan el carril, en cualquier modo.
    reserveExact: laneHere ? Theme.laneH : -1
    peeked: Barra.peeking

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
    // `Barra.coveredOverride` lo fuerza por IPC, para probar el repliegue y
    // la rayita sin mover ventanas.
    readonly property bool covered: flotante && (Barra.coveredOverride >= 0 ? Barra.coveredOverride > 0 : Services.Clients.covers(screen.name, Qt.rect(restRect.x - windowGap, restRect.y - windowGap, restRect.width + windowGap * 2, restRect.height + windowGap * 2)))
    // Se repliega cuando el mouse se fue hace más de Motion.lingerMs
    // (`linger`, de MaquetaWindow). Cubierta, el reveal espera lo mismo
    // (`lingers`): el cierre y el repliegue salen en el mismo tick y son un
    // solo movimiento.
    // El carril de los laterales es su reposo: replegada aunque nada la
    // cruce. Super apretada (Barra.peeking) la saca de cualquier repliegue.
    lingers: covered || laneHere
    collapsed: shown && (covered || laneHere) && !linger && !holding && !pinned && !pickerOn && !Barra.peeking
    property int collapses: 0

    onCollapsedChanged: {
        if (collapsed)
            collapses += 1;
    }

    // 0 = pastilla, 1 = replegada (compacta o rayita). Replegarse es una
    // salida (sin rebote); volver, una entrada.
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
    // A qué se repliega: 0 = la pastilla compacta, 1 = la rayita (solo el
    // principal, según Barra.collapseMode). Cambiarlo en vivo es una
    // transición, no un salto.
    readonly property bool rayitaHere: main && Barra.rayita
    Spring {
        id: stripMix
        objectName: "rayitaMix"
        token: Motion.smooth
        to: root.rayitaHere ? 1 : 0
        fade: true
    }
    readonly property real stripOn: stripMix.value
    // Los laterales se repliegan al carril, no a la compacta ni a la rayita.
    readonly property bool laneHere: !main
    readonly property real laneOn: laneHere ? 1 : 0
    // Cuánto de lo replegado es la compacta (ni rayita ni carril).
    readonly property real compactOn: (1 - stripOn) * (1 - laneOn)
    // El carril, centrado entre el borde y las ventanas: reserva su alto y
    // Hyprland suma gaps_out, que queda repartido arriba y abajo.
    readonly property int laneY: Math.round(HyprlandGaps.at(edge) / 2)
    // La pastilla compacta: los workspaces y el reloj chico con su aire. El
    // alto es el mínimo que dejan el texto y el relleno de los workspaces.
    readonly property int compactPadV: Theme.space.xs
    readonly property int compactPadH: Theme.space.md
    Spring {
        id: compactClockW
        token: Motion.smooth
        to: compactClock.implicitWidth
    }
    Spring {
        id: compactClockH
        token: Motion.smooth
        to: compactClock.implicitHeight
    }
    // El reloj queda en el centro del monitor y los workspaces a su
    // izquierda: la compacta termina a la derecha del reloj y crece hacia
    // la izquierda. Animada (lo que se ve) y destino (zonas y `Barra`).
    readonly property real compactW: compactPadH * 2 + workspaces.implicitWidth + wsGap + compactClockW.value
    readonly property real compactH: Math.max(compactClockH.value, workspaces.fillH) + compactPadV * 2
    readonly property real compactX: cx + compactClockW.value / 2 + compactPadH - compactW
    readonly property real compactTargetW: compactPadH * 2 + wsBaseW + wsGap + compactClock.implicitWidth
    readonly property real compactTargetH: Math.max(compactClock.implicitHeight, workspaces.fillH) + compactPadV * 2
    readonly property real compactTargetX: cx + compactClock.implicitWidth / 2 + compactPadH - compactTargetW
    // Lo replegado que se ve: entre la compacta y la rayita.
    // En los laterales, el carril.
    readonly property real collapsedW: laneHere ? carril.implicitWidth : lerp(compactW, restW, stripOn)
    readonly property real collapsedH: laneHere ? Theme.laneH : lerp(compactH, stripH, stripOn)
    readonly property real collapsedX: laneHere ? cx - carril.implicitWidth / 2 : lerp(compactX, cx - restW / 2, stripOn)
    readonly property real collapsedY: laneHere ? laneY : lerp(fromEdge(edgeGapSpring.value, compactH), Theme.stripGap, stripOn)
    // Cuánto de la compacta se ve (0 con la rayita o el carril).
    readonly property real compactFade: cFade * compactOn
    collapsedZone: laneHere ? edgeRect(carril.targetWidth, laneY + Theme.laneH) : rayitaHere ? edgeRect(restW, Theme.strip + edgeGap) : edgeRectAt(compactTargetX, compactTargetW, edgeGap + compactTargetH)

    // El color de la rayita: sólido, el inverso continuo de lo que tiene
    // detrás. Muestrea lo que rodea a la rayita (pegada arriba, del ancho
    // de la pastilla en reposo) solo mientras está replegada y quieta (a
    // mitad del repliegue la captura vería la pastilla), y de nuevo cuando
    // cambian las ventanas del monitor. Solo con Barra.rayita: la compacta
    // es vidrio y no mira nada.
    StripTone {
        id: stripTone
        screen: root.screen
        strip: Qt.rect(root.restRect.x, Theme.stripGap, root.restRect.width, root.stripH)
        // Con el aviso la rayita crece sobre lo que mira: espera a que vuelva.
        active: root.flotante && root.rayitaHere && root.collapsed && !collapseSpring.running && !stripMix.running && !Barra.volumeShown && !osdGrowSpring.running
    }
    Connections {
        target: Services.Clients

        function onByMonitorChanged() {
            stripTone.resample();
        }
    }
    Binding {
        target: Barra
        property: "strip"
        value: stripTone.describe()
        when: root.main
    }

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
        property: "compact"
        value: Qt.rect(root.compactTargetX, root.edgeGap, root.compactTargetW, root.compactTargetH)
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
    readonly property var wsSpare: ws.spare ?? []

    // --- Aviso de volumen ------------------------------------------------------

    // 0 = nada, 1 = a la vista (entra con smooth, sale con smoothExit).
    Spring {
        id: osdSpring
        objectName: "avisoVolumen"
        token: Barra.volumeShown ? Motion.smooth : Motion.smoothExit
        to: Barra.volumeShown ? 1 : 0
        fade: true
    }
    // El nivel y el mute que muestra, por resorte: con el atajo repitiendo
    // la barra corre en vez de saltar de a 5 %.
    Spring {
        id: osdLevel
        token: Motion.snappy
        to: Services.Audio.level
    }
    Spring {
        id: osdMuted
        token: Motion.snappy
        to: Services.Audio.muted ? 1 : 0
        fade: true
    }
    readonly property real osd: Math.max(0, Math.min(1, osdSpring.value))
    // El vidrio crece (Theme.osdScale) mientras se ve (Ferox 2026-10-07: "se
    // ve poco"): mueve algo, así que va aparte del fade, con su rebote al
    // llegar. Revelada no crece: el mouse está sobre el control.
    Spring {
        id: osdGrowSpring
        objectName: "avisoCrece"
        token: Barra.volumeShown ? Motion.smooth : Motion.smoothExit
        to: Barra.volumeShown ? 1 : 0
    }
    readonly property real osdGrow: osdGrowSpring.value * (1 - fadeProgress)
    // Cuántas veces el tamaño de la pastilla (o la compacta, o la rayita).
    readonly property real grow: 1 + (Theme.osdScale - 1) * osdGrow
    // Repartido según lo que se ve: la rayita, la pastilla sin revelar o el
    // control de volumen revelado. Lo que tapa el aviso en la pastilla se
    // apaga lo mismo que él se prende (crossfade).
    readonly property real osdStrip: osd * cFade * stripOn
    readonly property real osdPill: osd * (1 - fadeProgress) * (1 - cFade * (1 - compactOn))
    // En el carril lo muestra el carril (su barra de nivel).
    readonly property real osdLane: osd * cFade * laneOn
    readonly property real osdOut: 1 - osdPill
    // La escala de la rayita: hasta 1, o hasta el nivel si lo pasa.
    readonly property real osdRange: Math.max(1, osdLevel.value)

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
    extraAnimating: launcherAnimating || powerAnimating || collapseSpring.running || collapseFade.running || stripMix.running || compactClockW.running || compactClockH.running || stripTone.animating || padVSpring.running || restPadSpring.running || edgeGapSpring.running || tray.animating || picker.busy || carril.animating

    // --- Selector de salida ----------------------------------------------------

    // El selector de salida (OutputPicker) nace del slider de volumen de la
    // pastilla revelada y cuelga debajo. Mientras está abierto la pastilla
    // sigue revelada, la zona de input es la pastilla más el rect del popup
    // (dos rectángulos, ver MaquetaWindow), y el mismo grab del launcher lo
    // cierra con un click afuera; un click en la pastilla que nadie toma (el
    // reloj, el vidrio) también, y que el mouse se vaya de los dos por más de
    // Motion.lingerMs. Elegir una salida no lo cierra (Ferox prueba cuál es
    // cuál, 2026-10-07). Abrir el launcher o el apagado lo cierra. Cada
    // monitor tiene el suyo; por IPC se abre el del monitor enfocado.
    readonly property alias picker: picker
    readonly property bool pickerOn: shown && picker.open
    picking: pickerOn
    pickZone: Qt.rect(picker.x, picker.y, picker.width, picker.height)
    onPressedOutsidePick: picker.open = false
    // El mouse se fue de la pastilla y del popup (con la gracia de lingerMs).
    onPickLeft: picker.open = false
    onHoldingChanged: {
        if (holding)
            picker.open = false;
    }

    // Click afuera del launcher o del menú abierto: lo cierra (además de
    // Esc). Mientras está abierto esta ventana tiene el foco tomado (el grab
    // le da el teclado y retiene el puntero); apretar sobre cualquier otra
    // superficie, o sobre nada, lo suelta y eso es `cleared`. El grab se
    // activa en el mismo frame que se abre: la ventana pide el teclado
    // OnDemand, no Exclusive (ver MaquetaWindow), y así Hyprland ni limpia
    // el grab al abrir ni se traga los clicks de afuera. Lo que pasa con el
    // grab queda en el log (`grab <monitor>: ...`) y en `status`
    // (`clicksAfuera`), para verlo con el mouse real.
    HyprlandFocusGrab {
        id: grab
        windows: [root]
        active: root.holding || root.pickerOn
        onActiveChanged: console.log(`grab ${root.screen.name}: ${active ? "activo" : "inactivo"} (launcher=${Launcher.open} power=${Power.open} salidas=${picker.open})`)
        onCleared: {
            console.log(`grab ${root.screen.name}: cleared (click afuera o foco perdido; launcher=${Launcher.open} power=${Power.open} salidas=${picker.open})`);
            if (Launcher.open)
                Launcher.outsideClicks += 1;
            if (Power.open)
                Power.outsideClicks += 1;
            if (picker.open)
                picker.outsideClicks += 1;
            Launcher.hide();
            Power.hide();
            picker.open = false;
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

    // --- Geometría: todo alrededor del centro ----------------------------
    //
    // El centro del reloj es el centro del monitor. Cada lado tiene un ancho
    // (medido desde ese centro) y la pastilla es simétrica: su mitad es el
    // lado más ancho. Los destinos (sin resortes) deciden las zonas de
    // input, la reserva y cuántos vacíos agrega el equilibrador; los
    // resortes, lo que se ve.

    readonly property real cx: width / 2
    readonly property real clockHalf: clock.implicitWidth / 2
    // Ancho de los workspaces que hay que mostrar (activo y ocupados), destino.
    readonly property real wsBaseW: {
        let w = 0;
        const list = ws.shown;
        for (let i = 0; i < list.length; i++)
            w += workspaces.slotWidth(list[i].windows.length);
        return w;
    }
    // La bandeja con su separación (destino y animada). Sin ítems no ocupa
    // nada: la separación entra con el botón, al ritmo de su ancho.
    function trayExtOf(w: real): real {
        return w + wsGap * Math.min(1, w / Theme.hitTarget);
    }
    readonly property real trayExt: trayExtOf(tray.implicitWidth)
    readonly property real trayTargetExt: trayExtOf(tray.targetWidth)
    // Lado izquierdo sin equilibrar, destino: los workspaces con su aire.
    readonly property real leftNeed: restPadTarget + wsBaseW + wsGap
    // Lado derecho, destino, en reposo y revelada.
    readonly property real rightRest: trayTargetExt + restPadTarget
    readonly property real rightOpen: trayTargetExt + gap + right.implicitWidth + pad
    // Vacíos que agrega el equilibrador a la izquierda: los que entren
    // enteros en la diferencia, de los que haya.
    function fillFor(rightW: real): int {
        return Math.min(wsSpare.length, Math.max(0, Math.floor((rightW - leftNeed) / workspaces.slot)));
    }
    readonly property int restFill: fillFor(rightRest)
    readonly property int openFill: fillFor(rightOpen)
    // En la compacta no hay nada que equilibrar: solo los que hay que
    // mostrar.
    readonly property int fill: collapsed && !rayitaHere && !laneHere ? 0 : revealed ? openFill : restFill
    // Lo que ve la vista de workspaces: los que hay que mostrar más los
    // vacíos del equilibrador, en orden numérico.
    readonly property var wsItems: {
        const list = ws.shown;
        if (fill <= 0)
            return list;
        const out = list.slice();
        for (let i = 0; i < fill; i++)
            out.push({ id: wsSpare[i], windows: [] });
        return out.sort((a, b) => a.id - b.id);
    }
    // Mitad de la pastilla, destino, en reposo y revelada.
    readonly property real restHalf: clockHalf + Math.max(leftNeed + restFill * workspaces.slot, rightRest)
    readonly property real openHalf: clockHalf + Math.max(leftNeed + openFill * workspaces.slot, rightOpen)
    readonly property real restW: restHalf * 2
    readonly property real openW: openHalf * 2
    // Los lados animados: los resortes de cada pieza. La mitad que se ve es
    // el lado más ancho, así la pastilla queda centrada en el reloj.
    readonly property real leftAnim: clockW.value / 2 + wsGap + workspaces.implicitWidth + restPad
    readonly property real rightAnim: clockW.value / 2 + trayExt + lerp(0, gap + sideW.value, progress) + lerp(restPad, pad, progress)
    readonly property real pillHalf: Math.max(leftAnim, rightAnim)
    readonly property real pillW: pillHalf * 2
    // Lo de cada lado va contra su borde de la pastilla (Ferox, 2026-10-07:
    // "si hay vacío, que las cosas vayan a los bordes"): el aire que deja el
    // lado más chico queda junto al reloj, no en la punta. A la izquierda los
    // workspaces arrancan en el borde; a la derecha el grupo bandeja +
    // controles termina en el borde (la flechita, en reposo, pegada a él).
    readonly property real sidePad: lerp(restPad, pad, progress)
    readonly property real controlsExt: lerp(0, gap + sideW.value, progress)
    readonly property real trayLeft: cx + pillHalf - sidePad - controlsExt - tray.implicitWidth
    // Aire de cada lado (lo que le falta para igualar al más ancho) y lo que
    // queda entre la flechita (o el último control) y el borde derecho: 0.
    readonly property real airLeft: pillHalf - leftAnim
    readonly property real airRight: pillHalf - rightAnim
    // Lo dibujado: del borde derecho del vidrio al de la bandeja (en reposo,
    // el padding y nada más) y del izquierdo a los workspaces.
    readonly property real trayToEdge: bar.x + bar.width - (tray.x + tray.width)
    readonly property real wsToEdge: workspaces.x - bar.x
    // Centro del reloj en coordenadas del monitor, lo que se dibuja: para
    // medir que no se mueve.
    readonly property real clockCenter: clock.x + clock.width / 2
    // La bandeja desplegada (para `maqueta bandeja` y `status`).
    property alias trayOpen: tray.open
    readonly property alias trayOpens: tray.opens
    // Un solo alto, en reposo y revelada, en todos los monitores: el del
    // reloj con su aire, y nunca menos que un control.
    readonly property real barH: Math.max(clockH.value + padV * 2, Theme.hitTarget)
    // Borde izquierdo de la píldora en reposo.
    readonly property real restX: cx - restHalf
    // El alto de la rayita, pegada al borde (Barra.rayita).
    readonly property real stripH: Theme.strip

    // Lo reservado sale de los destinos, no de los resortes.
    restExtent: Math.max(clock.implicitHeight + padVTarget * 2, Theme.hitTarget)
    openExtent: restExtent
    restZone: edgeRect(restW, edgeGap + barH)
    openZone: edgeRect(openW + slack * 2, edgeGap + barH + slack)

    // De borde a borde: así la ventana no cambia de tamaño cada vez que
    // aparece o se va un workspace (eso es un reconfigure del compositor
    // por frame). Lo que recibe input lo decide la máscara.
    anchors.left: true
    anchors.right: true
    // Deja lugar al panel más alto (launcher o apagado) desde el arranque:
    // cambiar el tamaño de la ventana al abrir sería un reconfigure del
    // compositor.
    // El selector de salida cuelga debajo de la pastilla: también entra.
    // El aviso de volumen crecido, también.
    implicitHeight: Math.ceil(edgeGap + Math.max(barH + slack, barH * Theme.osdScale, launcherPanel.maxHeight, powerPanel.maxHeight, barH + picker.gap + picker.maxHeight) + Theme.shadowMargin)

    Surface {
        id: bar

        // La pastilla o el panel (centrados), y de ahí a lo replegado. Con el
        // aviso de volumen la pastilla y lo replegado crecen (`grow`) desde
        // su centro, con el borde de arriba quieto; los paneles no.
        readonly property real openW: root.lerp(root.lerp(root.pillW * root.grow, root.launcherW, root.lProgress), root.powerW, root.pProgress)
        readonly property real openH: root.lerp(root.lerp(root.barH * root.grow, launcherPanel.implicitHeight, root.lProgress), powerPanel.implicitHeight, root.pProgress)
        // El alto sin el aviso: lo que va adentro se centra en esto, así el
        // crecimiento no lo mueve.
        readonly property real baseH: root.px(root.lerp(root.lerp(root.lerp(root.barH, launcherPanel.implicitHeight, root.lProgress), powerPanel.implicitHeight, root.pProgress), root.collapsedH, root.cProgress))
        width: root.lerp(openW, root.collapsedW * root.grow, root.cProgress)
        height: root.px(root.lerp(openH, root.collapsedH * root.grow, root.cProgress))
        x: root.px(root.lerp(root.cx - openW / 2, root.collapsedX - root.collapsedW * (root.grow - 1) / 2, root.cProgress))
        y: root.px(root.lerp(root.fromEdge(edgeGapSpring.value, openH), root.collapsedY, root.cProgress))
        // Pastilla: redonda. Paneles: el radio grande.
        radius: root.lerp(height / 2, Theme.radius.xl, root.panelFade)
        // La compacta es el mismo vidrio fino. La rayita va más densa: tiene
        // que verse sobre una ventana.
        material: root.mix(root.mix(root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress), Theme.material.thick, root.panelFade), Theme.material.regular, root.cFade * root.stripOn)
        // Que se ubique de un vistazo, sobre cualquier fondo: contorno del
        // tono contrario y un brillo arriba. El aviso de volumen es este
        // mismo vidrio crecido: lleva lo mismo.
        outline: Theme.outline
        sheen: Theme.sheen
    }
    // La rayita: color sólido sobre el vidrio, que aparece con el repliegue,
    // con un borde fino del tono contrario por adentro (Theme.stripBorder).
    Rectangle {
        x: bar.x
        y: bar.y
        width: bar.width
        height: bar.height
        radius: bar.radius
        color: stripTone.color
        border.width: stripTone.borderWidth
        border.color: stripTone.borderColor
        // Con el aviso de volumen es el resto de la barra de nivel: atenuada.
        opacity: root.cFade * root.stripOn * (1 - root.osd * (1 - Theme.mutedOpacity))
        visible: opacity > 0
    }
    // El aviso de volumen en la rayita: lo lleno es la misma rayita entera
    // (misma forma y borde) del color del nivel (Theme.levelColor), recortada
    // al nivel. Pasando 100 % la escala va hasta el nivel. Con mute, gris y
    // atenuada.
    Item {
        x: bar.x
        y: bar.y
        width: bar.width * osdLevel.value / root.osdRange
        height: bar.height
        clip: true
        opacity: root.osdStrip * (1 - osdMuted.value * (1 - Theme.mutedOpacity))
        visible: opacity > 0

        Rectangle {
            width: bar.width
            height: bar.height
            radius: bar.radius
            color: Theme.levelColor(osdLevel.value, osdMuted.value)
            border.width: stripTone.borderWidth
            border.color: stripTone.borderColor
        }
    }

    // El carril de los laterales: lo de adentro del vidrio replegado.
    Carril {
        id: carril

        x: bar.x
        y: bar.y
        width: bar.width
        height: bar.height
        items: root.ws.shown
        current: root.ws.active
        app: root.ws.app ?? ""
        osd: root.osd
        level: osdLevel.value
        muted: osdMuted.value
        opacity: root.cFade * root.laneOn * root.restFade
        visible: root.laneHere && opacity > 0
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

        // Los controles van a la derecha de la bandeja, a `gap`: el vidrio
        // los descubre al crecer hacia ese lado. Si en reposo el lado
        // izquierdo es el ancho, la bandeja está contra el borde y los
        // controles entran desde ahí corriéndola hacia el reloj.
        RightControls {
            id: right

            x: Math.round(root.trayLeft + tray.implicitWidth + root.gap) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            // El menú de apagado se abre en esta misma pastilla.
            volumeHighlight: root.osd
            onPower: Power.show(root.screen.name)
            // Click derecho en el slider: el selector de salida.
            onOutputs: picker.toggle()
            // El slider se mueve con la pastilla: el popup lo sigue.
            onXChanged: picker.place()
        }
        onXChanged: picker.place()
    }

    // El selector de salida, debajo del slider de volumen. Está siempre en
    // la escena (cerrado es opacidad 0): abrir es mover un resorte.
    OutputPicker {
        id: picker

        origin: right.slider
        register: root.main
    }

    // La bandeja del sistema, a la derecha del reloj.
    // Se repliega sola cuando el mouse deja la pastilla (con el mismo
    // Motion.lingerMs del repliegue), así que un click afuera también la
    // cierra. No usa HyprlandFocusGrab como el launcher: el grab le da el
    // foco del puntero a la ventana y el HoverHandler la cree revelada con
    // el mouse en cualquier lado (medido: revelada=true con el cursor a
    // 1000 px).
    Tray {
        id: tray

        window: root
        opacity: root.restFade * (1 - root.cFade) * root.osdOut
        enabled: !root.holding && !root.collapsed
        blocked: root.holding || root.collapsed
        x: root.px(root.trayLeft)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
    }
    // Se pliega en el mismo tick en que la pastilla se cierra (el linger
    // ya lo espera el reveal), no con un timer propio: un solo movimiento.
    onRevealedChanged: {
        if (!revealed)
            tray.open = false;
    }

    // Los workspaces, contra el borde izquierdo de la pastilla. Si este lado
    // es el ancho, eso es pegados al reloj a `wsGap`; si no, el aire queda
    // entre ellos y el reloj.
    Workspaces {
        id: workspaces

        items: root.wsItems
        current: root.ws.active
        onPicked: id => Services.Workspaces.goTo(id)
        // Siguen a la vista en la compacta, no en la rayita ni en el carril
        // (que tiene sus puntos).
        opacity: root.restFade * (1 - root.cFade * (1 - root.compactOn)) * root.osdOut
        enabled: !root.holding && !(root.collapsed && (root.rayitaHere || root.laneHere))
        x: root.px(root.lerp(root.cx - root.pillHalf + root.restPad, root.compactX + root.compactPadH, root.cFade * root.compactOn))
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
    }

    // El reloj, en el centro exacto.
    Clock {
        id: clock

        fake: root.fake
        opacity: root.restFade * (1 - root.cFade) * root.osdOut
        width: implicitWidth
        height: implicitHeight
        x: root.px(root.cx - clockW.value / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
    }
    // El reloj de la pastilla compacta (hora y fecha corta), en el mismo
    // centro: con el repliegue los dos se cruzan.
    Clock {
        id: compactClock

        fake: root.fake
        compact: true
        opacity: root.compactFade * root.osdOut
        visible: opacity > 0
        width: implicitWidth
        height: implicitHeight
        x: root.px(root.cx - compactClockW.value / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
    }

    // El aviso de volumen en la pastilla sin revelar (en reposo o compacta):
    // ocupa el vidrio que hay, con el aire de la compacta a los costados.
    // Dibujado a Theme.osdScale y achicado al vidrio que se ve: crecido del
    // todo queda a escala 1, nítido.
    Item {
        id: osdBox

        readonly property real shrink: root.grow / Theme.osdScale

        x: bar.x
        y: bar.y
        width: bar.width / shrink
        height: bar.height / shrink
        opacity: root.osdPill * root.restFade
        visible: opacity > 0
        transform: Scale {
            xScale: osdBox.shrink
            yScale: osdBox.shrink
        }

        VolumeOsd {
            x: root.compactPadH * zoom
            width: Math.max(0, parent.width - x * 2)
            height: parent.height
            zoom: Theme.osdScale
            level: osdLevel.value
            muted: osdMuted.value
        }
    }
}
