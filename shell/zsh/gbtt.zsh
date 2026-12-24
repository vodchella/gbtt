# Source this file in Zsh to enable directory-changing commands.
_gbtt_jump() {
    emulate -L zsh
    local cmd=$1 selected_path
    shift
    if (( $# == 1 )) && [[ "$1" == -h || "$1" == --help ]]; then
        command "$cmd" "$@"
        return $?
    fi
    local -a paths
    paths=()
    while IFS= read -r -d '' selected_path; do
        paths+=("$selected_path")
    done < <(command "$cmd" --print0 "$@")

    if (( ${#paths[@]} == 1 )); then
        cd -- "${paths[1]}"
    else
        return 1
    fi
}

gp() { _gbtt_jump gp "$@"; }
gbt() { _gbtt_jump gbt "$@"; }

gbtt() {
    emulate -L zsh
    if (( $# )); then
        command gbtt "$@"
        return $?
    fi

    local field
    local -a response
    response=()
    while IFS= read -r -d '' field; do
        response+=("$field")
    done < <(command gbtt --dispatch)
    if (( ${#response[@]} < 2 )); then
        return 1
    fi

    local action=${response[1]} selected=${response[2]}
    local -a args
    args=("${response[@]:2}")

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
