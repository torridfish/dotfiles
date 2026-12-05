# ~/.bashrc: executed by bash(1) for non-login shells.
# see /usr/share/doc/bash/examples/startup-files (in the package bash-doc)
# for examples

# T3 Code: no analytics or relay traces. Set before the interactive guard so that
# the server that T3 starts over ssh inherits it.
export T3CODE_TELEMETRY_ENABLED=false
export T3CODE_OTEL_SDK_DISABLED=true

# Insert missing tool directories before the system paths. Inherited entries
# (including modules and active environments) keep their relative order.
_path_add() {
    local dir=$1 entry
    local -a inherited updated=()
    [[ -d $dir ]] || return 0
    IFS=: read -ra inherited <<<"${PATH:-}"
    for entry in "${inherited[@]}"; do
        [[ ${entry%/} == "$dir" ]] && return 0
    done
    for entry in "${inherited[@]}"; do
        [[ -n $entry ]] || continue
        case ${entry%/} in
            /usr/local/bin|/usr/bin|/bin)
                if [[ -n $dir ]]; then
                    updated+=("$dir")
                    dir=
                fi
                ;;
        esac
        updated+=("$entry")
    done
    [[ -z $dir ]] || updated+=("$dir")
    local IFS=:
    PATH="${updated[*]}"
}
_path_add "${PIXI_HOME:-$HOME/.pixi}/bin"
_path_add "$HOME/.local/bin"
_path_add "$HOME/.opencode/bin"
_path_add "$HOME/.cargo/bin"
_path_add "$HOME/bin"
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
# Pick the newest installed TeX Live for this architecture unless PATH
# already has a TeX Live bin directory (for example from a module).
case ":$PATH:" in
    *"/texlive/"*"/bin/"*"-linux:"*|*"/texlive/"*"/bin/"*"-linux/:"*) ;;
    *)
        for _texlive in /usr/local/texlive/[0-9][0-9][0-9][0-9]/bin/"$HOSTTYPE-linux"; do
            [[ ! -d $_texlive ]] || _texlive_latest=$_texlive
        done
        [[ -z ${_texlive_latest:-} ]] || _path_add "$_texlive_latest"
        unset _texlive _texlive_latest
        ;;
esac

# T3 Code CLI (picks the newest installed runtime version)
_t3_dir=$(find -L "$HOME/.t3/runtime/versions" -mindepth 1 -maxdepth 1 -type d -print 2>/dev/null | sort -V | tail -n1)
[[ -z $_t3_dir ]] || _path_add "$_t3_dir"
unset _t3_dir

# Machine-specific settings (not tracked). On a host that hands over to zsh, only
# exported variables reach zsh: put functions, aliases and conda or mamba init
# in ~/.zshrc.local instead.
[ -f "$HOME/.bashrc.local" ] && . "$HOME/.bashrc.local"

# On hosts where chsh is unavailable, hand interactive terminals to Zsh.
# Keep command strings, redirected sessions, and shells started by Zsh in Bash.
# ~/.no-zsh disables handoff; ssh -t host bash --norc also bypasses it.
if [[ -z ${BASH_EXECUTION_STRING:-} && -t 0 && -t 1 && ! -e $HOME/.no-zsh ]]; then
    case "$(cat "/proc/$PPID/comm" 2>/dev/null)" in
        zsh*) ;;
        *)
            _pixi_home=${PIXI_HOME:-$HOME/.pixi}
            _zsh_candidates=("$_pixi_home/envs/zsh/bin/zsh" /usr/local/bin/zsh /usr/bin/zsh /bin/zsh)
            # The pixi launcher replaces active Conda state. The direct binary
            # also keeps future $SHELL launches (such as tmux panes) safe.
            if [[ -z ${CONDA_PREFIX:-} && ${CONDA_SHLVL:-0} == 0 ]]; then
                _zsh_candidates+=("$_pixi_home/bin/zsh")
            fi
            _zsh_failed=false
            for _zsh in "${_zsh_candidates[@]}"; do
                [[ -x $_zsh ]] || continue
                if "$_zsh" -fc exit 2>/dev/null; then
                    export SHELL="$_zsh"
                    exec "$SHELL" -l
                fi
                _zsh_failed=true
            done
            if $_zsh_failed; then
                echo "bashrc: Zsh did not start; staying in Bash" >&2
            fi
            unset _pixi_home _zsh_candidates _zsh _zsh_failed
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
    if test -r ~/.dircolors; then
        eval "$(dircolors -b ~/.dircolors)"
    else
        eval "$(dircolors -b)"
    fi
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
    . "$HOME/.bash_aliases"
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
        cmd+=" '${arg//\'/\'\\\'\'}'"
    done
    SHELL=/bin/sh script -qec "$cmd" /dev/null </dev/null | tr -d '\r' | lessi -R
}
alias mdless='mdcat -p'
