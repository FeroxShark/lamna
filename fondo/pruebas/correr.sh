#!/usr/bin/env bash
# Prueba de la ausencia de Ferox en FondoVideo, SIN compositor ni mpvpaper ni la
# sesión real: carga el FondoVideo.qml de verdad en qmltestrunner (offscreen)
# con stubs de Quickshell y un «lanzador falso» que cuenta los mpvpaper que se
# lanzan y se matan (stubs/Quickshell/Fake.qml). No toca nada fuera de /tmp.
# Uso: fondo/pruebas/correr.sh
set -euo pipefail
aqui="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
fondo="$(dirname "$aqui")"
t=/tmp/fondo-prueba
[[ -d "$t" ]] && rm -r "$t"
mkdir -p "$t/qtest/app"
for d in Quickshell qs; do ln -sfn "$aqui/stubs/$d" "$t/qtest/$d"; done
ln -sfn "$fondo/FondoVideo.qml" "$t/qtest/app/FondoVideo.qml"
ln -sfn "$aqui/stubs/Fondo.qml" "$t/qtest/app/Fondo.qml"
ln -sfn "$aqui/tst_ausencia.qml" "$t/qtest/app/tst_ausencia.qml"
cat > "$t/qtest/app/qmldir" <<'Q'
singleton FondoVideo 1.0 FondoVideo.qml
singleton Fondo 1.0 Fondo.qml
Q
cd "$t/qtest/app"
QT_QPA_PLATFORM=offscreen exec /usr/lib/qt6/bin/qmltestrunner -import "$t/qtest" -input tst_ausencia.qml
