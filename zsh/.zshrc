# --- oh-my-zsh ---------------------------------------------------------------
export ZSH="$HOME/.oh-my-zsh"
# starship draws the prompt; the oh-my-zsh theme is the fallback without it.
(( $+commands[starship] )) && ZSH_THEME="" || ZSH_THEME="robbyrussell"
plugins=(
    git
    zsh-autosuggestions
    zsh-syntax-highlighting
)
[ -s "$ZSH/oh-my-zsh.sh" ] && source "$ZSH/oh-my-zsh.sh"

# PATH: ~/.pixi/bin, ~/.local/bin and ~/.cargo/bin are set in .zshenv, which also
# defines path_add (prepend a directory if it exists and is not on PATH yet).
export MANPAGER="vim -M +MANPAGER -"
path_add /usr/local/texlive/2025/bin/x86_64-linux

# nvm: loaded on first use, because nvm.sh adds about 0.2 s to each shell start.
# The default node (alias/default, else the newest installed) goes on PATH now,
# so node, npm and npx work without nvm.
export NVM_DIR="$HOME/.nvm"
if [ -s "$NVM_DIR/nvm.sh" ]; then
  () {
    local want= ; local -a d
    [ -r "$NVM_DIR/alias/default" ] && want=$(<"$NVM_DIR/alias/default")
    d=("$NVM_DIR"/versions/node/v${want#v}*(N/n))
    (( $#d )) || d=("$NVM_DIR"/versions/node/*(N/n))
    (( $#d )) && path_add $d[-1]/bin
  }
  nvm() {
    unfunction nvm
    . "$NVM_DIR/nvm.sh"
    [ -s "$NVM_DIR/bash_completion" ] && . "$NVM_DIR/bash_completion"
    nvm "$@"
  }
fi

# opencode
path_add "$HOME/.opencode/bin"

# Starship prompt
(( $+commands[starship] )) && eval "$(starship init zsh)"

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
path_add "$BUN_INSTALL/bin"

# go
[[ -d /usr/local/go/bin ]] && path+=(/usr/local/go/bin)

# --- ssh -------------------------------------------------------------------
# Plain ssh is the default. kitten ssh runs its bootstrap as a command, and sshd
# only prints the MOTD for interactive sessions -- so kitten ssh loses the banner.
# Remotes get xterm-kitty via kitty-terminfo below; that terminfo carries Tc, so
# truecolor works without COLORTERM.
# kssh: use for hosts that don't have the terminfo installed yet.
alias kssh='kitten ssh'
alias ssh256='TERM=xterm-256color command ssh'

# Install kitty terminfo on a remote, once. Fixes plain ssh/scp/tmux.
#   usage: kitty-terminfo <ssh-host> [<remote-home>]
# RemoteCommand=none: hosts with a RemoteCommand in ~/.ssh/config would
#   otherwise ignore the command. <remote-home>: needed when the host's login
#   RemoteCommand overrides HOME (ncurses reads $HOME/.terminfo), e.g.
#   kitty-terminfo trdc01 /mnt/home/assume0701/torridfish
# The 78 -> x link: the ncurses from conda-forge (pixi) reads the hex layout
#   (78/xterm-kitty), the system ncurses reads the letter layout (x/xterm-kitty).
kitty-terminfo() {
  local host=$1 home=${2:-}
  infocmp -a xterm-kitty |
    command ssh -o RemoteCommand=none "$host" \
      "H=${home:-\$HOME}; mkdir -p \"\$H/.terminfo\" && tic -x -o \"\$H/.terminfo\" /dev/stdin && ln -sfn x \"\$H/.terminfo/78\""
}

rcopy() {
  # rcopy myhost ~/shots/foo.png
  # Not `local path`: zsh ties the path array to PATH.
  local host=$1 file=$2 mime
  mime=$(ssh "$host" "file -b --mime-type -- $file") || return
  ssh "$host" "cat -- $file" | wl-copy -t "$mime"
}

# pnpm
export PNPM_HOME="$HOME/.local/share/pnpm"
path_add "$PNPM_HOME"

# mdcat: use lessi (kitty-graphics-aware pager) so `mdcat -p` keeps inline images
export MDCAT_PAGER=lessi

# agy: auto-approve all tool permissions by default (use `command agy` to bypass)
alias agy='agy --dangerously-skip-permissions'

# Machine-specific settings (not tracked): conda or mamba init, aliases.
[ -f "$HOME/.zshrc.local" ] && . "$HOME/.zshrc.local"
