pragma Singleton

import QtQuick
import Quickshell
import qs.i18n
import Quickshell.Io

// The outside programs missing on this machine (Ferox 2026-11-15: on the
// laptop capture failed silently because magick was not there). The list is
// dependencies.sh, at the root, the same one install.sh looks at. It is
// checked once, a while after startup (so the notification daemon, which is
// the shell itself, is already there), and if something is missing it sends a
// notification with the command to install it, plus one WARN per program in
// the log. While something is missing it looks again every minute (without
// notifying again).
//
//     Dependencies.missing        [{ program, pkg, purpose }]
//     Dependencies.packageOf(p)   the package of a missing program, or ""
//
//     ./run.sh ipc call dependencies status | check
Singleton {
    id: root

    // The "purpose" column of dependencies.sh (the "yes" rows), marked for the
    // translation of the notice; i18n/check.py checks that none is missing.
    readonly property var _purposes: [
        I18n.mark("the shell"),
        I18n.mark("windows, monitors, capture, workspaces"),
        I18n.mark("the scripts in services/ and wallpaper/"),
        I18n.mark("the commands of the pieces"),
        I18n.mark("cropping captures, wallpaper and viewer thumbnails, SDDM theme"),
        I18n.mark("freezing the screen for the capture"),
        I18n.mark("fallback capture (~/.local/bin/captura)"),
        I18n.mark("copying the capture, the color and search results"),
        I18n.mark("clipboard history"),
        I18n.mark("notifications (capture, color, battery)"),
        I18n.mark("reading text from the screen (capture text), in Spanish and English"),
        I18n.mark("the still frame of video wallpapers"),
        I18n.mark("playing video wallpapers"),
        I18n.mark("pausing and resuming video wallpapers"),
        I18n.mark("making mpvpaper die with the shell"),
        I18n.mark("the Disks window"),
        I18n.mark("volume and audio outputs"),
        I18n.mark("volume and microphone"),
        I18n.mark("color picker"),
        I18n.mark("screen recording"),
        I18n.mark("the lock screen weather"),
        I18n.mark("opening files from search and the viewer"),
        I18n.mark("opening the finished recording"),
        I18n.mark("the tray"),
        I18n.mark("launching apps and logging out"),
        I18n.mark("SDDM theme"),
        I18n.mark("cutting out the wallpaper subject without taking CPU from anything (wallpaper/Cutout)"),
        I18n.mark("the lock clock font, to measure how much the subject covers it")
    ]

    property var missing: []
    property bool checked: false

    function packageOf(program: string): string {
        return missing.find(f => f.program === program)?.pkg ?? "";
    }

    function check() {
        if (!proc.running)
            proc.running = true;
    }

    property bool _notify: true
    Process {
        id: proc
        command: [Quickshell.shellPath("dependencies.sh")]
        stdout: StdioCollector {
            id: out
        }
        onExited: code => {
            const found = [];
            for (const line of out.text.split("\n")) {
                const c = line.split("\t");
                if (c.length >= 3)
                    found.push({ program: c[0], pkg: c[1], purpose: c[2] });
            }
            const before = root.missing.map(f => f.program);
            const current = found.map(f => f.program);
            // Assign only if changed: it is checked again every minute and missingChanged
            // is what makes WallpaperVideo retry.
            if (before.join(" ") !== current.join(" "))
                root.missing = found;
            root.checked = true;
            if (code !== 0 && found.length === 0)
                console.warn(`Dependencies: dependencies.sh exited with ${code}`);
            for (const f of found)
                if (before.indexOf(f.program) < 0)
                    console.warn(`Dependencies: ${f.program} missing (package ${f.pkg}): ${f.purpose}`);
            for (const a of before)
                if (current.indexOf(a) < 0)
                    console.info(`Dependencies: ${a} is installed now`);
            if (found.length > 0 && root._notify)
                root._sendNotice(found);
            root._notify = false;
        }
    }

    function _sendNotice(found: var) {
        const pkgs = [...new Set(found.map(f => f.pkg))].join(" ");
        const body = found.map(f => `${f.program}: ${I18n.tr(f.purpose)}`).join("\n") + `\n\nsudo pacman -S --needed ${pkgs}`; // i18n: no
        Quickshell.execDetached(["notify-send", "-a", "Shell", "-u", "critical", "-i", "dialog-warning", I18n.trn("A program the shell needs is missing", "{n} programs the shell needs are missing", found.length), body]);
    }

    // A while after startup, like Weather: so it does not compete with it.
    Timer {
        interval: 8000
        running: true
        onTriggered: root.check()
    }

    // While something is missing it checks again now and then, quietly: what is
    // installed with the shell running (mpvpaper, Ferox 2026-11-15) stops showing
    // as missing and WallpaperVideo retries without restarting the shell.
    Timer {
        interval: 60000
        repeat: true
        running: root.missing.length > 0
        onTriggered: root.check()
    }

    IpcHandler {
        id: mainIpc
        target: "dependencies"

        function status(): string {
            return root.describe();
        }
        // Checks again now (no notification; the result, in status).
        function check(): string {
            root._notify = false;
            root.check();
            return "checking"; // i18n: no
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "dependencias"

        function status(): string { return mainIpc.status(); }
        function revisar(): string { return mainIpc.check(); }
    }
    // lang-check: legacy-end

    function describe(): string {
        if (!checked)
            return "dependencies=not checked"; // i18n: no
        return missing.length === 0 ? "dependencies=ok" : `dependencies=missing ${missing.map(f => `${f.program}(${f.pkg})`).join(" ")}`; // i18n: no
    }
}
