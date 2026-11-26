import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import qs.services as Services
import qs.launcher

// Las tres maquetas del elemento siempre visible (CLAUDE.md §6, Fase 3), para
// que Ferox elija. Solo existen si el shell arranca con SHELL_MAQUETA o si se
// elige una por IPC; de ahí en más las tres quedan cargadas y cambiar es
// instantáneo.
//
//     SHELL_MAQUETA=a ./run.sh               arranca con la A
//     ./run.sh ipc call maqueta set b        cambia en vivo (a, b, c u off)
//     ./run.sh ipc call maqueta hover        la deja revelada sin mouse (o la suelta)
//     ./run.sh ipc call maqueta spam 10 3    10 cambios de reveal por segundo, 3 s
//     ./run.sh ipc call maqueta wsspam 10 3  10 cambios de workspace (de mentira) por segundo, 3 s
//     ./run.sh ipc call maqueta bandeja      despliega o repliega la bandeja de la A
//     ./run.sh ipc call maqueta bandejaspam 10 3  10 despliegues/repliegues por segundo, 3 s
//     ./run.sh ipc call maqueta reserve      reserva la franja sí / no
//     ./run.sh ipc call maqueta status
//     ./run.sh ipc call barra modo flotante  cómo conviven las pastillas con las
//                                            ventanas (ver Barra.qml)
//     ./run.sh ipc call barra repliegue compacta  a qué se repliega la pastilla cubierta
//                                            (compacta o rayita)
//     ./run.sh ipc call barra volumen        el aviso de volumen, sin tocar el volumen
//     ./run.sh ipc call barra mic            el aviso de micrófono, sin tocar el mute
//     ./run.sh ipc call barra status
//     ./run.sh ipc call gamer modo on        la pastilla del modo gamer sin tocar Hyprland
//                                            (on, off o auto = lo que diga hypr-perf-mode)
//     ./run.sh ipc call gamer revisar        vuelve a detectar ya, sin esperar
//     ./run.sh ipc call gamer status
//     ./run.sh ipc call audio toggle         el selector de salida de audio (OutputPicker)
//                                            en la pastilla de la A del monitor enfocado
//     ./run.sh ipc call audio elegir NOMBRE  hace a esa salida la de defecto (services/Audio)
//     ./run.sh ipc call audio status
//
// `status` trae el salto más grande de progreso entre dos frames desde el
// último hover o spam (una interrupción con salto se vería ahí), `hovers`:
// cuántas veces el mouse real entró en la zona de la variante, y las
// medidas: alto en reposo y revelada, hueco con el borde, hueco con las
// ventanas y lo que reserva (sin los gaps_out de Hyprland), `laterales`
// (con la A: la pastilla de cada uno de los otros monitores, la misma que
// la del principal) y los workspaces reales del monitor principal. Los frames perdidos se leen con
// `debug stats`.
Scope {
    id: root

    required property ShellScreen screen

    readonly property list<string> names: ["a", "b", "c"]
    // "" = ninguna a la vista.
    readonly property string _variantEnv: Quickshell.env("SHELL_BAR_VARIANT") || Quickshell.env("SHELL_MAQUETA") || "" // lang-check: no
    property string variant: names.indexOf(_variantEnv) >= 0 ? _variantEnv : ""
    property bool pinned: false
    readonly property string _reserveEnv: Quickshell.env("SHELL_BAR_RESERVE") || Quickshell.env("SHELL_MAQUETA_RESERVE") || "" // lang-check: no
    property bool reserve: _reserveEnv !== "0"
    // Una vez cargadas, quedan cargadas.
    property bool loaded: variant !== ""

    readonly property BarWindow current: loader.item?.byName(variant) ?? null

    property int spamLeft: 0
    property int wsSpamLeft: 0
    property int traySpamLeft: 0
    // Workspaces de mentira para la A del monitor principal mientras corre
    // `wsspam`; null = los reales.
    property var wsOverride: null
    // Con SHELL_PASTILLA_DEMO=1 (solo capturas): workspaces de mentira fijos.
    readonly property var wsDemo: ({
            ids: [1, 2, 3, 4],
            active: 1,
            focused: "0x1",
            shown: [
                { id: 1, windows: [{ class: "firefox", address: "0x1" }, { class: "kitty", address: "0x2" }] },
                { id: 2, windows: [{ class: "steam", address: "0x3" }] },
                { id: 3, windows: [] },
                { id: 4, windows: [{ class: "spotify", address: "0x4" }] }
            ]
        })
    property real maxStep: 0
    property real lastProgress: 0
    // Desvío máximo del centro del vidrio respecto del centro del monitor
    // mientras algo se movía (ver describeA).
    property real pillDrift: 0

    function describe(): string {
        if (!current)
            return `maqueta=off reserva=${reserve}`;
        return `maqueta=${variant} revelada=${current.revealed} fija=${pinned} progreso=${current.progress.toFixed(3)} animando=${current.animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} wsspam=${wsSpamLeft} bandejaspam=${traySpamLeft} hovers=${current.hovers} reserva=${reserve} altoReposo=${current.restExtent.toFixed(1)} altoAbierta=${current.openExtent.toFixed(1)} huecoBorde=${current.edgeGap} huecoVentanas=${current.windowGap} reservado=${current.exclusiveZone} ${variant === "a" ? loader.item.describeA() : ""} laterales=${variant === "a" ? loader.item.describeLaterales() : "-"} ws=${JSON.stringify(Services.Workspaces.of(screen.name).shown.map(s => `${s.id}:${s.windows.length}`))} activo=${Services.Workspaces.of(screen.name).active} enfocada=${Services.Workspaces.focused || "-"} vacios=${JSON.stringify(Services.Workspaces.of(screen.name).spare)} bandeja=${JSON.stringify(SystemTray.items.values.map(t => t.id))} recargas=${HyprlandGaps.reloads}`;
    }

    // El calendario: el abierto, o el del principal.
    function describeCalendar(): string {
        return root.loaded ? loader.item.calendar().describe() : "calendario=sin cargar";
    }
    // El selector de salida: el abierto, o el del monitor enfocado.
    function describeAudio(): string {
        const picker = root.loaded ? loader.item.picker().describe() : "selector=sin cargar";
        return `${picker} ${Services.Audio.describe()}`;
    }
    // El modo de la pastilla y las ventanas que la cruzan (en el principal).
    function describeBarra(): string {
        return `${Bar.describe()} ventanas=${Services.Clients.describe(screen.name)}`;
    }

    onVariantChanged: {
        if (variant !== "")
            loaded = true;
        lastProgress = current?.progress ?? 0;
    }

    IpcHandler {
        target: "maqueta"

        function set(name: string): string {
            if (name === "off")
                root.variant = "";
            else if (root.names.indexOf(name) >= 0)
                root.variant = name;
            else
                return "uso: set <a|b|c|off>";
            return root.describe();
        }
        function hover(): string {
            root.maxStep = 0;
            root.pillDrift = 0;
            root.pinned = !root.pinned;
            return root.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            root.maxStep = 0;
            root.pillDrift = 0;
            root.spamLeft = Math.round(perSecond * seconds);
            spammer.interval = Math.round(1000 / perSecond);
            spammer.restart();
            return root.describe();
        }
        // Cambia los workspaces de la A del monitor principal N veces por
        // segundo durante S segundos sin tocar Hyprland: el activo viaja
        // entre tres, un cuarto aparece y desaparece, y las ventanas de cada
        // uno cambian (de 0 a 5, con clases reales para que haya íconos y un
        // "+1"). Para medir frames perdidos con `debug stats` sin cambiarle
        // el workspace a nadie.
        function wsspam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: wsspam <cambios por segundo> <segundos>";
            root.wsSpamLeft = Math.round(perSecond * seconds);
            wsSpammer.interval = Math.round(1000 / perSecond);
            wsSpammer.restart();
            wsSpammer.triggered();
            return root.describe();
        }
        function reserve(): string {
            root.reserve = !root.reserve;
            return root.describe();
        }
        // Despliega o repliega la bandeja de la A del principal.
        function bandeja(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            root.pillDrift = 0;
            loader.item.toggleTray();
            return root.describe();
        }
        // Despliega y repliega la bandeja N veces por segundo durante S
        // segundos, desde adentro (sin un proceso de IPC por cambio).
        function bandejaspam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: bandejaspam <cambios por segundo> <segundos>";
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            root.pillDrift = 0;
            root.maxStep = 0;
            root.traySpamLeft = Math.round(perSecond * seconds);
            traySpammer.interval = Math.round(1000 / perSecond);
            traySpammer.restart();
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
    }

    // El selector de salida de audio y el audio real (services/Audio).
    //
    //     audio toggle | open | close   el popup, en la pastilla de la A del monitor
    //                                   enfocado (abierto en otro, lo cierra ahí)
    //     audio editar                  entra o sale del modo edición
    //     audio otras                   muestra o esconde las no fijadas
    //     audio elegir NOMBRE           salida por defecto (node.name de pactl)
    //     audio fijar NOMBRE            fija o suelta esa salida (persiste)
    //     audio ocultar NOMBRE          oculta o muestra esa salida (persiste)
    //     audio volumen 0.5 | subir | bajar   el volumen real de la salida por defecto
    //     audio mute                    silencia o devuelve la salida por defecto (el parlante)
    //     audio spam 10 3               10 aperturas/cierres por segundo, 3 s
    //     audio status
    IpcHandler {
        target: "audio"

        function toggle(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            const p = loader.item.picker();
            if (p.open)
                p.open = false;
            else
                loader.item.focusedPicker().open = true;
            return root.describeAudio();
        }
        function open(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.closePickers();
            loader.item.focusedPicker().open = true;
            return root.describeAudio();
        }
        function close(): string {
            if (root.loaded)
                loader.item.closePickers();
            return root.describeAudio();
        }
        function editar(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.picker().editing = !loader.item.picker().editing;
            return root.describeAudio();
        }
        function otras(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.picker().showOthers = !loader.item.picker().showOthers;
            return root.describeAudio();
        }
        function elegir(name: string): string {
            if (!Services.Audio.setDefault(name))
                return `unchanged: ${name || "unnamed"} (already default or empty)`; // i18n: no
            return root.describeAudio();
        }
        function fijar(name: string): string {
            if (!name)
                return "uso: fijar <node.name>";
            Services.Audio.togglePinned(name);
            return root.describeAudio();
        }
        function ocultar(name: string): string {
            if (!name)
                return "uso: ocultar <node.name>";
            Services.Audio.toggleHidden(name);
            return root.describeAudio();
        }
        function volumen(value: real): string {
            Services.Audio.setVolume(value);
            return root.describeAudio();
        }
        function subir(): string {
            Services.Audio.nudgeVolume(1);
            return root.describeAudio();
        }
        function mute(): string {
            Services.Audio.toggleMuted();
            return root.describeAudio();
        }
        function bajar(): string {
            Services.Audio.nudgeVolume(-1);
            return root.describeAudio();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.picker().spamTest(perSecond, seconds);
            return root.describeAudio();
        }
        function status(): string {
            return root.describeAudio();
        }
    }

    // El calendario que nace del reloj (Calendar).
    //
    //     calendario toggle | open | close   en la pastilla de la A del monitor enfocado
    //     calendario siguiente | anterior    cambia de mes (el abierto)
    //     calendario hoy                     vuelve al mes de hoy
    //     calendario spam 10 3               10 aperturas/cierres por segundo, 3 s
    //     calendario status
    IpcHandler {
        target: "calendario"

        function toggle(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            const c = loader.item.calendar();
            if (c.open)
                c.open = false;
            else
                loader.item.focusedCalendar().open = true;
            return root.describeCalendar();
        }
        function open(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.closeCalendars();
            loader.item.focusedCalendar().open = true;
            return root.describeCalendar();
        }
        function close(): string {
            if (root.loaded)
                loader.item.closeCalendars();
            return root.describeCalendar();
        }
        function siguiente(): string {
            if (root.loaded)
                loader.item.calendar().flip(1);
            return root.describeCalendar();
        }
        function anterior(): string {
            if (root.loaded)
                loader.item.calendar().flip(-1);
            return root.describeCalendar();
        }
        function hoy(): string {
            if (root.loaded)
                loader.item.calendar().goToday();
            return root.describeCalendar();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.calendar().spamTest(perSecond, seconds);
            return root.describeCalendar();
        }
        function status(): string {
            return root.describeCalendar();
        }
    }

    // El menú de la bandeja (TrayMenu), en la A del principal. Solo abre,
    // recorre y cierra: Enter no está, así que por acá nunca se activa una
    // entrada de una app (para probar sin tocarle nada a Ferox).
    //
    //     bandeja menu ID                    despliega la bandeja y abre el menú de ese ítem
    //                                        (sin ID, lista los ítems)
    //     bandeja tecla abajo                arriba, abajo, derecha (abre el submenú),
    //                                        izquierda o esc
    //     bandeja cerrar
    //     bandeja spam 10 3                  10 aperturas/cierres por segundo, 3 s (el
    //                                        primer ítem con menú)
    //     bandeja status
    IpcHandler {
        target: "bandeja"

        function menu(id: string): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            const items = SystemTray.items.values.filter(t => t.hasMenu).map(t => t.id);
            if (items.indexOf(id) < 0)
                return `uso: menu <id>; con menú: ${items.join(", ")}`;
            loader.item.closeTrayMenus();
            loader.item.setTray(true);
            const m = loader.item.trayMenu();
            const cell = m.tray.cellFor(id);
            if (!cell)
                return `no cell for ${id}`; // i18n: no
            m.show(cell);
            return m.describe();
        }
        function tecla(name: string): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            if (["arriba", "abajo", "derecha", "izquierda", "esc"].indexOf(name) < 0)
                return "uso: tecla arriba|abajo|derecha|izquierda|esc";
            const m = loader.item.trayMenu();
            m.key(name);
            return m.describe();
        }
        function cerrar(): string {
            if (root.loaded)
                loader.item.closeTrayMenus();
            return root.loaded ? loader.item.trayMenu().describe() : "cerrado";
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.setTray(true);
            return loader.item.trayMenu().spamTest(perSecond, seconds);
        }
        function status(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            const m = loader.item.trayMenu();
            return `${m.describe()} animando=${m.busy} saltoMax=${m.maxStep.toFixed(4)} spam=${m.spamLeft} aperturas=${m.opens} activadas=${m.triggers}`;
        }
    }

    // El menú de una ventana (WindowMenu, "Finalizar tarea"), en la pastilla
    // que muestra esa ventana. Ojo: acá Enter SÍ está, y finaliza de verdad
    // el proceso de la fila elegida: solo sobre ventanas de prueba propias.
    //
    //     ventanas menu 0x5585…             abre el menú del ícono de esa ventana
    //                                        (sin dirección, lista las que hay)
    //     ventanas tecla abajo               arriba, abajo, enter (finaliza) o esc
    //     ventanas cerrar
    //     ventanas spam 10 3                 10 aperturas/cierres por segundo, 3 s (el
    //                                        primer ícono del principal; no finaliza nada)
    //     ventanas status
    IpcHandler {
        target: "ventanas"

        function menu(address: string): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            const w = loader.item.windowMenuFor(address);
            if (!w)
                return `uso: menu <dirección>; a la vista: ${loader.item.windowAddresses().join(", ")}`;
            loader.item.closeWindowMenus();
            const zone = w.workspaces.menuZone(address);
            w.windowMenu.show(zone, w.windowEntries(zone));
            return w.windowMenu.describe();
        }
        function tecla(name: string): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            if (["arriba", "abajo", "enter", "esc"].indexOf(name) < 0)
                return "uso: tecla arriba|abajo|enter|esc";
            const m = loader.item.windowMenu();
            m.key(name);
            return m.describe();
        }
        function cerrar(): string {
            if (root.loaded)
                loader.item.closeWindowMenus();
            return root.loaded ? loader.item.windowMenu().describe() : "cerrado";
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            return loader.item.mainWindowMenu().spamTest(perSecond, seconds);
        }
        function status(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            const m = loader.item.windowMenu();
            return `${m.describe()} animando=${m.busy} saltoMax=${m.maxStep.toFixed(4)} spam=${m.spamLeft} aperturas=${m.opens} pedidas=${m.triggers} ${Services.Windows.describe()}`;
        }
    }

    IpcHandler {
        target: "barra"

        // Cambia el modo del principal en vivo: flotante, reservada o muesca.
        function modo(name: string): string {
            if (!Bar.set(name))
                return `uso: modo <${Bar.modes.join("|")}>  (actual: ${Bar.mode})`;
            return root.describeBarra();
        }
        // A qué se repliega la pastilla cubierta: rayita, compacta o nada.
        function abrir(name: string): string {
            if (!loader.item?.a)
                return "mockup A is not loaded"; // i18n: no
            // lang-check: legacy-start
            name = ({ clima: "weather", volumen: "volume" })[name] ?? name;
            // lang-check: legacy-end
            if (["weather", "volume", "calendario", "cerrar"].indexOf(name) < 0)
                return "uso: abrir <weather|volume|calendario|cerrar>";
            loader.item.a.abrirPopup(name);
            return root.describeBarra();
        }
        function forma(name: string): string {
            if (Bar.shapes.indexOf(name) < 0)
                return `uso: forma <${Bar.shapes.join("|")}>  (actual: ${Bar.shape})`;
            Bar.shape = name;
            return root.describeBarra();
        }
        // Guarda lo que dibuja la ventana de la pastilla (el principal) en un
        // PNG, sin fondo: para las capturas de la documentación.
        function capturar(path: string): string {
            if (!loader.item?.a)
                return "mockup A is not loaded"; // i18n: no
            loader.item.a.capturar(path);
            return `capturing ${path}`; // i18n: no
        }
        // Lo mismo con la pastilla de otro monitor (un secundario).
        function capturarsalida(path: string, output: string): string {
            const w = loader.item?.byScreen(output);
            if (!w || w.screen.name !== output)
                return `no pill on ${output}`; // i18n: no
            w.capturar(path);
            return `capturing ${output} to ${path}`; // i18n: no
        }
        function repliegue(name: string): string {
            if (!Bar.setCollapse(name))
                return `uso: repliegue <${Bar.collapseModes.join("|")}>  (actual: ${Bar.collapseMode})`;
            return root.describeBarra();
        }
        // Lo mismo para un perfil (principal o laterales): `modo`,
        // `repliegue`, `reiniciar` (vuelve a lo de siempre) o `copiar`
        // (piezas y orden del perfil `value`; el botón "Copiar del
        // principal"). Con `reiniciar` el valor no importa.
        function perfil(profile: string, key: string, value: string): string {
            const A = Services.Settings;
            const ok = key === "modo" ? A.setBarMode(profile, value) : key === "repliegue" ? A.setBarCollapse(profile, value) : key === "reiniciar" ? A.resetBar(profile) : key === "copiar" ? A.copyBar(value, profile) : false;
            if (!ok)
                return `uso: perfil <${A.barProfiles.join("|")}> <modo ${A.barModes.join("|")}|repliegue ${A.barCollapses.join("|")}|reiniciar -|copiar PERFIL> -> ${A.lastError}`;
            return `${A.describeBars()}\n${root.describeBarra()}`;
        }
        // Prende o apaga una pieza en un perfil.
        function pieza(profile: string, name: string, on: bool): string {
            if (!Services.Settings.setBarPiece(profile, name, on))
                return Services.Settings.lastError;
            return Services.Settings.describeBars();
        }
        // Mueve una pieza de un perfil (-1 a la izquierda, 1 a la derecha;
        // la hora no se mueve).
        function mover(profile: string, name: string, delta: int): string {
            if (!Services.Settings.moveBarPiece(profile, name, delta))
                return Services.Settings.lastError;
            return Services.Settings.describeBars();
        }
        // El monitor principal ("" = el de SHELL_MAIN_OUTPUT).
        function principal(name: string): string {
            Services.Settings.setMainOutput(name === "-" ? "" : name);
            return Services.Settings.describeBars();
        }
        // Fuerza que "una ventana cruza la pastilla" (si, no o auto).
        function cubierta(name: string): string {
            if (!Bar.cover(name))
                return "uso: cubierta <si|no|auto>";
            return root.describeBarra();
        }
        // Como Super apretada (true) o soltada (false): las barras se
        // asoman en los tres monitores.
        function asomar(on: string): string {
            const v = { "true": true, "1": true, si: true, "sí": true, "false": false, "0": false, no: false }[on]; // i18n: no
            if (v === undefined)
                return "uso: asomar <true|false>";
            Bar.peek(v);
            return root.describeBarra();
        }
        // Muestra el aviso de volumen sin tocar el volumen.
        function volumen(): string {
            Bar.showVolume();
            return root.describeBarra();
        }
        // Muestra el aviso de micrófono sin tocar el mute.
        function mic(): string {
            Bar.showMic();
            return root.describeBarra();
        }
        // El vistazo de la pastilla del principal, como si hubiera cambiado
        // el workspace, sin tocar Hyprland.
        function vistazo(): string {
            loader.item?.a?.glance();
            return root.describeBarra();
        }
        function status(): string {
            return root.describeBarra();
        }
    }

    // El modo gamer de la pastilla (Services.Gamer): forzarlo o volver a
    // detectarlo, sin tocar Hyprland.
    IpcHandler {
        target: "gamer"

        function modo(name: string): string {
            if (!Services.Gamer.setMode(name))
                return "uso: modo <auto|on|off>";
            return Services.Gamer.describe();
        }
        // Vuelve a mirar ya (el archivo de hypr-perf-mode y el blur).
        function revisar(): string {
            Services.Gamer.refresh();
            return Services.Gamer.describe();
        }
        function status(): string {
            return Services.Gamer.describe();
        }
    }

    Timer {
        id: spammer

        repeat: true
        onTriggered: {
            root.pinned = !root.pinned;
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.pinned = false;
        }
    }

    Timer {
        id: traySpammer

        repeat: true
        onTriggered: {
            loader.item.toggleTray();
            root.traySpamLeft -= 1;
            if (root.traySpamLeft > 0)
                return;
            stop();
            loader.item.setTray(false);
        }
    }

    Timer {
        id: wsSpammer

        property int step: 0

        repeat: true
        readonly property list<string> classes: ["kitty", "thunar", "google-chrome", "vesktop", "Spotify"] // i18n: no

        onTriggered: {
            const base = Services.Workspaces.of(root.screen.name);
            const first = base.shown.length > 0 ? base.shown[0].id : 1;
            const ids = [first, first + 1, first + 2];
            if (step % 2 === 1)
                ids.push(first + 3);
            const shown = ids.map((id, i) => {
                const n = (step + i * 2) % 6;
                return { id: id, windows: classes.slice(0, n).map(c => ({ class: c, address: `${id}-${c}` })) };
            });
            // La enfocada recorre las ventanas del activo (y pasa por el "+N").
            const act = shown[step % 3].windows;
            const focused = act.length > 0 ? act[step % act.length].address : "";
            root.wsOverride = { ids: ids, active: first + step % 3, shown: shown, focused: focused };
            step += 1;
            root.wsSpamLeft -= 1;
            if (root.wsSpamLeft > 0)
                return;
            stop();
            root.wsOverride = null;
        }
    }

    FrameAnimation {
        running: root.current?.animating ?? false
        onTriggered: {
            const p = root.current.progress;
            root.maxStep = Math.max(root.maxStep, Math.abs(p - root.lastProgress));
            root.lastProgress = p;
        }
    }

    LazyLoader {
        id: loader

        active: root.loaded

        Scope {
            // La A del monitor principal (la que mide y escribe en Barra).
            readonly property BarA a: pastillas.instances.find(w => w.main) ?? null

            function byName(name: string): BarWindow {
                return name === "a" ? a : name === "b" ? b : name === "c" ? c : null;
            }
            function byScreen(name: string): BarA {
                return pastillas.instances.find(w => w.screen.name === name) ?? a;
            }
            // La A del principal: dónde está el centro del reloj (y el del
            // monitor), cuántos vacíos agregó el equilibrador, la pastilla
            // que se ve y la bandeja.
            // `pastillaDesvio` es lo más lejos que estuvo el centro del vidrio
            // del centro del monitor en cualquier frame animado desde el
            // último `hover`, `spam` o `bandeja` (tiene que quedar en 0);
            // `mitadIzq` / `mitadDer`, lo que mide el vidrio de cada lado
            // del centro, y `horaCorrida`, cuánto se corre la hora.
            function describeA(): string {
                return `subtitulos=[${Services.Captions.describe()} boton=${a.subsOn}] horaCentro=${a.clockCenter.toFixed(1)} centro=${a.cx.toFixed(1)} horaCorrida=${(a.clockCenter - a.cx).toFixed(1)} pastillaDesvio=${root.pillDrift.toFixed(2)} mitadIzq=${a.pillLeftHalf.toFixed(1)} mitadDer=${a.pillRightHalf.toFixed(1)} relleno=${a.fill} bandejaBorde=${a.trayToEdge.toFixed(1)} wsBorde=${a.wsToEdge.toFixed(1)} pastilla=${a.pillW.toFixed(1)} bandejaX=${a.trayX.toFixed(1)} campanaX=${a.bellX.toFixed(1)} bandejaAbierta=${a.trayOpen} despliegues=${a.trayOpens}`;
            }
            function toggleTray() {
                a.trayOpen = !a.trayOpen;
            }
            // El selector abierto, si hay uno; si no, el del principal.
            function picker(): OutputPicker {
                return (pastillas.instances.find(w => w.picker.open) ?? a).picker;
            }
            // El del monitor enfocado (Launcher.focusedOutput, el mismo
            // criterio que el launcher y el apagado).
            function focusedPicker(): OutputPicker {
                return byScreen(Launcher.focusedOutput()).picker;
            }
            function closePickers() {
                for (const w of pastillas.instances)
                    w.picker.open = false;
            }
            // El calendario abierto, si hay uno; si no, el del principal.
            function calendar(): Calendar {
                return (pastillas.instances.find(w => w.calendarOn) ?? a).calendar;
            }
            function focusedCalendar(): Calendar {
                return byScreen(Launcher.focusedOutput()).calendar;
            }
            function closeCalendars() {
                for (const w of pastillas.instances)
                    w.calendar.open = false;
            }
            function setTray(open: bool) {
                a.trayOpen = open;
            }
            // El menú de la bandeja abierto, si hay uno; si no, el del
            // principal.
            function trayMenu(): TrayMenu {
                return (pastillas.instances.find(w => w.trayMenuOn) ?? a).trayMenu;
            }
            function closeTrayMenus() {
                for (const w of pastillas.instances)
                    w.trayMenu.close();
            }
            // El menú de ventana abierto, si hay uno; si no, el del
            // principal.
            function windowMenu(): WindowMenu {
                return (pastillas.instances.find(w => w.windowMenuOn) ?? a).windowMenu;
            }
            function mainWindowMenu(): WindowMenu {
                return a.windowMenu;
            }
            // La pastilla que muestra la ventana `address` (null si ninguna).
            function windowMenuFor(address: string): var {
                if (address === "")
                    return null;
                return pastillas.instances.find(w => w.workspaces.menuZone(address) !== null) ?? null;
            }
            function windowAddresses(): var {
                let out = [];
                for (const w of pastillas.instances)
                    for (const it of w.wsItems)
                        out = out.concat(it.windows.map(x => x.address));
                return out;
            }
            function closeWindowMenus() {
                for (const w of pastillas.instances)
                    w.windowMenu.close();
            }
            FrameAnimation {
                running: a?.animating ?? false
                onTriggered: root.pillDrift = Math.max(root.pillDrift, Math.abs(a.pillCenter - a.cx))
            }
            // Las pastillas de los otros monitores de la A, una por monitor:
            // lo reservado, el ancho de la pantalla, el hueco con cada
            // borde (izquierdo, derecho y arriba), en píxeles lógicos, y si
            // está revelada o replegada.
            function describeLaterales(): string {
                return pastillas.instances.filter(w => !w.main).map(w => `${w.screen.name}:${w.exclusiveZone}[ancho=${w.width} izq=${w.restRect.x.toFixed(1)} der=${(w.width - w.restRect.x - w.restRect.width).toFixed(1)} arriba=${w.restRect.y} pastilla=${w.restRect.width.toFixed(1)}x${w.restRect.height.toFixed(1)} revelada=${w.revealed} cubierta=${w.covered} replegada=${w.collapsed} vistazo=${w.glancing} vistazos=${w.glances}]`).join(" ");
            }

            // No se llama `fake`: adentro del delegate de Variants ese nombre
            // sería la propiedad `fake` de la propia MaquetaA (binding loop).
            FakeData {
                id: fakeData
            }

            // La A: la misma pastilla en cada monitor (pedido de Ferox
            // 2026-10-07). La del principal (`main`) es la que mide, la que
            // escribe en Barra y la única que toma el pin y los workspaces de
            // mentira de `wsspam`.
            Variants {
                id: pastillas

                model: Quickshell.screens

                BarA {
                    required property ShellScreen modelData

                    screen: modelData
                    main: modelData === root.screen
                    fake: fakeData
                    shown: root.variant === "a"
                    pinned: main && root.pinned
                    reserve: root.reserve
                    wsOverride: main ? (root.wsOverride ?? (Bar.demo ? root.wsDemo : null)) : null
                }
            }
            BarB {
                id: b
                screen: root.screen
                fake: fakeData
                shown: root.variant === "b"
                pinned: root.pinned
                reserve: root.reserve
            }
            BarC {
                id: c
                screen: root.screen
                fake: fakeData
                shown: root.variant === "c"
                pinned: root.pinned
                reserve: root.reserve
            }
        }
    }
}
