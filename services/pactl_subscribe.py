#!/usr/bin/env python3
# Lanza `pactl subscribe` para services/Audio.qml, pero que no sobreviva al shell.
#
# Por qué existe: un Process de Quickshell que muere con el shell (reload,
# reinicio, SIGKILL) deja a `pactl subscribe` huérfano, reparentado a
# systemd --user. Cada huérfano ocupa una conexión de pipewire-pulse; con el
# límite lleno se cae todo el audio.
#
# Qué hace: PR_SET_PDEATHSIG = SIGTERM (el kernel manda SIGTERM al hijo cuando
# muere el padre, pase lo que pase con el shell), después `exec` para que el
# pid sea el de pactl (así Quickshell lo mata directo). Si el padre ya cambió
# antes del prctl, sale sin lanzar nada.
import ctypes
import os
import signal
import sys

PR_SET_PDEATHSIG = 1

parent = os.getppid()
libc = ctypes.CDLL(None, use_errno=True)
if libc.prctl(PR_SET_PDEATHSIG, signal.SIGTERM, 0, 0, 0) != 0:
    sys.stderr.write("pactl_subscribe: prctl failed, continuing without PDEATHSIG\n")
# Si el padre murió entre el fork y el prctl, ya no lo podemos ver: salir.
if os.getppid() != parent:
    sys.exit(0)

os.execvp("pactl", ["pactl", "subscribe"])
