# Shell

Shell de escritorio para Hyprland, hecho en Quickshell (QML). Las reglas están
en `SMOOTHNESS.md` y `CLAUDE.md`; el índice de `docs/`, en `CLAUDE.md`.

## Correrlo

```sh
./run.sh
```

`run.sh` lanza `qs -p <este repo>` con las variables de entorno que el shell
necesita, y es el único lugar donde están documentadas. Quickshell recarga
solo al guardar cualquier `.qml`.

## Instalarlo en otra máquina

```sh
./dependencias.sh            # los programas que faltan (programa, paquete, para qué)
./dependencias.sh --pacman   # el comando para instalarlos
./instalar.sh                # enlaces y unit; también avisa lo que falta
```

`dependencias.sh` es la lista de todos los programas de afuera que llama el
shell (`magick`, `grim`, `wl-copy`, `ffmpeg`, `mpvpaper`, `socat`…); los
paquetes están en `proyecto.toml`. Si al arrancar falta alguno, el shell lo
avisa con una notificación (`docs/dependencias.md`).

## Herramientas de debug

Con el shell corriendo, desde otra terminal:

```sh
./run.sh ipc call debug overlay     # muestra u oculta el overlay de frames
./run.sh ipc call debug slowmo      # cámara lenta (0.1×) sí / no
./run.sh ipc call debug speed 0.5   # velocidad a mano
./run.sh ipc call debug reduced     # reducedMotion sí / no
./run.sh ipc call debug stats       # los números del overlay, como texto
```

Para arrancar con el overlay a la vista: `SHELL_DEBUG_OVERLAY=1 ./run.sh`.

## Checklist de "terminado" (SMOOTHNESS §11)

Con el shell corriendo:

```sh
./run.sh checklist                       # spam tests, frames perdidos, números sueltos y log
./run.sh ipc call debug fondo claro      # fondos de prueba: claro, oscuro, saturado, off
./run.sh ipc call debug medir            # log de operaciones lentas (> 2 ms) sin el overlay
./run.sh ipc call debug lento 5          # fuerza una operación de 5 ms, para ver el log
```

El checklist abre el laboratorio unos segundos y al final lista lo que hay
que mirar a mano. Los fondos salen de `fondos/generar.py` (se generan solos
la primera vez) y van en una capa propia, sin tocar el fondo de pantalla.

## Laboratorio de movimiento

Para sentir cada resorte y fijar sus valores:

```sh
SHELL_LAB=1 ./run.sh             # arranca con el laboratorio abierto
./run.sh ipc call lab toggle     # lo abre o lo cierra con el shell corriendo
```

Se elige un token arriba, se mueven los dos sliders del lado A (todo el shell
cambia en vivo) y se compara contra el lado B. **Guardar** escribe los valores
en `motion/tokens.json`; **Restablecer** vuelve a los de `SMOOTHNESS.md` §3.1.
Escape lo cierra.

Sin mouse, para probar: `./run.sh ipc call lab status`, `lab token bouncy`,
`lab set a 0.30 0.80`, `lab spam 20 3`, `lab save`, `lab reset`.

## Probador de fuentes

Para elegir la tipografía del shell. Las candidatas no se instalan en el
sistema: se bajan a `fonts/candidatas/` (no se commitea) y el shell las carga
de ahí.

```sh
./fonts/bajar.sh                 # una vez: baja las candidatas
SHELL_FONTS=1 ./run.sh           # arranca con el probador abierto
./run.sh ipc call fonts toggle   # lo abre o lo cierra con el shell corriendo
```

Con la ruedita (o las flechas) se pasa de una fuente a otra: el lado **A** es
la que usa todo el shell, el **B** es otra para comparar (Inter, de entrada).
Al lado de cada nombre dice si sus dígitos son tabulares, medido ahí mismo.
**Elegir esta fuente** la escribe en `theme/tokens.json`; **Restablecer**
vuelve a la guardada. Escape lo cierra.

Sin mouse: `fonts next`, `fonts pick Geist`, `fonts compare Inter`,
`fonts spam 10 3`, `fonts choose`, `fonts reset`, `fonts status`, `fonts list`.

### Sumar una candidata

Una línea más en `fonts/bajar.sh`, con el nombre, la licencia, una nota corta
y la URL del archivo variable (de Google Fonts o del autor):

```sh
candidata "Nombre" "OFL-1.1" "cómo es, en pocas palabras" "https://…/Nombre[wght].ttf"
```

Después corré `./fonts/bajar.sh` otra vez: con el shell abierto, aparece en el
probador sin reiniciar.

## Maquetas del elemento siempre visible

Tres variantes para elegir (A: píldora arriba que crece a barra; B: píldora
abajo con dos cápsulas que salen de los costados; C: reloj suelto que se
vuelve tarjeta). Las tres quedan cargadas y se cambia en vivo:

```sh
SHELL_MAQUETA=a ./run.sh                 # arranca con la A (a, b o c)
./run.sh ipc call maqueta set b          # cambia a otra (u "off")
./run.sh ipc call maqueta status         # "hovers" cuenta las entradas del mouse real
```

Al pasar el mouse por la hora se revela; la ruedita encima mueve el volumen
(los datos son de mentira). Reservan su franja para que las ventanas no las
tapen: `SHELL_MAQUETA_RESERVE=0` (o `maqueta reserve`) lo apaga. Sin mouse:
`maqueta hover` la deja revelada y `maqueta spam 10 3` hace el spam test.

## Escena de prueba de las primitivas

```sh
SHELL_DEMO=1 SHELL_DEBUG_OVERLAY=1 ./run.sh
./run.sh ipc call demo toggle      # abre o cierra el popup
./run.sh ipc call demo spam 20 3   # 20 cambios por segundo durante 3 s
./run.sh ipc call demo status
```

## Ajustar transparencias en vivo

Editá `theme/tokens.json` y guardá: el shell toma los valores al instante,
sin reiniciar.

## Estructura

| Carpeta | Qué hay |
|---|---|
| `shell.qml` | Raíz: instancia las ventanas del shell |
| `motion/` | `Motion` (tokens de movimiento), `Spring` (resorte) y `tokens.json` (los valores de los resortes) |
| `theme/` | `Theme` (color, forma, tipografía, materiales) y `tokens.json` |
| `fonts/` | `bajar.sh`, que baja las fuentes candidatas a `fonts/candidatas/` |
| `ui/` | `Surface` (vidrio), `Pressable` (hover, press, foco), `Popup` y `Slider` |
| `debug/` | Overlay de frame time, laboratorio de movimiento, probador de fuentes, comandos IPC y escena de prueba |
| `maquetas/` | Las tres maquetas del elemento siempre visible (Fase 3) y sus piezas |
