# ~/scripts

> Bash scripts and aliases that make my laptop feel a little more like home.

A personal collection of shell utilities, shortcuts, and periodic quality-of-life automations.

> [!Warning] IMPORTANT NOTE
> My device currently runs on Fedora Linux - up to date - so this is where the scripts are practically tested. Most of them should work on any Linux distro or macOS; just remember to consider this note when problems arise on you local device. 

## 📂 Structure

```text
~/scripts/
├── aliases.sh        # Shell aliases sourced by ~/.bashrc or ~/.zshrc
└── # folder for each script category
```
check this [markdown file](./CURRENT_SCRIPTS.md) for a list of all scripts and their descriptions.

## 🚀 Setup on a New Machine

1. **Clone the repository into your home directory:**

2. **Make scripts executable:**
```bash
find ~/scripts -type f -name "*.sh" -exec chmod +x {} +
```

3. **Add to your shell config (`~/.bashrc` or `~/.zshrc`):**
```bash
# Add ~/scripts to PATH
export PATH="$HOME/scripts:$PATH"

# Load custom aliases
if [ -f "$HOME/scripts/aliases.sh" ]; then
    source "$HOME/scripts/aliases.sh"
fi
```

4. **Reload your shell:**
```bash
source ~/.bashrc  # or source ~/.zshrc
```
