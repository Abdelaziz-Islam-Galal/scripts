#!/usr/bin/env bats
# Tests for aliases.sh: it must work from any clone location, in bash and zsh,
# and must not leave helper names behind in the user's shell.

load test_helper

setup() { common_setup; }
teardown() { common_teardown; }

# Copy aliases.sh into a fresh "clone" whose folder name contains a space.
make_clone() {
    CLONE="$TEST_TMP/my clone"
    mkdir -p "$CLONE/noise" "$CLONE/playsound"
    cp "$REPO_ROOT/aliases.sh" "$CLONE/"
}

# bash_alias FILE NAME - print the real path an alias in bash points to.
bash_alias() {
    bash -c 'source "$1"; eval "printf %s ${BASH_ALIASES[$2]}"' _ "$1" "$2"
}

# zsh_alias FILE NAME - the same, in zsh.
zsh_alias() {
    zsh -c 'source "$1"; eval "printf %s ${aliases[$2]}"' _ "$1" "$2"
}

@test "bash: aliases point at the scripts in this repository" {
    [ "$(bash_alias "$REPO_ROOT/aliases.sh" noise)" = "$REPO_ROOT/noise/noise.sh" ]
    [ "$(bash_alias "$REPO_ROOT/aliases.sh" psound)" = "$REPO_ROOT/playsound/playsound.sh" ]
}

@test "bash: works from any clone location, including paths with spaces" {
    make_clone
    cd /
    [ "$(bash_alias "$CLONE/aliases.sh" noise)" = "$CLONE/noise/noise.sh" ]
    [ "$(bash_alias "$CLONE/aliases.sh" psound)" = "$CLONE/playsound/playsound.sh" ]
}

@test "bash: leaves no helper functions or variables behind" {
    run bash -c 'source "$1"; { declare -F; compgen -v; } | grep -c "^_scripts\|declare -f _scripts" || true' _ "$REPO_ROOT/aliases.sh"
    [ "$output" = 0 ]
}

@test "zsh: aliases point at the scripts in this repository" {
    command -v zsh >/dev/null || skip "zsh is not installed"
    [ "$(zsh_alias "$REPO_ROOT/aliases.sh" noise)" = "$REPO_ROOT/noise/noise.sh" ]
    [ "$(zsh_alias "$REPO_ROOT/aliases.sh" psound)" = "$REPO_ROOT/playsound/playsound.sh" ]
}

@test "zsh: works from any clone location, including paths with spaces" {
    command -v zsh >/dev/null || skip "zsh is not installed"
    make_clone
    cd /
    [ "$(zsh_alias "$CLONE/aliases.sh" noise)" = "$CLONE/noise/noise.sh" ]
}

@test "zsh: leaves no helper functions or variables behind" {
    command -v zsh >/dev/null || skip "zsh is not installed"
    run zsh -c 'source "$1"; print -l ${(k)functions} ${(k)parameters} | grep -c "^_scripts" || true' _ "$REPO_ROOT/aliases.sh"
    [ "$output" = 0 ]
}
