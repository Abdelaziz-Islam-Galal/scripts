# noise

A Bash script that plays generated noise (white, pink, brown and others) through `ffplay`, using FFmpeg's `anoisesrc` filter. It works as an interactive prompt or as a one-line command, and it remembers your settings.

## Features

- Six noise colours: white, pink, brown, blue, violet, velvet
- Mono by default, with an optional stereo mode where each ear gets different noise, which sounds wider
- Fade-in at the start, and fade-out when you set a duration, so there are no sudden starts or clicks
- Durations like `90`, `30m` or `1.5h` (plain numbers are seconds, `m` is minutes, `h` is hours). `inf` means until you stop it.
- Settings are remembered between runs, and `-u` replays them without any prompts

## Requirements

- Bash 4 or newer, and `awk`
- `ffplay` (part of FFmpeg) and an audio output device
- Velvet noise and `--density` need a recent FFmpeg. Check with `ffmpeg -h filter=anoisesrc`.

## Usage

`aliases.sh` defines the `noise` command. You can also run `noise/noise.sh` directly.
```
noise [options]
```

With no options in a terminal, the script asks for each setting and shows the current value in `[brackets]`. Press Enter to keep it. With any option, it skips the prompts and plays straight away.

| Option                | Meaning                                                                                           | Default       |
| --------------------- | ------------------------------------------------------------------------------------------------- | ------------- |
| `-a`, `--amplitude N` | Volume, 0.0 to 1.0                                                                                | `0.2`         |
| `-d`, `--duration T`  | Seconds, or with a suffix: `90`, `10.5`, `30m`, `1.5h`. `inf` means until stopped.                | until stopped |
| `-c`, `--color NAME`  | `white`, `pink`, `brown`, `blue`, `violet`, `velvet` (shortcuts `w`, `p`, `br`, `bl`, `vi`, `ve`) | `brown`       |
| `-s`, `--seed N`      | Whole number for repeatable noise                                                                 | random        |
| `-D`, `--density N`   | Velvet only, 0.0 to 1.0                                                                           | `0.05`        |
| `-f`, `--fade N`      | Fade length in seconds, `0` turns it off                                                          | `3`           |
| `-m`, `--mono`        | One channel                                                                                       | mono          |
| `-S`, `--stereo`      | Two channels with different noise in each ear                                                     |               |
| `-u`, `--use-saved`   | Play now with the saved settings, without prompts                                                 |               |
| `-i`, `--interactive` | Ask for the settings even when options are given                                                  |               |
| `-n`, `--dry-run`     | Print the `ffplay` command and exit                                                               |               |
| `--no-save`           | Do not remember this run's settings                                                               |               |
| `--reset`             | Forget saved settings and use the built-in defaults                                               |               |
| `-t`, `--table`       | Show the colour table and exit                                                                    |               |
| `-h`, `--help`        | Show the help text and exit                                                                       |               |

Short options can be combined, and a value can be attached: `-Sc pink -a0.3` is the same as `-S -c pink -a 0.3`. Long options accept `--color=pink` or `--color pink`.

### Examples

| Command                     | Result                                           |
| --------------------------- | ------------------------------------------------ |
| `noise`                  | Asks for each setting                            |
| `noise -c pink`          | Pink noise until you stop it                     |
| `noise -c pink -d 30m`   | Pink noise for 30 minutes, fading out at the end |
| `noise -c w -a0.1`       | Quiet white noise                                |
| `noise -Sc pink`         | Pink noise in stereo                             |
| `noise -u`               | Repeats the last run as it was, no prompts       |
| `noise -u -d 1h`         | The saved settings, but for one hour             |
| `noise -c velvet -D 0.2` | Denser velvet noise                              |
| `noise -s 42 -d 10`      | The same 10 seconds every time                   |
| `noise -n -c pink`       | Show the command without playing                 |

Press `Ctrl+C` to stop.

## Remembered settings

After each run the script saves your amplitude, duration, colour, density, fade and mono or stereo choice, and uses them as the defaults next time. Options you give always win over saved values.

Running `noise` with no options in a terminal asks for each setting and shows the saved value as the default. Add `-u` (or `--use-saved`) to skip the questions and play with the saved settings straight away. If nothing has been saved yet, it uses the built-in defaults and says so. Because options override saved values, `-u -c white` plays the saved settings with white noise, and that change is saved too. The seed is never saved, so noise is random unless you ask otherwise. The seed used is printed at the start, so you can reuse a sound you liked with `-s`.

Settings are saved in `~/.local/state/noise/settings`, or in `$XDG_STATE_HOME/noise/settings` if you have set `XDG_STATE_HOME`. To use another folder, set `NOISE_STATE_DIR`. A damaged or invalid settings file is ignored.

## How it works

1. **Read the settings.** Built-in defaults come first, then saved settings, then your options.
2. **Check each value.** The script rejects bad input with a message, or re-asks in the prompts.
3. **Build one FFmpeg filter graph.** In stereo mode it looks like this:

   ```
   anoisesrc=a=0.2:c=brown:s=SEED:d=1800[l];
   anoisesrc=a=0.2:c=brown:s=SEED+1:d=1800[r];
   [l][r]join=inputs=2:channel_layout=stereo,
   afade=t=in:d=3,afade=t=out:st=1797:d=3
   ```

   Two noise sources with different seeds are joined into left and right channels. Mono, the default, uses just the first source. The fade-out is added only when you set a duration, and a short run gets a shorter fade, never more than half its length.
4. **Play it.** `ffplay -nodisp -autoexit` plays the graph directly, so nothing is written to disk. `--dry-run` prints this command.

## Noise colours

| Colour | Sound                           | Often used for                   |
| ------ | ------------------------------- | -------------------------------- |
| white  | Bright, equal energy everywhere | Masking speech, gear tests       |
| pink   | Softer highs, more natural      | Sleep, focus, calibration        |
| brown  | Deep rumble, strong bass        | Focus, calming, blocking low hum |
| blue   | Thin, sharp highs               | Audio and dither testing         |
| violet | Harsh, very high-pitched        | Testing, some tinnitus masking   |
| velvet | Sparse random clicks            | Audio research, reverb work      |

Start with a low amplitude, especially for blue and violet, which sound sharp at higher volumes.

## Exit status

| Status | Meaning                                                 |
| ------ | ------------------------------------------------------- |
| `0`    | Playback finished, or you stopped it with `Ctrl+C`      |
| `1`    | An error, such as an invalid option or missing `ffplay` |
| Other  | `ffplay`'s own exit status if it fails                  |
