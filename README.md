# Dotfiles

Dotfiles managed by [GNU Stow](https://www.gnu.org/software/stow/) and versioned with git. Configs follow the [XDG Base Directory](https://specifications.freedesktop.org/basedir-spec/basedir-spec-latest.html) convention where the program allows it.

Each top-level directory is a stow package that mirrors the target path under `$HOME`. For example, `git/.config/git/config` links to `~/.config/git/config`.

Linux only. The same repo serves two kinds of machine:

| Profile | Machine | Default selection |
|---|---|---|
| `local` | Workstation with a desktop | Desktop and CLI defaults, including the kitty config |
| `server` | HPC or remote host, usually without sudo | CLI tools and CLI configs only |

The optional nvm, Bun, pnpm and rustup installers are off by default on both profiles. Use `./setup.sh --list` for the full selection.

## Quick start

```bash
git clone https://github.com/torridfish/dotfiles.git ~/Code/dotfiles
cd ~/Code/dotfiles
./setup.sh
```

The script is interactive. It asks for a profile, then shows two checklists: tools to install and stow packages to link. Items that fit the profile start selected, and tools that are already installed start unselected. After a summary you confirm once, and then it runs.

If [gum](https://github.com/charmbracelet/gum) is missing, the script offers to download it to `~/.local/bin` for nicer menus. Dry runs use the plain menus when gum is missing. Press `x` to toggle an item in gum. Without gum, the menus are plain bash: type item numbers to toggle them.

Nothing in `setup.sh` needs sudo:

- Tools install with [pixi](https://pixi.sh) (`pixi global install`, into `~/.pixi/bin`). The script installs pixi itself if it is missing.
- Oh My Zsh, its two plugins, TPM and nvm are plain `git clone` into `$HOME`. rustup uses its official installer with `--no-modify-path`. The `vimplug` tool fetches vim-plug and runs `PlugInstall --sync` with the linked vimrc.
- Stow links files into `$HOME`. If stow is missing, the script installs it with pixi on x86_64. On other architectures (for example aarch64), conda-forge has no stow package, so the script builds the GNU release into `~/.local`. This build needs `perl` and `make`.
- Programs that need a system package manager (kitty) are not installed. The script prints which ones are missing for the packages you selected.

Before linking, the script backs up conflicts at managed file paths, directory links, and legacy paths under `~/.dotfiles-backup/<timestamp>/`. A file or external symlink blocking an ancestor directory must be moved aside manually.

## Non-interactive use

```bash
./setup.sh -y --profile server              # profile defaults, no prompts
./setup.sh -y --tools none --stow git,zsh   # link two packages only
./setup.sh --tools tmux,tpm --stow tmux     # install and link, no menus
./setup.sh --unstow --stow zsh              # remove the links of one package
./setup.sh --dry-run                        # print every command, change nothing
./setup.sh --list                           # show tools and packages
./setup.sh --status                         # what is linked on this host
```

`--status` changes nothing. For each package it shows whether the package is linked, partly linked or not linked, and lists the files that are missing, real files or links to somewhere else. It also lists files that hide or override a linked config (see `LEGACY_LINKS` and `SHADOWS` below). It exits with 1 when a package of the profile is not fully linked or a config is hidden, so a script can use it as a check.

`--tools` and `--stow` accept a comma-separated list, `all` or `none`. A category you omit uses the profile default. Providing either flag turns the menus off. SSH sessions default to `server` even with X forwarding. Use `--profile local` to select the desktop defaults explicitly. Run `./setup.sh --help` for all flags.

`--unstow` removes the selected package links (including its directory and legacy links). To restore an original file, unlink the package, choose the backup timestamp, and copy the saved file back to its original path under `$HOME`.

To use one package without the script:

```bash
stow -t ~ --restow --no-folding git
stow -t ~ -D --no-folding git
```

`--no-folding` keeps directories that programs write into (for example `~/.config/gh` and `~/.t3`) as real directories. Only the tracked files become links.

## Where the lists live

`setup/manifest.sh` is the only place that lists tools and packages. It holds:

- `TOOLS`: what to install, how to detect it, which profile selects it.
- `STOW_META`: a description and default profiles for each stow package, and what the package expects (a tool, or a program that needs root).
- `DIR_LINKS`: directories that are linked as a whole instead of file by file. Today this is `~/.claude/plugins/claude-hud`: claude-hud opens `config.json` with `O_NOFOLLOW`, so the file must not be a symlink. The package's `.stow-local-ignore` keeps the directory out of stow, and `setup.sh` links it. claude-hud writes runtime directories and files into it, and `.gitignore` covers them.

- `LEGACY_LINKS`: the home-directory path (`~/.vimrc`, `~/.tmux.conf`) for a program that is too old to read the `~/.config` path of its package. After it links the package, `setup.sh` tests the program on `PATH`. If the program does not read the `~/.config` path, the script links the legacy path to it. If the program reads it, the legacy path must not exist, because tmux 3.2 and newer loads both files. In both cases, a real file at the legacy path moves to the backup directory.
- `SHADOWS`: files that override a linked config, for example `~/.gitconfig`. `--status` reports them. `setup.sh` does not move them, because they can hold settings that are not in this repo.

A new top-level directory with tracked files appears in the stow menu without any edit, off by default. Add a line to `STOW_META` to give it a description and defaults. The list of packages in this README is not kept by hand; use `./setup.sh --list`.

## Packages

Notes for packages that need more than their description in `setup/manifest.sh`:

| Package | Note |
|---|---|
| `agents` | Skills in `~/.agents/skills/`, read by pi and opencode. All skills are also linked into `~/.claude/skills`, and slide-maker and paper-annotate into `~/.codex/skills`. `~/.gemini/config/skills.json` registers `~/.agents/skills` for Antigravity (`agy`). design-grind and before-after-review are adapted from [sago-cream/skills](https://github.com/sago-cream/skills) and stay siblings so that design-grind's `../before-after-review/SKILL.md` reference resolves. |
| `agent` | `AGENTS.md` shared by every coding agent. `claude/.claude/CLAUDE.md` and `gemini/.gemini/GEMINI.md` point to it. |
| `claude` | Global settings, status line and plugin config. `settings.local.json` and `~/.claude.json` stay machine-local. |
| `pi` | Global `AGENTS.md`, `settings.json`, `models.json` (API key from `$MAGPIE_KEY`, gateway addressed by its Tailscale MagicDNS name), `mcp.json`, prompt templates and extensions. Packages install through pi (`pi update --extensions`). `auth.json` and `secrets/` stay machine-local. |
| `gemini` | Only `~/.gemini/GEMINI.md`. Auth and settings in `~/.gemini/` stay machine-local. |
| `t3code` | `Ctrl+D` and `Ctrl+B` stay with the shell inside terminals. T3 Code writes through the symlink, so changes made in the app show up here. The rest of `~/.t3/` stays machine-local. |
| `ssh` | Not tracked (real hosts and IPs). Listed only when a local `ssh/.ssh/config` exists. Keep it at mode 600. |
| `zsh` | Expects Oh My Zsh with `zsh-autosuggestions` and `zsh-syntax-highlighting`, and Starship. Adds installed tool directories before system directories while keeping the order of inherited PATH entries. |
| `tmux` | Expects TPM at `~/.tmux/plugins/tpm`. Select the `tpm` tool to install it and the plugins. tmux older than 3.2 does not read `~/.config/tmux/tmux.conf`, so `setup.sh` links `~/.tmux.conf` to it (see `LEGACY_LINKS`). Options that tmux 3.0a does not know are inside `%if` version blocks. |
| `vim` | Vim older than 9.1.0327 does not read `~/.config/vim/vimrc`, so `setup.sh` links `~/.vimrc` to it. Select `vimplug` to install vim-plug into `~/.vim` and install the plugins. vim-oscyank copies each yank to the local clipboard over OSC 52. |

## Server notes

- The `bash` package is on by default on both profiles. `setup.sh` moves the existing `~/.bashrc` to the backup directory. A cluster's `~/.bashrc` usually sets modules, XDG paths and site functions: copy what you need from the backup. Only exported variables in `~/.bashrc.local` reach Zsh. On a host that hands over to zsh, put interactive settings (for example conda init) in `~/.zshrc.local`, and environment variables in `~/.zshenv.local`. Each zsh reads `~/.zshenv.local`, also `ssh host cmd`, so it must not print anything. These three files are not tracked.
- `git/.config/git/config` rewrites pushes to `https://github.com/...` into `git@github.com:...` (`pushInsteadOf`). A new machine needs a GitHub SSH key before it can push. Clone and fetch of public repos stay on https and need no key.
- The same file uses `gh` from PATH as the HTTPS credential helper. For callers without `gh` on PATH, set an absolute helper in `~/.config/git/config.local`. An empty `helper =` line first clears the inherited helper.
- Remove an old `~/.gitconfig`: git reads it after `~/.config/git/config`, so its values win. `./setup.sh --status` reports it.
- Your login shell on an HPC host is usually bash and cannot be changed without root. On an interactive terminal, `~/.bashrc` prefers the Zsh binary inside the pixi environment, then system Zsh. The direct binary preserves active Conda and micromamba state, including when a new tmux pane starts `$SHELL`. Bash stays in control for `bash -ic <command>`, for a Bash that Zsh started, and when `~/.no-zsh` exists.
- If zsh does not start on a host, get a bash with `ssh -t <host> bash --norc`. To turn the hand-over off until you remove the file, run `ssh <host> touch .no-zsh`.
- pixi caches packages in `~/.cache/rattler`. On a host with a small home quota, set `PIXI_CACHE_DIR` to a larger disk before you run the script.

## Troubleshooting

**`links into this repo and holds absolute symlinks`**: a directory in `$HOME` (for example `~/.codex`) is a symlink into this repo, and an app has written runtime files into the repo through it. Stow refuses a package that contains absolute symlinks. The message prints the fix: replace the link with a real directory that keeps the data, then restore the tracked files.

```bash
rm ~/.codex && mv ~/dotfiles/agents/.codex ~/.codex && git -C ~/dotfiles checkout -- agents/.codex
```

Stop the app first if it is running and you want to avoid it holding old paths. Do not run `pkill` on a shared host, because it also matches other users' processes.

## Sensitive and machine-specific files

These are not tracked (see `.gitignore`):

- `gh/.config/gh/hosts.yml` (login tokens). Only `config.yml` is linked.
- `ssh/.ssh/config` (real hosts and IPs).
- `~/secrets.sh`: API keys and tokens as `export NAME=value` lines, at mode 600. bash (`.bashrc`) and zsh (`.zshenv`) read it, also in non-interactive shells. Keep it in `$HOME`, not in this repo.
- `*.local` files for per-machine overrides.
- Runtime caches (`.zcompdump*`, `*.zwc`, and the runtime directories of claude-hud).

GitHub CLI links only its config file, and TPM installs plugins directly into `~/.tmux/plugins`. This keeps runtime files and secrets outside the repo.

Not tracked on purpose:

- The GNOME settings database (dump and load it with `dconf`).
- Configs of one desktop machine (Deskflow, fcitx5, cava, autostart entries, systemd user units, Zed). They hold host names, addresses and absolute paths. Zed also writes its list of remote projects into `settings.json`.
- `btop.conf`. btop writes the whole file again each time it exits.

## Operating system support

Developed on Ubuntu and run with the `local` profile on a SER8 mini PC. The `server` profile runs on x86_64 HPC login nodes and on an aarch64 host. `setup.sh` rejects other operating systems.
