# Configuration shared by all commands. This is sourced, not executed.
GBTT_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
_gbtt_env_lang=${GBTT_LANG-}
_gbtt_env_projects=${GBTT_PROJECTS_DIR-}
GBTT_CONFIG_FILE=${GBTT_CONFIG_FILE:-"${XDG_CONFIG_HOME:-$HOME/.config}/gbtt/config"}
GBTT_LANG=en
GBTT_PROJECTS_DIR="$HOME/projects"
GBTT_PROTECTED_BRANCHES=(main master tst dev HEAD)

if [[ -f "$GBTT_CONFIG_FILE" ]]; then
    # User-owned, trusted Bash settings file.
    source "$GBTT_CONFIG_FILE"
fi

GBTT_LANG=${_gbtt_env_lang:-$GBTT_LANG}
GBTT_PROJECTS_DIR=${_gbtt_env_projects:-$GBTT_PROJECTS_DIR}
unset _gbtt_env_lang _gbtt_env_projects

case "$GBTT_LANG" in
    en|ru) ;;
    *)
        printf 'GBTT_LANG must be en or ru / GBTT_LANG должен быть en или ru\n' >&2
        exit 2
        ;;
esac

# Normalize the path, including symlinks, even before the directory exists.
if [[ "$GBTT_PROJECTS_DIR" != /* ]]; then
    printf 'GBTT_PROJECTS_DIR must be an absolute path / нужен абсолютный путь\n' >&2
    exit 2
fi
GBTT_PROJECTS_DIR=$(realpath -m -- "$GBTT_PROJECTS_DIR")
export GBTT_LANG GBTT_PROJECTS_DIR GBTT_CONFIG_FILE

text() {
    if [[ "$GBTT_LANG" == ru ]]; then
        printf '%s' "$2"
    else
        printf '%s' "$1"
    fi
}

# The two format strings are constants provided by the caller, not user input.
msg() {
    local en=$1 ru=$2
    shift 2
    if [[ "$GBTT_LANG" == ru ]]; then
        printf "$ru" "$@"
    else
        printf "$en" "$@"
    fi
}

task_is_protected() {
    local item
    case "$1" in
        ''|main|master|HEAD) return 0 ;;
    esac

    for item in "${GBTT_PROTECTED_BRANCHES[@]}"; do
        if [[ "$1" == "$item" ]]; then
            return 0
        fi
    done
    return 1
}

gbtt_help() {
    local cmd=$1
    case "$cmd" in
        gb|gbc|gbd|gbh|gbl|gbp|gbr|gbs|gbt|gp|gbtt) ;;
        *)
            msg 'Unknown command: %s\n' 'Неизвестная команда: %s\n' "$cmd" >&2
            return 2
            ;;
    esac

    cat -- "$GBTT_ROOT/help/$GBTT_LANG/$cmd.txt"
}

gbtt_help_if_requested() {
    local cmd=$1
    shift
    if (( $# == 1 )) && [[ "$1" == -h || "$1" == --help ]]; then
        gbtt_help "$cmd"
        exit $?
    fi
    return 0
}
