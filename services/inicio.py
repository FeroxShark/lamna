#!/usr/bin/env python3
"""Lo que arranca con la sesión, en JSON, para la Configuración (services/Inicio.qml).

    python3 services/inicio.py [unidades.d] [hyprland.lua]

Tres listas:

- units: las units de usuario de ~/.config/systemd/user (o la carpeta que se
  pase) que se instalan en graphical-session.target (lo que arranca uwsm con
  la sesión) o en default.target (lo que arranca con el usuario), estén
  habilitadas o no. Solo de usuario: nada de units de sistema. El estado lo
  da un solo `systemctl --user show`.
- hyprland: lo que corre hl.on("hyprland.start") en hyprland.lua (solo
  lectura: la config de Hyprland no se toca desde el shell).
- xdg: las entradas de autostart de XDG (~/.config/autostart y
  /etc/xdg/autostart), que systemd convierte en app-*@autostart.service. Solo
  lectura.

Solo lee: habilitar y deshabilitar lo hace Inicio.qml con
`systemctl --user enable|disable`.
"""
import configparser
import json
import os
import re
import shlex
import subprocess
import sys

TARGETS = ("graphical-session.target", "default.target")
# El shell no se puede apagar desde el shell: sin él no hay cómo volver a
# prenderlo desde acá.
PROTECTED = {"shell.service"}


def user_dir() -> str:
    if len(sys.argv) > 1 and sys.argv[1]:
        return sys.argv[1]
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return os.path.join(base, "systemd", "user")


def lua_path() -> str:
    if len(sys.argv) > 2 and sys.argv[2]:
        return sys.argv[2]
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return os.path.join(base, "hypr", "hyprland.lua")


def wanted_by(path: str) -> list[str]:
    """Los targets de WantedBy= de la sección [Install]."""
    out: list[str] = []
    section = ""
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for raw in f:
                line = raw.strip()
                if line.startswith("[") and line.endswith("]"):
                    section = line[1:-1]
                elif section == "Install" and line.startswith("WantedBy="):
                    out += line.split("=", 1)[1].split()
    except OSError:
        pass
    return out


def split_description(desc: str) -> tuple[str, str]:
    """Nombre corto y detalle: lo de antes de " — " o del paréntesis final."""
    if " — " in desc:
        head, tail = desc.split(" — ", 1)
        return head.strip(), tail.strip()
    m = re.match(r"^(.*?)\s*\((.*)\)\s*$", desc)
    if m and m.group(1):
        return m.group(1).strip(), m.group(2).strip()
    return desc.strip(), ""


def pretty_unit(unit: str) -> str:
    name = unit.rsplit(".", 1)[0].replace("-", " ").replace("_", " ")
    return name[:1].upper() + name[1:]


def units() -> list[dict]:
    d = user_dir()
    found: dict[str, str] = {}
    try:
        names = sorted(os.listdir(d))
    except OSError:
        names = []
    for name in names:
        if not name.endswith(".service") or "@" in name:
            continue
        path = os.path.join(d, name)
        if not os.path.isfile(path):
            continue
        for t in wanted_by(path):
            if t in TARGETS:
                found.setdefault(name, t)
    # Las que están colgadas de los targets sin declararlo en su archivo.
    for t in TARGETS:
        try:
            for name in os.listdir(os.path.join(d, t + ".wants")):
                if name.endswith(".service") and "@" not in name:
                    found.setdefault(name, t)
        except OSError:
            pass
    if not found:
        return []
    props = {}
    try:
        res = subprocess.run(
            ["systemctl", "--user", "show", "-p", "Id,Description,UnitFileState,ActiveState", "--", *found],
            capture_output=True, text=True, timeout=10)
        block: dict[str, str] = {}
        for line in res.stdout.split("\n") + [""]:
            if line == "":
                if "Id" in block:
                    props[block["Id"]] = block
                block = {}
                continue
            k, _, v = line.partition("=")
            block[k] = v
    except (OSError, subprocess.SubprocessError):
        pass
    out = []
    for unit, target in found.items():
        p = props.get(unit, {})
        desc = p.get("Description", "") or unit
        name, detail = split_description(desc) if desc != unit else (pretty_unit(unit), "")
        state = p.get("UnitFileState", "")
        out.append({
            "unit": unit,
            "nombre": name,
            "detalle": detail,
            "descripcion": desc,
            "target": target,
            "estado": state,
            "habilitada": state in ("enabled", "enabled-runtime", "linked", "linked-runtime", "alias"),
            "activa": p.get("ActiveState", "") in ("active", "activating", "reloading"),
            "protegida": unit in PROTECTED,
        })
    # La sesión gráfica primero, después el usuario; adentro, por nombre.
    out.sort(key=lambda u: (TARGETS.index(u["target"]), u["nombre"].lower()))
    return out


def hyprland() -> list[dict]:
    try:
        with open(lua_path(), encoding="utf-8", errors="replace") as f:
            text = f.read()
    except OSError:
        return []
    m = re.search(r'hl\.on\(\s*"hyprland\.start"\s*,\s*function\s*\(\s*\)(.*?)\nend\)', text, re.S)
    if not m:
        return []
    out = []
    for line in m.group(1).split("\n"):
        line = line.strip()
        if line.startswith("--"):
            continue
        c = re.match(r'hl\.exec_cmd\(\s*"((?:[^"\\]|\\.)*)"', line)
        if not c:
            continue
        cmd = c.group(1).replace('\\"', '"')
        try:
            words = shlex.split(cmd)
        except ValueError:
            words = cmd.split()
        if words[:3] == ["uwsm", "app", "--"]:
            words = words[3:]
        if words[:3] == ["systemctl", "--user", "start"] and len(words) > 3:
            name = pretty_unit(words[3])
        elif words[:1] == ["wl-paste"] and "cliphist" in words:
            kind = words[words.index("--type") + 1] if "--type" in words[:-1] else ""
            name = "Historial del portapapeles" + (f" ({'imágenes' if kind == 'image' else 'texto'})" if kind else "")
        else:
            name = os.path.basename(words[0]) if words else cmd
            name = name[:1].upper() + name[1:]
        out.append({"nombre": name, "comando": cmd})
    return out


def xdg() -> list[dict]:
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    dirs = [os.path.join(base, "autostart")] + [
        os.path.join(d, "autostart")
        for d in (os.environ.get("XDG_CONFIG_DIRS") or "/etc/xdg").split(":") if d]
    seen: dict[str, dict] = {}
    for d in dirs:
        try:
            names = sorted(os.listdir(d))
        except OSError:
            continue
        for name in names:
            # La del usuario pisa a la del sistema con el mismo nombre.
            if not name.endswith(".desktop") or name in seen:
                continue
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                cp.read(os.path.join(d, name), encoding="utf-8")
                e = cp["Desktop Entry"]
            except (configparser.Error, KeyError, UnicodeDecodeError):
                continue
            hidden = e.get("Hidden", "false").lower() == "true"
            only = [x for x in e.get("OnlyShowIn", "").split(";") if x]
            not_in = [x for x in e.get("NotShowIn", "").split(";") if x]
            desktop = os.environ.get("XDG_CURRENT_DESKTOP", "Hyprland").split(":")
            runs = not hidden and (not only or any(x in only for x in desktop)) and not any(x in not_in for x in desktop)
            seen[name] = {
                "archivo": name,
                "nombre": e.get("Name", name.rsplit(".", 1)[0]),
                "detalle": e.get("Comment", ""),
                "arranca": runs,
                "usuario": d == dirs[0],
            }
    return sorted(seen.values(), key=lambda x: x["nombre"].lower())


if __name__ == "__main__":
    json.dump({"units": units(), "hyprland": hyprland(), "xdg": xdg()}, sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")
