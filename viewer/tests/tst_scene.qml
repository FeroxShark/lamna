// i18n: no (descripciones de pruebas, no son interfaz)
import QtQuick
import QtTest

TestCase {
    id: tc
    name: "scene"
    width: 900; height: 560
    visible: true
    when: windowShown

    Component { id: comp; Scene { anchors.fill: parent } }

    function test_input() {
        Viewer.files = ["/tmp/viewer-test/photos/4-last.png", "/tmp/viewer-test/photos/3-other.png", "/tmp/viewer-test/photos/2-basic.png", "/tmp/viewer-test/photos/1-plans-and-prices.png"];
        Viewer.index = 3;
        var e = createTemporaryObject(comp, tc);
        wait(600);
        compare(e.activeFocus, true);
        keyClick(Qt.Key_Right); wait(100);
        compare(Viewer.index, 0, "Right at 4/4 wraps to 1/4");
        keyClick(Qt.Key_Left); wait(100);
        compare(Viewer.index, 3, "Left at 1/4 wraps to 4/4");
        mouseMove(e, 450, 280); wait(50);
        mouseWheel(e, 450, 280, 0, 120); wait(100);
        compare(Viewer.index, 3, "wheel on a photo does not change the image");
        verify(e.viewer.zoom > 1, "wheel up = zoom");
        mouseWheel(e, 450, 280, 0, -120); wait(100);
        mouseWheel(e, 450, 280, 0, 120, Qt.NoButton, Qt.ControlModifier); wait(100);
        compare(Viewer.index, 3, "Ctrl+wheel does not change the image");
        verify(e.viewer.zoom > 1, "Ctrl+wheel = zoom");
        keyClick(Qt.Key_0); wait(100);
        compare(e.viewer.zoom, 1, "0 resets");
        wait(400);
        e.grabToImage(function(r) { r.saveToFile("/tmp/viewer-test/capture.png"); });
        wait(300);
        // arrows: left and right, vertically centered
        mouseMove(e, 40, 280); wait(300);
        mouseClick(e, 40, 280); wait(100);
        compare(Viewer.index, 2, "left arrow click = previous");
        mouseClick(e, 900 - 40, 280); wait(100);
        compare(Viewer.index, 3, "right arrow click = next");
        mouseClick(e, 900 - 40, 280); wait(100);
        compare(Viewer.index, 0, "right arrow click on the last one wraps");
        mouseWheel(e, 40, 280, 0, 120); wait(100);
        compare(Viewer.index, 0, "wheel over an arrow does not change the image either");
    }

    function test_menu() {
        Viewer.files = ["/tmp/viewer-test/photos/4-last.png", "/tmp/viewer-test/photos/3-other.png"];
        Viewer.index = 0;
        var e = createTemporaryObject(comp, tc);
        wait(600);
        mouseClick(e, 300, 200, Qt.RightButton); wait(400);
        var m = findChild(e, "viewerMenu");
        verify(m.open, "right click opens the menu");
        compare(m.entries[0].id, "copy-image");
        compare(m.entries.length, 6);
        verify(m.targetX >= 300 - 1 && m.targetY >= 200 - 1, "born at the cursor");
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Down); wait(50);
        compare(m.current, 1);
        keyClick(Qt.Key_Right); wait(50);
        compare(m.page, "main", "right only enters Open with");
        m.current = 4; keyClick(Qt.Key_Right); wait(300);
        compare(m.page, "apps", "Open with swaps the rows");
        compare(m.entries[0].id, "back");
        keyClick(Qt.Key_Escape); wait(100);
        compare(m.page, "main", "Esc goes back");
        m.current = 5; keyClick(Qt.Key_Return); wait(50);
        verify(m.open && m.confirmTrash, "trash asks to confirm");
        compare(Viewer.index, 0, "arrows do not change photos with the menu open");
        keyClick(Qt.Key_Escape); wait(400);
        verify(!m.open, "Esc closes");
        mouseClick(e, 300, 200, Qt.RightButton); wait(300);
        mouseClick(e, 20, 20); wait(300);
        verify(!m.open, "click outside closes");
        mouseClick(e, 880, 540, Qt.RightButton); wait(400);
        verify(m.targetX + m.targetW <= 900 && m.targetY + m.targetH <= 560, "flips at the corner");
        e.grabToImage(function(r) { r.saveToFile("/tmp/viewer-test/menu.png"); });
        wait(300);
    }

    function test_hide() {
        Viewer.files = ["/tmp/viewer-test/photos/4-last.png", "/tmp/viewer-test/photos/3-other.png"];
        Viewer.index = 0;
        var e = createTemporaryObject(comp, tc);
        wait(600);
        mouseMove(e, 450, 280); wait(50);
        verify(e.hot, "moving shows the controls");
        mouseClick(e, 450, 280); wait(100);
        verify(e.stashed && !e.hot, "click on empty space hides them");
        mouseMove(e, 470, 300); wait(50);
        mouseMove(e, 430, 260); wait(50);
        verify(!e.hot, "moving in the middle does not bring them back");
        keyClick(Qt.Key_Right); wait(100);
        verify(!e.hot, "neither does a key");
        mouseClick(e, 450, 280); wait(100);
        verify(!e.stashed && e.hot, "another click brings them back");
        mouseClick(e, 450, 280); wait(100);
        verify(e.stashed, "and another hides them again");
        mouseMove(e, 450, 555); wait(50);
        verify(!e.stashed && e.hot, "going to the bottom edge brings them back");
        mouseMove(e, 450, 280); wait(50);
        mouseDoubleClickSequence(e, 450, 280); wait(100);
        verify(e.stashed, "double click: the second click does not toggle them");
    }

    function test_magnifier() {
        Viewer.files = ["/tmp/viewer-test/photos/4-last.png", "/tmp/viewer-test/photos/3-other.png"];
        Viewer.index = 0;
        var e = createTemporaryObject(comp, tc);
        wait(600);
        var l = findChild(e, "viewerMagnifier");
        verify(l !== null, "the magnifier exists");
        compare(l.open, false, "starts closed");
        compare(l.activeVisible, false, "draws nothing at rest");

        // Holding Z opens the magnifier; releasing it closes it.
        mouseMove(e, 450, 280); wait(50);
        keyPress(Qt.Key_Z); wait(150);
        verify(e.magnifierOpen && l.open, "holding Z opens the magnifier");
        verify(l.progress > 0.2, "entry spring advances");

        // The wheel with the magnifier open changes its magnification (1.3 to 4) without touching the photo zoom.
        var photoZoomBefore = e.viewer.zoom;
        mouseWheel(e, 450, 280, 0, 120); wait(50);
        verify(l.zoom > 1.8, "wheel up raises the magnification");
        compare(e.viewer.zoom, photoZoomBefore, "wheel with magnifier leaves the photo zoom alone");
        for (var i = 0; i < 15; i++)
            mouseWheel(e, 450, 280, 0, 120);
        compare(l.zoom, 4.0, "upper limit 4.0");
        for (var j = 0; j < 25; j++)
            mouseWheel(e, 450, 280, 0, -120);
        compare(l.zoom, 1.3, "lower limit 1.3");

        keyRelease(Qt.Key_Z); wait(400);
        verify(!e.magnifierOpen && !l.open, "releasing Z closes the magnifier");
        compare(l.activeVisible, false, "back to opacity 0");

        // Spam test: opening and closing fast neither jams nor breaks.
        for (var k = 0; k < 6; k++) {
            keyPress(Qt.Key_Z); wait(30);
            keyRelease(Qt.Key_Z); wait(30);
        }
        wait(400);
        verify(!e.magnifierOpen && !l.activeVisible, "spam test closes cleanly");

        // Holding right click opens the magnifier and releasing does NOT open the menu.
        var m = findChild(e, "viewerMenu");
        mousePress(e, 420, 260, Qt.RightButton);
        wait(250);
        verify(e.magnifierOpen, "holding right click opens the magnifier");
        mouseRelease(e, 420, 260, Qt.RightButton);
        wait(350);
        verify(!e.magnifierOpen, "releasing right click closes the magnifier");
        verify(!m.open, "release after holding does not open the menu");
        mouseMove(e, 10, 10); wait(20);
    }
}
