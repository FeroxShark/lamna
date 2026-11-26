// i18n: no
import QtQuick
import qs.motion

// Lo automatizable de la Definition of Done (SMOOTHNESS §11).
//
//     ./run.sh checklist                    corre todo y espera el informe
//     ./run.sh ipc call debug checklist     lo arranca
//     ./run.sh ipc call debug informe       "en curso" o el informe
//
// Por cada cosa anotada en Debug.spamTargets (el laboratorio siempre; la demo
// con SHELL_DEMO=1) hace el spam test a 10 cambios por segundo, primero
// normal y después con reducedMotion, y mide:
//   - el salto más grande de progreso entre dos frames (una interrupción que
//     saltara se ve ahí);
//   - que al final quede cerrado y quieto (sin estados trabados);
//   - los frames perdidos durante la prueba;
//   - las operaciones lentas del hilo de UI (Debug.mide).
// Si el objetivo tiene `shown` (el laboratorio), lo abre para la prueba y
// después lo deja como estaba. Durante la prueba la velocidad vuelve a 1×.
//
// Lo que necesita ojos (cámara lenta, origen, mouse real, fondos) va al final
// del informe como lista de lo que falta mirar.
QtObject {
    id: root

    required property FrameStats stats

    readonly property bool running: _steps.length > 0
    property string report: ""

    // Ritmo y duración del spam test (§11: ~10 por segundo).
    readonly property real spamPerSecond: 10
    readonly property real spamSeconds: 3
    readonly property real reducedSeconds: 2
    // Lo que se espera a que algo abra antes de spamearlo, y a que quede
    // quieto después del último cambio.
    readonly property int openWaitMs: 800
    readonly property int settleTimeoutMs: 3000
    // A 200 Hz un resorte de popup avanza ~0,06 por frame en su punto más
    // rápido; más de esto entre dos frames es un salto.
    readonly property real maxStepAllowed: 0.15

    property var _steps: []
    property var _results: []
    property var _saved: ({})
    property real _stepStart: 0

    function start(): string {
        if (running)
            return "checklist en curso";
        const targets = Array.from(Debug.spamTargets);
        if (targets.length === 0)
            return "no hay nada para spamear (ni laboratorio ni demo)";

        _saved = { speedScale: Motion.speedScale, reducedMotion: Motion.reducedMotion };
        Motion.speedScale = 1;
        Motion.reducedMotion = false;
        _results = [];
        report = "";

        const steps = [];
        for (const t of targets) {
            const opened = t.shown === false;
            if (opened)
                steps.push(_showStep(t, true));
            steps.push(_spamStep(t, false, spamSeconds));
            steps.push(_spamStep(t, true, reducedSeconds));
            if (opened)
                steps.push(_showStep(t, false));
        }
        _steps = steps;
        _begin();
        return `checklist en curso: ~${Math.ceil(_estimateSeconds(targets))} s`;
    }

    function _estimateSeconds(targets: var): real {
        return targets.length * (spamSeconds + reducedSeconds + 2) + 1;
    }

    // Abre o cierra el objetivo y mide los frames mientras tanto.
    function _showStep(t: var, open: bool): var {
        const result = { kind: open ? "abrir" : "cerrar", name: t.spamName };
        let slowBefore = 0;
        return {
            begin: () => {
                stats.beginSession();
                slowBefore = Debug.slowCount;
                t.shown = open;
            },
            done: elapsed => {
                if (elapsed < openWaitMs)
                    return false;
                Object.assign(result, {
                    frames: stats.sessionFrames,
                    dropped: stats.sessionDropped,
                    worstMs: stats.sessionWorstMs,
                    slow: Debug.slowCount - slowBefore
                });
                _results.push(result);
                return true;
            }
        };
    }

    function _spamStep(t: var, reduced: bool, seconds: real): var {
        const result = { kind: "spam", name: t.spamName, reduced: reduced, seconds: seconds };
        let slowBefore = 0;
        return {
            begin: () => {
                Motion.reducedMotion = reduced;
                stats.beginSession();
                slowBefore = Debug.slowCount;
                t.spamTest(spamPerSecond, seconds);
            },
            done: elapsed => {
                const finished = t.spamLeft === 0 && t.spamQuiet;
                if (!finished && elapsed < (seconds * 1000 + settleTimeoutMs))
                    return false;
                Motion.reducedMotion = false;
                Object.assign(result, {
                    quiet: finished,
                    maxStep: t.maxStep,
                    frames: stats.sessionFrames,
                    dropped: stats.sessionDropped,
                    worstMs: stats.sessionWorstMs,
                    slow: Debug.slowCount - slowBefore
                });
                _results.push(result);
                return true;
            }
        };
    }

    function _begin() {
        _stepStart = Date.now();
        _steps[0].begin();
        _ticker.start();
    }

    function _tick() {
        if (!_steps[0].done(Date.now() - _stepStart))
            return;
        const rest = _steps.slice(1);
        if (rest.length > 0) {
            _steps = rest;
            _begin();
            return;
        }
        _ticker.stop();
        Motion.speedScale = _saved.speedScale;
        Motion.reducedMotion = _saved.reducedMotion;
        report = _format();
        _steps = [];
    }

    function _format(): string {
        const lines = ["Checklist §11: lo automático"];
        let failed = 0;
        for (const r of _results) {
            const frames = `${r.dropped} frames perdidos de ${r.frames} (peor ${r.worstMs.toFixed(2)} ms), ${r.slow} operaciones lentas`;
            if (r.kind !== "spam") {
                const shownOk = r.dropped === 0 && r.slow === 0;
                if (!shownOk)
                    failed += 1;
                lines.push(`[${shownOk ? "ok" : "FALLA"}] ${r.kind} ${r.name}: ${frames}`);
                continue;
            }
            const ok = r.quiet && r.maxStep <= maxStepAllowed && r.dropped === 0 && r.slow === 0;
            if (!ok)
                failed += 1;
            const mode = r.reduced ? " con reducedMotion" : "";
            lines.push(`[${ok ? "ok" : "FALLA"}] spam ${r.name}${mode} (${spamPerSecond}/s, ${r.seconds} s): `
                + `saltoMax ${r.maxStep.toFixed(3)} (límite ${maxStepAllowed}), `
                + `${r.quiet ? "termina cerrado y quieto" : "NO quedó quieto"}, ${frames}`);
        }
        const exits = [["snappy", Motion.snappyExit], ["smooth", Motion.smoothExit], ["gentle", Motion.gentleExit]];
        const exitsOk = exits.every(([name, exit]) => exit.response < Motion.token(name).response);
        if (!exitsOk)
            failed += 1;
        lines.push(`[${exitsOk ? "ok" : "FALLA"}] salidas más rápidas que las entradas: `
            + exits.map(([name, exit]) => `${name} ${exit.response.toFixed(3)} < ${Motion.token(name).response}`).join(", "));
        lines.push(failed === 0 ? "Todo lo automático pasó." : `${failed} con falla.`);
        lines.push("");
        lines.push("Falta mirar (manual):");
        lines.push("- Cámara lenta: `debug slowmo` y abrir/cerrar cada pieza. Sin quiebres de velocidad, pop-in ni saltos de layout.");
        lines.push("- Origen: cada popup nace del botón que lo abrió y vuelve a él.");
        lines.push("- Hover y press con el mouse real: el feedback aparece en el frame siguiente (`lab status` cuenta hoverDemo y pressDemo).");
        lines.push("- Legibilidad: `debug fondo claro`, `oscuro`, `saturado` y `off` (con la layerrule de blur puesta).");
        lines.push("- reducedMotion a la vista: `debug reduced`, se ve un fade corto y nada se mueve.");
        lines.push("- Tokens: solo de Motion y Theme (`./run.sh checklist` busca números sueltos en los .qml).");
        return lines.join("\n");
    }

    property Timer _ticker: Timer {
        interval: 100
        repeat: true
        onTriggered: root._tick()
    }
}
