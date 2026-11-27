#!/usr/bin/env python3
"""What starts with the session, as JSON, for Settings (services/Autostart.qml).

    python3 services/autostart.py [units.d] [hyprland.lua]

Three lists:

- units: the user units in ~/.config/systemd/user (or the folder passed)
  that install into graphical-session.target (what uwsm starts with the
  session) or into default.target (what starts with the user), whether
  enabled or not. User only: no system units. A single
  `systemctl --user show` gives the state.
- hyprland: what hl.on("hyprland.start") runs in hyprland.lua (read
  only: the Hyprland config is not touched from the shell).
- xdg: the XDG autostart entries (~/.config/autostart and
  /etc/xdg/autostart), which systemd turns into app-*@autostart.service.
  Read only.

Each entry also comes with its group, its icon already resolved on disk
("icon", path or "") and a fallback Material Symbol ("symbol"). The icon is
looked up here, in another process: on the UI thread each theme lookup
costs milliseconds.

The group ("apps" or "system"), by this rule and in this order:

1. A unit in APP_UNITS is always "apps", with the name and icon of the
   .desktop the table says (even if the .desktop is missing: it comes with
   the fallback symbol). These are the apps moved from hyprland.lua and XDG
   to user units (2026-10-09).
2. An `app-<id>.service` unit (the uwsm convention) whose <id> is an
   installed .desktop (case insensitive) is "apps", with its name.
3. Any entry whose name (unit or XDG file) or program (ExecStart, the
   hyprland.lua command) matches a visible .desktop is "apps" (Handy). XDG
   ones, by file name only.
4. The rest is "system": the shell, widgets, audio, daemons.

If an app has a unit and also starts from hyprland.lua or XDG (a half-done
move), it appears only once, as the unit, with "also" saying where else it
starts: turning the unit off does not remove it from there.

A unit without a file (a broken .wants symlink) does not appear: there is
nothing to turn on. One with a file that systemd has not loaded yet (a
daemon-reload is missing) does appear, disabled: `systemctl --user enable`
finds it by path anyway.

The hyprland.lua part includes the files it loads with dofile (Fatal Lyrics
puts its autostart in ~/cartelitos/packaging/hyprland.lua).

Read only: enabling and disabling is done by Autostart.qml with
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
# The shell cannot be turned off from the shell: without it there is no way
# to turn it back on from here.
PROTECTED = {"shell.service"}
# App units → the id of their .desktop (rule 1 of the group). The ones that
# started from hyprland.lua or XDG and became user units (2026-10-09): the
# dotfiles ones (app-*.service) and the cartelitos one (Fatal Lyrics).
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
    """Where units are searched: the config folder (the one with the .wants)
    and, without a folder passed, ~/.local/share/systemd/user (where a
    `make install` leaves its own). Always user ones.
    """
    if len(sys.argv) > 1 and sys.argv[1]:
        return [sys.argv[1]]
    return [user_dir(), os.path.join(DATA_HOME, "systemd", "user")]


def lua_path() -> str:
    if len(sys.argv) > 2 and sys.argv[2]:
        return sys.argv[2]
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return os.path.join(base, "hypr", "hyprland.lua")


def wanted_by(path: str) -> list[str]:
    """The WantedBy= targets of the [Install] section."""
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
    """Short name and detail: what comes before " — " or the final parenthesis."""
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
# What goes before the real program in an Exec or ExecStart.
WRAPPERS = {"env", "uwsm", "app", "--", "sh", "bash", "exec", "nice", "sleep", "flatpak", "run"}
INTERPRETERS = {"python", "python3", "node", "qs", "quickshell", "bun", "deno", "perl", "ruby"}


def desktop_apps() -> dict:
    """The installed apps: id (lowercase) and program → entry."""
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
                "name": e.get("Name", ident),
                "icon": e.get("Icon", ""),
                "visible": e.get("NoDisplay", "false").lower() != "true" and e.get("Hidden", "false").lower() != "true",
            }
            by_id[ident] = entry
            prog = program(e.get("Exec", ""))
            if prog and entry["visible"]:
                by_exec.setdefault(prog, entry)
    return {"id": by_id, "exec": by_exec}


def program(cmd: str) -> str:
    """The program a command runs, without path or wrappers:
    "sh -c 'sleep 6 && /x/fatal restart'" → "fatal".
    """
    try:
        words = shlex.split(cmd)
    except ValueError:
        words = cmd.split()
    if len(words) >= 3 and os.path.basename(words[0]) in ("sh", "bash") and words[1] == "-c":
        # The last command of the chain.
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
    """Icon name → file: the theme's first, then hicolor and pixmaps; svg or the
    largest png.
    """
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


# Fallback Material Symbols for what has no icon, by word (in the unit name,
# the description or the command). The first one that appears wins.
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
    """Group, icon (name, resolved to a path at the end) and symbol.
    `forced`: it is an app even if the .desktop is missing or hidden (rules 1
    and 2).
    """
    is_app = forced or bool(app and app["visible"])
    entry["group"] = "apps" if is_app else "system"
    entry["icon"] = (app or {}).get("icon", "") or entry.get("icon", "")
    if is_app and app and app["name"]:
        entry["app"] = app["name"]
    entry["symbol"] = symbol_for(text, is_app)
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
    # The ones hanging from the targets without declaring it in their file.
    for t in TARGETS:
        try:
            wants = os.path.join(d, t + ".wants")
            for name in os.listdir(wants):
                # exists follows the symlink: a broken one does not count.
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
            "name": name,
            "detail": detail,
            "description": desc,
            "target": target,
            "state": state,
            "enabled": state in ("enabled", "enabled-runtime", "linked", "linked-runtime", "alias"),
            "active": p.get("ActiveState", "") in ("active", "activating", "reloading"),
            "protected": unit in PROTECTED,
            "_exec": exec_program(p.get("ExecStart", "")),
        })
    # The graphical session first, then the user; within each, by name.
    out.sort(key=lambda u: (TARGETS.index(u["target"]), u["name"].lower()))
    return out


def exec_program(prop: str) -> str:
    """The program of a `systemctl show` ExecStart
    ("{ path=/usr/bin/handy ; argv[]=/usr/bin/handy ; ... }").
    """
    m = re.search(r"argv\[\]=([^;]*)", prop)
    return program(m.group(1)) if m else ""


def lua_strings(text: str) -> dict[str, str]:
    """The local string variables of a lua file (`local X = "..." .. Y`), the
    first assignment of each.
    """
    env: dict[str, str] = {}
    for m in re.finditer(r"^\s*local\s+(\w+)\s*=\s*(.+?)\s*$", text, re.M):
        if m.group(1) in env:
            continue
        v = lua_eval(m.group(2), env)
        if v is not None:
            env[m.group(1)] = v
    return env


def lua_eval(expr: str, env: dict[str, str]) -> str | None:
    """A lua string concatenation: "a" .. X .. os.getenv("HOME")."""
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
    """What is between the parentheses opening at `start`, respecting quotes and
    nested parentheses.
    """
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
            # The first argument: up to the first comma outside quotes.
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
    # What it loads with dofile(X), if X can be resolved.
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
        # Fixed English texts: settings/StartupSection.qml translates them.
        return "Clipboard history" + (f" ({'images' if kind == 'image' else 'text'})" if kind else "")
    name = program(cmd) or cmd
    return name[:1].upper() + name[1:]


def hyprland() -> list[dict]:
    return [{"name": hyprland_name(cmd), "command": cmd} for cmd in hyprland_file(lua_path(), set())]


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
            # The user's one overrides the system one with the same name.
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
                "file": name,
                "name": e.get("Name", name.rsplit(".", 1)[0]),
                "detail": e.get("Comment", ""),
                "starts": runs,
                "user": d == dirs[0],
                "icon": e.get("Icon", ""),
                "_exec": program(e.get("Exec", "")),
            }
    return sorted(seen.values(), key=lambda x: x["name"].lower())


def main() -> dict:
    apps = desktop_apps()
    us, hs, xs = units(), hyprland(), xdg()
    for u in us:
        stem = u["unit"].rsplit(".", 1)[0]
        text = " ".join((u["unit"], u["description"]))
        exe = u.pop("_exec")
        # Rules 1 and 2: the table, or app-<id>.service with <id> installed.
        named = APP_UNITS.get(u["unit"]) or (stem[len("app-"):] if stem.startswith("app-") else "")
        app = apps["id"].get(named.lower()) if named else None
        if u["unit"] in APP_UNITS or app:
            decorate(u, app, text, forced=True)
            if app and app["name"]:
                # The app's name; the Description one stays as detail.
                if u["detail"] == "" and u["name"] != app["name"]:
                    u["detail"] = u["name"]
                u["name"] = app["name"]
        else:
            decorate(u, match_app(apps, [stem], [exe, stem]), text)
    for h in hs:
        prog = program(h["command"])
        decorate(h, match_app(apps, [prog], [prog]), " ".join((h["name"], h["command"])))
        if "app" in h:
            h["name"] = h["app"]
    for x in xs:
        stem = x["file"].rsplit(".", 1)[0]
        # By file name only: by program, a background notifier
        # (limine-restore-notify) would be mistaken for the app that notifies.
        x.pop("_exec")
        decorate(x, match_app(apps, [stem], []), " ".join((x["file"], x["name"])))
    # An app with a unit that also starts from hyprland.lua or XDG appears
    # once, the unit, saying where else it starts.
    by_app = {id(u["_app"]): u for u in us if u["_app"]}
    def dedupe(entries: list[dict], where) -> list[dict]:
        kept = []
        for e in entries:
            u = by_app.get(id(e["_app"])) if e["_app"] else None
            if u is None:
                kept.append(e)
            elif where(e) not in u.setdefault("also", []):
                u["also"].append(where(e))
        return kept
    hs = dedupe(hs, lambda e: "hyprland.lua")
    xs = dedupe(xs, lambda e: f"autostart · {e['file']}")
    for e in us + hs + xs:
        e.pop("_app", None)
    # The icons, from name to file (a single walk through the theme).
    every = us + hs + xs
    names = {e["icon"] for e in every if e["icon"] and not e["icon"].startswith("/")}
    paths = icon_index(names)
    for e in every:
        name = e["icon"]
        e["icon"] = name if name.startswith("/") and os.path.isfile(name) else paths.get(name, "")
    return {"units": us, "hyprland": hs, "xdg": xs}


if __name__ == "__main__":
    json.dump(main(), sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")
