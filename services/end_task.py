#!/usr/bin/env python3
"""Ends the process of ONE Hyprland window (services/Windows.qml).

    end_task.py <address> <shell pid> [grace in seconds]

Looks up the window by its exact address in `hyprctl -j clients`, takes the
pid Hyprland reports for it and sends it SIGTERM; if still alive after the
grace (2 s), SIGKILL.

It never kills by name or pattern: only that pid. Signals go through a
pidfd, so if the process dies and the kernel reuses the number, the signal
does not reach another one. With the pidfd already open the window is read
again: if its pid changed between the two reads, nothing is sent.

It does not kill pid <= 1, nor the shell, nor this script or its parent.

One line on stdout: `ok term pid=N`, `ok kill pid=N` or `error: reason`.
Exits 0 if the process ended, 1 if not.

"""

import json
import os
import select
import signal
import subprocess
import sys

GRACE = 2.0


def pid_of(address: str) -> int | None:
    """The pid of window `address` per Hyprland, or None if it is not there."""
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
    """The pidfd's process ended within `wait` seconds."""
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
        # The pidfd already pins the process: if the window is still that pid's, it
        # is the same one Hyprland reported.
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
