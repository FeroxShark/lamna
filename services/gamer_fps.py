#!/usr/bin/env python3
"""The game's fps for the pill in gamer mode (services/Gamer.qml).

Fps can only be measured from inside the game: MangoHud measures them, with
an empty HUD (gamer/MangoHud.conf), and leaves them in its log, one line per
second in a CSV of the folder passed in (tmpfs: does not touch the disk).
This looks at the newest CSV and takes the first field (`fps`) of the last
line.

    gamer_fps.py <folder> <seconds between reads>

Prints one integer per line, only when it changes; -1 = no game under
MangoHud (no log, or nobody has written for more than STALE seconds).
Gamer.qml launches it while some pill shows the data and kills it when it
stops showing them: each read is listing a folder and reading the end of a
file. It does not delete old logs: they are MangoHud's and go with /tmp.

"""
import os
import sys
import time

# MangoHud writes once per second (log_interval=1000): past this without a
# new line, the game closed.
STALE = 3.5
# What is read from the end of the file: plenty for a line (about 100 bytes).
TAIL = 1024


def newest(folder):
    """The newest log in the folder and when it was written."""
    best, best_mtime = None, 0.0
    try:
        with os.scandir(folder) as entries:
            for entry in entries:
                # The summary MangoHud leaves on closing does not carry the fps.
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
    """The fps of the last complete line, or -1."""
    try:
        with open(path, "rb") as log:
            log.seek(0, os.SEEK_END)
            log.seek(max(0, log.tell() - TAIL))
            tail = log.read()
    except OSError:
        return -1
    # What is after the last newline is half written.
    lines = tail.split(b"\n")[:-1]
    if not lines:
        return -1
    try:
        return round(float(lines[-1].split(b",", 1)[0]))
    except ValueError:
        # No data yet: it is the header.
        return -1


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    folder = sys.argv[1]
    interval = max(0.5, float(sys.argv[2]))
    parent = os.getppid()
    shown = None
    # If the shell dies without killing it, it does not stay spinning.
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
