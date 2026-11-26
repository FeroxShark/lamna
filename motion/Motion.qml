pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Único lugar donde viven los números de movimiento (SMOOTHNESS §3).
// Fuera de este archivo no se escribe ninguna duración, curva ni resorte.
//
// Los cuatro resortes salen de motion/tokens.json, que se recarga solo al
// guardarlo. Los ajusta Ferox desde el laboratorio de movimiento
// (debug/MotionLab.qml), que los cambia en vivo y los guarda con saveTokens().
Singleton {
    id: root

    // tokens.json ya se leyó.
    readonly property bool ready: file.loaded

    // --- Control global (§3.7) -------------------------------------------

    // 1.0 normal; slowScale = cámara lenta de debug. Afecta a todo: resortes,
    // duraciones y stagger.
    property real speedScale: 1.0
    readonly property real slowScale: 0.1
    // Las velocidades que ofrece el laboratorio.
    readonly property list<real> speedSteps: [1.0, 0.5, 0.25, slowScale]
    // Reemplaza el movimiento por fades cortos.
    property bool reducedMotion: false

    // Hay al menos un resorte moviéndose. Sirve para encolar datos que llegan
    // en medio de una animación (§2) y para medir frames perdidos (§8).
    readonly property bool busy: activeSprings > 0
    property int activeSprings: 0

    // --- Resortes (§3.1) --------------------------------------------------

    // Los valores de fábrica son los de SMOOTHNESS §3.1; los que corren salen
    // de `tuning` (más abajo), o sea de tokens.json.
    readonly property var defaults: ({
        snappy: { response: 0.25, dampingRatio: 0.90 },
        smooth: { response: 0.35, dampingRatio: 0.88 },
        gentle: { response: 0.50, dampingRatio: 0.85 },
        bouncy: { response: 0.40, dampingRatio: 0.72 }
    })
    readonly property list<string> tokenNames: ["snappy", "smooth", "gentle", "bouncy"]

    // hover, press, toggles, chips
    readonly property SpringToken snappy: SpringToken {
        response: root.clampResponse(root.tuning.snappy.response)
        dampingRatio: root.clampDamping(root.tuning.snappy.dampingRatio)
    }
    // popups, paneles, menús
    readonly property SpringToken smooth: SpringToken {
        response: root.clampResponse(root.tuning.smooth.response)
        dampingRatio: root.clampDamping(root.tuning.smooth.dampingRatio)
    }
    // transiciones grandes, overlays
    readonly property SpringToken gentle: SpringToken {
        response: root.clampResponse(root.tuning.gentle.response)
        dampingRatio: root.clampDamping(root.tuning.gentle.dampingRatio)
    }
    // deleite puntual; máximo uno visible a la vez
    readonly property SpringToken bouncy: SpringToken {
        response: root.clampResponse(root.tuning.bouncy.response)
        dampingRatio: root.clampDamping(root.tuning.bouncy.dampingRatio)
    }

    // Lo que acepta un token. Por debajo de dampingRule está prohibido salvo
    // pedido explícito (§3.1): el laboratorio lo deja probar, marcado como
    // fuera de regla.
    readonly property real responseMin: 0.10
    readonly property real responseMax: 1.00
    readonly property real dampingMin: 0.50
    readonly property real dampingMax: 1.00
    readonly property real dampingRule: 0.70
    readonly property real tokenStep: 0.01

    // Salidas (§3.4): ~70 % del response de la entrada y sin rebote.
    readonly property real exitFactor: 0.7
    readonly property SpringToken snappyExit: SpringToken { response: root.snappy.response * root.exitFactor }
    readonly property SpringToken smoothExit: SpringToken { response: root.smooth.response * root.exitFactor }
    readonly property SpringToken gentleExit: SpringToken { response: root.gentle.response * root.exitFactor }

    // El apagado lento del efecto del cursor entre monitores (cursorfx/):
    // la costura y la onda se desvanecen con un `gentle` al doble de
    // response, sin rebote, para quedarse unos 600 ms.
    readonly property real cursorFadeFactor: 2
    readonly property SpringToken cursorFade: SpringToken { response: root.gentle.response * root.cursorFadeFactor }
    // El velo de antes de apagar la pantalla (reposo/AtenuarWindow): entra
    // despacio, un `gentle` a `dimFactor` veces su response (unos segundos,
    // que no sobresalte), y sale con `snappyExit` al primer input.
    readonly property real dimFactor: 5
    readonly property SpringToken dimIn: SpringToken { response: root.gentle.response * root.dimFactor }
    // La duración del efecto (slider "Duración", en %): escala el `response`
    // de todos sus resortes, nunca el amortiguamiento, así el rebote de la
    // membrana conserva su forma. 100 % = lo que dura hoy, `cursorFxMs`
    // (a ojo, el apagado de la costura): el slider lo muestra en ms o s.
    readonly property int cursorFxMs: 600
    readonly property int cursorDurationMin: 50
    readonly property int cursorDurationMax: 300
    readonly property int cursorDurationDefault: 100
    readonly property int cursorDurationStep: 10

    // La lengüeta del mute (maquetas/Gota): el ícono aparece en el tramo
    // `dropContentFrom` .. +`dropContentSpan` de la caída (0..1), cuando ya
    // asomó de la pastilla.
    readonly property real dropContentFrom: 0.45
    readonly property real dropContentSpan: 0.45

    // El marco del mute (mute/): aparece entero y, pasados `muteHoldMs`,
    // baja a su nivel de reposo con un `gentle` al triple de response, sin
    // rebote (se nota que se calma, no que se apaga).
    readonly property int muteHoldMs: 4000
    readonly property int muteHold: scaled(muteHoldMs)
    readonly property real muteSettleFactor: 3
    readonly property SpringToken muteSettle: SpringToken { response: root.gentle.response * root.muteSettleFactor }

    // Hover (§4): el leave es un poco más lento que el enter y sin rebote.
    readonly property SpringToken hoverLeave: SpringToken { response: root.smooth.response }

    // Lo que usan los resortes de opacidad cuando reducedMotion está activo.
    readonly property SpringToken reduced: SpringToken { response: root.microMs / 1000 }

    // --- Curvas y duraciones para lo no interactivo (§3.1) ----------------

    // Para `easing.type: Easing.BezierSpline` + `easing.bezierCurve`.
    readonly property list<real> curveEnter: [0.2, 0, 0, 1, 1, 1]
    readonly property list<real> curveExit: [0.3, 0, 1, 1, 1, 1]

    // Valores base en ms, dentro de los rangos de §3.1.
    property int microMs: 120
    property int standardMs: 250
    property int largeMs: 400
    // Salida corta y lineal de un overlay que se va de una (la captura).
    property int quickFadeMs: 150
    // Los que se usan en `duration:` (ya traen el speedScale).
    readonly property int micro: scaled(microMs)
    readonly property int standard: scaled(standardMs)
    readonly property int large: scaled(largeMs)
    readonly property int quickFade: scaled(quickFadeMs)

    // --- Geometría de entradas, salidas y feedback (§3.4, §3.5, §4) --------

    readonly property real enterScale: 0.96
    readonly property real exitScale: 0.97
    readonly property real enterOffset: 8
    readonly property real pressScale: 0.97
    // Stagger en listas: los primeros staggerMax items escalonados, el resto junto.
    property int staggerMs: 20
    readonly property int staggerMax: 6
    // Lo que algo revelado por hover espera después de que el mouse se va
    // antes de esconderse (la pastilla flotante antes de replegarse). No
    // sigue a speedScale: es espera, no movimiento.
    readonly property int lingerMs: 400
    // Lo que el mouse tiene que quedarse sobre una fila con submenú del menú
    // de la bandeja (maquetas/TrayMenu) para que se abra, y sobre otra fila
    // para que el abierto se cierre: cruzar en diagonal hacia el submenú no
    // lo cambia. Espera: no sigue a speedScale.
    readonly property int submenuDelayMs: 150
    // Cada cuánto la pastilla replegada mira qué tiene detrás para elegir el
    // color de la rayita (maquetas/StripTone). Lento a propósito: es
    // muestreo, no movimiento, y tampoco sigue a speedScale.
    readonly property int stripSampleMs: 500
    // Lo que el aviso de volumen de la barra (maquetas/VolumeOsd) queda a la
    // vista después del último cambio: cada cambio lo vuelve a contar desde
    // cero. Espera, no movimiento: no sigue a speedScale.
    readonly property int osdHoldMs: 1500
    // Cuánto se queda "Copiado" en el botón de la ventanita del texto (captura/).
    readonly property int copiedHoldMs: 1200
    // Lo que los controles flotantes del visor (visor/) quedan a la vista
    // después del último movimiento del mouse. Espera: no sigue a speedScale.
    readonly property int viewerHoldMs: 2200
    // Lo que la pastilla replegada sale a la vista al cambiar de workspace
    // o al recibir el foco del monitor (el vistazo, maquetas/MaquetaA),
    // después del último cambio: mostrar dónde está y volver a la rayita.
    // Más corto que el aviso de volumen: es un dato de un vistazo, no un
    // nivel que se está ajustando. Espera: no sigue a speedScale.
    readonly property int glanceHoldMs: 1000
    // Cuánto tiene que seguir apretada Super, sin que pase nada en Hyprland
    // (otra tecla, otro workspace, otra ventana activa), para que se abra la
    // vista de workspaces (overview/). Antes de eso, Super solo asoma la
    // pastilla. Espera: no sigue a speedScale. 500 ms (Ferox 2026-11-11: 1 s
    // era lento).
    readonly property int overviewHoldMs: 500
    // Lo que baja una lista por cada muesca de la ruedita (ui/WheelScroll):
    // unas tres filas. El shell recibe la rueda cruda (±120 por muesca, sin
    // inercia: ~/.config/smooth-scroll/rueda-cruda.conf) y el paso lo anima
    // él, con `snappy`.
    readonly property real wheelStep: 96
    // Scroll con inercia (ui/ScrollSuave, el de liquidglassdesign.com: Lenis
    // lerp 0.09, rueda x0.95 ~ wheelStep): la rueda mueve un objetivo y la
    // posición se le acerca cada cuadro por 1 - exp(-scrollLerp * 60 * dt),
    // igual a 60 que a 200 Hz. A menos de scrollSnap px se clava y el bucle
    // se apaga.
    readonly property real scrollLerp: 0.09
    readonly property real scrollSnap: 0.5
    // La ruedita en pasos (ui/WheelNotches): sin rueda este tiempo, la
    // próxima muesca empieza de cero (lo que sobró de la anterior no suma).
    // Espera: no sigue a speedScale.
    readonly property int wheelPauseMs: 200
    // Pulso del punto de grabación (grabacion/, en la pastilla): media vuelta
    // de opacidad, ida o vuelta, con una curva suave en los dos extremos. Es
    // el único loop permitido: indica actividad real (§3.5).
    property int recordingPulseMs: 900
    readonly property int recordingPulse: scaled(recordingPulseMs)
    readonly property int pulseEasing: Easing.InOutSine
    // Lo que una notificación (notifs/) queda a la vista si la app no pide
    // otro tiempo, sin contar el rato con el mouse encima (lo pausa). Lo
    // pisa Ajustes.notifSeconds (Configuración). Espera: no sigue a
    // speedScale.
    readonly property int notifHoldMs: 6000
    // Duración adaptativa (Ferox 2026-11-19, Notifs.holdMs): lo de
    // Configuración es el mínimo; por cada palabra más allá de
    // `notifFreeWords` suma `notifPerWordMs`, hasta `notifMaxMs` (lo que se
    // lee a ~200 palabras por minuto). Las críticas no se van solas. Esperas:
    // no siguen a speedScale.
    readonly property int notifFreeWords: 12
    readonly property int notifPerWordMs: 300
    readonly property int notifMaxMs: 12000
    // Con botones de acción se quedan un poco más; si la app pide su tiempo,
    // nunca más de `notifAppMaxMs` (Ferox 2026-11-19: duraban muchísimo). El
    // mouse encima pausa a lo sumo `notifHoverCapMs`: si el HoverHandler no
    // avisa que el mouse salió (la tarjeta se corrió de abajo), vuelve a
    // contar igual.
    readonly property int notifActionsMs: 2000
    readonly property int notifAppMaxMs: 12000
    readonly property int notifHoverCapMs: 12000
    // La gotita de una notificación (notifs/NotifCard): el resorte de
    // presencia (0..1) tiene dos tramos. Hasta `notifDropStage` la gotita se
    // despega de la pastilla (cae su hueco y se muestra); de ahí a 1 se
    // expande a tarjeta. El contenido aparece en el tramo `notifContentFrom`
    // .. +`notifContentSpan` de la expansión (0..1), ya con el vidrio casi
    // en su tamaño. Al cerrarse el recorrido es el mismo al revés.
    readonly property real notifDropStage: 0.35
    readonly property real notifContentFrom: 0.5
    readonly property real notifContentSpan: 0.4
    // La pila de notificaciones (notifs/NotifCard, maquetas/NotifEntry): las
    // de una misma app se apilan, la más nueva adelante y detrás asoman hasta
    // `stackPeek` como cartas. Cada lugar hacia atrás pierde `stackStep` de
    // escala y `stackFade` de opacidad; cuánto asoma cada una por debajo es
    // un espaciado (`Theme.space.sm`, lo pone la vista).
    readonly property int stackPeek: 2
    readonly property real stackStep: 0.04
    readonly property real stackFade: 0.3
    // Cada cuánto se rehace la hora relativa ("hace 3 min") del panel de
    // notificaciones mientras está abierto. Espera: no sigue a speedScale.
    readonly property int notifAgeMs: 30000
    // Sacudida del campo de contraseña al rechazarla (bloqueo/): un resorte
    // `snappy` que pasa por estos destinos, en múltiplos de shakeOffset (px),
    // uno cada shakeStepMs. Cada cambio de destino conserva la velocidad:
    // sale un vaivén que se apaga, con el amortiguamiento de los tokens.
    readonly property real shakeOffset: 12
    readonly property list<real> shakeSteps: [1, -0.8, 0.5, -0.25, 0]
    property int shakeStepMs: 45
    readonly property int shakeStep: scaled(shakeStepMs)
    // Lo que PAM tiene que tardar para que debajo del campo diga
    // "Verificando…" (bloqueo/): pam_unix con nodelay contesta casi al
    // toque, y un aviso que entra y sale en un parpadeo es ruido. Espera:
    // no sigue a speedScale.
    readonly property int lockBusyDelayMs: 150
    // Lo que un botón de apagado del bloqueo queda armado ("Tocá de nuevo
    // para apagar") esperando el segundo click; después se desarma solo.
    // Espera: no sigue a speedScale.
    readonly property int powerArmMs: 4000
    // Lo que la pantalla de bloqueo queda despierta sin input (el campo, el
    // desenfoque) antes de volver a fantasma (Ferox 2026-11-15, la maqueta:
    // 8 s). Espera: no sigue a speedScale.
    readonly property int lockGhostMs: 8000

    // --- Helpers ----------------------------------------------------------

    readonly property real timeScale: Math.max(0.01, speedScale)
    // Un frame más largo que esto se integra como si hubiera durado esto: ante
    // un tirón la animación se atrasa en vez de saltar.
    readonly property real maxFrameTime: 1 / 30

    function scaled(ms: real): int {
        return Math.round(ms / timeScale);
    }

    // Demora de entrada del item `index` de una lista.
    function stagger(index: int): int {
        return scaled(Math.min(index, staggerMax) * staggerMs);
    }

    // De progreso (0 = cerrado, 1 = abierto) a escala y desplazamiento de
    // entrada. Con reducedMotion no hay movimiento: queda solo el fade.
    function scaleAt(progress: real): real {
        return reducedMotion ? 1 : enterScale + (1 - enterScale) * progress;
    }
    function offsetAt(progress: real): real {
        return reducedMotion ? 0 : enterOffset * (1 - progress);
    }
    // El espejo de scaleAt para lo que entra desde más grande (el fondo de
    // pantalla al cambiar: llega acercándose, 1/enterScale → 1).
    function zoomAt(progress: real): real {
        return reducedMotion ? 1 : 2 - scaleAt(progress);
    }
    // De progreso de press (0 = suelto, 1 = presionado) a escala.
    function pressAt(progress: real): real {
        return reducedMotion ? 1 : 1 - (1 - pressScale) * progress;
    }

    // --- Tokens ajustables en vivo -----------------------------------------

    function clampResponse(v: real): real {
        return Math.max(responseMin, Math.min(responseMax, v));
    }
    function clampDamping(v: real): real {
        return Math.max(dampingMin, Math.min(dampingMax, v));
    }

    // El resorte de nombre `name` (uno de tokenNames).
    function token(name: string): SpringToken {
        return root[name];
    }

    // Cambia un token en vivo. No toca el archivo: eso lo hace saveTokens().
    function setToken(name: string, response: real, dampingRatio: real) {
        const t = tuning[name];
        t.response = _round(clampResponse(response));
        t.dampingRatio = _round(clampDamping(dampingRatio));
    }

    // Vuelve los cuatro a los valores de fábrica, también sin guardar.
    function resetTokens() {
        for (const name of tokenNames)
            setToken(name, defaults[name].response, defaults[name].dampingRatio);
    }

    // Escribe los valores actuales en tokens.json, sin bloquear el hilo de UI.
    // Avisa con tokensSaved() o tokensSaveFailed().
    function saveTokens() {
        _writing = snapshot();
        file.setText(JSON.stringify(_writing, null, 2) + "\n");
    }

    signal tokensSaved()
    signal tokensSaveFailed(string reason)

    // Los cuatro tokens como objeto plano, con la forma de tokens.json.
    function snapshot(): var {
        const out = {};
        for (const name of tokenNames)
            out[name] = { response: tuning[name].response, dampingRatio: tuning[name].dampingRatio };
        return out;
    }

    // Lo que hay en el archivo, y si lo que corre es distinto.
    property var saved: defaults
    readonly property bool dirty: tokenNames.some(name => tuning[name].response !== saved[name].response || tuning[name].dampingRatio !== saved[name].dampingRatio)

    property var _writing: null

    function _round(v: real): real {
        // Dividir por un entero no deja ruido de punto flotante en el archivo.
        return Math.round(v / tokenStep) / Math.round(1 / tokenStep);
    }

    // Los de acá abajo son solo el respaldo si tokens.json falta o está roto.
    readonly property JsonAdapter tuning: JsonAdapter {
        property JsonObject snappy: JsonObject {
            property real response: root.defaults.snappy.response
            property real dampingRatio: root.defaults.snappy.dampingRatio
        }
        property JsonObject smooth: JsonObject {
            property real response: root.defaults.smooth.response
            property real dampingRatio: root.defaults.smooth.dampingRatio
        }
        property JsonObject gentle: JsonObject {
            property real response: root.defaults.gentle.response
            property real dampingRatio: root.defaults.gentle.dampingRatio
        }
        property JsonObject bouncy: JsonObject {
            property real response: root.defaults.bouncy.response
            property real dampingRatio: root.defaults.bouncy.dampingRatio
        }
    }

    FileView {
        id: file
        path: Quickshell.shellPath("motion/tokens.json")
        adapter: root.tuning
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.saved = root.snapshot()
        onLoadFailed: error => console.warn("Motion: could not read tokens.json:", FileViewError.toString(error)) // i18n: no
        onSaved: {
            root.saved = root._writing;
            root.tokensSaved();
        }
        onSaveFailed: error => {
            console.warn("Motion: could not save tokens.json:", FileViewError.toString(error));
            root.tokensSaveFailed(FileViewError.toString(error));
        }
    }
}
