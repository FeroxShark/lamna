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

Cada entrada sale además con su grupo, su ícono ya resuelto en disco
("icono", ruta o "") y un Material Symbol de respaldo ("simbolo"). El ícono se busca acá, en otro
proceso: en el hilo de UI cada búsqueda en el tema cuesta milisegundos.

El grupo ("apps" o "sistema"), con esta regla y en este orden:

1. Una unit de APP_UNITS es "apps" siempre, con el nombre y el ícono del
   .desktop que dice la tabla (aunque el .desktop no esté: sale con el
   símbolo de respaldo). Son las apps que se pasaron de hyprland.lua y XDG
   a units de usuario (2026-10-09).
2. Una unit `app-<id>.service` (la convención de uwsm) cuyo <id> es un
   .desktop instalado (sin distinguir mayúsculas) es "apps", con su nombre.
3. Cualquier entrada cuyo nombre (unit o archivo de XDG) o programa
   (ExecStart, el comando de hyprland.lua) coincide con un .desktop visible
   es "apps" (Handy). Los de XDG, solo por el nombre del archivo.
4. El resto es "sistema": el shell, widgets, audio, daemons.

Si una app tiene unit y además arranca desde hyprland.lua o XDG (la mudanza
a medias), sale una sola vez, la unit, con "tambien" diciendo de dónde más
arranca: apagar la unit no la saca de ahí.

Una unit sin archivo (un symlink de .wants roto) no sale: no hay qué
prender. Una con archivo que systemd todavía no cargó (falta un
daemon-reload) sí sale, deshabilitada: `systemctl --user enable` la encuentra
igual por la ruta.

Lo de hyprland.lua incluye los archivos que carga con dofile (Fatal Lyrics
pone su autostart en ~/cartelitos/packaging/hyprland.lua).

Solo lee: habilitar y deshabilitar lo hace Inicio.qml con
`systemctl --user enable|disable`.
"""
import configparser
import glob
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
# Units de apps → el id de su .desktop (regla 1 del grupo). Las que arrancaban
# desde hyprland.lua o XDG y pasaron a units de usuario (2026-10-09): las de
# los dotfiles (app-*.service) y la de cartelitos (Fatal Lyrics).
APP_UNITS = {
    "app-spotify.service": "spotify",
    "app-telegram.service": "org.telegram.desktop",
    "app-vesktop.service": "vesktop",
    "fatal-lyrics.service": "fatal",
}


def user_dir() -> str:
    if len(sys.argv) > 1 and sys.argv[1]:
        return sys.argv[1]
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return os.path.join(base, "systemd", "user")


def unit_dirs() -> list[str]:
    """Donde se buscan units: la de config (la de los .wants) y, sin carpeta
    pasada, ~/.local/share/systemd/user (donde un `make install` deja las
    suyas). Siempre de usuario."""
    if len(sys.argv) > 1 and sys.argv[1]:
        return [sys.argv[1]]
    return [user_dir(), os.path.join(DATA_HOME, "systemd", "user")]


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


DATA_HOME = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
DATA_DIRS = [DATA_HOME] + [d for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if d]
# Lo que va adelante del programa de verdad en un Exec o un ExecStart.
WRAPPERS = {"env", "uwsm", "app", "--", "sh", "bash", "exec", "nice", "sleep", "flatpak", "run"}
INTERPRETERS = {"python", "python3", "node", "qs", "quickshell", "bun", "deno", "perl", "ruby"}


def desktop_apps() -> dict:
    """Las apps instaladas: id (en minúsculas) y programa → entrada."""
    by_id: dict[str, dict] = {}
    by_exec: dict[str, dict] = {}
    for d in DATA_DIRS:
        for path in sorted(glob.glob(os.path.join(d, "applications", "*.desktop"))):
            ident = os.path.basename(path)[:-len(".desktop")].lower()
            if ident in by_id:
                continue
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                cp.read(path, encoding="utf-8")
                e = cp["Desktop Entry"]
            except (configparser.Error, KeyError, UnicodeDecodeError):
                continue
            entry = {
                "nombre": e.get("Name", ident),
                "icono": e.get("Icon", ""),
                "visible": e.get("NoDisplay", "false").lower() != "true" and e.get("Hidden", "false").lower() != "true",
            }
            by_id[ident] = entry
            prog = program(e.get("Exec", ""))
            if prog and entry["visible"]:
                by_exec.setdefault(prog, entry)
    return {"id": by_id, "exec": by_exec}


def program(cmd: str) -> str:
    """El programa que corre un comando, sin ruta ni envoltorios:
    "sh -c 'sleep 6 && /x/fatal restart'" → "fatal"."""
    try:
        words = shlex.split(cmd)
    except ValueError:
        words = cmd.split()
    if len(words) >= 3 and os.path.basename(words[0]) in ("sh", "bash") and words[1] == "-c":
        # El último comando de la cadena.
        inner = re.split(r"&&|;|\|\|", words[2])[-1]
        return program(inner)
    for w in words:
        base = os.path.basename(w)
        if base in WRAPPERS or "=" in w or w.startswith("-") or re.fullmatch(r"[\d.]+", w):
            continue
        return base.lower()
    return ""


def match_app(apps: dict, ids: list[str], progs: list[str]) -> dict | None:
    for i in ids:
        e = apps["id"].get(i.lower())
        if e:
            return e
    for p in progs:
        if p and p not in INTERPRETERS:
            e = apps["exec"].get(p)
            if e:
                return e
    return None


def icon_themes() -> list[str]:
    names = []
    for path, key in ((os.path.expanduser("~/.config/gtk-3.0/settings.ini"), "gtk-icon-theme-name"),
                      (os.path.expanduser("~/.config/kdeglobals"), "Theme")):
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                for line in f:
                    k, _, v = line.strip().partition("=")
                    if k.strip() == key and v.strip():
                        names.append(v.strip())
        except OSError:
            pass
    return names + ["hicolor"]


def icon_index(wanted: set[str]) -> dict[str, str]:
    """Nombre de ícono → archivo: el del tema primero, después hicolor y
    pixmaps; svg o el png más grande."""
    found: dict[str, tuple[int, str]] = {}
    bases = [os.path.expanduser("~/.icons")] + [os.path.join(d, "icons") for d in DATA_DIRS]
    for rank, theme in enumerate(icon_themes()):
        for base in bases:
            root = os.path.join(base, theme)
            if not os.path.isdir(root):
                continue
            for dirpath, _, files in os.walk(root):
                if "/apps" not in dirpath:
                    continue
                for f in files:
                    stem, ext = os.path.splitext(f)
                    if stem not in wanted or ext not in (".svg", ".png"):
                        continue
                    m = re.search(r"/(\d+)x\d+", dirpath)
                    size = 512 if ext == ".svg" else int(m.group(1)) if m else 32
                    score = (len(icon_themes()) - rank) * 10000 + min(size, 512)
                    if stem not in found or found[stem][0] < score:
                        found[stem] = (score, os.path.join(dirpath, f))
    out = {k: v[1] for k, v in found.items()}
    for name in wanted - set(out):
        for ext in (".svg", ".png"):
            for d in DATA_DIRS:
                p = os.path.join(d, "pixmaps", name + ext)
                if os.path.isfile(p):
                    out[name] = p
                    break
            if name in out:
                break
    return out


# Material Symbols de respaldo para lo que no tiene ícono, por palabra
# (en el nombre de la unit, la descripción o el comando). La primera que
# aparece gana.
SYMBOLS = [
    (("shark", "asistente", "assistant"), "smart_toy"),
    (("tts", "stt", "voz", "audio", "mic", "duck", "whisper", "wake"), "graphic_eq"),
    (("polkit",), "admin_panel_settings"),
    (("cliphist", "portapapeles", "clipboard"), "content_paste"),
    (("fondo", "wallpaper"), "wallpaper"),
    (("scroll",), "mouse"),
    (("vaultwarden", "respaldo", "backup"), "shield"),
    (("overlay", "status", "avisos", "aviso", "widgets", "cartelitos"), "widgets"),
    (("lifeos", "actividad"), "monitoring"),
    (("shell",), "dashboard"),
    (("folder", "user-dirs", "carpetas"), "folder"),
    (("snapper", "limine", "snapshot"), "history"),
    (("kdeconnect", "connect"), "devices"),
    (("at-spi", "accessib"), "accessibility_new"),
]


def symbol_for(text: str, app: bool) -> str:
    t = text.lower()
    for words, sym in SYMBOLS:
        if any(w in t for w in words):
            return sym
    return "apps" if app else "settings"


def decorate(entry: dict, app: dict | None, text: str, forced: bool = False):
    """Grupo, ícono (nombre, se resuelve a ruta al final) y símbolo.
    `forced`: es app aunque el .desktop no esté o no se vea (reglas 1 y 2)."""
    is_app = forced or bool(app and app["visible"])
    entry["grupo"] = "apps" if is_app else "sistema"
    entry["icono"] = (app or {}).get("icono", "") or entry.get("icono", "")
    if is_app and app and app["nombre"]:
        entry["app"] = app["nombre"]
    entry["simbolo"] = symbol_for(text, is_app)
    entry["_app"] = app if is_app else None


def units() -> list[dict]:
    d = user_dir()
    found: dict[str, str] = {}
    for ud in unit_dirs():
        try:
            names = sorted(os.listdir(ud))
        except OSError:
            names = []
        for name in names:
            if not name.endswith(".service") or "@" in name:
                continue
            path = os.path.join(ud, name)
            if not os.path.isfile(path):
                continue
            for t in wanted_by(path):
                if t in TARGETS:
                    found.setdefault(name, t)
    # Las que están colgadas de los targets sin declararlo en su archivo.
    for t in TARGETS:
        try:
            wants = os.path.join(d, t + ".wants")
            for name in os.listdir(wants):
                # exists sigue el symlink: uno roto no cuenta.
                if name.endswith(".service") and "@" not in name and os.path.exists(os.path.join(wants, name)):
                    found.setdefault(name, t)
        except OSError:
            pass
    if not found:
        return []
    props = {}
    try:
        res = subprocess.run(
            ["systemctl", "--user", "show", "-p", "Id,Description,UnitFileState,ActiveState,ExecStart", "--", *found],
            capture_output=True, text=True, timeout=10)
        block: dict[str, str] = {}
        for line in res.stdout.split("\n") + [""]:
            if line == "":
                if "Id" in block:
                    props[block["Id"]] = block
                block = {}
                continue
            k, _, v = line.partition("=")
            block.setdefault(k, v)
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
            "_exec": exec_program(p.get("ExecStart", "")),
        })
    # La sesión gráfica primero, después el usuario; adentro, por nombre.
    out.sort(key=lambda u: (TARGETS.index(u["target"]), u["nombre"].lower()))
    return out


def exec_program(prop: str) -> str:
    """El programa de un ExecStart de `systemctl show`
    ("{ path=/usr/bin/handy ; argv[]=/usr/bin/handy ; ... }")."""
    m = re.search(r"argv\[\]=([^;]*)", prop)
    return program(m.group(1)) if m else ""


def lua_strings(text: str) -> dict[str, str]:
    """Las variables locales de texto de un lua (`local X = "..." .. Y`),
    la primera asignación de cada una."""
    env: dict[str, str] = {}
    for m in re.finditer(r"^\s*local\s+(\w+)\s*=\s*(.+?)\s*$", text, re.M):
        if m.group(1) in env:
            continue
        v = lua_eval(m.group(2), env)
        if v is not None:
            env[m.group(1)] = v
    return env


def lua_eval(expr: str, env: dict[str, str]) -> str | None:
    """Una concatenación de textos de lua: "a" .. X .. os.getenv("HOME")."""
    out = ""
    for part in re.split(r"\s*\.\.\s*", expr.strip()):
        s = re.fullmatch(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'', part)
        if s:
            out += (s.group(1) if s.group(1) is not None else s.group(2)).replace('\\"', '"')
            continue
        g = re.fullmatch(r'os\.getenv\(\s*"(\w+)"\s*\)', part)
        if g:
            out += os.environ.get(g.group(1), "")
            continue
        if part in env:
            out += env[part]
            continue
        return None
    return out


def lua_args(text: str, start: int) -> str:
    """Lo que hay entre los paréntesis que abren en `start`, respetando
    comillas y paréntesis anidados."""
    depth, i, quote = 0, start, ""
    while i < len(text):
        c = text[i]
        if quote:
            if c == "\\":
                i += 1
            elif c == quote:
                quote = ""
        elif c in "\"'":
            quote = c
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
            if depth == 0:
                return text[start + 1:i]
        i += 1
    return ""


def hyprland_file(path: str, seen: set[str]) -> list[dict]:
    if path in seen:
        return []
    seen.add(path)
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            text = f.read()
    except OSError:
        return []
    env = lua_strings(text)
    out = []
    for m in re.finditer(r'hl\.on\(\s*"hyprland\.start"\s*,\s*function\s*\(\s*\)(.*?)\n\s*end\)', text, re.S):
        for line in m.group(1).split("\n"):
            line = line.strip()
            if line.startswith("--"):
                continue
            c = re.match(r"hl\.exec_cmd\(", line)
            if not c:
                continue
            args = lua_args(line, c.end() - 1)
            # El primer argumento: hasta la primera coma fuera de comillas.
            first, quote = "", ""
            for ch in args:
                if quote:
                    quote = "" if ch == quote else quote
                elif ch in "\"'":
                    quote = ch
                elif ch == ",":
                    break
                first += ch
            cmd = lua_eval(first, env)
            if cmd:
                out.append(cmd)
    # Lo que carga con dofile(X), si X se puede resolver.
    for m in re.finditer(r"dofile\(\s*([^)]*?)\s*\)", text):
        sub = lua_eval(m.group(1), env)
        if sub:
            out += hyprland_file(sub, seen)
    return out


def hyprland_name(cmd: str) -> str:
    try:
        words = shlex.split(cmd)
    except ValueError:
        words = cmd.split()
    if words[:3] == ["uwsm", "app", "--"]:
        words = words[3:]
    if words[:3] == ["systemctl", "--user", "start"] and len(words) > 3:
        return pretty_unit(words[3])
    if words[:1] == ["wl-paste"] and "cliphist" in words:
        kind = words[words.index("--type") + 1] if "--type" in words[:-1] else ""
        return "Historial del portapapeles" + (f" ({'imágenes' if kind == 'image' else 'texto'})" if kind else "")
    name = program(cmd) or cmd
    return name[:1].upper() + name[1:]


def hyprland() -> list[dict]:
    return [{"nombre": hyprland_name(cmd), "comando": cmd} for cmd in hyprland_file(lua_path(), set())]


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
                "icono": e.get("Icon", ""),
                "_exec": program(e.get("Exec", "")),
            }
    return sorted(seen.values(), key=lambda x: x["nombre"].lower())


def main() -> dict:
    apps = desktop_apps()
    us, hs, xs = units(), hyprland(), xdg()
    for u in us:
        stem = u["unit"].rsplit(".", 1)[0]
        text = " ".join((u["unit"], u["descripcion"]))
        exe = u.pop("_exec")
        # Reglas 1 y 2: la tabla, o app-<id>.service con <id> instalado.
        named = APP_UNITS.get(u["unit"]) or (stem[len("app-"):] if stem.startswith("app-") else "")
        app = apps["id"].get(named.lower()) if named else None
        if u["unit"] in APP_UNITS or app:
            decorate(u, app, text, forced=True)
            if app and app["nombre"]:
                # El nombre de la app; lo de Description queda de detalle.
                if u["detalle"] == "" and u["nombre"] != app["nombre"]:
                    u["detalle"] = u["nombre"]
                u["nombre"] = app["nombre"]
        else:
            decorate(u, match_app(apps, [stem], [exe, stem]), text)
    for h in hs:
        prog = program(h["comando"])
        decorate(h, match_app(apps, [prog], [prog]), " ".join((h["nombre"], h["comando"])))
        if "app" in h:
            h["nombre"] = h["app"]
    for x in xs:
        stem = x["archivo"].rsplit(".", 1)[0]
        # Solo por nombre de archivo: por programa, un aviso de fondo
        # (limine-restore-notify) se confundiría con la app que avisa.
        x.pop("_exec")
        decorate(x, match_app(apps, [stem], []), " ".join((x["archivo"], x["nombre"])))
    # Una app con unit que además arranca desde hyprland.lua o XDG sale una
    # vez, la unit, diciendo de dónde más arranca.
    by_app = {id(u["_app"]): u for u in us if u["_app"]}
    def dedupe(entries: list[dict], where) -> list[dict]:
        kept = []
        for e in entries:
            u = by_app.get(id(e["_app"])) if e["_app"] else None
            if u is None:
                kept.append(e)
            elif where(e) not in u.setdefault("tambien", []):
                u["tambien"].append(where(e))
        return kept
    hs = dedupe(hs, lambda e: "hyprland.lua")
    xs = dedupe(xs, lambda e: f"autostart · {e['archivo']}")
    for e in us + hs + xs:
        e.pop("_app", None)
    # Los íconos, de nombre a archivo (una sola recorrida por el tema).
    every = us + hs + xs
    names = {e["icono"] for e in every if e["icono"] and not e["icono"].startswith("/")}
    paths = icon_index(names)
    for e in every:
        name = e["icono"]
        e["icono"] = name if name.startswith("/") and os.path.isfile(name) else paths.get(name, "")
    return {"units": us, "hyprland": hs, "xdg": xs}


if __name__ == "__main__":
    json.dump(main(), sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")
