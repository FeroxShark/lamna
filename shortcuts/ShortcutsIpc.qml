import QtQuick
import Quickshell
import Quickshell.Io

// IPC de la hoja de atajos. Lo llama el bind sugerido (docs/atajos.md):
//
//     qs -p /ruta/a/este/repo ipc call atajos toggle   en el monitor enfocado
//     ./run.sh ipc call atajos abrir | cerrar
//     ./run.sh ipc call atajos en DP-2                 abre en ese monitor
//     ./run.sh ipc call atajos status | lista | leer
//
// Para probar sin teclado (el input inyectado no pasa por el foco del
// compositor: las teclas reales las prueba Ferox):
//
//     ./run.sh ipc call atajos buscar texto     escribe la consulta
//     ./run.sh ipc call atajos scroll 120       mueve la lista (px; negativo = arriba)
//     ./run.sh ipc call atajos leer             vuelve a leer hyprland.lua
//     ./run.sh ipc call atajos spam 10 3        10 toggles por segundo, 3 s
Scope {
    IpcHandler {
        target: "atajos"

        function toggle(): string {
            Shortcuts.toggle("");
            return Shortcuts.describe();
        }
        function abrir(): string {
            Shortcuts.show("");
            return Shortcuts.describe();
        }
        function en(screen: string): string {
            Shortcuts.hide();
            Shortcuts.show(screen);
            return Shortcuts.describe();
        }
        function cerrar(): string {
            Shortcuts.hide();
            return Shortcuts.describe();
        }
        function buscar(text: string): string {
            Shortcuts.query = text;
            return Shortcuts.describe();
        }
        function scroll(px: real): string {
            Shortcuts.scrollBy(px);
            return Shortcuts.describe();
        }
        function leer(): string {
            Shortcuts.refresh();
            return Shortcuts.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            Shortcuts.spamTest(perSecond, seconds);
            return Shortcuts.describe();
        }
        function status(): string {
            return Shortcuts.describe();
        }
        function lista(): string {
            return Shortcuts.list();
        }
    }
}
