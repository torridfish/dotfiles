# Keep standard system utilities available even if the inherited PATH is empty
# or contains only a machine-local entry.
path=("$HOME/.pixi/bin" "$HOME/.local/bin" "$HOME/.cargo/bin" /usr/local/bin /usr/bin /bin $path)
typeset -U path PATH

# ~/.pixi/bin/zsh is a pixi trampoline that exports the conda variables of its own
# environment. Remove them, or micromamba installs into ~/.pixi/envs/zsh by
# default and `uv pip` looks for a Python interpreter there.
[[ $CONDA_PREFIX == $HOME/.pixi/envs/zsh ]] && unset CONDA_PREFIX CONDA_SHLVL

[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"

# Secrets files
[ -f "$HOME/secrets.zsh" ] && . "$HOME/secrets.zsh"

# Machine-specific environment (not tracked). Every zsh reads it, also the
# non-interactive `ssh host cmd`, so it must not print anything.
[ -f "$HOME/.zshenv.local" ] && . "$HOME/.zshenv.local"

# Disable T3 Code telemetry (PostHog events, relay tracing, OpenTelemetry export)
export T3CODE_TELEMETRY_ENABLED=false
export T3CODE_OTEL_SDK_DISABLED=true
