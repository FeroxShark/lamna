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
| `motion/` | `Motion` (tokens de movimiento) y `Spring` (resorte) |
| `theme/` | `Theme` (color, forma, tipografía, materiales) y `tokens.json` |
| `ui/` | `Surface` (vidrio), `Pressable` (hover, press, foco) y `Popup` |
| `debug/` | Overlay de frame time, comandos IPC y escena de prueba |
