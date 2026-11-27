#!/usr/bin/env python3
"""Reports when the wallpaper folders change (wallpaper/WallpaperPicker.qml).

    watch.py <folder> [<folder>...]

Prints one "change" line per batch of changes (new file, finished copying,
moved or deleted). inotify through ctypes: no polling, no dependencies.

A folder that does not exist yet is hooked when it appears: meanwhile the
closest existing ancestor is watched (only for new folders, without reporting
its other changes). Happened on the laptop (2026-11-15): ~/Pictures/Wallpapers
arrived copied with the shell already running, the watcher watched nothing and
the picker stayed on "No wallpapers" until a restart. If a watched folder is
deleted or moved, it waits for it to appear again.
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
# An ancestor: only a folder appearing (or leaving) matters.
MASK_ANCESTOR = IN_CREATE | IN_MOVED_TO | IN_DELETE_SELF | IN_MOVE_SELF | IN_ONLYDIR

libc = ctypes.CDLL(ctypes.util.find_library("c"), use_errno=True)
fd = libc.inotify_init1(0)
if fd < 0:
    sys.exit(1)

dirs = [os.path.abspath(d.rstrip("/") or "/") for d in sys.argv[1:]]
watches = {}  # wd -> (path, is_wallpaper_folder, (st_dev, st_ino))


def inode_of(path):
    try:
        st = os.stat(path)
        return (st.st_dev, st.st_ino)
    except OSError:
        return None


def add_watch(path, mask_bits, own):
    wd = libc.inotify_add_watch(fd, path.encode(), mask_bits)
    if wd >= 0:
        watches[wd] = (path, own, inode_of(path))
    return wd >= 0


def hook():
    """Hooks what is missing. True if any wallpaper folder appeared."""
    # A watch follows the inode: if its path now holds something else (the
    # folder, or the one above, moved with it inside), it is released.
    for wd, (path, _own, ino) in list(watches.items()):
        if inode_of(path) != ino:
            libc.inotify_rm_watch(fd, wd)
            watches.pop(wd, None)
    watched = {path for path, own, _ in watches.values() if own}
    added = False
    for d in dirs:
        if d in watched:
            continue
        if os.path.isdir(d) and add_watch(d, MASK, True):
            added = True
            continue
        # The closest existing ancestor. If already watched (another wallpaper
        # folder, like Wallpapers for videos/) it is left alone:
        # inotify_add_watch on the same path would overwrite its mask.
        parent = os.path.dirname(d)
        while parent != "/" and not os.path.isdir(parent):
            parent = os.path.dirname(parent)
        if parent not in {path for path, _, _ in watches.values()}:
            add_watch(parent, MASK_ANCESTOR, False)
    return added


def events(buf):
    i = 0
    while i + 16 <= len(buf):
        wd, mask, _cookie, length = struct.unpack_from("iIII", buf, i)
        yield wd, mask
        i += 16 + length


hook()
try:
    while True:
        buf = os.read(fd, 65536)
        changed = False
        for wd, mask in events(buf):
            own = watches.get(wd, ("", False, None))[1]
            if mask & (IN_IGNORED | IN_MOVE_SELF):
                # Moved: inotify would follow it to its new path; release it
                # and wait for it to appear again where it is looked for.
                if mask & IN_MOVE_SELF and wd in watches:
                    libc.inotify_rm_watch(fd, wd)
                watches.pop(wd, None)
                changed = changed or own
            elif own:
                changed = True
        # Whatever left or appeared gets hooked again.
        if hook():
            changed = True
        if changed:
            print("change", flush=True)
except (BrokenPipeError, KeyboardInterrupt):
    pass
