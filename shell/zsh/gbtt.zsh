# Source this file in Zsh to enable directory-changing commands.
_gbtt_jump() {
    emulate -L zsh
    local cmd=$1 result
    shift
    if (( $# == 1 )) && [[ "$1" == -h || "$1" == --help ]]; then
        command "$cmd" "$@"
        return $?
    fi
    # Zsh process substitution can run fzf in a background process group.
    # Command substitution keeps the interactive picker in the foreground.
    # Zsh preserves NUL bytes, so the protocol also works with newline paths.
    result=$(command "$cmd" --print0 "$@") || return $?
    [[ "$result" == *$'\0' ]] || return 1
    local -a paths
    paths=("${(@0)${result%$'\0'}}")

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

    local result
    result=$(command gbtt --dispatch) || return $?
    [[ "$result" == *$'\0' ]] || return 1
    local -a response
    response=("${(@0)${result%$'\0'}}")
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
