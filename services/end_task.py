#!/usr/bin/env python3
"""Finaliza el proceso de UNA ventana de Hyprland (services/Windows.qml).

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

GRACE = 2.0


def pid_of(address: str) -> int | None:
    """El pid de la ventana `address` según Hyprland, o None si no está."""
    output = subprocess.run(
        ["hyprctl", "-j", "clients"], capture_output=True, text=True, timeout=5, check=True
    ).stdout
    for client in json.loads(output):
        if client.get("address") == address:
            pid = client.get("pid")
            return pid if isinstance(pid, int) and not isinstance(pid, bool) else None
    return None


def forbidden(pid: int, shell: int) -> str | None:
    if pid <= 1:
        return f"pid {pid} is never killed"
    if pid == shell or pid == os.getppid():
        return f"pid {pid} is the shell"
    if pid == os.getpid():
        return f"pid {pid} is this script"
    return None


def terminated(pidfd: int, wait: float) -> bool:
    """El proceso del pidfd terminó dentro de `espera` segundos."""
    poll = select.poll()
    poll.register(pidfd, select.POLLIN)
    return bool(poll.poll(int(wait * 1000)))


def end_task(address: str, shell: int, grace: float) -> tuple[bool, str]:
    try:
        pid = pid_of(address)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        return False, f"error: hyprctl: {error}"
    if pid is None:
        return False, f"error: no window {address}"
    reason = forbidden(pid, shell)
    if reason:
        return False, f"error: {reason}"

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
            pid_again = pid_of(address)
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            return False, f"error: hyprctl: {error}"
        if pid_again is None:
            return True, f"ok term pid={pid}"
        if pid_again != pid:
            return False, f"error: window {address} changed pid ({pid} -> {pid_again})"

        try:
            signal.pidfd_send_signal(pidfd, signal.SIGTERM)
        except ProcessLookupError:
            return True, f"ok term pid={pid}"
        except OSError as error:
            return False, f"error: SIGTERM to {pid}: {error.strerror}"
        if terminated(pidfd, grace):
            return True, f"ok term pid={pid}"

        try:
            signal.pidfd_send_signal(pidfd, signal.SIGKILL)
        except ProcessLookupError:
            return True, f"ok term pid={pid}"
        except OSError as error:
            return False, f"error: SIGKILL to {pid}: {error.strerror}"
        if terminated(pidfd, grace):
            return True, f"ok kill pid={pid}"
        return False, f"error: pid {pid} still alive after SIGKILL"
    finally:
        os.close(pidfd)


def main() -> int:
    if len(sys.argv) not in (3, 4):
        print("error: usage: end_task.py <address> <shell pid> [grace]")
        return 1
    try:
        shell = int(sys.argv[2])
        grace = float(sys.argv[3]) if len(sys.argv) == 4 else GRACE
    except ValueError:
        print("error: shell pid and grace must be numbers")
        return 1
    ok, line = end_task(sys.argv[1], shell, grace)
    print(line)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
