import QtQuick
import qs.motion

// La ruedita en pasos enteros (volumen, mes del calendario): cada muesca es
// exactamente un paso, venga cruda (±120 en un evento) o en pedacitos con
// inercia de smooth-scroll (muchos eventos chicos que suman unos 120). La
// barra es una layer-shell, no la `activewindow` de Hyprland, así que
// rueda-cruda.conf no la alcanza y le llegan los pedacitos.
//
// Regla: se acumula angleDelta y se cuentan muescas, nunca eventos. El paso
// sale al cruzar media muesca (feedback en el primer pedazo que alcanza) y
// los siguientes cada 120 más. El acumulador vuelve a cero al cambiar de
// sentido o tras Motion.wheelPauseMs sin rueda: así la cola corta de una
// muesca (119) no queda colgada sumando a la próxima.
//
//     WheelNotches { id: notches }
//     WheelHandler { onWheel: event => step(notches.feed(event.angleDelta.y)) }
QtObject {
    id: root

    property real acc: 0
    property int fired: 0
    property real last: 0

    // Devuelve los pasos nuevos (con signo; 0 si todavía no hay).
    function feed(delta: real): int {
        if (delta === 0)
            return 0;
        const now = Date.now();
        if (now - last > Motion.wheelPauseMs || (acc !== 0 && Math.sign(delta) !== Math.sign(acc))) {
            acc = 0;
            fired = 0;
        }
        last = now;
        acc += delta;
        const want = Math.sign(acc) * Math.round(Math.abs(acc) / 120);
        const steps = want - fired;
        fired = want;
        return steps;
    }
}
