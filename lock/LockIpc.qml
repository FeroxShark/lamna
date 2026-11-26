import QtQuick
import Quickshell
import Quickshell.Io

// IPC de la pantalla de bloqueo:
//
//     qs -p /ruta/a/este/repo ipc call bloqueo bloquear     bloquea (campo en el monitor enfocado)
//     ./run.sh ipc call bloqueo en DP-2                      bloquea con el campo en ese monitor
//     ./run.sh ipc call bloqueo demo                         abre o cierra la UI en una ventana, sin lock
//     ./run.sh ipc call bloqueo demolateral                  lo mismo, como se ve un monitor sin el campo
//     ./run.sh ipc call bloqueo status
//     ./run.sh ipc call bloqueo foto /tmp/bloqueo.png        guarda lo que dibuja la demo
//     ./run.sh ipc call bloqueo autolock true|false|status   reanuda, pausa o muestra el autolock
//     ./run.sh ipc call bloqueo despertar                    como tocar una tecla: sale de fantasma
//     ./run.sh ipc call bloqueo dormir                       vuelve a fantasma ya (demo o SHELL_BLOQUEO_PRUEBA)
//
// No hay `desbloquear`: solo desbloquea la contraseña. Para probar sin
// teclado (el input inyectado no pasa por el foco del compositor), solo en
// la demo o en una instancia con SHELL_BLOQUEO_PRUEBA:
//
//     ./run.sh ipc call bloqueo probar <contraseña>          la escribe y la envía
//     ./run.sh ipc call bloqueo escribir <texto> | esc | enter
//     ./run.sh ipc call bloqueo mayus true|false             finge Bloq Mayús (la próxima tecla lo corrige)
//
// Solo en la demo (ahí nunca se apaga nada, solo se loguea):
//
//     ./run.sh ipc call bloqueo energia apagar|reiniciar     toca ese botón: el primero lo arma, el segundo lo pide
Scope {
    IpcHandler {
        target: "bloqueo"

        function bloquear(): string {
            Lock.lock("");
            return Lock.describe();
        }
        function en(screen: string): string {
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
        function demolateral(): string {
            if (Lock.demo)
                Lock.closeDemo();
            else
                Lock.openDemo("", true);
            return Lock.describe();
        }
        function despertar(): string {
            Lock.wake();
            return Lock.describe();
        }
        function dormir(): string {
            if (!testable())
                return refused();
            Lock.sleep();
            return Lock.describe();
        }
        function mayus(on: bool): string {
            if (!testable())
                return refused();
            Lock.capsLock = on;
            return Lock.describe();
        }
        function probar(password: string): string {
            if (!testable())
                return refused();
            Lock.wake();
            Lock.clear();
            Lock.type(password);
            Lock.submit();
            return Lock.describe();
        }
        function escribir(text: string): string {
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
        function energia(action: string): string {
            const view = Lock.demoView;
            if (!Lock.demo || !view)
                return "solo en la demo";
            if (!Lock.powerActions.includes(action))
                return "energia apagar|reiniciar";
            view.tocarEnergia(action);
            return `armado=${view.armed || "-"} ${Lock.describe()}`;
        }
        function foto(path: string): string {
            const view = Lock.demoView;
            if (!view)
                return "sin demo abierta";
            view.grabToImage(r => console.log(`bloqueo: foto ${r.saveToFile(path) ? "guardada en" : "no se pudo guardar en"} ${path}`));
            return `foto pedida: ${path}`;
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
            return "solo en la demo o con SHELL_LOCK_TEST";
        }
    }
}
