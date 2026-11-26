import QtQuick
import Quickshell
import Quickshell.Io

// Las dos propuestas de pastilla dividida (Propuesta). Apagadas por defecto:
// sin SHELL_PROPUESTA y sin `proposal set`, no se crea nada y la pastilla
// real no cambia. Al prenderse una se apaga la maqueta elegida (`activada`);
// para volver, `proposal set off` y `mockup set a`.
//
//     SHELL_PROPUESTA=a ./run.sh             arranca con la A (tres pastillas) o la b (una sola)
//     SHELL_PROPUESTA_DEMO=1                 datos de mentira fijos (lluvia 21°, baterías, 3 notificaciones)
//     ./run.sh ipc call proposal set b       a, b u off
//     ./run.sh ipc call proposal expand      expandida fija sí / no (si no, colapsada)
//     ./run.sh ipc call proposal demo        datos de mentira sí / no
//     ./run.sh ipc call proposal open X      calendar, weather, notifs, power (de nuevo: lo cierra)
//     ./run.sh ipc call proposal capture PATH.png     guarda lo que dibuja la ventana
//     ./run.sh ipc call proposal status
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
        id: proposalIpc

        target: "proposal"

        function set(name: string): string {
            if (name === "off")
                root.variant = "";
            else if (root.names.indexOf(name) >= 0)
                root.variant = name;
            else
                return "usage: set <a|b|off>"; // i18n: no
            return root.describe();
        }
        function expand(): string {
            root.pinned = !root.pinned;
            return root.describe();
        }
        function demo(): string {
            root.demo = !root.demo;
            return root.describe();
        }
        function open(name: string): string {
            if (!root.current)
                return "no proposal shown"; // i18n: no
            // lang-check: legacy-start
            name = ({ clima: "weather", apagado: "power", calendario: "calendar" })[name] ?? name;
            // Proposal.abrir still takes the old name for the calendar.
            const popup = name === "calendar" ? "calendario" : name;
            // lang-check: legacy-end
            if (["calendar", "weather", "notifs", "power"].indexOf(name) < 0)
                return "usage: open <calendar|weather|notifs|power>"; // i18n: no
            root.current.abrir(popup); // lang-check: no
            return root.describe();
        }
        function capture(path: string): string {
            if (!root.current)
                return "no proposal shown"; // i18n: no
            root.current.capturar(path);
            return `capturing ${path}`; // i18n: no
        }
        function status(): string {
            return root.describe();
        }
    }

    // lang-check: legacy-start
    IpcHandler {
        target: "propuesta"

        function set(name: string): string { return proposalIpc.set(name); }
        function expandir(): string { return proposalIpc.expand(); }
        function demo(): string { return proposalIpc.demo(); }
        function abrir(name: string): string { return proposalIpc.open(name); }
        function capturar(path: string): string { return proposalIpc.capture(path); }
        function status(): string { return proposalIpc.status(); }
    }
    // lang-check: legacy-end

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
