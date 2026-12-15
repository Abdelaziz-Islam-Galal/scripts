# ~/scripts

> Bash scripts and aliases that make my laptop feel a little more like home.

[![CI](https://github.com/Abdelaziz-Islam-Galal/scripts/actions/workflows/ci.yml/badge.svg)](https://github.com/Abdelaziz-Islam-Galal/scripts/actions/workflows/ci.yml)

A small collection of shell utilities. Each one lives in its own folder with its own README. It is plain Bash: no installer, no background services, and no changes to your `PATH`.

## 🧰 Scripts

| Alias    | What it does                                                                         | Details                                |
| -------- | ------------------------------------------------------------------------------------ | -------------------------------------- |
| `noise`  | Plays white, pink, brown, blue, violet or velvet noise through FFmpeg's `ffplay`.    | [noise/README.md](./noise/README.md)   |
| `psound` | Plays a folder of audio files in order with `mpv`, and remembers where you stopped.  | [playsound/README.md](./playsound/README.md) |

See [CURRENT_SCRIPTS.md](./CURRENT_SCRIPTS.md) for the same list with a short description of each.

## 📋 Requirements

- Linux with the GNU tools and Bash 4.4 or newer
- Whatever each script needs on top of that (for example `ffplay` or `mpv`), listed in its own README

> [!NOTE]
> The scripts are developed on an up-to-date Fedora Linux machine, and the tests run on Ubuntu in CI. macOS and the BSDs have not been tested and are not supported yet: macOS ships Bash 3.2, and `playsound` relies on GNU-only options of `find`, `realpath` and `mktemp`. Patches that improve portability are welcome, see [CONTRIBUTING.md](./CONTRIBUTING.md).

## 🚀 Install

1. **Clone the repository anywhere you like:**

   ```bash
   git clone https://github.com/Abdelaziz-Islam-Galal/scripts.git ~/scripts
   ```

2. **Source `aliases.sh` from your shell config** (`~/.bashrc` or `~/.zshrc`):

   ```bash
   echo 'source ~/scripts/aliases.sh' >> ~/.bashrc   # or ~/.zshrc
   ```

3. **Open a new terminal** (or run `source ~/.bashrc`). The `noise` and `psound` commands now exist.

> [!IMPORTANT]
> Step 2 adds a line to your shell configuration, and the aliases then exist in every new terminal. Please check `aliases.sh` before you source it. It is short, and it only defines aliases.

### What it touches

- **Your shell:** only the aliases defined in [`aliases.sh`](./aliases.sh). Nothing is added to `PATH`.
- **Your files:** the scripts remember settings and playback positions under `${XDG_STATE_HOME:-~/.local/state}/<script name>/`. Nothing is written into the cloned folder.
- **Name clashes:** if an alias clashes with a command you already use, rename or comment out its line in `aliases.sh`. You can also skip `aliases.sh` entirely and run a script by its path, for example `~/scripts/noise/noise.sh`.

### Update and uninstall

- **Update:** `git -C ~/scripts pull`
- **Uninstall:** remove the `source` line from your shell config, delete the cloned folder, and delete the state folders under `~/.local/state/` (`noise` and `playsound`).

## 📂 Structure

```text
scripts/
├── aliases.sh          # defines the shortcuts; source it from your shell config
├── noise/              # one folder per script: <name>.sh and README.md
├── playsound/
├── tests/              # automated tests (bats)
├── CURRENT_SCRIPTS.md  # index of all scripts
└── CONTRIBUTING.md     # how to report bugs, send fixes, or add a script
```

## 🤝 Contributing

Bug reports, fixes and new scripts are welcome. [CONTRIBUTING.md](./CONTRIBUTING.md) explains how to run the tests and what a new script needs. To run the tests:

```bash
bats tests/
```

## 📄 License

[BSD 3-Clause](./LICENSE)
