# shellcheck shell=bash
# =============================================================================
# Single source of truth for what setup.sh can install and link.
# Sourced by setup.sh. Edit this file to add or change an item.
#
# Profiles: "local" (workstation with a desktop) and "server" (HPC login node,
# usually no sudo). Every install method below works without sudo.
# =============================================================================

# -----------------------------------------------------------------------------
# TOOLS: programs to install.
#   id|check|method|spec|profiles|description
#
#   check     command name (tested with `command -v`), or a path that starts
#             with ~ or / (tested with `test -e`). A tool that passes the check
#             counts as installed and is skipped.
#   method    pixi : spec = conda-forge package names, installed with
#                    `pixi global install` into ~/.pixi/bin.
#             fn   : spec = function in this file, runs before stowing.
#             post : spec = function in this file, runs after stowing.
#   profiles  letters of the profiles that select the tool by default:
#             l = local, s = server, - = off by default.
# -----------------------------------------------------------------------------
TOOLS=(
"stow|stow|fn|install_stow|ls|GNU Stow (required to link configs)"
"git|git|pixi|git git-lfs|ls|Git and Git LFS"
"gh|gh|pixi|gh|ls|GitHub CLI"
"zsh|zsh|pixi|zsh|ls|Zsh"
"starship|starship|pixi|starship|ls|Starship prompt"
"tmux|tmux|pixi|tmux|ls|Terminal multiplexer"
"vim|vim|pixi|vim|ls|Vim"
"btop|btop|pixi|btop|ls|System monitor"
"yazi|yazi|pixi|yazi|ls|File manager"
"uv|uv|pixi|uv|ls|Python package and venv manager"
"ohmyzsh|~/.oh-my-zsh|fn|install_ohmyzsh|ls|Oh My Zsh with autosuggestions and syntax highlighting"
"tpm|~/.tmux/plugins/tpm|post|install_tpm|ls|Tmux Plugin Manager and the plugins in tmux.conf"
"vimplug|~/.vim/autoload/plug.vim|post|install_vimplug|ls|vim-plug and the plugins in vimrc"
"nvm|~/.nvm|fn|install_nvm|-|nvm (Node.js version manager)"
"bun|bun|pixi|bun|-|Bun JavaScript runtime"
"pnpm|pnpm|pixi|pnpm|-|pnpm package manager"
"rustup|~/.cargo/bin/rustup|fn|install_rustup|-|Rust toolchain via rustup"
)

# -----------------------------------------------------------------------------
# STOW: description and defaults for each stow package (top-level directory).
#   package|profiles|needs|description
#
#   needs     space-separated. A TOOLS id warns when that tool is neither
#             installed nor selected. `sys:<name>` marks a program that this
#             script cannot install without root; install it with the system
#             package manager.
#
# A directory that is missing here still shows up in the menu, off by default,
# so a new package is never silently skipped. Directories without tracked
# files (for example an empty ssh/) are hidden.
# -----------------------------------------------------------------------------
STOW_META=(
"agent|ls||Shared global AGENTS.md (~/.agent)"
"agents|ls||Cross-agent skills (~/.agents plus links into ~/.claude, ~/.codex, and ~/.gemini)"
"bash|ls||bashrc and profile (machine settings go in ~/.bashrc.local)"
"claude|ls||Claude Code settings and statusline"
"condarc|ls||conda channels and priority"
"gemini|ls||Antigravity (agy) global rules"
"gh|ls|gh|GitHub CLI config"
"git|ls|git|Git config and commit template"
"herdr|ls||herdr config"
"kitty|l|sys:kitty|Kitty terminal config"
"opencode|ls||opencode config"
"pi|ls||pi coding agent config and extensions"
"ssh|l||SSH client config (local file only, not tracked)"
"starship|ls|starship|Starship prompt config"
"t3code|ls||T3 Code keybindings"
"tmux|ls|tmux tpm|Tmux config"
"vim|ls|vim|Vim config"
"yazi|ls|yazi|Yazi config and plugins"
"zsh|ls|zsh ohmyzsh starship|Zsh env and zshrc"
)

# Top-level directories that are never stow packages.
STOW_EXCLUDE=(setup node_modules)

# -----------------------------------------------------------------------------
# DIR_LINKS: directories that are linked as a whole instead of file by file.
#   package:path-under-HOME
#
# Each path must also be excluded from stow in the package's .stow-local-ignore.
# claude-hud opens config.json with O_NOFOLLOW, so the file itself must not be
# a symlink; a symlinked parent directory is fine.
# -----------------------------------------------------------------------------
DIR_LINKS=(
"claude:.claude/plugins/claude-hud"
)

# -----------------------------------------------------------------------------
# LEGACY_LINKS: the home-directory config path, for programs that are too old to
# read the ~/.config path that the package links.
#   package|legacy path|linked path|check function
#
# The check function tests the program on PATH: 0 = it reads the linked path,
# 1 = it does not, 2 = the program is missing (nothing changes). When the program
# reads the linked path, the legacy path must not exist: tmux 3.2 and newer loads
# both files, so the config would load twice. Otherwise setup.sh links the legacy
# path to the linked path. A real file at the legacy path moves to the backup
# directory in both cases.
# -----------------------------------------------------------------------------
LEGACY_LINKS=(
"vim|.vimrc|.config/vim/vimrc|vim_reads_xdg"
"tmux|.tmux.conf|.config/tmux/tmux.conf|tmux_reads_xdg"
)

# Vim reads ~/.config/vim/vimrc from 9.1.0327 on.
vim_reads_xdg() {
    have vim || return 2
    vim -Nu NONE -i NONE -es -c 'if has("patch-9.1.0327") | qall! | else | cquit! | endif' \
        </dev/null >/dev/null 2>&1
}

# tmux reads ~/.config/tmux/tmux.conf from 3.2 on. `tmux -V` prints for example
# "tmux 3.0a" or "tmux next-3.6".
tmux_reads_xdg() {
    have tmux || return 2
    local major minor
    read -r major minor < <(tmux -V | sed -En 's/^tmux [^0-9]*([0-9]+)\.([0-9]+).*/\1 \2/p')
    [[ -n ${major:-} ]] || return 1
    (( major > 3 || (major == 3 && minor >= 2) ))
}

# Extra files that override a linked config when they exist. --status reports
# them; setup.sh does not move them, because they can hold settings that are
# not in the repo.
#   package|path under HOME|what it overrides
SHADOWS=(
"git|.gitconfig|~/.config/git/config (git reads ~/.gitconfig later, so its values win)"
)

# =============================================================================
# Installer functions (used by `fn` and `post` methods above).
# They rely on helpers from setup/lib.sh: run, clone, fetch, info, warn.
# =============================================================================

install_ohmyzsh() {
    # A plain clone: the official installer would overwrite ~/.zshrc, which is
    # a symlink into this repo.
    clone https://github.com/ohmyzsh/ohmyzsh "$HOME/.oh-my-zsh" || return 1
    local custom="$HOME/.oh-my-zsh/custom/plugins"
    clone https://github.com/zsh-users/zsh-autosuggestions "$custom/zsh-autosuggestions" || return 1
    clone https://github.com/zsh-users/zsh-syntax-highlighting "$custom/zsh-syntax-highlighting" || return 1
}

# tmux.conf loads ~/.tmux/plugins/tpm/tpm, so TPM must live there.
# TPM's install script reads TMUX_PLUGIN_MANAGER_PATH from a running tmux server
# that has loaded tmux.conf. A private server (own TMUX_TMPDIR) provides that
# without touching the user's own tmux sessions.
install_tpm() {
    local dir="$HOME/.tmux/plugins/tpm"
    local conf="$HOME/.config/tmux/tmux.conf"
    clone https://github.com/tmux-plugins/tpm "$dir" || return 1
    if ${DRY_RUN:-false}; then
        printf '  + (private tmux server) %s\n' "$dir/bin/install_plugins"
        return 0
    fi
    if ! have tmux || [[ ! -f $conf ]]; then
        warn "Skipping TPM plugins (tmux or $conf missing); press prefix + I inside tmux later"
        return 0
    fi
    local tmp rc=0
    tmp=$(mktemp -d)
    env -u TMUX TMUX_TMPDIR="$tmp" tmux -f "$conf" new-session -d -s tpm-setup \
        && env -u TMUX TMUX_TMPDIR="$tmp" "$dir/bin/install_plugins" || rc=$?
    env -u TMUX TMUX_TMPDIR="$tmp" tmux kill-server 2>/dev/null
    rm -rf "$tmp"
    (( rc == 0 )) || warn "TPM plugin install failed; press prefix + I inside tmux"
    return 0
}

# Plain clone: the official installer edits shell rc files.
# conda-forge builds stow for linux-64 only. On other platforms (for example
# aarch64), build the GNU release into ~/.local. stow is a Perl program, so the
# build needs perl and make, and no compiler.
STOW_VERSION=2.4.1
install_stow() {
    if [[ $(uname -m) == x86_64 ]]; then
        ensure_pixi && run pixi global install stow
        return
    fi
    if ! have perl || ! have make; then
        error "conda-forge has no stow for $(uname -m), and the source build needs perl and make. Install stow with the system package manager."
        return 1
    fi
    local url="https://ftp.gnu.org/gnu/stow/stow-$STOW_VERSION.tar.gz" tmp rc=0
    if ${DRY_RUN:-false}; then
        printf '  + fetch %s | tar -xz, then ./configure --prefix=%s && make install\n' "$url" "$HOME/.local"
        return 0
    fi
    tmp=$(mktemp -d) || return 1
    # configure output is hidden: it warns that Test::Output is missing, and only
    # the test suite of stow needs that module.
    fetch "$url" | tar -xz -C "$tmp" \
        && (cd "$tmp/stow-$STOW_VERSION" && ./configure --prefix="$HOME/.local" >/dev/null 2>&1 && make install >/dev/null) \
        || rc=$?
    rm -rf "$tmp"
    return $rc
}

# vim-plug goes into ~/.vim on every host (vimrc puts ~/.vim on 'runtimepath').
# PlugInstall runs headless with the linked vimrc.
install_vimplug() {
    local plug="$HOME/.vim/autoload/plug.vim"
    local vimrc="$HOME/.config/vim/vimrc"
    if [[ ! -f $plug ]]; then
        if ${DRY_RUN:-false}; then
            printf '  + fetch vim-plug into %s\n' "$plug"
        else
            mkdir -p "$(dirname "$plug")"
            fetch https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim >"$plug.tmp" \
                && mv "$plug.tmp" "$plug" || { rm -f "$plug.tmp"; return 1; }
        fi
    fi
    if ! have vim || [[ ! -f $vimrc ]]; then
        warn "Skipping vim plugins (vim or $vimrc missing); run :PlugInstall inside vim later"
        return 0
    fi
    if ${DRY_RUN:-false}; then
        printf '  + vim -es -c "PlugInstall --sync" (vimrc: %s)\n' "$vimrc"
        return 0
    fi
    vim -Nu "$vimrc" -i NONE -es -c 'PlugInstall --sync' -c 'qall!' </dev/null >/dev/null 2>&1 \
        || warn "vim plugin install failed; run :PlugInstall inside vim"
    return 0
}

install_nvm() {
    clone https://github.com/nvm-sh/nvm "$HOME/.nvm" || return 1
    info "nvm installed. Run 'nvm install --lts' in a new shell to get Node.js."
}

install_rustup() {
    pipe_to_sh https://sh.rustup.rs -y --no-modify-path
}
