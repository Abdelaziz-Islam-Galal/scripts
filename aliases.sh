# shellcheck shell=bash
# aliases.sh - shortcuts for the scripts in this repository.
#
# Source this file from ~/.bashrc or ~/.zshrc (do not execute it):
#
#     source /path/to/scripts/aliases.sh
#
# It works from wherever the repository is cloned, and it only defines
# aliases: it does not change your PATH. Comment out or rename any line
# below if an alias clashes with a command you already use.

# Work out which directory this file is in (bash and zsh set it differently).
if [ -n "${BASH_VERSION:-}" ]; then
    _scripts_file="${BASH_SOURCE[0]}"
elif [ -n "${ZSH_VERSION:-}" ]; then
    # shellcheck disable=SC2296  # zsh-only syntax, never reached by bash
    _scripts_file="${(%):-%x}"
else
    echo "aliases.sh: only bash and zsh are supported." >&2
    return 1 2>/dev/null
fi
_scripts_dir="$(cd -- "$(dirname -- "$_scripts_file")" >/dev/null 2>&1 && pwd -P)"

# _scripts_alias NAME PATH_INSIDE_REPO
_scripts_alias() {
    # The path is expanded when the alias is defined, which is what we want.
    # %q quotes it, so folders with spaces in their names still work.
    # shellcheck disable=SC2139
    alias "$1=$(printf '%q' "$_scripts_dir/$2")"
}

_scripts_alias psound playsound/playsound.sh
_scripts_alias noise noise/noise.sh

# Leave nothing behind in your shell except the aliases themselves.
unset -f _scripts_alias
unset _scripts_file _scripts_dir
