import QtQuick
import Quickshell
import Quickshell.Io

// Las dos propuestas de pastilla dividida (Propuesta). Apagadas por defecto:
// sin SHELL_PROPUESTA y sin `propuesta set`, no se crea nada y la pastilla
// real no cambia. Al prenderse una se apaga la maqueta elegida (`activada`);
// para volver, `propuesta set off` y `maqueta set a`.
//
//     SHELL_PROPUESTA=a ./run.sh             arranca con la A (tres pastillas) o la b (una sola)
//     SHELL_PROPUESTA_DEMO=1                 datos de mentira fijos (lluvia 21°, baterías, 3 notificaciones)
//     ./run.sh ipc call propuesta set b      a, b u off
//     ./run.sh ipc call propuesta expandir   expandida fija sí / no (si no, colapsada)
//     ./run.sh ipc call propuesta demo       datos de mentira sí / no
//     ./run.sh ipc call propuesta abrir X    calendario, clima, notifs, apagado (de nuevo: lo cierra)
//     ./run.sh ipc call propuesta capturar RUTA.png   guarda lo que dibuja la ventana
//     ./run.sh ipc call propuesta status
Scope {
    id: root

    required property ShellScreen screen

    readonly property list<string> names: ["a", "b"]
    readonly property string _proposalEnv: Quickshell.env("SHELL_PROPOSAL") || Quickshell.env("SHELL_PROPUESTA") || "" // lang-check: no
    property string variant: names.indexOf(_proposalEnv) >= 0 ? _proposalEnv : ""
    property bool pinned: false
    readonly property string _proposalDemoEnv: Quickshell.env("SHELL_PROPOSAL_DEMO") || Quickshell.env("SHELL_PROPUESTA_DEMO") || "" // lang-check: no
    property bool demo: _proposalDemoEnv === "1"
    property bool loaded: variant !== ""

    // Se prendió una: la maqueta elegida se apaga.
    signal activated()

    onVariantChanged: {
        if (variant !== "") {
            loaded = true;
            activated();
        }
    }
    Component.onCompleted: {
        if (variant !== "")
            activated();
    }

    readonly property Proposal current: loader.item ? (variant === "a" ? loader.item.a : variant === "b" ? loader.item.b : null) : null

    function describe(): string {
        return `propuesta=${variant || "off"} expandida=${current?.expanded ?? false} fija=${pinned} demo=${demo} ancho=${current ? current.totalW.toFixed(1) : "-"} alto=${current ? current.pillH.toFixed(1) : "-"} calendario=${current?.calendarioAbierto ?? false} clima=${current?.climaAbierto ?? false}`;
    }

    IpcHandler {
        target: "propuesta"

        function set(name: string): string {
            if (name === "off")
                root.variant = "";
            else if (root.names.indexOf(name) >= 0)
                root.variant = name;
            else
                return "uso: set <a|b|off>";
            return root.describe();
        }
        function expandir(): string {
            root.pinned = !root.pinned;
            return root.describe();
        }
        function demo(): string {
            root.demo = !root.demo;
            return root.describe();
        }
        function abrir(name: string): string {
            if (!root.current)
                return "no proposal shown"; // i18n: no
            // lang-check: legacy-start
            name = ({ clima: "weather", apagado: "power" })[name] ?? name;
            // lang-check: legacy-end
            root.current.abrir(name);
            return root.describe();
        }
        function capturar(path: string): string {
            if (!root.current)
                return "no proposal shown"; // i18n: no
            root.current.capturar(path);
            return `capturing ${path}`; // i18n: no
        }
        function status(): string {
            return root.describe();
        }
    }

    LazyLoader {
        id: loader

        active: root.loaded

        Scope {
            property alias a: propA
            property alias b: propB

            FakeData {
                id: fakeObj
            }
            ProposalData {
                id: datosObj

                demo: root.demo
            }
            Proposal {
                id: propA

                screen: root.screen
                datos: datosObj
                fake: fakeObj
                variant: "a"
                shown: root.variant === "a"
                pinned: root.pinned
            }
            Proposal {
                id: propB

                screen: root.screen
                datos: datosObj
                fake: fakeObj
                variant: "b"
                shown: root.variant === "b"
                pinned: root.pinned
            }
        }
    }
}
