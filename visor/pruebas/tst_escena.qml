import QtQuick
import QtTest

TestCase {
    id: tc
    name: "escena"
    width: 900; height: 560
    visible: true
    when: windowShown

    Component { id: comp; Escena { anchors.fill: parent } }

    function test_input() {
        Visor.files = ["/tmp/visor-prueba/fotos/4-ultima.png", "/tmp/visor-prueba/fotos/3-otra.png", "/tmp/visor-prueba/fotos/2-basica.png", "/tmp/visor-prueba/fotos/1-planes-y-precios.png"];
        Visor.index = 3;
        var e = createTemporaryObject(comp, tc);
        wait(600);
        compare(e.activeFocus, true);
        keyClick(Qt.Key_Right); wait(100);
        compare(Visor.index, 0, "Right en 4/4 da la vuelta a 1/4");
        keyClick(Qt.Key_Left); wait(100);
        compare(Visor.index, 3, "Left en 1/4 da la vuelta a 4/4");
        mouseMove(e, 450, 280); wait(50);
        mouseWheel(e, 450, 280, 0, 120); wait(100);
        compare(Visor.index, 3, "rueda en una foto no cambia de imagen");
        verify(e.viewer.zoom > 1, "rueda arriba = zoom");
        mouseWheel(e, 450, 280, 0, -120); wait(100);
        mouseWheel(e, 450, 280, 0, 120, Qt.NoButton, Qt.ControlModifier); wait(100);
        compare(Visor.index, 3, "Ctrl+rueda no cambia de imagen");
        verify(e.viewer.zoom > 1, "Ctrl+rueda = zoom");
        keyClick(Qt.Key_0); wait(100);
        compare(e.viewer.zoom, 1, "0 restablece");
        wait(400);
        e.grabToImage(function(r) { r.saveToFile("/tmp/visor-prueba/captura.png"); });
        wait(300);
        // flechas: izquierda y derecha, centradas verticalmente
        mouseMove(e, 40, 280); wait(300);
        mouseClick(e, 40, 280); wait(100);
        compare(Visor.index, 2, "click flecha izquierda = anterior");
        mouseClick(e, 900 - 40, 280); wait(100);
        compare(Visor.index, 3, "click flecha derecha = siguiente");
        mouseClick(e, 900 - 40, 280); wait(100);
        compare(Visor.index, 0, "click flecha derecha en la última da la vuelta");
        mouseWheel(e, 40, 280, 0, 120); wait(100);
        compare(Visor.index, 0, "rueda sobre una flecha tampoco cambia de imagen");
    }
}
