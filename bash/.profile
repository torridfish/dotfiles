# ~/.profile: executed by the command interpreter for login shells.
# This file is not read by bash(1), if ~/.bash_profile or ~/.bash_login
# exists.
# see /usr/share/doc/bash/examples/startup-files for examples.
# the files are located in the bash-doc package.

# the default umask is set in /etc/profile; for setting the umask
# for ssh logins, install and configure the libpam-umask package.
#umask 022

# Bash loads its tool paths through .bashrc. Keep the POSIX login fallback
# for shells that do not read that file.
if [ -n "${BASH_VERSION:-}" ] && [ -f "$HOME/.bashrc" ]; then
    . "$HOME/.bashrc"
else
    case ":${PATH:-}:" in
        *":$HOME/.local/bin:"*) ;;
        *) [ ! -d "$HOME/.local/bin" ] || PATH="$HOME/.local/bin${PATH:+:$PATH}" ;;
    esac
    [ ! -f "$HOME/.cargo/env" ] || . "$HOME/.cargo/env"
    case ":${PATH:-}:" in
        *":$HOME/bin:"*) ;;
        *) [ ! -d "$HOME/bin" ] || PATH="$HOME/bin${PATH:+:$PATH}" ;;
    esac
fi
export PATH
