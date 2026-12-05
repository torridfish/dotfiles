# Keep inherited PATH precedence. Insert missing tool directories immediately
# before the first system directory, including for non-interactive SSH.
typeset -U path PATH
path=("${(@)path:#}")
path_add() {
  local dir=$1 entry
  local -a updated=()
  [[ -d $dir ]] || return 0
  for entry in "$path[@]"; do
    [[ ${entry%/} == "$dir" ]] && return 0
  done
  for entry in "$path[@]"; do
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
  path=("$updated[@]")
}

# Clean up when someone invokes the pixi launcher explicitly.
_pixi_home=${PIXI_HOME:-$HOME/.pixi}
[[ $CONDA_PREFIX == "$_pixi_home/envs/zsh" ]] && unset CONDA_PREFIX CONDA_SHLVL
path=("${(@)path:#$_pixi_home/envs/zsh/bin}")
path_add "$_pixi_home/bin"
unset _pixi_home
path_add "$HOME/.local/bin"
path_add "$HOME/.opencode/bin"
path_add "$HOME/.cargo/bin"
path_add "$HOME/bin"
path+=(/usr/local/bin /usr/bin /bin)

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
