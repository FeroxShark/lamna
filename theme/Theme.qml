pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Único lugar donde viven color, forma, espaciado, tipografía y materiales
// (SMOOTHNESS §6). Los componentes usan estos tokens, nunca valores sueltos.
//
// Lo que ajusta Ferox (transparencias, opacidades, densidad, fuente) sale de
// tokens.json, que se recarga solo al guardarlo: no hace falta reiniciar.
Singleton {
    id: root

    // tokens.json ya se leyó y la fuente elegida está cargada. La entrada del
    // shell espera a esto para no mostrar un frame con los valores de respaldo.
    readonly property bool ready: file.loaded && fontFile.status !== FontLoader.Loading

    // --- Color (§6.4) -----------------------------------------------------

    // Tinte del vidrio.
    readonly property color surface: "#101217"
    // El `onSurface` de §6.4. QML reserva los nombres que empiezan con "on"
    // para handlers de señales, por eso se llama `text`.
    readonly property color text: alpha("#ffffff", tuning.text.primary)
    readonly property color textMuted: alpha("#ffffff", tuning.text.secondary)
    readonly property color textDisabled: alpha("#ffffff", tuning.text.disabled)
    // Provisorio y neutro: el acento definitivo sale del wallpaper. Lo
    // pisa el que se elige en la Configuración (services/Ajustes).
    readonly property color accentDefault: "#d3d7de"
    property color accent: accentDefault
    // El texto sobre el acento: oscuro, salvo que el acento elegido sea
    // oscuro (uno sacado de la pantalla puede serlo).
    readonly property color accentText: luma(accent) < 0.45 ? stripLight : surface
    // Los acentos para elegir en la Configuración, además del de la
    // pantalla (provisorios, hasta que los vea Ferox): el neutro y tonos
    // claros que se leen con texto oscuro encima.
    readonly property list<color> accentSwatches: [accentDefault, "#8fb5f0", "#7fd1c7", "#9ad48a", "#f0c27a", "#f0a08a", "#eaa0c8", "#b9a3f0"]
    readonly property color warning: "#f2c35a"
    readonly property color critical: "#f26d6d"
    readonly property color success: "#7ad69b"
    // Borde interno de luz: más claro arriba, más tenue abajo.
    readonly property color edgeTop: alpha("#ffffff", tuning.edge.top)
    readonly property color edgeBottom: alpha("#ffffff", tuning.edge.bottom)
    readonly property color shadow: alpha("#000000", tuning.shadow)
    // Oscurecido de lo que no está elegido (el selector de capturas).
    readonly property color scrim: alpha("#000000", tuning.scrim)
    // La vista de workspaces (Super sostenida, `overview/`): una tira de vidrio
    // debajo de la pastilla con una miniatura en vivo por workspace. Alto de
    // cada miniatura; el ancho sale de la proporción del monitor.
    readonly property int wsTileHeight: 100
    // Lo más chicas que se achican si no entran todas (muchos workspaces).
    readonly property int wsTileMinHeight: 56
    // Qué parte del ancho del monitor puede ocupar la tira entera.
    readonly property real wsStripMaxWidth: 0.9
    // El activo de la vista de Super se tiene que ver de un vistazo (Ferox
    // 2026-11-11): anillo de acento más grueso que el foco común, y las
    // demás miniaturas bajo un velo de `scrim` con esta opacidad.
    readonly property int wsActiveRing: 3
    readonly property real wsInactiveDim: 0.5
    // Capas de feedback de Pressable (§4). Se suman: presionado = hover + press.
    readonly property color hoverTint: alpha("#ffffff", tuning.feedback.hover)
    readonly property color pressTint: alpha("#ffffff", tuning.feedback.press)
    // Riel de un Slider (la parte sin llenar).
    readonly property color track: alpha("#ffffff", tuning.feedback.track)
    // Opacidad de un control silenciado (el slider y el número del volumen
    // con el sistema en mute).
    readonly property real mutedOpacity: tuning.feedback.muted
    // Relleno del workspace activo cuando tiene ventanas: el acento, pero
    // translúcido, así los íconos encima se leen.
    readonly property color activeFill: alpha(accent, tuning.feedback.active)
    // Las tarjetas dentro de un panel (la Configuración): un velo apenas
    // más claro que el vidrio, la línea que separa sus filas y el fondo de
    // un ícono suelto (la baldosa de un símbolo).
    readonly property color card: alpha("#ffffff", tuning.feedback.hover * 0.6)
    readonly property color divider: alpha("#ffffff", tuning.feedback.hover * 0.8)
    readonly property color tile: alpha("#ffffff", tuning.feedback.hover * 1.2)
    // El color del nivel de volumen (el aviso de volumen, Ferox 2026-10-07:
    // "no veo que cambie de color según el nivel"). Continuo, por tramos
    // (levelColor): bajo frío, a la mitad el acento, cerca de 100 % cálido,
    // pasando 100 % la advertencia y a 150 % lo crítico; en mute, gris.
    readonly property color levelLow: "#7fa9dc"
    readonly property color levelHigh: "#e9b47f"
    readonly property color levelMuted: "#8a8f99"
    // Desde dónde el nivel es del todo advertencia: el tramo de más de 100 %
    // de la barra del aviso arranca de este color (maquetas/VolumeOsd).
    readonly property real levelWarnAt: 1.1
    // Dónde cae cada color, en nivel (1 = 100 %).
    readonly property var levelStops: [
        { at: 0, color: levelLow },
        { at: 0.5, color: accent },
        { at: 1, color: levelHigh },
        { at: levelWarnAt, color: warning },
        { at: 1.5, color: critical }
    ]
    // El aviso de volumen, mientras se ve, es esta vez la pastilla (Ferox
    // 2026-10-07: el doble era "un abuso"): crece hacia abajo y a los
    // costados, sin mover lo que tapa (MaquetaA). Lo de adentro se dibuja a
    // este tamaño y se achica, así llega nítido.
    readonly property real osdScale: 1.3

    // La barra y su aviso de volumen se distinguen del fondo (Ferox
    // 2026-10-07: "es plana, a veces parece que no es nada"):
    // El tinte del vidrio es oscuro: el contorno y el brillo van del lado claro.
    readonly property bool surfaceDark: luma(surface) < 0.5
    // El tono contrario al tinte del vidrio: claro si es oscuro, oscuro si es claro.
    readonly property color surfaceContrary: surfaceDark ? stripLight : stripDark
    // Contorno fino de la barra, del tono contrario, en el borde de afuera.
    // Lleva el acento mezclado (outlineAccent): el elegido en la
    // Configuración se ve en la pastilla (Ferox 2026-10-09: "no se ve
    // reflejado en ningún lado"). Con el neutro de siempre casi no cambia.
    readonly property real outlineAccent: 0.75
    readonly property color outline: alpha(mix(surfaceContrary, accent, outlineAccent), 0.3)
    // Ancho del contorno de la barra (px).
    readonly property int outlineWidth: 1
    // Brillo arriba del vidrio de la barra, que se apaga hacia abajo: le da cuerpo.
    readonly property color sheen: alpha(surfaceContrary, 0.07)
    // El contorno de una notificación crítica (notifs/), en lugar de `outline`.
    readonly property color criticalOutline: alpha(critical, 0.6)

    // Micrófono muteado (mute/ y la lengüeta de maquetas/MaquetaA): un
    // marco rojo inset en cada pantalla y una lengüeta de vidrio que cuelga
    // de la pastilla. Provisorios, hasta que los vea Ferox.
    // El marco: separación del borde y radio de su línea; corchetes
    // hasta `muteFrameArm` de cada esquina y una marca de medio ancho
    // `muteFrameMark` en el medio de cada borde; la línea fina va a
    // `muteFrameThinAlpha`. El resplandor hacia adentro (alcance y alfa) y
    // cuánto se refuerza en las esquinas (alfa extra y alcance). Al mutear
    // el marco aparece entero y, pasados `Motion.muteHoldMs`, baja a
    // `muteFrameRest` (0..1 de esa intensidad): de reojo se lee, no molesta.
    readonly property int muteFrameInset: 10
    readonly property int muteFrameRadius: 14
    readonly property int muteFrameArm: 72
    readonly property int muteFrameMark: 16
    readonly property real muteFrameThick: 2.25
    readonly property real muteFrameThin: 1
    readonly property real muteFrameThinAlpha: 0.3
    readonly property int muteFrameGlowReach: 16
    readonly property real muteFrameGlowAlpha: 0.22
    readonly property real muteFrameCornerBoost: 0.6
    readonly property int muteFrameCornerReach: 90
    readonly property real muteFrameRest: 0.55
    // La lengüeta: ancho, cuánto baja del borde de abajo de la pastilla,
    // radio de abajo y filete cóncavo con que se pega a la pastilla (px); el
    // vidrio es `surface` con `critical` mezclado al `muteDropTint` y alfa
    // `muteDropAlpha`; el ícono (escala sobre su caja de 16 px).
    readonly property int muteDropWidth: 44
    readonly property int muteDropDepth: 28
    readonly property int muteDropRadius: 14
    readonly property int muteDropFillet: 9
    readonly property real muteDropTint: 0.22
    readonly property real muteDropAlpha: 0.55
    readonly property real muteDropIconScale: 1.125
    // Lo que ocupa la lengüeta bajo la pastilla en su máxima caída (con el
    // rebote): lo que la ventana de la pastilla deja libre debajo.
    readonly property int muteDropReach: muteDropDepth + space.md

    // Cursor entre monitores (cursorfx/; pedido de Ferox 2026-10-21).
    // Provisorios, hasta que los vea Ferox. El efecto vive en una franja
    // pegada al borde que se cruzó: `cursorFxDepth` de hondo.
    // Costura: media largura de la línea de luz, su grosor, el alcance del
    // resplandor y cuánto se enciende el centro (blanco). Membrana: a qué
    // profundidad se dibuja (adentro, para que se vea la curva), cuánto se
    // hunde al cruzar, el ancho de la curva y su largo de cada lado. Onda:
    // los radios máximos de los dos anillos. El eco del borde de salida
    // va más corto y tenue. Los dos últimos factores llevan los sliders
    // (0..100) al tamaño y a la intensidad reales.
    readonly property int cursorFxDepth: 96
    readonly property int cursorFxSeamHalf: 280
    readonly property real cursorFxSeamWidth: 3
    readonly property int cursorFxGlow: 16
    readonly property real cursorFxHot: 0.85
    readonly property int cursorFxMembInset: 12
    readonly property int cursorFxMembDip: 24
    readonly property int cursorFxMembSigma: 110
    readonly property int cursorFxMembHalf: 300
    readonly property real cursorFxMembWidth: 2
    readonly property int cursorFxWaveRadius: 22
    readonly property real cursorFxWaveInner: 0.7
    readonly property real cursorFxEchoAlpha: 0.45
    readonly property real cursorFxEchoLength: 0.5
    readonly property real cursorFxSizeMin: 0.5
    readonly property real cursorFxAlphaMin: 0.3
    // Qué tan cerca del borde compartido tiene que estar el cursor, al
    // enterarnos del cambio de monitor, para que cuente como cruce.
    readonly property int cursorFxReach: 64

    // La pastilla con el modo gamer prendido (services/Gamer; pedido de
    // Ferox 2026-10-10: sin blur el vidrio "queda feo y con texto difícil de
    // leer"). No es el vidrio sin blur: es un sólido opaco, casi negro, con
    // el texto en blanco pleno y más peso (`type.*Strong`). Sobre un juego
    // claro lo separa el sólido; sobre uno oscuro, el contorno, más marcado
    // que `outline`. Sin brillo ni sombra: no hay nada que mezclar con lo de
    // atrás. Provisorios, hasta que los vea Ferox.
    readonly property color gamerSurface: "#07080b"
    readonly property color gamerText: "#ffffff"
    // Las etiquetas de los datos ("GPU", "Ping").
    readonly property color gamerTextMuted: alpha("#ffffff", 0.72)
    readonly property color gamerOutline: alpha(mix(stripLight, accent, outlineAccent), 0.65)

    // --- Materiales (§6.1) ------------------------------------------------

    // Más opacidad = más separación del fondo. El blur lo pone Hyprland.
    readonly property QtObject material: QtObject {
        readonly property color thin: root.alpha(root.surface, root.tuning.material.thin)
        readonly property color regular: root.alpha(root.surface, root.tuning.material.regular)
        readonly property color thick: root.alpha(root.surface, root.tuning.material.thick)
        // Para legibilidad crítica.
        readonly property color opaque: root.alpha(root.surface, root.tuning.material.opaque)
    }

    // --- Forma (§6.2) -----------------------------------------------------

    readonly property QtObject radius: QtObject {
        readonly property int xs: 6
        readonly property int sm: 10
        readonly property int md: 14
        readonly property int lg: 20
        readonly property int xl: 28
    }

    // Grilla de 4 px, multiplicada por la densidad y redondeada al píxel.
    readonly property QtObject space: QtObject {
        readonly property int xs: root.dense(4)
        readonly property int sm: root.dense(8)
        readonly property int md: root.dense(12)
        readonly property int lg: root.dense(16)
        readonly property int xl: root.dense(24)
        readonly property int xxl: root.dense(32)
    }

    // Zona de click mínima en la barra (§4).
    readonly property int hitTarget: 32

    // Modo "muesca" de la pastilla (maquetas/Barra): lo que la separa del
    // borde de arriba y de la primera ventana. Un píxel: pegada, no apoyada.
    readonly property int notchGap: 1
    // Pastilla de los laterales (DP-1, DP-2): el hueco arriba y abajo de ella
    // es esta fracción de gaps_out (Ferox 2026-10-07: con gaps_out entero
    // "es demasiado", la mitad de cada lado).
    readonly property real lateralGap: 0.5
    // Modo "flotante": alto de la rayita a la que se repliega la pastilla
    // cuando una ventana la cruza. Ferox la pidió más grande (2026-10-07; era
    // space.xs): impar, para quedar centrada al píxel en la franja de 11 px
    // entre el borde y las ventanas (gaps_out 10 + borde 1), a 2 de cada lado.
    readonly property int strip: 7
    // La rayita es color sólido: un gris entre stripDark y stripLight, el
    // inverso continuo de la luminancia de lo que tiene detrás (lo muestrea
    // maquetas/StripTone): blanca sobre negro, oscura sobre blanco, y sobre
    // un gris el que contraste.
    readonly property color stripDark: surface
    readonly property color stripLight: "#f4f5f7"
    // Luminancia del fondo (0..1) por debajo de la cual la rayita va del lado
    // claro y por encima de la cual va del lado oscuro. En el medio se queda
    // del lado que está: histéresis, para que un fondo gris no la haga
    // saltar de lado.
    readonly property real stripLumaLow: 0.45
    readonly property real stripLumaHigh: 0.55
    // Distancia mínima (en luminancia, 0..1) entre la rayita y el fondo: el
    // inverso (1 - luminancia) se empuja hacia el extremo de su lado hasta
    // cumplirla, así sobre un gris medio nunca queda invisible.
    readonly property real stripContrast: 0.5
    // Lo mínimo que tiene que cambiar el gris de una muestra a otra para que
    // la rayita cambie de color (unos 5 de 255): menos es ruido.
    readonly property real stripGrayStep: 0.02
    // Lo que se mira alrededor de la rayita (px, a los costados y abajo):
    // lo que tiene justo detrás, sin la rayita misma, que sale en la captura.
    readonly property int stripSampleMargin: 2
    // Percentil de los extremos (0..0.5) de lo que hay detrás: el gris se
    // empuja hasta contrastar con el 10 % más claro (rayita clara) o el
    // 10 % más oscuro (rayita oscura), así una zona mixta no la deja
    // invisible.
    readonly property real stripPercentile: 0.1
    // Borde de 1 px (edgeWidth) del tono contrario al de la rayita, por
    // adentro: cuánto del contrario se mezcla sobre el color de la rayita
    // (0..1). 0 = sin borde. Entero (Ferox, 2026-10-07: con 0,25 no se veía).
    readonly property real stripBorder: 1

    // Pantalla de bloqueo (bloqueo/BloqueoVista), provisorio hasta que lo
    // vea Ferox. Hyprland no desenfoca las superficies del lock (no son
    // capas: no hay layerrule), así que el fondo entero se desenfoca en QML:
    // lockBlur (0..1) de lockBlurMax px, y lockDim lo oscurece para que el
    // reloj se lea sobre un fondo claro. Los dos entran con la vista y se
    // van al desbloquear: queda el fondo nítido, el mismo del escritorio.
    readonly property real lockBlur: 1.0
    readonly property int lockBlurMax: 48
    readonly property color lockDim: alpha("#000000", 0.3)
    // Fantasma (sin desenfoque): una sombra redonda y suave detrás del reloj
    // y la info, para que se lean sobre un fondo claro sin tapar el fondo.
    readonly property color lockShade: alpha("#000000", 0.3)
    // Hasta dónde llega esa sombra, en anchos del monitor (el radio donde
    // ya es transparente).
    readonly property real lockShadeReach: 0.42
    // Las pastillas de info del bloqueo (batería, notificaciones, clima):
    // el alto de la pastilla de la barra.
    readonly property int lockChipHeight: hitTarget + space.xs
    // Ancho del campo y de la tarjeta de la música, que van en columna.
    readonly property int lockFieldWidth: space.xxl * 11
    // El reloj gigante del bloqueo (Ferox 2026-11-15, dirección A
    // "Profundidad": detrás del personaje del fondo, fondo/Recorte). Va en
    // Inter Display Bold, con la letra apretada; el tamaño y el lugar, en
    // fracciones del alto del monitor: lockHeroSize el de la fuente,
    // lockHeroTop el borde de arriba de los números. Despierto se achica a
    // lockHeroAwake y sube lockHeroLift.
    readonly property string lockHeroFamily: "Inter Display"
    readonly property real lockHeroSize: 0.37
    readonly property real lockHeroTop: 0.137
    // El espaciado entre letras, en em.
    readonly property real lockHeroTracking: -0.035
    readonly property real lockHeroAwake: 0.62
    readonly property int lockHeroLift: space.xxl + space.sm
    function lockHeroFont(screenHeight: real): font {
        const px = Math.max(1, Math.round(screenHeight * lockHeroSize));
        return Qt.font({
            family: lockHeroFamily,
            pixelSize: px,
            weight: weight.bold,
            letterSpacing: px * lockHeroTracking,
            variableAxes: { "wght": weight.bold },
            features: { "tnum": 1 }
        });
    }
    // Sobre un fondo claro (Ferox 2026-11-15) el reloj y la fecha del
    // bloqueo dejan el blanco y toman el acento del fondo, oscurecido hasta
    // contrastar lockInkContrast con lo que tienen detrás (lockInk). Claro =
    // la luminancia relativa media detrás de los números (fondo/recorte.py)
    // llega a lockInkFrom.
    readonly property real lockInkFrom: 0.35
    readonly property real lockInkContrast: 4.5
    function lockInk(base: color, bgLuma: real): color {
        const target = (bgLuma + 0.05) / lockInkContrast - 0.05;
        const h = Math.max(0, base.hslHue);
        const s = base.hslHue < 0 ? 0 : base.hslSaturation;
        let lo = 0;
        let hi = base.hslLightness;
        if (relLuma(Qt.hsla(h, s, hi, 1)) <= target)
            return Qt.hsla(h, s, hi, 1);
        // La luminosidad más alta (el tono más vivo) que todavía contrasta.
        for (let i = 0; i < 14; i++) {
            const mid = (lo + hi) / 2;
            if (relLuma(Qt.hsla(h, s, mid, 1)) <= target)
                lo = mid;
            else
                hi = mid;
        }
        return Qt.hsla(h, s, lo, 1);
    }
    // Puntos del campo de contraseña: diámetro y separación.
    readonly property int lockDot: space.sm
    readonly property int lockDotGap: space.sm
    // Escala de la que nace un punto nuevo (y a la que vuelve al borrarse).
    readonly property real lockDotFrom: 0.2

    // Punto de grabación (grabacion/) en la punta izquierda de la pastilla o
    // la rayita: color, diámetro (en la rayita, lo que entra) y la opacidad
    // a la que baja en el pulso.
    readonly property color recording: critical
    readonly property int recordingDot: 6
    readonly property real recordingPulseMin: 0.4

    // Borde interno de luz del vidrio y anillo de foco de teclado.
    readonly property int edgeWidth: 1
    readonly property int focusWidth: 2

    // Sombra del vidrio (§6.1): grande, suave y hacia abajo. Su alfa máximo
    // fuera del vidrio es la mitad de `tuning.shadow`, justo en el borde de
    // abajo; de ahí sale el ignore_alpha de Hyprland (CLAUDE.md §8).
    readonly property int shadowBlur: 32
    readonly property int shadowOffset: 8
    // Lo que la sombra sobresale del vidrio: la ventana tiene que dejar este
    // margen libre alrededor de cada Surface elevada.
    readonly property int shadowMargin: shadowBlur / 2

    // Vidrio líquido (Surface + ui/shaders/glass.frag, docs/vidrio-liquido.md):
    // el vidrio refracta el fondo de pantalla como una lente (fuerte en el
    // borde, nada en el centro), separa un poco los colores en el borde y
    // lleva un brillo que sigue a una luz (el cursor encima, si no una luz
    // fija arriba a la izquierda de la pantalla). Los valores ajustables
    // viven en tokens.json (`liquid`).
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

    // --- Tipografía (§6.3) ------------------------------------------------

    // Sale de tokens.json. La elige Ferox con el probador de fuentes
    // (debug/FontLab.qml), que la cambia en vivo con setFont() y la guarda con
    // saveFont().
    readonly property string fontFamily: tuning.font.family
    // Carpeta de las fuentes que no están instaladas en el sistema.
    readonly property string fontDir: Quickshell.shellPath("fonts/candidatas")
    // En 1080p de baja densidad el texto chico necesita el hinting nativo.
    readonly property int textRenderType: Text.NativeRendering

    readonly property QtObject weight: QtObject {
        readonly property int regular: Font.Normal
        readonly property int medium: Font.Medium
        readonly property int semibold: Font.DemiBold
        readonly property int bold: Font.Bold
    }

    // Para `font: Theme.type.body`. Todas traen dígitos tabulares.
    readonly property QtObject type: QtObject {
        readonly property font caption: root.font(11, root.weight.regular)
        readonly property font label: root.font(12, root.weight.medium)
        readonly property font body: root.font(13, root.weight.regular)
        // Con más peso, para el modo gamer (la fecha y los datos de la
        // pastilla sobre el sólido, `gamerSurface`).
        readonly property font labelStrong: root.font(12, root.weight.semibold)
        readonly property font bodyStrong: root.font(13, root.weight.semibold)
        readonly property font title: root.font(16, root.weight.semibold)
        readonly property font display: root.font(32, root.weight.semibold)
        // El de los monitores sin campo: chico, ahí lo que se ve es el fondo.
        readonly property font heroSmall: root.font(48, root.weight.medium)
        // La fecha del bloqueo, arriba del reloj gigante (lockHeroFont).
        readonly property font lockDate: root.font(28, root.weight.semibold)
    }

    // Íconos de la Configuración (configuracion/Simbolo): Material Symbols
    // Rounded, por nombre de ligadura ("palette", "memory"...). Más redonda
    // que la Outlined, como el resto del shell.
    readonly property string symbolFamily: "Material Symbols Rounded"

    // --- Helpers ----------------------------------------------------------

    // Luminancia relativa (0..1), sin la transparencia.
    function luma(c: color): real {
        return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
    }

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    // Luminancia relativa de verdad (sRGB linealizado, la de WCAG), para
    // calcular contraste.
    function relLuma(c: color): real {
        const f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
    }

    // De `a` a `b` (t de 0 a 1), canal por canal.
    function mix(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }

    // El color de un nivel de volumen (levelStops), interpolado entre los
    // dos tramos que lo rodean; `muted` (0..1, por resorte) lo lleva al gris.
    function levelColor(level: real, muted: real): color {
        const stops = levelStops;
        let c = stops[stops.length - 1].color;
        if (level <= stops[0].at) {
            c = stops[0].color;
        } else {
            for (let i = 1; i < stops.length; i++) {
                if (level <= stops[i].at) {
                    const a = stops[i - 1];
                    const b = stops[i];
                    c = mix(a.color, b.color, (level - a.at) / (b.at - a.at));
                    break;
                }
            }
        }
        return mix(c, levelMuted, muted);
    }

    function dense(px: real): int {
        return Math.round(px * tuning.density);
    }

    function font(px: int, weight: int): font {
        return fontFor(fontFamily, px, weight);
    }

    // Lo mismo con otra familia: para mostrar una fuente que no es la del shell.
    function fontFor(family: string, px: int, weight: int): font {
        return Qt.font({
            family: family,
            pixelSize: px,
            weight: weight,
            // Una fuente variable cargada con FontLoader no toma el peso de
            // `weight`: queda en el de fábrica del archivo. Hay que pedírselo
            // al eje. A una fuente con un archivo por peso no le cambia nada.
            variableAxes: { "wght": weight },
            features: { "tnum": 1 }
        });
    }

    // `font` con otra familia, mismo tamaño y peso.
    function restyle(font: font, family: string): font {
        return fontFor(family, font.pixelSize, font.weight);
    }

    // URL de un archivo de fontDir. Los nombres traen corchetes ("[wght]").
    function fontUrl(file: string): url {
        return "file://" + fontDir.split("/").map(encodeURIComponent).join("/") + "/" + encodeURIComponent(file);
    }

    // Radio concéntrico: interno = externo − padding.
    function innerRadius(outer: real, padding: real): real {
        return Math.max(0, outer - padding);
    }

    // --- Fuente en vivo ----------------------------------------------------

    // Cambia la fuente de todo el shell. `file` es su archivo dentro de
    // fontDir, o "" si está instalada en el sistema. No toca tokens.json: eso
    // lo hace saveFont().
    function setFont(family: string, file: string) {
        tuning.font.file = file;
        tuning.font.family = family;
    }

    // Vuelve a la que está guardada.
    function resetFont() {
        setFont(savedFont.family, savedFont.file);
    }

    // Escribe la fuente actual en tokens.json, sin bloquear el hilo de UI.
    // Avisa con fontSaved() o fontSaveFailed().
    function saveFont() {
        _writing = snapshot();
        file.setText(JSON.stringify(_writing, null, 2) + "\n");
    }

    signal fontSaved()
    signal fontSaveFailed(string reason)

    // La que hay en el archivo, y si la que corre es otra.
    property var savedFont: ({ family: "Inter", file: "" })
    readonly property bool fontDirty: tuning.font.family !== savedFont.family || tuning.font.file !== savedFont.file

    property var _writing: null

    // Todos los valores como objeto plano, con la forma de tokens.json.
    function snapshot(): var {
        const t = tuning;
        return {
            material: { thin: t.material.thin, regular: t.material.regular, thick: t.material.thick, opaque: t.material.opaque },
            edge: { top: t.edge.top, bottom: t.edge.bottom },
            shadow: t.shadow,
            liquid: { refraction: t.liquid.refraction, bezel: t.liquid.bezel, aberration: t.liquid.aberration, specular: t.liquid.specular, frost: t.liquid.frost, zoom: t.liquid.zoom, resolution: t.liquid.resolution },
            scrim: t.scrim,
            feedback: { hover: t.feedback.hover, press: t.feedback.press, track: t.feedback.track, active: t.feedback.active },
            text: { primary: t.text.primary, secondary: t.text.secondary, disabled: t.text.disabled },
            density: t.density,
            font: { family: t.font.family, file: t.font.file }
        };
    }

    // La fuente elegida, si no es del sistema. Cargar un archivo local es
    // inmediato, y uno que el probador ya cargó no se lee de nuevo.
    FontLoader {
        id: fontFile
    }
    // Al volver a una fuente del sistema el FontLoader se queda con el último
    // archivo: vaciarle `source` lo hace intentar cargar "", que da un warning
    // y traba el hilo de UI unos 16 ms.
    function _loadFontFile() {
        if (tuning.font.file !== "")
            fontFile.source = fontUrl(tuning.font.file);
    }
    Connections {
        target: root.tuning.font

        function onFileChanged() {
            root._loadFontFile();
        }
    }
    Component.onCompleted: _loadFontFile()

    // --- Valores ajustables en vivo ---------------------------------------

    // Los de acá abajo son solo el respaldo si tokens.json falta o está roto.
    readonly property JsonAdapter tuning: JsonAdapter {
        property JsonObject material: JsonObject {
            property real thin: 0.28
            property real regular: 0.46
            property real thick: 0.66
            property real opaque: 0.94
        }
        property JsonObject edge: JsonObject {
            property real top: 0.22
            property real bottom: 0.06
        }
        property real shadow: 0.4
        property JsonObject liquid: JsonObject {
            property real refraction: 26
            property real bezel: 44
            property real aberration: 0.06
            property real specular: 1.0
            property real frost: 1.0
            property real zoom: 1.04
            property real resolution: 1.0
        }
        property real scrim: 0.55
        property JsonObject feedback: JsonObject {
            property real hover: 0.08
            property real press: 0.08
            property real track: 0.16
            property real active: 0.22
            property real muted: 0.4
        }
        property JsonObject text: JsonObject {
            property real primary: 0.95
            property real secondary: 0.64
            property real disabled: 0.36
        }
        // 1.0 = espaciado de la grilla tal cual; menos = más apretado.
        property real density: 1.0
        property JsonObject font: JsonObject {
            property string family: "Inter"
            // Archivo dentro de fontDir; "" = instalada en el sistema.
            property string file: ""
        }
    }

    FileView {
        id: file
        path: Quickshell.shellPath("theme/tokens.json")
        adapter: root.tuning
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.savedFont = root.snapshot().font
        onLoadFailed: error => console.warn("Theme: no se pudo leer tokens.json:", FileViewError.toString(error))
        onSaved: {
            root.savedFont = root._writing.font;
            root.fontSaved();
        }
        onSaveFailed: error => {
            console.warn("Theme: no se pudo guardar tokens.json:", FileViewError.toString(error));
            root.fontSaveFailed(FileViewError.toString(error));
        }
    }
}
