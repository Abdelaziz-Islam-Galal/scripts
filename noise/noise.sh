#!/bin/bash
# FFmpeg Noise Player - plays generated noise via ffplay + anoisesrc

set -euo pipefail

print_colour_table() {
    printf '%-8s  %-32s  %s\n' "Colour" "Sound" "Best for"
    printf '%-8s  %-32s  %s\n' "------" "-----" "--------"
    printf '%-8s  %-32s  %s\n' "white"  "Bright, equal energy everywhere" "Masking speech, tinnitus, gear tests"
    printf '%-8s  %-32s  %s\n' "pink"   "Softer highs, more natural"      "Sleep, general focus, calibration"
    printf '%-8s  %-32s  %s\n' "brown"  "Deep rumble, strong bass"        "Focus, calming, blocking low hum"
    printf '%-8s  %-32s  %s\n' "blue"   "Thin, sharp highs"               "Audio and dither testing"
    printf '%-8s  %-32s  %s\n' "violet" "Harsh, very high-pitched"        "High-pitch tinnitus masking, tests"
    printf '%-8s  %-32s  %s\n' "velvet" "Sparse random clicks"            "Audio research, reverb work"
}

print_help() {
    local name
    name=$(basename "$0")
    cat <<EOF
Usage: ${name} [OPTION]

Plays generated noise through ffplay (FFmpeg's anoisesrc filter).
Run without options for an interactive prompt.

Options:
  -h, --help     Show this help and exit
  -t, --table    Show the noise colour table and exit

Prompts (press Enter to accept the default):
  amplitude   Volume from 0.0 to 1.0                  (default: 0.2)
  duration    Length in seconds, e.g. 5 or 10.5       (blank: play until stopped)
  color       white, pink, brown, blue, violet, velvet (default: brown)
              Shortcuts: w, p, br, bl, vi, ve
  seed        Integer for repeatable noise            (blank: random)
  density     Velvet only, 0.0 to 1.0                 (default: 0.05)

Press Ctrl+C to stop playback.

Requirements: bash, ffplay (FFmpeg), awk, tr, and an audio output device.
Velvet noise and density need a recent FFmpeg (check: ffmpeg -h filter=anoisesrc).

Colours:
EOF
    print_colour_table
}

case "${1:-}" in
    -h|--help)  print_help; exit 0 ;;
    -t|--table) print_colour_table; exit 0 ;;
    "")         ;;
    *)          echo "Error: unknown option '$1'. Try --help." >&2; exit 1 ;;
esac

command -v ffplay >/dev/null 2>&1 || { echo "Error: ffplay not found. Install ffmpeg first." >&2; exit 1; }

is_number() { [[ "$1" =~ ^([0-9]+\.?[0-9]*|\.[0-9]+)$ ]]; }
in_unit_range() { awk -v v="$1" 'BEGIN { exit !(v >= 0 && v <= 1) }'; }

echo "=== FFmpeg Noise Player ==="
echo "Press Enter to accept default values for any option."
echo ""

# Amplitude
read -rp "Enter amplitude (0.0 - 1.0) (default: 0.2): " amplitude || true
amplitude=${amplitude:-0.2}
if ! is_number "$amplitude" || ! in_unit_range "$amplitude"; then
    echo "Error: amplitude must be a number between 0.0 and 1.0." >&2
    exit 1
fi

# Duration
read -rp "Enter duration in seconds (e.g., 5, 10.5) (leave blank to play until stopped): " duration || true
duration=${duration:-}
if [ -n "$duration" ] && { ! is_number "$duration" || awk -v v="$duration" 'BEGIN { exit !(v <= 0) }'; }; then
    echo "Error: duration must be a positive number." >&2
    exit 1
fi

# Colour
echo "Shortcuts: white(w), pink(p), brown(br), blue(bl), violet(vi), velvet(ve)"
read -rp "Enter noise color (default: brown): " color || true
color=${color:-brown}
color=$(printf '%s' "$color" | tr '[:upper:]' '[:lower:]')

case "$color" in
    w)  color=white  ;;
    p)  color=pink   ;;
    br) color=brown  ;;
    bl) color=blue   ;;
    vi) color=violet ;;
    ve) color=velvet ;;
esac

case "$color" in
    white|pink|brown|blue|violet|velvet) ;;
    *) echo "Error: invalid color '$color'." >&2; exit 1 ;;
esac

# Seed (optional - only needed for repeatable output)
read -rp "Enter PRNG seed integer (leave blank for random): " seed || true
seed=${seed:-}
if [ -n "$seed" ] && [[ ! "$seed" =~ ^[0-9]+$ ]]; then
    echo "Error: seed must be a non-negative integer." >&2
    exit 1
fi

# Density (velvet noise only)
density=""
if [ "$color" = "velvet" ]; then
    read -rp "Enter density (0.0 - 1.0) for velvet noise (default: 0.05): " density || true
    density=${density:-0.05}
    if ! is_number "$density" || ! in_unit_range "$density"; then
        echo "Error: density must be a number between 0.0 and 1.0." >&2
        exit 1
    fi
fi

# Build the anoisesrc filter string
filter_string="anoisesrc=a=${amplitude}:c=${color}"
[ -n "$duration" ] && filter_string+=":d=${duration}"
[ -n "$seed" ]     && filter_string+=":s=${seed}"
[ -n "$density" ]  && filter_string+=":density=${density}"

# -nodisp: no video window, -autoexit: quit when playback ends
play_opts=(-nodisp -autoexit -loglevel warning)

echo ""
if [ -z "$duration" ]; then
    echo "Playing until stopped (press Ctrl+C to quit)..."
else
    echo "Playing for ${duration} seconds..."
fi
echo "ffplay ${play_opts[*]} -f lavfi -i \"$filter_string\""
echo ""

ffplay "${play_opts[@]}" -f lavfi -i "$filter_string"
