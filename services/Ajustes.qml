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

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/shell"
    readonly property string path: Quickshell.env("SHELL_AJUSTES") || configDir + "/ajustes.json"

    // "#rrggbb", o "" = el de Theme.
    property string accent: ""
    // "fondo": el acento sigue al color dominante del fondo del principal
    // (fondo/Acento lo escribe en `wallAccent`); "manual": el de `accent`.
    // Elegir un color (muestra, gotero, rueda) pasa a manual (Ferox
    // 2026-11-10). Sin la clave en el archivo, "fondo".
    property string accentMode: "fondo"
    property string wallAccent: ""
    readonly property bool followsWall: accentMode === "fondo"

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
        when: !Quickshell.env("SHELL_IDIOMA")
    }

    // Las piezas de la pastilla que se pueden sacar, en el orden en que se
    // ven (de izquierda a derecha), con su nombre para la Configuración.
    readonly property var pillNames: ["workspaces", "notebook", "cafeina", "bandeja", "campanita", "clima", "bateria", "volumen", "subtitulos", "ajustes", "apagado"]
    readonly property var pillLabels: ({
            workspaces: I18n.tr("Workspaces"),
            notebook: I18n.tr("Laptop battery"),
            cafeina: I18n.tr("Caffeine mode"),
            bandeja: I18n.tr("Background apps"),
            campanita: I18n.tr("Notifications"),
            clima: I18n.tr("Weather"),
            bateria: I18n.tr("Battery"),
            volumen: I18n.tr("Volume"),
            subtitulos: I18n.tr("Live captions"),
            ajustes: I18n.tr("Settings"),
            apagado: I18n.tr("Power")
        })
    readonly property var pillDetails: ({
            workspaces: I18n.tr("The desktops and their windows"),
            notebook: I18n.tr("This machine's, next to the date (hidden without a battery); click: the power profile"),
            cafeina: I18n.tr("Caffeine mode button (the cup, next to the controls): click turns it on or off with the last duration, right click changes the duration; when on, it shows the time left even at rest"),
            bandeja: I18n.tr("The system tray, with its arrow"),
            campanita: I18n.tr("The bell (without it, the panel opens with ipc call notifs)"),
            clima: I18n.tr("The weather outside (icon and degrees) next to the time; click: the hourly forecast. Split pill only"),
            bateria: I18n.tr("The battery of the mouse or another wireless device, on hover"),
            volumen: I18n.tr("The volume control, on hover"),
            subtitulos: I18n.tr("Turns live captions on and off (Alt+T), on hover; hidden if the script isn't installed"),
            ajustes: I18n.tr("The gear that opens Settings, on hover"),
            apagado: I18n.tr("The power button, on hover")
        })
    // nombre → visible; lo que falta es visible.
    property var pills: ({})
    function pill(name: string): bool {
        return pills[name] !== false;
    }
    readonly property bool workspaces: pill("workspaces")
    readonly property bool bandeja: pill("bandeja")
    readonly property bool campanita: pill("campanita")
    readonly property bool volumen: pill("volumen")
    readonly property bool ajustes: pill("ajustes")
    readonly property bool apagado: pill("apagado")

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
    // color ("blanco", "acento" o un "#rrggbb"), intensidad y tamaño de 0 a
    // 100, y la duración en % (50 a 300, 100 = la de hoy). Se guarda en "cursor" de ajustes.json.
    readonly property var cursorModes: ["costura", "membrana", "mixto", "onda", "apagado"]
    readonly property var cursorModeLabels: ({
            costura: I18n.tr("Seam"),
            membrana: I18n.tr("Membrane"),
            mixto: I18n.tr("Seam + Membrane"),
            onda: I18n.tr("Ripple"),
            apagado: I18n.tr("Off")
        })
    property string cursorMode: "costura"
    property string cursorColor: "blanco"
    property int cursorIntensity: 50
    property int cursorSize: 50
    // Cuánto dura el efecto, en % de lo de hoy (Motion.cursorDurationMin a Max).
    property int cursorDuration: Motion.cursorDurationDefault
    // El principal en uso: el elegido si está conectado; si no, el de
    // SHELL_MAIN_OUTPUT; si tampoco está, el primero. Los demás, los
    // laterales (los del perfil "laterales").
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
    readonly property var barProfiles: ["principal", "laterales"]
    readonly property var barProfileLabels: ({
            principal: I18n.tr("Main"),
            laterales: I18n.tr("Side")
        })
    readonly property var barModes: ["flotante", "reservada", "muesca"]
    readonly property var barCollapses: ["rayita", "compacta", "nada"]
    // Las baterías de los periféricos, del lado de los workspaces (Ferox
    // 2026-11-15: los dos lados parejos, la pastilla centrada).
    readonly property var barOrderDefault: ["bateria", "workspaces", "reloj", "notebook", "bandeja", "campanita", "clima", "volumen", "cafeina", "subtitulos", "ajustes", "apagado"]
    readonly property var barDefaults: ({
            principal: {
                modo: barModes.indexOf(Quickshell.env("SHELL_BARRA") ?? "") >= 0 ? Quickshell.env("SHELL_BARRA") : "flotante",
                repliegue: barCollapses.indexOf(Quickshell.env("SHELL_BARRA_REPLIEGUE") ?? "") >= 0 ? Quickshell.env("SHELL_BARRA_REPLIEGUE") : "rayita"
            },
            laterales: {
                modo: "reservada",
                repliegue: "rayita"
            }
        })
    // perfil → { orden, piezas, modo, repliegue }, todo opcional.
    property var bars: ({})
    function barPiece(profile: string, name: string): bool {
        if (name === "reloj")
            return true;
        const v = bars[profile]?.piezas?.[name];
        if (typeof v === "boolean")
            return v;
        // Los subtítulos son de la pastilla del principal (Ferox 2026-11-15):
        // en las laterales arrancan apagados, hasta que se prendan en la Configuración.
        if (profile === "laterales" && name === "subtitulos" && pills[name] !== true)
            return false;
        return pill(name);
    }
    // El orden guardado, sin repetidos ni nombres raros; lo que falta entra
    // en su lugar de siempre.
    function barOrder(profile: string): var {
        const saved = bars[profile]?.orden;
        const out = Array.isArray(saved) ? saved.filter((n, i) => barOrderDefault.indexOf(n) >= 0 && saved.indexOf(n) === i) : [];
        for (let i = 0; i < barOrderDefault.length; i++) {
            const n = barOrderDefault[i];
            if (out.indexOf(n) < 0)
                out.splice(Math.min(i, out.length), 0, n);
        }
        return out;
    }
    function barMode(profile: string): string {
        const v = bars[profile]?.modo;
        return barModes.indexOf(v) >= 0 ? v : (barDefaults[profile]?.modo ?? "flotante");
    }
    function barCollapse(profile: string): string {
        const v = bars[profile]?.repliegue;
        return barCollapses.indexOf(v) >= 0 ? v : (barDefaults[profile]?.repliegue ?? "rayita");
    }
    function _setBar(profile: string, key: string, value: var): bool {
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
        if (pillNames.indexOf(name) < 0) {
            lastError = `no hay pieza ${name} (${pillNames.join(", ")})`; // i18n: no
            return false;
        }
        const piezas = Object.assign({}, bars[profile]?.piezas ?? {});
        piezas[name] = on;
        return _setBar(profile, "piezas", piezas);
    }
    // Mueve una pieza `delta` lugares (-1 a la izquierda, 1 a la derecha);
    // la hora no se mueve, se salta: pasar por ella es cambiar de lado.
    function moveBarPiece(profile: string, name: string, delta: int): bool {
        const order = barOrder(profile);
        const from = order.indexOf(name);
        if (from < 0 || name === "reloj") {
            lastError = `no hay pieza ${name} para mover`; // i18n: no
            return false;
        }
        const to = Math.max(0, Math.min(order.length - 1, from + delta));
        if (to === from)
            return true;
        order.splice(from, 1);
        order.splice(to, 0, name);
        return _setBar(profile, "orden", order);
    }
    function setBarOrder(profile: string, order: var): bool {
        return _setBar(profile, "orden", order);
    }
    function setBarMode(profile: string, mode: string): bool {
        if (barModes.indexOf(mode) < 0) {
            lastError = `no hay modo ${mode} (${barModes.join(", ")})`; // i18n: no
            return false;
        }
        return _setBar(profile, "modo", mode);
    }
    function setBarCollapse(profile: string, collapse: string): bool {
        if (barCollapses.indexOf(collapse) < 0) {
            lastError = `no hay repliegue ${collapse} (${barCollapses.join(", ")})`; // i18n: no
            return false;
        }
        return _setBar(profile, "repliegue", collapse);
    }
    // Copia las piezas y el orden de un perfil a otro (Ferox 2026-10-09:
    // "Copiar del principal"), tal como se ven ahora; la forma (modo y
    // repliegue) queda la de cada uno.
    function copyBar(from: string, to: string): bool {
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
            orden: barOrder(from),
            piezas: piezas
        });
        bars = next;
        save();
        return true;
    }
    // Vuelve el perfil a lo de siempre.
    function resetBar(profile: string): bool {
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
        if (color !== "blanco" && color !== "acento" && !validAccent(color)) {
            lastError = `color inválido: ${color} (blanco, acento o #rrggbb)`; // i18n: no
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
            name: "pantallaMinutos",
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
            name: "pantallaAtenuar",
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
        accentMode = on ? "fondo" : "manual";
        save();
    }
    function setPill(name: string, on: bool): bool {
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
            if (bs[p]?.piezas?.[name] === undefined)
                continue;
            bs[p] = Object.assign({}, bs[p]);
            bs[p].piezas = Object.assign({}, bs[p].piezas);
            delete bs[p].piezas[name];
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
            console.warn("Ajustes: ajustes.json roto:", e);
            return;
        }
        accent = typeof data.accent === "string" && validAccent(data.accent) ? data.accent.toLowerCase() : "";
        accentMode = data.acentoModo === "manual" ? "manual" : "fondo";
        language = I18n.languages.indexOf(data.idioma) >= 0 ? data.idioma : "en";
        const next = {};
        if (data.pills && typeof data.pills === "object")
            for (const n of pillNames)
                if (typeof data.pills[n] === "boolean")
                    next[n] = data.pills[n];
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
        cursorMode = cursorModes.indexOf(cur.modo) >= 0 ? cur.modo : "costura";
        cursorColor = typeof cur.color === "string" && (cur.color === "blanco" || cur.color === "acento" || validAccent(cur.color)) ? cur.color.toLowerCase() : "blanco";
        cursorIntensity = Number.isInteger(cur.intensidad) && cur.intensidad >= 0 && cur.intensidad <= 100 ? cur.intensidad : 50;
        cursorSize = Number.isInteger(cur.tamano) && cur.tamano >= 0 && cur.tamano <= 100 ? cur.tamano : 50;
        cursorDuration = Number.isInteger(cur.duracion) && cur.duracion >= Motion.cursorDurationMin && cur.duracion <= Motion.cursorDurationMax ? cur.duracion : Motion.cursorDurationDefault;
        const bs = {};
        if (data.bars && typeof data.bars === "object")
            for (const p of barProfiles) {
                const b = data.bars[p];
                if (!b || typeof b !== "object")
                    continue;
                const one = {};
                if (Array.isArray(b.orden))
                    one.orden = b.orden.filter(n => typeof n === "string");
                if (b.piezas && typeof b.piezas === "object") {
                    one.piezas = {};
                    for (const n of pillNames)
                        if (typeof b.piezas[n] === "boolean")
                            one.piezas[n] = b.piezas[n];
                }
                if (barModes.indexOf(b.modo) >= 0)
                    one.modo = b.modo;
                if (barCollapses.indexOf(b.repliegue) >= 0)
                    one.repliegue = b.repliegue;
                bs[p] = one;
            }
        bars = bs;
        const gen = {};
        if (data.comportamiento && typeof data.comportamiento === "object")
            for (const g of generalSpec)
                if (_validSetting(g, data.comportamiento[g.name]))
                    gen[g.name] = data.comportamiento[g.name];
        general = gen;
    }
    function save() {
        file.setText(JSON.stringify({ accent: accent, acentoModo: accentMode, idioma: language, pills: pills, behaviors: behaviors, comportamiento: general, mainOutput: mainOutput, bars: bars, notifOutput: notifOutput, cursor: { modo: cursorMode, color: cursorColor, intensidad: cursorIntensity, tamano: cursorSize, duracion: cursorDuration } }, null, 2) + "\n");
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
            root.ready = true;
            if (error !== FileViewError.FileNotFound)
                console.warn("Ajustes: no se pudo leer ajustes.json:", FileViewError.toString(error));
        }
        onSaved: root.saves += 1
        onSaveFailed: error => console.warn("Ajustes: no se pudo guardar ajustes.json:", FileViewError.toString(error)) // i18n: no
    }
}
