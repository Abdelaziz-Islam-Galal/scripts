#!/usr/bin/env bash
# noise - play generated noise through ffplay (FFmpeg's anoisesrc filter)

set -uo pipefail

if (( BASH_VERSINFO[0] < 4 )); then
    echo "Error: bash 4 or newer is required (this is bash ${BASH_VERSION})." >&2
    exit 1
fi

# Built-in defaults (the help text uses these too)
DEF_AMPLITUDE=0.2
DEF_COLOR=brown
DEF_DENSITY=0.05
DEF_FADE=3

# Remembered settings live outside the repository:
# $NOISE_STATE_DIR, else $XDG_STATE_HOME/noise, else ~/.local/state/noise
SETTINGS_DIR="${NOISE_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/noise}"
SETTINGS_FILE="$SETTINGS_DIR/settings"

AMPLITUDE=$DEF_AMPLITUDE
COLOR=$DEF_COLOR
DENSITY=$DEF_DENSITY
FADE=$DEF_FADE
STEREO=0
DURATION_TEXT=""   # what the user typed, e.g. 30m (blank = until stopped)
DURATION_SEC=""    # the same in seconds
SEED=""            # blank = pick a random one

FORCE_PROMPT=0
USE_SAVED=0
HAVE_FLAGS=0
DRY_RUN=0
SAVE=1

die() { echo "Error: $*" >&2; exit 1; }
err() { echo "Error: $*" >&2; return 1; }
bad_option() { echo "Error: unknown option '$1'. Try --help." >&2; exit 1; }

print_colour_table() {
    printf '%-8s  %-32s  %s\n' "Colour" "Sound" "Often used for"
    printf '%-8s  %-32s  %s\n' "------" "-----" "--------------"
    printf '%-8s  %-32s  %s\n' "white"  "Bright, equal energy everywhere" "Masking speech, gear tests"
    printf '%-8s  %-32s  %s\n' "pink"   "Softer highs, more natural"      "Sleep, focus, calibration"
    printf '%-8s  %-32s  %s\n' "brown"  "Deep rumble, strong bass"        "Focus, calming, blocking low hum"
    printf '%-8s  %-32s  %s\n' "blue"   "Thin, sharp highs"               "Audio and dither testing"
    printf '%-8s  %-32s  %s\n' "violet" "Harsh, very high-pitched"        "Testing, some tinnitus masking"
    printf '%-8s  %-32s  %s\n' "velvet" "Sparse random clicks"            "Audio research, reverb work"
}

print_help() {
    local name
    name=$(basename "$0")
    cat <<EOF
Usage: ${name} [options]

Plays generated noise through ffplay (FFmpeg's anoisesrc filter).
With no options in a terminal, it asks for each setting. With options, it
plays straight away.

Options:
  -a, --amplitude N   Volume, 0.0 to 1.0            (default: ${DEF_AMPLITUDE})
  -d, --duration T    Seconds, or with a suffix: 90, 10.5, 30m, 1.5h
                      Use inf for "until stopped"   (default: until stopped)
  -c, --color NAME    white, pink, brown, blue, violet, velvet
                      Shortcuts: w, p, br, bl, vi, ve   (default: ${DEF_COLOR})
  -s, --seed N        Integer for repeatable noise  (default: random)
  -D, --density N     Velvet only, 0.0 to 1.0       (default: ${DEF_DENSITY})
  -f, --fade N        Fade in/out in seconds, 0 = off (default: ${DEF_FADE})
  -m, --mono          One channel                   (default)
  -S, --stereo        Two channels, different noise in each ear
  -u, --use-saved     Play now with the saved settings, without prompts
  -i, --interactive   Ask for the settings even when options are given
  -n, --dry-run       Print the ffplay command and exit
      --no-save       Do not remember this run's settings
      --reset         Forget saved settings and use the built-in defaults
  -t, --table         Show the noise colour table and exit
  -h, --help          Show this help and exit

Short options can be combined, and values may be attached:
  ${name} -Sc pink -a0.3 -d 30m        ${name} --color=pink --duration 30m

Settings are remembered between runs, except the seed. Options you give
override them; ${name} -u repeats the last run as it was.
Press Ctrl+C to stop playback.

Requirements: bash 4+, ffplay (FFmpeg), awk, and an audio output device.
Velvet noise and density need a recent FFmpeg (ffmpeg -h filter=anoisesrc).

Colours:
EOF
    print_colour_table
}

# ---- Validation: each setter returns 1 (with a message) on bad input ----

is_number() { [[ $1 =~ ^([0-9]+\.?[0-9]*|\.[0-9]+)$ ]]; }
in_unit_range() { awk -v v="$1" 'BEGIN { exit !(v >= 0 && v <= 1) }'; }

set_amplitude() {
    if is_number "$1" && in_unit_range "$1"; then AMPLITUDE=$1
    else err "amplitude must be a number from 0.0 to 1.0."; fi
}

set_density() {
    if is_number "$1" && in_unit_range "$1"; then DENSITY=$1
    else err "density must be a number from 0.0 to 1.0."; fi
}

set_fade() {
    if is_number "$1"; then FADE=$1
    else err "fade must be a number of seconds (0 turns it off)."; fi
}

set_seed() {
    if [[ -z $1 ]]; then SEED=""
    elif [[ $1 =~ ^[0-9]{1,18}$ ]]; then SEED=$1
    else err "seed must be a whole number of up to 18 digits."; fi
}

set_color() {
    local c=${1,,}
    case $c in
        w) c=white ;; p) c=pink ;; br) c=brown ;;
        bl) c=blue ;; vi) c=violet ;; ve) c=velvet ;;
    esac
    case $c in
        white|pink|brown|blue|violet|velvet) COLOR=$c ;;
        *) err "invalid colour '$1'. Use white, pink, brown, blue, violet or velvet (w, p, br, bl, vi, ve)." ;;
    esac
}

set_duration() {
    local text=${1,,} num unit sec
    case $text in
        "" | inf | forever | 0) DURATION_TEXT=""; DURATION_SEC=""; return 0 ;;
    esac
    if [[ $text =~ ^([0-9]+\.?[0-9]*|\.[0-9]+)([smh]?)$ ]]; then
        num=${BASH_REMATCH[1]}
        unit=${BASH_REMATCH[2]:-s}
        sec=$(awk -v n="$num" -v u="$unit" \
            'BEGIN { m = (u == "h") ? 3600 : (u == "m") ? 60 : 1; printf "%.3f", n * m }')
        if awk -v v="$sec" 'BEGIN { exit !(v > 0) }'; then
            DURATION_TEXT=$text
            DURATION_SEC=$sec
            return 0
        fi
    fi
    err "duration must be a positive number of seconds, or use 30m / 1.5h (inf = until stopped)."
}

# ---- Remembered settings (never the seed) ----

load_settings() {
    [[ -f $SETTINGS_FILE ]] || return 0
    local key val
    while IFS='=' read -r key val || [[ -n $key ]]; do
        case $key in
            amplitude) set_amplitude "$val" ;;
            duration)  set_duration "$val" ;;
            color)     set_color "$val" ;;
            density)   set_density "$val" ;;
            fade)      set_fade "$val" ;;
            stereo)    if [[ $val == 1 ]]; then STEREO=1; else STEREO=0; fi ;;
        esac
    done < "$SETTINGS_FILE"
    return 0
}

save_settings() {
    mkdir -p "$SETTINGS_DIR" 2>/dev/null || return 0
    local tmp="$SETTINGS_FILE.$$"
    if printf 'amplitude=%s\nduration=%s\ncolor=%s\ndensity=%s\nfade=%s\nstereo=%s\n' \
        "$AMPLITUDE" "$DURATION_TEXT" "$COLOR" "$DENSITY" "$FADE" "$STEREO" > "$tmp" 2>/dev/null; then
        mv -f "$tmp" "$SETTINGS_FILE" 2>/dev/null || rm -f "$tmp"
    else
        rm -f "$tmp"
    fi
    return 0
}

# ---- Command line ----

apply_option() {
    case $1 in
        amplitude) set_amplitude "$2" || exit 1; HAVE_FLAGS=1 ;;
        duration)  set_duration "$2" || exit 1; HAVE_FLAGS=1 ;;
        color)     set_color "$2" || exit 1; HAVE_FLAGS=1 ;;
        seed)      set_seed "$2" || exit 1; HAVE_FLAGS=1 ;;
        density)   set_density "$2" || exit 1; HAVE_FLAGS=1 ;;
        fade)      set_fade "$2" || exit 1; HAVE_FLAGS=1 ;;
        mono)      STEREO=0; HAVE_FLAGS=1 ;;
        stereo)    STEREO=1; HAVE_FLAGS=1 ;;
        interactive) FORCE_PROMPT=1 ;;
        use-saved) USE_SAVED=1; HAVE_FLAGS=1 ;;
        dry-run)   DRY_RUN=1 ;;
        no-save)   SAVE=0 ;;
        reset)     ;;  # handled before the saved settings are loaded
        table)     print_colour_table; exit 0 ;;
        help)      print_help; exit 0 ;;
    esac
}

# --reset must be known before loading, so flags still override saved values
for arg in "$@"; do
    [[ $arg == -- ]] && break
    if [[ $arg == --reset ]]; then rm -f "$SETTINGS_FILE"; RESET=1; fi
done
[[ ${RESET:-0} -eq 1 ]] || load_settings 2>/dev/null

while [[ $# -gt 0 ]]; do
    case $1 in
        --) shift; break ;;
        --?*)
            opt=${1#--}
            val=""
            has_val=0
            if [[ $opt == *=* ]]; then val=${opt#*=}; opt=${opt%%=*}; has_val=1; fi
            case $opt in
                amplitude|duration|seed|density|fade) wants_value=1 ;;
                color|colour) opt=color; wants_value=1 ;;
                mono|stereo|use-saved|interactive|dry-run|no-save|reset|table|help) wants_value=0 ;;
                *) bad_option "--$opt" ;;
            esac
            if (( wants_value && ! has_val )); then
                [[ $# -ge 2 ]] || die "--$opt needs a value."
                val=$2
                shift
            elif (( ! wants_value && has_val )); then
                die "--$opt does not take a value."
            fi
            apply_option "$opt" "$val"
            ;;
        -?*)
            arg=$1
            for ((j = 1; j < ${#arg}; j++)); do
                case ${arg:j:1} in
                    a) opt=amplitude ;;  d) opt=duration ;;  c) opt=color ;;
                    s) opt=seed ;;       D) opt=density ;;   f) opt=fade ;;
                    m) opt=mono ;;       S) opt=stereo ;;
                    u) opt=use-saved ;;  i) opt=interactive ;;
                    n) opt=dry-run ;;    t) opt=table ;;     h) opt=help ;;
                    *) bad_option "-${arg:j:1}" ;;
                esac
                case $opt in
                    amplitude|duration|color|seed|density|fade)
                        val=${arg:j+1}   # "-a0.3" attaches the value
                        if [[ -z $val ]]; then
                            [[ $# -ge 2 ]] || die "-${arg:j:1} needs a value."
                            val=$2
                            shift
                        fi
                        apply_option "$opt" "$val"
                        break
                        ;;
                    *) apply_option "$opt" "" ;;
                esac
            done
            ;;
        *) die "unexpected argument '$1'. See --help." ;;
    esac
    shift
done
[[ $# -eq 0 ]] || die "unexpected argument '$1'. See --help."

if (( USE_SAVED )) && [[ ! -f $SETTINGS_FILE ]]; then
    echo "No saved settings yet; using the defaults." >&2
fi

# ---- Prompts (re-ask on bad input; Enter keeps the value in brackets) ----

ask() {  # ask LABEL SHOWN_VALUE SETTER
    local reply
    while true; do
        if ! read -rp "$1 [$2]: " reply; then echo; return 0; fi
        [[ -z $reply ]] && return 0
        "$3" "$reply" && return 0
    done
}

if (( FORCE_PROMPT )) || { (( ! HAVE_FLAGS )) && [[ -t 0 ]]; }; then
    echo "=== Noise player ==="
    echo "Press Enter to keep the value in [brackets]."
    echo ""
    ask "Amplitude, 0.0 - 1.0" "$AMPLITUDE" set_amplitude
    ask "Duration: 90, 10.5, 30m, 1.5h, or inf" "${DURATION_TEXT:-until stopped}" set_duration
    echo "Colours: white(w) pink(p) brown(br) blue(bl) violet(vi) velvet(ve)"
    ask "Colour" "$COLOR" set_color
    ask "Seed for repeatable noise, blank for random" "${SEED:-random}" set_seed
    if [[ $COLOR == velvet ]]; then
        ask "Density, 0.0 - 1.0" "$DENSITY" set_density
    fi
    echo ""
fi

# ---- Build the filter graph ----

[[ -n $SEED ]] || SEED=$(( (RANDOM << 15) | RANDOM ))

source_filter() {  # source_filter SEED
    local f="anoisesrc=a=${AMPLITUDE}:c=${COLOR}:s=$1"
    [[ -z $DURATION_SEC ]] || f+=":d=${DURATION_SEC}"
    [[ $COLOR != velvet ]] || f+=":density=${DENSITY}"
    printf '%s' "$f"
}

if (( STEREO )); then
    # Different noise in each ear sounds wider than the same signal in both
    graph="$(source_filter "$SEED")[l];$(source_filter $((SEED + 1)))[r];[l][r]join=inputs=2:channel_layout=stereo"
else
    graph=$(source_filter "$SEED")
fi

if awk -v f="$FADE" 'BEGIN { exit !(f > 0) }'; then
    fade_len=$FADE
    if [[ -n $DURATION_SEC ]]; then
        # A short run gets a shorter fade, never more than half its length
        fade_len=$(awk -v f="$FADE" -v d="$DURATION_SEC" 'BEGIN { h = d / 2; printf "%.3f", (f < h) ? f : h }')
    fi
    graph+=",afade=t=in:d=${fade_len}"
    if [[ -n $DURATION_SEC ]]; then
        fade_start=$(awk -v d="$DURATION_SEC" -v f="$fade_len" 'BEGIN { printf "%.3f", d - f }')
        graph+=",afade=t=out:st=${fade_start}:d=${fade_len}"
    fi
fi

# -nodisp: no video window, -autoexit: quit when playback ends
cmd=(ffplay -nodisp -autoexit -nostats -loglevel warning -f lavfi -i "$graph")

if (( DRY_RUN )); then
    printf '%q ' "${cmd[@]}"
    echo
    exit 0
fi

command -v ffplay >/dev/null 2>&1 || die "ffplay not found. Install ffmpeg first."

(( ! SAVE )) || save_settings

# ---- Play ----

summary="${COLOR} noise, amplitude ${AMPLITUDE}"
[[ $COLOR != velvet ]] || summary+=", density ${DENSITY}"
if (( STEREO )); then summary+=", stereo"; else summary+=", mono"; fi
summary+=", seed ${SEED}"
echo "Playing ${summary}"
if [[ -z $DURATION_SEC ]]; then
    echo "Until stopped (press Ctrl+C to quit)..."
else
    shown=$DURATION_TEXT
    [[ $shown =~ [smh]$ ]] || shown+="s"
    echo "For ${shown} (press Ctrl+C to quit)..."
fi

# Ctrl+C also reaches ffplay; once it exits, say so instead of showing a status code
trap 'echo; echo "Stopped."; exit 0' INT

"${cmd[@]}"
exit $?
