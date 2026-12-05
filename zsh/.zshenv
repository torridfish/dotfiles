# PATH. A directory that is already on PATH keeps its position: a module, venv
# or conda directory that the parent process put first stays first in a nested
# zsh. The system directories go last, as a fallback for an empty or minimal
# inherited PATH.
typeset -U path PATH
path_add() { [[ -d $1 ]] && (( ! ${path[(Ie)$1]} )) && path=($1 $path); return 0 }
path_add "$HOME/.cargo/bin"
path_add "$HOME/.local/bin"
path_add "$HOME/.pixi/bin"
path+=(/usr/local/bin /usr/bin /bin)

# ~/.pixi/bin/zsh is a pixi trampoline. It exports the conda variables of its own
# environment and puts the bin directory of that environment first on PATH.
# Remove both: micromamba would install into ~/.pixi/envs/zsh by default, `uv pip`
# would look for a Python interpreter there, and the ncurses tools of that
# environment (tput, clear, infocmp) would replace the system ones.
[[ $CONDA_PREFIX == $HOME/.pixi/envs/zsh ]] && unset CONDA_PREFIX CONDA_SHLVL
path=(${path:#$HOME/.pixi/envs/zsh/bin})

# Secrets (not tracked): `export NAME=value` lines in ~/secrets.sh, shared with
# bash. Keep the file at mode 600.
[ -f "$HOME/secrets.sh" ] && . "$HOME/secrets.sh"

# Lmod: `module` is a shell function, so zsh needs its own init file. The login
# bash sets LMOD_PKG before it hands over to zsh.
if [[ -n $LMOD_PKG && -r $LMOD_PKG/init/zsh ]] && (( ! $+functions[module] )); then
  . "$LMOD_PKG/init/zsh"
fi

# Machine-specific environment (not tracked). Every zsh reads it, also the
# non-interactive `ssh host cmd`, so it must not print anything.
[ -f "$HOME/.zshenv.local" ] && . "$HOME/.zshenv.local"

# Disable T3 Code telemetry (PostHog events, relay tracing, OpenTelemetry export)
export T3CODE_TELEMETRY_ENABLED=false
export T3CODE_OTEL_SDK_DISABLED=true
