#!/usr/bin/env bats
# Tests for noise/noise.sh. They use --dry-run or a stub ffplay, so no audio
# device is needed. One test at the end checks the graphs against real ffplay.

load test_helper

setup() { common_setup; }
teardown() { common_teardown; }

# Run a dry run and leave the raw filter graph (ffplay's last argument) in $graph.
dry_graph() {
    run "$NOISE" -n "$@"
    [ "$status" -eq 0 ] || { echo "dry run failed: $output" >&2; return 1; }
    local -a cmd
    eval "cmd=($output)"
    graph=${cmd[-1]}
}

# assert_rejected MESSAGE_PART ARGS... - noise must exit 1 and mention MESSAGE_PART.
assert_rejected() {
    local expected=$1
    shift
    run "$NOISE" -n "$@"
    if [ "$status" -ne 1 ] || [[ $output != *"$expected"* ]]; then
        echo "args: $*  status: $status  output: $output" >&2
        return 1
    fi
}

settings_file() { echo "$HOME/.local/state/noise/settings"; }

# ---- The filter graph ----

@test "defaults: brown noise at 0.2 with a fade-in and no end" {
    dry_graph -s 42
    [ "$graph" = "anoisesrc=a=0.2:c=brown:s=42,afade=t=in:d=3" ]
}

@test "a duration limits the source and adds a fade-out" {
    dry_graph -s 42 -c pink -d 30m
    [ "$graph" = "anoisesrc=a=0.2:c=pink:s=42:d=1800.000,afade=t=in:d=3.000,afade=t=out:st=1797.000:d=3.000" ]
}

@test "durations accept seconds, minutes and hours; inf means no end" {
    dry_graph -s 1 -d 90;   [[ $graph == *":d=90.000"* ]]
    dry_graph -s 1 -d 1.5h; [[ $graph == *":d=5400.000"* ]]
    dry_graph -s 1 -d 2m;   [[ $graph == *":d=120.000"* ]]
    dry_graph -s 1 -d inf;  [[ $graph != *":d=1"* && $graph != *"afade=t=out"* ]]
}

@test "a short run gets a shorter fade, never more than half its length" {
    dry_graph -s 1 -d 2 -f 3
    [[ $graph == *"afade=t=in:d=1.000,afade=t=out:st=1.000:d=1.000" ]]
}

@test "--fade 0 turns fading off" {
    dry_graph -s 1 -d 30 -f 0
    [[ $graph != *afade* ]]
}

@test "stereo joins two sources with neighbouring seeds" {
    dry_graph -s 42 -S
    [ "$graph" = "anoisesrc=a=0.2:c=brown:s=42[l];anoisesrc=a=0.2:c=brown:s=43[r];[l][r]join=inputs=2:channel_layout=stereo,afade=t=in:d=3" ]
}

@test "density is passed to velvet noise only" {
    dry_graph -s 1 -c velvet -D 0.2
    [[ $graph == *":density=0.2"* ]]
    dry_graph -s 1 -c pink -D 0.2
    [[ $graph != *density* ]]
}

@test "colour names and their shortcuts" {
    local pair
    for pair in w:white p:pink br:brown bl:blue vi:violet ve:velvet; do
        dry_graph -s 1 -c "${pair%%:*}"
        [[ $graph == *"c=${pair#*:}"* ]] || { echo "shortcut ${pair%%:*} failed: $graph" >&2; return 1; }
    done
    dry_graph -s 1 -c PINK
    [[ $graph == *"c=pink"* ]]
}

@test "combined short options and attached values equal the long form" {
    dry_graph -s 7 -Sc pink -a0.3 -d 30m
    local short=$graph
    dry_graph -s 7 --stereo --color=pink --amplitude 0.3 --duration 30m
    [ "$graph" = "$short" ]
}

@test "the seed is random unless given, and printed when playing" {
    make_stub ffplay 'exit 0'
    dry_graph; local first=$graph
    dry_graph; [ "$graph" != "$first" ]
    run "$NOISE" --no-save -c white -s 99 </dev/null
    [[ $output == *"seed 99"* ]]
}

# ---- Rejecting bad input ----

@test "rejects bad amplitude, density, fade and seed" {
    assert_rejected "amplitude must be" -a 1.5
    assert_rejected "amplitude must be" -a -1
    assert_rejected "amplitude must be" -a loud
    assert_rejected "density must be" -D 2
    assert_rejected "fade must be" -f abc
    assert_rejected "seed must be" -s abc
    assert_rejected "seed must be" -s 1234567890123456789
}

@test "rejects bad colours and durations" {
    assert_rejected "invalid colour" -c purple
    assert_rejected "duration must be" -d abc
    assert_rejected "duration must be" -d -5
    assert_rejected "duration must be" -d 10x
}

@test "rejects unknown options, stray arguments and missing values" {
    assert_rejected "unknown option '--bogus'" --bogus
    assert_rejected "unknown option '-x'" -x
    assert_rejected "unexpected argument 'extra'" extra
    assert_rejected "needs a value" --color
    assert_rejected "needs a value" -a
    assert_rejected "does not take a value" --stereo=1
}

@test "--help and --table print and exit 0" {
    run "$NOISE" --help
    [ "$status" -eq 0 ]
    [[ $output == *"Usage:"* && $output == *"velvet"* ]]
    run "$NOISE" --table
    [ "$status" -eq 0 ]
    [[ $output == *"Often used for"* ]]
}

# ---- Remembered settings ----

@test "settings are remembered and --use-saved replays them" {
    make_stub ffplay 'exit 0'
    run "$NOISE" -c pink -a 0.3 -S -d 10m -f 2 </dev/null
    [ "$status" -eq 0 ]
    run cat "$(settings_file)"
    [[ $output == *"color=pink"* && $output == *"amplitude=0.3"* ]]
    [[ $output == *"stereo=1"* && $output == *"duration=10m"* && $output == *"fade=2"* ]]

    dry_graph -u -s 5
    [[ $graph == *"c=pink"* && $graph == *"a=0.3"* && $graph == *"join=inputs=2"* ]]
    [[ $graph == *":d=600.000"* ]]
}

@test "the seed is never saved" {
    make_stub ffplay 'exit 0'
    run "$NOISE" -s 123 </dev/null
    run cat "$(settings_file)"
    [[ $output != *seed* && $output != *123* ]]
}

@test "options override saved values" {
    make_stub ffplay 'exit 0'
    "$NOISE" -c pink -S </dev/null >/dev/null
    dry_graph -s 1 -c white -m
    [[ $graph == *"c=white"* && $graph != *join* ]]
}

@test "--no-save leaves no settings behind" {
    make_stub ffplay 'exit 0'
    run "$NOISE" --no-save -c pink </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$(settings_file)" ]
}

@test "--reset forgets saved settings" {
    make_stub ffplay 'exit 0'
    "$NOISE" -c pink </dev/null >/dev/null
    [ -e "$(settings_file)" ]
    dry_graph --reset -s 1
    [[ $graph == *"c=brown"* ]]
    [ ! -e "$(settings_file)" ]
}

@test "--use-saved with nothing saved says so and uses the defaults" {
    run "$NOISE" -u -n -s 1
    [ "$status" -eq 0 ]
    [[ $output == *"No saved settings yet"* && $output == *"c=brown"* ]]
}

@test "a damaged settings file is ignored" {
    mkdir -p "$(dirname "$(settings_file)")"
    printf 'amplitude=9\ncolor=purple\nfade=x\nstereo=maybe\nnonsense\n' > "$(settings_file)"
    dry_graph -s 1
    [ "$graph" = "anoisesrc=a=0.2:c=brown:s=1,afade=t=in:d=3" ]
}

@test "settings go to NOISE_STATE_DIR, then XDG_STATE_HOME, then ~/.local/state" {
    make_stub ffplay 'exit 0'
    NOISE_STATE_DIR="$TEST_TMP/custom" "$NOISE" -c pink </dev/null >/dev/null
    [ -e "$TEST_TMP/custom/settings" ]
    XDG_STATE_HOME="$TEST_TMP/xdg" "$NOISE" -c pink </dev/null >/dev/null
    [ -e "$TEST_TMP/xdg/noise/settings" ]
    "$NOISE" -c pink </dev/null >/dev/null
    [ -e "$HOME/.local/state/noise/settings" ]
}

@test "nothing is written next to the script, even in a clone at ~/scripts" {
    make_stub ffplay 'exit 0'
    mkdir -p "$HOME/scripts"
    cp -r "$REPO_ROOT/noise" "$HOME/scripts/"
    local before after
    before=$(find "$HOME/scripts" | sort)
    "$HOME/scripts/noise/noise.sh" -c pink </dev/null >/dev/null
    after=$(find "$HOME/scripts" | sort)
    [ "$before" = "$after" ]
    [ -e "$HOME/.local/state/noise/settings" ]
}

# ---- Prompts ----

@test "without a terminal and without options it plays with the defaults" {
    make_stub ffplay 'exit 0'
    run "$NOISE" --no-save </dev/null
    [ "$status" -eq 0 ]
    [[ $output == *"Playing brown noise, amplitude 0.2, mono"* && $output != *"=== Noise player ==="* ]]
}

@test "--interactive asks for each value and keeps the default on Enter" {
    run bash -c 'printf "0.5\n10m\npink\n\n" | "$0" -i -n' "$NOISE"
    [ "$status" -eq 0 ]
    [[ $output == *"=== Noise player ==="* ]]
    [[ $output == *"a=0.5:c=pink"* && $output == *":d=600.000"* ]]
}

@test "the prompts ask again after bad input" {
    run bash -c 'printf "7\n0.5\n\n\n\n" | "$0" -i -n' "$NOISE"
    [ "$status" -eq 0 ]
    [[ $output == *"amplitude must be"* && $output == *"a=0.5"* ]]
}

@test "the prompts keep the defaults when input ends" {
    run bash -c '"$0" -i -n -s 1 </dev/null' "$NOISE"
    [ "$status" -eq 0 ]
    [[ $output == *"a=0.2:c=brown:s=1"* ]]
}

# ---- Environment ----

@test "a missing ffplay gives a clear error" {
    mkdir "$TEST_TMP/nobin"
    ln -s "$(command -v awk)" "$TEST_TMP/nobin/awk"
    run env PATH="$TEST_TMP/nobin" "$BASH" "$NOISE" --no-save -c pink
    [ "$status" -eq 1 ]
    [[ $output == *"ffplay not found"* ]]
}

@test "ffplay's own failure is passed through as the exit status" {
    make_stub ffplay 'exit 7'
    run "$NOISE" --no-save </dev/null
    [ "$status" -eq 7 ]
}

# ---- Real ffplay (skipped when it is not installed) ----

@test "real ffplay accepts the generated graphs" {
    command -v ffplay >/dev/null || skip "ffplay is not installed"
    # The stub dir is first on PATH but holds no ffplay, so the real one runs.
    export SDL_AUDIODRIVER=dummy
    local args
    for args in "-c pink" "-Sc white" "-Sc violet -f 0" "-c brown -a 0.5"; do
        # shellcheck disable=SC2086  # word splitting of $args is intended
        run timeout 30 "$NOISE" --no-save -d 0.3 $args
        [ "$status" -eq 0 ] || { echo "failed: $args -> $output" >&2; return 1; }
    done
}

@test "real ffplay accepts velvet noise" {
    command -v ffplay >/dev/null || skip "ffplay is not installed"
    ffplay -hide_banner -h filter=anoisesrc 2>&1 | grep -q velvet \
        || skip "this FFmpeg is too old for velvet noise"
    export SDL_AUDIODRIVER=dummy
    run timeout 30 "$NOISE" --no-save -d 0.3 -c velvet -D 0.2
    [ "$status" -eq 0 ]
}
