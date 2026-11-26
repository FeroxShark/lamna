pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.motion
import qs.services as Services

// Cómo convive la pastilla con las ventanas (pedido de Ferox, 2026-10-06).
// Cada perfil (el principal y los laterales, Ferox 2026-10-09) tiene su modo
// y su repliegue en la Configuración (Barra; Services.Ajustes), y en vivo:
//
//     ./run.sh ipc call barra modo flotante   sin zona exclusiva: las ventanas
//                                             suben hasta arriba y la pastilla
//                                             se repliega cuando una la cruza
//     ./run.sh ipc call barra modo reservada  siempre a la vista, reserva su
//                                             franja con la mitad de gaps_out
//                                             arriba y abajo (los laterales,
//                                             por defecto)
//     ./run.sh ipc call barra modo muesca     pegada arriba a 1 px, con menos
//                                             aire, y reserva su alto + 1 px
//     ./run.sh ipc call barra repliegue rayita     flotante: cubierta, queda
//                                             la rayita (por defecto)
//     ./run.sh ipc call barra repliegue compacta   flotante: cubierta, queda
//                                             la pastilla compacta
//     ./run.sh ipc call barra repliegue nada  flotante: cubierta, no queda
//                                             nada (la zona de la rayita
//                                             la sigue revelando)
//     ./run.sh ipc call barra perfil laterales modo flotante   lo mismo para
//                                             otro perfil (modo, repliegue o
//                                             reiniciar)
//     ./run.sh ipc call barra perfil laterales copiar principal   piezas y
//                                             orden del principal (la forma
//                                             queda)
//     ./run.sh ipc call barra pieza laterales bandeja false   una pieza de
//                                             un perfil
//     ./run.sh ipc call barra mover principal bandeja -1      la corre un
//                                             lugar (la hora no se mueve)
//     ./run.sh ipc call barra principal DP-1  el monitor principal ("-" =
//                                             el de SHELL_MAIN_OUTPUT)
//     ./run.sh ipc call barra cubierta si     fuerza "una ventana la cruza" (o
//                                             no, o auto): para probar el
//                                             repliegue y la rayita sin mover
//                                             ventanas
//     ./run.sh ipc call barra volumen         muestra el aviso de volumen como
//                                             si el volumen hubiera cambiado
//     ./run.sh ipc call barra mic             el aviso de micrófono, sin tocar
//                                             el mute
//     ./run.sh ipc call barra asomar true     como Super apretada (y false:
//                                             soltada): las barras se asoman
//     ./run.sh ipc call barra status          el modo actual y el estado
//
// `modo` y `repliegue` sin perfil son los del principal. Por defecto, el
// principal flotante con la rayita y los laterales reservando (Ferox,
// 2026-10-07). El estado (`covered`, `collapsed`...) lo escribe la pastilla
// del principal (MaquetaA con main: true) para `status`.
//
// En flotante, lo que queda cuando una ventana cruza la pastilla es el
// repliegue (decidido 2026-10-07): `rayita` (por defecto), el mismo
// vidrio de la pastilla hecho una línea, con su contorno suave, centrada
// entre el borde y las ventanas; `compacta`, una pastilla chica del mismo
// vidrio con los workspaces, la hora y la fecha corta ("05:08  mié 7"); o
// `nada` (2026-10-09): la rayita que se apaga. SHELL_BARRA y
// SHELL_BARRA_REPLIEGUE son el valor de siempre del principal.
Singleton {
    id: root

    // El modo y el repliegue del principal viven en la Configuración
    // (Services.Ajustes, perfil "principal"; SHELL_BARRA y
    // SHELL_BARRA_REPLIEGUE son el valor de siempre): `set` y
    // `setCollapse` los escriben ahí. Los laterales tienen los suyos.
    readonly property var modes: Services.Settings.barModes
    readonly property string mode: Services.Settings.barMode("main")
    readonly property bool flotante: mode === "floating"
    readonly property bool muesca: mode === "notch"

    readonly property var collapseModes: Services.Settings.barCollapses
    readonly property string collapseMode: Services.Settings.barCollapse("main")
    readonly property bool compacta: collapseMode === "compact"
    readonly property bool line: collapseMode === "line"

    // La forma de la pastilla (Ferox 2026-11-19, variante A de la pastilla
    // dividida): tres pastillas con aire entre ellas (izquierda: baterías y
    // workspaces; centro: hora, campana y clima; derecha: volumen, subtítulos,
    // cafeína, ajustes y apagado) o la pastilla única de siempre. Por defecto
    // la dividida; SHELL_PASTILLA=unica o `ipc call barra forma unica` vuelven
    // a la anterior. Datos de mentira fijos para sacar capturas:
    // SHELL_PASTILLA_DEMO=1 (nunca en el shell real).
    readonly property list<string> shapes: ["dividida", "unica"]
    // lang-check: legacy-start
    readonly property string _pillEnv: Quickshell.env("SHELL_PILL") || Quickshell.env("SHELL_PASTILLA") || ""
    readonly property string _pillInit: ({ split: "dividida", single: "unica" })[_pillEnv] ?? _pillEnv
    // lang-check: legacy-end
    property string shape: shapes.indexOf(_pillInit) >= 0 ? _pillInit : "dividida"
    readonly property bool split: shape === "dividida"
    readonly property string _pillDemoEnv: Quickshell.env("SHELL_PILL_DEMO") || Quickshell.env("SHELL_PASTILLA_DEMO") || "" // lang-check: no
    property bool demo: _pillDemoEnv === "1"

    // Flotante: alguna ventana del workspace activo cruza la pastilla.
    property bool covered: false
    // Flotante: la pastilla está (o va) replegada (compacta o rayita).
    property bool collapsed: false
    // 0 = pastilla, 1 = replegada.
    property real collapse: 0
    // El mouse está sobre la pastilla o se fue hace menos de Motion.lingerMs.
    property bool linger: false
    // Lo que la ventana reserva ahora (0 en flotante).
    property int exclusive: 0
    // La pastilla en reposo, en coordenadas del monitor.
    property rect pill
    // { monitor: y }: dónde termina el vidrio de la pastilla en reposo de cada
    // monitor, desde el borde de arriba, o -1 si no hay. La publica MaquetaA;
    // de ahí se despegan las notificaciones (notifs/NotifsWindow). Un solo
    // objeto que se rehace entero, así un binding sobre `restBottomOf` se
    // entera.
    property var restBottoms: ({})
    function setRestBottom(name: string, y: real) {
        if ((restBottoms[name] ?? -1) === y)
            return;
        const next = Object.assign({}, restBottoms);
        next[name] = y;
        restBottoms = next;
    }
    function restBottomOf(name: string): real {
        return restBottoms[name] ?? -1;
    }
    // La pastilla compacta (el destino del repliegue `compacta`), en
    // coordenadas del monitor.
    property rect compact
    // Veces que se replegó.
    property int collapses: 0
    // Forzar `covered` por IPC: -1 = lo real (Services.Clients), 0 = no,
    // 1 = sí.
    property int coveredOverride: -1
    // Flotante: la rayita, descripta por StripTone (color, luminancia
    // medida, muestras). Vacío desde que la rayita es vidrio (2026-10-07):
    // StripTone queda sin usar.
    property string strip: ""

    // El aviso de volumen (pedido de Ferox 2026-10-07): cada cambio del
    // volumen o el mute de la salida por defecto (Services.Audio.adjusted)
    // lo muestra en las pastillas de los tres monitores a la vez, en el
    // lugar que ya tienen (ver VolumeOsd y MaquetaA), hasta
    // Motion.osdHoldMs después del último cambio.
    // También lo usa el aviso de micrófono (`micShown`): es el mismo aviso,
    // con otro contenido.
    property bool volumeShown: false
    // El aviso muestra el mute del micrófono en vez del volumen (pedido de
    // Ferox 2026-10-07, Services.Audio.micAdjusted): el último que cambió
    // manda.
    property bool micShown: false
    // Veces que apareció (una racha de cambios cuenta una).
    property int volumeShows: 0

    // El vistazo de la pastilla del principal (MaquetaA.glancing, lo
    // escribe ella): con la rayita, cambiar de workspace, recibir el foco
    // del monitor o el aviso de volumen la sacan del repliegue un rato.
    property bool glancing: false
    // Veces que salió por workspace o foco (el aviso de volumen no cuenta).
    property int glances: 0

    function showVolume() {
        micShown = false;
        _show();
    }
    function showMic() {
        micShown = true;
        _show();
    }
    function _show() {
        if (!volumeShown)
            volumeShows += 1;
        volumeShown = true;
        volumeHold.restart();
    }
    Timer {
        id: volumeHold
        interval: Motion.osdHoldMs
        onTriggered: root.volumeShown = false
    }
    Connections {
        target: Services.Audio

        // Con el aviso apagado en la Configuración (Ajustes.volumeOsd), el
        // cambio no lo saca; el IPC (`barra volumen`) sí, para probar.
        function onAdjusted() {
            if (Services.Settings.volumeOsd)
                root.showVolume();
        }
        function onMicAdjusted() {
            if (Services.Settings.volumeOsd)
                root.showMic();
        }
    }

    // Super apretada = las barras se asoman (decidido 2026-10-07): en los
    // tres monitores la pastilla queda exactamente como con el mouse encima
    // (el mismo `revealed` del hover, MaquetaWindow.peeked; Ferox,
    // 2026-10-07), saliendo de la rayita si hacía falta; al soltar vuelve. Sin
    // espera (Ferox, 2026-10-07): asoma apenas se aprieta; el toque de Super
    // (F19, el launcher) puede hacer un destello de la pastilla, y está bien.
    // Llega por el atajo global `shell:asomar` (abajo) o por IPC (`barra
    // asomar`).
    //
    // El atajo global y no dos `exec_cmd` (press y release): cada uno sería
    // un proceso `qs ipc` aparte y en un toque rápido el del release puede
    // llegar antes que el del press y dejarlas asomadas. El global viaja
    // por Wayland, en orden, y Hyprland manda el release aunque en el medio
    // se haya usado Super+tecla (un global no se "sombrea").
    //
    // Se puede apagar en la Configuración (Barra, "Mantener Super despliega
    // la pastilla"; Services.Ajustes.superPeek, Ferox 2026-10-09): apagado,
    // Super sigue llegando (peekHeld) pero no asoma nada.
    property bool peekHeld: false
    readonly property bool peeking: peekHeld && Services.Settings.superPeek
    // Veces que se asomaron.
    property int peeks: 0

    function peek(on: bool) {
        if (on && !peekHeld && Services.Settings.superPeek)
            peeks += 1;
        peekHeld = on;
    }
    // Un appid:nombre solo lo puede registrar un cliente (el segundo es un
    // error de protocolo): la instancia de prueba va con SHELL_ATAJOS=0.
    readonly property string _globalShortcutsEnv: Quickshell.env("SHELL_GLOBAL_SHORTCUTS") || Quickshell.env("SHELL_ATAJOS") || "" // lang-check: no
    LazyLoader {
        active: root._globalShortcutsEnv !== "0"

        GlobalShortcut {
            appid: "shell"
            name: "asomar"
            description: "Holding Super unfolds the bars" // i18n: no
            onPressed: root.peek(true)
            onReleased: root.peek(false)
        }
    }

    function cover(name: string): bool {
        const v = { auto: -1, no: 0, si: 1, "sí": 1 }[name]; // i18n: no
        if (v === undefined)
            return false;
        coveredOverride = v;
        return true;
    }

    function set(name: string): bool {
        name = Services.Settings.normBarMode(name);
        return modes.indexOf(name) >= 0 && Services.Settings.setBarMode("main", name);
    }

    function setCollapse(name: string): bool {
        name = Services.Settings.normBarCollapse(name);
        return collapseModes.indexOf(name) >= 0 && Services.Settings.setBarCollapse("main", name);
    }

    function describe(): string {
        return `forma=${shape} modo=${mode} repliegue=${collapseMode} laterales=${Services.Settings.barMode("side")}/${Services.Settings.barCollapse("side")} cubierta=${covered} replegada=${collapsed} replegado=${collapse.toFixed(3)} repliegues=${collapses} mouse=${linger} reservado=${exclusive} pastilla=${pill.x},${pill.y} ${pill.width}x${pill.height} compacta=${compact.x},${compact.y} ${compact.width}x${compact.height} cubiertaForzada=${coveredOverride < 0 ? "auto" : coveredOverride > 0 ? "si" : "no"} aviso=${volumeShown} mic=${micShown} avisos=${volumeShows} vistazo=${glancing} vistazos=${glances} asomada=${peeking} super=${peekHeld} asomos=${peeks} ${strip}`;
    }
}
