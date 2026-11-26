#!/usr/bin/env bash
# Arranca el shell. Este es el ÚNICO lugar donde se definen y documentan sus
# variables de entorno (SMOOTHNESS §7). Las de NVIDIA de toda la sesión viven
# en ~/.config/uwsm/env y no se tocan desde acá.
#
#   ./run.sh                          lanza el shell
#   ./run.sh ipc call debug overlay   le habla al shell que ya está corriendo
#   ./run.sh checklist                corre el checklist de SMOOTHNESS §11
#                                     contra el shell que ya está corriendo
#
# Cualquier variable de abajo se puede pisar al invocarlo:
#   SHELL_DEBUG_OVERLAY=1 QSG_INFO=1 ./run.sh
set -euo pipefail

repo="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
source "$repo/entorno.sh"

# Render loop de Qt Quick. Con el driver propietario de NVIDIA Qt elige solo
# `basic`, que renderiza en el hilo de UI; `threaded` lo saca a un hilo aparte
# y deja que los Animator sigan fluidos aunque la UI tarde (SMOOTHNESS §3.3).
# Se verifica con QSG_INFO=1: tiene que decir "threaded render loop".
export QSG_RENDER_LOOP="${QSG_RENDER_LOOP:-threaded}"

# Tema de íconos del shell (lo lee Quickshell). La sesión de Hyprland no
# trae platform theme de Qt, así que sin esto el shell se queda en hicolor,
# donde están los íconos propios de cada app pero no los nombres estándar de
# freedesktop (dialog-password, network-wired, accessories-text-editor...):
# 22 de las 82 apps salían sin ícono en el launcher (2026-10-12). Por
# defecto, el tema que ya eligió Ferox para GTK (el mismo que lee
# services/iconos.py); el tema hereda de hicolor, así que no se pierde nada.
if [[ -z "${QS_ICON_THEME:-}" ]]; then
    QS_ICON_THEME="$(sed -n 's/^gtk-icon-theme-name *= *//p' "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini" 2>/dev/null | head -n 1 || true)"
fi
if [[ -n "$QS_ICON_THEME" ]]; then
    export QS_ICON_THEME
fi

# Lo propio de cada usuario: ~/.config/shell/entorno (entorno.sh,
# ejemplos/entorno). Lo que viene en el entorno gana. SHELL_MAIN_OUTPUT va
# aparte, más abajo: primero manda lo elegido en la Configuración.
salida_entorno="${SHELL_MAIN_OUTPUT:-}"
cargar_entorno
salida_archivo="${SHELL_MAIN_OUTPUT:-}"
SHELL_MAIN_OUTPUT="$salida_entorno"

# Salida donde vive el shell (CLAUDE.md §3). Sin valor, la elegida en la
# Configuración (`mainOutput` de ajustes.json); si no hay, la de
# ~/.config/shell/entorno, y si tampoco, vacío = la primera salida. Tiene
# que coincidir con la elegida: en una recarga en caliente la generación
# nueva arranca con esta hasta leer ajustes.json, y mover de monitor una
# ventana reusada hace caer a Quickshell 0.3.2 en QWindow::setScreen
# (2026-11-15). Si Ferox cambia el principal en la Configuración, hasta el
# próximo reinicio del shell una recarga en caliente lo hace caer una vez.
if [[ -z "${SHELL_MAIN_OUTPUT:-}" ]]; then
    # lang-check: legacy-start
    settings_file="${SHELL_SETTINGS:-${SHELL_AJUSTES:-}}"
    if [[ -z "$settings_file" ]]; then
        cfg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/shell"
        if [[ -r "$cfg_dir/settings.json" ]]; then
            settings_file="$cfg_dir/settings.json"
        else
            settings_file="$cfg_dir/ajustes.json"
        fi
    fi
    # lang-check: legacy-end
    SHELL_MAIN_OUTPUT="$(sed -n 's/.*"mainOutput": *"\([^"]*\)".*/\1/p' "$settings_file" 2>/dev/null | head -n 1 || true)"
fi
export SHELL_MAIN_OUTPUT="${SHELL_MAIN_OUTPUT:-$salida_archivo}"

# 1 = arrancar con el overlay de debug a la vista.
export SHELL_DEBUG_OVERLAY="${SHELL_DEBUG_OVERLAY:-0}"

# 1 = mostrar la escena de prueba de las primitivas (debug/PrimitivesDemo.qml).
export SHELL_DEMO="${SHELL_DEMO:-0}"

# 1 = arrancar con el laboratorio de movimiento abierto (debug/MotionLab.qml).
export SHELL_LAB="${SHELL_LAB:-0}"

# 1 = arrancar con el probador de fuentes abierto (debug/FontLab.qml).
export SHELL_FONTS="${SHELL_FONTS:-0}"

# Maqueta del elemento siempre visible que se muestra (maquetas/, Fase 3):
# a, b o c. Vacía = ninguna; se puede elegir después con
# `./run.sh ipc call maqueta set a|b|c|off`.
export SHELL_BAR_VARIANT="${SHELL_BAR_VARIANT:-${SHELL_MAQUETA:-}}" # lang-check: no

# 0 = la maqueta no reserva su franja (las ventanas no se corren). Para
# probarla sin mover las ventanas del escritorio.
export SHELL_BAR_RESERVE="${SHELL_BAR_RESERVE:-${SHELL_MAQUETA_RESERVE:-1}}" # lang-check: no

# Forma de la pastilla (maquetas/Barra.qml): dividida (tres pastillas con
# aire, la variante A elegida por Ferox el 2026-11-19; por defecto) o unica
# (la pastilla de antes). En vivo: `./run.sh ipc call barra forma dividida|unica`.
export SHELL_PILL="${SHELL_PILL:-${SHELL_PASTILLA:-split}}" # lang-check: no

# 1 = la pastilla dividida con datos de mentira fijos (lluvia 21°, baterías,
# 3 notificaciones): SOLO para sacar capturas, nunca en el shell real.
export SHELL_PILL_DEMO="${SHELL_PILL_DEMO:-${SHELL_PASTILLA_DEMO:-0}}" # lang-check: no

# Cómo convive la pastilla del monitor principal con las ventanas
# (maquetas/Barra.qml): flotante (sin reserva, se repliega si una ventana la
# cruza) o muesca (pegada arriba, reserva su alto + 1 px). Se cambia en vivo
# con `./run.sh ipc call barra modo flotante|muesca`.
export SHELL_BAR_MODE="${SHELL_BAR_MODE:-${SHELL_BARRA:-floating}}" # lang-check: no

# En flotante, lo que queda de la pastilla del principal cuando una ventana
# la cruza: rayita (el vidrio de la pastilla hecho una línea) o compacta
# (una pastilla chica con los workspaces, la hora y la fecha corta). Los
# laterales no se repliegan: siempre la pastilla, reservando su franja. Las dos se expanden al pasar el mouse. Se cambia en vivo
# con `./run.sh ipc call barra repliegue rayita|compacta`.
export SHELL_BAR_COLLAPSE="${SHELL_BAR_COLLAPSE:-${SHELL_BARRA_REPLIEGUE:-line}}" # lang-check: no

# Vidrio líquido de Surface (docs/vidrio-liquido.md): vacío = refracta el
# fondo de pantalla donde no hay una ventana debajo; 0 = apagado (el vidrio
# de siempre, con el brillo del borde); `forzar` = refracta aunque haya una
# ventana debajo (solo para capturas).
export SHELL_LIQUID="${SHELL_LIQUID:-${SHELL_LIQUIDO:-}}" # lang-check: no

# 1 = el menú de apagado (power/) no ejecuta nada: loguea el comando
# (systemctl poweroff, systemctl reboot, uwsm stop) y sigue. Para probar en
# una instancia aparte sin apagar la máquina. Se cambia en vivo con
# `./run.sh ipc call power seco`.
export SHELL_POWER_DRY="${SHELL_POWER_DRY:-0}"

# N > 0 = en vez de los periféricos reales (UPower, headsetcontrol), la pieza
# "bateria" de la pastilla muestra N dispositivos falsos de distintos tipos y
# niveles, y no salen avisos de batería baja: solo para probarla
# (services/Bateria.qml).
export SHELL_FAKE_BATTERY="${SHELL_FAKE_BATTERY:-${SHELL_BATERIA_FALSA:-0}}" # lang-check: no

# El botón de subtítulos en vivo de la pastilla (services/Subtitulos.qml) corre
# SHELL_SUBTITULOS_TOGGLE (por defecto ~/.local/bin/subtitulos-toggle.sh, el de
# Alt+T) y mira la unit de usuario SHELL_SUBTITULOS_UNIT (por defecto
# subtitulos.service). Sin el script el botón no aparece. Una instancia de
# prueba apunta las dos a un script y una unit de mentira para no prender los
# subtítulos de verdad.
export SHELL_CAPTIONS_TOGGLE="${SHELL_CAPTIONS_TOGGLE:-${SHELL_SUBTITULOS_TOGGLE:-}}" # lang-check: no
export SHELL_CAPTIONS_UNIT="${SHELL_CAPTIONS_UNIT:-${SHELL_SUBTITULOS_UNIT:-}}" # lang-check: no

# 0 = no registra los atajos globales de Hyprland (hl.dsp.global, appid
# `shell`: `shell:asomar`, Super apretada asoma las barras). Un appid:nombre
# lo puede registrar un solo cliente y el segundo es un error de protocolo
# que lo desconecta: la instancia de prueba va con SHELL_ATAJOS=0 (el atajo
# se prueba con `./run.sh ipc call barra asomar true|false`).
export SHELL_GLOBAL_SHORTCUTS="${SHELL_GLOBAL_SHORTCUTS:-${SHELL_ATAJOS:-1}}" # lang-check: no

# 1 = el shell dibuja el fondo de pantalla (fondo/FondoWindow: una capa
# background por monitor, namespace fondo-shell, con transición al cambiar).
# Lee y escribe ~/.config/fondo/<salida|todos> como fondo-poner. Mientras
# corra fondo.service (el fondo provisorio) tiene que quedar en 0: las dos
# capas se taparían. El selector (ipc call fondos toggle) anda igual, pero
# el preview en vivo solo existe con el fondo del shell.
export SHELL_WALLPAPER="${SHELL_WALLPAPER:-${SHELL_FONDO:-0}}" # lang-check: no

# 0 = los fondos de video (.mp4 puesto con `fondo poner` o el selector) quedan
# como frame fijo; por defecto, con SHELL_FONDO=1, se mueven con mpvpaper
# (fondo/FondoVideo). SHELL_MPVPAPER cambia el binario (una prueba).
export SHELL_WALLPAPER_VIDEO="${SHELL_WALLPAPER_VIDEO:-${SHELL_FONDO_VIDEO:-1}}" # lang-check: no
export SHELL_MPVPAPER="${SHELL_MPVPAPER:-mpvpaper}"
# Decodificación por hardware de los videos de fondo (hwdec de mpv). nvdec
# con el driver de NVIDIA (la PC: auto elige nvidia-vaapi y mpvpaper aborta);
# vaapi en otra GPU (la laptop, AMD: con nvdec decodificaba por CPU, ~190%
# de un 4K h264, Ferox 2026-11-15).
SHELL_WALLPAPER_HWDEC="${SHELL_WALLPAPER_HWDEC:-${SHELL_FONDO_HWDEC:-}}" # lang-check: no
if [[ -z "$SHELL_WALLPAPER_HWDEC" ]]; then
    if [[ -d /proc/driver/nvidia ]]; then SHELL_WALLPAPER_HWDEC=nvdec; else SHELL_WALLPAPER_HWDEC=vaapi; fi
fi
export SHELL_WALLPAPER_HWDEC

# De dónde saca el selector las imágenes (jpg, jpeg, png; sin recursión).
export SHELL_WALLPAPERS_DIR="${SHELL_WALLPAPERS_DIR:-${SHELL_FONDOS_DIR:-$HOME/Pictures/Wallpapers}}" # lang-check: no

# Directorio de config del fondo (~/.config/fondo/<salida|todos>). Vacío =
# el de siempre. Una instancia de prueba lo apunta a otro lado para no pisar
# el fondo de Ferox: SHELL_FONDO_CONFIG=/tmp/fondo-prueba/ (con la barra).
export SHELL_WALLPAPER_CONFIG="${SHELL_WALLPAPER_CONFIG:-${SHELL_FONDO_CONFIG:-}}" # lang-check: no

# El node.name de la salida que esta instancia toma como la de defecto (el
# volumen de la pastilla, la ruedita, el aviso de volumen), sin tocar la del
# sistema. Vacío = la real. Solo para probar en una instancia aparte sobre un
# sink nulo: SHELL_AUDIO_SINK=prueba_shell (ver docs/aviso-volumen.md). No
# cambia adónde va el audio ni lo que hace `audio elegir`.
export SHELL_AUDIO_SINK="${SHELL_AUDIO_SINK:-}"
# Lo mismo para el micrófono (el aviso de mute del micrófono): una fuente
# nula, SHELL_AUDIO_SOURCE=prueba_mic (ver docs/aviso-volumen.md). No cambia
# el micrófono de defecto.
export SHELL_AUDIO_SOURCE="${SHELL_AUDIO_SOURCE:-}"

# 1 = la grabación de pantalla (grabacion/) graba también el audio del
# sistema (la salida de defecto); 0 = solo video. Se cambia en vivo con
# `./run.sh ipc call grabacion audio` (vale desde la próxima grabación).
export SHELL_RECORDING_AUDIO="${SHELL_RECORDING_AUDIO:-${SHELL_GRABACION_AUDIO:-1}}" # lang-check: no

# 0 = sin servidor de notificaciones (notifs/): no toma
# org.freedesktop.Notifications en el bus. El nombre lo puede tener un solo
# proceso: una instancia de prueba va con SHELL_NOTIFS=0 mientras el shell de
# Ferox lo tenga (si no, lo pide igual y no lo consigue).
export SHELL_NOTIFS="${SHELL_NOTIFS:-1}"

# Archivo del historial de notificaciones (notifs/Notifs.qml): sobrevive a un
# reinicio del shell. Una instancia de prueba lo apunta a /tmp para no pisar
# el de Ferox.
export SHELL_NOTIFS_HISTORY="${SHELL_NOTIFS_HISTORY:-${SHELL_NOTIFS_HISTORIAL:-}}" # lang-check: no

# Pantalla de bloqueo (bloqueo/), solo para una instancia de prueba. Nunca en
# el shell de Ferox:
#   SHELL_BLOQUEO_PRUEBA=N   se desbloquea sola N segundos después de
#                bloquear, y habilita `ipc call bloqueo probar|escribir|esc|
#                enter` con el lock tomado. 0 = nunca (lo de siempre).
#   SHELL_BLOQUEO_PAM=DIR    carpeta con otro archivo `bloqueo` de PAM (por
#                ejemplo uno con pam_permit, para probar el desbloqueo sin la
#                contraseña). Vacía = bloqueo/pam del repo.
export SHELL_LOCK_TEST="${SHELL_LOCK_TEST:-${SHELL_BLOQUEO_PRUEBA:-0}}" # lang-check: no
export SHELL_LOCK_PAM="${SHELL_LOCK_PAM:-${SHELL_BLOQUEO_PAM:-}}" # lang-check: no

# Autolock (bloqueo/): minutos sin actividad hasta bloquear solo (decisión de
# Ferox 2026-10-07). Se eligen en la Configuración (Comportamiento, 30 de
# entrada); SHELL_AUTOLOCK_MIN=N, si viene, la pisa. 0 = apagado. Respeta los inhibidores de idle (fullscreen
# con idle_inhibit, video) y nunca suspende ni apaga pantallas. Se pausa en
# vivo con `./run.sh ipc call bloqueo autolock false` (true lo reanuda).
#   SHELL_AUTOLOCK_SEG=N   solo para una instancia de prueba: N segundos,
#                pisa a SHELL_AUTOLOCK_MIN. Siempre con SHELL_BLOQUEO_PRUEBA.
#   Una instancia de prueba (SHELL_ATAJOS=0 o SHELL_POWER_DRY=1) arranca con
#   el autolock apagado si no se le pasa SHELL_AUTOLOCK_MIN: si no, bloquea la
#   sesión real de Ferox por inactividad. La real (shell.service) lo deja
#   vacío: manda la Configuración.
if [ "$SHELL_GLOBAL_SHORTCUTS" = 0 ] || [ "$SHELL_POWER_DRY" = 1 ]; then
    export SHELL_AUTOLOCK_MIN="${SHELL_AUTOLOCK_MIN:-0}"
else
    export SHELL_AUTOLOCK_MIN="${SHELL_AUTOLOCK_MIN:-}"
fi
export SHELL_AUTOLOCK_SEC="${SHELL_AUTOLOCK_SEC:-${SHELL_AUTOLOCK_SEG:-0}}" # lang-check: no

# Apagado de la pantalla sin uso (services/Reposo, Configuración → Pantalla y
# energía; Ferox 2026-11-15). Con presencia (~/.config/presencia/config, la
# PC) lo cumple su modo ausente y el shell no apaga nada; sin presencia (la
# notebook) el shell hace dpms off a los minutos elegidos y atenúa antes.
#   SHELL_REPOSO=propio|ausente   pisa la detección (vacío = detectar).
#   SHELL_REPOSO_SEG=N   solo para una instancia de prueba: N segundos en vez
#                de los minutos de la Configuración.
#   SHELL_REPOSO_DRY=1   loguea el dpms en vez de correrlo. Una instancia de
#   prueba (SHELL_ATAJOS=0 o SHELL_POWER_DRY=1) arranca así salvo que se le
#   pase SHELL_REPOSO_DRY=0: si no, apagaría las pantallas de Ferox.
export SHELL_IDLE="${SHELL_IDLE:-${SHELL_REPOSO:-}}" # lang-check: no
export SHELL_IDLE_SEC="${SHELL_IDLE_SEC:-${SHELL_REPOSO_SEG:-0}}" # lang-check: no
if [ "$SHELL_GLOBAL_SHORTCUTS" = 0 ] || [ "$SHELL_POWER_DRY" = 1 ]; then
    export SHELL_IDLE_DRY="${SHELL_IDLE_DRY:-${SHELL_REPOSO_DRY:-1}}" # lang-check: no
else
    export SHELL_IDLE_DRY="${SHELL_IDLE_DRY:-${SHELL_REPOSO_DRY:-0}}" # lang-check: no
fi

# El clima de la pantalla de bloqueo (services/Clima, Open-Meteo, sin cuenta):
#   SHELL_CLIMA="lat,lon"   de dónde (vacío = sin clima: no se pide ni se
#                muestra). Se pone en ~/.config/shell/entorno.
export SHELL_WEATHER="${SHELL_WEATHER:-${SHELL_CLIMA:-}}" # lang-check: no

# Archivo de los ajustes de la Configuración (configuracion/, Super+I): el
# acento y qué se ve en la pastilla (services/Ajustes). Vacío =
# ~/.config/shell/ajustes.json. Una instancia de prueba lo apunta a /tmp
# para no pisar lo que eligió Ferox.
export SHELL_SETTINGS="${SHELL_SETTINGS:-${SHELL_AJUSTES:-}}" # lang-check: no

# Archivo de config del proyecto presencia, del que la Configuración
# (Comportamiento → Modo ausente) cambia solo "ausente_min"
# (services/Presencia). Vacío = ~/.config/presencia/config. Una instancia de
# prueba lo apunta a /tmp para no pisar lo de Ferox.
export SHELL_PRESENCE_CONFIG="${SHELL_PRESENCE_CONFIG:-${SHELL_PRESENCIA_CONFIG:-}}" # lang-check: no

# Carpeta de las entradas fijadas del portapapeles (portapapeles/): un
# archivo por fijada más el índice fijadas.json. Vacío =
# ~/.local/share/shell/portapapeles. Una instancia de prueba la apunta a /tmp
# para no tocar las fijadas de Ferox.
export SHELL_CLIPBOARD_PINS="${SHELL_CLIPBOARD_PINS:-${SHELL_PORTAPAPELES_FIJADAS:-}}" # lang-check: no

# Modo gamer de la pastilla (services/Gamer): vacío = lo detecta solo (el
# hypr-perf-mode de ~/Proyectos/modos prendido); 1 = siempre, 0 = nunca. Para
# verlo en una instancia de prueba sin tocar Hyprland. En vivo:
# `./run.sh ipc call gamer modo on|off|auto`.
export SHELL_GAMER="${SHELL_GAMER:-}"
# A quién se le hace ping para el dato de la pastilla en modo gamer
# (provisorio: lo decide Ferox).
export SHELL_GAMER_PING="${SHELL_GAMER_PING:-1.1.1.1}"
# Carpeta donde MangoHud deja el log del que salen los fps de la pastilla en
# modo gamer: la misma que el `output_folder` de gamer/MangoHud.conf. Una
# instancia de prueba puede apuntarla a otra para no leer el juego de Ferox.
export SHELL_GAMER_FPS_DIR="${SHELL_GAMER_FPS_DIR:-/tmp/shell-fps}"

# El equipo de la sección "Servidor" de la ventana Discos (discos/): un Host
# de ~/.ssh/config al que se entra sin contraseña (se lee con
# `ssh -o BatchMode=yes`). Vacío = sin columna. Se pone en
# ~/.config/shell/entorno. En vivo, hasta reiniciar:
# `./run.sh ipc call discos host NOMBRE`.
export SHELL_DISKS_SERVER="${SHELL_DISKS_SERVER:-${SHELL_DISCOS_SERVIDOR:-}}" # lang-check: no

# Recolector de basura de JavaScript de Qt (QV4). Desde Qt 6.8 marca en
# rebanadas de 5 ms (incremental) y el de Qt 6.12.0 tiene un defecto: un
# objeto que cambia de dueño en medio del ciclo queda sin marcar y se libera
# vivo. La memoria liberada la reusa otro y el proceso se cae lejos de la
# causa: SIGSEGV en QObjectWrapper::create al crear una entrada del
# historial de notificaciones (2026-11-12 05:06, el caché de propiedades de
# QQuickPath ya liberado y pisado por datos de un certificado SSL; volcado en
# coredumpctl) y, en el overlay de Shark con el mismo Qt, 24 caídas en 6 h
# en QV4::MarkStack::drain. 0 = cada ciclo termina de un tirón, como antes de
# Qt 6.8. Sacarlo solo cuando Qt lo arregle (6.12.1+).
# Medido el 2026-11-12 (instancia aislada con una prueba de estrés, 10 min en
# reposo + 2 min con 1 notificación cada 10 s; ciclos tras el arranque):
#   QV4_GC_TIMELIMIT=0   4 ciclos en 12 min, pausa mediana 195 ms, máx 220 ms
#                        (los 4 de >=50 ms: uno cada ~3 min, congela el shell)
#   QV4_GC_TIMELIMIT=5   1 ciclo en 12 min, 68 ms (en rebanadas de 5 ms)
# Con estrés (300 s, ráfagas + recargas cada 20 s, 0 y 5 en paralelo): ninguno
# se cayó (14 recargas, ~6600 notificaciones cada uno), así que la prueba no
# reproduce la caída. Con 0 el tirón en uso normal pasa la regla (>=50 ms más
# de una vez cada 5 min): el export queda comentado, o sea Qt de fábrica,
# hasta que Ferox decida entre el tirón y el riesgo del defecto de Qt.
# export QV4_GC_TIMELIMIT="${QV4_GC_TIMELIMIT:-0}"

# El archivo de atajos que lee la hoja de atajos (atajos/, `ipc call atajos
# toggle`) con overview/atajos.py y vigila para releer. Vacío =
# ~/.config/hypr/hyprland.lua. Una instancia de prueba lo apunta a una copia.
export SHELL_SHORTCUTS_FILE="${SHELL_SHORTCUTS_FILE:-${SHELL_ATAJOS_ARCHIVO:-}}" # lang-check: no
# Lo propio de cada uno para esa hoja (ejemplos/atajos.toml). Vacío =
# ~/.config/shell/atajos.toml.
export SHELL_SHORTCUTS_CONFIG="${SHELL_SHORTCUTS_CONFIG:-${SHELL_ATAJOS_CONFIG:-}}" # lang-check: no

# Solo para diagnóstico, sin valor por defecto:
#   QSG_INFO=1   imprime el render loop y el backend gráfico al arrancar.
#   CLIPHIST_DB_PATH=/tmp/cliphist-prueba/db   la base de cliphist que usa el
#                portapapeles (portapapeles/): la leen los procesos de
#                cliphist que lanza el shell. Una instancia de prueba la
#                apunta a otro lado para no tocar el historial de Ferox.

if [[ "${1:-}" == checklist ]]; then
    exec "$repo/debug/checklist.sh"
fi

exec qs -p "$repo" "$@"
