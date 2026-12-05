#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname -- "${BASH_SOURCE[0]}")/.."

scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
export HOME="$scratch/home" PATH=/usr/bin:/bin SHELL=/bin/sh TERM=xterm
export XDG_CONFIG_HOME="$HOME/.config"
unset DISPLAY WAYLAND_DISPLAY SSH_CONNECTION SSH_CLIENT SSH_TTY ZDOTDIR
unset CONDA_PREFIX CONDA_SHLVL PIXI_HOME
mkdir "$HOME"

for option in --profile --tools --stow; do
    if ./setup.sh --dry-run -y "$option" >"$scratch/log" 2>&1; then
        printf 'Accepted missing argument for %s\n' "$option" >&2
        exit 1
    fi
    grep -F -- "$option requires a value" "$scratch/log"
done

./setup.sh -y --dry-run --profile server >"$scratch/log"
grep -F 'Dry run: no changes' "$scratch/log"
[[ -z $(ls -A "$HOME") ]]

mkdir -p "$HOME/.local/bin"
# Fail the test if an interactive dry run attempts a network download.
cat > "$HOME/.local/bin/curl" <<'SH'
#!/bin/sh
touch "$HOME/unexpected-download"
exit 1
SH
chmod +x "$HOME/.local/bin/curl"
printf '\nn\n\nn\n\n' | script -eqc './setup.sh --dry-run' /dev/null >"$scratch/log"
grep -F 'Nothing to do' "$scratch/log"
[[ ! -e $HOME/unexpected-download && ! -e $HOME/.local/bin/gum ]]
[[ ! -e $HOME/.dotfiles-backup ]]

setup_profile() {
    ./setup.sh -y --dry-run --tools none --stow none "$@"
}
DISPLAY=:0 setup_profile | grep -F 'Profile: local'
DISPLAY=localhost:10 SSH_CONNECTION=connection setup_profile | grep -F 'Profile: server'
SSH_CONNECTION=connection setup_profile --profile local | grep -F 'Profile: local'

printf 'blocking file\n' > "$HOME/.config"
if ./setup.sh -y --tools none --stow git >"$scratch/log" 2>&1; then
    echo 'Stowed through a regular file' >&2
    exit 1
fi
grep -F "$HOME/.config blocks git" "$scratch/log"
grep -Fx 'blocking file' "$HOME/.config"
rm -- "$HOME/.config"

mkdir -p "$scratch/external/git"
printf 'original config\n' > "$scratch/external/git/config"
ln -s "$scratch/external" "$HOME/.config"
if ./setup.sh -y --tools none --stow git >"$scratch/log" 2>&1; then
    echo 'Stowed through an external directory link' >&2
    exit 1
fi
grep -F "$HOME/.config blocks git" "$scratch/log"
grep -Fx 'original config' "$scratch/external/git/config"
[[ ! -e $HOME/.dotfiles-backup ]]
rm -- "$HOME/.config"

mkdir -p "$HOME/.config/git"
cp "$scratch/external/git/config" "$HOME/.config/git/config"
./setup.sh -y --tools none --stow git
[[ -L $HOME/.config/git/config ]]
./setup.sh -y --tools none --stow git --unstow
[[ ! -e $HOME/.config/git/config ]]
grep -Fx 'original config' "$HOME"/.dotfiles-backup/*/.config/git/config

# Check the Bash command guard and inherited tool precedence in both shells.
cp bash/.bashrc "$HOME/.bashrc"
cp zsh/.zshenv "$HOME/.zshenv"
mkdir -p "$scratch/active/bin" "$HOME/.pixi/bin"
test_path="$scratch/active/bin:/usr/bin:/bin"
PATH="$test_path" bash -ic 'printf "%s\n" "$PATH"' >"$scratch/log"
grep -F "$scratch/active/bin:$HOME/.pixi/bin:$HOME/.local/bin:" "$scratch/log"
PATH="$test_path" zsh -c 'zsh -c "print -r -- \$PATH"' >"$scratch/log"
grep -Fx "$scratch/active/bin:$HOME/.pixi/bin:$HOME/.local/bin:/usr/bin:/bin:/usr/local/bin" "$scratch/log"

# Stand-ins make the interactive handoff test independent of pixi downloads.
mkdir -p "$HOME/.pixi/envs/zsh/bin"
ln -s "$(command -v zsh)" "$HOME/.pixi/envs/zsh/bin/zsh"
cat > "$HOME/.pixi/bin/zsh" <<'SH'
#!/bin/sh
touch "$HOME/unexpected-trampoline"
exit 1
SH
chmod +x "$HOME/.pixi/bin/zsh"
cat > "$HOME/.zshrc" <<'ZSH'
print -r -- "handoff:$SHELL:$CONDA_PREFIX:$CONDA_SHLVL"
exit
ZSH
CONDA_PREFIX="$scratch/active" CONDA_SHLVL=1 script -eqc 'bash -i' /dev/null </dev/null >"$scratch/log"
grep -F "handoff:$HOME/.pixi/envs/zsh/bin/zsh:$scratch/active:1" "$scratch/log"
rm -- "$HOME/.pixi/envs/zsh/bin/zsh"
CONDA_PREFIX="$scratch/active" CONDA_SHLVL=1 script -eqc 'bash -i' /dev/null </dev/null >"$scratch/log"
grep -E "handoff:/(usr/)?(local/)?bin/zsh:$scratch/active:1" "$scratch/log"
[[ ! -e $HOME/unexpected-trampoline ]]
