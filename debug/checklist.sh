#!/usr/bin/env bash
# Checklist de la Definition of Done (SMOOTHNESS §11) contra el shell que ya
# está corriendo. Se llama con `./run.sh checklist`.
#
# 1. Pide al shell el checklist por IPC (spam tests, frames perdidos,
#    operaciones lentas; ver debug/Checklist.qml) y espera el informe.
# 2. Busca en los .qml números sueltos de animación, color, radio y espaciado
#    fuera de motion/ y theme/ (§12).
# 3. Cuenta los WARN y ERROR del log de esta instancia.
set -uo pipefail

repo="$(dirname "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")")"
run="$repo/run.sh"

if ! started="$("$run" ipc call debug checklist 2>&1)"; then
    echo "No hay un shell corriendo desde $repo (./run.sh)." >&2
    echo "$started" >&2
    exit 1
fi
echo "$started"

# El checklist tarda unos segundos por cada cosa que prueba.
for _ in $(seq 120); do
    sleep 0.5
    report="$("$run" ipc call debug informe)"
    [[ "$report" != "en curso" ]] && break
done
echo
echo "$report"

echo
echo "Números sueltos fuera de motion/ y theme/ (tiene que estar vacío):"
loose="$(cd "$repo" && grep -rnE \
    -e '#[0-9a-fA-F]{3,8}\b' \
    -e '\b(duration|radius|spacing|padding|[a-z]*[mM]argins?(\.[a-z]+)?)\s*:\s*[1-9]' \
    -e '\b(SpringAnimation|Behavior on)\b' \
    --include='*.qml' . | grep -vE '^\./(motion|theme)/')"
if [[ -z "$loose" ]]; then
    echo "  ninguno"
else
    echo "$loose" | sed 's/^/  /'
fi

echo
echo "WARN y ERROR en el log de esta instancia (incluye los 'lento:' forzados con debug lento):"
problems="$(qs log -p "$repo" --no-color 2>/dev/null | grep -E '^\s*(WARN|ERROR)')"
if [[ -z "$problems" ]]; then
    echo "  ninguno"
else
    echo "$problems" | tail -n 20 | sed 's/^/  /'
fi
