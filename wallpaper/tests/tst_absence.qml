// i18n: no
import QtQuick
import QtTest
import Quickshell

// Ferox's absence in WallpaperVideo, with the fake launcher (stubs/Quickshell/
// Fake.qml): no real mpvpaper. Delays shortened by
// SHELL_WALLPAPER_ABSENCE_MS = 300 (cut), 300 (hide), 40 (read), 200 (retry).
// The tests run in order and share the singleton: each one starts where the
// previous one left off.
TestCase {
    id: tc
    name: "absence"
    when: true

    readonly property string activeFile: "/tmp/fp/run/idle-mode/activo"
    readonly property var fv: WallpaperVideo

    function test_1_starts_one() {
        verify(fv.enabled);
        tryVerify(() => Fake.starts.length === 1, 2000, "starts one mpvpaper");
        compare(Fake.alive, 1);
        compare(fv.cut, false);
        Fake.frame();
        compare(fv.readyPath("DP-1"), "/tmp/fp/video.mp4", "with its first frame the video is visible");
    }

    function test_2_quick_blink_touches_nothing() {
        Fake.setFile(activeFile, true);
        wait(150); // < 300 ms of sustained absence
        Fake.setFile(activeFile, false);
        wait(700);
        compare(fv.cut, false);
        compare(Fake.starts.length, 1, "there was no second mpvpaper");
        compare(Fake.alive, 1, "and the first one goes on");
    }

    function test_3_sustained_absence_cuts() {
        Fake.setFile(activeFile, true);
        tryVerify(() => fv.cut, 2000, "after the delay it cuts");
        compare(fv.readyPath("DP-1"), "", "the video is hidden first: the still frame stays");
        compare(Fake.alive, 1, "and it waits before killing it");
        tryVerify(() => Fake.alive === 0, 2000, "then the process is terminated");
        wait(800);
        compare(Fake.starts.length, 1, "not relaunched during the absence");
        compare(Fake.alive, 0);
    }

    function test_4_comes_back_once() {
        Fake.layersText = Fake.layers(3);
        Fake.setFile(activeFile, false);
        tryVerify(() => Fake.alive === 1, 2000, "the video wallpaper comes back on return");
        wait(800);
        compare(Fake.starts.length, 2, "only once");
        compare(Fake.alive, 1);
        compare(fv.cut, false);
        Fake.frame();
        compare(fv.readyPath("DP-1"), "/tmp/fp/video.mp4");
    }

    function test_5_no_relaunch_mid_episode() {
        Fake.layersText = Fake.layers(20); // orphan surfaces in progress
        Fake.setFile(activeFile, true);
        tryVerify(() => fv.cut && Fake.alive === 0, 3000);
        Fake.setFile(activeFile, false);
        tryVerify(() => Fake.hyprctlCalls >= 2, 2000, "checks the surfaces before relaunching");
        wait(900); // several retries
        compare(Fake.alive, 0, "not relaunched while the episode lasts");
        compare(Fake.starts.length, 2);
        Fake.layersText = Fake.layers(3); // the episode passed
        tryVerify(() => Fake.alive === 1, 2000, "comes back once the episode is over");
        wait(500);
        compare(Fake.starts.length, 3, "only once");
    }

    function test_6_returns_before_the_kill() {
        Fake.frame();
        compare(fv.readyPath("DP-1"), "/tmp/fp/video.mp4");
        Fake.setFile(activeFile, true);
        tryVerify(() => fv.cut, 2000);
        compare(fv.readyPath("DP-1"), "");
        Fake.setFile(activeFile, false); // within the hide delay (300 ms)
        wait(900);
        compare(Fake.alive, 1, "the same process goes on");
        compare(Fake.starts.length, 3, "no other one was launched");
        compare(fv.readyPath("DP-1"), "/tmp/fp/video.mp4", "and the video is visible again");
    }

    function test_7_never_two_at_once() {
        compare(Fake.maxAlive, 1);
    }
}
