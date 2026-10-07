pragma Singleton

import QtQuick
import Quickshell

// Cómo convive la pastilla del monitor principal con las ventanas (pedido
// de Ferox, 2026-10-06). Dos modos a la vez en el código, para elegir en
// vivo:
//
//     ./run.sh ipc call barra modo flotante   sin zona exclusiva: las ventanas
//                                             suben hasta arriba y la pastilla
//                                             se repliega a una rayita cuando
//                                             una la cruza
//     ./run.sh ipc call barra modo muesca     pegada arriba a 1 px, con menos
//                                             aire, y reserva su alto + 1 px
//     ./run.sh ipc call barra cubierta si     fuerza "una ventana la cruza" (o
//                                             no, o auto): para probar el
//                                             repliegue y la rayita sin mover
//                                             ventanas
//     ./run.sh ipc call barra status          el modo actual y el estado
//
// Los monitores laterales no cambian con el modo. El estado (`covered`,
// `collapsed`...) lo escribe la pastilla del principal (MaquetaA con
// main: true) para `status`.
Singleton {
    id: root

    readonly property list<string> modes: ["flotante", "muesca"]
    property string mode: modes.indexOf(Quickshell.env("SHELL_BARRA") ?? "") >= 0 ? Quickshell.env("SHELL_BARRA") : "flotante"
    readonly property bool flotante: mode === "flotante"
    readonly property bool muesca: mode === "muesca"

    // Flotante: alguna ventana del workspace activo cruza la pastilla.
    property bool covered: false
    // Flotante: la pastilla está (o va) replegada a la rayita.
    property bool collapsed: false
    // 0 = pastilla, 1 = rayita.
    property real collapse: 0
    // El mouse está sobre la pastilla o se fue hace menos de Motion.lingerMs.
    property bool linger: false
    // Lo que la ventana reserva ahora (0 en flotante).
    property int exclusive: 0
    // La pastilla en reposo, en coordenadas del monitor.
    property rect pill
    // Veces que se replegó.
    property int collapses: 0
    // Forzar `covered` por IPC: -1 = lo real (Services.Clients), 0 = no,
    // 1 = sí.
    property int coveredOverride: -1
    // Flotante: la rayita, descripta por StripTone (color, luminancia
    // medida, muestras).
    property string strip: ""

    function cover(name: string): bool {
        const v = { auto: -1, no: 0, si: 1, "sí": 1 }[name];
        if (v === undefined)
            return false;
        coveredOverride = v;
        return true;
    }

    function set(name: string): bool {
        if (modes.indexOf(name) < 0)
            return false;
        mode = name;
        return true;
    }

    function describe(): string {
        return `modo=${mode} cubierta=${covered} replegada=${collapsed} repliegue=${collapse.toFixed(3)} repliegues=${collapses} mouse=${linger} reservado=${exclusive} pastilla=${pill.x},${pill.y} ${pill.width}x${pill.height} cubiertaForzada=${coveredOverride < 0 ? "auto" : coveredOverride > 0 ? "si" : "no"} ${strip}`;
    }
}
