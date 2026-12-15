# Contributing

Thanks for taking an interest in these scripts. Bug reports, fixes, documentation improvements and new scripts are all welcome.

## Reporting a bug or suggesting something

Open an issue and pick the matching template. For a bug, please include:

- the exact command you ran and what you expected
- what happened instead, including any error text
- your distro, your Bash version (`bash --version`) and the version of any tool involved (`mpv --version`, `ffplay -version`)

For a new script idea, open an issue first so we can agree that it fits before you spend time on it. A good fit is a small, self-contained shell utility that is useful on its own.

## Setting up

Fork and clone the repository, then install the two tools the checks use:

| Tool         | Fedora                       | Debian / Ubuntu               | Anywhere with Node |
| ------------ | ---------------------------- | ----------------------------- | ------------------ |
| `shellcheck` | `sudo dnf install ShellCheck` | `sudo apt install shellcheck` |                    |
| `bats`       | `sudo dnf install bats`      | `sudo apt install bats`       | `npm i -g bats`    |

`zsh` and `ffplay` (from FFmpeg) are optional. Tests that need a missing tool are skipped instead of failing.

You do not need `mpv`, an audio device, or `ffplay` to run the tests. The tests replace those programs with stubs.

## Before you open a pull request

Run both checks from the repository root. CI runs the same two commands.

```bash
shellcheck -x aliases.sh */*.sh tests/test_helper.bash
bats tests/
```

Then:

- Keep the pull request focused on one change, and explain *why* in the description.
- Add or update tests for any behaviour you change. A bug fix should come with a test that fails without the fix.
- Update the script's README if its options, requirements or behaviour changed.
- Use a short, imperative commit subject, such as `Fix resume when the saved track was deleted`.

By contributing you agree that your work is released under the repository's [BSD 3-Clause license](./LICENSE).

## Conventions for scripts

- Start with `#!/usr/bin/env bash` and a one-line comment saying what the script does. Use `set -uo pipefail`. Quote your variables.
- Support `-h` and `--help`.
- Report errors on stderr as `Error: <what went wrong>` and exit with a non-zero status.
- If you use Bash 4+ features, check the version at the top and exit with a clear message, so people on an old Bash do not get a cryptic failure.
- Check for required programs with `command -v` and say what to install when one is missing.
- **Never write into the repository folder or assume it lives at `~/scripts`.** Anyone can clone it anywhere. If a script needs to remember something, store it in `${XDG_STATE_HOME:-$HOME/.local/state}/<name>/` and let `<NAME>_STATE_DIR` override that folder, as `noise` and `playsound` do.
- Prefer portable commands. If you need a GNU-only option, say so in the script's README under Requirements.

## Adding a new script

Say the script is called `example`. The repository tests (`tests/repo.bats`) check each of these, so a missing piece shows up as a failing test with a clear message.

1. **`example/example.sh`**: the script, made executable with `chmod +x`.
2. **`example/README.md`**: follow the layout of the existing ones: a short summary, then Features, Requirements, Usage with examples, and where it stores data (if anywhere).
3. **An alias** in `aliases.sh`, with one line such as `_scripts_alias ex example/example.sh`.
4. **A listing** in both places, each linking to `./example/README.md`: a new row in the table in `README.md`, and a new section (plus its line in the contents list) in `CURRENT_SCRIPTS.md`.
5. **`tests/example.bats`**: tests for the script. Use `tests/test_helper.bash`, which gives every test a throwaway `HOME` and a `make_stub` function for replacing external programs. `tests/playsound.bats` is a good model for a script that calls another program.

## Good first contributions

- Make `playsound` work on macOS and the BSDs (it uses GNU `find -regextype`, `realpath -e` and `mktemp --suffix`).
- Test coverage for the Lua script that `playsound` hands to mpv. It currently needs a real mpv.
- Improve the documentation wherever something confused you.
