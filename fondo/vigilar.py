#!/usr/bin/env python3
"""Avisa cuando cambian las carpetas de fondos (fondo/Fondos.qml).

    vigilar.py <carpeta> [<carpeta>...]

Imprime una línea "cambio" por cada tanda de cambios (archivo nuevo,
terminado de copiar, movido o borrado). inotify por ctypes: sin sondeo, sin
dependencias. Si una carpeta todavía no existe (videos/) se engancha cuando
aparece, porque la carpeta de arriba también se vigila.
"""
import ctypes
import ctypes.util
import os
import sys

IN_CLOSE_WRITE, IN_MOVED_FROM, IN_MOVED_TO, IN_CREATE, IN_DELETE = 0x8, 0x40, 0x80, 0x100, 0x200
MASK = IN_CLOSE_WRITE | IN_MOVED_FROM | IN_MOVED_TO | IN_CREATE | IN_DELETE

libc = ctypes.CDLL(ctypes.util.find_library("c"), use_errno=True)
fd = libc.inotify_init1(0)
if fd < 0:
    sys.exit(1)

dirs = [d.rstrip("/") for d in sys.argv[1:]]
watched = set()


def enganchar():
    for d in dirs:
        if d not in watched and os.path.isdir(d) and libc.inotify_add_watch(fd, d.encode(), MASK) >= 0:
            watched.add(d)


enganchar()
try:
    while True:
        os.read(fd, 65536)
        enganchar()
        print("cambio", flush=True)
except (BrokenPipeError, KeyboardInterrupt):
    pass
