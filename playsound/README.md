# playsound

A Bash script that plays a folder of audio files in order using [mpv](https://mpv.io), starting from a file you choose if you like. It remembers where you stopped, so you can resume later.

## Features

- Plays a whole folder, optionally including subfolders
- Given one file, starts there and continues through the rest of its folder
- Resumes the last thing you played when run with no arguments
- Keeps a separate saved position for each folder
- Plays files in natural order (`2.mp3` comes before `10.mp3`)
- Prints the queue number and full path of each track

Supported extensions when scanning folders (any letter case): `mp3`, `flac`, `wav`, `ogg`, `opus`, `m4a`, `aac`, `wma`.

## Requirements

- Linux with Bash 4.4 or newer
- `mpv`, with Lua script support
- GNU `find`, `sort`, `realpath` and `mktemp`

## Usage

based on the aliases.sh:
```
psound [-r|--recurse] [-h|--help] [file_or_folder]
```

| Option            | Meaning                                                                                             |
| ----------------- | --------------------------------------------------------------------------------------------------- |
| `-r`, `--recurse` | Include subfolders. With no path, use the current folder.                                           |
| `-l`, `--loop`    | Repeat the current file until you quit. `<` and `>` still change tracks, and the new track repeats. |
| `-h`, `--help`    | Show the help text.                                                                                 |
| `--`              | End of options, for names that start with a dash.                                                   |

Options go before the path. Short options can be combined, so `-rl` means `-r -l`.

### Examples

| Command                         | Result                                                                  |
| ------------------------------- | ----------------------------------------------------------------------- |
| `playsound.sh ~/Music/song.mp3` | Plays `song.mp3` from the beginning, then the files after it in `Music` |
| `playsound.sh ~/Music`          | Plays the files directly in `Music`, resuming its saved position        |
| `playsound.sh -r ~/Music`       | Same, including subfolders                                              |
| `playsound.sh -r`               | Plays the current folder and its subfolders                             |
| `playsound.sh -l song.mp3`      | Repeats `song.mp3` until you press `>` or quit                          |
| `playsound.sh -rl ~/Music`      | Includes subfolders and repeats each track until you skip it            |
| `playsound.sh`                  | Resumes whatever you played last                                        |
| `playsound.sh -l song.mp3`      | Repeats `song.mp3`                                                      |
| `playsound.sh -l`               | Resumes the last track and repeats it                                   |

### Keys while playing

These are mpv's default keys. Your own mpv configuration can change them.

| Key              | Action                       |
| ---------------- | ---------------------------- |
| `Space`          | Pause or continue            |
| `Left` / `Right` | Seek backward or forward     |
| `<` / `>`        | Previous or next track       |
| `q` or `Ctrl+C`  | Stop (the position is saved) |

## How it works

1. **Choose the source.** The script takes the path you give, the current folder (`-r` with no path), or the source saved from the last run.
2. **Build the queue.** `find` collects the audio files and `sort -V` puts them in order. For a file, the queue is its folder (with `-r`, also the subfolders). A file with an unlisted extension is played on its own.
3. **Find the resume point.** It looks for the saved track in the queue. If found, playback starts at that track and second. If not (for example, the file was deleted), it starts from the first track.
4. **Track the position.** It writes a short Lua script to a temporary file. mpv runs it, and the Lua script deletes that file once loaded.
5. **Play.** `exec` replaces the shell with mpv, so `Ctrl+C`, `kill` and closing the terminal reach mpv directly. One mpv instance plays the whole queue.

The Lua script reads the real playback position from mpv and saves it when a track starts or changes, when you pause or continue, when you quit, and every 5 seconds.

When the last track finishes, the saved position goes back to the start of the first track. Playback does not wrap around to earlier tracks.

## Saved state

State files are stored in `~/scripts/playsound`. To use another folder, set `PLAYSOUND_STATE_DIR`:

```bash
PLAYSOUND_STATE_DIR=~/.local/state/playsound playsound.sh ~/Music
```

| File                       | Contents                                                                                         |
| -------------------------- | ------------------------------------------------------------------------------------------------ |
| `.playsound_state`         | The last thing played: track path, position in seconds, source path, recursive flag (`0` or `1`) |
| `.playsound_folder_<hash>` | One per folder: track path and position in seconds                                               |

`<hash>` is a checksum of the folder path, so moving or renaming a folder starts it fresh. A folder shares one saved position between normal and recursive mode.

To forget all saved positions, delete those files.

## Exit status

| Status | Meaning                                                               |
| ------ | --------------------------------------------------------------------- |
| `0`    | Playback finished, or you quit with `q`                               |
| `4`    | Stopped with `Ctrl+C` or `kill`                                       |
| Other  | An error, such as a missing file, an unknown option or an mpv failure |

The script's own error messages start with `Error:` or `Invalid option:`.