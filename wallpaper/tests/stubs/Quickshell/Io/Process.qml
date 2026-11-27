import QtQml
import Quickshell
// A fake process: launches and kills nothing. An mpvpaper ("setpriv …") stays
// alive until the code asks running=false; then it "dies" after 30 ms, and
// `running` stays true until then (like Quickshell's Process).
// `hyprctl` answers Fake.layersText after 10 ms.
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
                p.stdout.text = Fake.layersText;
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
            running = true; // asked to kill it: stays "alive" until it dies
            killTimer.start();
        }
    }
}
