#!/usr/bin/env bash
# Input test for the viewer WITHOUT a compositor or the real session: loads
# Scene.qml in an offscreen QQuickWindow with qmltestrunner and sends it real
# keys, wheel and clicks (keyClick, mouseWheel, mouseClick). Quickshell does not
# exist outside `qs`, so tests/stubs/Quickshell imitates it in plain QML.
# Usage: viewer/tests/run.sh   (leaves a screenshot in /tmp/viewer-test/capture.png)
set -euo pipefail
aqui="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
visor="$(dirname "$aqui")"
raiz="$(dirname "$visor")"
t=/tmp/visor-prueba
mkdir -p "$t/fotos" "$t/qtest/qs" "$t/qtest/app"
python3 - "$t/fotos" <<'PY'
import os, struct, sys, time, zlib
def png(path, rgb, w=640, h=400):
    raw = b"".join(b"\0" + bytes(rgb) * w for _ in range(h))
    def ch(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + ch(b"IDAT", zlib.compress(raw)) + ch(b"IEND", b""))
t = time.time()
for i, (n, c) in enumerate([("1-planes-y-precios.png", (200, 40, 40)), ("2-basica.png", (40, 200, 40)), ("3-otra.png", (40, 40, 200)), ("4-ultima.png", (200, 200, 40))]):
    png(os.path.join(sys.argv[1], n), c)
    os.utime(os.path.join(sys.argv[1], n), (t - 100 + i * 10, t - 100 + i * 10))
PY
for d in theme motion ui debug glass i18n; do ln -sfn "$raiz/$d" "$t/qtest/qs/$d"; done
for f in "$visor"/*.qml; do [[ "$(basename "$f")" == shell.qml || "$(basename "$f")" == ViewerWindow.qml ]] || ln -sfn "$f" "$t/qtest/app/$(basename "$f")"; done
ln -sfn "$aqui/stubs/Quickshell" "$t/qtest/Quickshell"
ln -sfn "$visor/shaders" "$t/qtest/app/shaders"
ln -sfn "$aqui/stubs/services" "$t/qtest/qs/services"
ln -sfn "$aqui/tst_scene.qml" "$t/qtest/app/tst_scene.qml"
echo "singleton Viewer 1.0 Viewer.qml" > "$t/qtest/app/qmldir"
cd "$t/qtest/app"
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -import "$t/qtest" -input tst_scene.qml
