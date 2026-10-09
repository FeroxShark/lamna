import QtQuick
import Quickshell.Hyprland
import qs.motion
import qs.theme
import qs.ui
import qs.launcher
import qs.power
import qs.grabacion
import qs.notifs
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
// se anota en el checklist, y la única que tiene modo (abajo).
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
// En los laterales la pastilla siempre está a la vista y reserva su franja,
// con la mitad de gaps_out arriba y abajo: las ventanas empiezan debajo, nunca la cruzan
// (Ferox, 2026-10-07). Sin repliegue ni vistazo; el hover y Super la revelan
// igual. En el principal convive con las ventanas según el modo de `Barra`:
//
// - flotante: no reserva nada, las ventanas suben hasta arriba. Si alguna
//   del workspace activo cruza la pastilla (Services.Clients, por eventos),
//   la pastilla se repliega según Barra.collapseMode: a la rayita, el mismo
//   vidrio de la pastilla hecho una línea, con su contorno suave, centrada
//   entre el borde de arriba y las ventanas (`stripY`, por defecto), o a la
//   pastilla compacta: el mismo vidrio, chico, con los
//   workspaces del monitor y la hora con la fecha corta ("05:08 mié 7"); la
//   hora sigue en el centro del monitor y los workspaces a su izquierda,
//   así que la compacta no es simétrica. Vuelve con el mouse
//   encima (la zona de input es solo eso), al abrir el launcher o cuando
//   nada la cruza: expandirse es el reveal y la vuelta del repliegue a la
//   vez, un solo movimiento. Al irse el mouse sigue revelada
//   Motion.lingerMs y entonces se cierra y se repliega a la vez.
// El aviso de volumen (Barra.volumeShown, pedido de Ferox 2026-10-07): al
// cambiar el volumen o el mute de la salida por defecto, en el lugar que la
// pastilla ya tiene y sin moverla. Sin revelar (en reposo o compacta), el
// contenido se cruza con VolumeOsd (parlante, barra chica y número); la
// rayita sale del repliegue y se transforma en esa misma pastilla con
// VolumeOsd, encima de las ventanas, y al terminar vuelve a ser rayita (el
// vistazo, abajo); revelada, el control de volumen se resalta. Sin revelar
// (pastilla o compacta) el vidrio crece un 30 % (Theme.osdScale)
// hacia abajo y a los costados mientras dura: lo que tapa se queda en su
// lugar (su alto sale de `bar.baseH`, sin el crecimiento), así la hora no se
// mueve y vuelve al mismo píxel. Lo lleno va del color del nivel
// (Theme.levelColor).
//
// El vistazo (pedido de Ferox 2026-10-07): con la rayita, al cambiar el
// workspace activo de un monitor o al recibir el foco, la pastilla de ese
// monitor sale del repliegue encima de las ventanas, mostrando dónde está, y
// vuelve sola Motion.glanceHoldMs después del último cambio. Es el mismo
// repliegue al revés, no un estado aparte.
//
// Super apretada (Barra.peeking), sin espera: en los tres monitores la pastilla queda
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

    // --- Modo (solo el principal) --------------------------------------------

    // Los laterales no tienen modo (Ferox, 2026-10-07): la pastilla siempre a
    // la vista, reservando su franja, con la mitad de gaps_out arriba y abajo
    // (Theme.lateralGap: el gaps_out entero era demasiado). No se repliegan.
    readonly property bool flotante: main && Barra.flotante
    readonly property bool muesca: main && Barra.muesca

    edgeGap: !main ? Math.round(HyprlandGaps.at(edge) * Theme.lateralGap) : muesca ? Theme.notchGap : Theme.space.xs
    windowGap: muesca ? 0 : edgeGap
    subtractGaps: !muesca
    reservable: !flotante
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
    // Super apretada (Barra.peeking) la revela y la saca del repliegue.
    lingers: covered
    // El vistazo y el aviso de volumen (`glancing`) la sacan de la rayita.
    collapsed: shown && covered && !linger && !holding && !pinned && !picking && !Barra.peeking && !glancing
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
    // según Barra.collapseMode, en los tres monitores). Cambiarlo en vivo es
    // una transición, no un salto.
    readonly property bool rayitaHere: main && Barra.rayita
    Spring {
        id: stripMix
        objectName: "rayitaMix"
        token: Motion.smooth
        to: root.rayitaHere ? 1 : 0
        fade: true
    }
    readonly property real stripOn: stripMix.value
    // Cuánto de lo replegado es la compacta (no la rayita).
    readonly property real compactOn: 1 - stripOn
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
    readonly property real compactW: compactPadH * 2 + workspaces.implicitWidth + wsGapAnim + compactClockW.value
    readonly property real compactH: Math.max(compactClockH.value, workspaces.fillH) + compactPadV * 2
    readonly property real compactX: cx + compactClockW.value / 2 + compactPadH - compactW
    readonly property real compactTargetW: compactPadH * 2 + wsBaseW + (wsOn ? wsGap : 0) + compactClock.implicitWidth
    readonly property real compactTargetH: Math.max(compactClock.implicitHeight, workspaces.fillH) + compactPadV * 2
    readonly property real compactTargetX: cx + compactClock.implicitWidth / 2 + compactPadH - compactTargetW
    // Lo replegado que se ve: entre la compacta y la rayita.
    readonly property real collapsedW: lerp(compactW, restW, stripOn)
    readonly property real collapsedH: lerp(compactH, stripH, stripOn)
    readonly property real collapsedX: lerp(compactX, cx - restW / 2, stripOn)
    readonly property real collapsedY: lerp(fromEdge(edgeGapSpring.value, compactH), stripY, stripOn)
    // Cuánto de la compacta se ve (0 con la rayita).
    readonly property real compactFade: cFade * compactOn
    collapsedZone: rayitaHere ? edgeRect(restW, Math.max(stripY + stripH, HyprlandGaps.windowsAt(edge))) : edgeRectAt(compactTargetX, compactTargetW, edgeGap + compactTargetH)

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

    // --- Vistazo (flotante, con la rayita) ---------------------------------

    // Al cambiar el workspace activo de este monitor, o cuando este monitor
    // recibe el foco, la rayita sale del repliegue: la pastilla en reposo
    // encima de las ventanas ("total es sólo para mostrar", Ferox
    // 2026-10-07), y vuelve sola Motion.glanceHoldMs después del último
    // cambio. Con el aviso de volumen pasa lo mismo mientras dura, y la
    // pastilla que sale es la de VolumeOsd: la rayita se transforma en el
    // aviso. No es un estado aparte: es `collapsed` en false, así que el
    // morph son los mismos resortes del repliegue (smooth al salir,
    // smoothExit al volver) y el mouse o Super encima mandan (al irse, el
    // linger de siempre). La compacta ya muestra los workspaces y el aviso:
    // con ella no hace nada.
    property bool glanceShown: false
    // Veces que salió el vistazo (una racha de cambios cuenta una).
    property int glances: 0
    readonly property bool glancing: rayitaHere && (glanceShown || Barra.volumeShown)

    function glance() {
        if (!rayitaHere)
            return;
        if (!glanceShown)
            glances += 1;
        glanceShown = true;
        glanceHold.restart();
    }
    Timer {
        id: glanceHold
        interval: Motion.glanceHoldMs
        onTriggered: root.glanceShown = false
    }
    // El workspace activo de este monitor. Al arrancar (de -1 al real) no
    // cuenta, ni el wsspam de Maquetas (`wsOverride`).
    readonly property int wsActive: ws.active
    property int wsSeen: -1
    onWsActiveChanged: {
        if (wsOverride !== null || wsActive <= 0)
            return;
        if (wsSeen > 0 && wsActive !== wsSeen)
            glance();
        wsSeen = wsActive;
    }
    // El foco pasó a este monitor desde otro (al arrancar no cuenta).
    property string focusSeen: ""
    Connections {
        target: Hyprland

        function onFocusedMonitorChanged() {
            const name = Hyprland.focusedMonitor?.name ?? "";
            if (root.focusSeen !== "" && name !== root.focusSeen && name === root.screen.name)
                root.glance();
            if (name !== "")
                root.focusSeen = name;
        }
    }
    Binding {
        target: Barra
        property: "glancing"
        value: root.glancing
        when: root.main
    }
    Binding {
        target: Barra
        property: "glances"
        value: root.glances
        when: root.main
    }

    // Workspaces a mostrar. `wsOverride` reemplaza los reales (para el
    // wsspam de Maquetas); null = los de Hyprland.
    property var wsOverride: null
    readonly property var ws: wsOverride ?? Services.Workspaces.of(root.screen.name)
    readonly property var wsSpare: wsOn ? (ws.spare ?? []) : []
    // Las piezas que se pueden sacar de la pastilla (la Configuración,
    // Services.Ajustes): sin una, no ocupa lugar y su separación se va con
    // ella. La hora y la fecha están siempre.
    readonly property bool wsOn: Services.Ajustes.workspaces
    readonly property var wsList: wsOn ? ws.shown : []
    // La separación entre los workspaces y el reloj, al ritmo de su ancho.
    readonly property real wsGapAnim: wsGap * Math.min(1, workspaces.implicitWidth / workspaces.slot)
    // Sacados (Services.Ajustes), la marca del activo se va con un fade: sin
    // workspaces no queda dónde dejarla.
    Spring {
        id: wsShow
        token: root.wsOn ? Motion.snappy : Motion.snappyExit
        to: root.wsOn ? 1 : 0
        fade: true
    }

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
        to: Barra.micShown ? Services.Audio.micLevel : Services.Audio.level
    }
    Spring {
        id: osdMuted
        token: Motion.snappy
        to: (Barra.micShown ? Services.Audio.micMuted : Services.Audio.muted) ? 1 : 0
        fade: true
    }
    // El aviso de micrófono (Barra.micShown): cruza el contenido de VolumeOsd.
    Spring {
        id: osdMic
        token: Motion.snappy
        to: Barra.micShown ? 1 : 0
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
    // Cuántas veces el tamaño de la pastilla (o la compacta).
    readonly property real grow: 1 + (Theme.osdScale - 1) * osdGrow
    // Repartido según lo que se ve: la pastilla sin revelar (en reposo, la
    // compacta o la que sale de la rayita) o el control de volumen revelado.
    // La rayita no muestra el nivel: se transforma en la pastilla (vistazo).
    readonly property real osdPill: osd * (1 - fadeProgress) * (1 - cFade * (1 - compactOn))
    // Lo que tapa el aviso en la pastilla se apaga lo mismo que él se prende
    // (crossfade). No depende del repliegue: al salir de la rayita, la hora
    // y los workspaces no asoman mientras el aviso entra.
    readonly property real osdOut: 1 - osd * (1 - fadeProgress)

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
    extraAnimating: launcherAnimating || powerAnimating || collapseSpring.running || collapseFade.running || stripMix.running || compactClockW.running || compactClockH.running || padVSpring.running || restPadSpring.running || edgeGapSpring.running || tray.animating || picker.busy || calendar.busy || notifPanel.busy || bellW.running || bellFade.running || trayAnchor.running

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
    readonly property alias calendar: calendar
    readonly property bool pickerOn: shown && picker.open
    // El calendario (Calendar) nace del reloj con la misma mecánica; los
    // dos no conviven. Irse con el mouse no lo cierra.
    readonly property bool calendarOn: shown && calendar.open
    // El panel de notificaciones (NotifPanel) nace de la campanita, con la
    // misma mecánica; su estado vive en Notifs (por el IPC). Tampoco convive
    // con los otros dos, ni se cierra al irse el mouse.
    readonly property bool notifsHere: Notifs.panelScreen === screen.name
    readonly property bool notifsOn: shown && Notifs.panelOpen && notifsHere
    picking: pickerOn || calendarOn || notifsOn
    pickZone: notifsOn ? Qt.rect(notifPanel.x, notifPanel.y, notifPanel.width, notifPanel.height) : calendarOn ? Qt.rect(calendar.x, calendar.y, calendar.width, calendar.height) : Qt.rect(picker.x, picker.y, picker.width, picker.height)
    function hideNotifs() {
        if (notifsHere)
            Notifs.hidePanel();
    }
    onNotifsOnChanged: {
        if (notifsOn) {
            picker.open = false;
            calendar.open = false;
        }
    }
    onPressedOutsidePick: {
        picker.open = false;
        calendar.open = false;
        hideNotifs();
    }
    // El mouse se fue de la pastilla y del popup (con la gracia de lingerMs).
    onPickLeft: picker.open = false
    onHoldingChanged: {
        if (holding) {
            picker.open = false;
            calendar.open = false;
            hideNotifs();
        }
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
        active: root.holding || root.picking
        onActiveChanged: console.log(`grab ${root.screen.name}: ${active ? "activo" : "inactivo"} (launcher=${Launcher.open} power=${Power.open} salidas=${picker.open} calendario=${calendar.open} notifs=${root.notifsOn})`)
        onCleared: {
            console.log(`grab ${root.screen.name}: cleared (click afuera o foco perdido; launcher=${Launcher.open} power=${Power.open} salidas=${picker.open} calendario=${calendar.open} notifs=${root.notifsOn})`);
            if (Launcher.open)
                Launcher.outsideClicks += 1;
            if (Power.open)
                Power.outsideClicks += 1;
            if (picker.open)
                picker.outsideClicks += 1;
            Launcher.hide();
            Power.hide();
            picker.open = false;
            calendar.open = false;
            root.hideNotifs();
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
        const list = wsList;
        for (let i = 0; i < list.length; i++)
            w += workspaces.slotWidth(list[i].windows.length);
        return w;
    }
    // La campanita y la bandeja con su separación (destino y animada). Sin
    // ninguna de las dos no ocupan nada: la separación entra con el primer
    // botón, al ritmo de su ancho.
    function trayExtOf(w: real): real {
        return w + wsGap * Math.min(1, w / Theme.hitTarget);
    }
    // Lado izquierdo sin equilibrar, destino: los workspaces con su aire.
    readonly property real leftNeed: restPadTarget + wsBaseW + (wsOn ? wsGap : 0)
    // Lado derecho, destino, en reposo.
    readonly property real rightRest: trayExtOf((bellPinned ? bellSlot : 0) + tray.targetWidth) + restPadTarget
    // Dónde empieza la bandeja (la flechita), medido desde el centro: es el
    // lugar que tiene en reposo, con la bandeja plegada, y no cambia al
    // revelar (Ferox 2026-10-08: el mouse llegaba a la campanita y la
    // pastilla, al crecer, la corría de abajo del puntero). Revelada, la
    // campanita y los controles crecen desde ahí hacia la derecha; el
    // vidrio se hace lo ancho que haga falta. Solo se mueve con lo que
    // cambia el reposo (un workspace, la campanita fija, la hora).
    readonly property real trayButtonW: tray.present ? tray.slot : 0
    readonly property real bellRestW: bellPinned ? bellSlot : 0
    readonly property real rightRestClosed: trayExtOf(bellRestW + trayButtonW) + restPadTarget
    readonly property real restHalfClosed: clockHalf + Math.max(leftNeed + fillFor(rightRestClosed) * workspaces.slot, rightRestClosed)
    readonly property real trayAnchorTarget: restHalfClosed - restPadTarget - bellRestW - trayButtonW
    Spring {
        id: trayAnchor
        token: Motion.smooth
        to: root.trayAnchorTarget
    }
    // Lado derecho revelada, destino: desde la flechita en su lugar, la
    // bandeja, la campanita y los controles.
    readonly property real rightOpen: Math.max(trayExtOf(bellOpenW + tray.targetWidth), trayAnchorTarget - clockHalf + tray.targetWidth + bellOpenW) + (right.implicitWidth > 0 ? gap : 0) + right.implicitWidth + pad
    readonly property real bellOpenW: bellOn ? bellSlot : 0
    // Vacíos que agrega el equilibrador a la izquierda: los que entren
    // enteros en la diferencia, de los que haya.
    function fillFor(rightW: real): int {
        return Math.min(wsSpare.length, Math.max(0, Math.floor((rightW - leftNeed) / workspaces.slot)));
    }
    readonly property int restFill: fillFor(rightRest)
    readonly property int openFill: fillFor(rightOpen)
    // En la compacta no hay nada que equilibrar: solo los que hay que
    // mostrar.
    readonly property int fill: collapsed && !rayitaHere ? 0 : revealed ? openFill : restFill
    // Lo que ve la vista de workspaces: los que hay que mostrar más los
    // vacíos del equilibrador, en orden numérico.
    readonly property var wsItems: {
        const list = wsList;
        if (fill <= 0)
            return list;
        const out = list.slice();
        // Leídos a mitad de un cambio, `shown` puede ser el nuevo y
        // `wsSpare` el viejo: un vacío que ya se muestra no se repite.
        const used = new Set(list.map(s => s.id));
        for (let i = 0; i < fill && i < wsSpare.length; i++) {
            if (!used.has(wsSpare[i]))
                out.push({ id: wsSpare[i], windows: [] });
        }
        return out.sort((a, b) => a.id - b.id);
    }
    // Mitad de la pastilla, destino, en reposo y revelada.
    readonly property real restHalf: clockHalf + Math.max(leftNeed + restFill * workspaces.slot, rightRest)
    readonly property real openHalf: clockHalf + Math.max(leftNeed + openFill * workspaces.slot, rightOpen)
    readonly property real restW: restHalf * 2
    readonly property real openW: openHalf * 2
    // Los lados animados: los resortes de cada pieza. La mitad que se ve es
    // el lado más ancho, así la pastilla queda centrada en el reloj.
    readonly property real leftAnim: clockW.value / 2 + wsGapAnim + workspaces.implicitWidth + restPad
    readonly property real rightAnim: Math.max(clockW.value / 2 + trayExtOf(bellW.value + tray.implicitWidth), trayAnchor.value + tray.implicitWidth + bellW.value) + controlsExt + sidePad
    readonly property real pillHalf: Math.max(leftAnim, rightAnim)
    readonly property real pillW: pillHalf * 2
    // Lo de cada lado va contra su borde de la pastilla (Ferox, 2026-10-07:
    // "si hay vacío, que las cosas vayan a los bordes"): el aire que deja el
    // lado más chico queda junto al reloj, no en la punta. A la izquierda los
    // workspaces arrancan en el borde; a la derecha, en reposo, el grupo
    // bandeja + campanita termina en el borde (la flechita, o la campanita
    // si está, pegada a él). Revelada, la flechita se queda donde estaba
    // (`trayAnchor`) y la campanita (Ferox 2026-10-08) y los controles se
    // abren a su derecha: nada clickeable se corre de abajo del mouse.
    readonly property real sidePad: lerp(restPad, pad, progress)
    readonly property real controlsExt: lerp(0, gap * Math.min(1, sideW.value / Theme.hitTarget) + sideW.value, progress)
    readonly property real trayLeft: cx + Math.max(clockW.value / 2 + wsGap * Math.min(1, (bellW.value + tray.implicitWidth) / Theme.hitTarget), trayAnchor.value)
    readonly property real groupRight: trayLeft + tray.implicitWidth + bellW.value
    // Aire de cada lado (lo que le falta para igualar al más ancho) y lo que
    // queda entre la flechita (o el último control) y el borde derecho: 0.
    readonly property real airLeft: pillHalf - leftAnim
    readonly property real airRight: pillHalf - rightAnim
    // Lo dibujado: del borde derecho del vidrio al de la bandeja (en reposo,
    // el padding y nada más) y del izquierdo a los workspaces.
    readonly property real trayToEdge: bar.x + bar.width - (tray.x + tray.width)
    // Dónde se dibujan la flechita y la campanita (para medir que no se
    // corren al revelar).
    readonly property real trayX: tray.x
    readonly property real bellX: bell.x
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
    // El alto de la rayita (Barra.rayita) y su distancia al borde: centrada
    // en la franja entre el borde y las ventanas (sin reserva, empiezan a
    // gaps_out + border_size).
    readonly property real stripH: Theme.strip
    readonly property int stripY: Math.max(0, Math.round((HyprlandGaps.windowsAt(edge) - stripH) / 2))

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
    // El aviso de volumen crecido, el calendario y el panel de
    // notificaciones, también.
    implicitHeight: Math.ceil(edgeGap + Math.max(barH + slack, barH * Theme.osdScale, launcherPanel.maxHeight, powerPanel.maxHeight, barH + picker.gap + picker.maxHeight, barH + Theme.space.sm + calendar.implicitHeight, barH + Theme.space.sm + notifPanel.maxHeight) + Theme.shadowMargin)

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
        // La compacta y la rayita son el mismo vidrio fino de la pastilla
        // (Ferox, 2026-10-07: la rayita sólida, negra con borde blanco, no).
        material: root.mix(root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress), Theme.material.thick, root.panelFade)
        // Que se ubique de un vistazo, sobre cualquier fondo: contorno suave
        // del tono contrario y un brillo arriba. El aviso de volumen y la
        // rayita son este mismo vidrio: llevan lo mismo.
        outline: Theme.outline
        sheen: Theme.sheen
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

        // Los controles van a la derecha de la bandeja y la campanita, a
        // `gap`: el vidrio los descubre al crecer hacia ese lado. Si en
        // reposo el lado izquierdo es el ancho, la bandeja está contra el
        // borde y los controles entran desde ahí corriéndola hacia el reloj.
        RightControls {
            id: right

            showVolume: Services.Ajustes.volumen
            showPower: Services.Ajustes.apagado
            x: Math.round(root.groupRight + root.gap) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            // El menú de apagado se abre en esta misma pastilla.
            volumeHighlight: root.osd * (1 - osdMic.value)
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
        onOpenChanged: {
            if (open) {
                calendar.open = false;
                root.hideNotifs();
            }
        }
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
        hidden: !Services.Ajustes.bandeja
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
    // El nombre de la app del ícono de la bandeja que tiene el mouse
    // encima, en un cartelito de vidrio que cuelga debajo de la pastilla.
    // Sale después de Motion.lingerMs quieto sobre un ícono; pasar a otro
    // con el cartelito abierto lo mueve sin esperar. Solo se ve: no suma
    // nada a la máscara de input.
    property bool trayTipReady: false
    Timer {
        id: trayTipDelay
        interval: Motion.scaled(Motion.lingerMs)
        onTriggered: root.trayTipReady = true
    }
    Connections {
        target: tray
        function onHintChanged() {
            if (tray.hint === null) {
                trayTipDelay.stop();
                root.trayTipReady = false;
            } else if (!root.trayTipReady) {
                trayTipDelay.restart();
            }
        }
    }
    Popup {
        id: trayTip

        objectName: "bandeja.nombre"
        origin: tray.hint ?? tray
        open: root.trayTipReady && tray.hint !== null && tray.open && !root.picking
        edge: Qt.BottomEdge
        material: Theme.material.regular
        radius: Theme.radius.md
        padding: Theme.space.sm
        gap: Math.round(bar.y + bar.baseH - tray.y - tray.height) + Theme.space.sm
        onOriginChanged: place()

        SwapText {
            text: tray.hintText
            font: Theme.type.label
        }
    }

    // Los workspaces, contra el borde izquierdo de la pastilla. Si este lado
    // es el ancho, eso es pegados al reloj a `wsGap`; si no, el aire queda
    // entre ellos y el reloj.
    Workspaces {
        id: workspaces

        items: root.wsItems
        current: root.ws.active
        focused: root.wsOverride ? (root.wsOverride.focused ?? "") : Services.Workspaces.focused
        onPicked: id => Services.Workspaces.goTo(id)
        onWindowPicked: address => Services.Workspaces.focusWindow(address)
        // Siguen a la vista en la compacta, no en la rayita.
        opacity: root.restFade * (1 - root.cFade * (1 - root.compactOn)) * root.osdOut * wsShow.value
        enabled: root.wsOn && !root.holding && !(root.collapsed && root.rayitaHere)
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
    // Click en el reloj: el calendario. Hover y press como cualquier
    // Pressable, sobre el reloj y con su aire.
    Pressable {
        objectName: "reloj"
        x: clock.x - Theme.space.sm
        y: Math.round(bar.y + (bar.baseH - height) / 2)
        width: clock.width + Theme.space.sm * 2
        height: Theme.hitTarget
        radius: height / 2
        padding: 0
        opacity: clock.opacity
        enabled: clock.opacity > 0 && !root.holding && !root.collapsed
        onClicked: calendar.toggle()
    }
    // Cuelga debajo de la pastilla (no del reloj: el aire de abajo de la
    // pastilla más `gap`).
    Calendar {
        id: calendar

        origin: clock
        today: root.fake.clock.date
        register: root.main
        gap: Math.round(bar.y + bar.baseH - clock.y - clock.height) + Theme.space.sm
        onOpenChanged: {
            if (open) {
                picker.open = false;
                root.hideNotifs();
            }
        }
    }
    // La campanita (pedido de Ferox 2026-10-07): a la derecha de la flechita
    // de la bandeja, contra el borde derecho de la pastilla (Ferox
    // 2026-10-08; revelada, los controles van después). Fantasma: sin nada
    // que decir no está (no ocupa lugar). Sale con no leídas (Notifs.unread,
    // la campana del acento), con no molestar (tachada) o con el panel
    // abierto; con la pastilla revelada sale siempre, aunque el historial
    // esté vacío (Ferox 2026-10-08: el panel se abre igual y lo dice). Entra y sale con snappy, su lugar crece al mismo ritmo (como
    // el botón de la bandeja), y el acento y la tacha se cruzan. Se apaga
    // con lo demás de la pastilla. Click: el panel (NotifPanel), en este
    // monitor.
    readonly property int bellSlot: Theme.hitTarget
    readonly property bool bellOn: Services.Ajustes.campanita
    readonly property bool bellPinned: bellOn && (Notifs.unread > 0 || Notifs.dnd || notifsOn)
    readonly property bool bellShown: bellPinned || (bellOn && revealed)
    Spring {
        id: bellW
        objectName: "campanita"
        token: root.bellShown ? Motion.snappy : Motion.snappyExit
        to: root.bellShown ? root.bellSlot : 0
    }
    Spring {
        id: bellFade
        token: bellW.token
        to: root.bellShown ? 1 : 0
        fade: true
    }
    Spring {
        id: bellUnread
        token: Notifs.unread > 0 ? Motion.smooth : Motion.smoothExit
        to: Notifs.unread > 0 ? 1 : 0
        fade: true
    }
    Spring {
        id: bellDnd
        token: Motion.snappy
        to: Notifs.dnd ? 1 : 0
        fade: true
    }
    Pressable {
        id: bell

        readonly property real on: Math.max(0, Math.min(1, bellFade.value))
        readonly property real unread: Math.max(0, Math.min(1, bellUnread.value))
        readonly property real off: Math.max(0, Math.min(1, bellDnd.value))

        objectName: "campanita"
        // Centrada en su lugar animado: crece desde ahí.
        x: root.px(root.groupRight - (bellW.value + root.bellSlot) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: root.bellSlot
        height: Theme.hitTarget
        radius: height / 2
        padding: 0
        scale: Motion.scaleAt(on)
        opacity: on * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        enabled: root.bellShown && !root.holding && !root.collapsed
        onClicked: {
            if (root.notifsOn)
                Notifs.hidePanel();
            else
                Notifs.showPanel(root.screen.name);
        }

        Icon {
            anchors.centerIn: parent
            name: "bell"
            opacity: (1 - bell.off) * (1 - bell.unread)
        }
        Icon {
            anchors.centerIn: parent
            name: "bell"
            color: Theme.accent
            opacity: (1 - bell.off) * bell.unread
        }
        Icon {
            anchors.centerIn: parent
            name: "bellOff"
            opacity: bell.off * (1 - bell.unread)
        }
        Icon {
            anchors.centerIn: parent
            name: "bellOff"
            color: Theme.accent
            opacity: bell.off * bell.unread
        }
    }
    // Cuelga debajo de la pastilla, como el calendario.
    NotifPanel {
        id: notifPanel

        origin: bell
        open: root.notifsOn
        gap: Math.round(bar.y + bar.baseH - bell.y - bell.height) + Theme.space.sm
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
            max: Services.Audio.volumeMax
            muted: osdMuted.value
            mic: Math.max(0, Math.min(1, osdMic.value))
        }
    }

    // Grabando este monitor (grabacion/): un punto rojo en la punta izquierda
    // del vidrio, en el aire antes de los workspaces; replegada, en la tapa
    // redonda de la rayita. Entra con snappy y respira (Motion.recordingPulse,
    // en el render thread) mientras dura. Se aparta con los paneles y el
    // aviso de volumen, como el resto del contenido.
    readonly property bool recordingHere: Grabacion.recording && Grabacion.screenName === screen.name
    Spring {
        id: recSpring
        token: root.recordingHere ? Motion.snappy : Motion.snappyExit
        to: root.recordingHere ? 1 : 0
        fade: true
    }
    Item {
        id: recDot

        readonly property real on: Math.max(0, Math.min(1, recSpring.value))
        readonly property real leftPad: root.lerp(root.restPad, root.compactPadH, root.cFade * root.compactOn)
        readonly property real size: Math.min(Theme.recordingDot, bar.baseH - Theme.edgeWidth * 2)

        width: size
        height: size
        x: root.px(bar.x + Math.min(leftPad, bar.baseH) / 2 - size / 2)
        y: root.px(bar.y + (bar.baseH - size) / 2)
        opacity: on * root.restFade * root.osdOut
        scale: root.lerp(Motion.enterScale, 1, on)
        visible: opacity > 0

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Theme.recording

            SequentialAnimation on opacity {
                running: recDot.visible && !Motion.reducedMotion
                loops: Animation.Infinite
                alwaysRunToEnd: true

                OpacityAnimator {
                    from: 1
                    to: Theme.recordingPulseMin
                    duration: Motion.recordingPulse
                    easing.type: Motion.pulseEasing
                }
                OpacityAnimator {
                    from: Theme.recordingPulseMin
                    to: 1
                    duration: Motion.recordingPulse
                    easing.type: Motion.pulseEasing
                }
            }
        }
    }
}
