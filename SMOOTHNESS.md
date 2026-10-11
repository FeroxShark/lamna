# Constitución del shell

Manda sobre toda decisión de diseño o código. Si un pedido la contradice, preguntá antes.

**§1 Prioridades**, en orden: 1) ningún frame perdido al interactuar o animar; 2) feedback en el frame siguiente; 3) nada aparece, desaparece ni salta sin transición; 4) coherencia (tokens, nunca valores sueltos); 5) estética; 6) recursos en idle; 7) elegancia del código. Lo que no cumple 1 a 3 se simplifica. Entre rico y fluido, **fluido**.

**§2 Frame.** 200 Hz = 5 ms; animando, el hilo de UI usa menos de 2 a 3. El resto va antes, después o en otro proceso.
- **Nunca** I/O sincrónico, comandos bloqueantes, parseo grande ni lectura de archivos en el hilo de UI: usá `Process` asíncrono.
- **Nunca** crees componentes pesados en el click: todo se pre-instancia oculto al iniciar.
- Imágenes asíncronas, con `sourceSize`. Un update de datos **nunca** relayoutea la barra; si llega durante una animación, se encola o se anima.

**§3 Movimiento.**
- Lo interactivo va con **resortes**, no duración fija: conservan la velocidad al cambiar el destino.
- Solo los tokens `snappy`, `smooth`, `gentle` y `bouncy` (este, uno visible a la vez). `dampingRatio < 0,7` **prohibido** salvo pedido explícito. Curvas solo para fades no interactivos; `linear` solo para progreso real.
- Toda animación se redirige en cualquier frame sin saltos. **Nunca** `complete()` ni setear el valor final de golpe. **Nunca** bloquees input hasta que termine.
- Animá `opacity`, `scale`, `x`/`y`, `rotation`. **No animes tamaño de items dentro de Layouts** (relayout por frame): un contenedor de tamaño explícito con `clip`.
- Todo nace de su origen lógico y vuelve a él. **Nunca** escalar desde 0. La salida, más rápida y simple que la entrada. Nada se teletransporta; lo que cambia hace crossfade, nunca swap seco.
- Un foco de movimiento por vez; sin loops ambientales salvo actividad real.
- Arrastre 1:1; al soltar, el resorte hereda la velocidad; rubber-band en los límites; scroll con inercia, nunca a saltos.
- **Prohibido** escribir números de animación fuera de `Motion` (`speedScale` y `reducedMotion` se aplican a todo).

**§4 Input.** Hover y press visibles en el frame siguiente; la acción sale en release. Toggles optimistas: si falla, revertí animado y decí por qué. Foco de teclado siempre visible. Zonas de click ≥ 32 px.

**§5 Cero jitter.** Números que cambian, con dígitos tabulares. **Nunca** empujes a los vecinos de golpe: reservá ancho o animalo. Posiciones finales al píxel físico. La barra arranca con una sola entrada. Sin pop-in.

**§6 Visual.** Material, radio, espaciado, tipografía y color son tokens de `Theme`; **nunca** hex ni números sueltos. **El blur lo hace Hyprland**: no lo dupliques en QML. Vidrio = tinte + borde de luz interno + sombra suave, nunca dura. Radios concéntricos. Un acento, un set de íconos. La fuente la aprueba Ferox. Sin MAYÚSCULAS espaciadas de adorno. Antes de terminar, sacá un adorno.

**§7** Cada ventana layer-shell, con namespace propio. Antes de escribir config, verificá la sintaxis con `hyprctl version` y la wiki.

**§8** Overlay de frames, cámara lenta y log de lo que tarde más de 2 ms en el hilo de UI.

**§9** Toda feature se arma con `Motion`, `Theme`, `Surface`, `Pressable` y `Popup`; un componente **no inventa su animación ni su estilo** (si ningún token sirve, proponé uno). La vista **nunca** ejecuta comandos: van en servicios.

**§10** Antes de implementar, escribí en 3 a 5 líneas: cómo entra y sale, de dónde nace, qué tokens usa, qué pasa si se interrumpe y qué trabajo hace en qué hilo. Estilo no cubierto: 2 opciones y preguntá. Ninguna optimización rompe §1 a §5.

**§11 y §12 Terminado** solo si (prohibido darlo por hecho sin esto): pasa el spam test (abrir/cerrar ~10 por segundo); a 0,1× no hay quiebres, pop-in ni saltos; cero frames perdidos; nace y vuelve a su origen; solo tokens; feedback en el frame siguiente; legible sobre los 3 fondos de prueba; anda con `reducedMotion`.

Números, ejemplos y porqués: `docs/smoothness-detalle.md`.
