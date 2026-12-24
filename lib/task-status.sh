# Shared task status helpers. Status is stored in the branch's local Git config.
TASK_STATUS_DEFAULT=in-progress
TASK_STATUS_OPTIONS=(in-progress testing)

declare -A task_statuses=()

task_status_valid() {
    local option
    for option in "${TASK_STATUS_OPTIONS[@]}"; do
        if [[ "$1" == "$option" ]]; then
            return 0
        fi
    done

    return 1
}

task_status_add() {
    local branch=$1 value=$2 previous

    # A missing status does not conflict with an explicit status elsewhere.
    if [[ -z "$value" ]]; then
        return 0
    fi

    previous=${task_statuses[$branch]-}

    if ! task_status_valid "$value" ||
        [[ -n "$previous" && "$previous" != "$value" ]]; then
        task_statuses["$branch"]=conflict
    else
        task_statuses["$branch"]=$value
    fi
}

task_status_get() {
    printf '%s\n' "${task_statuses[$1]:-$TASK_STATUS_DEFAULT}"
}

task_status_label() {
    local label color

    case "$1" in
        in-progress) label=DEV; color=36 ;;
        testing)     label=TEST; color=33 ;;
        conflict)    label='!'; color=31 ;;
        '')          label=''; color=0 ;;
        *)           label=${1^^}; color=37 ;;
    esac

    if [[ "${2:-false}" == true && -n "$label" ]]; then
        printf '\033[%sm[%-4s]\033[0m' "$color" "$label"
    elif [[ -n "$label" ]]; then
        printf '[%-4s]' "$label"
    else
        printf '%6s' ''
    fi
}

# All working trees under the configured projects directory, plus the current repository if outside it.
task_repo_paths() {
    local root="$GBTT_PROJECTS_DIR" gitdir repo

    if [[ -d "$root" ]]; then
        while IFS= read -r -d '' gitdir; do
            printf '%s\0' "${gitdir%/.git}"
        done < <(find "$root" -name .git -prune -print0 | LC_ALL=C sort -z)
    fi

    if repo=$(git rev-parse --show-toplevel 2>/dev/null); then
        printf '%s\0' "$repo"
    fi
}

# Only existing local branches count; linked worktrees share one config.
task_matching_repos() {
    local branch=$1 repo common
    local -A seen=()

    while IFS= read -r -d '' repo; do
        if ! git -C "$repo" show-ref --verify --quiet "refs/heads/$branch"; then
            continue
        fi

        if ! common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir); then
            continue
        fi

        if [[ -z "${seen[$common]+x}" ]]; then
            seen["$common"]=1
            printf '%s\0' "$repo"
        fi
    done < <(task_repo_paths)
}

task_repo_status() {
    git -C "$1" config --local --get "branch.$2.taskstatus" 2>/dev/null || true
}

# Collect only explicitly stored statuses, one config read per repository.
# Used by gbl so a branch without a local value can still show its task status.
task_status_collect_all() {
    local repo common entry key branch value
    local -A seen=() repo_statuses=()

    task_statuses=()

    while IFS= read -r -d '' repo; do
        if ! common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
            continue
        fi
        if [[ -n "${seen[$common]+x}" ]]; then
            continue
        fi

        seen["$common"]=1
        repo_statuses=()

        while IFS= read -r -d '' entry; do
            [[ "$entry" == *$'\n'* ]] || continue
            key=${entry%%$'\n'*}
            branch=${key#branch.}
            branch=${branch%.taskstatus}
            value=${entry#*$'\n'}

            if [[ -n "$branch" ]]; then
                repo_statuses["$branch"]=$value
            fi
        done < <(git -C "$repo" config --local --null --get-regexp '^branch\..*\.taskstatus$')

        for branch in "${!repo_statuses[@]}"; do
            if git -C "$repo" show-ref --verify --quiet "refs/heads/$branch"; then
                task_status_add "$branch" "${repo_statuses[$branch]}"
            fi
        done
    done < <(task_repo_paths)
}
