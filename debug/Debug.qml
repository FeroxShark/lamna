pragma Singleton
// i18n: no

import QtQuick
import Quickshell

// Log de operaciones lentas en el hilo de UI (SMOOTHNESS §8): todo bloque
// medido que tarde más de `slowMs` sale por consola con su nombre.
//
//     Debug.mide("lab.guardar", () => Motion.saveTokens())
//
//     // Donde no conviene armar una función (algo que corre cada frame):
//     if (!Debug.active) { trabajo(); return; }
//     const t = Debug.desde();
//     trabajo();
//     Debug.hasta("Spring", t, objectName);
//
// Solo mide mientras `active`: lo prenden el overlay (mientras se ve), el
// checklist y `./run.sh ipc call debug medir`. Apagado, `mide` es una llamada
// directa a la función.
//
// El reloj de QML (Date.now) tiene resolución de 1 ms: "tardó 3 ms" quiere
// decir entre 2 y 4. Alcanza para separar lo que pasa el límite de lo que no.
//
// Lo que no corre en JavaScript (layout, polish, render) no se ve acá: un
// frame perdido sin ninguna operación lenta en el log viene de ahí.
Singleton {
    id: root

    property bool active: false
    readonly property real slowMs: 2

    // Desde que se prendió la medición.
    property int slowCount: 0
    property string lastSlow: ""

    signal slow(string name, real ms)

    // Lo que el checklist de §11 sabe spamear. Cada uno se anota al nacer
    // con `registrar(this)` y se va con `quitar(this)`, y tiene:
    //   spamName              cómo aparece en el informe
    //   spamTest(porSeg, s)   arranca el spam test
    //   spamLeft              cambios que faltan
    //   spamQuiet             cerrado y sin nada animando
    //   maxStep               salto más grande de progreso entre dos frames
    //   shown (opcional)      si existe, el checklist lo abre para probarlo
    property list<QtObject> spamTargets: []

    function register(target: QtObject) {
        if (spamTargets.indexOf(target) < 0)
            spamTargets.push(target);
    }
    function unregister(target: QtObject) {
        const i = spamTargets.indexOf(target);
        if (i >= 0)
            spamTargets.splice(i, 1);
    }

    function measure(name: string, fn: var): var {
        if (!active)
            return fn();
        const t0 = Date.now();
        try {
            return fn();
        } finally {
            _check(name, "", Date.now() - t0);
        }
    }

    // Marca de inicio para `hasta`. -1 si no se está midiendo.
    function mark(): real {
        return active ? Date.now() : -1;
    }

    // `detalle` se agrega al nombre solo si la operación fue lenta. Puede ser
    // una función: así armar el texto no cuesta nada en el caso normal.
    function elapsed(name: string, t0: real, detalle: var) {
        if (t0 >= 0)
            _check(name, detalle, Date.now() - t0);
    }

    function _check(name: string, detalle: var, ms: real) {
        if (ms <= slowMs)
            return;
        const extra = typeof detalle === "function" ? detalle() : detalle;
        const full = extra ? `${name} ${extra}` : name;
        slowCount += 1;
        lastSlow = `${full} ${ms} ms`;
        console.warn(`lento: ${full} tardó ${ms} ms en el hilo de UI (límite ${slowMs} ms)`);
        slow(full, ms);
    }

    onActiveChanged: {
        if (active)
            slowCount = 0;
    }
}
