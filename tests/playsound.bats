#!/usr/bin/env bats
# Tests for playsound/playsound.sh. mpv is replaced by a stub that records how
# it was called, so no audio is played. The Lua position-tracking script that
# runs inside mpv is not covered here.

load test_helper

setup() {
    common_setup
    MUSIC="$TEST_TMP/music"
    mkdir -p "$MUSIC/sub"
    touch "$MUSIC"/{1.mp3,2.mp3,10.mp3,Track.FLAC,notes.txt} "$MUSIC"/sub/{a.ogg,b.opus}
    STATE="$HOME/.local/state/playsound"

    # The stub prints the PS_* settings the script exports (as "ENV ..."),
    # then every argument on its own line, and removes the Lua script as mpv
    # would after loading it.
    make_stub mpv '
for a in "$@"; do case $a in --script=*) rm -f "${a#--script=}" ;; esac; done
env | grep "^PS_" | sort | sed "s/^/ENV /"
printf "%s\n" "$@"'
}
teardown() { common_teardown; }

# The tracks mpv was given (everything after "--"), relative to $MUSIC.
queue() { sed -n '/^--$/,$p' <<<"$output" | sed '1d' | sed "s#^$MUSIC/##"; }

# The value of one of the exported PS_* settings, or of an mpv option.
env_value() { sed -n "s/^ENV $1=//p" <<<"$output"; }
mpv_option() { sed -n "s/^--$1=//p" <<<"$output"; }

# Write a saved-position file: state_file PATH TRACK SECONDS [SOURCE RECURSIVE]
state_file() {
    mkdir -p "$(dirname "$1")"
    if [ $# -ge 5 ]; then
        printf '%s\n%s\n%s\n%s\n' "$2" "$3" "$4" "$5" > "$1"
    else
        printf '%s\n%s\n' "$2" "$3" > "$1"
    fi
}

folder_state_path() {
    local hash
    hash=$(printf '%s' "$(realpath "$1")" | sha256sum | awk '{print $1}')
    echo "$STATE/.playsound_folder_$hash"
}

# ---- Building the queue ----

@test "plays a folder in natural order and skips other file types" {
    run "$PLAYSOUND" "$MUSIC"
    [ "$status" -eq 0 ]
    [ "$(queue)" = "$(printf '1.mp3\n2.mp3\n10.mp3\nTrack.FLAC')" ]
    [ "$(mpv_option playlist-start)" = 0 ]
}

@test "subfolders are included only with --recurse" {
    run "$PLAYSOUND" "$MUSIC"
    [[ $(queue) != *sub/* ]]
    run "$PLAYSOUND" -r "$MUSIC"
    [ "$(queue | wc -l)" -eq 6 ]
    [[ $(queue) == *sub/a.ogg* && $(queue) == *sub/b.opus* ]]
}

@test "--recurse with no path uses the current folder" {
    cd "$MUSIC"
    run "$PLAYSOUND" -r
    [ "$status" -eq 0 ]
    [ "$(queue | wc -l)" -eq 6 ]
}

@test "given a file, it queues the whole folder and starts at that file" {
    run "$PLAYSOUND" "$MUSIC/2.mp3"
    [ "$(mpv_option playlist-start)" = 1 ]
    [ "$(queue | head -1)" = "1.mp3" ]
    [ "$(queue | wc -l)" -eq 4 ]
}

@test "a file with an unlisted extension is played on its own" {
    touch "$TEST_TMP/odd.dat"
    run "$PLAYSOUND" "$TEST_TMP/odd.dat"
    [ "$status" -eq 0 ]
    [ "$(queue)" = "$TEST_TMP/odd.dat" ]
}

@test "-- lets a path start with a dash" {
    mkdir "$TEST_TMP/-odd"
    touch "$TEST_TMP/-odd/s.mp3"
    cd "$TEST_TMP"
    run "$PLAYSOUND" -- -odd
    [ "$status" -eq 0 ]
    [ "$(queue)" = "$TEST_TMP/-odd/s.mp3" ]
}

# ---- Options ----

@test "--loop repeats the file; the default does not" {
    run "$PLAYSOUND" "$MUSIC"
    [ "$(mpv_option loop-file)" = no ]
    run "$PLAYSOUND" -l "$MUSIC"
    [ "$(mpv_option loop-file)" = inf ]
    run "$PLAYSOUND" --loop "$MUSIC"
    [ "$(mpv_option loop-file)" = inf ]
}

@test "short options combine: -rl is --recurse --loop" {
    run "$PLAYSOUND" -rl "$MUSIC"
    [ "$status" -eq 0 ]
    [ "$(mpv_option loop-file)" = inf ]
    [ "$(env_value PS_RECURSIVE)" = 1 ]
    [ "$(queue | wc -l)" -eq 6 ]
}

@test "--help prints usage and exits 0" {
    run "$PLAYSOUND" --help
    [ "$status" -eq 0 ]
    [[ $output == *"Usage:"* && $output == *"--recurse"* ]]
}

# ---- Errors ----

@test "unknown options are rejected with usage" {
    run "$PLAYSOUND" -x
    [ "$status" -eq 1 ]
    [[ $output == *"Invalid option: -x"* && $output == *"Usage:"* ]]
    run "$PLAYSOUND" --bogus
    [ "$status" -eq 1 ]
    [[ $output == *"Invalid option: --bogus"* ]]
}

@test "an empty folder is an error" {
    mkdir "$TEST_TMP/empty"
    run "$PLAYSOUND" "$TEST_TMP/empty"
    [ "$status" -eq 1 ]
    [[ $output == *"no supported audio files"* ]]
}

@test "a missing path is an error, reported once" {
    run "$PLAYSOUND" "$TEST_TMP/nope"
    [ "$status" -eq 1 ]
    [ "$output" = "Error: '$TEST_TMP/nope' not found." ]
}

@test "more than one path is an error" {
    run "$PLAYSOUND" "$MUSIC" "$MUSIC/sub"
    [ "$status" -eq 1 ]
    [[ $output == *"expected one path"* ]]
}

@test "with no arguments and nothing saved there is nothing to resume" {
    run "$PLAYSOUND"
    [ "$status" -eq 1 ]
    [[ $output == *"nothing to resume"* ]]
}

@test "a missing mpv gives a clear error" {
    mkdir "$TEST_TMP/nobin"
    run env PATH="$TEST_TMP/nobin" "$BASH" "$PLAYSOUND" "$MUSIC"
    [ "$status" -eq 1 ]
    [[ $output == *"'mpv' is required"* ]]
}

# ---- Saved positions ----

@test "with no arguments it resumes the last track at the saved second" {
    state_file "$STATE/.playsound_state" "$MUSIC/10.mp3" 42 "$MUSIC" 0
    run "$PLAYSOUND"
    [ "$status" -eq 0 ]
    [ "$(mpv_option playlist-start)" = 2 ]
    [ "$(env_value PS_START)" = 42 ]
}

@test "resuming remembers that the last run was recursive" {
    # While playing, the script writes the same entry to both files.
    state_file "$STATE/.playsound_state" "$MUSIC/sub/a.ogg" 9 "$MUSIC" 1
    state_file "$(folder_state_path "$MUSIC")" "$MUSIC/sub/a.ogg" 9
    run "$PLAYSOUND"
    [ "$status" -eq 0 ]
    [ "$(env_value PS_RECURSIVE)" = 1 ]
    local line start
    line=$(queue | grep -n '^sub/a.ogg$' | cut -d: -f1)
    start=$(mpv_option playlist-start)
    [ "$start" -eq $((line - 1)) ]
}

@test "state files from the old two-line format still resume" {
    state_file "$STATE/.playsound_state" "$MUSIC/10.mp3" 5
    run "$PLAYSOUND"
    [ "$status" -eq 0 ]
    [ "$(mpv_option playlist-start)" = 2 ]
    [ "$(env_value PS_START)" = 5 ]
}

@test "a saved track that no longer exists starts from the first track" {
    state_file "$STATE/.playsound_state" "$MUSIC/gone.mp3" 30 "$MUSIC" 0
    run "$PLAYSOUND"
    [ "$status" -eq 0 ]
    [ "$(mpv_option playlist-start)" = 0 ]
    [ "$(env_value PS_START)" = 0 ]
}

@test "resuming fails clearly when the saved source was deleted" {
    state_file "$STATE/.playsound_state" "$TEST_TMP/x/1.mp3" 3 "$TEST_TMP/x" 0
    run "$PLAYSOUND"
    [ "$status" -eq 1 ]
    [[ $output == *"no longer exists"* ]]
}

@test "naming a folder resumes that folder's own saved position" {
    state_file "$(folder_state_path "$MUSIC")" "$MUSIC/10.mp3" 7
    run "$PLAYSOUND" "$MUSIC"
    [ "$(mpv_option playlist-start)" = 2 ]
    [ "$(env_value PS_START)" = 7 ]
}

@test "naming a file starts it from the beginning" {
    state_file "$(folder_state_path "$MUSIC")" "$MUSIC/10.mp3" 7
    run "$PLAYSOUND" "$MUSIC/2.mp3"
    [ "$(mpv_option playlist-start)" = 1 ]
    [ "$(env_value PS_START)" = 0 ]
}

@test "mpv is told where to save positions" {
    run "$PLAYSOUND" -r "$MUSIC"
    [ "$(env_value PS_LAST)" = "$STATE/.playsound_state" ]
    [ "$(env_value PS_FOLDER)" = "$(folder_state_path "$MUSIC")" ]
    [ "$(env_value PS_SOURCE)" = "$(realpath "$MUSIC")" ]
}

# ---- Where state lives ----

@test "state goes to PLAYSOUND_STATE_DIR, then XDG_STATE_HOME, then ~/.local/state" {
    PLAYSOUND_STATE_DIR="$TEST_TMP/custom" "$PLAYSOUND" "$MUSIC" >/dev/null
    [ -d "$TEST_TMP/custom" ]
    XDG_STATE_HOME="$TEST_TMP/xdg" "$PLAYSOUND" "$MUSIC" >/dev/null
    [ -d "$TEST_TMP/xdg/playsound" ]
    "$PLAYSOUND" "$MUSIC" >/dev/null
    [ -d "$HOME/.local/state/playsound" ]
}
