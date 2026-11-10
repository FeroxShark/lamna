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

    function test_menu() {
        Visor.files = ["/tmp/visor-prueba/fotos/4-ultima.png", "/tmp/visor-prueba/fotos/3-otra.png"];
        Visor.index = 0;
        var e = createTemporaryObject(comp, tc);
        wait(600);
        mouseClick(e, 300, 200, Qt.RightButton); wait(400);
        var m = findChild(e, "menuVisor");
        verify(m.open, "click derecho abre el menú");
        compare(m.entries[0].id, "copiar-imagen");
        compare(m.entries.length, 6);
        verify(m.targetX >= 300 - 1 && m.targetY >= 200 - 1, "nace en el cursor");
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Down); wait(50);
        compare(m.current, 1);
        keyClick(Qt.Key_Right); wait(50);
        compare(m.page, "main", "derecha sólo entra en Abrir con");
        m.current = 4; keyClick(Qt.Key_Right); wait(300);
        compare(m.page, "apps", "Abrir con cambia las filas");
        compare(m.entries[0].id, "volver");
        keyClick(Qt.Key_Escape); wait(100);
        compare(m.page, "main", "Esc vuelve");
        m.current = 5; keyClick(Qt.Key_Return); wait(50);
        verify(m.open && m.confirmTrash, "la papelera pide confirmar");
        compare(Visor.index, 0, "las flechas no cambian de foto con el menú abierto");
        keyClick(Qt.Key_Escape); wait(400);
        verify(!m.open, "Esc cierra");
        mouseClick(e, 300, 200, Qt.RightButton); wait(300);
        mouseClick(e, 20, 20); wait(300);
        verify(!m.open, "click afuera cierra");
        mouseClick(e, 880, 540, Qt.RightButton); wait(400);
        verify(m.targetX + m.targetW <= 900 && m.targetY + m.targetH <= 560, "en la esquina se da vuelta");
        e.grabToImage(function(r) { r.saveToFile("/tmp/visor-prueba/menu.png"); });
        wait(300);
    }

    function test_esconder() {
        Visor.files = ["/tmp/visor-prueba/fotos/4-ultima.png", "/tmp/visor-prueba/fotos/3-otra.png"];
        Visor.index = 0;
        var e = createTemporaryObject(comp, tc);
        wait(600);
        mouseMove(e, 450, 280); wait(50);
        verify(e.hot, "mover muestra los controles");
        mouseClick(e, 450, 280); wait(100);
        verify(e.stashed && !e.hot, "click en el vacío los esconde");
        mouseMove(e, 470, 300); wait(50);
        mouseMove(e, 430, 260); wait(50);
        verify(!e.hot, "mover en el medio no los trae");
        keyClick(Qt.Key_Right); wait(100);
        verify(!e.hot, "una tecla tampoco");
        mouseClick(e, 450, 280); wait(100);
        verify(!e.stashed && e.hot, "otro click los trae");
        mouseClick(e, 450, 280); wait(100);
        verify(e.stashed, "y otro los vuelve a esconder");
        mouseMove(e, 450, 555); wait(50);
        verify(!e.stashed && e.hot, "ir al borde de abajo los trae");
        mouseMove(e, 450, 280); wait(50);
        mouseDoubleClickSequence(e, 450, 280); wait(100);
        verify(e.stashed, "doble click: el segundo click no los alterna");
    }
}
