import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.services as Services

// Mixer IPC:
//
//     qs -p /path/to/this/repo ipc call mixer toggle   opens; open and focused, closes; open without focus, focuses it
//     ./run.sh ipc call mixer open | close    open with the window already open focuses it
//     ./run.sh ipc call mixer status          mixer state plus apps and microphones
//
// To test without a mouse (NAME is the node.name, APP the app name as it shows
// in `status`; volume goes 0 to 1.5 for an app and 0 to 1 for a device):
//
//     ./run.sh ipc call mixer app APP V        volume of that app
//     ./run.sh ipc call mixer mute APP         toggles that app's mute
//     ./run.sh ipc call mixer mic NAME         chooses that microphone
//     ./run.sh ipc call mixer micvol V         default microphone volume
//     ./run.sh ipc call mixer micmute          toggles the microphone mute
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
                return `no app "${label}": ${Services.Audio.describeMixer()}`;
            Services.Audio.setNodeVolume(n, volume, Services.Audio.appMax);
            return Services.Audio.describeMixer();
        }
        function mute(label: string): string {
            const n = root.appNamed(label);
            if (!n)
                return `no app "${label}": ${Services.Audio.describeMixer()}`;
            Services.Audio.toggleNodeMuted(n);
            return Services.Audio.describeMixer();
        }
        function mic(name: string): string {
            if (!Services.Audio.findMic(name))
                return `no microphone "${name}": ${Services.Audio.describeMixer()}`;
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
        function status(): string {
            return Mixer.describe() + " " + Services.Audio.describeMixer();
        }
    }
}
