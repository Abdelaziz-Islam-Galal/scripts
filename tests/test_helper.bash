# Shared helpers for the bats tests (loaded with `load test_helper`).

# shellcheck disable=SC2034  # NOISE and PLAYSOUND are used by the .bats files
REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
NOISE="$REPO_ROOT/noise/noise.sh"
PLAYSOUND="$REPO_ROOT/playsound/playsound.sh"

# Give every test its own HOME and a bin/ directory for stub commands, so a
# test can never touch the real home directory or depend on installed tools.
common_setup() {
    TEST_TMP="$(mktemp -d)"
    export HOME="$TEST_TMP/home"
    mkdir -p "$HOME" "$TEST_TMP/bin"
    unset XDG_STATE_HOME NOISE_STATE_DIR PLAYSOUND_STATE_DIR
    export PATH="$TEST_TMP/bin:$PATH"
}

common_teardown() {
    cd / || return 1   # a test may have cd'd into the directory we delete
    rm -rf "$TEST_TMP"
}

# make_stub NAME BODY - create an executable stub command on the test PATH.
make_stub() {
    printf '#!/usr/bin/env bash\n%s\n' "$2" > "$TEST_TMP/bin/$1"
    chmod +x "$TEST_TMP/bin/$1"
}
