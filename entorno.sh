# Lo de cada usuario (ubicación del clima, servidor, monitores...) vive fuera
# del repo, en ~/.config/shell/entorno (SHELL_ENTORNO lo cambia). Ejemplo:
# ejemplos/entorno. Se carga con `source`.
#
# Son líneas VARIABLE=valor (SHELL_* o SDDM_*, comillas opcionales): se leen
# como texto, no se ejecutan, y lo que ya viene en el entorno gana.
cargar_entorno() {
    # lang-check: legacy-start
    local archivo="${SHELL_ENV_FILE:-${SHELL_ENTORNO:-}}"
    if [[ -z "$archivo" ]]; then
        local cfg="${XDG_CONFIG_HOME:-$HOME/.config}/shell"
        if [[ -r "$cfg/env" ]]; then
            archivo="$cfg/env"
        else
            archivo="$cfg/entorno"
        fi
    fi
    # lang-check: legacy-end
    local linea nombre valor
    [[ -r "$archivo" ]] || return 0
    while IFS= read -r linea || [[ -n "$linea" ]]; do
        [[ "$linea" =~ ^[[:space:]]*((SHELL|SDDM)_[A-Z0-9_]+)=(.*)$ ]] || continue
        nombre="${BASH_REMATCH[1]}"
        valor="${BASH_REMATCH[3]}"
        valor="${valor%"${valor##*[![:space:]]}"}"
        if [[ "$valor" =~ ^\"(.*)\"$ || "$valor" =~ ^\'(.*)\'$ ]]; then
            valor="${BASH_REMATCH[1]}"
        fi
        [[ -n "${!nombre:-}" ]] || export "$nombre=$valor"
    done < "$archivo"
}
