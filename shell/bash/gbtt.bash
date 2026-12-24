# Source this file in Bash to enable directory-changing commands.
_gbtt_jump() {
    local cmd=$1
    shift
    if (( $# == 1 )) && [[ "$1" == -h || "$1" == --help ]]; then
        command "$cmd" "$@"
        return $?
    fi
    local -a paths=()
    mapfile -d '' -t paths < <(command "$cmd" --print0 "$@")

    if (( ${#paths[@]} == 1 )); then
        cd -- "${paths[0]}"
    else
        return 1
    fi
}

gp() { _gbtt_jump gp "$@"; }
gbt() { _gbtt_jump gbt "$@"; }

gbtt() {
    if (( $# )); then
        command gbtt "$@"
        return $?
    fi

    local -a response=()
    mapfile -d '' -t response < <(command gbtt --dispatch)
    if (( ${#response[@]} < 2 )); then
        return 1
    fi

    local action=${response[0]} selected=${response[1]}
    local -a args=("${response[@]:2}")

    case "$action" in
        help) command gbtt --help "$selected" ;;
        run)
            case "$selected" in
                gp) gp "${args[@]}" ;;
                gbt) gbt "${args[@]}" ;;
                *) command "$selected" "${args[@]}" ;;
            esac
            ;;
        *) return 1 ;;
    esac
}
