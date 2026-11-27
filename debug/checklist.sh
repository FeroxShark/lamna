#!/usr/bin/env bash
# Definition of Done checklist (SMOOTHNESS §11) against the shell that is
# already running. Called with `./run.sh checklist`.
#
# 1. Asks the shell for the checklist over IPC (spam tests, dropped frames,
#    slow operations; see debug/Checklist.qml) and waits for the report.
# 2. Looks in the .qml files for loose animation, color, radius and spacing
#    numbers outside motion/ and theme/ (§12).
# 3. Counts the WARN and ERROR lines in this instance's log.
set -uo pipefail

repo="$(dirname "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")")"
run="$repo/run.sh"

if ! started="$("$run" ipc call debug checklist 2>&1)"; then
    echo "No shell is running from $repo (./run.sh)." >&2
    echo "$started" >&2
    exit 1
fi
echo "$started"

# The checklist takes a few seconds for each thing it tests.
for _ in $(seq 120); do
    sleep 0.5
    report="$("$run" ipc call debug report)"
    [[ "$report" != "running" ]] && break
done
echo
echo "$report"

echo
echo "Loose numbers outside motion/ and theme/ (must be empty):"
loose="$(cd "$repo" && grep -rnE \
    -e '#[0-9a-fA-F]{3,8}\b' \
    -e '\b(duration|radius|spacing|padding|[a-z]*[mM]argins?(\.[a-z]+)?)\s*:\s*[1-9]' \
    -e '\b(SpringAnimation|Behavior on)\b' \
    --include='*.qml' . | grep -vE '^\./(motion|theme)/')"
if [[ -z "$loose" ]]; then
    echo "  none"
else
    echo "$loose" | sed 's/^/  /'
fi

echo
echo "WARN and ERROR in this instance's log (includes the 'slow:' ones forced with debug slow):"
problems="$(qs log -p "$repo" --no-color 2>/dev/null | grep -E '^\s*(WARN|ERROR)')"
if [[ -z "$problems" ]]; then
    echo "  none"
else
    echo "$problems" | tail -n 20 | sed 's/^/  /'
fi
