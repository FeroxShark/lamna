# Shell

Shell de escritorio para Hyprland, hecho en Quickshell (QML). Las reglas están
en `SMOOTHNESS.md`; el contexto y el plan, en `CLAUDE.md`.

## Correrlo

```sh
./run.sh
```

`run.sh` lanza `qs -p <este repo>` con las variables de entorno que el shell
necesita, y es el único lugar donde están documentadas. Quickshell recarga
solo al guardar cualquier `.qml`.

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
| `ui/` | `Surface` (vidrio), `Pressable` (hover, press, foco), `Popup` y `Slider` |
| `debug/` | Overlay de frame time, laboratorio de movimiento, comandos IPC y escena de prueba |
