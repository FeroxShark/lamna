// i18n: no
import QtQuick
import QtTest
import Quickshell

// La ausencia de Ferox en FondoVideo, con el lanzador falso (stubs/Quickshell/
// Fake.qml): ningún mpvpaper de verdad. Esperas acortadas por
// SHELL_FONDO_AUSENCIA_MS = 300 (corte), 300 (ocultar), 40 (leer), 200 (reintento).
// Las pruebas corren en orden y comparten el singleton: cada una parte de donde
// dejó la anterior.
TestCase {
    id: tc
    name: "ausencia"
    when: true

    readonly property string activo: "/tmp/fp/run/idle-mode/activo"
    readonly property var fv: FondoVideo

    function test_1_arranca_uno() {
        verify(fv.enabled);
        tryVerify(() => Fake.starts.length === 1, 2000, "arranca un mpvpaper");
        compare(Fake.alive, 1);
        compare(fv.cortado, false);
        Fake.frame();
        compare(fv.readyPath("DP-1"), "/tmp/fp/video.mp4", "con su primer cuadro el video está a la vista");
    }

    function test_2_parpadeo_rapido_no_toca_nada() {
        Fake.setFile(activo, true);
        wait(150); // < 300 ms de ausencia sostenida
        Fake.setFile(activo, false);
        wait(700);
        compare(fv.cortado, false);
        compare(Fake.starts.length, 1, "no hubo un segundo mpvpaper");
        compare(Fake.alive, 1, "y el primero sigue");
    }

    function test_3_ausencia_sostenida_corta() {
        Fake.setFile(activo, true);
        tryVerify(() => fv.cortado, 2000, "tras la espera se corta");
        compare(fv.readyPath("DP-1"), "", "primero se oculta el video: queda el frame fijo");
        compare(Fake.alive, 1, "y se espera antes de matarlo");
        tryVerify(() => Fake.alive === 0, 2000, "después se termina el proceso");
        wait(800);
        compare(Fake.starts.length, 1, "durante la ausencia no se relanza");
        compare(Fake.alive, 0);
    }

    function test_4_vuelve_una_vez() {
        Fake.capasText = Fake.layers(3);
        Fake.setFile(activo, false);
        tryVerify(() => Fake.alive === 1, 2000, "al volver Ferox el fondo de video vuelve");
        wait(800);
        compare(Fake.starts.length, 2, "una sola vez");
        compare(Fake.alive, 1);
        compare(fv.cortado, false);
        Fake.frame();
        compare(fv.readyPath("DP-1"), "/tmp/fp/video.mp4");
    }

    function test_5_no_relanza_en_pleno_episodio() {
        Fake.capasText = Fake.layers(20); // superficies huérfanas en curso
        Fake.setFile(activo, true);
        tryVerify(() => fv.cortado && Fake.alive === 0, 3000);
        Fake.setFile(activo, false);
        tryVerify(() => Fake.hyprctlCalls >= 2, 2000, "mira las superficies antes de relanzar");
        wait(900); // varios reintentos
        compare(Fake.alive, 0, "con el episodio en curso no se relanza");
        compare(Fake.starts.length, 2);
        Fake.capasText = Fake.layers(3); // pasó el episodio
        tryVerify(() => Fake.alive === 1, 2000, "pasado el episodio vuelve");
        wait(500);
        compare(Fake.starts.length, 3, "una sola vez");
    }

    function test_6_vuelve_antes_de_matarlo() {
        Fake.frame();
        compare(fv.readyPath("DP-1"), "/tmp/fp/video.mp4");
        Fake.setFile(activo, true);
        tryVerify(() => fv.cortado, 2000);
        compare(fv.readyPath("DP-1"), "");
        Fake.setFile(activo, false); // dentro de la espera de ocultar (300 ms)
        wait(900);
        compare(Fake.alive, 1, "sigue el mismo proceso");
        compare(Fake.starts.length, 3, "no se lanzó otro");
        compare(fv.readyPath("DP-1"), "/tmp/fp/video.mp4", "y el video se vuelve a ver");
    }

    function test_7_nunca_dos_a_la_vez() {
        compare(Fake.maxAlive, 1);
    }
}
