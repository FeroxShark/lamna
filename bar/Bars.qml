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
//     ./run.sh ipc call mockup set b        cambia en vivo (a, b, c u off)
//     ./run.sh ipc call mockup hover        la deja revelada sin mouse (o la suelta)
//     ./run.sh ipc call mockup spam 10 3    10 cambios de reveal por segundo, 3 s
//     ./run.sh ipc call mockup wsspam 10 3  10 cambios de workspace (de mentira) por segundo, 3 s
//     ./run.sh ipc call mockup tray         despliega o repliega la bandeja de la A
//     ./run.sh ipc call mockup trayspam 10 3  10 despliegues/repliegues por segundo, 3 s
//     ./run.sh ipc call mockup reserve      reserva la franja sí / no
//     ./run.sh ipc call mockup status
//     ./run.sh ipc call bar mode floating  cómo conviven las pastillas con las
//                                            ventanas (ver Barra.qml)
//     ./run.sh ipc call bar collapse compact  a qué se repliega la pastilla cubierta
//                                            (compact o line)
//     ./run.sh ipc call bar volume         el aviso de volumen, sin tocar el volumen
//     ./run.sh ipc call bar mic            el aviso de micrófono, sin tocar el mute
//     ./run.sh ipc call bar status
//     ./run.sh ipc call gamer mode on        la pastilla del modo gamer sin tocar Hyprland
//                                            (on, off o auto = lo que diga hypr-perf-mode)
//     ./run.sh ipc call gamer check        vuelve a detectar ya, sin esperar
//     ./run.sh ipc call gamer status
//     ./run.sh ipc call audio toggle         el selector de salida de audio (OutputPicker)
//                                            en la pastilla de la A del monitor enfocado
//     ./run.sh ipc call audio choose NAME  hace a esa salida la de defecto (services/Audio)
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
        return root.loaded ? loader.item.calendar().describe() : "calendar=not loaded";
    }
    // El selector de salida: el abierto, o el del monitor enfocado.
    function describeAudio(): string {
        const picker = root.loaded ? loader.item.picker().describe() : "selector=not loaded";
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
        id: mockupIpc

        target: "mockup"

        function set(name: string): string {
            if (name === "off")
                root.variant = "";
            else if (root.names.indexOf(name) >= 0)
                root.variant = name;
            else
                return "usage: set <a|b|c|off>"; // i18n: no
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
                return "usage: spam <changes per second> <seconds>"; // i18n: no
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
                return "usage: wsspam <changes per second> <seconds>"; // i18n: no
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
        function tray(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            root.pillDrift = 0;
            loader.item.toggleTray();
            return root.describe();
        }
        // Despliega y repliega la bandeja N veces por segundo durante S
        // segundos, desde adentro (sin un proceso de IPC por cambio).
        function trayspam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: trayspam <changes per second> <seconds>"; // i18n: no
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

    // lang-check: legacy-start
    IpcHandler {
        target: "maqueta"

        function set(name: string): string { return mockupIpc.set(name); }
        function hover(): string { return mockupIpc.hover(); }
        function spam(perSecond: real, seconds: real): string { return mockupIpc.spam(perSecond, seconds); }
        function wsspam(perSecond: real, seconds: real): string { return mockupIpc.wsspam(perSecond, seconds); }
        function reserve(): string { return mockupIpc.reserve(); }
        function bandeja(): string { return mockupIpc.tray(); }
        function bandejaspam(perSecond: real, seconds: real): string { return mockupIpc.trayspam(perSecond, seconds); }
        function status(): string { return mockupIpc.status(); }
    }
    // lang-check: legacy-end

    // El selector de salida de audio y el audio real (services/Audio).
    //
    //     audio toggle | open | close   el popup, en la pastilla de la A del monitor
    //                                   enfocado (abierto en otro, lo cierra ahí)
    //     audio edit                    entra o sale del modo edición
    //     audio others                  muestra o esconde las no fijadas
    //     audio choose NAME             salida por defecto (node.name de pactl)
    //     audio pin NAME                fija o suelta esa salida (persiste)
    //     audio hide NAME               oculta o muestra esa salida (persiste)
    //     audio volume 0.5 | up | down        el volumen real de la salida por defecto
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
        function edit(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.picker().editing = !loader.item.picker().editing;
            return root.describeAudio();
        }
        function others(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.picker().showOthers = !loader.item.picker().showOthers;
            return root.describeAudio();
        }
        function choose(name: string): string {
            if (!Services.Audio.setDefault(name))
                return `unchanged: ${name || "unnamed"} (already default or empty)`; // i18n: no
            return root.describeAudio();
        }
        function pin(name: string): string {
            if (!name)
                return "usage: pin <node.name>"; // i18n: no
            Services.Audio.togglePinned(name);
            return root.describeAudio();
        }
        function hide(name: string): string {
            if (!name)
                return "usage: hide <node.name>"; // i18n: no
            Services.Audio.toggleHidden(name);
            return root.describeAudio();
        }
        function volume(value: real): string {
            Services.Audio.setVolume(value);
            return root.describeAudio();
        }
        function up(): string {
            Services.Audio.nudgeVolume(1);
            return root.describeAudio();
        }
        function mute(): string {
            Services.Audio.toggleMuted();
            return root.describeAudio();
        }
        function down(): string {
            Services.Audio.nudgeVolume(-1);
            return root.describeAudio();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>"; // i18n: no
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.picker().spamTest(perSecond, seconds);
            return root.describeAudio();
        }
        function status(): string {
            return root.describeAudio();
        }
        // lang-check: legacy-start
        function editar(): string { return edit(); }
        function otras(): string { return others(); }
        function elegir(name: string): string { return choose(name); }
        function fijar(name: string): string { return pin(name); }
        function ocultar(name: string): string { return hide(name); }
        function volumen(value: real): string { return volume(value); }
        function subir(): string { return up(); }
        function bajar(): string { return down(); }
        // lang-check: legacy-end
    }

    // El calendario que nace del reloj (Calendar).
    //
    //     calendar toggle | open | close   en la pastilla de la A del monitor enfocado
    //     calendar next | prev               cambia de mes (el abierto)
    //     calendar today                     vuelve al mes de hoy
    //     calendar spam 10 3               10 aperturas/cierres por segundo, 3 s
    //     calendar status
    IpcHandler {
        id: calendarIpc

        target: "calendar"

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
        function next(): string {
            if (root.loaded)
                loader.item.calendar().flip(1);
            return root.describeCalendar();
        }
        function prev(): string {
            if (root.loaded)
                loader.item.calendar().flip(-1);
            return root.describeCalendar();
        }
        function today(): string {
            if (root.loaded)
                loader.item.calendar().goToday();
            return root.describeCalendar();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>"; // i18n: no
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            loader.item.calendar().spamTest(perSecond, seconds);
            return root.describeCalendar();
        }
        function status(): string {
            return root.describeCalendar();
        }
    }

    // lang-check: legacy-start
    IpcHandler {
        target: "calendario"

        function toggle(): string { return calendarIpc.toggle(); }
        function open(): string { return calendarIpc.open(); }
        function close(): string { return calendarIpc.close(); }
        function siguiente(): string { return calendarIpc.next(); }
        function anterior(): string { return calendarIpc.prev(); }
        function hoy(): string { return calendarIpc.today(); }
        function spam(perSecond: real, seconds: real): string { return calendarIpc.spam(perSecond, seconds); }
        function status(): string { return calendarIpc.status(); }
    }
    // lang-check: legacy-end

    // El menú de la bandeja (TrayMenu), en la A del principal. Solo abre,
    // recorre y cierra: Enter no está, así que por acá nunca se activa una
    // entrada de una app (para probar sin tocarle nada a Ferox).
    //
    //     tray menu ID                       despliega la bandeja y abre el menú de ese ítem
    //                                        (sin ID, lista los ítems)
    //     tray key down                      up, down, right (abre el submenú),
    //                                        left o esc
    //     tray close    
    //     tray spam    10 3                  10 aperturas/cierres por segundo, 3 s (el
    //                                        primer ítem con menú)
    //     tray status   
    IpcHandler {
        id: trayIpc

        target: "tray"

        function menu(id: string): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            const items = SystemTray.items.values.filter(t => t.hasMenu).map(t => t.id);
            if (items.indexOf(id) < 0)
                return `usage: menu <id>; with a menu: ${items.join(", ")}`; // i18n: no
            loader.item.closeTrayMenus();
            loader.item.setTray(true);
            const m = loader.item.trayMenu();
            const cell = m.tray.cellFor(id);
            if (!cell)
                return `no cell for ${id}`; // i18n: no
            m.show(cell);
            return m.describe();
        }
        function key(name: string): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            // TrayMenu.key still takes the old names.
            // lang-check: legacy-start
            const k = ({ up: "arriba", down: "abajo", right: "derecha", left: "izquierda" })[name] ?? name;
            if (["arriba", "abajo", "derecha", "izquierda", "esc"].indexOf(k) < 0)
                return "usage: key up|down|right|left|esc"; // i18n: no
            // lang-check: legacy-end
            const m = loader.item.trayMenu();
            m.key(k);
            return m.describe();
        }
        function close(): string {
            if (root.loaded)
                loader.item.closeTrayMenus();
            return root.loaded ? loader.item.trayMenu().describe() : "closed";
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>"; // i18n: no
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

        // lang-check: legacy-start
    IpcHandler {
        target: "bandeja"

        function menu(id: string): string { return trayIpc.menu(id); }
        function tecla(name: string): string { return trayIpc.key(name); }
        function cerrar(): string { return trayIpc.close(); }
        function spam(perSecond: real, seconds: real): string { return trayIpc.spam(perSecond, seconds); }
        function status(): string { return trayIpc.status(); }
    }
    // lang-check: legacy-end

    // El menú de una ventana (WindowMenu, "Finalizar tarea"), en la pastilla
    // que muestra esa ventana. Ojo: acá Enter SÍ está, y finaliza de verdad
    // el proceso de la fila elegida: solo sobre ventanas de prueba propias.
    //
    //     windows menu 0x5585…             abre el menú del ícono de esa ventana
    //                                        (sin dirección, lista las que hay)
    //     windows key down                   up, down, enter (finaliza) o esc
    //     windows close  
    //     windows spam  10 3                 10 aperturas/cierres por segundo, 3 s (el
    //                                        primer ícono del principal; no finaliza nada)
    //     windows status 
    IpcHandler {
        id: windowsIpc

        target: "windows"

        function menu(address: string): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            const w = loader.item.windowMenuFor(address);
            if (!w)
                return `usage: menu <address>; visible: ${loader.item.windowAddresses().join(", ")}`; // i18n: no
            loader.item.closeWindowMenus();
            const zone = w.workspaces.menuZone(address);
            w.windowMenu.show(zone, w.windowEntries(zone));
            return w.windowMenu.describe();
        }
        function key(name: string): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            // WindowMenu.key still takes the old names.
            // lang-check: legacy-start
            const k = ({ up: "arriba", down: "abajo" })[name] ?? name;
            if (["arriba", "abajo", "enter", "esc"].indexOf(k) < 0)
                return "usage: key up|down|enter|esc"; // i18n: no
            // lang-check: legacy-end
            const m = loader.item.windowMenu();
            m.key(k);
            return m.describe();
        }
        function close(): string {
            if (root.loaded)
                loader.item.closeWindowMenus();
            return root.loaded ? loader.item.windowMenu().describe() : "closed";
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>"; // i18n: no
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

    // lang-check: legacy-start
    IpcHandler {
        target: "ventanas"

        function menu(address: string): string { return windowsIpc.menu(address); }
        function tecla(name: string): string { return windowsIpc.key(name); }
        function cerrar(): string { return windowsIpc.close(); }
        function spam(perSecond: real, seconds: real): string { return windowsIpc.spam(perSecond, seconds); }
        function status(): string { return windowsIpc.status(); }
    }
    // lang-check: legacy-end

    IpcHandler {
        id: barIpc

        target: "bar"

        // Cambia el modo del principal en vivo: floating, reserved o notch.
        function mode(name: string): string {
            if (!Bar.set(name))
                return `usage: mode <${Bar.modes.join("|")}>  (current: ${Bar.mode})`; // i18n: no
            return root.describeBarra();
        }
        // Abre un popup de la pastilla del principal, o los cierra.
        function open(name: string): string {
            if (!loader.item?.a)
                return "mockup A is not loaded"; // i18n: no
            // BarA.abrirPopup still takes the old name for the calendar.
            // lang-check: legacy-start
            name = ({ clima: "weather", volumen: "volume", calendario: "calendar", cerrar: "close" })[name] ?? name;
            const popup = name === "calendar" ? "calendario" : name;
            // lang-check: legacy-end
            if (["weather", "volume", "calendar", "close"].indexOf(name) < 0)
                return "usage: open <weather|volume|calendar|close>"; // i18n: no
            loader.item.a.abrirPopup(popup);
            return root.describeBarra();
        }
        // Pastilla dividida (split) o única (single).
        function shape(name: string): string {
            // Bar.shapes still holds the old names.
            // lang-check: legacy-start
            const v = ({ split: "dividida", single: "unica" })[name] ?? name;
            const current = ({ dividida: "split", unica: "single" })[Bar.shape] ?? Bar.shape;
            // lang-check: legacy-end
            if (Bar.shapes.indexOf(v) < 0)
                return `usage: shape <split|single>  (current: ${current})`; // i18n: no
            Bar.shape = v;
            return root.describeBarra();
        }
        // Guarda lo que dibuja la ventana de la pastilla (el principal) en un
        // PNG, sin fondo: para las capturas de la documentación.
        function capture(path: string): string {
            if (!loader.item?.a)
                return "mockup A is not loaded"; // i18n: no
            loader.item.a.capturar(path);
            return `capturing ${path}`; // i18n: no
        }
        // Lo mismo con la pastilla de otro monitor (un secundario).
        function captureoutput(path: string, output: string): string {
            const w = loader.item?.byScreen(output);
            if (!w || w.screen.name !== output)
                return `no pill on ${output}`; // i18n: no
            w.capturar(path);
            return `capturing ${output} to ${path}`; // i18n: no
        }
        // A qué se repliega la pastilla cubierta: line, compact o none.
        function collapse(name: string): string {
            if (!Bar.setCollapse(name))
                return `usage: collapse <${Bar.collapseModes.join("|")}>  (current: ${Bar.collapseMode})`; // i18n: no
            return root.describeBarra();
        }
        // Lo mismo para un perfil (main o side): `mode`, `collapse`, `reset`
        // (vuelve a lo de siempre) o `copy` (piezas y orden del perfil
        // `value`; el botón "Copiar del principal"). Con `reset` el valor no
        // importa.
        function profile(profile: string, key: string, value: string): string {
            const A = Services.Settings;
            // lang-check: legacy-start
            key = ({ modo: "mode", repliegue: "collapse", reiniciar: "reset", copiar: "copy" })[key] ?? key;
            // lang-check: legacy-end
            const ok = key === "mode" ? A.setBarMode(profile, value) : key === "collapse" ? A.setBarCollapse(profile, value) : key === "reset" ? A.resetBar(profile) : key === "copy" ? A.copyBar(value, profile) : false;
            if (!ok)
                return `usage: profile <${A.barProfiles.join("|")}> <mode ${A.barModes.join("|")}|collapse ${A.barCollapses.join("|")}|reset -|copy PROFILE> -> ${A.lastError}`; // i18n: no
            return `${A.describeBars()}\n${root.describeBarra()}`;
        }
        // Prende o apaga una pieza en un perfil.
        function piece(profile: string, name: string, on: bool): string {
            if (!Services.Settings.setBarPiece(profile, name, on))
                return Services.Settings.lastError;
            return Services.Settings.describeBars();
        }
        // Mueve una pieza de un perfil (-1 a la izquierda, 1 a la derecha;
        // la hora no se mueve).
        function move(profile: string, name: string, delta: int): string {
            if (!Services.Settings.moveBarPiece(profile, name, delta))
                return Services.Settings.lastError;
            return Services.Settings.describeBars();
        }
        // El monitor principal ("-" = el de SHELL_MAIN_OUTPUT).
        function main(name: string): string {
            Services.Settings.setMainOutput(name === "-" ? "" : name);
            return Services.Settings.describeBars();
        }
        // Fuerza que "una ventana cruza la pastilla" (yes, no o auto).
        function covered(name: string): string {
            // Bar.cover still takes the old name for yes.
            // lang-check: legacy-start
            if (!Bar.cover(name === "yes" ? "si" : name))
                return "usage: covered <yes|no|auto>"; // i18n: no
            // lang-check: legacy-end
            return root.describeBarra();
        }
        // Como Super apretada (true) o soltada (false): las barras se
        // asoman en los tres monitores.
        function peek(on: string): string {
            // lang-check: legacy-start
            const v = { "true": true, "1": true, yes: true, si: true, "sí": true, "false": false, "0": false, no: false }[on]; // i18n: no
            // lang-check: legacy-end
            if (v === undefined)
                return "usage: peek <true|false>"; // i18n: no
            Bar.peek(v);
            return root.describeBarra();
        }
        // Muestra el aviso de volumen sin tocar el volumen.
        function volume(): string {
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
        function glance(): string {
            loader.item?.a?.glance();
            return root.describeBarra();
        }
        function status(): string {
            return root.describeBarra();
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "barra"

        function modo(name: string): string { return barIpc.mode(name); }
        function abrir(name: string): string { return barIpc.open(name); }
        function forma(name: string): string { return barIpc.shape(name); }
        function capturar(path: string): string { return barIpc.capture(path); }
        function capturarsalida(path: string, output: string): string { return barIpc.captureoutput(path, output); }
        function repliegue(name: string): string { return barIpc.collapse(name); }
        function perfil(profile: string, key: string, value: string): string { return barIpc.profile(profile, key, value); }
        function pieza(profile: string, name: string, on: bool): string { return barIpc.piece(profile, name, on); }
        function mover(profile: string, name: string, delta: int): string { return barIpc.move(profile, name, delta); }
        function principal(name: string): string { return barIpc.main(name); }
        function cubierta(name: string): string { return barIpc.covered(name); }
        function asomar(on: string): string { return barIpc.peek(on); }
        function volumen(): string { return barIpc.volume(); }
        function mic(): string { return barIpc.mic(); }
        function vistazo(): string { return barIpc.glance(); }
        function status(): string { return barIpc.status(); }
    }
    // lang-check: legacy-end

    // El modo gamer de la pastilla (Services.Gamer): forzarlo o volver a
    // detectarlo, sin tocar Hyprland.
    IpcHandler {
        target: "gamer"

        function mode(name: string): string {
            if (!Services.Gamer.setMode(name))
                return "usage: mode <auto|on|off>"; // i18n: no
            return Services.Gamer.describe();
        }
        // Vuelve a mirar ya (el archivo de hypr-perf-mode y el blur).
        function check(): string {
            Services.Gamer.refresh();
            return Services.Gamer.describe();
        }
        function status(): string {
            return Services.Gamer.describe();
        }
        // lang-check: legacy-start
        function modo(name: string): string { return mode(name); }
        function revisar(): string { return check(); }
        // lang-check: legacy-end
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
