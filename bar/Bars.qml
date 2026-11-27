import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import qs.services as Services
import qs.launcher

// The three mockups of the always visible element (CLAUDE.md §6, Phase 3), for
// Ferox to choose. They only exist if the shell starts with SHELL_BAR_VARIANT or
// one is chosen by IPC; from then on all three stay loaded and switching is
// instant.
//
//     SHELL_BAR_VARIANT=a ./run.sh               starts with A
//     ./run.sh ipc call mockup set b         switches live (a, b, c or off)
//     ./run.sh ipc call mockup hover         leaves it revealed without mouse (or releases it)
//     ./run.sh ipc call mockup spam 10 3     10 reveal changes per second, 3 s
//     ./run.sh ipc call mockup wsspam 10 3   10 (fake) workspace changes per second, 3 s
//     ./run.sh ipc call mockup tray          unfolds or folds the tray of A
//     ./run.sh ipc call mockup trayspam 10 3  10 unfolds/folds per second, 3 s
//     ./run.sh ipc call mockup reserve       reserves the strip yes / no
//     ./run.sh ipc call mockup status
//     ./run.sh ipc call bar mode floating    how the pills coexist with windows
//                                            (see Bar.qml)
//     ./run.sh ipc call bar collapse compact  what the covered pill collapses to
//                                            (compact or line)
//     ./run.sh ipc call bar volume           the volume OSD, without touching volume
//     ./run.sh ipc call bar mic              the microphone OSD, without touching mute
//     ./run.sh ipc call bar status
//     ./run.sh ipc call gamer mode on        the gamer mode pill without touching Hyprland
//                                            (on, off or auto = whatever hypr-perf-mode says)
//     ./run.sh ipc call gamer check          detects again now, without waiting
//     ./run.sh ipc call gamer status
//     ./run.sh ipc call audio toggle         the audio output picker (OutputPicker)
//                                            in the A pill of the focused monitor
//     ./run.sh ipc call audio choose NAME    makes that output the default (services/Audio)
//     ./run.sh ipc call audio status
//
// `status` reports the biggest progress jump between two frames since the last
// hover or spam (an interruption with a jump would show there), `hovers`: how
// many times the real mouse entered the variant's zone, and the measures:
// height at rest and revealed, gap with the edge, gap with the windows and
// what it reserves (without Hyprland's gaps_out), `sides` (with A: the pill of
// each of the other monitors, the same as the main one) and the real
// workspaces of the main monitor. Lost frames are read with `debug stats`.
Scope {
    id: root

    required property ShellScreen screen

    readonly property list<string> names: ["a", "b", "c"]
    // "" = none visible.
    readonly property string _variantEnv: Quickshell.env("SHELL_BAR_VARIANT") || Quickshell.env("SHELL_MAQUETA") || "" // lang-check: no
    property string variant: names.indexOf(_variantEnv) >= 0 ? _variantEnv : ""
    property bool pinned: false
    readonly property string _reserveEnv: Quickshell.env("SHELL_BAR_RESERVE") || Quickshell.env("SHELL_MAQUETA_RESERVE") || "" // lang-check: no
    property bool reserve: _reserveEnv !== "0"
    // Once loaded, they stay loaded.
    property bool loaded: variant !== ""

    readonly property BarWindow current: loader.item?.byName(variant) ?? null

    property int spamLeft: 0
    property int wsSpamLeft: 0
    property int traySpamLeft: 0
    // Fake workspaces for the A of the main monitor while `wsspam` runs;
    // null = the real ones.
    property var wsOverride: null
    // With SHELL_PILL_DEMO=1 (captures only): fixed fake workspaces.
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
    // Maximum deviation of the glass center from the monitor center while
    // something was moving (see describeA).
    property real pillDrift: 0

    function describe(): string {
        if (!current)
            return `mockup=off reserve=${reserve}`;
        return `mockup=${variant} revealed=${current.revealed} pinned=${pinned} progress=${current.progress.toFixed(3)} animating=${current.animating} maxStep=${maxStep.toFixed(4)} spam=${spamLeft} wsspam=${wsSpamLeft} trayspam=${traySpamLeft} hovers=${current.hovers} reserve=${reserve} restHeight=${current.restExtent.toFixed(1)} openHeight=${current.openExtent.toFixed(1)} edgeGap=${current.edgeGap} windowGap=${current.windowGap} reserved=${current.exclusiveZone} ${variant === "a" ? loader.item.describeA() : ""} sides=${variant === "a" ? loader.item.describeSides() : "-"} ws=${JSON.stringify(Services.Workspaces.of(screen.name).shown.map(s => `${s.id}:${s.windows.length}`))} active=${Services.Workspaces.of(screen.name).active} focused=${Services.Workspaces.focused || "-"} spare=${JSON.stringify(Services.Workspaces.of(screen.name).spare)} tray=${JSON.stringify(SystemTray.items.values.map(t => t.id))} reloads=${HyprlandGaps.reloads}`;
    }

    // The calendar: the open one, or that of the main monitor.
    function describeCalendar(): string {
        return root.loaded ? loader.item.calendar().describe() : "calendar=not loaded";
    }
    // The output picker: the open one, or that of the focused monitor.
    function describeAudio(): string {
        const picker = root.loaded ? loader.item.picker().describe() : "picker=not loaded";
        return `${picker} ${Services.Audio.describe()}`;
    }
    // The pill mode and the windows crossing it (on the main one).
    function describeBar(): string {
        return `${Bar.describe()} windows=${Services.Clients.describe(screen.name)}`;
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
        // Changes the workspaces of the A of the main monitor N times per
        // second for S seconds without touching Hyprland: the active one
        // travels among three, a fourth appears and disappears, and the
        // windows of each change (0 to 5, with real classes so there are
        // icons and a "+1"). To measure lost frames with `debug stats`
        // without switching anybody's workspace.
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
        // Unfolds or folds the tray of the main A.
        function tray(): string {
            if (!root.loaded)
                return "mockup A is not loaded"; // i18n: no
            root.pillDrift = 0;
            loader.item.toggleTray();
            return root.describe();
        }
        // Unfolds and folds the tray N times per second for S seconds,
        // from inside (without an IPC process per change).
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

    // The audio output picker and the real audio (services/Audio).
    //
    //     audio toggle | open | close   the popup, in the A pill of the focused
    //                                   monitor (open on another one, closes it there)
    //     audio edit                    enters or leaves edit mode
    //     audio others                  shows or hides the unpinned ones
    //     audio choose NAME             default output (node.name of pactl)
    //     audio pin NAME                pins or unpins that output (persists)
    //     audio hide NAME               hides or shows that output (persists)
    //     audio volume 0.5 | up | down  the real volume of the default output
    //     audio mute                    mutes or restores the default output (the speaker)
    //     audio spam 10 3               10 opens/closes per second, 3 s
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

    // The calendar born from the clock (Calendar).
    //
    //     calendar toggle | open | close   in the A pill of the focused monitor
    //     calendar next | prev             changes month (the open one)
    //     calendar today                   goes back to the current month
    //     calendar spam 10 3               10 opens/closes per second, 3 s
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

    // The tray menu (TrayMenu), in the main A. It only opens, navigates and
    // closes: Enter is not there, so this way an app entry is never activated
    // (to test without touching anything of Ferox's).
    //
    //     tray menu ID                       unfolds the tray and opens the menu of that item
    //                                        (without ID, lists the items)
    //     tray key down                      up, down, right (opens the submenu),
    //                                        left or esc
    //     tray close
    //     tray spam    10 3                  10 opens/closes per second, 3 s (the
    //                                        first item with a menu)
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
            // lang-check: legacy-start
            name = ({ arriba: "up", abajo: "down", derecha: "right", izquierda: "left" })[name] ?? name;
            // lang-check: legacy-end
            if (["up", "down", "right", "left", "esc"].indexOf(name) < 0)
                return "usage: key up|down|right|left|esc"; // i18n: no
            const m = loader.item.trayMenu();
            m.key(name);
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
            return `${m.describe()} animating=${m.busy} maxStep=${m.maxStep.toFixed(4)} spam=${m.spamLeft} opens=${m.opens} triggers=${m.triggers}`;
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

    // The menu of a window (WindowMenu, "End task"), in the pill showing that
    // window. Careful: here Enter IS there, and really ends the process of the
    // chosen row: only on your own test windows.
    //
    //     windows menu 0x5585…               opens the menu of that window's icon
    //                                        (without address, lists the ones there)
    //     windows key down                   up, down, enter (ends) or esc
    //     windows close
    //     windows spam  10 3                 10 opens/closes per second, 3 s (the
    //                                        first icon of the main one; ends nothing)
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
            // lang-check: legacy-start
            name = ({ arriba: "up", abajo: "down" })[name] ?? name;
            // lang-check: legacy-end
            if (["up", "down", "enter", "esc"].indexOf(name) < 0)
                return "usage: key up|down|enter|esc"; // i18n: no
            const m = loader.item.windowMenu();
            m.key(name);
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
            return `${m.describe()} animating=${m.busy} maxStep=${m.maxStep.toFixed(4)} spam=${m.spamLeft} opens=${m.opens} requests=${m.triggers} ${Services.Windows.describe()}`;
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

        // Changes the main one's mode live: floating, reserved or notch.
        function mode(name: string): string {
            if (!Bar.set(name))
                return `usage: mode <${Bar.modes.join("|")}>  (current: ${Bar.mode})`; // i18n: no
            return root.describeBar();
        }
        // Opens a popup of the main pill, or closes them.
        function open(name: string): string {
            if (!loader.item?.a)
                return "mockup A is not loaded"; // i18n: no
            // lang-check: legacy-start
            name = ({ clima: "weather", volumen: "volume", calendario: "calendar", cerrar: "close" })[name] ?? name;
            // lang-check: legacy-end
            if (["weather", "volume", "calendar", "close"].indexOf(name) < 0)
                return "usage: open <weather|volume|calendar|close>"; // i18n: no
            loader.item.a.openPopup(name);
            return root.describeBar();
        }
        // Split pill (split) or single one (single).
        function shape(name: string): string {
            // lang-check: legacy-start
            name = ({ dividida: "split", unica: "single" })[name] ?? name;
            // lang-check: legacy-end
            if (Bar.shapes.indexOf(name) < 0)
                return `usage: shape <split|single>  (current: ${Bar.shape})`; // i18n: no
            Bar.shape = name;
            return root.describeBar();
        }
        // Saves what the pill window draws (the main one) to a PNG, without
        // wallpaper: for the documentation captures.
        function capture(path: string): string {
            if (!loader.item?.a)
                return "mockup A is not loaded"; // i18n: no
            loader.item.a.capture(path);
            return `capturing ${path}`; // i18n: no
        }
        // The same with the pill of another monitor (a secondary one).
        function captureoutput(path: string, output: string): string {
            const w = loader.item?.byScreen(output);
            if (!w || w.screen.name !== output)
                return `no pill on ${output}`; // i18n: no
            w.capture(path);
            return `capturing ${output} to ${path}`; // i18n: no
        }
        // What the covered pill collapses to: line, compact or none.
        function collapse(name: string): string {
            if (!Bar.setCollapse(name))
                return `usage: collapse <${Bar.collapseModes.join("|")}>  (current: ${Bar.collapseMode})`; // i18n: no
            return root.describeBar();
        }
        // The same for a profile (main or side): `mode`, `collapse`, `reset`
        // (back to the usual) or `copy` (pieces and order of profile
        // `value`; the "Copy from main" button). With `reset` the value does
        // not matter.
        function profile(profile: string, key: string, value: string): string {
            const A = Services.Settings;
            // lang-check: legacy-start
            key = ({ modo: "mode", repliegue: "collapse", reiniciar: "reset", copiar: "copy" })[key] ?? key;
            // lang-check: legacy-end
            const ok = key === "mode" ? A.setBarMode(profile, value) : key === "collapse" ? A.setBarCollapse(profile, value) : key === "reset" ? A.resetBar(profile) : key === "copy" ? A.copyBar(value, profile) : false;
            if (!ok)
                return `usage: profile <${A.barProfiles.join("|")}> <mode ${A.barModes.join("|")}|collapse ${A.barCollapses.join("|")}|reset -|copy PROFILE> -> ${A.lastError}`; // i18n: no
            return `${A.describeBars()}\n${root.describeBar()}`;
        }
        // Turns a piece of a profile on or off.
        function piece(profile: string, name: string, on: bool): string {
            if (!Services.Settings.setBarPiece(profile, name, on))
                return Services.Settings.lastError;
            return Services.Settings.describeBars();
        }
        // Moves a piece of a profile (-1 to the left, 1 to the right; the
        // time does not move).
        function move(profile: string, name: string, delta: int): string {
            if (!Services.Settings.moveBarPiece(profile, name, delta))
                return Services.Settings.lastError;
            return Services.Settings.describeBars();
        }
        // The main monitor ("-" = that of SHELL_MAIN_OUTPUT).
        function main(name: string): string {
            Services.Settings.setMainOutput(name === "-" ? "" : name);
            return Services.Settings.describeBars();
        }
        // Forces "a window crosses the pill" (yes, no or auto).
        function covered(name: string): string {
            // lang-check: legacy-start
            name = ({ si: "yes", "sí": "yes" })[name] ?? name; // i18n: no
            // lang-check: legacy-end
            if (!Bar.cover(name))
                return "usage: covered <yes|no|auto>"; // i18n: no
            return root.describeBar();
        }
        // Like Super held (true) or released (false): the bars peek
        // out on all three monitors.
        function peek(on: string): string {
            // lang-check: legacy-start
            const v = { "true": true, "1": true, yes: true, si: true, "sí": true, "false": false, "0": false, no: false }[on]; // i18n: no
            // lang-check: legacy-end
            if (v === undefined)
                return "usage: peek <true|false>"; // i18n: no
            Bar.peek(v);
            return root.describeBar();
        }
        // Shows the volume OSD without touching the volume.
        function volume(): string {
            Bar.showVolume();
            return root.describeBar();
        }
        // Shows the microphone OSD without touching mute.
        function mic(): string {
            Bar.showMic();
            return root.describeBar();
        }
        // The glance of the main pill, as if the workspace had changed,
        // without touching Hyprland.
        function glance(): string {
            loader.item?.a?.glance();
            return root.describeBar();
        }
        function status(): string {
            return root.describeBar();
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

    // The gamer mode of the pill (Services.Gamer): force it or detect it
    // again, without touching Hyprland.
    IpcHandler {
        target: "gamer"

        function mode(name: string): string {
            if (!Services.Gamer.setMode(name))
                return "usage: mode <auto|on|off>"; // i18n: no
            return Services.Gamer.describe();
        }
        // Looks again now (the hypr-perf-mode file and the blur).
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
            // The focused one walks the windows of the active one (and goes
            // through the "+N").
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
            // The A of the main monitor (the one that measures and writes to
            // Bar).
            readonly property BarA a: pills.instances.find(w => w.main) ?? null

            function byName(name: string): BarWindow {
                return name === "a" ? a : name === "b" ? b : name === "c" ? c : null;
            }
            function byScreen(name: string): BarA {
                return pills.instances.find(w => w.screen.name === name) ?? a;
            }
            // The A of the main one: where the clock center is (and the
            // monitor's), how many empty ones the balancer added, the visible
            // pill and the tray. `pillDrift` is the farthest the glass center
            // was from the monitor center on any animated frame since the last
            // `hover`, `spam` or `tray` (it has to stay 0); `leftHalf` /
            // `rightHalf`, what the glass measures on each side of the center,
            // and `clockShift`, how much the time is shifted.
            function describeA(): string {
                return `captions=[${Services.Captions.describe()} button=${a.subsOn}] clockCenter=${a.clockCenter.toFixed(1)} center=${a.cx.toFixed(1)} clockShift=${(a.clockCenter - a.cx).toFixed(1)} pillDrift=${root.pillDrift.toFixed(2)} leftHalf=${a.pillLeftHalf.toFixed(1)} rightHalf=${a.pillRightHalf.toFixed(1)} fill=${a.fill} trayToEdge=${a.trayToEdge.toFixed(1)} wsToEdge=${a.wsToEdge.toFixed(1)} pill=${a.pillW.toFixed(1)} trayX=${a.trayX.toFixed(1)} bellX=${a.bellX.toFixed(1)} trayOpen=${a.trayOpen} trayOpens=${a.trayOpens}`;
            }
            function toggleTray() {
                a.trayOpen = !a.trayOpen;
            }
            // The open picker, if there is one; otherwise that of the main
            // one.
            function picker(): OutputPicker {
                return (pills.instances.find(w => w.picker.open) ?? a).picker;
            }
            // That of the focused monitor (Launcher.focusedOutput, the
            // same criterion as the launcher and the power menu).
            function focusedPicker(): OutputPicker {
                return byScreen(Launcher.focusedOutput()).picker;
            }
            function closePickers() {
                for (const w of pills.instances)
                    w.picker.open = false;
            }
            // The open calendar, if there is one; otherwise that of the main
            // one.
            function calendar(): Calendar {
                return (pills.instances.find(w => w.calendarOn) ?? a).calendar;
            }
            function focusedCalendar(): Calendar {
                return byScreen(Launcher.focusedOutput()).calendar;
            }
            function closeCalendars() {
                for (const w of pills.instances)
                    w.calendar.open = false;
            }
            function setTray(open: bool) {
                a.trayOpen = open;
            }
            // The open tray menu, if there is one; otherwise that of
            // the main one.
            function trayMenu(): TrayMenu {
                return (pills.instances.find(w => w.trayMenuOn) ?? a).trayMenu;
            }
            function closeTrayMenus() {
                for (const w of pills.instances)
                    w.trayMenu.close();
            }
            // The open window menu, if there is one; otherwise that
            // of the main one.
            function windowMenu(): WindowMenu {
                return (pills.instances.find(w => w.windowMenuOn) ?? a).windowMenu;
            }
            function mainWindowMenu(): WindowMenu {
                return a.windowMenu;
            }
            // The pill showing window `address` (null if none).
            function windowMenuFor(address: string): var {
                if (address === "")
                    return null;
                return pills.instances.find(w => w.workspaces.menuZone(address) !== null) ?? null;
            }
            function windowAddresses(): var {
                let out = [];
                for (const w of pills.instances)
                    for (const it of w.wsItems)
                        out = out.concat(it.windows.map(x => x.address));
                return out;
            }
            function closeWindowMenus() {
                for (const w of pills.instances)
                    w.windowMenu.close();
            }
            FrameAnimation {
                running: a?.animating ?? false
                onTriggered: root.pillDrift = Math.max(root.pillDrift, Math.abs(a.pillCenter - a.cx))
            }
            // The pills of the other monitors of A, one per monitor: what is
            // reserved, the screen width, the gap with each edge (left,
            // right and top), in logical pixels, and whether it is revealed
            // or collapsed.
            function describeSides(): string {
                return pills.instances.filter(w => !w.main).map(w => `${w.screen.name}:${w.exclusiveZone}[width=${w.width} left=${w.restRect.x.toFixed(1)} right=${(w.width - w.restRect.x - w.restRect.width).toFixed(1)} top=${w.restRect.y} pill=${w.restRect.width.toFixed(1)}x${w.restRect.height.toFixed(1)} revealed=${w.revealed} covered=${w.covered} collapsed=${w.collapsed} glance=${w.glancing} glances=${w.glances}]`).join(" ");
            }

            // It is not called `fake`: inside the Variants delegate that name
            // would be the `fake` property of BarA itself (binding loop).
            FakeData {
                id: fakeData
            }

            // The A: the same pill on each monitor (Ferox's request
            // 2026-10-07). The one of the main (`main`) is the one that
            // measures, writes to Bar and the only one taking the pin and the
            // fake workspaces of `wsspam`.
            Variants {
                id: pills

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
