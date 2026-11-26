pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.motion
import qs.theme
import qs.i18n

// Lo que se elige en la Configuración (configuracion/) y tiene que durar:
// el acento y qué se ve en la pastilla de la barra. Vive en
// ~/.config/shell/ajustes.json (SHELL_AJUSTES lo apunta a otro archivo: una
// instancia de prueba no pisa lo de Ferox). Sin archivo, todo como siempre.
//
// El acento se aplica a Theme.accent; vacío es el de Theme (el neutro
// provisorio, hasta que salga del wallpaper). Las pastillas: cada pieza de
// la pastilla A que se puede sacar; la hora y la fecha no (CLAUDE.md §4:
// siempre visibles). Los comportamientos: lo que hace el shell y se puede
// apagar (por ahora, Super asoma la pastilla). El monitor principal, el de
// las notificaciones y la barra de cada perfil (principal y laterales): orden, piezas, modo y
// repliegue. Y los de la sección Comportamiento (`generalSpec`): vistazo,
// aviso de volumen, ruedita, hover, notificaciones, no molestar y autolock.
Singleton {
    id: root

    function _env(name: string, legacy: string): string {
        const v = Quickshell.env(name);
        if (v !== undefined && v !== null && v !== "")
            return v;
        // lang-check: legacy-start
        const old = Quickshell.env(legacy);
        return old !== undefined && old !== null ? old : "";
        // lang-check: legacy-end
    }

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/shell"
    readonly property string _envPath: _env("SHELL_SETTINGS", "SHELL_AJUSTES") // lang-check: no
    readonly property string path: _envPath || configDir + "/settings.json"
    readonly property string _legacyPath: configDir + "/ajustes.json" // lang-check: no
    property bool _legacyTried: false

    // "#rrggbb", o "" = el de Theme.
    property string accent: ""
    // "wallpaper": el acento sigue al color dominante del fondo del principal
    // (fondo/Acento lo escribe en `wallAccent`); "manual": el de `accent`.
    // Elegir un color (muestra, gotero, rueda) pasa a manual (Ferox
    // 2026-11-10). Sin la clave en el archivo, "fondo".
    property string accentMode: "wallpaper"
    property string wallAccent: ""
    readonly property bool followsWall: accentMode === "wallpaper"

    // El idioma de la interfaz (qs.i18n): "en" (por defecto) o "es". Se
    // guarda en "idioma" de ajustes.json y se aplica a I18n.lang en vivo.
    property string language: "en"
    function setLanguage(code: string): bool {
        if (I18n.languages.indexOf(code) < 0) {
            lastError = `no hay idioma ${code} (${I18n.languages.join(", ")})`; // i18n: no
            return false;
        }
        lastError = "";
        language = code;
        save();
        return true;
    }
    Binding {
        target: I18n
        property: "lang"
        value: root.language
        when: !root._env("SHELL_LANGUAGE", "SHELL_IDIOMA") // lang-check: no
    }

    // Las piezas de la pastilla que se pueden sacar, en el orden en que se
    // ven (de izquierda a derecha), con su nombre para la Configuración.
    readonly property var pillNames: ["workspaces", "notebook", "caffeine", "tray", "bell", "weather", "battery", "volume", "captions", "settings", "power"]
    readonly property var pillLabels: ({
            workspaces: I18n.tr("Workspaces"),
            notebook: I18n.tr("Laptop battery"),
            caffeine: I18n.tr("Caffeine mode"),
            tray: I18n.tr("Background apps"),
            bell: I18n.tr("Notifications"),
            weather: I18n.tr("Weather"),
            battery: I18n.tr("Battery"),
            volume: I18n.tr("Volume"),
            captions: I18n.tr("Live captions"),
            settings: I18n.tr("Settings"),
            power: I18n.tr("Power")
        })
    readonly property var pillDetails: ({
            workspaces: I18n.tr("The desktops and their windows"),
            notebook: I18n.tr("This machine's, next to the date (hidden without a battery); click: the power profile"),
            caffeine: I18n.tr("Caffeine mode button (the cup, next to the controls): click turns it on or off with the last duration, right click changes the duration; when on, it shows the time left even at rest"),
            tray: I18n.tr("The system tray, with its arrow"),
            bell: I18n.tr("The bell (without it, the panel opens with ipc call notifs)"),
            weather: I18n.tr("The weather outside (icon and degrees) next to the time; click: the hourly forecast. Split pill only"),
            battery: I18n.tr("The battery of the mouse or another wireless device, on hover"),
            volume: I18n.tr("The volume control, on hover"),
            captions: I18n.tr("Turns live captions on and off (Alt+T), on hover; hidden if the script isn't installed"),
            settings: I18n.tr("The gear that opens Settings, on hover"),
            power: I18n.tr("The power button, on hover")
        })
    // nombre → visible; lo que falta es visible.
    property var pills: ({})
    function pill(name: string): bool {
        return pills[name] !== false;
    }
    readonly property bool workspaces: pill("workspaces")
    readonly property bool tray: pill("tray")
    readonly property bool bell: pill("bell")
    readonly property bool volume: pill("volume")
    readonly property bool settings: pill("settings")
    readonly property bool power: pill("power")

    // Comportamientos que se pueden apagar (Ferox 2026-10-09: cada uno se le
    // pregunta antes de agregarlo). nombre → prendido; lo que falta va con
    // su valor de siempre (behaviorDefaults).
    readonly property var behaviorNames: ["superPeek"]
    readonly property var behaviorDefaults: ({
            superPeek: true
        })
    readonly property var behaviorLabels: ({
            superPeek: I18n.tr("Holding Super unfolds the pill")
        })
    readonly property var behaviorDetails: ({
            superPeek: I18n.tr("With Super held it looks like the mouse is over it, on every display")
        })
    property var behaviors: ({})
    function behavior(name: string): bool {
        const v = behaviors[name];
        return typeof v === "boolean" ? v : (behaviorDefaults[name] ?? false);
    }
    readonly property bool superPeek: behavior("superPeek")

    // El monitor principal (decidido 2026-10-09: se elige en la
    // Configuración): el de la rayita y lo que vive en uno solo. "" = el de
    // SHELL_MAIN_OUTPUT (run.sh) o, sin él, la primera salida.
    property string mainOutput: ""
    // Dónde salen las notificaciones (Ferox 2026-10-09: aparte del
    // principal). "" = en el principal, lo siga a donde vaya.
    property string notifOutput: ""

    // El efecto del cursor al pasar de un monitor a otro (cursorfx/, tarjeta
    // "Cursor entre monitores" de Comportamiento; Ferox 2026-10-21). Modo,
    // color ("white", "accent" o un "#rrggbb"), intensidad y tamaño de 0 a
    // 100, y la duración en % (50 a 300, 100 = la de hoy). Se guarda en "cursor" de ajustes.json.
    readonly property var cursorModes: ["seam", "membrane", "mixed", "ripple", "off"]
    readonly property var cursorModeLabels: ({
            seam: I18n.tr("Seam"),
            membrane: I18n.tr("Membrane"),
            mixed: I18n.tr("Seam + Membrane"),
            ripple: I18n.tr("Ripple"),
            off: I18n.tr("Off")
        })
    property string cursorMode: "seam"
    property string cursorColor: "white"
    property int cursorIntensity: 50
    property int cursorSize: 50
    // Cuánto dura el efecto, en % de lo de hoy (Motion.cursorDurationMin a Max).
    property int cursorDuration: Motion.cursorDurationDefault
    // El principal en uso: el elegido si está conectado; si no, el de
    // SHELL_MAIN_OUTPUT; si tampoco está, el primero. Los demás, los
    // laterales (los del perfil "side").
    readonly property string mainScreenName: {
        const names = Quickshell.screens.map(s => s.name);
        const env = Quickshell.env("SHELL_MAIN_OUTPUT") || "";
        return names.indexOf(mainOutput) >= 0 ? mainOutput : names.indexOf(env) >= 0 ? env : (names[0] ?? env);
    }
    readonly property var lateralScreenNames: Quickshell.screens.map(s => s.name).filter(n => n !== mainScreenName)

    // La barra por perfil (Ferox 2026-10-09): la pastilla del principal y la
    // de los laterales se configuran por separado. Cada perfil tiene el
    // orden de las piezas de izquierda a derecha (la hora va siempre en el
    // centro del monitor: lo que está antes queda a su izquierda), cuáles se
    // ven, el modo (flotante: no reserva y se repliega si una ventana la
    // cruza; reservada: siempre a la vista, reserva su franja con la mitad
    // de gaps_out; muesca: pegada arriba, reserva su alto) y a qué se
    // repliega en flotante (la rayita, la compacta o nada). Lo que falta va
    // como siempre: el principal flotante con la rayita (o SHELL_BARRA y
    // SHELL_BARRA_REPLIEGUE), los laterales reservando. Una pieza sin valor
    // en el perfil sigue a `pills` (lo de antes, para los dos).
    readonly property var barProfiles: ["main", "side"]
    readonly property var barProfileLabels: ({
            main: I18n.tr("Main"),
            side: I18n.tr("Side")
        })
    readonly property var barModes: ["floating", "reserved", "notch"]
    readonly property var barCollapses: ["line", "compact", "none"]
    // Las baterías de los periféricos, del lado de los workspaces (Ferox
    // 2026-11-15: los dos lados parejos, la pastilla centrada).
    readonly property var barOrderDefault: ["battery", "workspaces", "clock", "notebook", "tray", "bell", "weather", "volume", "caffeine", "captions", "settings", "power"]
    // lang-check: legacy-start
    // Names and values from before the rename: old files, IPC arguments and
    // SHELL_* values are still accepted and translated on the way in.
    readonly property var _oldPiece: ({ cafeina: "caffeine", bandeja: "tray", campanita: "bell", clima: "weather", bateria: "battery", volumen: "volume", subtitulos: "captions", ajustes: "settings", apagado: "power", reloj: "clock" })
    readonly property var _oldProfile: ({ principal: "main", laterales: "side" })
    readonly property var _oldBarMode: ({ flotante: "floating", reservada: "reserved", muesca: "notch" })
    readonly property var _oldBarCollapse: ({ rayita: "line", compacta: "compact", nada: "none" })
    readonly property var _oldCursorMode: ({ costura: "seam", membrana: "membrane", mixto: "mixed", onda: "ripple", apagado: "off" })
    readonly property var _oldCursorColor: ({ blanco: "white", acento: "accent" })
    readonly property var _oldGeneralKey: ({ pantallaMinutos: "screenOffMinutes", pantallaAtenuar: "screenDim" })
    function normPiece(v: var): var {
        return _oldPiece[v] ?? v;
    }
    function normProfile(v: var): var {
        return _oldProfile[v] ?? v;
    }
    function normBarMode(v: var): var {
        return _oldBarMode[v] ?? v;
    }
    function normBarCollapse(v: var): var {
        return _oldBarCollapse[v] ?? v;
    }
    function normCursorMode(v: var): var {
        return _oldCursorMode[v] ?? v;
    }
    function normCursorColor(v: var): var {
        return _oldCursorColor[v] ?? v;
    }
    function normSetting(v: var): var {
        return _oldGeneralKey[v] ?? v;
    }
    // `obj` read by the new name, or else by the old one.
    function _pick(obj: var, map: var, name: string): var {
        return obj[name] !== undefined ? obj[name] : obj[Object.keys(map).find(k => map[k] === name) ?? name];
    }
    function _barModeFromEnv(): string {
        const v = normBarMode(_env("SHELL_BAR_MODE", "SHELL_BARRA"));
        return barModes.indexOf(v) >= 0 ? v : "floating";
    }
    function _barCollapseFromEnv(): string {
        const v = normBarCollapse(_env("SHELL_BAR_COLLAPSE", "SHELL_BARRA_REPLIEGUE"));
        return barCollapses.indexOf(v) >= 0 ? v : "line";
    }
    // lang-check: legacy-end
    readonly property var barDefaults: ({
            main: {
                mode: _barModeFromEnv(),
                collapse: _barCollapseFromEnv()
            },
            side: {
                mode: "reserved",
                collapse: "line"
            }
        })
    // perfil → { order, pieces, mode, collapse }, todo opcional.
    property var bars: ({})
    function barPiece(profile: string, name: string): bool {
        if (name === "clock")
            return true;
        const v = bars[profile]?.pieces?.[name];
        if (typeof v === "boolean")
            return v;
        // Los subtítulos son de la pastilla del principal (Ferox 2026-11-15):
        // en las laterales arrancan apagados, hasta que se prendan en la Configuración.
        if (profile === "side" && name === "captions" && pills[name] !== true)
            return false;
        return pill(name);
    }
    // El orden guardado, sin repetidos ni nombres raros; lo que falta entra
    // en su lugar de siempre.
    function barOrder(profile: string): var {
        const saved = bars[profile]?.order;
        const out = Array.isArray(saved) ? saved.filter((n, i) => barOrderDefault.indexOf(n) >= 0 && saved.indexOf(n) === i) : [];
        for (let i = 0; i < barOrderDefault.length; i++) {
            const n = barOrderDefault[i];
            if (out.indexOf(n) < 0)
                out.splice(Math.min(i, out.length), 0, n);
        }
        return out;
    }
    function barMode(profile: string): string {
        const v = bars[profile]?.mode;
        return barModes.indexOf(v) >= 0 ? v : (barDefaults[profile]?.mode ?? "floating");
    }
    function barCollapse(profile: string): string {
        const v = bars[profile]?.collapse;
        return barCollapses.indexOf(v) >= 0 ? v : (barDefaults[profile]?.collapse ?? "line");
    }
    function _setBar(profile: string, key: string, value: var): bool {
        profile = normProfile(profile);
        if (barProfiles.indexOf(profile) < 0) {
            lastError = `no hay perfil ${profile} (${barProfiles.join(", ")})`; // i18n: no
            return false;
        }
        lastError = "";
        const next = Object.assign({}, bars);
        next[profile] = Object.assign({}, next[profile] ?? {});
        next[profile][key] = value;
        bars = next;
        save();
        return true;
    }
    function setBarPiece(profile: string, name: string, on: bool): bool {
        profile = normProfile(profile);
        name = normPiece(name);
        if (pillNames.indexOf(name) < 0) {
            lastError = `no hay pieza ${name} (${pillNames.join(", ")})`; // i18n: no
            return false;
        }
        const piezas = Object.assign({}, bars[profile]?.pieces ?? {});
        piezas[name] = on;
        return _setBar(profile, "pieces", piezas);
    }
    // Mueve una pieza `delta` lugares (-1 a la izquierda, 1 a la derecha);
    // la hora no se mueve, se salta: pasar por ella es cambiar de lado.
    function moveBarPiece(profile: string, name: string, delta: int): bool {
        profile = normProfile(profile);
        name = normPiece(name);
        const order = barOrder(profile);
        const from = order.indexOf(name);
        if (from < 0 || name === "clock") {
            lastError = `no hay pieza ${name} para mover`; // i18n: no
            return false;
        }
        const to = Math.max(0, Math.min(order.length - 1, from + delta));
        if (to === from)
            return true;
        order.splice(from, 1);
        order.splice(to, 0, name);
        return _setBar(profile, "order", order);
    }
    function setBarOrder(profile: string, order: var): bool {
        order = order.map(n => normPiece(n));
        return _setBar(profile, "order", order);
    }
    function setBarMode(profile: string, mode: string): bool {
        mode = normBarMode(mode);
        if (barModes.indexOf(mode) < 0) {
            lastError = `no hay modo ${mode} (${barModes.join(", ")})`; // i18n: no
            return false;
        }
        return _setBar(profile, "mode", mode);
    }
    function setBarCollapse(profile: string, collapse: string): bool {
        collapse = normBarCollapse(collapse);
        if (barCollapses.indexOf(collapse) < 0) {
            lastError = `no hay repliegue ${collapse} (${barCollapses.join(", ")})`; // i18n: no
            return false;
        }
        return _setBar(profile, "collapse", collapse);
    }
    // Copia las piezas y el orden de un perfil a otro (Ferox 2026-10-09:
    // "Copiar del principal"), tal como se ven ahora; la forma (modo y
    // repliegue) queda la de cada uno.
    function copyBar(from: string, to: string): bool {
        from = normProfile(from);
        to = normProfile(to);
        if (barProfiles.indexOf(from) < 0 || barProfiles.indexOf(to) < 0) {
            lastError = `no hay perfil ${barProfiles.indexOf(from) < 0 ? from : to} (${barProfiles.join(", ")})`; // i18n: no
            return false;
        }
        lastError = "";
        const piezas = {};
        for (const n of pillNames)
            piezas[n] = barPiece(from, n);
        const next = Object.assign({}, bars);
        next[to] = Object.assign({}, next[to] ?? {}, {
            order: barOrder(from),
            pieces: piezas
        });
        bars = next;
        save();
        return true;
    }
    // Vuelve el perfil a lo de siempre.
    function resetBar(profile: string): bool {
        profile = normProfile(profile);
        if (barProfiles.indexOf(profile) < 0)
            return false;
        const next = Object.assign({}, bars);
        delete next[profile];
        bars = next;
        save();
        return true;
    }
    function setMainOutput(name: string): bool {
        lastError = "";
        mainOutput = name;
        save();
        return true;
    }
    function setNotifOutput(name: string): bool {
        lastError = "";
        notifOutput = name;
        save();
        return true;
    }
    function setCursorMode(mode: string): bool {
        mode = normCursorMode(mode);
        if (cursorModes.indexOf(mode) < 0) {
            lastError = `modo inválido: ${mode} (${cursorModes.join(", ")})`; // i18n: no
            return false;
        }
        lastError = "";
        cursorMode = mode;
        save();
        return true;
    }
    function setCursorColor(color: string): bool {
        color = normCursorColor(color);
        if (color !== "white" && color !== "accent" && !validAccent(color)) {
            lastError = `color inválido: ${color} (white, accent o #rrggbb)`; // i18n: no
            return false;
        }
        lastError = "";
        cursorColor = color.toLowerCase();
        save();
        return true;
    }
    function setCursorIntensity(v: int): bool {
        if (!Number.isInteger(v) || v < 0 || v > 100) {
            lastError = "intensidad: un entero de 0 a 100"; // i18n: no
            return false;
        }
        lastError = "";
        cursorIntensity = v;
        save();
        return true;
    }
    function setCursorSize(v: int): bool {
        if (!Number.isInteger(v) || v < 0 || v > 100) {
            lastError = "tamaño: un entero de 0 a 100"; // i18n: no
            return false;
        }
        lastError = "";
        cursorSize = v;
        save();
        return true;
    }
    function setCursorDuration(v: int): bool {
        if (!Number.isInteger(v) || v < Motion.cursorDurationMin || v > Motion.cursorDurationMax) {
            lastError = `duración: un entero de ${Motion.cursorDurationMin} a ${Motion.cursorDurationMax} (%)`; // i18n: no
            return false;
        }
        lastError = "";
        cursorDuration = v;
        save();
        return true;
    }
    function describeBars(): string {
        return barProfiles.map(p => `${p}=[${barOrder(p).map(n => barPiece(p, n) ? n : `-${n}`).join(" ")}] modo=${barMode(p)} repliegue=${barCollapse(p)}`).join(" ") + ` principal=${mainOutput || "-"} enUso=${mainScreenName} laterales=${lateralScreenNames.join(",") || "-"}`;
    }

    // La sección "Comportamiento" (Ferox 2026-10-09): cómo se porta el
    // shell, cada uno con su valor de siempre. Aparte de `behaviors` (los de
    // la sección Barra). Se guardan en "comportamiento" de ajustes.json; lo
    // que falta va con su `def`. `kind` "bool" es un interruptor; "int", un
    // paso a paso por `steps` entre `min` y `max` (el IPC acepta cualquier
    // entero del rango).
    readonly property var generalSpec: [
        {
            name: "glance",
            kind: "bool",
            def: true,
            label: I18n.tr("Glance when switching workspaces"),
            detail: I18n.tr("The main display's line turns into the pill for a moment, also when switching displays")
        },
        {
            name: "volumeOsd",
            kind: "bool",
            def: true,
            label: I18n.tr("Volume indicator"),
            detail: I18n.tr("The bar shows the level when the volume or the mic mute changes")
        },
        {
            name: "wheelVolume",
            kind: "bool",
            def: true,
            label: I18n.tr("Scrolling over the bar changes the volume"),
            detail: I18n.tr("On every display, with the mouse over the pill")
        },
        {
            name: "hoverReveal",
            kind: "bool",
            def: true,
            label: I18n.tr("Hovering unfolds the pill"),
            detail: I18n.tr("On the main display. When off, Super unfolds it")
        },
        {
            name: "notifSeconds",
            kind: "int",
            def: Motion.notifHoldMs / 1000,
            min: 2,
            max: 60,
            steps: [2, 3, 4, 5, 6, 8, 10, 15, 20, 30, 60],
            unit: "s",
            label: I18n.tr("Minimum time each notification stays"),
            detail: I18n.tr("Long ones stay longer; critical ones don't go away on their own; hovering pauses them")
        },
        {
            name: "notifSound",
            kind: "bool",
            def: false,
            label: I18n.tr("Sound when a notification arrives"),
            detail: I18n.tr("A system sound; silent with Do not disturb")
        },
        {
            name: "dndAtStart",
            kind: "bool",
            def: false,
            label: I18n.tr("Start in Do not disturb"),
            detail: I18n.tr("When the shell starts; critical ones still come through")
        },
        {
            name: "autolockMinutes",
            kind: "int",
            def: 30,
            min: 0,
            max: 240,
            steps: [0, 5, 10, 15, 20, 30, 45, 60, 90, 120, 240],
            unit: "min",
            label: I18n.tr("Auto-lock"),
            detail: I18n.tr("When idle; never suspends or turns off screens")
        },
        // Apagado de la pantalla sin uso (Ferox 2026-11-15, sección Pantalla
        // y energía): lo cumple services/Reposo en la máquina sin presencia
        // (la notebook); en la PC manda el modo ausente (Services.Presencia).
        {
            name: "screenOffMinutes",
            kind: "int",
            def: 10,
            min: 0,
            max: 240,
            steps: [0, 1, 2, 3, 5, 10, 15, 20, 30, 45, 60, 90, 120],
            unit: "min",
            label: I18n.tr("Turn off the screen"),
            detail: I18n.tr("When idle. A fullscreen video holds it off")
        },
        {
            name: "screenDim",
            kind: "bool",
            def: false,
            label: I18n.tr("Dim before turning off"),
            detail: I18n.tr("It darkens a minute before; touch anything to bring it back")
        },
        // Pantalla (Ferox 2026-11-10): vienen apagados y solo se prenden a
        // mano; services/Pantalla los aplica con la matriz de color.
        {
            name: "nightLight",
            kind: "bool",
            def: false,
            label: I18n.tr("Night light"),
            detail: I18n.tr("Warmer colors on every screen")
        },
        {
            name: "nightIntensity",
            kind: "int",
            def: 50,
            min: 10,
            max: 100,
            steps: [10, 20, 30, 40, 50, 60, 70, 80, 90, 100],
            unit: "%",
            label: I18n.tr("Night light intensity"),
            detail: I18n.tr("100 % is a warm lamp (2700 K)")
        },
        {
            name: "grayscale",
            kind: "bool",
            def: false,
            label: I18n.tr("Grayscale"),
            detail: I18n.tr("Removes color from the screens; combines with night light")
        },
        {
            name: "grayIntensity",
            kind: "int",
            def: 100,
            min: 10,
            max: 100,
            steps: [10, 20, 30, 40, 50, 60, 70, 80, 90, 100],
            unit: "%",
            label: I18n.tr("Grayscale intensity"),
            detail: I18n.tr("100 % is black and white")
        }
    ]
    readonly property var generalNames: generalSpec.map(g => g.name)
    function spec(name: string): var {
        return generalSpec.find(g => g.name === name) ?? null;
    }
    // nombre → valor; lo que falta va con su `def`.
    property var general: ({})
    function setting(name: string): var {
        const g = spec(name);
        const v = general[name];
        return g && _validSetting(g, v) ? v : g?.def;
    }
    function _validSetting(g: var, v: var): bool {
        if (g.kind === "bool")
            return typeof v === "boolean";
        return typeof v === "number" && Number.isInteger(v) && v >= g.min && v <= g.max;
    }
    readonly property bool glance: setting("glance")
    readonly property bool volumeOsd: setting("volumeOsd")
    readonly property bool wheelVolume: setting("wheelVolume")
    readonly property bool hoverReveal: setting("hoverReveal")
    readonly property int notifSeconds: setting("notifSeconds")
    readonly property bool notifSound: setting("notifSound")
    readonly property bool dndAtStart: setting("dndAtStart")
    readonly property int autolockMinutes: setting("autolockMinutes")

    // Ya se leyó ajustes.json (o no existe): lo que se aplica una sola vez
    // al arrancar (No molestar) lo espera.
    property bool ready: false

    property int saves: 0
    property string lastError: ""

    function validAccent(hex: string): bool {
        return /^#[0-9a-fA-F]{6}$/.test(hex);
    }
    function setAccent(hex: string): bool {
        if (hex !== "" && !validAccent(hex)) {
            lastError = `color inválido: ${hex}`; // i18n: no
            return false;
        }
        lastError = "";
        accent = hex.toLowerCase();
        accentMode = "manual";
        save();
        return true;
    }
    function setFollowWall(on: bool) {
        accentMode = on ? "wallpaper" : "manual";
        save();
    }
    function setPill(name: string, on: bool): bool {
        name = normPiece(name);
        if (pillNames.indexOf(name) < 0) {
            lastError = `no hay pastilla ${name} (${pillNames.join(", ")})`; // i18n: no
            return false;
        }
        lastError = "";
        const next = Object.assign({}, pills);
        next[name] = on;
        pills = next;
        // Lo de antes vale para los dos perfiles: se borra lo propio.
        const bs = Object.assign({}, bars);
        for (const p of barProfiles) {
            if (bs[p]?.pieces?.[name] === undefined)
                continue;
            bs[p] = Object.assign({}, bs[p]);
            bs[p].pieces = Object.assign({}, bs[p].pieces);
            delete bs[p].pieces[name];
        }
        bars = bs;
        save();
        return true;
    }

    function setBehavior(name: string, on: bool): bool {
        if (behaviorNames.indexOf(name) < 0) {
            lastError = `no hay comportamiento ${name} (${behaviorNames.join(", ")})`; // i18n: no
            return false;
        }
        lastError = "";
        const next = Object.assign({}, behaviors);
        next[name] = on;
        behaviors = next;
        save();
        return true;
    }

    function setSetting(name: string, value: var): bool {
        name = normSetting(name);
        const g = spec(name);
        if (!g) {
            lastError = `no hay ajuste ${name} (${generalNames.join(", ")})`; // i18n: no
            return false;
        }
        if (!_validSetting(g, value)) {
            lastError = g.kind === "bool" ? `${name}: true o false` : `${name}: un entero de ${g.min} a ${g.max}`; // i18n: no
            return false;
        }
        lastError = "";
        const next = Object.assign({}, general);
        next[name] = value;
        general = next;
        save();
        return true;
    }
    // El siguiente valor de un "int" en sus `steps` (dir 1 o -1), desde el
    // actual aunque no sea uno de ellos.
    function stepSetting(name: string, dir: int): bool {
        name = normSetting(name);
        const g = spec(name);
        if (!g || g.kind !== "int")
            return false;
        const v = setting(name);
        const list = dir > 0 ? g.steps.filter(s => s > v) : g.steps.filter(s => s < v).reverse();
        return list.length > 0 && setSetting(name, list[0]);
    }

    function describe(): string {
        return `idioma=${language} acento=${accent || "por defecto"} modo=${accentMode} fondo=${wallAccent || "-"} tema=${String(Theme.accent)} pastillas=${pillNames.map(n => `${n}:${pill(n) ? "on" : "off"}`).join(",")} comportamiento=${behaviorNames.map(n => `${n}:${behavior(n) ? "on" : "off"}`).join(",")} general=${generalNames.map(n => `${n}:${setting(n)}`).join(",")} cursor=${cursorMode}/${cursorColor}/${cursorIntensity}/${cursorSize}/${cursorDuration} barras=${describeBars()} archivo=${path} guardados=${saves} error=${lastError || "-"}`; // i18n: no
    }

    // El acento cambia con un fundido de color (Motion.standard), no de
    // golpe: todo lo que lo usa se cruza junto.
    property color accentShown: followsWall && validAccent(wallAccent) ? wallAccent : validAccent(accent) ? accent : Theme.accentDefault
    Behavior on accentShown {
        enabled: !root._snap

        ColorAnimation {
            duration: Motion.standard
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Motion.curveEnter
        }
    }
    Binding {
        target: Theme
        property: "accent"
        value: root.validAccent(root.preview) ? root.preview : root.accentShown
    }

    // `preview`: el color que se está arrastrando en la rueda de Colores.
    // Se ve en todo el shell en vivo, sin fundido (sigue al mouse 1:1) y sin
    // guardarse. commitPreview lo guarda sin fundido (ya se está viendo) y
    // lo vacía.
    property string preview: ""
    property bool _snap: false
    function commitPreview(): bool {
        if (!validAccent(preview))
            return false;
        _snap = true;
        const ok = setAccent(preview);
        _snap = false;
        preview = "";
        return ok;
    }

    function parse(text: string) {
        let data = null;
        try {
            data = JSON.parse(text);
        } catch (e) {
            console.warn("Settings: broken settings.json:", e);
            return;
        }
        accent = typeof data.accent === "string" && validAccent(data.accent) ? data.accent.toLowerCase() : "";
        // lang-check: legacy-start
        const rawAccentMode = data.accentMode ?? data.acentoModo;
        accentMode = rawAccentMode === "manual" ? "manual" : "wallpaper";
        const rawLang = data.language ?? data.idioma;
        // lang-check: legacy-end
        language = I18n.languages.indexOf(rawLang) >= 0 ? rawLang : "en";
        const next = {};
        if (data.pills && typeof data.pills === "object")
            for (const n of pillNames) {
                const val = _pick(data.pills, _oldPiece, n);
                if (typeof val === "boolean")
                    next[n] = val;
            }
        pills = next;
        const beh = {};
        if (data.behaviors && typeof data.behaviors === "object")
            for (const n of behaviorNames)
                if (typeof data.behaviors[n] === "boolean")
                    beh[n] = data.behaviors[n];
        behaviors = beh;
        mainOutput = typeof data.mainOutput === "string" ? data.mainOutput : "";
        notifOutput = typeof data.notifOutput === "string" ? data.notifOutput : "";
        const cur = data.cursor && typeof data.cursor === "object" ? data.cursor : {};
        // lang-check: legacy-start
        const curMode = normCursorMode(cur.mode ?? cur.modo);
        const curColor = normCursorColor(typeof cur.color === "string" ? cur.color.toLowerCase() : "");
        const curInt = cur.intensity ?? cur.intensidad;
        const curSize = cur.size ?? cur.tamano;
        const curDur = cur.duration ?? cur.duracion;
        // lang-check: legacy-end
        cursorMode = cursorModes.indexOf(curMode) >= 0 ? curMode : "seam";
        cursorColor = curColor === "white" || curColor === "accent" || validAccent(curColor) ? curColor : "white";
        cursorIntensity = Number.isInteger(curInt) && curInt >= 0 && curInt <= 100 ? curInt : 50;
        cursorSize = Number.isInteger(curSize) && curSize >= 0 && curSize <= 100 ? curSize : 50;
        cursorDuration = Number.isInteger(curDur) && curDur >= Motion.cursorDurationMin && curDur <= Motion.cursorDurationMax ? curDur : Motion.cursorDurationDefault;
        const bs = {};
        if (data.bars && typeof data.bars === "object")
            for (const p of barProfiles) {
                const b = _pick(data.bars, _oldProfile, p);
                if (!b || typeof b !== "object")
                    continue;
                const one = {};
                // lang-check: legacy-start
                const order = Array.isArray(b.order) ? b.order : b.orden;
                const pieces = b.pieces && typeof b.pieces === "object" ? b.pieces : b.piezas;
                const mode = normBarMode(b.mode ?? b.modo);
                const collapse = normBarCollapse(b.collapse ?? b.repliegue);
                // lang-check: legacy-end
                if (Array.isArray(order))
                    one.order = order.filter(n => typeof n === "string").map(n => normPiece(n));
                if (pieces && typeof pieces === "object") {
                    one.pieces = {};
                    for (const n of pillNames) {
                        const val = _pick(pieces, _oldPiece, n);
                        if (typeof val === "boolean")
                            one.pieces[n] = val;
                    }
                }
                if (barModes.indexOf(mode) >= 0)
                    one.mode = mode;
                if (barCollapses.indexOf(collapse) >= 0)
                    one.collapse = collapse;
                bs[p] = one;
            }
        bars = bs;
        const gen = {};
        // lang-check: legacy-start
        const rawGen = data.general && typeof data.general === "object" ? data.general : data.comportamiento;
        // lang-check: legacy-end
        if (rawGen && typeof rawGen === "object")
            for (const g of generalSpec) {
                const val = _pick(rawGen, _oldGeneralKey, g.name);
                if (_validSetting(g, val))
                    gen[g.name] = val;
            }
        general = gen;
    }
    function save() {
        const payload = {
            accent: accent,
            accentMode: accentMode,
            language: language,
            pills: pills,
            behaviors: behaviors,
            general: general,
            mainOutput: mainOutput,
            bars: bars,
            notifOutput: notifOutput,
            cursor: {
                mode: cursorMode,
                color: cursorColor,
                intensity: cursorIntensity,
                size: cursorSize,
                duration: cursorDuration
            }
        };
        file.setText(JSON.stringify(payload, null, 2) + "\n");
    }

    Process {
        command: ["mkdir", "-p", root.path.slice(0, root.path.lastIndexOf("/")) || "/"]
        running: true
    }
    FileView {
        id: file

        path: root.path
        watchChanges: true
        // Sin archivo todavía no es un error.
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.parse(text());
            root.ready = true;
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound && root._envPath === "" && !root._legacyTried) {
                root._legacyTried = true;
                legacyFile.path = root._legacyPath;
                return;
            }
            root.ready = true;
            if (error !== FileViewError.FileNotFound)
                console.warn("Settings: could not read settings.json:", FileViewError.toString(error));
        }
        onSaved: root.saves += 1
        onSaveFailed: error => console.warn("Settings: could not save settings.json:", FileViewError.toString(error)) // i18n: no
    }
    FileView {
        id: legacyFile

        path: ""
        printErrors: false
        onLoaded: {
            if (path === "")
                return;
            root.parse(text());
            root.save();
            root.ready = true;
        }
        onLoadFailed: error => {
            if (path === "")
                return;
            root.ready = true;
            if (error !== FileViewError.FileNotFound)
                console.warn("Settings: could not read legacy settings:", FileViewError.toString(error)); // i18n: no
        }
    }
}
