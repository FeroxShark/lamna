#!/usr/bin/env python3
"""La ficha del equipo, en JSON, para la sección "Sistema" de la Configuración
(services/System.qml), como el "Acerca de" de Windows.

    python3 services/system.py

Solo lee: /proc, /sys, /etc/os-release, `df`, `lsblk`, `hyprctl` y
`nvidia-smi --query-gpu` (una consulta; no carga nada en la GPU). Lo que no
se puede leer sale vacío, nunca rompe el resto.
"""
import json
import os
import platform
import re
import shutil
import socket
import sys
import subprocess


def run(cmd: list[str], timeout: float = 5) -> str:
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def read(path: str) -> str:
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read().strip()
    except OSError:
        return ""


def host_info() -> dict:
    vendor = read("/sys/class/dmi/id/board_vendor") or read("/sys/class/dmi/id/sys_vendor")
    board = read("/sys/class/dmi/id/board_name") or read("/sys/class/dmi/id/product_name")
    return {
        "name": socket.gethostname(),
        "user": os.environ.get("USER", ""),
        "board": " ".join(x for x in (vendor, board) if x and x.lower() not in ("default string", "to be filled by o.e.m.")),
    }


def cpu() -> dict:
    info = read("/proc/cpuinfo")
    model = ""
    m = re.search(r"^model name\s*:\s*(.+)$", info, re.M)
    if m:
        model = re.sub(r"\s+\d+-Core Processor$", "", m.group(1)).strip()
    threads = len(re.findall(r"^processor\s*:", info, re.M))
    cores = len(set(re.findall(r"^core id\s*:\s*(\d+)", info, re.M))) or threads
    mhz = read("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq")
    return {
        "model": model,
        "cores": cores,
        "threads": threads,
        "ghz": round(int(mhz) / 1e6, 1) if mhz.isdigit() else 0,
    }


def gpu() -> list[dict]:
    out = []
    if shutil.which("nvidia-smi"):
        for line in run(["nvidia-smi", "--query-gpu=name,driver_version,memory.total",
                         "--format=csv,noheader,nounits"]).splitlines():
            parts = [p.strip() for p in line.split(",")]
            if len(parts) == 3:
                out.append({
                    "model": parts[0].replace("NVIDIA ", ""),
                    "brand": "NVIDIA",
                    "driver": parts[1],
                    "vram": int(parts[2]) * 1024 * 1024 if parts[2].isdigit() else 0,
                })
    return out


def memory_info() -> dict:
    mem = {}
    for line in read("/proc/meminfo").splitlines():
        k, _, v = line.partition(":")
        num = v.strip().split(" ")[0]
        if num.isdigit():
            mem[k] = int(num) * 1024
    total = mem.get("MemTotal", 0)
    return {"total": total, "used": total - mem.get("MemAvailable", total)}


def disk_list() -> list[dict]:
    # Modelo y tipo del disco de cada partición.
    models = {}
    try:
        tree = json.loads(run(["lsblk", "-J", "-o", "NAME,MODEL,TYPE,ROTA,TRAN"]) or "{}")
        for disk in tree.get("blockdevices", []):
            kind = "NVMe" if disk.get("tran") == "nvme" else ("HDD" if disk.get("rota") else "SSD")
            for part in disk.get("children", []) or []:
                models["/dev/" + part["name"]] = ((disk.get("model") or "").strip(), kind)
    except (ValueError, KeyError, TypeError):
        pass
    seen = {}
    lines = run(["df", "-B1", "--output=source,fstype,size,used,target",
                 "-x", "tmpfs", "-x", "devtmpfs", "-x", "efivarfs", "-x", "overlay", "-x", "squashfs"]).splitlines()[1:]
    for line in lines:
        parts = line.split(None, 4)
        if len(parts) < 5 or not parts[0].startswith("/dev/"):
            continue
        src, fs, size, used, target = parts
        if target.startswith(("/boot", "/efi")):
            continue
        # Un btrfs con subvolúmenes sale una vez por punto de montaje: el
        # más corto (/ antes que /home).
        if src in seen and len(seen[src]["mount"]) <= len(target):
            continue
        model, kind = models.get(src, ("", ""))
        seen[src] = {
            "mount": target,
            "system": fs,
            "total": int(size),
            "used": int(used),
            "model": model,
            "type": kind,
        }
    return sorted(seen.values(), key=lambda d: (d["mount"] != "/", d["mount"]))


# Marcas como las dice el EDID → como se las conoce.
MAKES = {"GIGA-BYTE": "Gigabyte", "PHILIPS": "Philips", "SAMSUNG": "Samsung", "LG": "LG",
         "DELL": "Dell", "ASUSTEK": "ASUS", "AOC": "AOC", "BENQ": "BenQ", "ACER": "Acer"}


def make_name(make: str) -> str:
    first = make.split(" ")[0].rstrip(",") if make else ""
    return MAKES.get(first.upper(), first)


def monitor_list() -> list[dict]:
    try:
        mons = json.loads(run(["hyprctl", "monitors", "-j"]) or "[]")
    except ValueError:
        mons = []
    out = []
    for m in sorted(mons, key=lambda m: m.get("x", 0)):
        out.append({
            "output": m.get("name", ""),
            "brand": make_name(m.get("make", "")),
            "model": m.get("model", ""),
            "width": m.get("width", 0),
            "height": m.get("height", 0),
            "hz": round(m.get("refreshRate", 0)),
            "vertical": m.get("transform", 0) in (1, 3, 5, 7),
            "vrr": bool(m.get("vrr", False)),
        })
    return out


def software() -> dict:
    os_name = ""
    for line in read("/etc/os-release").splitlines():
        if line.startswith("PRETTY_NAME="):
            os_name = line.split("=", 1)[1].strip('"')
    hypr = ""
    try:
        hypr = json.loads(run(["hyprctl", "version", "-j"]) or "{}").get("version", "")
    except ValueError:
        pass
    qs = ""
    m = re.search(r"Quickshell\s+([\d.]+)", run(["qs", "--version"]))
    if m:
        qs = m.group(1)
    up = read("/proc/uptime").split(" ")[0]
    return {
        "os": os_name,
        "kernel": platform.release(),
        "hyprland": hypr,
        "quickshell": qs,
        "uptime": int(float(up)) if up else 0,
    }


if __name__ == "__main__":
    data = {
        "host": host_info(),
        "cpu": cpu(),
        "gpu": gpu(),
        "memory": memory_info(),
        "disks": disk_list(),
        "monitors": monitor_list(),
        "software": software(),
    }
    json.dump(data, sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")
