#!/usr/bin/env python3
"""Generates launcher/emojis.tsv (emoji, name, words) for services/Search.

Usage: emojis-generate.py DATA_DIR OUTPUT [FONT]
DATA_DIR holds emoji-test.txt (unicode.org/Public/emoji/latest) and es.json /
es-derived.json (cldr-json: cldr-annotations-full and -derived-full, "es").
No skin tones. Only the emoji versions the color font has complete (by default
Noto Color Emoji), so no empty boxes show up: run it again when
noto-fonts-emoji is updated. Cap: Emoji 16.0 (2026-11-10: with Noto 20260924
and Qt 6.12, the ones from 17 on, like meteor, showed as a box even though the
font has them in the cmap).
"""
import json
import re
import sys
from collections import defaultdict

from fontTools.ttLib import TTFont

src, out = sys.argv[1], sys.argv[2]
font = sys.argv[3] if len(sys.argv) > 3 else "/usr/share/fonts/noto/NotoColorEmoji.ttf"
cmap = TTFont(font, lazy=True).getBestCmap()
ann = json.load(open(f"{src}/es.json"))["annotations"]["annotations"]
der = json.load(open(f"{src}/es-derived.json"))["annotationsDerived"]["annotations"]
skin = re.compile("[\U0001F3FB-\U0001F3FF]")
ignore = {0x200D, 0xFE0F, 0x20E3}


def look(e):
    for k in (e, e.replace("️", "")):
        if k in ann:
            return ann[k]
        if k in der:
            return der[k]
    return None


entries = []
versions = defaultdict(lambda: [0, 0])
for line in open(f"{src}/emoji-test.txt", encoding="utf-8"):
    if line.startswith("#") or "; fully-qualified" not in line:
        continue
    e, ver = line.split("#", 1)[1].split()[:2]
    v = float(ver[1:])
    has = all(ord(c) in cmap for c in e if ord(c) not in ignore)
    if len([c for c in e if ord(c) not in ignore]) == 1:
        versions[v][0] += 1
        versions[v][1] += has
    if skin.search(e):
        continue
    entries.append((e, v, has))

# Highest version the font has complete (single-code ones),
# capped below.
CAP = 16.0
ok = 0.0
for v in sorted(versions):
    if v > CAP:
        break
    total, present = versions[v]
    if present < total:
        break
    ok = v

rows = []
for e, v, has in entries:
    if v > ok or not has:
        continue
    a = look(e)
    if not a:
        continue
    name = (a.get("tts") or a.get("default"))[0]
    words = [w for w in a.get("default", []) if w != name]
    rows.append(f"{e}\t{name}\t{' · '.join(words)}")
open(out, "w", encoding="utf-8").write("\n".join(rows) + "\n")
print(f"{len(rows)} emojis, hasta la versión {ok}")
