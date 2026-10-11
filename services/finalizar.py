#!/usr/bin/env python3
"""Finaliza el proceso de UNA ventana de Hyprland (services/Ventanas.qml).

    finalizar.py <address> <pid del shell> [gracia en segundos]

Busca la ventana por su dirección exacta en `hyprctl -j clients`, toma el pid
que Hyprland informa para ella y le manda SIGTERM; si pasada la gracia (2 s)
sigue vivo, SIGKILL.

Nunca mata por nombre ni por patrón: solo ese pid. Las señales van por un
pidfd, así que si el proceso muere y el kernel reusa el número, la señal no
le llega a otro. Con el pidfd ya abierto se vuelve a leer la ventana: si su
pid cambió entre las dos lecturas, no se manda nada.

No mata pid <= 1, ni al shell, ni a este script ni a su padre.

Una línea por stdout: `ok term pid=N`, `ok kill pid=N` o `error: motivo`.
Sale con 0 si el proceso terminó, 1 si no.
"""

import json
import os
import select
import signal
import subprocess
import sys

GRACIA = 2.0


def pid_de(address: str) -> int | None:
    """El pid de la ventana `address` según Hyprland, o None si no está."""
    salida = subprocess.run(
        ["hyprctl", "-j", "clients"], capture_output=True, text=True, timeout=5, check=True
    ).stdout
    for cliente in json.loads(salida):
        if cliente.get("address") == address:
            pid = cliente.get("pid")
            return pid if isinstance(pid, int) and not isinstance(pid, bool) else None
    return None


def prohibido(pid: int, shell: int) -> str | None:
    if pid <= 1:
        return f"pid {pid} no se mata"
    if pid == shell or pid == os.getppid():
        return f"pid {pid} es el shell"
    if pid == os.getpid():
        return f"pid {pid} es este script"
    return None


def terminado(pidfd: int, espera: float) -> bool:
    """El proceso del pidfd terminó dentro de `espera` segundos."""
    poll = select.poll()
    poll.register(pidfd, select.POLLIN)
    return bool(poll.poll(int(espera * 1000)))


def finalizar(address: str, shell: int, gracia: float) -> tuple[bool, str]:
    try:
        pid = pid_de(address)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        return False, f"error: hyprctl: {error}"
    if pid is None:
        return False, f"error: sin ventana {address}"
    motivo = prohibido(pid, shell)
    if motivo:
        return False, f"error: {motivo}"

    try:
        pidfd = os.pidfd_open(pid)
    except ProcessLookupError:
        return True, f"ok term pid={pid}"
    except OSError as error:
        return False, f"error: pid {pid}: {error.strerror}"
    try:
        # El pidfd ya fija al proceso: si la ventana sigue siendo de ese pid,
        # es el mismo que informó Hyprland.
        try:
            otra_vez = pid_de(address)
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            return False, f"error: hyprctl: {error}"
        if otra_vez is None:
            return True, f"ok term pid={pid}"
        if otra_vez != pid:
            return False, f"error: la ventana {address} cambió de pid ({pid} -> {otra_vez})"

        try:
            signal.pidfd_send_signal(pidfd, signal.SIGTERM)
        except ProcessLookupError:
            return True, f"ok term pid={pid}"
        except OSError as error:
            return False, f"error: SIGTERM a {pid}: {error.strerror}"
        if terminado(pidfd, gracia):
            return True, f"ok term pid={pid}"

        try:
            signal.pidfd_send_signal(pidfd, signal.SIGKILL)
        except ProcessLookupError:
            return True, f"ok term pid={pid}"
        except OSError as error:
            return False, f"error: SIGKILL a {pid}: {error.strerror}"
        if terminado(pidfd, gracia):
            return True, f"ok kill pid={pid}"
        return False, f"error: pid {pid} sigue vivo después de SIGKILL"
    finally:
        os.close(pidfd)


def main() -> int:
    if len(sys.argv) not in (3, 4):
        print("error: uso: finalizar.py <address> <pid del shell> [gracia]")
        return 1
    try:
        shell = int(sys.argv[2])
        gracia = float(sys.argv[3]) if len(sys.argv) == 4 else GRACIA
    except ValueError:
        print("error: el pid del shell y la gracia son números")
        return 1
    ok, linea = finalizar(sys.argv[1], shell, gracia)
    print(linea)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
