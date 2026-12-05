# ~/.bashrc: executed by bash(1) for non-login shells.
# see /usr/share/doc/bash/examples/startup-files (in the package bash-doc)
# for examples

# T3 Code: no analytics or relay traces. Set before the interactive guard so that
# the server that T3 starts over ssh inherits it.
export T3CODE_TELEMETRY_ENABLED=false
export T3CODE_OTEL_SDK_DISABLED=true

# PATH for each bash, also the non-interactive ones (`ssh host cmd`, scp, rsync,
# editor servers). These lines print nothing. A directory that is already on
# PATH keeps its position, so a nested bash does not add it again.
_path_prepend() {
    [ -d "$1" ] || return 0
    case ":$PATH:" in *":$1:"*) ;; *) PATH="$1:$PATH" ;; esac
}
_path_prepend "$HOME/.cargo/bin"
_path_prepend "$HOME/.opencode/bin"
_path_prepend "$HOME/.local/bin"
_path_prepend "$HOME/.pixi/bin"
export PATH

# Secrets (not tracked): `export NAME=value` lines in ~/secrets.sh, shared with
# zsh. Also read by non-interactive bash, like zsh reads it from .zshenv.
[ -f "$HOME/secrets.sh" ] && . "$HOME/secrets.sh"

# If not running interactively, don't do anything
case $- in
    *i*) ;;
      *) return;;
esac

# --- Environment ---------------------------------------------------------------
# Set before the hand-over to zsh below, so that zsh inherits it.
_path_prepend /usr/local/texlive/2025/bin/x86_64-linux

# T3 Code CLI (picks the newest installed runtime version)
_t3_dir=$(ls -d "$HOME"/.t3/runtime/versions/*/ 2>/dev/null | sort -V | tail -n1)
[ -n "$_t3_dir" ] && _path_prepend "${_t3_dir%/}"
unset _t3_dir

# Machine-specific settings (not tracked). On a host that hands over to zsh, only
# exported variables reach zsh: put functions, aliases and conda or mamba init
# in ~/.zshrc.local instead.
[ -f "$HOME/.bashrc.local" ] && . "$HOME/.bashrc.local"

# Hosts where chsh is not available: an interactive bash hands over to the zsh
# from pixi. This covers ssh logins, editor terminals and `srun --pty bash`.
# bash stays in these cases:
#   - `bash -ic <command>`: exec would drop the command (editor servers read the
#     environment this way).
#   - stdin or stdout is not a terminal.
#   - zsh started this bash.
#   - zsh does not run (broken pixi environment): the login must not end here.
#   - ~/.no-zsh exists. To get a bash on a host: `ssh -t <host> bash --norc`,
#     or `ssh <host> touch .no-zsh`.
if [ -z "${BASH_EXECUTION_STRING:-}" ] && [ -t 0 ] && [ -t 1 ] \
    && [ -x "$HOME/.pixi/bin/zsh" ] && [ ! -e "$HOME/.no-zsh" ]; then
    case "$(cat "/proc/$PPID/comm" 2>/dev/null)" in
        zsh*) ;;
        *)
            if "$HOME/.pixi/bin/zsh" -fc exit 2>/dev/null; then
                export SHELL="$HOME/.pixi/bin/zsh"
                exec "$SHELL" -l
            fi
            echo "bashrc: $HOME/.pixi/bin/zsh does not run, staying in bash" >&2
            ;;
    esac
fi

# --- Interactive bash ----------------------------------------------------------
# don't put duplicate lines or lines starting with space in the history.
# See bash(1) for more options
HISTCONTROL=ignoreboth

# append to the history file, don't overwrite it
shopt -s histappend

# for setting history length see HISTSIZE and HISTFILESIZE in bash(1)
HISTSIZE=1000
HISTFILESIZE=2000

# check the window size after each command and, if necessary,
# update the values of LINES and COLUMNS.
shopt -s checkwinsize

# If set, the pattern "**" used in a pathname expansion context will
# match all files and zero or more directories and subdirectories.
#shopt -s globstar

# make less more friendly for non-text input files, see lesspipe(1)
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

# set variable identifying the chroot you work in (used in the prompt below)
if [ -z "${debian_chroot:-}" ] && [ -r /etc/debian_chroot ]; then
    debian_chroot=$(cat /etc/debian_chroot)
fi

# set a fancy prompt (non-color, unless we know we "want" color)
case "$TERM" in
    xterm-color|*-256color) color_prompt=yes;;
esac

# uncomment for a colored prompt, if the terminal has the capability; turned
# off by default to not distract the user: the focus in a terminal window
# should be on the output of commands, not on the prompt
#force_color_prompt=yes

if [ -n "$force_color_prompt" ]; then
    if [ -x /usr/bin/tput ] && tput setaf 1 >&/dev/null; then
	# We have color support; assume it's compliant with Ecma-48
	# (ISO/IEC-6429). (Lack of such support is extremely rare, and such
	# a case would tend to support setf rather than setaf.)
	color_prompt=yes
    else
	color_prompt=
    fi
fi

if [ "$color_prompt" = yes ]; then
    PS1='${debian_chroot:+($debian_chroot)}\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
else
    PS1='${debian_chroot:+($debian_chroot)}\u@\h:\w\$ '
fi
unset color_prompt force_color_prompt

# If this is an xterm set the title to user@host:dir
case "$TERM" in
xterm*|rxvt*)
    PS1="\[\e]0;${debian_chroot:+($debian_chroot)}\u@\h: \w\a\]$PS1"
    ;;
*)
    ;;
esac

# enable color support of ls and also add handy aliases
if [ -x /usr/bin/dircolors ]; then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
    alias ls='ls --color=auto'
    #alias dir='dir --color=auto'
    #alias vdir='vdir --color=auto'

    alias grep='grep --color=auto'
    alias fgrep='fgrep --color=auto'
    alias egrep='egrep --color=auto'
fi

# colored GCC warnings and errors
#export GCC_COLORS='error=01;31:warning=01;35:note=01;36:caret=01;32:locus=01:quote=01'

# some more ls aliases
alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'

# Add an "alert" alias for long running commands.  Use like so:
#   sleep 10; alert
alias alert='notify-send --urgency=low -i "$([ $? = 0 ] && echo terminal || echo error)" "$(history|tail -n1|sed -e '\''s/^\s*[0-9]\+\s*//;s/[;&|]\s*alert$//'\'')"'

# Alias definitions.
# You may want to put all your additions into a separate file like
# ~/.bash_aliases, instead of adding them here directly.
# See /usr/share/doc/bash-doc/examples in the bash-doc package.

if [ -f ~/.bash_aliases ]; then
    . ~/.bash_aliases
fi

# enable programmable completion features (you don't need to enable
# this, if it's already enabled in /etc/bash.bashrc and /etc/profile
# sources /etc/bash.bashrc).
if ! shopt -oq posix; then
  if [ -f /usr/share/bash-completion/bash_completion ]; then
    . /usr/share/bash-completion/bash_completion
  elif [ -f /etc/bash_completion ]; then
    . /etc/bash_completion
  fi
fi

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

# mdcat: page through lessi (pager with sixel/kitty image support).
# mdcat drops images when it pages itself, so `mdcat -p` instead renders on a
# pseudo-terminal and pipes into lessi. Override the image protocol with
# MDCAT_IMAGE_PROTOCOL=kitty|sixel|none.
export MDCAT_PAGER="lessi -R"
mdcat() {
    local a page=0 args=()
    for a in "$@"; do
        case "$a" in -p|--paginate) page=1 ;; *) args+=("$a") ;; esac
    done
    [ "$page" = 1 ] && [ -t 1 ] || { command mdcat "$@"; return; }
    local proto="${MDCAT_IMAGE_PROTOCOL:-}"
    if [ -z "$proto" ]; then
        case "$TERM:$TERM_PROGRAM" in
            *kitty*|*ghostty*|*WezTerm*) proto=kitty ;;
            *) proto=sixel ;;
        esac
    fi
    script -qec "$(printf '%q ' command mdcat --theme dark --columns "${COLUMNS:-$(tput cols)}" --image-protocol "$proto" "${args[@]}")" /dev/null </dev/null \
        | tr -d '\r' | lessi -R
}
alias mdless='mdcat -p'
