#!/usr/bin/env python3
"""Los fps del juego para la pastilla en modo gamer (services/Gamer.qml).

Los fps solo se miden desde adentro del juego: los mide MangoHud, con el HUD
vacío (gamer/MangoHud.conf), y los deja en su log, un renglón por segundo en
un CSV de la carpeta que se le pasa (tmpfs: no toca el disco). Esto mira el
CSV más nuevo y saca el primer campo (`fps`) del último renglón.

    gamer_fps.py <carpeta> <segundos entre lecturas>

Imprime un entero por renglón, solo cuando cambia; -1 = no hay ningún juego
bajo MangoHud (no hay log, o hace más de STALE segundos que nadie escribe).
Lo lanza Gamer.qml mientras alguna pastilla muestra los datos y lo mata al
dejar de mostrarlos: cada lectura es listar una carpeta y leer el final de un
archivo. No borra los logs viejos: son de MangoHud y se van con /tmp.
"""
import os
import sys
import time

# MangoHud escribe una vez por segundo (log_interval=1000): pasado esto sin
# un renglón nuevo, el juego se cerró.
STALE = 3.5
# Lo que se lee del final del archivo: sobra para un renglón (unos 100 bytes).
TAIL = 1024


def newest(folder):
    """El log más nuevo de la carpeta y cuándo se escribió."""
    best, best_mtime = None, 0.0
    try:
        with os.scandir(folder) as entries:
            for entry in entries:
                # El resumen que MangoHud deja al cerrar no trae los fps.
                if not entry.name.endswith(".csv") or entry.name.endswith("_summary.csv"):
                    continue
                try:
                    mtime = entry.stat().st_mtime
                except OSError:
                    continue
                if mtime > best_mtime:
                    best, best_mtime = entry.path, mtime
    except OSError:
        pass
    return best, best_mtime


def last_fps(path):
    """Los fps del último renglón entero, o -1."""
    try:
        with open(path, "rb") as log:
            log.seek(0, os.SEEK_END)
            log.seek(max(0, log.tell() - TAIL))
            tail = log.read()
    except OSError:
        return -1
    # Lo que queda después del último salto de línea está a medio escribir.
    lines = tail.split(b"\n")[:-1]
    if not lines:
        return -1
    try:
        return round(float(lines[-1].split(b",", 1)[0]))
    except ValueError:
        # Todavía no hay datos: es el encabezado.
        return -1


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    folder = sys.argv[1]
    interval = max(0.5, float(sys.argv[2]))
    parent = os.getppid()
    shown = None
    # Si el shell muere sin matarlo, no queda dando vueltas.
    while os.getppid() == parent:
        path, mtime = newest(folder)
        fps = last_fps(path) if path and time.time() - mtime <= STALE else -1
        if fps != shown:
            shown = fps
            try:
                print(fps, flush=True)
            except BrokenPipeError:
                break
        time.sleep(interval)


if __name__ == "__main__":
    main()
