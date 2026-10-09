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
// apagar (por ahora, Super asoma la pastilla).
Singleton {
    id: root

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/shell"
    readonly property string path: Quickshell.env("SHELL_AJUSTES") || configDir + "/ajustes.json"

    // "#rrggbb", o "" = el de Theme.
    property string accent: ""

    // Las piezas de la pastilla que se pueden sacar, en el orden en que se
    // ven (de izquierda a derecha), con su nombre para la Configuración.
    readonly property var pillNames: ["workspaces", "bandeja", "campanita", "volumen", "apagado"]
    readonly property var pillLabels: ({
            workspaces: "Workspaces",
            bandeja: "Apps en segundo plano",
            campanita: "Notificaciones",
            volumen: "Volumen",
            apagado: "Apagado"
        })
    readonly property var pillDetails: ({
            workspaces: "Los escritorios y sus ventanas, a la izquierda de la hora",
            bandeja: "La bandeja del sistema, con su flechita",
            campanita: "La campanita (sin ella, el panel se abre con ipc call notifs)",
            volumen: "El control de volumen, al pasar el mouse",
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
        save();
        return true;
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

    function describe(): string {
        return `acento=${accent || "por defecto"} tema=${String(Theme.accent)} pastillas=${pillNames.map(n => `${n}:${pill(n) ? "on" : "off"}`).join(",")} comportamiento=${behaviorNames.map(n => `${n}:${behavior(n) ? "on" : "off"}`).join(",")} archivo=${path} guardados=${saves} error=${lastError || "-"}`;
    }

    // El acento cambia con un fundido de color (Motion.standard), no de
    // golpe: todo lo que lo usa se cruza junto.
    property color accentShown: validAccent(accent) ? accent : Theme.accentDefault
    Behavior on accentShown {
        ColorAnimation {
            duration: Motion.standard
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Motion.curveEnter
        }
    }
    Binding {
        target: Theme
        property: "accent"
        value: root.accentShown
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
    }
    function save() {
        file.setText(JSON.stringify({ accent: accent, pills: pills, behaviors: behaviors }, null, 2) + "\n");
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
        onLoaded: root.parse(text())
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("Ajustes: no se pudo leer ajustes.json:", FileViewError.toString(error));
        }
        onSaved: root.saves += 1
        onSaveFailed: error => console.warn("Ajustes: no se pudo guardar ajustes.json:", FileViewError.toString(error))
    }
}
