# Noise

A small interactive Bash script that plays generated noise using FFmpeg's [`anoisesrc`](https://ffmpeg.org/ffmpeg-filters.html#anoisesrc) filter via `ffplay`.

## Requirements

- `bash`
- `ffplay` (from FFmpeg)
- `awk` and `tr`
- An audio output device

> [!Note]
>  `velvet` noise and the `density` option require a recent FFmpeg build. Check support with:
>
> ```bash
> ffmpeg -h filter=anoisesrc
> ```

## Usage

From the `noise/` directory:

```bash
./noise.sh
```

Run without options for an interactive prompt.

### Command-line options

| Option | Description |
| --- | --- |
| `-h`, `--help` | Show help and exit |
| `-t`, `--table` | Show the noise colour table and exit |

## Interactive prompts

Press Enter to accept the default for any prompt.

| Prompt | Description | Default |
| --- | --- | --- |
| `amplitude` | Volume from `0.0` to `1.0` | `0.2` |
| `duration` | Length in seconds (e.g. `5` or `10.5`); leave blank to play until stopped | blank (until stopped) |
| `color` | Noise colour (see table below) | `brown` |
| `seed` | Non-negative integer for repeatable noise | blank (random) |
| `density` | Velvet-only density from `0.0` to `1.0` | `0.05` (prompted only for `velvet`) |

Color shortcuts: `w` (white), `p` (pink), `br` (brown), `bl` (blue), `vi` (violet), `ve` (velvet).

Press `Ctrl+C` to stop playback.

## Noise colours

| Colour | Sound | Best for |
| --- | --- | --- |
| `white` | Bright, equal energy everywhere | Masking speech, tinnitus, gear tests |
| `pink` | Softer highs, more natural | Sleep, general focus, calibration |
| `brown` | Deep rumble, strong bass | Focus, calming, blocking low hum |
| `blue` | Thin, sharp highs | Audio and dither testing |
| `violet` | Harsh, very high-pitched | High-pitch tinnitus masking, tests |
| `velvet` | Sparse random clicks | Audio research, reverb work |

## Example

```text
$ ./noise.sh
=== FFmpeg Noise Player ===
Press Enter to accept default values for any option.

Enter amplitude (0.0 - 1.0) (default: 0.2): 
Enter duration in seconds (e.g., 5, 10.5) (leave blank to play until stopped): 10
Shortcuts: white(w), pink(p), brown(br), blue(bl), violet(vi), velvet(ve)
Enter noise color (default: brown): pink
Enter PRNG seed integer (leave blank for random): 

Playing for 10 seconds...
ffplay -nodisp -autoexit -loglevel warning -f lavfi -i "anoisesrc=a=0.2:c=pink:d=10"
```
