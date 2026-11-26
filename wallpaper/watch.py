#!/usr/bin/env python3
"""Avisa cuando cambian las carpetas de fondos (wallpaper/WallpaperPicker.qml).

    vigilar.py <carpeta> [<carpeta>...]

Imprime una línea "cambio" por cada tanda de cambios (archivo nuevo,
terminado de copiar, movido o borrado). inotify por ctypes: sin sondeo, sin
dependencias.

Una carpeta que todavía no existe se engancha cuando aparece: mientras
tanto se vigila el antepasado más cercano que sí existe (solo por carpetas
nuevas, sin avisar sus otros cambios). Pasó en la laptop (2026-11-15):
~/Pictures/Wallpapers llegó copiada con el shell ya corriendo, el vigía no
miraba nada y el selector quedó en "No hay fondos" hasta reiniciar. Si una
carpeta vigilada se borra o se mueve, se vuelve a esperar que aparezca.
"""
import ctypes
import ctypes.util
import os
import struct
import sys

IN_CLOSE_WRITE, IN_MOVED_FROM, IN_MOVED_TO = 0x8, 0x40, 0x80
IN_CREATE, IN_DELETE, IN_DELETE_SELF, IN_MOVE_SELF = 0x100, 0x200, 0x400, 0x800
IN_IGNORED, IN_ONLYDIR = 0x8000, 0x01000000
MASK = IN_CLOSE_WRITE | IN_MOVED_FROM | IN_MOVED_TO | IN_CREATE | IN_DELETE | IN_DELETE_SELF | IN_MOVE_SELF
# Un antepasado: solo interesa que aparezca (o se vaya) una carpeta.
MASK_ARRIBA = IN_CREATE | IN_MOVED_TO | IN_DELETE_SELF | IN_MOVE_SELF | IN_ONLYDIR

libc = ctypes.CDLL(ctypes.util.find_library("c"), use_errno=True)
fd = libc.inotify_init1(0)
if fd < 0:
    sys.exit(1)

dirs = [os.path.abspath(d.rstrip("/") or "/") for d in sys.argv[1:]]
watches = {}  # wd -> (ruta, es_carpeta_de_fondos, (st_dev, st_ino))


def nodo(ruta):
    try:
        st = os.stat(ruta)
        return (st.st_dev, st.st_ino)
    except OSError:
        return None


def vigilar(ruta, mascara, propia):
    wd = libc.inotify_add_watch(fd, ruta.encode(), mascara)
    if wd >= 0:
        watches[wd] = (ruta, propia, nodo(ruta))
    return wd >= 0


def enganchar():
    """Engancha lo que falte. True si apareció alguna carpeta de fondos."""
    # Un watch sigue al inodo: si en su ruta ya hay otra cosa (la carpeta,
    # o la de arriba, se movió con ella adentro), se suelta.
    for wd, (ruta, _propia, ino) in list(watches.items()):
        if nodo(ruta) != ino:
            libc.inotify_rm_watch(fd, wd)
            watches.pop(wd, None)
    vigiladas = {ruta for ruta, propia, _ in watches.values() if propia}
    nueva = False
    for d in dirs:
        if d in vigiladas:
            continue
        if os.path.isdir(d) and vigilar(d, MASK, True):
            nueva = True
            continue
        # El antepasado más cercano que existe. Si ya se vigila (otra
        # carpeta de fondos, como Wallpapers para videos/) no se toca:
        # inotify_add_watch sobre la misma ruta le pisaría la máscara.
        arriba = os.path.dirname(d)
        while arriba != "/" and not os.path.isdir(arriba):
            arriba = os.path.dirname(arriba)
        if arriba not in {ruta for ruta, _, _ in watches.values()}:
            vigilar(arriba, MASK_ARRIBA, False)
    return nueva


def eventos(buf):
    i = 0
    while i + 16 <= len(buf):
        wd, mask, _cookie, largo = struct.unpack_from("iIII", buf, i)
        yield wd, mask
        i += 16 + largo


enganchar()
try:
    while True:
        buf = os.read(fd, 65536)
        cambio = False
        for wd, mask in eventos(buf):
            propia = watches.get(wd, ("", False, None))[1]
            if mask & (IN_IGNORED | IN_MOVE_SELF):
                # Movida: inotify la seguiría a su ruta nueva; se suelta y
                # se espera que vuelva a aparecer donde se la busca.
                if mask & IN_MOVE_SELF and wd in watches:
                    libc.inotify_rm_watch(fd, wd)
                watches.pop(wd, None)
                cambio = cambio or propia
            elif propia:
                cambio = True
        # Lo que se fue o apareció, se vuelve a enganchar.
        if enganchar():
            cambio = True
        if cambio:
            print("cambio", flush=True)
except (BrokenPipeError, KeyboardInterrupt):
    pass
