#!/usr/bin/env python3
# Launches `pactl subscribe` for services/Audio.qml, without letting it
# outlive the shell.
#
# Why it exists: a Quickshell Process that dies with the shell (reload,
# restart, SIGKILL) leaves `pactl subscribe` orphaned, reparented to
# systemd --user. Each orphan takes a pipewire-pulse connection; with the
# limit full, all audio goes down.
#
# What it does: PR_SET_PDEATHSIG = SIGTERM (the kernel sends SIGTERM to the
# child when the parent dies, whatever happens to the shell), then `exec` so
# the pid is pactl's (so Quickshell kills it directly). If the parent already
# changed before the prctl, it exits without launching anything.
import ctypes
import os
import signal
import sys

PR_SET_PDEATHSIG = 1

parent = os.getppid()
libc = ctypes.CDLL(None, use_errno=True)
if libc.prctl(PR_SET_PDEATHSIG, signal.SIGTERM, 0, 0, 0) != 0:
    sys.stderr.write("pactl_subscribe: prctl failed, continuing without PDEATHSIG\n")
# If the parent died between the fork and the prctl, we can no longer see it:
# exit.
if os.getppid() != parent:
    sys.exit(0)

os.execvp("pactl", ["pactl", "subscribe"])
