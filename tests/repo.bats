#!/usr/bin/env bats
# Repository conventions. These turn the checklist in CONTRIBUTING.md into
# tests, so a new script cannot be added half-finished.

load test_helper

# Every top-level folder that contains a .sh file is a "script folder".
script_dirs() {
    local f
    for f in "$REPO_ROOT"/*/*.sh; do
        [ -e "$f" ] && basename "$(dirname "$f")"
    done | sort -u
}

@test "there is at least one script folder" {
    [ -n "$(script_dirs)" ]
}

@test "each script folder has <name>/<name>.sh, executable, with a bash shebang" {
    local d
    for d in $(script_dirs); do
        local f="$REPO_ROOT/$d/$d.sh"
        [ -f "$f" ] || { echo "missing $d/$d.sh" >&2; return 1; }
        [ -x "$f" ] || { echo "$d/$d.sh is not executable (chmod +x)" >&2; return 1; }
        [ "$(head -1 "$f")" = "#!/usr/bin/env bash" ] || { echo "$d/$d.sh needs '#!/usr/bin/env bash'" >&2; return 1; }
    done
}

@test "each script folder has a README.md" {
    local d
    for d in $(script_dirs); do
        [ -f "$REPO_ROOT/$d/README.md" ] || { echo "missing $d/README.md" >&2; return 1; }
    done
}

@test "each script has an alias in aliases.sh" {
    local d
    for d in $(script_dirs); do
        grep -q "^_scripts_alias [a-z0-9_-]* $d/$d.sh\$" "$REPO_ROOT/aliases.sh" \
            || { echo "aliases.sh has no '_scripts_alias NAME $d/$d.sh' line" >&2; return 1; }
    done
}

@test "each script is listed in README.md and CURRENT_SCRIPTS.md" {
    local d f
    for d in $(script_dirs); do
        for f in README.md CURRENT_SCRIPTS.md; do
            grep -q "(\./$d/README.md)" "$REPO_ROOT/$f" \
                || { echo "$f does not link ./$d/README.md" >&2; return 1; }
        done
    done
}

@test "each script has a test file in tests/" {
    local d
    for d in $(script_dirs); do
        [ -f "$REPO_ROOT/tests/$d.bats" ] || { echo "missing tests/$d.bats" >&2; return 1; }
    done
}

@test "scripts do not hardcode ~/scripts or write state into the repository" {
    ! grep -nE '\$HOME/scripts|~/scripts' "$REPO_ROOT"/aliases.sh "$REPO_ROOT"/*/*.sh
}
