import QtQuick
import Quickshell
import Quickshell.Io

// IPC de la pantalla de bloqueo:
//
//     qs -p /ruta/a/este/repo ipc call lock lock     bloquea (campo en el monitor enfocado)
//     ./run.sh ipc call lock at DP-2                      bloquea con el campo en ese monitor
//     ./run.sh ipc call lock demo                         abre o cierra la UI en una ventana, sin lock
//     ./run.sh ipc call lock demoside                  lo mismo, como se ve un monitor sin el campo
//     ./run.sh ipc call lock status
//     ./run.sh ipc call lock photo /tmp/bloqueo.png        guarda lo que dibuja la demo
//     ./run.sh ipc call lock autolock true|false|status   reanuda, pausa o muestra el autolock
//     ./run.sh ipc call lock wake                    como tocar una tecla: sale de fantasma
//     ./run.sh ipc call lock sleep                       vuelve a fantasma ya (demo o SHELL_BLOQUEO_PRUEBA)
//
// No hay `desbloquear`: solo desbloquea la contraseña. Para probar sin
// teclado (el input inyectado no pasa por el foco del compositor), solo en
// la demo o en una instancia con SHELL_BLOQUEO_PRUEBA:
//
//     ./run.sh ipc call lock attempt <password>          la escribe y la envía
//     ./run.sh ipc call lock type <text> | esc | enter
//     ./run.sh ipc call lock caps true|false             finge Bloq Mayús (la próxima tecla lo corrige)
//
// Solo en la demo (ahí nunca se apaga nada, solo se loguea):
//
//     ./run.sh ipc call lock power poweroff|reboot      toca ese botón: el primero lo arma, el segundo lo pide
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
            // Lock.powerActions y LockView todavía usan los valores en español.
            const internal = ({ poweroff: "apagar", reboot: "reiniciar" })[action] ?? action; // lang-check: no
            if (!Lock.powerActions.includes(internal))
                return "power poweroff|reboot";
            view.tocarEnergia(internal); // lang-check: no
            const armed = ({ apagar: "poweroff", reiniciar: "reboot" })[view.armed] ?? "-"; // lang-check: no
            return `armed=${armed} ${Lock.describe()}`;
        }
        function photo(path: string): string {
            const view = Lock.demoView;
            if (!view)
                return "no demo open";
            view.grabToImage(r => console.log(`bloqueo: foto ${r.saveToFile(path) ? "guardada en" : "no se pudo guardar en"} ${path}`));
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
