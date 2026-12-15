#!/usr/bin/env bash
# playsound - play a folder of audio files in order with mpv, remembering where you stopped

set -uo pipefail

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
    echo "Error: bash 4.4 or newer is required (this is bash ${BASH_VERSION})." >&2
    exit 1
fi

# Saved positions live outside the repository:
# $PLAYSOUND_STATE_DIR, else $XDG_STATE_HOME/playsound, else ~/.local/state/playsound
STATE_DIR="${PLAYSOUND_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/playsound}"
LAST_STATE_FILE="$STATE_DIR/.playsound_state"
AUDIO_REGEX='.*\.(mp3|flac|wav|ogg|opus|m4a|aac|wma)$'

die() {
    echo "Error: $*" >&2
    exit 1
}

show_help() {
    cat <<EOF
Usage: $(basename "$0") [-r|--recurse] [-l|--loop] [-h|--help] [file_or_folder]

Play a folder of audio files in order with mpv. Given a file, start there
and continue through the rest of its folder.
The position is saved while playing, so you can stop and resume later.

Options:
  -r, --recurse    Include subdirectories (uses the current directory if no path is given).
  -l, --loop       Repeat the current file until you quit.
  -h, --help       Show this help and exit.

Short options can be combined, e.g. -rl.

With no arguments, resumes whatever you played last (file or folder).

Keys while playing:
  space pause    left/right seek    < > previous/next track    q or Ctrl+C quit
EOF
}

hash_path() {
    local cmd
    for cmd in sha256sum md5sum cksum; do
        if command -v "$cmd" &>/dev/null; then
            printf '%s' "$1" | "$cmd" | awk '{print $1}'
            return
        fi
    done
    die "no checksum tool found."
}

# Fill QUEUE from a directory. $2 = 1 to recurse.
collect_audio_files() {
    local depth=()
    [[ $2 -eq 1 ]] || depth=(-maxdepth 1)

    mapfile -d '' -t QUEUE < <(
        find "$1" "${depth[@]}" -type f -regextype posix-extended \
            -iregex "$AUDIO_REGEX" -print0 2>/dev/null | sort -zV
    )
    [[ ${#QUEUE[@]} -gt 0 ]] || die "no supported audio files found in '$1'."
}

# Set START_INDEX and START_POS from a state file (line 1: track, line 2: seconds)
load_position() {
    local track="" pos="" i
    [[ -f $1 ]] && { read -r track; read -r pos; } < "$1"
    pos=${pos%.*}

    for i in "${!QUEUE[@]}"; do
        if [[ ${QUEUE[i]} == "$track" ]]; then
            START_INDEX=$i
            [[ $pos =~ ^[0-9]+$ ]] && START_POS=$pos
            return
        fi
    done
}

recursive=0
loop=no
while [[ $# -gt 0 ]]; do
    case $1 in
        --recurse) recursive=1 ;;
        --loop) loop=inf ;;
        --help) show_help; exit 0 ;;
        --) shift; break ;;
        --*) echo "Invalid option: $1" >&2; show_help >&2; exit 1 ;;
        -?*)
            # Short options can be combined, e.g. -rl
            for ((i = 1; i < ${#1}; i++)); do
                case ${1:i:1} in
                    r) recursive=1 ;;
                    l) loop=inf ;;
                    h) show_help; exit 0 ;;
                    *) echo "Invalid option: -${1:i:1}" >&2; show_help >&2; exit 1 ;;
                esac
            done
            ;;
        *) break ;;
    esac
    shift
done

[[ $# -le 1 ]] || die "expected one path (options go before it). See -h."
command -v mpv &>/dev/null || die "'mpv' is required but not installed."
mkdir -p "$STATE_DIR" || die "cannot create '$STATE_DIR'."

QUEUE=()
START_INDEX=0
START_POS=0

# 1. Work out what to play (SOURCE is a file or a folder)
if [[ $# -eq 1 ]]; then
    SOURCE=$(realpath -e -- "$1" 2>/dev/null) || die "'$1' not found."
elif [[ $recursive -eq 1 ]]; then
    SOURCE=$(pwd -P)
else
    [[ -f $LAST_STATE_FILE ]] || die "nothing to resume. Give a file or folder (see -h)."
    # Lines 3 and 4 are absent in state files written by the old script
    { read -r track; read -r _; read -r SOURCE; read -r recursive; } < "$LAST_STATE_FILE"
    SOURCE=${SOURCE:-$track}
    recursive=${recursive:-0}
    [[ -e $SOURCE ]] || die "'$SOURCE' no longer exists."
fi

# 2. Build the queue and find where to resume
# For an audio file, queue its whole folder and start at that file
TRACK=""
if [[ -f $SOURCE && ${SOURCE,,} =~ $AUDIO_REGEX ]]; then
    TRACK=$SOURCE
    SOURCE=$(dirname -- "$TRACK")
fi

FOLDER_STATE_FILE=""
if [[ -d $SOURCE ]]; then
    collect_audio_files "$SOURCE" "$recursive"
    FOLDER_STATE_FILE="$STATE_DIR/.playsound_folder_$(hash_path "$SOURCE")"
    if [[ $# -eq 1 && -n $TRACK ]]; then
        # A file named on the command line starts from the beginning
        for i in "${!QUEUE[@]}"; do
            [[ ${QUEUE[i]} == "$TRACK" ]] && START_INDEX=$i
        done
    elif [[ $# -eq 0 && $recursive -eq 0 ]]; then
        load_position "$LAST_STATE_FILE"
    else
        load_position "$FOLDER_STATE_FILE"
    fi
elif [[ -f $SOURCE ]]; then
    # Other file types are played on their own
    QUEUE=("$SOURCE")
    [[ $# -eq 1 ]] || load_position "$LAST_STATE_FILE"
else
    die "'$SOURCE' is not a file or folder."
fi

# 3. A small mpv script saves the real playback position
LUA_SCRIPT=$(mktemp --suffix=.lua) || die "cannot create a temporary file."

cat > "$LUA_SCRIPT" <<'EOF'
local env = os.getenv
os.remove(env("PS_SCRIPT")) -- mpv has already loaded it
local last_file, folder_file = env("PS_LAST"), env("PS_FOLDER")
local source, recursive = env("PS_SOURCE"), env("PS_RECURSIVE")
local start_pos = tonumber(env("PS_START")) or 0
local loaded = false

local function write(file, text)
    local f = io.open(file .. ".tmp", "w")
    if not f then return end
    f:write(text)
    f:close()
    os.rename(file .. ".tmp", file)
end

local function save(track, pos)
    if not track then return end
    local entry = string.format("%s\n%d\n", track, math.floor(pos))
    write(last_file, entry .. source .. "\n" .. recursive .. "\n")
    if folder_file ~= "" then write(folder_file, entry) end
end

local function save_current()
    local pos = mp.get_property_number("time-pos")
    if loaded and pos then save(mp.get_property("path"), pos) end
end

-- Apply the resume position to the first track only
mp.add_hook("on_load", 50, function()
    if start_pos > 0 then
        mp.set_property("file-local-options/start", tostring(start_pos))
        start_pos = 0
    end
end)

mp.register_event("file-loaded", function()
    loaded = true
    save_current()
end)

mp.add_periodic_timer(5, save_current)
mp.observe_property("pause", "bool", save_current)

mp.add_hook("on_unload", 50, function()
    save_current()
    loaded = false
end)

-- When the last track finishes, the next run starts from the top
mp.register_event("end-file", function(event)
    local count = mp.get_property_number("playlist-count", 0)
    local last_id = mp.get_property_number("playlist/" .. (count - 1) .. "/id")
    if event.reason == "eof" and event.playlist_entry_id == last_id then
        save(mp.get_property("playlist/0/filename"), 0)
    end
end)
EOF

# 4. Play the whole queue in one mpv instance. exec replaces this shell, so
#    Ctrl+C, kill and closing the terminal all reach mpv directly.
export PS_LAST="$LAST_STATE_FILE" PS_FOLDER="$FOLDER_STATE_FILE" \
    PS_SOURCE="$SOURCE" PS_RECURSIVE="$recursive" PS_START="$START_POS" \
    PS_SCRIPT="$LUA_SCRIPT"
# shellcheck disable=SC2016  # ${...} is expanded by mpv, not the shell
exec mpv --msg-level=cplayer=warn --no-video --no-resume-playback --loop-file="$loop" --script="$LUA_SCRIPT" \
    --term-playing-msg='[${playlist-pos-1}/${playlist-count}] Playing: ${path}' \
    --playlist-start="$START_INDEX" -- "${QUEUE[@]}"
