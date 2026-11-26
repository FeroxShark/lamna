pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// El material del vidrio y lo que el vidrio líquido necesita saber del
// sistema (docs/vidrio-liquido.md), sin nada del shell: lo usa el shell
// (theme/Theme toma de acá material, borde, sombra y `liquid`) y cualquier
// otra config de Quickshell que enlace esta carpeta como `vidrio/` en su
// raíz (`import qs.vidrio`; ver CLAUDE.md del shell).
//
//     Vidrio.material.regular            el tinte (thin, regular, thick, opaque)
//     Vidrio.outline, Vidrio.sheen       contorno y brillo de arriba, como la pastilla
//     Vidrio.wallOf("DP-2")              "file:///…jpg" a refractar, o ""
//     Vidrio.movingOn("DP-2")            el fondo es un video (solo el borde)
//     Vidrio.covers("DP-2", rect)        una ventana a la vista se cruza con rect
//
// El fondo de cada monitor sale de ~/.config/fondo/<salida> o, si no está,
// de ~/.config/fondo/todos (una línea con la ruta, el formato de
// fondo-poner y de fondo/ del shell). El shell pone en `fondo` su
// fondo/Fondo para que el vidrio siga también los previews del selector;
// mientras tanto (y en las otras configs) se leen los archivos acá.
//
// Los valores ajustables viven en tokens.json, al lado; se recarga solo al
// guardarlo.
Singleton {
    id: root

    // tokens.json ya se leyó.
    readonly property bool ready: tokensFile.loaded

    // --- Material ---------------------------------------------------------

    // Tinte del vidrio.
    readonly property color surface: "#101217"
    // Más opacidad = más separación del fondo. El blur lo pone Hyprland (una
    // layerrule por namespace de la capa).
    readonly property QtObject material: QtObject {
        readonly property color thin: root.alpha(root.surface, root.tuning.material.thin)
        readonly property color regular: root.alpha(root.surface, root.tuning.material.regular)
        readonly property color thick: root.alpha(root.surface, root.tuning.material.thick)
        // Para legibilidad crítica.
        readonly property color opaque: root.alpha(root.surface, root.tuning.material.opaque)
    }
    // El radio de siempre (Theme.radius.lg del shell).
    readonly property int radius: 20

    // Borde interno de luz: más claro arriba, más tenue abajo.
    readonly property color edgeTop: alpha("#ffffff", tuning.edge.top)
    readonly property color edgeBottom: alpha("#ffffff", tuning.edge.bottom)
    readonly property int edgeWidth: 1
    // Contorno fino del tono contrario al tinte y brillo de arriba (los de
    // la pastilla con el acento neutro; el shell usa los suyos, con el
    // acento elegido). Surface los deja transparentes si no se le pasan.
    readonly property color outline: alpha(mix("#f4f5f7", "#d3d7de", 0.75), 0.3)
    readonly property int outlineWidth: 1
    readonly property color sheen: alpha("#f4f5f7", 0.07)

    // Sombra: grande, suave y hacia abajo. Su alfa máximo fuera del vidrio
    // es la mitad de `tuning.shadow`, justo en el borde de abajo.
    readonly property color shadow: alpha("#000000", tuning.shadow)
    readonly property int shadowBlur: 32
    readonly property int shadowOffset: 8
    // Lo que la sombra sobresale del vidrio: la ventana tiene que dejar este
    // margen libre alrededor de cada Surface elevada.
    readonly property int shadowMargin: shadowBlur / 2

    // El sólido opaco de Surface.solid (el modo gamer del shell).
    readonly property color solidColor: "#07080b"

    // Vidrio líquido: el vidrio refracta el fondo de pantalla como una lente
    // (fuerte en el borde, nada en el centro), separa un poco los colores en
    // el borde y lleva un brillo que sigue a una luz (el cursor encima, si no
    // una luz fija arriba a la izquierda de la pantalla).
    readonly property QtObject liquid: QtObject {
        // Cuántos px se corre el fondo justo en el borde.
        readonly property real refraction: root.tuning.liquid.refraction
        // Ancho de la curva de la lente desde el borde hacia adentro (px):
        // más adentro el fondo se ve derecho.
        readonly property real bezel: root.tuning.liquid.bezel
        // Separación de R y B respecto de G en el borde (fracción del corrimiento).
        readonly property real aberration: root.tuning.liquid.aberration
        // Intensidad del brillo especular del borde (0..1).
        readonly property real specular: root.tuning.liquid.specular
        // Esmerilado del fondo refractado (sesgo de mipmap: 0 = nítido).
        readonly property real frost: root.tuning.liquid.frost
        // La curva como fracción del lado corto del vidrio (tope: bezel).
        readonly property real bezelRatio: 0.22
        // El corrimiento como fracción de la curva (tope: refraction).
        readonly property real refractionRatio: 0.6
        // Aumento del centro, como una lupa (1 = nada).
        readonly property real zoom: root.tuning.liquid.zoom
        // Resolución de la textura del fondo respecto del monitor.
        readonly property real resolution: root.tuning.liquid.resolution
        // La luz fija, en fracción del monitor (puede caer fuera).
        readonly property point light: Qt.point(-0.1, -0.6)
        // Exponente del brillo: más alto, más angosto.
        readonly property real shininess: 3
        // Ancho de la línea de brillo pegada al borde (px).
        readonly property real specularWidth: 2.5
        // Con el material más opaco que esto no hay nada que refractar.
        readonly property real opaqueAbove: 0.9
    }

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
    // De `a` a `b` (t de 0 a 1), canal por canal.
    function mix(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }

    // --- Lo de atrás --------------------------------------------------------

    // SHELL_LIQUID=0 apaga la refracción (el brillo queda);
    // SHELL_LIQUID=force refracta aunque haya una ventana debajo (solo para
    // capturas y pruebas).
    readonly property string _liquidEnv: Quickshell.env("SHELL_LIQUID") || Quickshell.env("SHELL_LIQUIDO") || "" // lang-check: no
    readonly property bool enabled: _liquidEnv !== "0"
    readonly property bool forced: _liquidEnv === "force" || _liquidEnv === "forzar" // lang-check: no

    // --- Vidrio del compositor (HyprGlass) ----------------------------------

    // Con el plugin HyprGlass activo, Hyprland refracta de verdad lo que hay
    // detrás de las capas que tiene registradas (hg.layer(namespace) en
    // ~/.config/hypr/hyprland.lua) y reemplaza ahí el blur. En esas capas
    // Surface no dibuja su lente ni su borde ni su sombra: solo el relleno
    // `compositorFill`, el brillo `compositorSheen` y el contenido (ver abajo). Se mira al
    // arrancar y con cada recarga de la config de Hyprland
    // (`hyprctl -j hyprglass status`: active y layers.active).
    // GLASS_COMPOSITOR=1 o 0 lo fija a mano.
    readonly property string _compositorEnv: Quickshell.env("GLASS_COMPOSITOR") || Quickshell.env("VIDRIO_COMPOSITOR") || "" // lang-check: no
    readonly property bool compositor: _compositorEnv === "1" ? true : _compositorEnv === "0" ? false : _hyprglass
    // Las capas que HyprGlass maneja (copia de la lista de hyprland.lua; el
    // plugin no la expone). Una config con su capa registrada allá y no acá
    // pone `compositorGlass: Vidrio.compositor` en su Surface.
    readonly property list<string> compositorLayers: ["shell-maqueta", "shell-notifs", "shell-overview", "shell-configuracion", "shell-fondos", "portapapeles-shell", "atajos-shell"]
    // En modo compositor (HyprGlass dibuja lente, canto y sombra) una Surface
    // translúcida pinta solo un relleno NEGRO muy leve (alfa `compositorFill`)
    // y, si `compositorSheen` > 0, un brillo blanco tenue de arriba. Sin borde,
    // sin luz del cursor y sin sombra. Ojo: el alfa del relleno no puede bajar
    // de 0,06, porque el plugin recorta la forma con mask_threshold 0,03 y una
    // sombra o relleno más leve se volvería vidrio. El brillo blanco va en 0
    // (apagado) porque aclara el vidrio y se ve gris sobre fondo oscuro.
    readonly property real compositorFill: 0.06
    readonly property real compositorSheen: 0.0
    // Solo lo usa el vidrio del compositor en modo no plano (material opaco).
    readonly property real compositorTint: 0.18

    property bool _hyprglass: false
    Process {
        id: hyprglassCheck

        command: ["hyprctl", "-j", "hyprglass", "status"]
        running: root._compositorEnv === ""
        stdout: StdioCollector {
            onStreamFinished: {
                let on = false;
                try {
                    const s = JSON.parse(text);
                    on = !!s.active && !!s.features?.layers?.active;
                } catch (e) {
                    // Sin el plugin hyprctl contesta texto, no JSON.
                }
                root._hyprglass = on;
            }
        }
    }
    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent) {
            if (event.name === "configreloaded" && root._compositorEnv === "")
                hyprglassCheck.running = true;
        }
    }

    // Quien sabe qué fondo hay en cada monitor: un objeto con
    // pathOf(salida), imageOf(ruta) e isVideo(ruta) (el fondo/Fondo del
    // shell). null = leer los archivos acá.
    property var wallpaper: null

    readonly property string home: Quickshell.env("HOME")
    // SHELL_WALLPAPER_CONFIG: otro directorio (instancias de prueba), como fondo/.
    readonly property string _fondoDirEnv: Quickshell.env("SHELL_WALLPAPER_CONFIG") || Quickshell.env("SHELL_FONDO_CONFIG") || "" // lang-check: no
    readonly property string fondoDir: _fondoDirEnv || (home + "/.config/fondo/")
    // Donde fondo/miniaturas.sh del shell deja el frame fijo de cada video.
    readonly property string videoFrames: (Quickshell.env("XDG_CACHE_HOME") || (home + "/.cache")) + "/shell/fondos/videos/"
    readonly property list<string> videoExts: ["mp4", "webm", "mkv", "mov", "m4v"]

    function isVideo(path: string): bool {
        if (wallpaper)
            return wallpaper.isVideo(path);
        const dot = path.lastIndexOf(".");
        return dot > 0 && videoExts.indexOf(path.substring(dot + 1).toLowerCase()) >= 0;
    }
    function imageOf(path: string): string {
        if (wallpaper)
            return wallpaper.imageOf(path);
        return isVideo(path) ? videoFrames + Qt.md5(path) + ".jpg" : path;
    }
    function pathOf(output: string): string {
        if (wallpaper)
            return wallpaper.pathOf(output);
        return _files[output] || _files.todos || "";
    }

    function wallOf(output: string): string {
        if (!enabled || !output)
            return "";
        const path = pathOf(output);
        return path ? "file://" + imageOf(path) : "";
    }
    // El fondo se mueve (video): la imagen es un frame fijo, así que solo se
    // refracta el borde (donde el esmerilado y la curva tapan la diferencia)
    // y el centro queda con el blur de Hyprland, que sí ve el video.
    function movingOn(output: string): bool {
        if (!output)
            return false;
        const path = pathOf(output);
        return !!path && isVideo(path);
    }

    // Alguna ventana a la vista en `output` se cruza con `r` (coordenadas
    // del monitor): lo de atrás no es el fondo.
    function covers(output: string, r: rect): bool {
        return VisibleWindows.covers(output, r);
    }

    // Lo que dicen los archivos: { todos: ruta, <salida>: ruta }.
    property var _files: ({})
    function _setFile(name: string, path: string) {
        if ((_files[name] || "") === path)
            return;
        const f = Object.assign({}, _files);
        f[name] = path;
        _files = f;
    }

    Instantiator {
        active: root.wallpaper === null && root.enabled
        model: ["todos"].concat(Quickshell.screens.map(s => s.name))

        delegate: FileView {
            id: reader

            required property string modelData

            path: root.fondoDir + modelData
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: root._setFile(modelData, text().split("\n")[0].trim())
            onLoadFailed: root._setFile(modelData, "")
        }
    }

    // --- tokens.json --------------------------------------------------------

    // Los de acá abajo son solo el respaldo si tokens.json falta o está roto.
    readonly property JsonAdapter tuning: JsonAdapter {
        property JsonObject material: JsonObject {
            property real thin: 0.26
            property real regular: 0.32
            property real thick: 0.4
            property real opaque: 0.94
        }
        property JsonObject edge: JsonObject {
            property real top: 0.2
            property real bottom: 0.12
        }
        property real shadow: 0.16
        property JsonObject liquid: JsonObject {
            property real refraction: 26
            property real bezel: 44
            property real aberration: 0.06
            property real specular: 1.0
            property real frost: 1.0
            property real zoom: 1.04
            property real resolution: 1.0
        }
    }

    FileView {
        id: tokensFile

        path: decodeURIComponent(Qt.resolvedUrl("tokens.json").toString().replace(/^file:\/\//, ""))
        adapter: root.tuning
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: error => console.warn("Vidrio: could not read tokens.json:", FileViewError.toString(error)) // i18n: no
    }
}
