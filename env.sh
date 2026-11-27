# Each user's own settings (weather location, server, monitors...) live outside
# the repo, in ~/.config/shell/env (SHELL_ENV_FILE changes it). Example:
# examples/env. Loaded with `source`.
#
# They are VARIABLE=value lines (SHELL_* or SDDM_*, quotes optional): read as
# text, not executed, and what already comes in the environment wins.
load_env() {
    # lang-check: legacy-start
    local env_file="${SHELL_ENV_FILE:-${SHELL_ENTORNO:-}}"
    if [[ -z "$env_file" ]]; then
        local cfg="${XDG_CONFIG_HOME:-$HOME/.config}/shell"
        if [[ -r "$cfg/env" ]]; then
            env_file="$cfg/env"
        else
            env_file="$cfg/entorno"
        fi
    fi
    # lang-check: legacy-end
    local line name value
    [[ -r "$env_file" ]] || return 0
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" =~ ^[[:space:]]*((SHELL|SDDM)_[A-Z0-9_]+)=(.*)$ ]] || continue
        name="${BASH_REMATCH[1]}"
        value="${BASH_REMATCH[3]}"
        value="${value%"${value##*[![:space:]]}"}"
        if [[ "$value" =~ ^\"(.*)\"$ || "$value" =~ ^\'(.*)\'$ ]]; then
            value="${BASH_REMATCH[1]}"
        fi
        [[ -n "${!name:-}" ]] || export "$name=$value"
    done < "$env_file"
}

# Old name, still called by sddm/install.sh.
cargar_entorno() { load_env; } # lang-check: no
