pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland
import qs.i18n
import qs.motion
import qs.services as Services

// Estado de la pantalla de bloqueo. El lock es BloqueoLock (WlSessionLock,
// protocolo ext-session-lock-v1: una superficie por monitor, que pone el
// compositor encima de todo); la vista, BloqueoVista; el IPC, BloqueoIpc.
//
//     Bloqueo.bloquear("")        bloquea; el campo va en el monitor principal
//     Bloqueo.escribir("a")       suma al campo (lo llaman las teclas)
//     Bloqueo.enviar()            verifica con PAM; si está bien, desbloquea
//     Bloqueo.limpiar()           vacía el campo (Esc)
//
// La contraseña la verifica PAM con bloqueo/pam/bloqueo (pam_unix y nada
// más), leído desde el repo: no hace falta instalar nada en /etc/pam.d.
// Desbloquear solo pasa por un PAM exitoso, o por SHELL_BLOQUEO_PRUEBA (el
// autodesbloqueo de una instancia de prueba, ver run.sh). Bloquear no
// suspende ni apaga pantallas: la PC nunca se suspende (Ferox).
//
// Autolock: después de los minutos de la Configuración sin actividad
// (Ajustes.autolockMinutes, 30; SHELL_AUTOLOCK_MIN los pisa; 0 = apagado)
// bloquea solo, salvo que haya un inhibidor de idle (fullscreen con
// idle_inhibit, un video, un IdleInhibitor). Solo bloquea: no suspende ni
// apaga pantallas. `ipc call bloqueo autolock false` lo pausa en vivo.
//
// Si el proceso muere con la sesión bloqueada, el compositor la deja
// bloqueada (pantalla roja en Hyprland): se recupera desde un TTY
// (docs/bloqueo.md).
Singleton {
    id: root

    // Pedido de bloqueo: BloqueoLock lo sigue con `locked`.
    property bool locked: false
    // Con la sesión bloqueada el shell no se recarga al guardar un archivo:
    // recargar destruye el WlSessionLock y Hyprland queda en la pantalla roja
    // (pasó el 2026-11-11 con un merge mientras Ferox no estaba). Al
    // desbloquear vuelve a vigilar; lo guardado mientras tanto vale desde el
    // próximo cambio o reinicio.
    onLockedChanged: Quickshell.watchFiles = !locked
    // El compositor confirmó el lock (todas las superficies dibujadas): lo
    // escribe BloqueoLock.
    property bool secure: false
    // PAM dijo que sí: la vista hace la salida y al terminar llama a
    // _finish(), que suelta el lock.
    property bool unlocking: false
    // Monitor donde va el campo: siempre el principal (Ajustes.mainScreenName,
    // el del centro; Ferox 2026-11-15), salvo `en SALIDA`. Los otros muestran
    // solo el fondo y el reloj.
    property string screenName: ""
    // Con el modo Viaje prendido (~/Proyectos/modos) existe la salida virtual VIAJE,
    // que es lo único que ve Ferox por Moonlight (los monitores físicos están en
    // reposo): el campo, el error y el reloj van ahí, aunque pidan otra salida. Es
    // un binding: si VIAJE aparece o desaparece con la sesión bloqueada, se mueve.
    readonly property string _travelEnv: Quickshell.env("SHELL_TRAVEL_OUTPUT") || Quickshell.env("SHELL_VIAJE_OUTPUT") || "" // lang-check: no
    readonly property string viajeOutput: _travelEnv || "VIAJE"
    readonly property bool viaje: Quickshell.screens.some(s => s.name === viajeOutput)
    readonly property string fieldScreen: viaje ? viajeOutput : Quickshell.screens.some(s => s.name === screenName) ? screenName : Services.Ajustes.mainScreenName

    // La vista de prueba (BloqueoDemo): la misma UI en una ventana normal,
    // sin tomar el lock. Verifica con PAM igual; si está bien, se cierra.
    property bool demo: false
    // La demo muestra un lateral (sin campo, el reloj chico): `ipc call
    // bloqueo demolateral`.
    property bool demoLateral: false
    readonly property bool active: locked || demo
    // La vista de la demo, para `ipc call bloqueo foto` (la escribe ella).
    property Item demoView: null

    // Lo escrito. Vive acá (no en un TextInput) porque el foco de teclado
    // puede estar en la superficie de cualquier monitor: todas escriben acá.
    property string buffer: ""
    readonly property int maxLength: 256
    // PAM está verificando.
    readonly property bool busy: pam.active
    // Lo que se muestra debajo del campo.
    property string message: ""
    property bool messageIsError: false
    // La vista sacude el campo.
    signal rejected()

    // Fantasma (Ferox 2026-11-15): bloqueada y quieta, la vista muestra el
    // fondo nítido (el video sigue andando), el reloj y la info; una tecla,
    // un click o mover el mouse la despiertan: entra el desenfoque y sube el
    // campo. Sin tocar nada Motion.lockGhostMs, vuelve a fantasma y lo
    // escrito se borra. Mientras PAM verifica no se duerme.
    property bool despierto: false
    // El clima de la info (Services.Clima) arranca con el shell, no con el
    // primer bloqueo: al bloquear ya hay un dato.
    readonly property bool climaListo: Services.Clima.listo
    function despertar() {
        if (!active || unlocking)
            return;
        despierto = true;
        ghost.restart();
    }
    // Vuelve a fantasma ya (lo que hace la espera; para probar).
    function dormir() {
        if (!active || unlocking || busy)
            return;
        _reset();
    }
    property Timer ghost: Timer {
        interval: Motion.lockGhostMs
        onTriggered: {
            if (root.busy || root.unlocking) {
                restart();
                return;
            }
            root._reset();
        }
    }

    // Bloq Mayús prendido: el aviso debajo del campo. Qt no da el estado de
    // las luces, así que se le pregunta a Hyprland (`hyprctl devices`, el
    // teclado principal, asíncrono) al bloquear y cada vez que la vista ve
    // pasar la tecla (revisarMayus).
    property bool capsLock: false
    function revisarMayus() {
        if (active)
            caps.running = true;
    }
    property Process caps: Process {
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards ?? [];
                    const main = kbs.find(k => k.main) ?? kbs.find(k => k.capsLock);
                    root.capsLock = !!main?.capsLock;
                } catch (e) {
                    root.capsLock = false;
                }
            }
        }
    }
    onActiveChanged: {
        if (active)
            revisarMayus();
    }

    // Quién está bloqueado: el nombre de la cuenta (GECOS de getent, una
    // vez al arrancar; si no, el usuario) y la imagen de ~/.face, si hay.
    readonly property string user: Quickshell.env("USER") || ""
    property string userName: user
    readonly property string userInitial: userName.charAt(0).toUpperCase()
    readonly property string facePath: Quickshell.env("HOME") + "/.face"
    readonly property string faceUrl: "file://" + facePath
    property bool hasFace: false
    property Process face: Process {
        running: true
        command: ["test", "-r", root.facePath]
        onExited: code => root.hasFace = code === 0
    }
    property Process passwd: Process {
        running: root.user !== ""
        command: ["getent", "passwd", root.user]
        stdout: StdioCollector {
            onStreamFinished: {
                const gecos = (text.split(":")[4] ?? "").split(",")[0].trim();
                if (gecos !== "")
                    root.userName = gecos;
            }
        }
    }

    // Para `status`.
    property int locks: 0
    property int failures: 0
    property string lastResult: ""

    // SHELL_LOCK_TEST=N: solo para una instancia de prueba, desbloquea
    // solo N segundos después de bloquear y habilita `ipc call bloqueo
    // probar`. 0 = nunca (el valor de siempre).
    readonly property string _testEnv: Quickshell.env("SHELL_LOCK_TEST") || Quickshell.env("SHELL_BLOQUEO_PRUEBA") || "" // lang-check: no
    readonly property int testSeconds: parseInt(_testEnv || "0") || 0
    // SHELL_LOCK_PAM: otra carpeta con el archivo de PAM, para
    // probar el desbloqueo sin la contraseña de Ferox. Vacía = la del repo.
    readonly property string _pamEnv: Quickshell.env("SHELL_LOCK_PAM") || Quickshell.env("SHELL_BLOQUEO_PAM") || "" // lang-check: no
    readonly property string pamDir: _pamEnv || Quickshell.shellPath("bloqueo/pam")
    property string pamConfig: "bloqueo" // lang-check: no
    Process {
        id: pamProbe
        command: ["test", "-r", root.pamDir + "/lock"]
        running: true
        onExited: code => {
            if (code === 0)
                root.pamConfig = "lock";
        }
    }

    // Autolock por inactividad: los minutos de la Configuración
    // (Ajustes.autolockMinutes, 30 de entrada). SHELL_AUTOLOCK_MIN, si
    // viene, los pisa (run.sh lo pone en 0 en una instancia de prueba), y
    // SHELL_AUTOLOCK_SEC (segundos, solo para probar) pisa a los dos.
    // 0 = apagado.
    readonly property string _autolockSecEnv: Quickshell.env("SHELL_AUTOLOCK_SEC") || Quickshell.env("SHELL_AUTOLOCK_SEG") || "" // lang-check: no
    readonly property int autolockSeconds: {
        const seg = parseInt(_autolockSecEnv || "0") || 0;
        if (seg > 0)
            return seg;
        const min = parseInt(Quickshell.env("SHELL_AUTOLOCK_MIN") || "");
        return (isNaN(min) ? Services.Ajustes.autolockMinutes : Math.max(0, min)) * 60;
    }
    // Pausa en vivo (ipc call bloqueo autolock false). No se guarda.
    property bool autolockPaused: false
    // El modo cafeína (Services.Cafeina) también lo frena, mientras esté prendido.
    readonly property bool autolockOn: autolockSeconds > 0 && !autolockPaused && !Services.Cafeina.activa
    property int autolocks: 0

    property IdleMonitor idle: IdleMonitor {
        enabled: root.autolockOn && !root.locked
        timeout: root.autolockSeconds
        respectInhibitors: true
        onIsIdleChanged: {
            if (!isIdle || root.locked || !root.autolockOn)
                return;
            root.autolocks += 1;
            console.log(`bloqueo: autolock tras ${root.autolockSeconds} s sin actividad`);
            root.bloquear("");
        }
    }

    function describeAutolock(): string {
        return `autolock=${autolockSeconds <= 0 ? "apagado" : autolockPaused ? "pausado" : Services.Cafeina.activa ? "cafeina" : "on"} espera=${autolockSeconds} s inactivo=${idle.isIdle} autobloqueos=${autolocks}`;
    }

    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? Services.Ajustes.mainScreenName;
    }

    function bloquear(screen: string) {
        if (locked)
            return;
        demo = false;
        _reset();
        screenName = screen;
        locks += 1;
        unlocking = false;
        locked = true;
        console.log(`bloqueo: bloqueado, campo en ${fieldScreen}${testSeconds > 0 ? `, se desbloquea solo en ${testSeconds} s (SHELL_LOCK_TEST)` : ""}`);
    }

    function abrirDemo(screen: string, lateral: bool) {
        if (locked || demo)
            return;
        _reset();
        demoLateral = lateral;
        screenName = screen;
        unlocking = false;
        demo = true;
    }
    function cerrarDemo() {
        if (!demo)
            return;
        pam.abort();
        _reset();
        demo = false;
    }

    function escribir(text: string) {
        if (!active || unlocking || busy || text === "")
            return;
        buffer = (buffer + text).substring(0, maxLength);
        if (messageIsError)
            message = "";
    }
    function borrar() {
        if (!active || unlocking || busy)
            return;
        buffer = buffer.substring(0, buffer.length - 1);
    }
    function limpiar() {
        if (!active || unlocking || busy)
            return;
        buffer = "";
        message = "";
    }
    function enviar() {
        if (!active || unlocking || busy)
            return;
        // Vacío: solo la sacudida, no cuenta como intento.
        if (buffer === "") {
            rejected();
            return;
        }
        _pending = buffer;
        messageIsError = false;
        message = "";
        if (!pam.start()) {
            _pending = "";
            _reject(I18n.tr("Could not verify"));
        }
    }

    // Apagar o reiniciar desde el bloqueo (los botones de abajo a la
    // derecha, después de confirmar en la vista). Solo esas dos: nunca
    // suspender. Corre Services.Power (systemctl; logind lo deja a la sesión
    // activa sin polkit), que con SHELL_POWER_DRY=1 solo lo loguea. En la
    // demo no corre nunca: es una vista de prueba.
    readonly property list<string> powerActions: ["apagar", "reiniciar"]
    property int powerRequests: 0
    function energia(action: string) {
        if (!active || unlocking || !powerActions.includes(action))
            return;
        powerRequests += 1;
        if (demo) {
            console.log(`bloqueo (demo): ${action}, no se corre`);
            return;
        }
        Services.Power.run(action);
    }

    // El lock ya puede soltarse (la vista terminó la salida, o se cumplió la
    // espera de respaldo).
    function _finish() {
        if (!unlocking)
            return;
        unlocking = false;
        _reset();
        if (demo) {
            demo = false;
            return;
        }
        locked = false;
        console.log("bloqueo: desbloqueado");
    }

    function _accept(why: string) {
        lastResult = why;
        buffer = "";
        message = "";
        unlocking = true;
        exitFallback.restart();
    }
    function _reject(text: string) {
        failures += 1;
        buffer = "";
        messageIsError = text !== "";
        message = text;
        rejected();
    }
    function _reset() {
        ghost.stop();
        despierto = false;
        _pending = "";
        buffer = "";
        message = "";
        messageIsError = false;
    }

    function describe(): string {
        return `bloqueo=${locked ? "on" : "off"} seguro=${secure} despierto=${despierto} demo=${demo ? (demoLateral ? "lateral" : "on") : "off"} monitor=${fieldScreen || "-"} enfocado=${focusedOutput()} campo=${buffer.length} verificando=${busy} mayus=${capsLock} saliendo=${unlocking} mensaje=${message || "-"} bloqueos=${locks} fallos=${failures} ultimo=${lastResult || "-"} energia=${powerRequests} prueba=${testSeconds} pam=${pamDir} ${describeAutolock()}`;
    }

    property string _pending: ""

    property PamContext pam: PamContext {
        configDirectory: root.pamDir
        config: root.pamConfig

        onPamMessage: {
            if (!responseRequired)
                return;
            // pam_unix pide la contraseña una sola vez: un segundo pedido
            // es algo raro de la configuración, y se corta.
            if (root._pending === "") {
                abort();
                return;
            }
            respond(root._pending);
            root._pending = "";
        }
        onCompleted: result => {
            root._pending = "";
            if (result === PamResult.Success) {
                console.log("bloqueo: contraseña correcta");
                root._accept("ok");
                return;
            }
            root.lastResult = PamResult.toString(result);
            console.log(`bloqueo: contraseña rechazada (${root.lastResult})`);
            root._reject(I18n.tr("Incorrect password"));
        }
        onError: error => {
            root._pending = "";
            root.lastResult = PamError.toString(error);
            console.log(`bloqueo: error de PAM (${root.lastResult})`);
            root._reject(I18n.tr("Could not verify"));
        }
    }

    // Respaldo de la salida: si la vista no avisa (no hay superficie, se
    // cerró), el lock se suelta igual. Sigue a speedScale como la salida.
    property Timer exitFallback: Timer {
        interval: Motion.large * 2
        onTriggered: root._finish()
    }

    // Si el compositor no confirma el lock en este tiempo (no soporta el
    // protocolo, ya hay otro bloqueador), no hay nada bloqueado: se suelta
    // el pedido, así `bloquear` vuelve a andar. Espera, no movimiento.
    readonly property int secureTimeoutMs: 3000
    property Timer secureTimer: Timer {
        interval: root.secureTimeoutMs
        running: root.locked && !root.secure && !root.unlocking
        onTriggered: {
            console.warn("bloqueo: el compositor no confirmó el lock; se suelta el pedido");
            root._reset();
            root.locked = false;
        }
    }

    // SHELL_BLOQUEO_PRUEBA: el autodesbloqueo de la instancia de prueba.
    property Timer testTimer: Timer {
        interval: root.testSeconds * 1000
        running: root.testSeconds > 0 && root.locked && !root.unlocking
        onTriggered: {
            console.log("bloqueo: autodesbloqueo de prueba (SHELL_LOCK_TEST)");
            root._accept("prueba");
        }
    }
}
