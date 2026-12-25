# GBTT — Git Branch Task Tracker

GBTT turns local Git branches into lightweight, cross-repository tasks.
A task ID is a branch name. The branch description is its title, and the
local Git configuration stores its status. No database or task files are
needed. Git hosting is unchanged by local status operations.

## Requirements

Linux, Bash 4.4+, Git (2.40+; worktree porcelain and switch support),
fzf, GNU coreutils, findutils, grep and sed. Python 3 is required for the
commit-msg hook. Fish and Zsh are optional.
The CLI is Bash; shell adapters are required for changing the caller's
working directory from gp, gbt or gbtt.

## Install with symbolic links

Clone this repository wherever you want to keep it, then:

```sh
cd gbtt
./install.sh
```

The installer links commands into `~/.local/bin` and links shell adapters
under `${XDG_CONFIG_HOME:-~/.config}`. It does not overwrite existing files
or edit shell startup files. Ensure `~/.local/bin` is on PATH.

- Fish: functions are autoloaded.
- Bash: add `source "${XDG_CONFIG_HOME:-$HOME/.config}/gbtt/gbtt.bash"`
  to `~/.bashrc`.
- Zsh: add `source "${XDG_CONFIG_HOME:-$HOME/.config}/gbtt/gbtt.zsh"`
  to `~/.zshrc`.

Use `./install.sh --shell fish` to install only the Fish adapter, or choose
`bash`, `zsh`, `all` (default) or `none`. For custom command installation
paths use `--bin-dir /absolute/path`.

Update by running `git pull --ff-only` in your GBTT checkout. Existing links
immediately see the new files; rerun the same installer when new commands or
adapters are added. Keep the checkout in place. Uninstall with
`./install.sh --uninstall` (and the same custom options, if used).
Only links owned by this checkout are removed; configuration is retained.

## Configuration

Optional:

```sh
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/gbtt"
cp config.example "${XDG_CONFIG_HOME:-$HOME/.config}/gbtt/config"
```

The configuration is a trusted, user-owned Bash settings file. Defaults:

```bash
GBTT_LANG=en
GBTT_PROJECTS_DIR="$HOME/projects"
GBTT_PROTECTED_BRANCHES=(main master tst dev HEAD)
```

Set `GBTT_LANG=ru` for Russian. Both Russian and English interface strings
and help are supported. Git's own output follows the system/Git locale.
Status identifiers and command names do not change with the language.
Set `GBTT_PROJECTS_DIR` to an absolute directory containing your repositories.
Environment variables `GBTT_LANG` and `GBTT_PROJECTS_DIR` override the config;
`GBTT_CONFIG_FILE` can select a different file. main, master and HEAD are
always protected; the configurable list can protect additional branches.

## Commands

| Command | Purpose |
| --- | --- |
| `gbtt` | Context-aware fzf command launcher, inline help and parameter prompt |
| `gp` | Jump to a project |
| `gb` | Switch local branches |
| `gbc <branch>` | Create a branch from the updated remote default, inherit task metadata and push |
| `gbd [branch]` | Copy or edit branch description |
| `gbh` | Install or remove the GBTT commit-msg hook across repositories |
| `gbl` | List local branches with descriptions and task statuses |
| `gbp [branch]` | Find projects containing a local branch |
| `gbt [--status <status>]` | Find a task and jump to a matching project |
| `gbs [branch] [status]` | Change a task's status across projects |
| `gbs --show [branch]` | Show the task status and local values |
| `gbr [branch]` | Remove local branches and remote-tracking refs after confirmation |

In the launcher, **Enter** runs a command, **Ctrl+E** asks for arguments,
**Alt+H** prints full help and **Esc** cancels. Required arguments are
requested automatically. Argument input is split on spaces without evaluating
shell expressions. Each command supports `--help`; alternatively
`gbtt --help <command>` works from anywhere.

A local branch without a stored status defaults to `in-progress` (DEV).
`testing` (TEST) means a task is being tested. Missing values do not
override an explicit status in another matching project; different explicit
statuses are displayed as a conflict (!). Resolve conflicts using `gbs`.
Statuses live in `branch.<name>.taskstatus`, and descriptions in
`branch.<name>.description`, in local Git config. They are not pushed to
the hosting server alongside commits.

`gbc` creates and publishes branches. `gbr` uses Git's forced local deletion
(`-D`) and removes cached `origin/<branch>` refs (`-rd`), but never pushes a
remote deletion. Unpushed history can become unreachable when a branch is
deleted; review the confirmation. A remote-tracking ref can reappear after
fetch if the server still has that branch. Projects with unsafe checkouts
are skipped. `gbr` can be run with an explicit branch even when only
remote-tracking refs remain.

## Git commit-msg hook

Run `gbh` from anywhere, or launch it through `gbtt`. The picker lists
repositories under the configured projects directory, including nested
repositories. Enter toggles the selected hook; the list refreshes after
each action. Esc exits.

The GBTT hook is installed as a symbolic link to `hooks/commit-msg`.
It inserts or normalizes a Jira task ID and rejects empty commit messages.
Its messages follow the configured language. A marker
`# GBTT-MANAGED: commit-msg` identifies our hook even if its contents change.
A pre-existing foreign hook is renamed to `commit-msg.gbtt-backup` in the
hook directory, preserving file permissions and symlinks. Removing the
GBTT hook restores that exact backup. An existing backup is never
overwritten; conflicting operations are refused.

Legacy symlinks to `dotfiles-nix/configs/git/hooks/commit-msg` are recognized
as old GBTT hooks (even if the target no longer exists). Select once to
remove the old link, then again to install the new one. Other unmarked copies
are treated as foreign hooks and backed up. Nonstandard or shared
`core.hooksPath` directories outside a repository's own default hooks
directory are displayed read-only; linked worktrees share the same hook.
The previous hook is backed up, not chained or executed while GBTT is active.

Keep the GBTT checkout at its original path while hooks are installed.
For immutable Nix installations, remove installed hooks before replacing
or garbage-collecting the package, then reinstall from the new package.

## Nix / Home Manager

Build the independent immutable package:

```sh
nix-build -E 'with import <nixpkgs> {}; callPackage ./default.nix {}'
```

Alternatively import `home-manager.nix` in your Home Manager configuration.
It supports immutable package mode (default) and live symlink mode:

```nix
{
  imports = [ /absolute/path/to/gbtt/home-manager.nix ];

  programs.gbtt = {
    enable = true;
    sourceDir = "/absolute/path/to/gbtt";  # live out-of-store symlinks
    shells = [ "fish" ];                  # or bash, zsh
    # language = "ru";                    # optional override
    # projectsDir = "/home/me/projects";  # optional override
  };
}
```

Omit `sourceDir` for the immutable package. In live mode, the checkout must
remain available; the module installs the CLI dependencies and git pull updates
the symlink targets in place. Source the linked Bash/Zsh adapters from your
startup files if applicable. Do not combine the standalone installer and
Home Manager ownership of the same paths.

## Tests

Run `python3 tests/test_gbtt.py`. Tests use disposable Git repositories,
a local bare origin, symlink installations and an fzf substitute. Bash and
Zsh adapters are exercised when available; Fish tests are skipped when Fish
is not installed. No test accesses an external Git server.
