#!/usr/bin/env python3
"""Searches the disk for the icons Qt did not find (services/Applications.qml).

    icons.py <name> [<name> ...]

For each icon name (the `Icon=` of a .desktop, without path) it looks for
its file in the icon theme, in the themes it inherits from, in hicolor and
in pixmaps. One line of JSON on stdout: `{"name": "/path/to/file"}`, only
with those found.

Why it exists: the shell lives for days and Qt does not look at the disk
again. With an `icon-theme.cache` in the theme folder (Steam generates it
in ~/.local/share/icons/hicolor) Qt trusts the cache it read at startup, and
also remembers every "does not exist": an icon installed after the shell
started does not appear until it restarts. This script looks at the real
disk, in another process (walking a theme takes tens of milliseconds).

The theme is QS_ICON_THEME's (run.sh) or, if absent, GTK's.

"""
import json
import os
import re
import sys

EXTS = (".svg", ".png")
HOME = os.path.expanduser("~")
DATA_HOME = os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share")
DATA_DIRS = [DATA_HOME] + [
    d for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if d
]
BASES = [os.path.join(HOME, ".icons")] + [os.path.join(d, "icons") for d in DATA_DIRS]


def gtk_theme() -> str:
    config = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
    try:
        with open(os.path.join(config, "gtk-3.0/settings.ini"), encoding="utf-8", errors="replace") as f:
            for line in f:
                k, _, v = line.strip().partition("=")
                if k.strip() == "gtk-icon-theme-name" and v.strip():
                    return v.strip()
    except OSError:
        pass
    return ""


def inherits(theme: str) -> list[str]:
    """The themes in `Inherits=` of `theme`'s index.theme."""
    for base in BASES:
        try:
            with open(os.path.join(base, theme, "index.theme"), encoding="utf-8", errors="replace") as f:
                for line in f:
                    k, _, v = line.strip().partition("=")
                    if k.strip() == "Inherits":
                        return [t.strip() for t in v.split(",") if t.strip()]
        except OSError:
            continue
        return []
    return []


def themes() -> list[str]:
    """The theme, what it inherits (in order) and hicolor at the end."""
    order: list[str] = []
    queue = [os.environ.get("QS_ICON_THEME") or gtk_theme() or "hicolor"]
    while queue:
        t = queue.pop(0)
        if t and t not in order:
            order.append(t)
            queue += inherits(t)
    if "hicolor" in order:
        order.remove("hicolor")
    return order + ["hicolor"]


def find_icons(names: set[str]) -> dict[str, str]:
    """Name -> file: the theme that comes first wins; within a theme, the svg or
    the largest png.
    """
    hits: dict[str, tuple[int, str]] = {}
    order = themes()
    for rank, theme in enumerate(order):
        for base in BASES:
            root = os.path.join(base, theme)
            for folder, _, files in os.walk(root):
                for file_name in files:
                    name, ext = os.path.splitext(file_name)
                    if name not in names or ext not in EXTS:
                        continue
                    m = re.search(r"/(\d+)(?:x\d+)?(?:@\d+x?)?(?:/|$)", folder[len(root):] + "/")
                    side = 512 if ext == ".svg" else int(m.group(1)) if m else 32
                    score = (len(order) - rank) * 10000 + min(side, 512)
                    if name not in hits or hits[name][0] < score:
                        hits[name] = (score, os.path.join(folder, file_name))
    result = {k: v[1] for k, v in hits.items()}
    for name in names - set(result):
        for d in DATA_DIRS:
            for ext in EXTS:
                path = os.path.join(d, "pixmaps", name + ext)
                if name not in result and os.path.isfile(path):
                    result[name] = path
    return result


if __name__ == "__main__":
    print(json.dumps(find_icons({n for n in sys.argv[1:] if n and "/" not in n})))
