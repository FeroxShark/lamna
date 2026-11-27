#!/usr/bin/env python3
"""The connected disks, as JSON, for the Disks window (services/Disks.qml).

    python3 services/disks.py                 this PC: one line now and
                                               another each time something
                                               changes
    python3 services/disks.py --server H      H's over ssh: one line and
                                               exit (SIGTERM cuts the ssh
                                               and exits saying nothing)

Read only: `lsblk --json` (here or via `ssh -o BatchMode=yes`), it never
mounts, unmounts or writes, and nothing asks for sudo.

Each line is `{"ok": true, "disks": [...]}` or `{"ok": false, "error": "…"}`
(`error`, `detail`, a partition's "encrypted" and "swap" are fixed English texts:
services/Disks.qml translates them; `cause`, if any, is the raw exception), with one physical disk per entry (no zram, loop or CD drives), removable
ones first:

    {"id": "sdc", "name": "Kingston DataTraveler 2.0", "connection": "USB",
     "removable": true, "size": 15483273216, "state": "ok", "detail": "",
     "partitions": [{"id": "sdc1", "label": "BACKUP", "filesystem": "ext4",
                      "size": 15481176064, "mount": "", "others": 0,
                      "used": -1, "total": -1, "shared": ""}]}

`state` is "ok", "unresponsive" (the disk shows size 0: an empty drive or a
dead USB stick) or "empty" (nothing formatted; `detail` says if it does not
even have a partition table). Those are not hidden: they are exactly the
ones that need to be seen.

`partitions` holds what has a filesystem (a partition, what is inside an
open LUKS or LVM, or the whole disk if it was formatted without
partitioning). `mount` is where it is mounted ("" unmounted; `others`, how
many more mount points: btrfs subvolumes); `used` and `total` are -1 when
unmounted. `shared` is the id of the mounted partition it shares the
filesystem with (a multi-disk btrfs): it is not loose even if lsblk shows
no mount point.

No polling: it learns of a plug from udev uevents (netlink, no permissions
needed) and of a mount because the kernel reports it in /proc/self/mounts.
A line on stdin forces a read (used space does not report); stdin closed,
it exits.
"""
import json
import os
import select
import signal
import socket
import subprocess
import sys
import time

COLUMNS = "NAME,TYPE,TRAN,SIZE,MODEL,VENDOR,RM,HOTPLUG,FSTYPE,LABEL,UUID,MOUNTPOINTS,FSUSED,FSSIZE,PTTYPE"
LSBLK = ["lsblk", "--json", "--bytes", "--output", COLUMNS]

# What is not a physical disk even if lsblk lists it as `disk`.
VIRTUAL = ("zram", "loop", "ram", "nbd", "dm-", "md")
# Containers: what matters is what they hold, if they are open.
CONTAINERS = {"crypto_LUKS": "encrypted", "LVM2_member": "LVM", "linux_raid_member": "RAID"}
# The vendor that says nothing (every SATA disk is "ATA").
NO_VENDOR = {"", "ata", "nvme", "generic", "usb"}
LINKS = {"usb": "USB", "sata": "SATA", "ata": "SATA", "nvme": "NVMe", "mmc": "Card", "sas": "SAS"}

SSH_CONNECT_S = 5
SSH_TOTAL_S = 12
# A plug is several uevents (the disk and each partition): read when QUIET_S
# passed without any, and at most BURST_S after the first.
QUIET_S = 0.4
BURST_S = 3.0


def number(v) -> int:
    try:
        return int(v)
    except (TypeError, ValueError):
        return -1


def name_of(dev: dict) -> str:
    model = " ".join((dev.get("model") or "").replace("_", " ").split())
    vendor = " ".join((dev.get("vendor") or "").split())
    if vendor.lower() in NO_VENDOR or model.lower().startswith(vendor.lower()):
        vendor = ""
    return " ".join(x for x in (vendor, model) if x)


def filesystems(node: dict, out: list) -> None:
    """What has a filesystem in `node` and below."""
    children = node.get("children") or []
    fstype = node.get("fstype") or ""
    if fstype and not (fstype in CONTAINERS and children):
        mounts = [m for m in (node.get("mountpoints") or []) if m]
        swap = "[SWAP]" in mounts
        mounts = sorted((m for m in mounts if m != "[SWAP]"), key=lambda m: (m != "/", len(m), m))
        used, total = number(node.get("fsused")), number(node.get("fssize"))
        out.append({
            "id": node.get("name") or "",
            "label": (node.get("label") or "").strip(),
            "filesystem": CONTAINERS.get(fstype, fstype),
            "size": max(0, number(node.get("size"))),
            "mount": mounts[0] if mounts else ("swap" if swap else ""),
            "others": max(0, len(mounts) - 1),
            "used": used if mounts and total > 0 else -1,
            "total": total if mounts and total > 0 else -1,
            "shared": "",
            "_uuid": node.get("uuid") or "",
        })
    for child in children:
        filesystems(child, out)


def disks(tree: dict) -> list:
    out = []
    for dev in tree.get("blockdevices") or []:
        name = dev.get("name") or ""
        if dev.get("type") != "disk" or name.startswith(VIRTUAL):
            continue
        parts = []
        filesystems(dev, parts)
        size = max(0, number(dev.get("size")))
        tran = (dev.get("tran") or "").lower()
        state, detail = "ok", ""
        if size == 0:
            state = "unresponsive"
        elif not parts:
            state = "empty"
            detail = "no formatted partitions" if dev.get("pttype") or dev.get("children") else "no partition table"
        out.append({
            "id": name,
            "name": name_of(dev),
            "connection": LINKS.get(tran, tran.upper()),
            "removable": tran == "usb" or bool(dev.get("rm")) or bool(dev.get("hotplug")),
            "size": size,
            "state": state,
            "detail": detail,
            "partitions": parts,
        })
    # A multi-disk filesystem (btrfs) is mounted through one only: the others
    # are not loose.
    mounted = {}
    for d in out:
        for p in d["partitions"]:
            if p["_uuid"] and p["mount"]:
                mounted.setdefault(p["_uuid"], p)
    for d in out:
        for p in d["partitions"]:
            mate = mounted.get(p.pop("_uuid"))
            if mate and mate is not p and not p["mount"]:
                p["shared"] = mate["id"]
                p["mount"] = mate["mount"]
                p["others"] = mate["others"]
    out.sort(key=lambda d: (not d["removable"], d["id"]))
    return out


def line(payload: dict) -> str:
    return json.dumps(payload, ensure_ascii=False, separators=(",", ":"))


def parse(stdout: str) -> dict:
    try:
        return {"ok": True, "disks": disks(json.loads(stdout))}
    except (ValueError, TypeError, AttributeError) as e:
        return {"ok": False, "error": "lsblk answered something unreadable", "cause": str(e)}


def local() -> dict:
    try:
        r = subprocess.run(LSBLK, capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError) as e:
        return {"ok": False, "error": "lsblk did not run", "cause": str(e)}
    if r.returncode != 0:
        return {"ok": False, "error": "lsblk failed"}
    return parse(r.stdout)


# What ssh says → why it does not answer, in one sentence.
SSH_WHY = (
    ("timed out", "no answer"),
    ("no route to host", "no answer"),
    ("network is unreachable", "no network"),
    ("could not resolve", "that name cannot be found"),
    ("name or service not known", "that name cannot be found"),
    ("connection refused", "it refused the connection"),
    ("permission denied", "it did not allow a login without password"),
    ("host key verification failed", "its key changed and ssh does not trust it"),
)


def remote(host: str) -> dict:
    cmd = ["ssh", "-o", "BatchMode=yes", "-o", f"ConnectTimeout={SSH_CONNECT_S}", host, *LSBLK]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=SSH_TOTAL_S, stdin=subprocess.DEVNULL)
    except subprocess.TimeoutExpired:
        return {"ok": False, "error": "no answer"}
    except OSError as e:
        return {"ok": False, "error": "ssh did not run", "cause": str(e)}
    if r.returncode == 0:
        return parse(r.stdout)
    err = r.stderr.strip().lower()
    for needle, why in SSH_WHY:
        if needle in err:
            return {"ok": False, "error": why}
    # 255 is ssh; any other, the remote lsblk.
    return {"ok": False, "error": "could not connect" if r.returncode == 255 else "it could not list its disks"}


def emit(payload: dict) -> None:
    sys.stdout.write(line(payload) + "\n")
    sys.stdout.flush()


def uevents():
    """The socket for udev events (with its rules already applied), or None."""
    try:
        s = socket.socket(socket.AF_NETLINK, socket.SOCK_DGRAM | socket.SOCK_NONBLOCK, 15)  # NETLINK_KOBJECT_UEVENT
        s.bind((0, 2))  # group 2: udev; 1 is the kernel, before the rules
        return s
    except OSError as e:
        print(f"disks.py: no udev events ({e}); mounts only", file=sys.stderr)
        return None


def watch() -> None:
    emit(local())
    poller = select.poll()
    nl = uevents()
    if nl is not None:
        poller.register(nl, select.POLLIN)
    # The kernel sets POLLPRI on the mount table when it changes.
    try:
        mounts = open("/proc/self/mounts", encoding="utf-8", errors="replace")
        poller.register(mounts, select.POLLPRI | select.POLLERR)
    except OSError:
        mounts = None
    stdin = sys.stdin.fileno()
    poller.register(stdin, select.POLLIN | select.POLLHUP)

    first = 0.0  # when the first event of the batch arrived (0 = none)
    last = 0.0
    while True:
        timeout = None
        if first:
            now = time.monotonic()
            due = min(last + QUIET_S, first + BURST_S)
            if now >= due:
                first = 0.0
                emit(local())
                continue
            timeout = (due - now) * 1000
        for fd, _event in poller.poll(timeout):
            hit = False
            if fd == stdin:
                if not os.read(stdin, 4096):
                    return  # the shell is gone
                emit(local())
                first = 0.0
                continue
            if nl is not None and fd == nl.fileno():
                try:
                    while True:
                        hit = b"SUBSYSTEM=block" in nl.recv(65536) or hit
                except BlockingIOError:
                    pass
                except OSError:
                    hit = True  # events were lost (buffer full): re-read
            else:
                hit = True
            if hit:
                last = time.monotonic()
                first = first or last


def main() -> int:
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "--server":
        # If the shell cuts the read (the window closed), the ssh is not left
        # orphaned: the exception makes subprocess.run kill it before exiting.
        signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
        emit(remote(args[1]))
        return 0
    if args:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        watch()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
