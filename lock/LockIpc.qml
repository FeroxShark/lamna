import QtQuick
import Quickshell
import Quickshell.Io

// Lock screen IPC:
//
//     qs -p /path/to/this/repo ipc call lock lock     locks (field on the focused monitor)
//     ./run.sh ipc call lock at DP-2                  locks with the field on that monitor
//     ./run.sh ipc call lock demo                     opens or closes the UI in a window, no lock
//     ./run.sh ipc call lock demoside                 the same, as a monitor without the field looks
//     ./run.sh ipc call lock status
//     ./run.sh ipc call lock photo /tmp/lock.png      saves what the demo draws
//     ./run.sh ipc call lock autolock true|false|status   resumes, pauses or shows the autolock
//     ./run.sh ipc call lock wake                     like pressing a key: leaves ghost
//     ./run.sh ipc call lock sleep                    back to ghost now (demo or SHELL_LOCK_TEST)
//
// There is no `unlock`: only the password unlocks. To test without a keyboard
// (injected input does not go through the compositor focus), only in the demo
// or in an instance with SHELL_LOCK_TEST:
//
//     ./run.sh ipc call lock attempt <password>       types it and submits it
//     ./run.sh ipc call lock type <text> | esc | enter
//     ./run.sh ipc call lock caps true|false          fakes Caps Lock (the next key corrects it)
//
// Demo only (nothing is ever powered off there, only logged):
//
//     ./run.sh ipc call lock power poweroff|reboot    taps that button: the first tap arms it, the second requests it
Scope {
    IpcHandler {
        id: mainIpc
        target: "lock"

        function lock(): string {
            Lock.lock("");
            return Lock.describe();
        }
        function at(screen: string): string {
            Lock.lock(screen);
            return Lock.describe();
        }
        function demo(): string {
            if (Lock.demo)
                Lock.closeDemo();
            else
                Lock.openDemo("", false);
            return Lock.describe();
        }
        function demoside(): string {
            if (Lock.demo)
                Lock.closeDemo();
            else
                Lock.openDemo("", true);
            return Lock.describe();
        }
        function wake(): string {
            Lock.wake();
            return Lock.describe();
        }
        function sleep(): string {
            if (!testable())
                return refused();
            Lock.sleep();
            return Lock.describe();
        }
        function caps(on: bool): string {
            if (!testable())
                return refused();
            Lock.capsLock = on;
            return Lock.describe();
        }
        function attempt(password: string): string {
            if (!testable())
                return refused();
            Lock.wake();
            Lock.clear();
            Lock.type(password);
            Lock.submit();
            return Lock.describe();
        }
        function type(text: string): string {
            if (!testable())
                return refused();
            Lock.wake();
            Lock.type(text);
            return Lock.describe();
        }
        function esc(): string {
            if (!testable())
                return refused();
            Lock.clear();
            return Lock.describe();
        }
        function enter(): string {
            if (!testable())
                return refused();
            Lock.submit();
            return Lock.describe();
        }
        function power(action: string): string {
            const view = Lock.demoView;
            if (!Lock.demo || !view)
                return "demo only";
            // Services.Power takes its action ids in Spanish (Lock.powerActions).
            const internal = ({ poweroff: "apagar", reboot: "reiniciar" })[action] ?? action; // lang-check: no
            if (!Lock.powerActions.includes(internal))
                return "power poweroff|reboot";
            view.tapPower(internal);
            const armed = ({ apagar: "poweroff", reiniciar: "reboot" })[view.armed] ?? "-"; // lang-check: no
            return `armed=${armed} ${Lock.describe()}`;
        }
        function photo(path: string): string {
            const view = Lock.demoView;
            if (!view)
                return "no demo open";
            view.grabToImage(r => console.log(`lock: photo ${r.saveToFile(path) ? "saved to" : "could not be saved to"} ${path}`));
            return `photo requested: ${path}`;
        }
        function autolock(state: string): string {
            if (state === "true")
                Lock.autolockPaused = false;
            else if (state === "false")
                Lock.autolockPaused = true;
            else if (state !== "status")
                return "autolock true|false|status";
            return Lock.describeAutolock();
        }
        function status(): string {
            return Lock.describe();
        }

        function testable(): bool {
            return Lock.demo || Lock.testSeconds > 0;
        }
        function refused(): string {
            return "only in the demo or with SHELL_LOCK_TEST";
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "bloqueo"

        function bloquear(): string { return mainIpc.lock(); }
        function en(screen: string): string { return mainIpc.at(screen); }
        function demo(): string { return mainIpc.demo(); }
        function demolateral(): string { return mainIpc.demoside(); }
        function despertar(): string { return mainIpc.wake(); }
        function dormir(): string { return mainIpc.sleep(); }
        function mayus(on: bool): string { return mainIpc.caps(on); }
        function probar(password: string): string { return mainIpc.attempt(password); }
        function escribir(text: string): string { return mainIpc.type(text); }
        function esc(): string { return mainIpc.esc(); }
        function enter(): string { return mainIpc.enter(); }
        function energia(action: string): string { return mainIpc.power(action); }
        function foto(path: string): string { return mainIpc.photo(path); }
        function autolock(state: string): string { return mainIpc.autolock(state); }
        function status(): string { return mainIpc.status(); }
    }
    // lang-check: legacy-end
}
