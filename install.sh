#!/usr/bin/env bash

set -euo pipefail

root=$(cd -- "$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")" && pwd -P)
source "$root/lib/common.sh"

commands=(gb gbc gbd gbh gbl gbp gbr gbs gbt gbtt gp)
bin_dir="$HOME/.local/bin"
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}"
shell_type=all
uninstall=false

usage() {
    msg 'Usage: ./install.sh [--bin-dir DIR] [--shell all|bash|zsh|fish|none] [--uninstall]\n' \
        'Использование: ./install.sh [--bin-dir DIR] [--shell all|bash|zsh|fish|none] [--uninstall]\n'
}

while (( $# )); do
    case "$1" in
        --bin-dir|--shell)
            if (( $# < 2 )); then usage >&2; exit 2; fi
            if [[ "$1" == --bin-dir ]]; then bin_dir=$2; else shell_type=$2; fi
            shift 2
            ;;
        --uninstall) uninstall=true; shift ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done

case "$shell_type" in all|bash|zsh|fish|none) ;; *) usage >&2; exit 2 ;; esac
if [[ -z "$bin_dir" ]]; then usage >&2; exit 2; fi
bin_dir=$(realpath -m -- "$bin_dir")
config_dir=$(realpath -m -- "$config_dir")

declare -a sources=() targets=()

add_link() {
    sources+=("$1")
    targets+=("$2")
}

for cmd in "${commands[@]}"; do
    add_link "$root/bin/$cmd" "$bin_dir/$cmd"
done

if [[ "$shell_type" == all || "$shell_type" == bash ]]; then
    add_link "$root/shell/bash/gbtt.bash" "$config_dir/gbtt/gbtt.bash"
fi
if [[ "$shell_type" == all || "$shell_type" == zsh ]]; then
    add_link "$root/shell/zsh/gbtt.zsh" "$config_dir/gbtt/gbtt.zsh"
fi
if [[ "$shell_type" == all || "$shell_type" == fish ]]; then
    for cmd in gp gbt gbtt; do
        add_link "$root/shell/fish/functions/$cmd.fish" "$config_dir/fish/functions/$cmd.fish"
    done
fi

# Never clobber an existing file or someone else's symlink. Check all paths
# before creating any symlinks.
if [[ "$uninstall" == false ]]; then
    conflicts=0
    for i in "${!targets[@]}"; do
        target=${targets[i]}
        src=${sources[i]}

        if [[ ! -f "$src" ]]; then
            msg 'Missing source: %s\n' 'Отсутствует файл: %s\n' "$src" >&2
            conflicts=$((conflicts + 1))
        elif [[ -L "$target" && "$(readlink -- "$target")" == "$src" ]]; then
            continue
        elif [[ -e "$target" || -L "$target" ]]; then
            msg 'Already exists (not overwritten): %s\n' 'Уже существует (не перезаписываем): %s\n' "$target" >&2
            conflicts=$((conflicts + 1))
        fi
    done

    if (( conflicts )); then
        msg 'Installation cancelled. Resolve the conflicts first.\n' 'Установка отменена. Сначала устраните конфликты.\n' >&2
        exit 1
    fi
fi

for i in "${!targets[@]}"; do
    target=${targets[i]}
    src=${sources[i]}

    if [[ -L "$target" && "$(readlink -- "$target")" == "$src" ]]; then
        if [[ "$uninstall" == true ]]; then
            rm -- "$target"
            msg 'Removed link: %s\n' 'Удалена ссылка: %s\n' "$target"
        fi
    elif [[ "$uninstall" == false ]]; then
        mkdir -p -- "$(dirname -- "$target")"
        ln -sT -- "$src" "$target"
        printf '%s -> %s\n' "$target" "$src"
    fi
done

if [[ "$uninstall" == true ]]; then
    msg 'GBTT links removed. User configuration was left intact.\n' 'Ссылки GBTT удалены. Настройки пользователя сохранены.\n'
    exit 0
fi

msg '\nGBTT installed. Add %s to PATH if needed.\n' '\nGBTT установлен. При необходимости добавьте %s в PATH.\n' "$bin_dir"
if [[ "$shell_type" == all || "$shell_type" == bash ]]; then
    msg 'Bash: add to ~/.bashrc: source "%s/gbtt/gbtt.bash"\n' 'Bash: добавьте в ~/.bashrc: source "%s/gbtt/gbtt.bash"\n' "$config_dir"
fi
if [[ "$shell_type" == all || "$shell_type" == zsh ]]; then
    msg 'Zsh: add to ~/.zshrc: source "%s/gbtt/gbtt.zsh"\n' 'Zsh: добавьте в ~/.zshrc: source "%s/gbtt/gbtt.zsh"\n' "$config_dir"
fi
if [[ "$shell_type" == all || "$shell_type" == fish ]]; then
    msg 'Fish: functions are autoloaded.\n' 'Fish: функции загружаются автоматически.\n'
fi
msg 'Update: git pull --ff-only in %s; rerun the installer for new links.\n' 'Обновление: git pull --ff-only в %s; для новых ссылок повторите установку.\n' "$root"
