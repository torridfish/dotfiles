# Keep standard system utilities available even if the inherited PATH is empty
# or contains only a machine-local entry.
path=("$HOME/.pixi/bin" "$HOME/.local/bin" "$HOME/.cargo/bin" /usr/local/bin /usr/bin /bin $path)
typeset -U path PATH

[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"

# Secrets files
[ -f "$HOME/secrets.zsh" ] && . "$HOME/secrets.zsh"

# Disable T3 Code telemetry (PostHog events, relay tracing, OpenTelemetry export)
export T3CODE_TELEMETRY_ENABLED=false
export T3CODE_OTEL_SDK_DISABLED=true
