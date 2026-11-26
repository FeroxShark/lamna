pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.motion
import qs.theme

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

    // Las piezas de la pastilla que se pueden sacar, en el orden en que se
    // ven (de izquierda a derecha), con su nombre para la Configuración.
    readonly property var pillNames: ["workspaces", "notebook", "cafeina", "bandeja", "campanita", "clima", "bateria", "volumen", "subtitulos", "ajustes", "apagado"]
    readonly property var pillLabels: ({
            workspaces: "Workspaces",
            notebook: "Batería de la notebook",
            cafeina: "Modo cafeína",
            bandeja: "Apps en segundo plano",
            campanita: "Notificaciones",
            clima: "Clima",
            bateria: "Batería",
            volumen: "Volumen",
            subtitulos: "Subtítulos en vivo",
            ajustes: "Configuración",
            apagado: "Apagado"
        })
    readonly property var pillDetails: ({
            workspaces: "Los escritorios y sus ventanas",
            notebook: "La de esta máquina, junto a la fecha (sin batería no aparece); click: el perfil de energía",
            cafeina: "Botón del modo cafeína (la taza, junto a los controles): click prende o apaga con el último tiempo, click derecho cambia el tiempo; prendido muestra lo que falta también en reposo",
            bandeja: "La bandeja del sistema, con su flechita",
            campanita: "La campanita (sin ella, el panel se abre con ipc call notifs)",
            clima: "El clima de afuera (ícono y grados) junto a la hora; click: el pronóstico por horas. Solo en la pastilla dividida",
            bateria: "La batería del mouse u otro inalámbrico, al pasar el mouse",
            volumen: "El control de volumen, al pasar el mouse",
            subtitulos: "Prende y apaga los subtítulos en vivo (Alt+T), al pasar el mouse; sin el script instalado no aparece",
            ajustes: "La tuerca que abre Configuración, al pasar el mouse",
            apagado: "El botón de apagado, al pasar el mouse"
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
            superPeek: "Mantener Super despliega la pastilla"
        })
    readonly property var behaviorDetails: ({
            superPeek: "Con Super apretada se ve como con el mouse encima, en los tres monitores"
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
            costura: "Costura",
            membrana: "Membrana",
            mixto: "Costura + Membrana",
            onda: "Onda",
            apagado: "Apagado"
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
            principal: "Principal",
            laterales: "Laterales"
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
            lastError = `no hay perfil ${profile} (${barProfiles.join(", ")})`;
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
            lastError = `no hay pieza ${name} (${pillNames.join(", ")})`;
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
            lastError = `no hay pieza ${name} para mover`;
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
            lastError = `no hay modo ${mode} (${barModes.join(", ")})`;
            return false;
        }
        return _setBar(profile, "modo", mode);
    }
    function setBarCollapse(profile: string, collapse: string): bool {
        if (barCollapses.indexOf(collapse) < 0) {
            lastError = `no hay repliegue ${collapse} (${barCollapses.join(", ")})`;
            return false;
        }
        return _setBar(profile, "repliegue", collapse);
    }
    // Copia las piezas y el orden de un perfil a otro (Ferox 2026-10-09:
    // "Copiar del principal"), tal como se ven ahora; la forma (modo y
    // repliegue) queda la de cada uno.
    function copyBar(from: string, to: string): bool {
        if (barProfiles.indexOf(from) < 0 || barProfiles.indexOf(to) < 0) {
            lastError = `no hay perfil ${barProfiles.indexOf(from) < 0 ? from : to} (${barProfiles.join(", ")})`;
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
            lastError = `modo inválido: ${mode} (${cursorModes.join(", ")})`;
            return false;
        }
        lastError = "";
        cursorMode = mode;
        save();
        return true;
    }
    function setCursorColor(color: string): bool {
        if (color !== "blanco" && color !== "acento" && !validAccent(color)) {
            lastError = `color inválido: ${color} (blanco, acento o #rrggbb)`;
            return false;
        }
        lastError = "";
        cursorColor = color.toLowerCase();
        save();
        return true;
    }
    function setCursorIntensity(v: int): bool {
        if (!Number.isInteger(v) || v < 0 || v > 100) {
            lastError = "intensidad: un entero de 0 a 100";
            return false;
        }
        lastError = "";
        cursorIntensity = v;
        save();
        return true;
    }
    function setCursorSize(v: int): bool {
        if (!Number.isInteger(v) || v < 0 || v > 100) {
            lastError = "tamaño: un entero de 0 a 100";
            return false;
        }
        lastError = "";
        cursorSize = v;
        save();
        return true;
    }
    function setCursorDuration(v: int): bool {
        if (!Number.isInteger(v) || v < Motion.cursorDurationMin || v > Motion.cursorDurationMax) {
            lastError = `duración: un entero de ${Motion.cursorDurationMin} a ${Motion.cursorDurationMax} (%)`;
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
            label: "Vistazo al cambiar de workspace",
            detail: "La rayita del principal sale a pastilla un momento, también al cambiar de monitor"
        },
        {
            name: "volumeOsd",
            kind: "bool",
            def: true,
            label: "Aviso de volumen",
            detail: "La barra muestra el nivel al cambiar el volumen o el mute del micrófono"
        },
        {
            name: "wheelVolume",
            kind: "bool",
            def: true,
            label: "La ruedita sobre la barra cambia el volumen",
            detail: "En los tres monitores, con el mouse encima de la pastilla"
        },
        {
            name: "hoverReveal",
            kind: "bool",
            def: true,
            label: "Pasar el mouse despliega la pastilla",
            detail: "En el monitor principal. Apagado, se despliega con Super"
        },
        {
            name: "notifSeconds",
            kind: "int",
            def: Motion.notifHoldMs / 1000,
            min: 2,
            max: 60,
            steps: [2, 3, 4, 5, 6, 8, 10, 15, 20, 30, 60],
            unit: "s",
            label: "Duración mínima de cada notificación",
            detail: "Las largas duran más; las críticas no se van solas; el mouse encima la pausa"
        },
        {
            name: "notifSound",
            kind: "bool",
            def: false,
            label: "Sonido al llegar una notificación",
            detail: "Uno del sistema; no suena con No molestar"
        },
        {
            name: "dndAtStart",
            kind: "bool",
            def: false,
            label: "Arrancar en No molestar",
            detail: "Al iniciar el shell; las críticas pasan igual"
        },
        {
            name: "autolockMinutes",
            kind: "int",
            def: 30,
            min: 0,
            max: 240,
            steps: [0, 5, 10, 15, 20, 30, 45, 60, 90, 120, 240],
            unit: "min",
            label: "Bloqueo automático",
            detail: "Sin actividad; nunca suspende ni apaga pantallas"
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
            label: "Apagar la pantalla",
            detail: "Sin uso. Un video en pantalla completa lo frena"
        },
        {
            name: "pantallaAtenuar",
            kind: "bool",
            def: false,
            label: "Atenuar antes de apagar",
            detail: "Un minuto antes se oscurece; tocá algo y vuelve"
        },
        // Pantalla (Ferox 2026-11-10): vienen apagados y solo se prenden a
        // mano; services/Pantalla los aplica con la matriz de color.
        {
            name: "nightLight",
            kind: "bool",
            def: false,
            label: "Luz nocturna",
            detail: "Colores más cálidos en todas las pantallas"
        },
        {
            name: "nightIntensity",
            kind: "int",
            def: 50,
            min: 10,
            max: 100,
            steps: [10, 20, 30, 40, 50, 60, 70, 80, 90, 100],
            unit: "%",
            label: "Intensidad de la luz nocturna",
            detail: "100 % es una lámpara cálida (2700 K)"
        },
        {
            name: "grayscale",
            kind: "bool",
            def: false,
            label: "Escala de grises",
            detail: "Saca el color de las pantallas; se combina con la luz nocturna"
        },
        {
            name: "grayIntensity",
            kind: "int",
            def: 100,
            min: 10,
            max: 100,
            steps: [10, 20, 30, 40, 50, 60, 70, 80, 90, 100],
            unit: "%",
            label: "Intensidad de los grises",
            detail: "100 % es blanco y negro"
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
            lastError = `color inválido: ${hex}`;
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
            lastError = `no hay pastilla ${name} (${pillNames.join(", ")})`;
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
            lastError = `no hay comportamiento ${name} (${behaviorNames.join(", ")})`;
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
            lastError = `no hay ajuste ${name} (${generalNames.join(", ")})`;
            return false;
        }
        if (!_validSetting(g, value)) {
            lastError = g.kind === "bool" ? `${name}: true o false` : `${name}: un entero de ${g.min} a ${g.max}`;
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
        return `acento=${accent || "por defecto"} modo=${accentMode} fondo=${wallAccent || "-"} tema=${String(Theme.accent)} pastillas=${pillNames.map(n => `${n}:${pill(n) ? "on" : "off"}`).join(",")} comportamiento=${behaviorNames.map(n => `${n}:${behavior(n) ? "on" : "off"}`).join(",")} general=${generalNames.map(n => `${n}:${setting(n)}`).join(",")} cursor=${cursorMode}/${cursorColor}/${cursorIntensity}/${cursorSize}/${cursorDuration} barras=${describeBars()} archivo=${path} guardados=${saves} error=${lastError || "-"}`;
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
        file.setText(JSON.stringify({ accent: accent, acentoModo: accentMode, pills: pills, behaviors: behaviors, comportamiento: general, mainOutput: mainOutput, bars: bars, notifOutput: notifOutput, cursor: { modo: cursorMode, color: cursorColor, intensidad: cursorIntensity, tamano: cursorSize, duracion: cursorDuration } }, null, 2) + "\n");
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
        onSaveFailed: error => console.warn("Ajustes: no se pudo guardar ajustes.json:", FileViewError.toString(error))
    }
}
