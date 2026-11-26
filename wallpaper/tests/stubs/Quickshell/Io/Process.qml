import QtQml
import Quickshell
// Un proceso falso: ni lanza ni mata nada. Un mpvpaper («setpriv …») queda
// vivo hasta que el código pide running=false; entonces «muere» a los 30 ms,
// y `running` sigue en true hasta ahí (como el Process de Quickshell).
// `hyprctl` contesta Fake.capasText a los 10 ms.
QtObject {
    id: p
    property bool running: false
    property var command: []
    property bool stdinEnabled
    property var stdout
    property var stderr
    signal exited(int exitCode, int exitStatus)
    property bool live: false
    property var killTimer: Timer {
        interval: 30
        onTriggered: p.finish()
    }
    property var askTimer: Timer {
        interval: 10
        onTriggered: {
            if (p.stdout)
                p.stdout.text = Fake.capasText;
            if (p.stdout)
                p.stdout.streamFinished();
            p.finish();
        }
    }
    function finish() {
        const c = command[0];
        live = false;
        running = false;
        if (c === "setpriv")
            Fake.alive -= 1;
        exited(0, 0);
    }
    function write(s) {}
    onRunningChanged: {
        const c = command[0];
        if (running && !live) {
            live = true;
            Fake.procs = Fake.procs.concat([p]);
            if (c === "setpriv") {
                Fake.starts = Fake.starts.concat([command]);
                Fake.alive += 1;
                Fake.maxAlive = Math.max(Fake.maxAlive, Fake.alive);
            } else if (c === "hyprctl") {
                Fake.hyprctlCalls += 1;
                askTimer.start();
            }
        } else if (!running && live && c === "setpriv") {
            running = true; // pidió matarlo: sigue «vivo» hasta que muere
            killTimer.start();
        }
    }
}
