# SMOOTHNESS.md — Constitución del shell

Este documento manda sobre cualquier decisión de diseño o implementación del shell.
Si una instrucción puntual lo contradice, preguntá antes de seguir.

## 0. Contexto

- Shell de escritorio para **Hyprland (Wayland)**, en **Quickshell / QML (Qt 6)** salvo que el humano decida otra cosa.
- Máquina: Ryzen 5 7600, **RTX 3090 (driver NVIDIA propietario)**, monitor a **200 Hz**, CachyOS.
- Objetivo #1: que se sienta **hiperfluido**. De Apple se toman la **física del movimiento** y la **atención al detalle**, NO su estética: el lenguaje visual es propio y se define en el documento de estilo del proyecto.
- El consumo de recursos en idle se optimiza **después**. Pero la fluidez de frame NO es negociable: la fluidez *es* performance.

## 1. Orden de prioridades (cuando dos cosas chocan)

1. Ningún frame perdido durante una interacción o animación.
2. Feedback inmediato al input (en el frame siguiente).
3. Continuidad: nada aparece, desaparece ni salta sin una transición que explique de dónde vino y adónde va.
4. Coherencia del lenguaje de movimiento y visual (tokens, nunca valores sueltos).
5. Estética.
6. Consumo de recursos en idle.
7. Elegancia del código.

Si una feature no puede cumplir 1–3, se simplifica hasta que pueda. Ante la duda entre "más rico" y "más fluido", **elegí fluido**.

## 2. Presupuesto de frame

200 Hz = **5 ms por frame**. Durante una animación, el trabajo en el hilo de UI tiene que entrar holgado (< 2–3 ms por frame).
Lo que no entra se hace **antes** (precalentado), **después** (diferido al terminar la animación) o **en otro lado** (proceso/hilo async).

- **Nunca** I/O sincrónico, comandos bloqueantes, parseo grande ni lectura de archivos en el hilo de UI. Usá `Process` (Quickshell.Io) asíncrono, timers y servicios separados.
- **Nunca** crees componentes pesados en el momento del click. Popups, paneles y launcher se **pre-instancian ocultos al iniciar** (warm). `Loader` solo para cosas raras, con `asynchronous: true` y una transición de entrada que tape la carga.
- Imágenes: `asynchronous: true`, `sourceSize` = tamaño mostrado × escala, cache activado.
- Datos del sistema (CPU, red, audio, batería): polling razonable, cambios coalescidos, y que un update de datos **nunca** dispare relayout de toda la barra.
- Si llegan datos durante una animación, encolalos y aplicalos al terminar (o animá el cambio).

## 3. Motor de movimiento

### 3.1 Springs por defecto

- Todo movimiento interactivo o interrumpible usa **física de resorte**, no duración fija. Un spring conserva la velocidad cuando cambia el destino; una `NumberAnimation` reinicia desde velocidad 0 y produce un quiebre visible.
- Los springs se parametrizan por **`response` (s)** y **`dampingRatio`**, como SwiftUI. Conversión con masa 1:
  - `ω = 2π / response`
  - `stiffness = ω²`
  - `damping = 2 · dampingRatio · ω`
- Arrancá con `SpringAnimation` de QtQuick. Si no alcanza (velocidad heredada de gestos, parámetros exactos), implementá un integrador propio sobre `FrameAnimation` dentro del singleton `Motion`.
- **Tokens** (únicos permitidos sin consultar):

| Token    | response | dampingRatio | Uso |
|----------|----------|--------------|-----|
| `snappy` | 0.25     | 0.90         | hover, press, toggles, chips |
| `smooth` | 0.35     | 0.88         | popups, paneles, menús |
| `gentle` | 0.50     | 0.85         | transiciones grandes, overlays |
| `bouncy` | 0.40     | 0.72         | momentos puntuales de deleite; máximo uno visible a la vez |

- `dampingRatio < 0.7` está prohibido salvo pedido explícito.
- Para lo no interactivo (fades simples) se permiten curvas:
  - entrada: `cubic-bezier(0.2, 0, 0, 1)`
  - salida: `cubic-bezier(0.3, 0, 1, 1)`
  - duraciones: micro 100–150 ms, estándar 200–300 ms, grande 350–450 ms.
- `linear` solo para progreso real (barras de progreso, spinners).

### 3.2 Interrumpibilidad

- Toda animación se puede interrumpir y redirigir en cualquier frame **sin saltos**. Abrir-cerrar-abrir rápido se ve continuo.
- Nunca resuelvas una interrupción con `complete()` ni seteando el valor final de golpe.
- Nunca bloquees input "hasta que termine la animación".

### 3.3 Qué se anima y cómo

- Propiedades baratas: `opacity`, `scale`, `x`/`y` (o transform de traslación) y `rotation`.
- **Evitá animar `width` / `height` / `implicit*` de items dentro de Layouts**: recalcula el layout entero en cada frame. Si algo tiene que cambiar de tamaño (una barra que se estira, un panel que se expande), animá un contenedor con tamaño explícito y `clip`, o un item fuera de Layout.
- Para escalar desde un punto arbitrario usá un `Scale` transform con `origin.x/y` en el ancla, no solo `transformOrigin`.
- Los `Animator` (`OpacityAnimator`, `ScaleAnimator`, `XAnimator`, `YAnimator`) corren en el render thread y siguen fluidos aunque el hilo de UI tarde. Usalos para entradas y salidas fire-and-forget. No conservan velocidad ni actualizan el valor QML hasta terminar, así que **lo interactivo va con springs**.
- Verificá el render loop con `QSG_INFO=1`. Se prefiere `threaded`. Si NVIDIA/Wayland lo fuerza a `basic`, documentalo y reportalo antes de seguir.

### 3.4 Continuidad espacial

- Todo nace de su **origen lógico**: un popup crece desde el botón que lo abrió y al cerrarse vuelve ahí.
- Entradas: scale 0.94–0.97 → 1, más opacity 0 → 1, más un desplazamiento de 4–12 px en el eje del ancla. **Nunca** escalar desde 0.
- Salidas: ~70% del tiempo/response de la entrada, más simples (fade + scale a ~0.97, sin rebote).
- Nada se teletransporta. En listas usá las transiciones `add`, `remove`, `move` y `displaced`.
- Contenido que cambia (íconos de estado, contadores, textos) hace crossfade o morph, nunca swap seco.

### 3.5 Coreografía

- Stagger en listas: 15–30 ms entre items, máximo ~6 escalonados; el resto entra junto.
- Un foco de movimiento por vez. Cuando algo se abre, lo demás queda quieto.
- Nada se mueve solo sin motivo. Sin animaciones ambientales en loop salvo indicadores de actividad real.

### 3.6 Manipulación directa

- Al arrastrar, el elemento sigue al puntero 1:1, sin suavizado ni lag agregado.
- Al soltar, el spring hereda la velocidad del gesto.
- En los límites, rubber-band (resistencia progresiva), no tope duro.
- Scroll con inercia, nunca a saltos.

### 3.7 Control global

- Singleton `Motion` con:
  - `speedScale` (1.0 normal; 0.1 = cámara lenta de debug), aplicado a **todo**;
  - `reducedMotion` (reemplaza movimiento por fades cortos);
  - los tokens de §3.1.
- **Prohibido** escribir números de animación fuera de `Motion`.

## 4. Feedback e input

- **Hover**: cambio visible en el frame siguiente (`snappy`). El leave puede ser un poco más lento que el enter.
- **Press**: estado presionado inmediato (scale ~0.97 u oscurecer). La acción se dispara en release.
- **UI optimista**: los toggles cambian al instante. Si el comando falla, revertí animado y mostrá por qué.
- **Teclado**: los atajos abren sin trabajo previo (todo precalentado). El foco de teclado es siempre visible y consistente.
- Zonas de click generosas: ≥ 32 px en la barra.

## 5. Estabilidad visual (cero jitter)

- Números que cambian (reloj, %, velocidades) con dígitos tabulares: `font.features: { "tnum": 1 }` (Qt ≥ 6.6). Si no está disponible, usá una fuente con dígitos de ancho fijo.
- Textos de largo variable: reservá un ancho mínimo o animá el cambio de ancho. Nunca empujes a los vecinos de golpe.
- Posiciones finales alineadas al píxel físico, para bordes y texto nítidos (durante la animación no importa).
- Arranque: la barra aparece completa con **una** entrada orquestada, no item por item.
- Sin pop-in: íconos y fuentes precargados.

## 6. Lenguaje visual

### 6.1 Materiales (vidrio)

- Jerarquía de materiales como tokens: `thin`, `regular`, `thick` (más opacidad = más separación del fondo) y `opaque` para legibilidad crítica.
- **El blur lo hace Hyprland**, con layerrules de blur e ignorealpha por namespace. No dupliques blur en QML salvo un efecto interno puntual justificado.
- Cada superficie de vidrio tiene:
  - tinte semitransparente;
  - borde interno de 1 px de luz (más claro arriba, más tenue abajo);
  - sombra grande, suave y difusa. Nunca sombras duras.
- La legibilidad se valida sobre 3 wallpapers extremos: muy claro, muy oscuro y muy saturado/ruidoso.

### 6.2 Forma

- **Radios concéntricos**: radio interno = radio externo − padding.
- Escala de radios: 6 / 10 / 14 / 20 / 28.
- Espaciado en grilla de 4 px. Tokens: 4, 8, 12, 16, 24, 32.

### 6.3 Tipografía

- Una familia (o dos claramente distintas). La fuente se elige deliberadamente y **la aprueba el humano**.
- Escala tipográfica fija como tokens. Máximo 2–3 pesos.
- Nada de labels en MAYÚSCULAS espaciadas como decoración.

### 6.4 Color

- La paleta son tokens semánticos: `surface`, `onSurface`, `accent`, `warning`, `critical`, `success`, etc. **Nunca** hex sueltos en componentes.
- Un solo color de acento. El color dinámico desde el wallpaper es opcional y debe pasar un chequeo de contraste.

### 6.5 Restricción

- Un elemento memorable; todo lo demás calmo.
- Un solo set de íconos, mismo grosor de trazo.
- Antes de dar algo por terminado, sacá un adorno.

## 7. Hyprland y NVIDIA

- Las animaciones de ventanas y workspaces de Hyprland usan beziers **equivalentes a los tokens del shell**. Compositor y shell tienen que sentirse una sola cosa.
- Cada ventana layer-shell del shell tiene su **namespace propio** para recibir layerrules (blur, ignorealpha, animación).
- La sintaxis de layerrules y animaciones cambió entre versiones. **Verificá con `hyprctl version` y la wiki antes de escribir config**; no asumas sintaxis vieja.
- Confirmá el monitor a 200 Hz en la config. Si VRR genera stutter de cursor o animaciones con NVIDIA, desactivalo para el escritorio y documentalo.
- Todas las variables de entorno de Qt/NVIDIA viven documentadas en un solo lugar.

## 8. Instrumentación (desde el día 1)

- Overlay de debug togglable con FPS, frame time y frames perdidos en la última animación.
- Modo cámara lenta (`Motion.speedScale`).
- Log de cualquier operación en el hilo de UI que tarde > 2 ms.

## 9. Arquitectura

Primero las primitivas, después las features:

1. `Motion`: springs, curvas, tokens, speedScale, reducedMotion.
2. `Theme`: color, radios, espaciado, tipografía, materiales.
3. `Surface`: vidrio con borde de luz y sombra.
4. `Pressable`: hover, press, focus y feedback.
5. `Popup`: anclado a un origen, entrada y salida desde el ancla, interrumpible.

Además:

- Toda feature se construye con estas piezas. Un componente nuevo **no inventa su propia animación ni su propio estilo**; si ningún token sirve, proponé uno nuevo al humano.
- Los servicios (datos del sistema, comandos) van separados de la vista. La vista nunca ejecuta comandos directo.
- El estado global es mínimo y explícito.

## 10. Proceso de trabajo

- Antes de implementar una feature, escribí en 3–5 líneas:
  - cómo entra y cómo sale;
  - de dónde nace;
  - qué tokens usa;
  - qué pasa si se interrumpe;
  - qué trabajo hace y en qué hilo.
- Iterá en vertical: una feature terminada y pulida vale más que cinco a medias.
- Si una decisión de estilo no está cubierta acá, proponé 2 opciones con su trade-off y preguntá. No improvises un estilo nuevo.
- Cuando la performance de recursos entre en juego (fase 2), ninguna optimización puede romper §1–§5.

## 11. Definition of done

Una feature está terminada solo si:

- [ ] Pasa el **spam test**: disparar abrir/cerrar ~10 veces por segundo sin saltos, glitches ni estados trabados.
- [ ] Revisada en **cámara lenta (0.1×)**: sin quiebres de velocidad, sin pop-in, sin saltos de layout.
- [ ] El overlay no muestra frames perdidos durante la interacción.
- [ ] Nace de su origen y vuelve a él; la salida es más rápida que la entrada.
- [ ] Usa solo tokens de `Motion` y `Theme`.
- [ ] El feedback de hover y press aparece en el frame siguiente.
- [ ] Es legible sobre los 3 wallpapers de prueba.
- [ ] Funciona con `reducedMotion` activado.

## 12. Prohibido

- I/O o comandos sincrónicos en el hilo de UI.
- Crear componentes pesados al momento del click.
- Animar tamaño de items dentro de Layouts.
- Números mágicos de animación, color, radio o espaciado fuera de los tokens.
- Escalar desde 0 o aparecer/desaparecer sin transición.
- Bloquear input mientras algo anima.
- Duplicar el blur del compositor en QML.
- Animaciones ambientales en loop sin motivo.
- Dar algo por terminado sin pasar §11.
