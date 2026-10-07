import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.services as Services

// IPC del mixer:
//
//     qs -p ~/Proyectos/shell ipc call mixer toggle
//     ./run.sh ipc call mixer open | close
//     ./run.sh ipc call mixer status          estado del mixer más apps y micrófonos
//
// Para probar sin mouse (NOMBRE es el node.name, APP el nombre de la app
// tal como sale en `status`; el volumen va de 0 a 1,5 para una app y de 0 a
// 1 para una placa):
//
//     ./run.sh ipc call mixer app APP V        volumen de esa app
//     ./run.sh ipc call mixer mute APP         alterna el mute de esa app
//     ./run.sh ipc call mixer mic NOMBRE       elige ese micrófono
//     ./run.sh ipc call mixer micvol V         volumen del micrófono por defecto
//     ./run.sh ipc call mixer micmute          alterna el mute del micrófono
//     ./run.sh ipc call mixer spam 10 3        10 toggles por segundo, 3 s
Scope {
    id: root

    function appNamed(label: string): PwNode {
        const l = label.toLowerCase();
        for (const n of Services.Audio.apps) {
            if (Services.Audio.appLabel(n).toLowerCase() === l)
                return n;
        }
        return null;
    }

    IpcHandler {
        target: "mixer"

        function toggle(): string {
            Mixer.toggle();
            return Mixer.describe();
        }
        function open(): string {
            Mixer.show();
            return Mixer.describe();
        }
        function close(): string {
            Mixer.hide();
            return Mixer.describe();
        }
        function app(label: string, volume: real): string {
            const n = root.appNamed(label);
            if (!n)
                return `no hay app "${label}": ${Services.Audio.describeMixer()}`;
            Services.Audio.setNodeVolume(n, volume, Services.Audio.appMax);
            return Services.Audio.describeMixer();
        }
        function mute(label: string): string {
            const n = root.appNamed(label);
            if (!n)
                return `no hay app "${label}": ${Services.Audio.describeMixer()}`;
            Services.Audio.toggleNodeMuted(n);
            return Services.Audio.describeMixer();
        }
        function mic(name: string): string {
            if (!Services.Audio.findMic(name))
                return `no hay micrófono "${name}": ${Services.Audio.describeMixer()}`;
            Services.Audio.setDefaultSource(name);
            return Services.Audio.describeMixer();
        }
        function micvol(volume: real): string {
            Services.Audio.setNodeVolume(Services.Audio.defaultSource, volume, Services.Audio.deviceMax);
            return Services.Audio.describeMixer();
        }
        function micmute(): string {
            Services.Audio.toggleNodeMuted(Services.Audio.defaultSource);
            return Services.Audio.describeMixer();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            Mixer.spamTest(perSecond, seconds);
            return Mixer.describe();
        }
        function status(): string {
            return Mixer.describe() + " " + Services.Audio.describeMixer();
        }
    }
}
