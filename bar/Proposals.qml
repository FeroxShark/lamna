import QtQuick
import Quickshell
import Quickshell.Io

// The two split pill proposals (Proposal). Off by default: without
// SHELL_PROPOSAL and without `proposal set`, nothing is created and the real
// pill does not change. Turning one on switches off the chosen mockup
// (`activated`); to go back, `proposal set off` and `mockup set a`.
//
//     SHELL_PROPOSAL=a ./run.sh              starts with A (three pills) or b (a single one)
//     SHELL_PROPOSAL_DEMO=1                  fixed fake data (rain 21°, batteries, 3 notifications)
//     ./run.sh ipc call proposal set b       a, b or off
//     ./run.sh ipc call proposal expand      pinned expanded yes / no (otherwise collapsed)
//     ./run.sh ipc call proposal demo        fake data yes / no
//     ./run.sh ipc call proposal open X      calendar, weather, notifs, power (again: closes it)
//     ./run.sh ipc call proposal capture PATH.png     saves what the window draws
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

    // One was turned on: the chosen mockup switches off.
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
        return `proposal=${variant || "off"} expanded=${current?.expanded ?? false} pinned=${pinned} demo=${demo} width=${current ? current.totalW.toFixed(1) : "-"} height=${current ? current.pillH.toFixed(1) : "-"} calendar=${current?.calendarOpen ?? false} weather=${current?.weatherOpen ?? false}`;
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
            // lang-check: legacy-end
            if (["calendar", "weather", "notifs", "power"].indexOf(name) < 0)
                return "usage: open <calendar|weather|notifs|power>"; // i18n: no
            root.current.openPopup(name);
            return root.describe();
        }
        function capture(path: string): string {
            if (!root.current)
                return "no proposal shown"; // i18n: no
            root.current.capture(path);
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
                id: barDataObj

                demo: root.demo
            }
            Proposal {
                id: propA

                screen: root.screen
                barData: barDataObj
                fake: fakeObj
                variant: "a"
                shown: root.variant === "a"
                pinned: root.pinned
            }
            Proposal {
                id: propB

                screen: root.screen
                barData: barDataObj
                fake: fakeObj
                variant: "b"
                shown: root.variant === "b"
                pinned: root.pinned
            }
        }
    }
}
