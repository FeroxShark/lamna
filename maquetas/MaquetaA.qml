import QtQuick
import Quickshell.Hyprland
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.launcher
import qs.power
import qs.configuracion
import qs.grabacion
import qs.notifs
import qs.overview
import qs.services as Services

// Maqueta A: píldora arriba que crece a barra, la misma en cada monitor
// (pedido de Ferox 2026-10-07: antes los laterales tenían solo workspaces).
//
// En reposo, una píldora de vidrio fino pegada al borde de arriba. La hora
// y la fecha van en el centro exacto del monitor, siempre (es el ancla: con
// el orden libre, Ferox 2026-10-09, la hora no se mueve). Las demás piezas
// siguen el orden y las piezas del perfil (Services.Ajustes, "principal" o
// "laterales"): las de antes de la hora a su izquierda, las de después a su
// derecha. Por defecto, a la izquierda los workspaces de ese monitor (el
// activo y los ocupados, con los íconos de las ventanas de cada uno; ver
// services/Workspaces y Workspaces.qml) y a la derecha la bandeja del
// sistema replegada en un botón (Tray, una vista por monitor del mismo
// servicio), la campanita y, revelada, el volumen y el apagado. Al pasar el
// mouse el mismo vidrio crece y se espesa, y descubre los controles, que ya
// están en su lugar.
// Cada lado mide lo que tiene (sin huecos, Ferox 2026-10-09): los
// workspaces vacíos del bloque del monitor son el equilibrador (Ferox
// 2026-10-07): si el otro lado es más ancho, se agregan los vacíos de menor
// número que entren, y si a un lado le falta menos de un workspace para el
// otro, se iguala con aire. Si no, la pastilla queda más ancha de un lado.
// Sin volumen ni apagado, revelarla muestra todos los vacíos del bloque. El
// alto es el mismo en todas, así la reserva es igual y las ventanas quedan
// alineadas entre pantallas. `main` es solo la del monitor principal: la
// que escribe el estado en `Barra` y se anota en el checklist.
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
// Cada perfil tiene su modo (Ferox 2026-10-09). Por defecto los laterales
// reservan (la pastilla siempre a la vista, con la mitad de gaps_out arriba y
// abajo, Ferox 2026-10-07; sin repliegue ni vistazo; el hover y Super la
// revelan igual) y el principal flota:
//
// - flotante: no reserva nada, las ventanas suben hasta arriba. Si alguna
//   del workspace activo cruza la pastilla (Services.Clients, por eventos),
//   la pastilla se repliega según el repliegue del perfil: a la rayita, el mismo
//   vidrio de la pastilla hecho una línea, con su contorno suave, centrada
//   entre el borde de arriba y las ventanas (`stripY`, por defecto), o a la
//   pastilla compacta: el mismo vidrio, chico, con los
//   workspaces del monitor y la hora con la fecha corta ("05:08 mié 7"); la
//   hora sigue en el centro del monitor y los workspaces de su lado, así
//   que la compacta no es simétrica; o a nada: la rayita sin vidrio (la
//   zona de input queda). Vuelve con el mouse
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
// La vista de workspaces (Overview, mantener Super ~0,5 s, Ferox 2026-11-11):
// la pastilla no cambia, queda revelada como con Super (`peeked`, `ovHere`) y
// debajo cuelga la tira de miniaturas, una ventana aparte (overview/
// OverviewStrip). Esta pastilla solo le dice dónde termina su vidrio
// (`ovBottom`, vía Overview.bottoms) para que la tira cuelgue de ahí.
//
// - reservada: a la vista siempre y reserva su franja (lo de los laterales).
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

    // --- Perfil y modo --------------------------------------------------------

    // Cada pastilla sigue a su perfil de la Configuración (Ferox 2026-10-09):
    // la del principal o la de los laterales, cada una con su orden, sus
    // piezas, su modo y su repliegue (Services.Ajustes). Por defecto, el
    // principal flotante con la rayita y los laterales reservando: la
    // pastilla siempre a la vista, con la mitad de gaps_out arriba y abajo
    // (Theme.lateralGap: el gaps_out entero era demasiado, Ferox 2026-10-07).
    readonly property string profile: main ? "principal" : "laterales"
    readonly property string mode: Services.Ajustes.barMode(profile)
    readonly property bool flotante: mode === "flotante"
    readonly property bool muesca: mode === "muesca"
    // La forma (Ferox 2026-11-19, variante A de la pastilla dividida): tres
    // pastillas de vidrio con aire entre ellas, o la única de antes (Barra.forma).
    // Dividida: izquierda = baterías y workspaces; centro = hora y fecha,
    // campanita y clima; derecha = bandeja, volumen compacto, subtítulos,
    // cafeína, ajustes y apagado. Un solo motor: lo de abajo (repliegue,
    // vistazo, aviso de volumen, launcher, apagado, popups) es el mismo; cambia
    // la geometría (sección "La pastilla dividida") y el centro es el `bar`.
    readonly property bool dividida: Barra.dividida
    // Los datos de las piezas nuevas (clima, volumen compacto): los reales de
    // los servicios (con SHELL_PASTILLA_DEMO=1, de mentira, para capturas).
    readonly property PropuestaDatos datos: PropuestaDatos {
        demo: Barra.demo
    }
    // A qué se repliega en flotante: "rayita", "compacta" o "nada" (la
    // rayita que se apaga: misma geometría y misma zona de input).
    readonly property string collapseKind: Services.Ajustes.barCollapse(profile)

    edgeGap: flotante ? Theme.space.xs : muesca ? Theme.notchGap : Math.round(HyprlandGaps.at(edge) * Theme.lateralGap)
    windowGap: muesca ? 0 : edgeGap
    subtractGaps: !muesca
    reservable: !flotante
    peeked: Barra.peeking || ovHere

    // El cambio de modo mueve la pastilla y le cambia el aire: por resorte,
    // como todo. Lo que reserva no se anima (sería un reconfigure del
    // compositor por frame): usa los destinos.
    readonly property int padVTarget: muesca ? Theme.space.xs : Theme.space.sm
    // El aire de las puntas, el mismo que arriba y abajo de un control
    // (Ferox 2026-11-15: "todos los bordes iguales"): el botón de la punta
    // queda concéntrico con la curva del vidrio.
    readonly property real restPadTarget: (Math.max(clock.implicitHeight + padVTarget * 2, Theme.hitTarget) - Theme.hitTarget) / 2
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
    readonly property real pad: restPadTarget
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
    readonly property rect restRect: Qt.rect(restX, edgeGap, restW, barH)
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
    // Con el hover apagado en el principal (Ajustes.hoverReveal), el mouse
    // tampoco la saca de la rayita.
    hoverReveals: !main || Services.Ajustes.hoverReveal
    // La dividida ya es chica en reposo: con el repliegue "compacta" no hay
    // nada más que achicar (sigue flotando sobre las ventanas).
    readonly property bool collapsible: !dividida || collapseKind !== "compacta"
    collapsed: shown && covered && collapsible && !(linger && hoverReveals) && !holding && !pinned && !picking && !Barra.peeking && !ovHere && !glancing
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
    // A qué se repliega: 0 = la pastilla compacta, 1 = la rayita (o nada,
    // que es la rayita sin vidrio), según el perfil. Cambiarlo en vivo es
    // una transición, no un salto.
    readonly property bool rayitaHere: collapseKind !== "compacta"
    Spring {
        id: stripMix
        objectName: "rayitaMix"
        token: Motion.smooth
        to: root.rayitaHere ? 1 : 0
        fade: true
    }
    readonly property real stripOn: stripMix.value
    // "nada": el vidrio de la rayita se apaga.
    Spring {
        id: ghostMix
        token: Motion.smooth
        to: root.collapseKind === "nada" ? 1 : 0
        fade: true
    }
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
    // Centrada en el monitor como la pastilla: la hora y los workspaces de
    // su lado (`wsSide`). Animada (lo que se ve) y destino (zonas y `Barra`).
    readonly property real compactW: compactPadH * 2 + workspaces.implicitWidth + wsGapAnim + compactClockW.value
    readonly property real compactH: Math.max(compactClockH.value, workspaces.fillH) + compactPadV * 2
    readonly property real compactX: cx - compactW / 2
    readonly property real compactTargetW: compactPadH * 2 + wsBaseW + (wsOn ? wsGap : 0) + compactClock.implicitWidth
    readonly property real compactTargetH: Math.max(compactClock.implicitHeight, workspaces.fillH) + compactPadV * 2
    readonly property real compactTargetX: cx - compactTargetW / 2
    // El centro de la hora en la compacta, y el que se ve: entre el de la
    // pastilla y este, con el repliegue (los dos relojes se cruzan ahí).
    readonly property real compactClockCx: wsSide < 0 ? compactX + compactW - compactPadH - compactClockW.value / 2 : compactX + compactPadH + compactClockW.value / 2
    readonly property real shownClockCx: lerp(clockCx, compactClockCx, cFade * compactOn)
    // Lo replegado que se ve: entre la compacta y la rayita.
    readonly property real collapsedW: lerp(compactW, restW, stripOn)
    readonly property real collapsedH: lerp(compactH, stripH, stripOn)
    readonly property real collapsedX: lerp(compactX, restX, stripOn)
    readonly property real collapsedY: lerp(fromEdge(edgeGapSpring.value, compactH), stripY, stripOn)
    // Cuánto de la compacta se ve (0 con la rayita).
    readonly property real compactFade: cFade * compactOn
    collapsedZone: rayitaHere ? edgeRectAt(restX, restW, Math.max(stripY + stripH, HyprlandGaps.windowsAt(edge))) : edgeRectAt(compactTargetX, compactTargetW, edgeGap + compactTargetH)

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
    readonly property bool glancing: flotante && rayitaHere && (glanceShown || Barra.volumeShown)

    function glance() {
        if (!flotante || !rayitaHere)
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
        if (wsSeen > 0 && wsActive !== wsSeen && Services.Ajustes.glance)
            glance();
        wsSeen = wsActive;
    }
    // El foco pasó a este monitor desde otro (al arrancar no cuenta).
    property string focusSeen: ""
    Connections {
        target: Hyprland

        function onFocusedMonitorChanged() {
            const name = Hyprland.focusedMonitor?.name ?? "";
            if (root.focusSeen !== "" && name !== root.focusSeen && name === root.screen.name && Services.Ajustes.glance)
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
    readonly property bool wsOn: Services.Ajustes.barPiece(profile, "workspaces")
    // La vista de workspaces puede colgar de esta pastilla: está a la vista,
    // sin el launcher ni el apagado encima y sin workspaces de mentira
    // (`wsspam`). `ovHere` = además está abierta en este monitor: la
    // pastilla se revela aunque Super no esté apretada (por IPC), como
    // `peeked`, y sale de la rayita.
    readonly property bool ovAllowed: shown && !holding && wsOverride === null
    readonly property bool ovHere: ovAllowed && Overview.open && Overview.screenName === screen.name
    // Dónde termina el vidrio de la pastilla revelada (desde el borde de
    // arriba del monitor), o -1 si la vista no puede colgar de ella.
    readonly property real ovBottom: ovAllowed ? edgeGap + barH : -1
    onOvBottomChanged: Overview.setBottom(screen.name, ovBottom)
    // Dónde termina el vidrio ahora, también replegado a rayita o a compacta
    // (Ferox 2026-11-19: con la pastilla colapsada la tarjeta salía más
    // abajo): de ahí se despegan las notificaciones (Barra.restBottomOf).
    readonly property real restBottom: shown ? Math.round(bar.y + bar.baseH) : -1
    onRestBottomChanged: Barra.setRestBottom(screen.name, restBottom)
    Component.onCompleted: {
        Overview.setBottom(screen.name, ovBottom);
        Barra.setRestBottom(screen.name, restBottom);
    }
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

    // Con el micrófono muteado, el principal ya lo dice con la gota (abajo):
    // su aviso de micrófono no sale (pedido de Ferox 2026-10-21, "que quede
    // sólo la gota"). Los otros monitores no tienen gota: lo siguen mostrando.
    readonly property bool osdOn: Barra.volumeShown && !(root.main && Barra.micShown && Services.MicMute.muted)

    // 0 = nada, 1 = a la vista (entra con smooth, sale con smoothExit).
    Spring {
        id: osdSpring
        objectName: "avisoVolumen"
        token: root.osdOn ? Motion.smooth : Motion.smoothExit
        to: root.osdOn ? 1 : 0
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
    // La gota del micrófono muteado (Services.MicMute), solo en el principal:
    // cae con `bouncy` y vuelve a la pastilla con `smoothExit`, sin rebote.
    Spring {
        id: dropSpring
        token: Services.MicMute.muted ? Motion.bouncy : Motion.smoothExit
        to: root.main && Services.MicMute.muted ? 1 : 0
        fade: true
    }
    readonly property real osd: Math.max(0, Math.min(1, osdSpring.value))
    // El vidrio crece (Theme.osdScale) mientras se ve (Ferox 2026-10-07: "se
    // ve poco"): mueve algo, así que va aparte del fade, con su rebote al
    // llegar. Revelada no crece: el mouse está sobre el control.
    Spring {
        id: osdGrowSpring
        objectName: "avisoCrece"
        token: root.osdOn ? Motion.smooth : Motion.smoothExit
        to: root.osdOn ? 1 : 0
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
    extraAnimating: launcherAnimating || powerAnimating || collapseSpring.running || collapseFade.running || stripMix.running || compactClockW.running || compactClockH.running || padVSpring.running || restPadSpring.running || edgeGapSpring.running || tray.animating || picker.busy || calendar.busy || notifPanel.busy || trayMenu.busy || windowMenu.busy || bellW.running || bellFade.running || ghostMix.running || volW.running || powW.running || cfgW.running || gamerFade.running || statsW.running || statsRW.running || batW.running || battery.animating || nbW.running || nbFade.running || cafW.running || cafFade.running || spreadSpring.running || climaShow.running || climaPop.animating || volPop.animating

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
    // El menú de la bandeja (TrayMenu) nace del ícono, con la misma mecánica
    // y sin convivir con los otros; sus submenús suman rectángulos a la
    // máscara (`pickExtra`). Irse con el mouse no lo cierra.
    readonly property alias trayMenu: trayMenu
    readonly property bool trayMenuOn: shown && trayMenu.open
    // El menú de una ventana (WindowMenu, "Finalizar tarea") nace del ícono
    // del workspace con click derecho; lo mismo, en un solo nivel.
    readonly property alias windowMenu: windowMenu
    readonly property alias workspaces: workspaces
    readonly property bool windowMenuOn: shown && windowMenu.open
    // El pronóstico (ClimaPopup, solo la dividida) nace del chip del clima con
    // la misma mecánica que el calendario.
    readonly property bool climaPopOn: shown && climaPop.open
    picking: pickerOn || calendarOn || notifsOn || trayMenuOn || windowMenuOn || climaPopOn
    pickExtra: trayMenuOn ? trayMenu.extraZones : []
    pickZone: windowMenuOn ? windowMenu.zone : trayMenuOn ? trayMenu.zone : notifsOn ? Qt.rect(notifPanel.x, notifPanel.y, notifPanel.width, notifPanel.height) : calendarOn ? Qt.rect(calendar.x, calendar.y, calendar.width, calendar.height) : climaPopOn ? Qt.rect(climaPop.x, climaPop.y, climaPop.width, climaPop.height) : Qt.rect(picker.x, picker.y, picker.width, picker.height)
    function hideNotifs() {
        if (notifsHere)
            Notifs.hidePanel();
    }
    // Las ventanas de una zona de Workspaces, con su título de ahora (o la
    // app, si no tiene).
    function windowEntries(zone: Item): var {
        return zone ? zone.addresses.map(a => ({ address: a, title: Services.Ventanas.nameOf(a) })) : [];
    }
    onNotifsOnChanged: {
        if (notifsOn) {
            picker.open = false;
            calendar.open = false;
            climaPop.open = false;
            trayMenu.close();
            windowMenu.close();
        }
    }
    onTrayMenuOnChanged: {
        if (trayMenuOn) {
            picker.open = false;
            calendar.open = false;
            climaPop.open = false;
            windowMenu.close();
            hideNotifs();
        }
    }
    onWindowMenuOnChanged: {
        if (windowMenuOn) {
            picker.open = false;
            calendar.open = false;
            climaPop.open = false;
            trayMenu.close();
            hideNotifs();
        }
    }
    onPressedOutsidePick: {
        picker.open = false;
        calendar.open = false;
        climaPop.open = false;
        trayMenu.close();
        windowMenu.close();
        hideNotifs();
    }
    // El mouse se fue de la pastilla y del popup (con la gracia de lingerMs).
    onPickLeft: picker.open = false
    onHoldingChanged: {
        if (holding) {
            picker.open = false;
            calendar.open = false;
            climaPop.open = false;
            trayMenu.close();
            windowMenu.close();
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
        onActiveChanged: console.log(`grab ${root.screen.name}: ${active ? "activo" : "inactivo"} (launcher=${Launcher.open} power=${Power.open} salidas=${picker.open} calendario=${calendar.open} notifs=${root.notifsOn} menuBandeja=${trayMenu.open} menuVentana=${windowMenu.open})`)
        onCleared: {
            console.log(`grab ${root.screen.name}: cleared (click afuera o foco perdido; launcher=${Launcher.open} power=${Power.open} salidas=${picker.open} calendario=${calendar.open} notifs=${root.notifsOn} menuBandeja=${trayMenu.open} menuVentana=${windowMenu.open})`);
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
            climaPop.open = false;
            trayMenu.close();
            windowMenu.close();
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
    // Lo revelado: el volumen y el apagado, cada uno con su ancho entero
    // (el vidrio los descubre al crecer; `progress` dice cuánto).
    readonly property bool volumeOn: Services.Ajustes.barPiece(profile, "volumen")
    readonly property bool powerButtonOn: Services.Ajustes.barPiece(profile, "apagado")
    readonly property bool settingsOn: Services.Ajustes.barPiece(profile, "ajustes")
    // Los subtítulos en vivo: sin el script instalado (laptop) no hay botón.
    readonly property bool subsOn: Services.Ajustes.barPiece(profile, "subtitulos") && Services.Subtitulos.present
    // La batería de los periféricos (Services.Bateria): solo si hay alguno.
    readonly property bool batteryOn: Services.Ajustes.barPiece(profile, "bateria") && Services.Bateria.present
    Spring {
        id: batW
        token: Motion.smooth
        to: root.batteryOn ? battery.implicitWidth : 0
    }
    // La batería de la notebook (Services.BateriaPropia, NotebookBattery):
    // junto a la fecha, en reposo y revelada; sin batería propia no está.
    readonly property bool notebookOn: Services.Ajustes.barPiece(profile, "notebook") && Services.BateriaPropia.presente
    Spring {
        id: nbW
        objectName: "notebook"
        token: root.notebookOn ? Motion.smooth : Motion.smoothExit
        to: root.notebookOn ? notebook.implicitWidth : 0
    }
    Spring {
        id: nbFade
        token: nbW.token
        to: root.notebookOn ? 1 : 0
        fade: true
    }
    // El modo cafeína (CafeinaChip, Ferox 2026-11-19): un botón con la taza
    // junto a los controles de la derecha. Prendido, también en reposo (con lo
    // que falta); apagado, solo con la pastilla revelada. Sale con el mismo
    // resorte que el chip de la batería.
    readonly property bool cafeinaPiece: Services.Ajustes.barPiece(profile, "cafeina")
    readonly property bool cafeinaOn: cafeinaPiece && (Services.Cafeina.activa || revealed)
    Spring {
        id: cafW
        objectName: "cafeina"
        token: root.cafeinaOn ? Motion.smooth : Motion.smoothExit
        to: root.cafeinaOn ? cafeina.implicitWidth : 0
    }
    Spring {
        id: cafFade
        token: cafW.token
        to: root.cafeinaOn ? 1 : 0
        fade: true
    }
    Spring {
        id: volW
        token: Motion.smooth
        to: root.volumeOn ? (root.dividida ? volChip.implicitWidth : volume.implicitWidth) : 0
    }
    Spring {
        id: powW
        token: Motion.smooth
        to: root.powerButtonOn ? Theme.hitTarget : 0
    }
    // Ancho con la pastilla revelada (siempre que haya botón) y en reposo
    // (solo con los subtítulos prendidos: es el indicador de estado).
    Spring {
        id: subW
        token: Motion.smooth
        to: root.subsOn ? Theme.hitTarget : 0
    }
    Spring {
        id: subRestW
        token: Motion.smooth
        to: root.subsOn && Services.Subtitulos.on ? Theme.hitTarget : 0
    }
    Spring {
        id: cfgW
        token: Motion.smooth
        to: root.settingsOn ? Theme.hitTarget : 0
    }

    // --- Modo gamer ---------------------------------------------------------
    //
    // Con el modo gamer prendido (Services.Gamer: sin blur en Hyprland) el
    // vidrio pasa a un sólido opaco pensado para eso (Theme.gamerSurface,
    // con su contorno; sin brillo ni sombra), la hora y la fecha van en
    // blanco pleno y con más peso, y revelada suma la pieza "datos"
    // (GamerStats: fps, GPU, procesador y ping) en la punta del lado que no
    // tiene los controles. Los datos se leen solo mientras alguna pastilla
    // los muestra (`Gamer.viewers`). Lo que cuelga de la pastilla (el
    // calendario, las notificaciones, el selector de salida, el menú y el
    // cartelito de la bandeja) pasa al mismo sólido (`solid` de Surface).
    // Fuera del modo gamer nada de esto está.
    readonly property bool gamer: Services.Gamer.active
    // Los datos van en el principal revelados (como siempre) y, en la
    // pastilla dividida, en los secundarios: ahí fijos, a la vista en
    // reposo y en su forma compacta (`stats.compact`), sin hover ni Super
    // (pedido de Ferox 2026-11-21: jugando en el principal no va a apretar
    // Super para ver la GPU, el procesador y el ping desde el otro monitor).
    // Con la forma única los laterales siguen sin datos (no entran).
    readonly property bool statsPinned: gamer && !main && dividida
    readonly property bool statsOn: gamer && (main || dividida)
    // Cuánto de los datos se ve: fijos, todo; en el principal, lo que
    // descubre el reveal.
    readonly property real statsK: statsPinned ? 1 : progress
    // 0 = el vidrio de siempre, 1 = el sólido.
    Spring {
        id: gamerFade
        objectName: "gamer"
        token: root.gamer ? Motion.smooth : Motion.smoothExit
        to: root.gamer ? 1 : 0
        fade: true
    }
    readonly property real gamerOn: Math.max(0, Math.min(1, gamerFade.value))
    Spring {
        id: statsW
        token: Motion.smooth
        to: root.statsOn ? stats.implicitWidth : 0
    }
    // Con la pastilla dividida los datos se reparten (Ferox 2026-11-22): los
    // fps y la GPU en la izquierda ("datos"), el procesador, la memoria y el
    // ping en la punta de la derecha ("datosDer"), así los costados quedan
    // parejos.
    Spring {
        id: statsRW
        token: Motion.smooth
        to: root.statsOn && root.dividida ? statsR.implicitWidth : 0
    }
    readonly property bool statsShown: statsOn && (revealed || statsPinned)
    onStatsShownChanged: Services.Gamer.viewers += statsShown ? 1 : -1
    Component.onDestruction: {
        if (statsShown)
            Services.Gamer.viewers -= 1;
        Overview.setBottom(screen.name, -1);
        Barra.setRestBottom(screen.name, -1);
    }

    // --- Geometría: todo alrededor del centro ----------------------------
    //
    // La pastilla va centrada en el monitor (Ferox 2026-10-09: achicarse o
    // crecer de un solo lado, no; simétrica) y la hora en su centro (Ferox
    // 2026-11-15: "siempre centrada"). Las piezas del perfil van en su
    // orden alrededor de la hora: las de antes a su izquierda, las de
    // después a su derecha. Los dos lados miden lo mismo: el de los
    // workspaces se equilibra con vacíos (el equilibrador, Ferox
    // 2026-10-07: los de menor número que entren enteros) y lo que falta
    // para el píxel se reparte entre todas sus separaciones, sin hueco en
    // ninguna punta (`balance`). Solo si los workspaces ocupados ya son más
    // largos que el otro lado la hora se corre (la mitad de lo que sobra).
    //
    // Los destinos (sin resortes) deciden las zonas de input, la reserva y
    // cuántos vacíos agrega el equilibrador; los resortes, lo que se ve.

    readonly property real cx: width / 2
    readonly property real clockHalf: clock.implicitWidth / 2

    // El orden del perfil, de izquierda a derecha; cada lado, de adentro
    // (junto a la hora) hacia afuera.
    readonly property var order: Services.Ajustes.barOrder(profile)
    readonly property int clockAt: Math.max(0, order.indexOf("reloj"))
    // Los datos del modo gamer no son del perfil: van en la punta del lado
    // con menos controles (a la izquierda si empatan). Sin modo gamer miden
    // cero y no cuentan.
    readonly property bool statsLeft: order.slice(0, clockAt).filter(n => isControl(n)).length <= order.slice(clockAt + 1).filter(n => isControl(n)).length
    readonly property var leftPieces: order.slice(0, clockAt).reverse().concat(statsLeft ? ["datos"] : [])
    readonly property var rightPieces: order.slice(clockAt + 1).concat(statsLeft ? [] : ["datos"])
    // De qué lado están los workspaces: -1 a la izquierda, 1 a la derecha.
    readonly property int wsSide: rightPieces.indexOf("workspaces") >= 0 ? 1 : -1

    // Ancho de los workspaces que hay que mostrar (activo y ocupados), destino.
    readonly property real wsBaseW: {
        let w = 0;
        const list = wsList;
        for (let i = 0; i < list.length; i++)
            w += workspaces.slotWidth(list[i].windows.length);
        return w;
    }
    readonly property real trayButtonW: tray.present ? tray.slot : 0
    readonly property real bellRestW: bellPinned ? bellSlot + bellCountW : 0
    readonly property real bellOpenW: bellOn ? bellSlot + bellCountW : 0
    readonly property real notebookW: notebookOn ? notebook.implicitWidth : 0
    readonly property real cafeinaW: cafeinaPiece && Services.Cafeina.activa ? cafeina.implicitWidth : 0
    readonly property real cafeinaOpenW: cafeinaPiece ? cafeina.implicitWidth : 0

    function isControl(n: string): bool {
        return n === "bateria" || n === "volumen" || n === "subtitulos" || n === "ajustes" || n === "apagado";
    }
    // La separación entre una pieza y la anterior (la más cerca de la
    // hora): la de los workspaces y la bandeja con la hora, nada entre la
    // bandeja y la campanita (ya tienen aire adentro), `gap` antes y
    // después de los controles y poco entre los dos controles.
    function gapBetween(prev: string, n: string): real {
        const a = isControl(prev);
        const b = isControl(n);
        if (prev === "datos" || n === "datos")
            return gap;
        if (a && b)
            return Theme.space.xs;
        if (a || b)
            return gap;
        if (prev === "reloj" || prev === "workspaces" || n === "workspaces")
            return wsGap;
        return 0;
    }
    // Lo que ocupa un lado: sus piezas (`list`, de adentro hacia afuera)
    // con sus separaciones, medido desde donde empieza (el borde del reloj
    // o el ancla). `w(n)` es el ancho de cada una y `k(n)` cuánto está
    // (0..1): la separación entra con ella, más `extra` (el equilibrio). Devuelve el total y dónde
    // empieza cada pieza.
    function span(list: var, w: var, k: var, extra: real): var {
        let x = 0;
        let prev = "reloj";
        const at = {};
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            const width = w(n);
            const on = k(n);
            if (on > 0)
                x += (gapBetween(prev, n) + extra) * on;
            at[n] = x;
            x += width;
            if (on > 0)
                prev = n;
        }
        return { total: x, at: at };
    }
    function shown(width: real): real {
        return width > 0 ? 1 : 0;
    }
    // Anchos de destino: en reposo (la bandeja plegada, la campanita solo
    // si está fija) y revelada. `f` = vacíos del equilibrador.
    function restWidth(n: string, f: int): real {
        return n === "workspaces" ? wsBaseW + f * workspaces.slot : n === "bandeja" ? trayButtonW : n === "campanita" ? bellRestW : n === "notebook" ? notebookW : n === "cafeina" ? cafeinaW : n === "subtitulos" ? (subsOn && Services.Subtitulos.on ? Theme.hitTarget : 0) : 0;
    }
    function openWidth(n: string, f: int): real {
        return n === "workspaces" ? wsBaseW + f * workspaces.slot : n === "bandeja" ? tray.targetWidth : n === "campanita" ? bellOpenW : n === "notebook" ? notebookW : n === "cafeina" ? cafeinaOpenW : n === "volumen" ? (volumeOn ? volume.implicitWidth : 0) : n === "subtitulos" ? (subsOn ? Theme.hitTarget : 0) : n === "ajustes" ? (settingsOn ? Theme.hitTarget : 0) : n === "apagado" ? (powerButtonOn ? Theme.hitTarget : 0) : n === "datos" ? (statsOn ? stats.implicitWidth : 0) : n === "bateria" ? (batteryOn ? battery.implicitWidth : 0) : 0;
    }
    // Anchos animados (lo que se ve).
    function animWidth(n: string): real {
        return n === "workspaces" ? workspaces.implicitWidth : n === "bandeja" ? tray.implicitWidth : n === "campanita" ? bellW.value : n === "notebook" ? nbW.value : n === "cafeina" ? cafW.value : n === "volumen" ? volW.value * progress : n === "subtitulos" ? Math.max(subRestW.value, subW.value * progress) : n === "ajustes" ? cfgW.value * progress : n === "apagado" ? powW.value * progress : n === "datos" ? statsW.value * statsK : n === "bateria" ? batW.value * progress : 0;
    }
    function animOn(n: string): real {
        const ref = n === "workspaces" ? workspaces.slot : Theme.hitTarget;
        const hidden = (isControl(n) && n !== "subtitulos") || n === "datos" || n === "datosDer";
        const base = n === "volumen" ? volW.value : n === "ajustes" ? cfgW.value : n === "apagado" ? powW.value : n === "datos" ? statsW.value : n === "datosDer" ? statsRW.value : n === "bateria" ? batW.value : animWidth(n);
        return Math.max(0, Math.min(1, base / ref)) * (hidden ? Math.max(0, Math.min(1, progress)) : 1);
    }
    function restSpan(list: var, f: int): var {
        return span(list, n => restWidth(n, f), n => shown(restWidth(n, f)), 0);
    }
    function openSpan(list: var, f: int): var {
        return span(list, n => openWidth(n, f), n => shown(openWidth(n, f)), 0);
    }
    // Vacíos que entran enteros en lo que le falta al lado de los
    // workspaces (`diff`), de los que haya.
    function fillFor(diff: real): int {
        return Math.min(wsSpare.length, Math.max(0, Math.floor(diff / workspaces.slot)));
    }
    readonly property var wsPieces: wsSide < 0 ? leftPieces : rightPieces
    readonly property var otherPieces: wsSide < 0 ? rightPieces : leftPieces
    // Cómo se equilibra un estado. `other` = lo que mide el lado sin
    // workspaces, `widthOf(n, f)` = el ancho de cada pieza con `f` vacíos,
    // `excess` = cuánto más largo tiene que quedar el lado de los
    // workspaces (lo que la hora está corrida en reposo, ver abajo). Agrega
    // los vacíos que entran enteros y lo que falta para el píxel lo
    // reparte entre todas las separaciones de ese lado (`per`: entre las
    // piezas, la hora y las ranuras de los workspaces), así no queda hueco
    // en ningún lado. `over` = lo que le sobra al lado de los workspaces.
    function balance(other: real, widthOf: var, excess: real): var {
        const tot = f => span(wsPieces, n => widthOf(n, f), n => shown(widthOf(n, f)), 0).total;
        const target = other + excess;
        const fill = fillFor(target - tot(0));
        const slack = target - tot(fill);
        const slots = wsOn ? wsList.length + fill : 0;
        const gaps = wsPieces.filter(n => widthOf(n, fill) > 0).length + Math.max(0, slots - 1);
        const room = Math.max(0, slack);
        return {
            fill: fill,
            per: gaps > 0 ? room / gaps : 0,
            // Sin separaciones (el lado vacío), lo que falta va de aire.
            air: gaps > 0 ? 0 : room,
            over: Math.max(0, -slack),
            ws: tot(fill) + room
        };
    }
    // --- En reposo (destino)
    // Si los workspaces ocupados ya son más largos que el otro lado, no hay
    // con qué equilibrar sin dejar un hueco: la hora se corre la mitad
    // (`restExcess`) y la pastilla sigue centrada.
    readonly property real restOther: restSpan(otherPieces, 0).total
    readonly property var restBal: balance(restOther, (n, f) => restWidth(n, f), 0)
    readonly property int restFill: restBal.fill
    readonly property real restExcess: restBal.over
    readonly property real restWsHalf: clockHalf + restBal.ws + restBal.air + restPadTarget
    readonly property real restOtherHalf: clockHalf + restOther + restPadTarget
    readonly property real restHalfL: wsSide < 0 ? restWsHalf : restOtherHalf
    readonly property real restHalfR: wsSide < 0 ? restOtherHalf : restWsHalf

    // --- Revelada (destino)
    // Revelar no mueve lo que ya estaba (Ferox 2026-11-10: en una lateral
    // la campanita se corría 42 px bajo el mouse): la hora queda donde
    // estaba en reposo y lo que crece del otro lado lo equilibran los
    // workspaces. Si igual les sobra (los periféricos de su lado), al otro
    // le falta aire: va en su punta.
    readonly property real openOther: openSpan(otherPieces, 0).total
    readonly property var openBal: balance(openOther, (n, f) => openWidth(n, f), collapsed ? 0 : restExcess)
    readonly property int openFill: openBal.fill
    readonly property real openWsHalf: clockHalf + openBal.ws + openBal.air + pad
    readonly property real openOtherHalf: clockHalf + openOther + (collapsed ? 0 : openBal.over) + pad
    readonly property real openHalfL: wsSide < 0 ? openWsHalf : openOtherHalf
    readonly property real openHalfR: wsSide < 0 ? openOtherHalf : openWsHalf

    // En la compacta no hay nada que equilibrar: solo los que hay que
    // mostrar.
    readonly property int fill: dividida || (collapsed && !rayitaHere) ? 0 : revealed ? openFill : restFill
    // Lo que suma cada separación del lado de los workspaces (el
    // equilibrio): en la vista, por resorte; entre las ranuras, lo hace
    // Workspaces (`between`).
    readonly property real wsPer: dividida || (collapsed && !rayitaHere) ? 0 : revealed ? openBal.per : restBal.per
    Spring {
        id: spreadSpring
        token: Motion.smooth
        to: root.wsPer
    }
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
    readonly property real restW: dividida ? dRestTotal : restHalfL + restHalfR
    readonly property real openW: dividida ? dOpenTotal : openHalfL + openHalfR
    // Borde izquierdo de la píldora en reposo.
    readonly property real restX: dividida ? dRestX : cx - restW / 2
    readonly property real openX: dividida ? dOpenX : cx - openW / 2

    // --- Lo que se ve (resortes)
    readonly property real sidePad: lerp(restPad, pad, progress)
    readonly property var spanL: span(leftPieces, n => animWidth(n), n => animOn(n), wsSide < 0 ? spreadSpring.value : 0)
    readonly property var spanR: span(rightPieces, n => animWidth(n), n => animOn(n), wsSide > 0 ? spreadSpring.value : 0)
    // Cada lado, del centro de la hora a su borde.
    // El aire de las puntas (casi nunca: ver `balance`), al ritmo del
    // reveal.
    readonly property real airWs: lerp(restBal.air, collapsed ? 0 : openBal.air, progress)
    readonly property real airOther: lerp(0, collapsed ? 0 : openBal.over, progress)
    readonly property real airL: wsSide < 0 ? airWs : airOther
    readonly property real airR: wsSide < 0 ? airOther : airWs
    readonly property real halfL: clockW.value / 2 + spanL.total + sidePad + airL
    readonly property real halfR: clockW.value / 2 + spanR.total + sidePad + airR
    readonly property real pillW: dividida ? dCW : halfL + halfR
    // El centro de la hora: la pastilla centrada en el monitor deja el
    // borde izquierdo en `cx - pillW / 2` y la hora a `halfL` de ahí. Con
    // los lados equilibrados, el centro del monitor.
    readonly property real clockCx: cx + (halfL - halfR) / 2
    // Dónde empieza (desde el centro de la hora) cada pieza que se ve.
    function pieceAt(n: string): real {
        const sp = leftPieces.indexOf(n) >= 0 ? spanL : spanR;
        return clockW.value / 2 + (sp.at[n] ?? 0);
    }
    // El borde izquierdo de una pieza de ancho `w` (en el monitor).
    function pieceX(n: string, w: real): real {
        if (dividida)
            return dX(n) + (dW(n) - w) / 2;
        return leftPieces.indexOf(n) >= 0 ? clockCx - pieceAt(n) - w : clockCx + pieceAt(n);
    }
    // --- La pastilla dividida (Ferox 2026-11-19, variante A) --------------
    //
    // Tres pastillas de vidrio con aire entre ellas, cada una con sus piezas
    // en fila (las piezas son las de siempre, con sus resortes: `dW` es el
    // ancho animado de cada una y `dOn` cuánto está). El centro es el `bar`
    // (el launcher, el apagado, el aviso de volumen, la rayita y la gotita
    // son suyos) y va centrado en el monitor; los costados cuelgan de él.
    // En reposo cada uno mide lo que tiene; revelada, los dos costados se
    // igualan al más ancho (el contenido queda centrado en su pastilla).
    // El orden es fijo (el de la Configuración no cuenta en esta forma); sí
    // cuenta qué piezas están prendidas.
    readonly property var divL: ["rec", "datos", "notebook", "bateria", "workspaces"]
    readonly property var divC: ["reloj", "campanita", "clima"]
    readonly property var divR: ["bandeja", "volumen", "subtitulos", "cafeina", "ajustes", "apagado", "datosDer"]
    // Entre piezas de una misma pastilla, el aire de adentro de cada costado
    // y del centro, y entre pastillas.
    readonly property real divGap: Theme.space.xs
    readonly property real phSide: Theme.space.xs + 2
    readonly property real phCenter: Theme.space.sm
    readonly property real sectionGap: Theme.space.sm
    // Los datos del modo gamer, más separados de las demás piezas (Ferox
    // 2026-11-22: pegados al porcentaje, los workspaces se confundían).
    readonly property real statsGap: Theme.space.md

    // El clima: la pieza "clima" prendida y con datos (el chip se apaga y
    // se prende por resorte, como la campanita).
    readonly property bool climaOn: dividida && Services.Ajustes.barPiece(profile, "clima") && datos.climaListo
    Spring {
        id: climaShow
        objectName: "clima"
        token: root.climaOn ? Motion.smooth : Motion.smoothExit
        to: root.climaOn ? 1 : 0
        fade: true
    }
    readonly property real climaK: unit(climaShow.value)
    function unit(v: real): real {
        return Math.max(0, Math.min(1, v));
    }

    // Ancho animado de una pieza (lo que se ve) y cuánto está (0..1).
    function dW(n: string): real {
        if (n === "rec")
            return recDot.size * recDot.on;
        if (n === "datos")
            return statsW.value * statsK;
        if (n === "datosDer")
            return statsRW.value * statsK;
        if (n === "notebook")
            return nbW.value;
        if (n === "bateria")
            return batW.value * progress;
        if (n === "workspaces")
            return workspaces.implicitWidth;
        if (n === "reloj")
            return lerp(compactClockW.value, clockW.value, fadeProgress) + Theme.space.sm * 2;
        if (n === "campanita")
            return bellW.value;
        if (n === "clima")
            return climaChip.implicitWidth * climaK;
        if (n === "bandeja")
            return tray.implicitWidth;
        if (n === "volumen")
            return volW.value;
        if (n === "subtitulos")
            return Math.max(subRestW.value, subW.value * progress);
        if (n === "cafeina")
            return cafW.value;
        if (n === "ajustes")
            return cfgW.value * progress;
        if (n === "apagado")
            return powW.value * progress;
        return 0;
    }
    function dOn(n: string): real {
        if (n === "reloj")
            return 1;
        if (n === "clima")
            return climaK;
        if (n === "rec")
            return recDot.on;
        if (n === "volumen")
            return unit(volW.value / Theme.hitTarget);
        if (n === "workspaces")
            return unit(workspaces.implicitWidth / workspaces.slot);
        return animOn(n);
    }
    // Destinos (sin resortes): para las zonas, la reserva y `covered`.
    function dRestW(n: string): real {
        if (n === "rec")
            return recordingHere ? recDot.size : 0;
        if (n === "datos")
            return statsPinned ? stats.implicitWidth : 0;
        if (n === "datosDer")
            return statsPinned ? statsR.implicitWidth : 0;
        if (n === "notebook")
            return notebookW;
        if (n === "workspaces")
            return wsBaseW;
        if (n === "reloj")
            return compactClock.implicitWidth + Theme.space.sm * 2;
        if (n === "campanita")
            return bellRestW;
        if (n === "clima")
            return climaOn ? climaChip.narrowW : 0;
        if (n === "bandeja")
            return trayButtonW;
        if (n === "volumen")
            return volumeOn ? volChip.implicitWidth : 0;
        if (n === "subtitulos")
            return subsOn && Services.Subtitulos.on ? Theme.hitTarget : 0;
        if (n === "cafeina")
            return cafeinaW;
        return 0;
    }
    function dOpenW(n: string): real {
        if (n === "rec")
            return recordingHere ? recDot.size : 0;
        if (n === "datos")
            return statsOn ? stats.implicitWidth : 0;
        if (n === "datosDer")
            return statsOn ? statsR.implicitWidth : 0;
        if (n === "notebook")
            return notebookW;
        if (n === "bateria")
            return batteryOn ? battery.implicitWidth : 0;
        if (n === "workspaces")
            return wsBaseW;
        if (n === "reloj")
            return clock.implicitWidth + Theme.space.sm * 2;
        if (n === "campanita")
            return bellOpenW;
        if (n === "clima")
            return climaOn ? climaChip.wideW : 0;
        if (n === "bandeja")
            return tray.targetWidth;
        if (n === "volumen")
            return volumeOn ? volChip.implicitWidth : 0;
        if (n === "subtitulos")
            return subsOn ? Theme.hitTarget : 0;
        if (n === "cafeina")
            return cafeinaOpenW;
        if (n === "ajustes")
            return settingsOn ? Theme.hitTarget : 0;
        if (n === "apagado")
            return powerButtonOn ? Theme.hitTarget : 0;
        return 0;
    }
    // Lo que ocupa una pastilla por dentro y dónde empieza cada pieza.
    function dSpan(list: var, w: var, k: var): var {
        let x = 0;
        let last = 0;
        const at = {};
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            const width = w(n);
            const on = k(n);
            at[n] = x;
            if (width > 0) {
                x += width + divGap * on;
                last = divGap * on;
            }
        }
        return { total: Math.max(0, x - last), at: at };
    }
    function dTotal(list: var, w: var): real {
        let x = 0;
        let c = 0;
        for (let i = 0; i < list.length; i++) {
            const width = w(list[i]);
            if (width > 0) {
                x += width;
                c += 1;
            }
        }
        return c > 0 ? x + divGap * (c - 1) : 0;
    }
    // Lo que se ve (resortes).
    readonly property var dSpanL: dSpan(divL, n => dW(n), n => dOn(n))
    readonly property var dSpanC: dSpan(divC, n => dW(n), n => dOn(n))
    readonly property var dSpanR: dSpan(divR, n => dW(n), n => dOn(n))
    readonly property real dLNat: dSpanL.total
    readonly property real dCNat: dSpanC.total
    readonly property real dRNat: dSpanR.total
    readonly property real dSide: Math.max(dLNat, dRNat)
    readonly property real dLIn: dLNat + (dSide - dLNat) * unit(dLNat / Theme.hitTarget) * fadeProgress
    readonly property real dRIn: dRNat + (dSide - dRNat) * unit(dRNat / Theme.hitTarget) * fadeProgress
    // Cuánta pastilla hay (un costado vacío no deja un óvalo sin nada).
    readonly property real dLK: unit(dLIn / Theme.hitTarget)
    readonly property real dRK: unit(dRIn / Theme.hitTarget)
    readonly property real dCK: unit(dCNat / Theme.hitTarget)
    readonly property real dLW: dLIn + phSide * 2 * dLK
    readonly property real dRW: dRIn + phSide * 2 * dRK
    readonly property real dCW: dCNat + phCenter * 2 * dCK
    readonly property real dCX: cx - dCW / 2
    readonly property real dLX: dCX - sectionGap * dLK - dLW
    readonly property real dRX: dCX + dCW + sectionGap * dRK
    // Dónde empieza (en el monitor) cada pieza.
    function dX(n: string): real {
        if (divC.indexOf(n) >= 0)
            return dCX + phCenter * dCK + (dSpanC.at[n] ?? 0);
        if (divL.indexOf(n) >= 0)
            return dLX + phSide * dLK + (dLIn - dLNat) / 2 + (dSpanL.at[n] ?? 0);
        return dRX + phSide * dRK + (dRIn - dRNat) / 2 + (dSpanR.at[n] ?? 0);
    }
    // Los destinos: en reposo y revelada.
    function dPill(nat: real, pad: real): real {
        return nat > 0 ? nat + pad * 2 : 0;
    }
    readonly property real dRestL: dTotal(divL, n => dRestW(n))
    readonly property real dRestC: dTotal(divC, n => dRestW(n))
    readonly property real dRestR: dTotal(divR, n => dRestW(n))
    readonly property real dRestLW: dPill(dRestL, phSide)
    readonly property real dRestRW: dPill(dRestR, phSide)
    readonly property real dRestCW: dPill(dRestC, phCenter)
    readonly property real dRestTotal: dRestLW + (dRestLW > 0 ? sectionGap : 0) + dRestCW + (dRestRW > 0 ? sectionGap : 0) + dRestRW
    readonly property real dRestX: cx - dRestCW / 2 - (dRestLW > 0 ? sectionGap : 0) - dRestLW
    readonly property real dOpenL: dTotal(divL, n => dOpenW(n))
    readonly property real dOpenC: dTotal(divC, n => dOpenW(n))
    readonly property real dOpenR: dTotal(divR, n => dOpenW(n))
    readonly property real dOpenSide: Math.max(dOpenL, dOpenR)
    readonly property real dOpenLW: dPill(dOpenL > 0 ? dOpenSide : 0, phSide)
    readonly property real dOpenRW: dPill(dOpenR > 0 ? dOpenSide : 0, phSide)
    readonly property real dOpenCW: dPill(dOpenC, phCenter)
    readonly property real dOpenTotal: dOpenLW + (dOpenLW > 0 ? sectionGap : 0) + dOpenCW + (dOpenRW > 0 ? sectionGap : 0) + dOpenRW
    readonly property real dOpenX: cx - dOpenCW / 2 - (dOpenLW > 0 ? sectionGap : 0) - dOpenLW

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
    // Centro del vidrio y cuánto mide de cada lado del centro del monitor:
    // para medir que crece y se achica simétrico.
    readonly property real pillCenter: bar.x + bar.width / 2
    readonly property real pillLeftHalf: cx - bar.x
    readonly property real pillRightHalf: bar.x + bar.width - cx
    // La bandeja desplegada (para `maqueta bandeja` y `status`).
    property alias trayOpen: tray.open
    readonly property alias trayOpens: tray.opens
    // Un solo alto, en reposo y revelada, en todos los monitores: el del
    // reloj con su aire, y nunca menos que un control.
    readonly property real barH: Math.max(clockH.value + padV * 2, Theme.hitTarget)
    // El alto de la rayita (Barra.rayita) y su distancia al borde: centrada
    // en la franja entre el borde y las ventanas (sin reserva, empiezan a
    // gaps_out + border_size).
    readonly property real stripH: Theme.strip
    readonly property int stripY: Math.max(0, Math.round((HyprlandGaps.windowsAt(edge) - stripH) / 2))

    // Lo reservado sale de los destinos, no de los resortes.
    restExtent: Math.max(clock.implicitHeight + padVTarget * 2, Theme.hitTarget)
    openExtent: restExtent
    restZone: edgeRectAt(restX, restW, edgeGap + barH)
    openZone: edgeRectAt(openX - slack, openW + slack * 2, edgeGap + barH + slack)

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
    implicitHeight: Math.ceil(edgeGap + Math.max(barH + slack, barH * Theme.osdScale, launcherPanel.maxHeight, powerPanel.maxHeight, barH + picker.gap + picker.maxHeight, barH + Theme.space.sm + calendar.implicitHeight, barH + Theme.space.sm + notifPanel.maxHeight, barH + Theme.muteDropReach) + Theme.shadowMargin)

    Surface {
        id: bar

        // La pastilla o el panel (centrados), y de ahí a lo replegado. Con
        // el aviso de volumen la pastilla y lo replegado crecen (`grow`)
        // desde su centro, con el borde de arriba quieto; los paneles no.
        readonly property real openW: root.lerp(root.lerp(root.pillW * root.grow, root.launcherW, root.lProgress), root.powerW, root.pProgress)
        readonly property real pillX: root.cx - root.pillW * root.grow / 2
        readonly property real openX: root.lerp(root.lerp(pillX, root.cx - root.launcherW / 2, root.lProgress), root.cx - root.powerW / 2, root.pProgress)
        readonly property real openH: root.lerp(root.lerp(root.barH * root.grow, launcherPanel.implicitHeight, root.lProgress), powerPanel.implicitHeight, root.pProgress)
        // El alto sin el aviso: lo que va adentro se centra en esto, así el
        // crecimiento no lo mueve.
        readonly property real baseH: root.px(root.lerp(root.lerp(root.lerp(root.barH, launcherPanel.implicitHeight, root.lProgress), powerPanel.implicitHeight, root.pProgress), root.collapsedH, root.cProgress))
        width: root.lerp(openW, root.collapsedW * root.grow, root.cProgress)
        height: root.px(root.lerp(openH, root.collapsedH * root.grow, root.cProgress))
        x: root.px(root.lerp(openX, root.collapsedX - root.collapsedW * (root.grow - 1) / 2, root.cProgress))
        y: root.px(root.lerp(root.fromEdge(edgeGapSpring.value, openH), root.collapsedY, root.cProgress))
        // Pastilla: redonda. Paneles: el radio grande.
        radius: root.lerp(height / 2, Theme.radius.xl, root.panelFade)
        // La compacta y la rayita son el mismo vidrio fino de la pastilla
        // (Ferox, 2026-10-07: la rayita sólida, negra con borde blanco, no).
        // En modo gamer, el sólido (también el launcher y el apagado, que
        // son este vidrio).
        material: root.mix(root.mix(root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress), Theme.material.thick, root.panelFade), Theme.gamerSurface, root.gamerOn)
        // Que se ubique de un vistazo, sobre cualquier fondo: contorno suave
        // del tono contrario y un brillo arriba. El aviso de volumen y la
        // rayita son este mismo vidrio: llevan lo mismo.
        outline: root.mix(Theme.outline, Theme.gamerOutline, root.gamerOn)
        sheen: Theme.alpha(Theme.sheen, Theme.sheen.a * (1 - root.gamerOn))
        // El sólido del modo gamer no lleva sombra: se apaga con el cambio
        // y al final deja de dibujarse su margen.
        shadowStrength: 1 - root.gamerOn
        elevated: root.gamerOn < 1
        // Replegada a "nada": la rayita se apaga (sigue ahí para el input).
        opacity: 1 - root.cFade * ghostMix.value
        visible: opacity > 0
    }
    // Las pastillas de los costados (solo la dividida): el mismo vidrio que el
    // centro, que se apagan con el launcher, el apagado, el aviso de volumen
    // (lo toma el centro) y la rayita.
    Repeater {
        model: root.dividida ? [0, 1] : []

        Surface {
            required property int modelData

            x: root.px(modelData === 0 ? root.dLX : root.dRX)
            y: bar.y
            width: modelData === 0 ? root.dLW : root.dRW
            height: bar.baseH
            radius: height / 2
            material: root.mix(root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress), Theme.gamerSurface, root.gamerOn)
            outline: root.mix(Theme.outline, Theme.gamerOutline, root.gamerOn)
            sheen: Theme.alpha(Theme.sheen, Theme.sheen.a * (1 - root.gamerOn))
            shadowStrength: 1 - root.gamerOn
            elevated: root.gamerOn < 1
            opacity: root.restFade * (1 - root.cFade) * root.osdOut
            visible: opacity > 0 && width > 1
        }
    }
    // La gota cuelga del borde de abajo de la pastilla (y la sigue: crece con
    // el aviso, se repliega), en esta ventana para recibir su blur.
    Gota {
        visible: progress > 0.001
        x: Math.round(bar.x + (bar.width - width) / 2)
        y: Math.round(bar.y + bar.height)
        width: Theme.muteDropWidth + Theme.muteDropFillet * 2 + 2
        height: Theme.muteDropReach
        opacity: bar.opacity
        progress: dropSpring.value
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

        // Dividida: las tres pastillas (todo el ancho que ocupan).
        x: root.dividida ? root.dLX : bar.x
        y: bar.y
        width: root.dividida ? root.dRX + root.dRW - root.dLX : bar.width
        height: bar.height
        clip: true
        opacity: root.contentFade
        enabled: root.revealed

        // Cada control en su lugar del orden, con el borde de adentro (el
        // del lado de la hora) quieto: el vidrio, al crecer hacia afuera,
        // lo descubre.
        VolumeControl {
            id: volume

            visible: root.volumeOn && !root.dividida
            x: Math.round(root.pieceX("volumen", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            width: implicitWidth
            height: implicitHeight
            value: Services.Audio.volume
            max: Services.Audio.volumeMax
            muted: Services.Audio.muted
            highlight: root.osd * (1 - osdMic.value)
            onMoved: value => Services.Audio.setVolume(value)
            // Click derecho: el selector de salida.
            onSecondary: picker.toggle()
            onMute: Services.Audio.toggleMuted()
            // El slider se mueve con la pastilla: el popup lo sigue.
            onXChanged: picker.place()
        }
        // La tuerca: abre la Configuración (lo mismo que Super+I) en este monitor.
        IconButton {
            icon: "settings"
            objectName: "ajustes"
            visible: root.settingsOn
            x: Math.round(root.pieceX("ajustes", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            onClicked: Configuracion.toggle(root.screen.name)
        }
        // El menú de apagado se abre en esta misma pastilla.
        IconButton {
            icon: "power"
            objectName: "apagado"
            visible: root.powerButtonOn
            x: Math.round(root.pieceX("apagado", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            onClicked: Power.show(root.screen.name)
        }
        // La batería, igual que los controles.
        BatteryChip {
            id: battery

            visible: batW.value > 0
            open: root.revealed
            growLeft: root.dividida || root.leftPieces.indexOf("bateria") >= 0
            opacity: root.dividida ? Math.pow(Math.max(0, Math.min(1, root.dW("bateria") / Math.max(1, implicitWidth))), 2) : 1
            x: Math.round(root.pieceX("bateria", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            width: implicitWidth
            height: implicitHeight
        }
        // Los datos del modo gamer, igual que los controles.
        // Fijos en los secundarios, este mide (compacto) y los dibuja
        // `statsPin`.
        GamerStats {
            id: stats

            visible: statsW.value > 0 && !root.statsPinned
            part: root.dividida ? "izq" : "todo"
            compact: root.statsPinned
            padEnd: root.dividida ? root.statsGap : 0
            growLeft: root.dividida || root.statsLeft
            x: Math.round(root.pieceX("datos", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            width: implicitWidth
            height: implicitHeight
        }
        GamerStats {
            id: statsR

            visible: statsRW.value > 0 && !root.statsPinned
            part: "der"
            compact: root.statsPinned
            padStart: root.statsGap
            growLeft: false
            x: Math.round(root.pieceX("datosDer", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            width: implicitWidth
            height: implicitHeight
        }

        onXChanged: picker.place()
    }

    // Los datos fijos de los secundarios (compactos): fuera de `uncover`, que
    // los esconde en reposo; se ven siempre, como el botón de subtítulos.
    Loader {
        id: statsPin

        active: root.statsPinned
        x: root.px(root.pieceX("datos", width))
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: item ? item.implicitWidth : 0
        height: item ? item.implicitHeight : 0
        opacity: root.unit(statsW.value / Math.max(1, width)) * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        sourceComponent: GamerStats {
            compact: true
            part: "izq"
            padEnd: root.statsGap
            growLeft: true
        }
    }
    Loader {
        id: statsPinR

        active: root.statsPinned
        x: root.px(root.pieceX("datosDer", width))
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: item ? item.implicitWidth : 0
        height: item ? item.implicitHeight : 0
        opacity: root.unit(statsRW.value / Math.max(1, width)) * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        sourceComponent: GamerStats {
            compact: true
            part: "der"
            padStart: root.statsGap
            growLeft: false
        }
    }

    // El selector de salida, debajo del slider de volumen. Está siempre en
    // la escena (cerrado es opacidad 0): abrir es mover un resorte.
    OutputPicker {
        id: picker

        origin: root.dividida ? volChip : volume.sliderItem
        register: root.main
        solid: root.gamerOn
        onOpenChanged: {
            if (open) {
                calendar.open = false;
                climaPop.open = false;
                trayMenu.close();
                windowMenu.close();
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
        hidden: !Services.Ajustes.barPiece(root.profile, "bandeja")
        opacity: root.restFade * (1 - root.cFade) * root.osdOut
        enabled: !root.holding && !root.collapsed
        blocked: root.holding || root.collapsed
        x: root.px(root.pieceX("bandeja", width))
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
        onMenuRequested: cell => trayMenu.toggle(cell)
        onActivated: trayMenu.close()
        // Plegada, los íconos no están: su menú tampoco.
        onOpenChanged: {
            if (!open)
                trayMenu.close();
        }
    }
    // Se pliega en el mismo tick en que la pastilla se cierra (el linger
    // ya lo espera el reveal), no con un timer propio: un solo movimiento.
    onRevealedChanged: {
        if (!revealed)
            tray.open = false;
        else
            Services.Subtitulos.refresh(false);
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
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - tray.y - tray.height) + Theme.space.sm
        onOriginChanged: place()

        SwapText {
            text: tray.hintText
            font: Theme.type.label
        }
    }

    // El tiempo y el perfil de la batería de la notebook, en un cartelito
    // como el de la bandeja (Ferox 2026-11-15: nada apilado en la
    // pastilla). Sale después de Motion.lingerMs con el mouse encima del
    // chip; el click cambia el perfil y el cartelito lo cruza. Solo se ve.
    property bool nbTipReady: false
    Timer {
        id: nbTipDelay
        interval: Motion.scaled(Motion.lingerMs)
        onTriggered: root.nbTipReady = true
    }
    Connections {
        target: notebook
        function onHoveredChanged() {
            if (notebook.hovered) {
                nbTipDelay.restart();
            } else {
                nbTipDelay.stop();
                root.nbTipReady = false;
            }
        }
    }
    Popup {
        id: nbTip

        objectName: "notebook.cartel"
        origin: notebook
        open: root.nbTipReady && notebook.hovered && root.revealed && !root.picking
        edge: Qt.BottomEdge
        material: Theme.material.regular
        radius: Theme.radius.md
        padding: Theme.space.sm
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - notebook.y - notebook.height) + Theme.space.sm

        SwapText {
            text: Services.BateriaPropia.leyenda
            font: Theme.type.label
        }
    }

    // Los subtítulos en vivo (Alt+T): el CC, lleno con el acento mientras
    // están prendidos; el click corre el mismo script que la tecla. Se ve
    // siempre con los subtítulos prendidos (indicador de estado) y, apagados,
    // solo con la pastilla revelada. Fuera de `uncover`: en reposo también se dibuja.
    IconButton {
        id: subs

        readonly property real shown: Math.max(0, Math.min(1, root.animWidth("subtitulos") / Theme.hitTarget))

        icon: "subtitulos"
        objectName: "subtitulos"
        checked: Services.Subtitulos.on
        x: root.px(root.pieceX("subtitulos", root.animWidth("subtitulos")) + (root.animWidth("subtitulos") - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        scale: Motion.scaleAt(shown)
        opacity: shown * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        enabled: root.subsOn && shown > 0.5 && !root.holding && !root.collapsed
        onClicked: Services.Subtitulos.toggle()
    }

    // El cartelito del botón de subtítulos: el nombre y la tecla, con el
    // mouse quieto Motion.lingerMs encima (el mismo mecanismo que el del
    // chip de la notebook).
    property bool subsTipReady: false
    Timer {
        id: subsTipDelay
        interval: Motion.scaled(Motion.lingerMs)
        onTriggered: root.subsTipReady = true
    }
    Connections {
        target: subs
        function onHoveredChanged() {
            if (subs.hovered) {
                subsTipDelay.restart();
            } else {
                subsTipDelay.stop();
                root.subsTipReady = false;
            }
        }
    }
    Popup {
        id: subsTip

        objectName: "subtitulos.cartel"
        origin: subs
        open: root.subsTipReady && subs.hovered && subs.enabled && !root.picking
        edge: Qt.BottomEdge
        material: Theme.material.regular
        radius: Theme.radius.md
        padding: Theme.space.sm
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - subs.y - subs.height) + Theme.space.sm

        Text {
            text: I18n.tr("Live captions (Alt+T)")
            font: Theme.type.label
            color: Theme.text
            renderType: Theme.textRenderType
        }
    }

    // Los workspaces, contra el borde izquierdo de la pastilla. Si este lado
    // es el ancho, eso es pegados al reloj a `wsGap`; si no, el aire queda
    // entre ellos y el reloj.
    Workspaces {
        id: workspaces

        items: root.wsItems
        between: root.wsPer
        current: root.ws.active
        focused: root.wsOverride ? (root.wsOverride.focused ?? "") : Services.Workspaces.focused
        onPicked: id => {
            windowMenu.close();
            Services.Workspaces.goTo(id);
        }
        onWindowPicked: address => {
            windowMenu.close();
            Services.Workspaces.focusWindow(address);
        }
        onWindowMenuRequested: zone => windowMenu.toggle(zone, root.windowEntries(zone))
        // Siguen a la vista en la compacta, no en la rayita.
        opacity: root.restFade * (1 - root.cFade * (1 - root.compactOn)) * root.osdOut * wsShow.value
        enabled: root.wsOn && !root.holding && !(root.collapsed && root.rayitaHere)
        x: root.px(root.lerp(root.pieceX("workspaces", width), root.wsSide < 0 ? root.compactX + root.compactPadH : root.compactClockCx + compactClockW.value / 2 + root.wsGapAnim, root.cFade * root.compactOn))
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
    }

    // El reloj, en el centro de lo que tiene a cada lado.
    Clock {
        id: clock

        fake: root.fake
        countdown: Services.Temporizador.texto
        strong: root.gamer
        timeColor: root.mix(Theme.text, Theme.gamerText, root.gamerOn)
        dateColor: root.mix(Theme.textMuted, Theme.gamerText, root.gamerOn)
        opacity: root.restFade * (1 - root.cFade) * root.osdOut * (root.dividida ? root.fadeProgress : 1)
        width: implicitWidth
        height: implicitHeight
        x: root.dividida ? root.px(root.dX("reloj") + Theme.space.sm) : root.px(root.shownClockCx - clockW.value / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
    }
    // Click en el reloj: el calendario. Hover y press como cualquier
    // Pressable, sobre el reloj y con su aire.
    Pressable {
        id: clockBtn

        objectName: "reloj"
        x: clock.x - Theme.space.sm
        y: Math.round(bar.y + (bar.baseH - height) / 2)
        width: root.dividida ? root.dW("reloj") : clock.width + Theme.space.sm * 2
        height: Theme.hitTarget
        radius: height / 2
        padding: 0
        opacity: root.dividida ? root.restFade * (1 - root.cFade) * root.osdOut : clock.opacity
        enabled: opacity > 0 && !root.holding && !root.collapsed
        onClicked: calendar.toggle()
    }
    // Cuelga debajo de la pastilla (no del reloj: el aire de abajo de la
    // pastilla más `gap`).
    Calendar {
        id: calendar

        origin: root.dividida ? clockBtn : clock
        today: root.fake.clock.date
        register: root.main
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - clock.y - clock.height) + Theme.space.sm
        onOpenChanged: {
            if (open) {
                picker.open = false;
                climaPop.open = false;
                trayMenu.close();
                windowMenu.close();
                root.hideNotifs();
            }
        }
    }

    // El clima (solo la dividida): el ícono con el tono de lo de afuera y los
    // grados, a la derecha de la campanita; revelada suma el nombre del
    // tiempo. Click: el pronóstico por horas (ClimaPopup), que cuelga debajo
    // y se cierra como el calendario (click afuera, Esc).
    ClimaChip {
        id: climaChip

        datos: root.datos
        wide: root.fadeProgress
        popupOpen: climaPop.open
        objectName: "clima"
        x: root.px(root.dX("clima") + (root.dW("clima") - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
        scale: Motion.scaleAt(root.climaK)
        opacity: root.climaK * root.restFade * (1 - root.cFade) * root.osdOut
        visible: root.dividida && opacity > 0
        enabled: root.climaOn && !root.holding && !root.collapsed
        onClicked: climaPop.toggle()
    }
    ClimaPopup {
        id: climaPop

        origin: climaChip
        datos: root.datos
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - climaChip.y - climaChip.height) + Theme.space.sm
        onOpenChanged: {
            if (open) {
                picker.open = false;
                calendar.open = false;
                trayMenu.close();
                windowMenu.close();
                root.hideNotifs();
            }
        }
    }

    // El volumen compacto (solo la dividida, VolumenChip): el parlante y el
    // valor, siempre a la vista. Click: silencia; ruedita: de a 5; click
    // derecho: el selector de salida. El slider sale en un popup mientras el
    // mouse esté sobre el chip o el popup (`volOpen`, con la misma gracia
    // de Motion.lingerMs).
    property bool volOpen: false
    Timer {
        id: volTimer
        interval: Motion.lingerMs
        onTriggered: root.volOpen = false
    }
    VolumenChip {
        id: volChip

        readonly property real on: root.unit(volW.value / Theme.hitTarget)

        datos: root.datos
        objectName: "volumen"
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        x: root.px(root.dX("volumen") + (root.dW("volumen") - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
        scale: Motion.scaleAt(on)
        opacity: on * root.restFade * (1 - root.cFade) * root.osdOut
        visible: root.dividida && opacity > 0
        enabled: root.volumeOn && !root.holding && !root.collapsed
        onSecondaryClicked: picker.toggle()
        onOverChanged: {
            if (over) {
                volTimer.stop();
                root.volOpen = true;
            } else if (!volPop.over) {
                volTimer.restart();
            }
        }
    }
    VolumenPopup {
        id: volPop

        origin: volChip
        datos: root.datos
        solid: root.gamerOn
        open: root.volOpen && root.dividida && !root.picking && !root.holding && !root.collapsed
        gap: Math.round(bar.y + bar.baseH - volChip.y - volChip.height) + Theme.space.xs
        onOverChanged: {
            if (over) {
                volTimer.stop();
                root.volOpen = true;
            } else if (!volChip.over) {
                volTimer.restart();
            }
        }
    }
    hoverZoneOn: volPop.open
    hoverZone: Qt.rect(volPop.x, volPop.y, volPop.width, volPop.height)

    // Abre un popup de la pastilla por IPC (`barra abrir clima|volumen|
    // calendario|cerrar`), para probar y sacar capturas sin mouse.
    function abrirPopup(name: string) {
        climaPop.open = name === "clima";
        calendar.open = name === "calendario";
        volOpen = name === "volumen";
        if (name !== "volumen")
            volTimer.stop();
    }

    // La batería de la notebook, junto a la fecha (Ferox 2026-11-15): en
    // reposo y revelada, nunca en lo replegado. Centrada en su lugar
    // animado, crece desde ahí como la campanita. Click: el perfil de
    // energía.
    NotebookBattery {
        id: notebook

        readonly property real on: Math.max(0, Math.min(1, nbFade.value))

        objectName: "notebook"
        baseColor: clock.dateColor
        strong: root.gamer
        x: root.px(root.pieceX("notebook", nbW.value) + (nbW.value - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
        scale: Motion.scaleAt(on)
        opacity: on * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        enabled: root.notebookOn && !root.holding && !root.collapsed
    }
    // El modo cafeína (Ferox 2026-11-19): el botón de la taza (CafeinaChip).
    // Click: alterna con el último tiempo; click derecho: el siguiente tiempo.
    CafeinaChip {
        id: cafeina

        readonly property real on: Math.max(0, Math.min(1, cafFade.value))

        objectName: "cafeina"
        baseColor: clock.dateColor
        strong: root.gamer
        x: root.px(root.pieceX("cafeina", cafW.value) + (cafW.value - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
        scale: Motion.scaleAt(on)
        opacity: on * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        enabled: root.cafeinaOn && !root.holding && !root.collapsed
    }
    // El cartel del botón: el tiempo que queda y qué hace cada click.
    Popup {
        id: cafeinaTip

        objectName: "cafeina.cartel"
        origin: cafeina
        open: cafeina.hovered && cafeina.enabled && !root.picking
        edge: Qt.BottomEdge
        material: Theme.material.regular
        radius: Theme.radius.md
        padding: Theme.space.sm
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - cafeina.y - cafeina.height) + Theme.space.sm

        Text {
            text: Services.Cafeina.cartel()
            font: Theme.type.label
            color: Theme.text
            renderType: Theme.textRenderType
        }
    }
    // La campanita (pedido de Ferox 2026-10-07): a la derecha de la flechita
    // de la bandeja, contra el borde derecho de la pastilla (Ferox
    // 2026-10-08; revelada, los controles van después). Fantasma: sin nada
    // que decir no está (no ocupa lugar). Sale con no leídas (Notifs.unread,
    // la campana del acento), con no molestar (tachada; manual o automático,
    // Notifs.quiet: modo gamer, pantalla completa o grabando) o con el panel
    // abierto; con la pastilla revelada sale siempre, aunque el historial
    // esté vacío (Ferox 2026-10-08: el panel se abre igual y lo dice). Entra y sale con snappy, su lugar crece al mismo ritmo (como
    // el botón de la bandeja), y el acento y la tacha se cruzan. Se apaga
    // con lo demás de la pastilla. Click: el panel (NotifPanel), en este
    // monitor.
    readonly property int bellSlot: Theme.hitTarget
    readonly property bool bellOn: Services.Ajustes.barPiece(profile, "campanita")
    readonly property bool bellPinned: bellOn && (Notifs.unread > 0 || Notifs.quiet || notifsOn)
    readonly property bool bellShown: bellPinned || (bellOn && revealed)
    Spring {
        id: bellW
        objectName: "campanita"
        token: root.bellShown ? Motion.snappy : Motion.snappyExit
        to: root.bellShown ? root.bellSlot + root.bellCountW : 0
    }
    // El número de no leídas, al lado de la campanita (Ferox 2026-11-15: en
    // la misma fila, nada apilado). Reserva el ancho de sus dígitos
    // (tabulares): cambia solo al pasar de 9 a 10.
    TextMetrics {
        id: bellCountM
        font: Theme.type.labelStrong
        text: "0".repeat(String(Math.max(1, Notifs.unread)).length)
    }
    readonly property real bellCountW: Notifs.unread > 0 ? Math.ceil(bellCountM.advanceWidth) + Theme.space.xs : 0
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
        to: Notifs.quiet ? 1 : 0
        fade: true
    }
    Pressable {
        id: bell

        readonly property real on: Math.max(0, Math.min(1, bellFade.value))
        readonly property real unread: Math.max(0, Math.min(1, bellUnread.value))
        readonly property real off: Math.max(0, Math.min(1, bellDnd.value))

        objectName: "campanita"
        // Lo que dejó el último no leído, mientras se apaga.
        property int lastCount: Math.max(1, Notifs.unread)
        Connections {
            target: Notifs
            function onUnreadChanged() {
                if (Notifs.unread > 0)
                    bell.lastCount = Notifs.unread;
            }
        }

        // Centrada en su lugar animado: crece desde ahí.
        x: root.px(root.pieceX("campanita", bellW.value) + (bellW.value - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: Math.max(root.bellSlot, bellW.value)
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
            x: Math.round((root.bellSlot - width) / 2)
            anchors.verticalCenter: parent.verticalCenter
            name: "bell"
            opacity: (1 - bell.off) * (1 - bell.unread)
        }
        Icon {
            x: Math.round((root.bellSlot - width) / 2)
            anchors.verticalCenter: parent.verticalCenter
            name: "bell"
            color: Theme.accent
            opacity: (1 - bell.off) * bell.unread
        }
        Icon {
            x: Math.round((root.bellSlot - width) / 2)
            anchors.verticalCenter: parent.verticalCenter
            name: "bellOff"
            opacity: bell.off * (1 - bell.unread)
        }
        Icon {
            x: Math.round((root.bellSlot - width) / 2)
            anchors.verticalCenter: parent.verticalCenter
            name: "bellOff"
            color: Theme.accent
            opacity: bell.off * bell.unread
        }
        SwapText {
            x: root.bellSlot - Theme.space.xs
            anchors.verticalCenter: parent.verticalCenter
            width: implicitWidth
            height: implicitHeight
            text: String(bell.lastCount)
            font: Theme.type.labelStrong
            color: Theme.accent
            opacity: bell.unread
            visible: opacity > 0
        }
    }
    // Cuelga debajo de la pastilla, como el calendario.
    NotifPanel {
        id: notifPanel

        origin: bell
        open: root.notifsOn
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - bell.y - bell.height) + Theme.space.sm
    }
    // El reloj de la pastilla compacta (hora y fecha corta), en el mismo
    // lugar: con el repliegue los dos se cruzan.
    Clock {
        id: compactClock

        fake: root.fake
        countdown: Services.Temporizador.texto
        strong: root.gamer
        timeColor: clock.timeColor
        dateColor: clock.dateColor
        compact: true
        opacity: root.dividida ? root.restFade * (1 - root.cFade) * root.osdOut * (1 - Math.max(0, Math.min(1, root.fadeProgress))) : root.compactFade * root.osdOut
        visible: opacity > 0
        width: implicitWidth
        height: implicitHeight
        x: root.dividida ? root.px(root.dX("reloj") + Theme.space.sm) : root.px(root.shownClockCx - compactClockW.value / 2)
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
        // Dividida: en su lugar de la pastilla de la izquierda; replegada, en la tapa de la rayita.
        x: root.px(root.dividida ? root.lerp(root.dX("rec") + (root.dW("rec") - size) / 2, bar.x + Math.min(leftPad, bar.baseH) / 2 - size / 2, root.cFade) : bar.x + Math.min(leftPad, bar.baseH) / 2 - size / 2)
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

    // El menú de la bandeja, encima de todo: cuelga del ícono, debajo de la
    // pastilla, con los submenús al costado. Siempre en la escena (cerrado
    // es opacidad 0).
    TrayMenu {
        id: trayMenu

        anchors.fill: parent
        under: Math.round(bar.y + bar.baseH) + Theme.space.sm
        tracking: root.animating
        spammable: root.main
        tray: tray
        solid: root.gamerOn
    }

    // El menú de una ventana ("Finalizar tarea"), igual: cuelga del ícono
    // del workspace, debajo de la pastilla.
    WindowMenu {
        id: windowMenu

        anchors.fill: parent
        under: Math.round(bar.y + bar.baseH) + Theme.space.sm
        tracking: root.animating
        spammable: root.main
        solid: root.gamerOn
        spamSource: () => {
            const zone = workspaces.firstMenuZone();
            return zone ? { anchor: zone, entries: root.windowEntries(zone) } : null;
        }
        onKillRequested: address => Services.Ventanas.finalizar(address)
    }
}
