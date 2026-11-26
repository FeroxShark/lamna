#!/usr/bin/env python3
"""Los archivos abiertos hace poco (recently-used.xbel), para el launcher.

Uso: recientes.py [XBEL]  ->  una línea JSON con [{path, name, dir, mime}],
del más nuevo al más viejo, solo los que todavía existen, hasta 80. Corre
en otro proceso (services/Buscador): el hilo de UI no lee ni parsea el XML.
"""
import json
import os
import sys
import urllib.parse
import xml.etree.ElementTree as ET

xbel = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.local/share/recently-used.xbel")
out = []
try:
    root = ET.parse(xbel).getroot()
    items = []
    for b in root.iter("bookmark"):
        href = b.get("href", "")
        if not href.startswith("file://"):
            continue
        path = urllib.parse.unquote(href[7:])
        mime = ""
        for m in b.iter("{http://www.freedesktop.org/standards/shared-mime-info}mime-type"):
            mime = m.get("type", "")
        items.append((b.get("visited") or b.get("modified") or "", path, mime))
    items.sort(reverse=True)
    seen = set()
    for _, path, mime in items:
        if path in seen or not os.path.isfile(path):
            continue
        seen.add(path)
        out.append({"path": path, "name": os.path.basename(path), "dir": os.path.dirname(path).replace(os.path.expanduser("~"), "~", 1), "mime": mime})
        if len(out) >= 80:
            break
except Exception as e:  # noqa: BLE001
    print(f"recientes.py: {e}", file=sys.stderr)
print(json.dumps(out, ensure_ascii=False))
