## What and why

<!-- What does this change, and why? Link the issue if there is one. -->

## Checklist

- [ ] `shellcheck -x aliases.sh */*.sh tests/test_helper.bash` is clean
- [ ] `bats tests/` passes
- [ ] I added or updated tests for the behaviour I changed
- [ ] I updated the README of any script whose options, requirements or behaviour changed
- [ ] For a new script: it has a README, an alias in `aliases.sh`, an entry in `README.md` and `CURRENT_SCRIPTS.md`, and a test file (`tests/repo.bats` checks this)
