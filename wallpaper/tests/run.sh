#!/usr/bin/env bash
# Test of Ferox's absence in WallpaperVideo, WITHOUT compositor, mpvpaper or the
# real session: loads the real WallpaperVideo.qml in qmltestrunner (offscreen)
# with Quickshell stubs and a "fake launcher" that counts the mpvpapers launched
# and killed (stubs/Quickshell/Fake.qml). Touches nothing outside /tmp.
# Usage: wallpaper/tests/run.sh
set -euo pipefail
here="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
wallpaper="$(dirname "$here")"
t=/tmp/wallpaper-test
[[ -d "$t" ]] && rm -r "$t"
mkdir -p "$t/qtest/app"
for d in Quickshell qs; do ln -sfn "$here/stubs/$d" "$t/qtest/$d"; done
ln -sfn "$wallpaper/WallpaperVideo.qml" "$t/qtest/app/WallpaperVideo.qml"
ln -sfn "$here/stubs/Wallpaper.qml" "$t/qtest/app/Wallpaper.qml"
ln -sfn "$here/tst_absence.qml" "$t/qtest/app/tst_absence.qml"
cat > "$t/qtest/app/qmldir" <<'Q'
singleton WallpaperVideo 1.0 WallpaperVideo.qml
singleton Wallpaper 1.0 Wallpaper.qml
Q
cd "$t/qtest/app"
QT_QPA_PLATFORM=offscreen exec /usr/lib/qt6/bin/qmltestrunner -import "$t/qtest" -input tst_absence.qml
