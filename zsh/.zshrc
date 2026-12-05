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
# defines path_add (insert a missing directory before the system paths).
export MANPAGER="vim -M +MANPAGER -"
case ":$PATH:" in
    *"/texlive/"*"/bin/"*"-linux:"*|*"/texlive/"*"/bin/"*"-linux/:"*) ;;
    *)
        _texlive=(/usr/local/texlive/[0-9][0-9][0-9][0-9]/bin/"$CPUTYPE-linux"(N/))
        (( $#_texlive )) && path_add "$_texlive[-1]"
        unset _texlive
        ;;
esac

# T3 Code CLI (newest installed runtime).
_t3_versions=("$HOME"/.t3/runtime/versions/*(-/Nn))
(( $#_t3_versions )) && path_add "$_t3_versions[-1]"
unset _t3_versions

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

# Starship prompt
(( $+commands[starship] )) && eval "$(starship init zsh)"

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
path_add "$BUN_INSTALL/bin"

# go
path_add /usr/local/go/bin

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
#   kitty-terminfo <host> /mnt/home/<group>/<user>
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

export MDCAT_PAGER="lessi -R"
# Page through lessi with a PTY so mdcat retains terminal image support.
mdcat() {
    local arg page=0 options=1 proto cmd
    local -a args=()
    for arg in "$@"; do
        if [ "$options" = 1 ]; then
            case $arg in
                -p|--paginate) page=1; continue ;;
                --) options=0 ;;
            esac
        fi
        args+=("$arg")
    done
    if [ "$page" != 1 ] || [ ! -t 1 ] ||
        ! command -v lessi >/dev/null || ! command -v script >/dev/null; then
        command mdcat "$@"
        return
    fi
    proto="${MDCAT_IMAGE_PROTOCOL:-}"
    if [ -z "$proto" ]; then
        case "${TERM:-}:${TERM_PROGRAM:-}" in
            *kitty*|*ghostty*|*WezTerm*) proto=kitty ;;
            *) proto=sixel ;;
        esac
    fi
    cmd='exec mdcat'
    for arg in --theme dark --columns "${COLUMNS:-$(tput cols)}" --image-protocol "$proto" "${args[@]}"; do
        cmd+=" ${(qq)arg}"
    done
    SHELL=/bin/sh script -qec "$cmd" /dev/null </dev/null | tr -d '\r' | lessi -R
}
alias mdless='mdcat -p'

# agy: auto-approve all tool permissions by default (use `command agy` to bypass)
alias agy='agy --dangerously-skip-permissions'

# Machine-specific settings (not tracked): conda or mamba init, aliases.
[ -f "$HOME/.zshrc.local" ] && . "$HOME/.zshrc.local"
