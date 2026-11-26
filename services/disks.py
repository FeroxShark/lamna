#!/usr/bin/env python3
"""Los discos conectados, en JSON, para la ventana Discos (services/Disks.qml).

    python3 services/disks.py                 esta PC: una línea ahora y otra
                                               cada vez que algo cambia
    python3 services/disks.py --servidor H    los de H por ssh: una línea y sale
                                               (con SIGTERM corta el ssh y
                                               sale sin decir nada)

Solo lee: `lsblk --json` (acá o por `ssh -o BatchMode=yes`), nunca monta,
desmonta ni escribe, y nada pide sudo.

Cada línea es `{"ok": true, "disks": [...]}` o `{"ok": false, "error": "…"}`,
con un disco físico por entrada (sin zram, loop ni lectoras de CD), los
extraíbles primero:

    {"id": "sdc", "name": "Kingston DataTraveler 2.0", "connection": "USB",
     "removable": true, "size": 15483273216, "state": "ok", "detail": "",
     "partitions": [{"id": "sdc1", "label": "BACKUP", "filesystem": "ext4",
                      "size": 15481176064, "mount": "", "others": 0,
                      "used": -1, "total": -1, "shared": ""}]}

`estado` es "ok", "unresponsive" (el disco figura con tamaño 0: una lectora
vacía o un pendrive muerto) o "vacio" (sin nada con formato; `detalle` dice
si ni siquiera tiene tabla de particiones). Esos no se esconden: son justo
los que hay que ver.

En `particiones` va lo que tiene sistema de archivos (una partición, lo que
hay adentro de un LUKS o un LVM abierto, o el disco entero si se formateó sin
particionar). `montaje` es dónde está montada ("" sin montar; `otros`, cuántos
puntos más: los subvolúmenes de btrfs); `usado` y `total` valen -1 sin montar.
`junto` es el id de la partición montada con la que comparte el sistema de
archivos (un btrfs de varios discos): no está suelta aunque lsblk no le
muestre punto de montaje.

Sin sondeo: se entera de un enchufe por los uevents de udev (netlink, no pide
permisos) y de un montaje porque el kernel avisa en /proc/self/mounts. Una
línea por stdin fuerza una lectura (lo ocupado no avisa); stdin cerrado, sale.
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

# Lo que no es un disco físico aunque lsblk lo liste como `disk`.
VIRTUAL = ("zram", "loop", "ram", "nbd", "dm-", "md")
# Contenedores: lo que importa es lo que tienen adentro, si están abiertos.
CONTAINERS = {"crypto_LUKS": "cifrado", "LVM2_member": "LVM", "linux_raid_member": "RAID"}
# El vendor que no dice nada (todo disco SATA es "ATA").
NO_VENDOR = {"", "ata", "nvme", "generic", "usb"}
LINKS = {"usb": "USB", "sata": "SATA", "ata": "SATA", "nvme": "NVMe", "mmc": "Card", "sas": "SAS"}

SSH_CONNECT_S = 5
SSH_TOTAL_S = 12
# Un enchufe son varios uevents (el disco y cada partición): se lee cuando
# pasaron QUIET_S sin ninguno, y a lo sumo a los BURST_S del primero.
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
    """Lo que hay con sistema de archivos en `node` y debajo."""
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
            "mount": mounts[0] if mounts else ("intercambio" if swap else ""),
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
            state = "vacio"
            detail = "sin particiones con formato" if dev.get("pttype") or dev.get("children") else "sin tabla de particiones"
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
    # Un sistema de archivos de varios discos (btrfs) se monta por uno solo:
    # los demás no están sueltos.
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
        return {"ok": False, "error": f"lsblk contestó algo que no se entiende ({e})"}


def local() -> dict:
    try:
        r = subprocess.run(LSBLK, capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError) as e:
        return {"ok": False, "error": f"lsblk no corrió ({e})"}
    if r.returncode != 0:
        return {"ok": False, "error": "lsblk falló"}
    return parse(r.stdout)


# Lo que dice ssh → por qué no contesta, en una frase.
SSH_WHY = (
    ("timed out", "no contesta"),
    ("no route to host", "no contesta"),
    ("network is unreachable", "no hay red"),
    ("could not resolve", "no se encuentra ese nombre"),
    ("name or service not known", "no se encuentra ese nombre"),
    ("connection refused", "rechazó la conexión"),
    ("permission denied", "no dejó entrar sin contraseña"),
    ("host key verification failed", "cambió su clave y ssh no confía"),
)


def remote(host: str) -> dict:
    cmd = ["ssh", "-o", "BatchMode=yes", "-o", f"ConnectTimeout={SSH_CONNECT_S}", host, *LSBLK]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=SSH_TOTAL_S, stdin=subprocess.DEVNULL)
    except subprocess.TimeoutExpired:
        return {"ok": False, "error": "no contesta"}
    except OSError as e:
        return {"ok": False, "error": f"ssh no corrió ({e})"}
    if r.returncode == 0:
        return parse(r.stdout)
    err = r.stderr.strip().lower()
    for needle, why in SSH_WHY:
        if needle in err:
            return {"ok": False, "error": why}
    # 255 es ssh; cualquier otro, el lsblk de allá.
    return {"ok": False, "error": "no se pudo conectar" if r.returncode == 255 else "no pudo listar sus discos"}


def emit(payload: dict) -> None:
    sys.stdout.write(line(payload) + "\n")
    sys.stdout.flush()


def uevents():
    """El socket de los eventos de udev (ya con sus reglas aplicadas), o None."""
    try:
        s = socket.socket(socket.AF_NETLINK, socket.SOCK_DGRAM | socket.SOCK_NONBLOCK, 15)  # NETLINK_KOBJECT_UEVENT
        s.bind((0, 2))  # grupo 2: udev; el 1 es el kernel, antes de las reglas
        return s
    except OSError as e:
        print(f"discos.py: sin eventos de udev ({e}); solo montajes", file=sys.stderr)
        return None


def watch() -> None:
    emit(local())
    poller = select.poll()
    nl = uevents()
    if nl is not None:
        poller.register(nl, select.POLLIN)
    # El kernel marca POLLPRI en la tabla de montajes cuando cambia.
    try:
        mounts = open("/proc/self/mounts", encoding="utf-8", errors="replace")
        poller.register(mounts, select.POLLPRI | select.POLLERR)
    except OSError:
        mounts = None
    stdin = sys.stdin.fileno()
    poller.register(stdin, select.POLLIN | select.POLLHUP)

    first = 0.0  # cuándo llegó el primer evento de la tanda (0 = ninguna)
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
                    return  # el shell se fue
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
                    hit = True  # se perdieron eventos (buffer lleno): releer
            else:
                hit = True
            if hit:
                last = time.monotonic()
                first = first or last


def main() -> int:
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "--servidor":
        # Si el shell corta la lectura (la ventana se cerró), el ssh no queda
        # huérfano: la excepción hace que subprocess.run lo mate antes de salir.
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
