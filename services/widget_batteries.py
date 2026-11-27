#!/usr/bin/env python3
"""What the batteries widget (~/Proyectos/widgets-reactivos) already knows
about the batteries, for services/Batteries: the last reading of each and
how many hours of use are left until the next charge.

It recomputes nothing: it imports `horas_restantes` from widget-info.py (its  lang-check: no
estimate, with the history the widget keeps in
~/.local/state/widgets-reactivos/pilas-hist.json) and reads pilas.json
(last reading). The widget's keys become the shell's `kind`s
(hyperx -> headset, mouse -> mouse).

Prints {"headset": {"level": 12, "ts": epoch, "hours": 0.0}, ...}; without
the widget or on error, {}.
"""
import importlib.util
import json
import sys
from pathlib import Path

WIDGET = Path.home() / "Proyectos/widgets-reactivos"
STATE = Path.home() / ".local/state/widgets-reactivos"
KINDS = {"hyperx": "headset", "mouse": "mouse"}


def main():
    out = {}
    try:
        last = json.loads((STATE / "pilas.json").read_text())
    except Exception:
        last = {}
    hours = {}
    try:
        sys.path.insert(0, str(WIDGET))
        spec = importlib.util.spec_from_file_location("widget_info", WIDGET / "widget-info.py")
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        m._cargar_hist()  # lang-check: no
        for key in KINDS:
            r = m.horas_restantes(key)  # lang-check: no
            if r:
                hours[key] = r[1]
    except Exception:
        pass
    for key, kind in KINDS.items():
        entry = {}
        if key in last and last[key] and last[key][0] is not None:
            entry["level"], entry["ts"] = last[key][0], last[key][1]
        if key in hours:
            entry["hours"] = hours[key]
        if entry:
            out[kind] = entry
    print(json.dumps(out))


if __name__ == "__main__":
    main()
