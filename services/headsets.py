#!/usr/bin/env python3
"""Battery of the USB headphones UPower does not see, for services/Batteries.

Prints the JSON of `headsetcontrol -b -o json` (version 4.x) and adds those
headsetcontrol does not support, read via hidraw:

  - HyperX Cloud Flight S (0951:16ea), interface 5. Protocol from
    https://github.com/esdedev/nogenuity (docs/PROTOCOL.md, "Second command
    set") and HyperHeadset (cloud_ii_wireless.rs): report 0x06 is written
    with the subcommand in byte 15 (0x01 connection, 0x02 battery, 0x03
    charging) and the answer arrives on the interrupt endpoint as
    `0B 00 BB <sub> …`: connection byte 4 == 1 (otherwise the headset is
    asleep), battery byte 7 in %, charging byte 4 == 1 (2 = full).

Off or without the dongle it does not print that headset. It never fails
noisily: without permissions or device, the list stays empty. It runs every
minute.
"""
import glob
import json
import os
import select
import shutil
import subprocess
import time

HYPERX = [("0951", "16EA", "HyperX Cloud Flight S")]


def headsetcontrol():
    if not shutil.which("headsetcontrol"):
        return []
    try:
        out = subprocess.run(["headsetcontrol", "-b", "-o", "json"], capture_output=True, text=True, timeout=5).stdout
        return json.loads(out).get("devices", []) or []
    except Exception:
        return []


def hidraw_of(vid, pid, iface):
    for h in sorted(glob.glob("/sys/class/hidraw/hidraw*")):
        try:
            uevent = open(os.path.join(h, "device", "uevent")).read().upper()
        except OSError:
            continue
        if f"0000{vid}:0000{pid}" not in uevent:
            continue
        if os.path.realpath(os.path.join(h, "device")).find(f":1.{iface}/") < 0:
            continue
        return "/dev/" + os.path.basename(h)
    return None


def ask(fd, sub, timeout=1.0):
    p = bytearray(62)
    p[:16] = bytes([0x06, 0, 0x02, 0, 0x9A, 0, 0, 0x68, 0x4A, 0x8E, 0x0A, 0, 0, 0, 0xBB, sub])
    os.write(fd, bytes(p))
    end = time.monotonic() + timeout
    while (left := end - time.monotonic()) > 0:
        r, _, _ = select.select([fd], [], [], left)
        if not r:
            break
        d = os.read(fd, 64)
        if len(d) >= 8 and d[0] == 0x0B and d[2] == 0xBB and d[3] == sub:
            return d
    return None


def hyperx(vid, pid, name):
    path = hidraw_of(vid, pid, 5)
    if not path:
        return None
    try:
        fd = os.open(path, os.O_RDWR | os.O_NONBLOCK)
    except OSError:
        return None
    try:
        conn = ask(fd, 0x01, 0.5)
        if not conn or conn[4] != 1:
            return None
        bat = ask(fd, 0x02)
        if not bat:
            return None
        chg = ask(fd, 0x03, 0.5)
        charging = bool(chg) and chg[4] in (1, 2)
        level = max(0, min(100, bat[7]))
        status = "BATTERY_CHARGING" if charging else "BATTERY_AVAILABLE"
        return {"device": name, "product": name, "battery": {"status": status, "level": level}}
    except OSError:
        return None
    finally:
        os.close(fd)


def main():
    devices = headsetcontrol()
    seen = {(d.get("product") or d.get("device") or "").lower() for d in devices}
    for vid, pid, name in HYPERX:
        if name.lower() in seen:
            continue
        d = hyperx(vid, pid, name)
        if d:
            devices.append(d)
    print(json.dumps({"devices": devices}))


if __name__ == "__main__":
    main()
