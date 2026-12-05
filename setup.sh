#!/usr/bin/env bash
# =============================================================================
# Interactive dotfiles installer (Linux only).
#
#   1. pick a profile: local (workstation) or server (HPC, no sudo)
#   2. pick which tools to install (pixi, plus a few git clones)
#   3. pick which stow packages to link into $HOME
#
# Nothing here needs sudo. Programs that only a system package manager can
# provide (kitty) are reported at the end instead of installed.
# Run ./setup.sh --help for the non-interactive flags.
# =============================================================================

set -uo pipefail

if (( BASH_VERSINFO[0] < 4 )); then
    echo "bash 4 or newer is required" >&2
    exit 1
fi
if [[ $(uname -s) != Linux ]]; then
    echo "setup.sh supports Linux only" >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=setup/lib.sh
source "$SCRIPT_DIR/setup/lib.sh"
# shellcheck source=setup/manifest.sh
source "$SCRIPT_DIR/setup/manifest.sh"

export PATH="$HOME/.local/bin:$HOME/.pixi/bin:$PATH"

# -----------------------------------------------------------------------------
# Options
# -----------------------------------------------------------------------------
YES=false
DRY_RUN=false
NO_GUM=false
UNSTOW=false
LIST=false
STATUS=false
PROFILE=""
TOOLS_ARG=""     # empty = not given; "none" = nothing
STOW_ARG=""
USE_GUM=false

usage() {
    cat <<'EOF'
Usage: ./setup.sh [options]

With no options the script is interactive.

  --profile local|server   Default selection. Auto-detected when omitted
                           (server over SSH or without a display).
  --tools a,b,c|all|none   Tools to install (see --list).
  --stow a,b,c|all|none    Stow packages to link (see --list).
  -y, --yes                No prompts. Uses the profile defaults for anything
                           not given by --tools or --stow.
  --unstow                 Remove the links of the selected stow packages.
  --dry-run                Print every command, change nothing.
  --list                   Show tools and stow packages with their defaults.
  --status                 Show which stow packages are linked on this host,
                           and files that hide a linked config. Changes nothing.
                           Exits 1 if a package of the profile is not fully
                           linked or a config is hidden.
  --no-gum                 Use plain bash menus.
  -h, --help               Show this help.

Examples:
  ./setup.sh                                  # interactive
  ./setup.sh -y --profile server              # HPC login node, all defaults
  ./setup.sh -y --tools none --stow git,zsh   # only link two packages
  ./setup.sh --status                         # what is linked on this host
EOF
}

while (( $# )); do
    case $1 in
        --profile|--tools|--stow)
            if [[ -z ${2:-} || $2 == -* ]]; then
                error "$1 requires a value"
                exit 1
            fi
            case $1 in
                --profile) PROFILE=$2 ;;
                --tools)   TOOLS_ARG=$2 ;;
                --stow)    STOW_ARG=$2 ;;
            esac
            shift
            ;;
        -y|--yes)   YES=true ;;
        --unstow)   UNSTOW=true ;;
        --dry-run)  DRY_RUN=true ;;
        --list)     LIST=true ;;
        --status)   STATUS=true ;;
        --no-gum)   NO_GUM=true ;;
        -h|--help)  usage; exit 0 ;;
        *) error "Unknown option: $1"; usage >&2; exit 1 ;;
    esac
    shift
done

# -----------------------------------------------------------------------------
# Load the manifest into lookup tables
# -----------------------------------------------------------------------------
declare -a T_IDS=() S_IDS=()
declare -A T_CHECK T_METHOD T_SPEC T_PROF T_DESC
declare -A S_PROF S_NEEDS S_DESC

load_manifest() {
    local line id check method spec prof desc needs pkg dir
    for line in "${TOOLS[@]}"; do
        IFS='|' read -r id check method spec prof desc <<<"$line"
        T_IDS+=("$id")
        T_CHECK[$id]=$check; T_METHOD[$id]=$method; T_SPEC[$id]=$spec
        T_PROF[$id]=$prof; T_DESC[$id]=$desc
    done
    for line in "${STOW_META[@]}"; do
        IFS='|' read -r pkg prof needs desc <<<"$line"
        S_PROF[$pkg]=$prof; S_NEEDS[$pkg]=$needs; S_DESC[$pkg]=$desc
    done
    # Discover packages from the directories, so a new one is never skipped.
    for dir in "$SCRIPT_DIR"/*/; do
        pkg=$(basename "$dir")
        [[ " ${STOW_EXCLUDE[*]} " == *" $pkg "* ]] && continue
        [[ -n $(find "$dir" \( -type f -o -type l \) -print -quit) ]] || continue
        S_IDS+=("$pkg")
        : "${S_PROF[$pkg]:=-}"
        : "${S_NEEDS[$pkg]:=}"
        : "${S_DESC[$pkg]:=(no description in setup/manifest.sh)}"
    done
}

detect_profile() {
    if [[ -n ${SSH_CONNECTION:-}${SSH_CLIENT:-}${SSH_TTY:-} || -z ${DISPLAY:-}${WAYLAND_DISPLAY:-} ]]; then
        echo server
    else
        echo local
    fi
}

# profile_letter local|server -> l|s
profile_letter() { [[ $1 == local ]] && echo l || echo s; }

# defaults_for_profile KIND(tools|stow) LETTER -> space-separated ids
default_tools() {
    local id out=()
    for id in "${T_IDS[@]}"; do
        [[ ${T_PROF[$id]} == *"$1"* ]] || continue
        tool_present "${T_CHECK[$id]}" && continue   # already installed
        out+=("$id")
    done
    echo "${out[*]:-}"
}
default_stow() {
    local id out=()
    for id in "${S_IDS[@]}"; do
        [[ ${S_PROF[$id]} == *"$1"* ]] && out+=("$id")
    done
    echo "${out[*]:-}"
}

# split_list "a,b" "ids..." -> space-separated ids; validates against known ids
split_list() {
    local arg=$1 kind=$2; shift 2
    case $arg in
        none) echo ""; return 0 ;;
        all)  echo "$*"; return 0 ;;
    esac
    local item out=()
    IFS=, read -ra items <<<"$arg"
    for item in "${items[@]}"; do
        [[ " $* " == *" $item "* ]] || { error "Unknown $kind: $item (see --list)"; return 1; }
        out+=("$item")
    done
    echo "${out[*]:-}"
}

list_all() {
    local id mark
    printf 'Tools (l = local default, s = server default)\n'
    for id in "${T_IDS[@]}"; do
        mark=$(tool_present "${T_CHECK[$id]}" && echo "installed" || echo "-")
        printf '  %-10s %-3s %-9s %s\n' "$id" "${T_PROF[$id]}" "$mark" "${T_DESC[$id]}"
    done
    printf '\nStow packages\n'
    for id in "${S_IDS[@]}"; do
        printf '  %-13s %-3s %s\n' "$id" "${S_PROF[$id]}" "${S_DESC[$id]}"
    done
}

# -----------------------------------------------------------------------------
# Tool installation
# -----------------------------------------------------------------------------
FAILED=()

install_tool() {
    local id=$1 method=${T_METHOD[$1]} spec=${T_SPEC[$1]}
    info "Installing $id"
    local rc=0
    case $method in
        pixi)
            # shellcheck disable=SC2086
            run pixi global install $spec || rc=$? ;;
        fn|post) "$spec" || rc=$? ;;
        *) error "Bad method '$method' for $id"; rc=1 ;;
    esac
    if (( rc != 0 )); then
        error "Failed: $id"
        FAILED+=("$id")
    fi
}

# -----------------------------------------------------------------------------
# Stow
# -----------------------------------------------------------------------------
BACKUP_ROOT="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

# Move real files that would collide with a stow link into the backup dir.
backup_conflicts() {
    local pkg=$1 rel target
    while IFS= read -r rel; do
        is_dir_link_path "$pkg" "$rel" && continue   # handled by link_dirs
        target="$HOME/$rel"
        [[ -e $target || -L $target ]] || continue
        # Resolve fully: the last component may be a real file reached through
        # a stowed directory symlink.
        [[ "$(readlink -f -- "$target")" == "$SCRIPT_DIR"/* ]] && continue
        [[ "$(readlink -f -- "${target%/*}")" == "$SCRIPT_DIR"/* ]] && continue
        warn "Backing up ~/$rel -> $BACKUP_ROOT/$rel"
        if ! $DRY_RUN; then
            mkdir -p "$BACKUP_ROOT/$(dirname "$rel")" &&
                mv -- "$target" "$BACKUP_ROOT/$rel" || return 1
        fi
    done < <(cd "$SCRIPT_DIR/$pkg" && find . \( -type f -o -type l \) | sed 's|^\./||')
    return 0
}

# True if REL (a path inside PKG) is, or is under, a DIR_LINKS entry of PKG.
is_dir_link_path() {
    local pkg=$1 rel=$2 entry dir
    for entry in "${DIR_LINKS[@]}"; do
        [[ ${entry%%:*} == "$pkg" ]] || continue
        dir=${entry#*:}
        [[ $rel == "$dir" || $rel == "$dir"/* ]] && return 0
    done
    return 1
}

# Link (or unlink) the DIR_LINKS directories of one package.
link_dirs() {
    local pkg=$1 entry rel src target
    for entry in "${DIR_LINKS[@]}"; do
        [[ ${entry%%:*} == "$pkg" ]] || continue
        rel=${entry#*:}
        src="$SCRIPT_DIR/$pkg/$rel"
        target="$HOME/$rel"
        if $UNSTOW; then
            [[ -L $target && "$(readlink -f "$target")" == "$src" ]] && run rm "$target"
            continue
        fi
        [[ -L $target && "$(readlink -f "$target")" == "$src" ]] && continue   # already linked
        if [[ -e $target || -L $target ]]; then
            warn "Backing up ~/$rel -> $BACKUP_ROOT/$rel"
            if ! $DRY_RUN; then
                mkdir -p "$BACKUP_ROOT/$(dirname "$rel")"
                mv "$target" "$BACKUP_ROOT/$rel"
            fi
        fi
        run mkdir -p "$(dirname "$target")"
        run ln -s "$src" "$target"
    done
}

# Validate parent directories before backing up any leaf. In particular, never
# move a file through a symlinked directory outside the repo. Stow can unfold
# its own directory links unless an app wrote absolute symlinks into them.
check_stow_dirs() {
    local pkg=$1 rel target resolved found bad=0
    while IFS= read -r rel; do
        is_dir_link_path "$pkg" "$rel" && continue
        target="$HOME/$rel"
        if [[ -L $target ]]; then
            resolved=$(readlink -f -- "$target")
            if [[ ! -d $target || $resolved != "$SCRIPT_DIR"/* ]]; then
                error "$target blocks $pkg: expected a directory or a link into this repo. Move it aside before linking."
                return 1
            fi
        elif [[ -e $target && ! -d $target ]]; then
            error "$target blocks $pkg: expected a directory. Move it aside before linking."
            return 1
        else
            continue
        fi
        found=$(find "$SCRIPT_DIR/$pkg/$rel" -type l -lname '/*' 2>/dev/null | head -n 3)
        [[ -n $found ]] || continue
        error "$target links into this repo and holds absolute symlinks (runtime data that an app wrote through the link):"
        printf '      %s\n' "${found//$'\n'/$'\n      '}" >&2
        printf '    Make it a real directory first, then run setup.sh again:\n' >&2
        printf '      rm ~/%s && mv %s/%s/%s ~/%s && git -C %s checkout -- %s/%s\n' \
            "$rel" "$SCRIPT_DIR" "$pkg" "$rel" "$rel" "$SCRIPT_DIR" "$pkg" "$rel" >&2
        bad=1
    done < <(cd "$SCRIPT_DIR/$pkg" && find . -mindepth 1 -type d | sed 's|^\./||')
    return "$bad"
}

# --no-folding keeps directories that apps write into (~/.config/gh, ~/.t3, ...)
# as real directories; only tracked files become links.
stow_pkg() {
    local pkg=$1
    if $UNSTOW; then
        run stow -d "$SCRIPT_DIR" -t "$HOME" -D --no-folding "$pkg" || return 1
        link_dirs "$pkg"
        link_legacy "$pkg"
        return 0
    fi
    check_stow_dirs "$pkg" || return 1
    backup_conflicts "$pkg" || return 1
    stow_apply "$pkg" || return 1
    link_dirs "$pkg"
    link_legacy "$pkg"
}

# Run stow. backup_conflicts cannot predict every case stow rejects (for example
# a copy of a tracked symlink that resolves into the repo but is not a stow
# link). When stow names such targets, back them up and retry once.
stow_apply() {
    local pkg=$1 out rc paths p src moved=false
    local -a cmd=(stow -d "$SCRIPT_DIR" -t "$HOME" --restow --no-folding "$pkg")
    if $DRY_RUN; then run "${cmd[@]}"; return; fi
    out=$("${cmd[@]}" 2>&1); rc=$?
    if (( rc != 0 )) && ! grep -q 'absolute symlink' <<<"$out"; then
        paths=$(sed -n -e 's/^  \* existing target is not owned by stow: //p' \
                       -e 's/^  \* existing target is neither a link nor a directory: //p' \
                       -e 's/^  \* cannot stow .* over existing target \(.*\) since neither a link nor a directory and --adopt not specified$/\1/p' <<<"$out")
        while IFS= read -r p; do
            case /$p/ in *//*|*/../*|*/./*) continue ;; esac
            src="$SCRIPT_DIR/$pkg/$p"
            [[ -f $src || -L $src ]] || continue
            is_dir_link_path "$pkg" "$p" && continue
            [[ -e $HOME/$p || -L $HOME/$p ]] || continue
            [[ "$(readlink -f -- "$(dirname -- "$HOME/$p")")" != "$SCRIPT_DIR"/* ]] || continue
            warn "Backing up ~/$p -> $BACKUP_ROOT/$p (stow does not own it)"
            mkdir -p "$BACKUP_ROOT/$(dirname "$p")" &&
                mv -- "$HOME/$p" "$BACKUP_ROOT/$p" || return 1
            moved=true
        done <<<"$paths"
        if $moved; then
            out=$("${cmd[@]}" 2>&1); rc=$?
        fi
    fi
    [[ -n $out ]] && printf '%s\n' "$out" >&2
    return "$rc"
}

# Make the legacy path of one package match what the program on PATH reads
# (see LEGACY_LINKS in setup/manifest.sh).
link_legacy() {
    local pkg=$1 entry p legacy rel check target rc
    for entry in "${LEGACY_LINKS[@]}"; do
        IFS='|' read -r p legacy rel check <<<"$entry"
        [[ $p == "$pkg" ]] || continue
        target="$HOME/$legacy"
        if $UNSTOW; then
            [[ -L $target && "$(readlink "$target")" == "$rel" ]] && run rm "$target"
            continue
        fi
        "$check"; rc=$?
        (( rc == 2 )) && continue
        if (( rc == 0 )); then
            is_link_to "$target" "$HOME/$rel" && { info "Removing ~/$legacy ($pkg reads ~/$rel)"; run rm "$target"; continue; }
            [[ -e $target || -L $target ]] || continue
        else
            [[ -L $target && "$(readlink "$target")" == "$rel" ]] && continue
        fi
        if is_link_to "$target" "$HOME/$rel"; then
            # Same file through another link (for example an absolute one, which
            # stow 2.3 reports as a BUG): replace it with the relative link.
            run rm "$target"
        elif [[ -e $target || -L $target ]]; then
            warn "Backing up ~/$legacy -> $BACKUP_ROOT/$legacy (it hides ~/$rel)"
            if ! $DRY_RUN; then
                mkdir -p "$BACKUP_ROOT/$(dirname "$legacy")"
                mv "$target" "$BACKUP_ROOT/$legacy"
            fi
        fi
        if (( rc != 0 )); then
            info "Linking ~/$legacy -> ~/$rel ($pkg does not read ~/$rel)"
            run ln -s "$rel" "$target"
        fi
    done
}

# True if PATH is a symlink that resolves to the same file as TARGET.
is_link_to() {
    [[ -L $1 && -e $2 && "$(readlink -f "$1")" == "$(readlink -f "$2")" ]]
}

# -----------------------------------------------------------------------------
# Status (--status): read-only report of what is linked on this host
# -----------------------------------------------------------------------------
# Files of PKG that stow links (relative to $HOME). Skips the names that stow
# ignores by default and the DIR_LINKS directories.
pkg_files() {
    local pkg=$1 rel
    while IFS= read -r rel; do
        case $rel in
            .stow-local-ignore|README*|LICENSE*|COPYING|.gitignore|*/.gitignore) continue ;;
        esac
        is_dir_link_path "$pkg" "$rel" && continue
        printf '%s\n' "$rel"
    done < <(cd "$SCRIPT_DIR/$pkg" && find . \( -type f -o -type l \) | sed 's|^\./||' | sort)
}

# status_file PKG REL -> prints ok|missing|real|elsewhere
# ok also covers a file reached through a linked parent directory.
status_file() {
    local src="$SCRIPT_DIR/$1/$2" target="$HOME/$2"
    if [[ -e $target && "$(readlink -f "$target")" == "$(readlink -f "$src")" ]]; then
        echo ok
    elif [[ -L $target ]]; then
        echo elsewhere
    elif [[ -e $target ]]; then
        echo real
    else
        echo missing
    fi
}

show_status() {
    local letter=$1 pkg rel st n_ok n_all state def bad=0 entry p legacy check rc
    local -a problems
    printf 'Stow packages (* = default for the %s profile)\n' "$PROFILE"
    for pkg in "${S_IDS[@]}"; do
        n_ok=0; n_all=0; problems=()
        while IFS= read -r rel; do
            n_all=$((n_all + 1))
            st=$(status_file "$pkg" "$rel")
            if [[ $st == ok ]]; then n_ok=$((n_ok + 1)); else problems+=("$st: ~/$rel"); fi
        done < <(pkg_files "$pkg")
        for entry in "${DIR_LINKS[@]}"; do
            [[ ${entry%%:*} == "$pkg" ]] || continue
            rel=${entry#*:}; n_all=$((n_all + 1))
            if is_link_to "$HOME/$rel" "$SCRIPT_DIR/$pkg/$rel"; then n_ok=$((n_ok + 1)); else problems+=("not linked: ~/$rel"); fi
        done
        if (( n_ok == n_all )); then state=linked
        elif (( n_ok == 0 )); then state="not linked"
        else state="partly linked ($n_ok/$n_all)"
        fi
        def=" "; [[ ${S_PROF[$pkg]} == *"$letter"* ]] && def="*"
        printf '  %s %-13s %s\n' "$def" "$pkg" "$state"
        # Details for a package that is in use or expected; a package that is
        # off and not linked at all is a normal state.
        if [[ $state != linked && ( $def == "*" || $n_ok -gt 0 ) ]]; then
            bad=1
            # For a package that is not linked at all, list only the files that
            # block the link (real files and other links), not each missing one.
            for p in "${problems[@]}"; do
                [[ $n_ok -eq 0 && $p == missing:* ]] && continue
                printf '        %s\n' "$p"
            done
        fi
    done

    printf '\nFiles that hide or override a linked config\n'
    local found=false
    for entry in "${LEGACY_LINKS[@]}"; do
        IFS='|' read -r p legacy rel check <<<"$entry"
        [[ "$(status_file "$p" "$rel")" == ok ]] || continue
        "$check"; rc=$?
        (( rc == 2 )) && continue
        if (( rc == 0 )) && [[ -e $HOME/$legacy || -L $HOME/$legacy ]]; then
            printf '  ~/%s exists, and %s also reads ~/%s (fix: ./setup.sh -y --tools none --stow %s)\n' "$legacy" "$p" "$rel" "$p"
            found=true
        elif (( rc != 0 )) && ! is_link_to "$HOME/$legacy" "$HOME/$rel"; then
            printf '  %s does not read ~/%s, and ~/%s is not linked to it (fix: ./setup.sh -y --tools none --stow %s)\n' "$p" "$rel" "$legacy" "$p"
            found=true
        fi
    done
    for entry in "${SHADOWS[@]}"; do
        IFS='|' read -r p legacy rel <<<"$entry"
        [[ -e $HOME/$legacy && ! -L $HOME/$legacy ]] || continue
        printf '  ~/%s overrides %s\n' "$legacy" "$rel"
        found=true
    done
    $found || printf '  (none)\n'
    $found && bad=1
    return "$bad"
}

# -----------------------------------------------------------------------------
# Summary notes
# -----------------------------------------------------------------------------
# note_needs "tools..." "stow..." : warn about missing dependencies and
# programs that need the system package manager.
note_needs() {
    local -a tools stow
    read -ra tools <<<"$1"
    read -ra stow <<<"$2"
    local pkg need sys=() warns=()
    for pkg in "${stow[@]}"; do
        for need in ${S_NEEDS[$pkg]}; do
            if [[ $need == sys:* ]]; then
                have "${need#sys:}" || sys+=("${need#sys:}")
            elif [[ -n ${T_CHECK[$need]:-} ]] && ! tool_present "${T_CHECK[$need]}" \
                    && [[ " ${tools[*]} " != *" $need "* ]]; then
                warns+=("stow '$pkg' expects '$need', which is not installed or selected")
            fi
        done
    done
    local w
    for w in "${warns[@]+"${warns[@]}"}"; do warn "$w"; done
    if (( ${#sys[@]} )); then
        local uniq; uniq=$(printf '%s\n' "${sys[@]}" | sort -u | tr '\n' ' ')
        warn "Not installed and needs the system package manager (root): $uniq"
    fi
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------
main() {
    load_manifest
    if $LIST; then list_all; exit 0; fi

    if [[ -z $PROFILE ]]; then PROFILE=$(detect_profile); fi
    [[ $PROFILE == local || $PROFILE == server ]] || { error "--profile must be local or server"; exit 1; }
    if $STATUS; then show_status "$(profile_letter "$PROFILE")"; exit; fi

    local interactive=true
    if $YES || [[ -n $TOOLS_ARG || -n $STOW_ARG ]]; then interactive=false; fi
    if $interactive; then init_ui; fi
    if $interactive && ! [[ -t 0 ]]; then
        warn "stdin is not a terminal; menus read from stdin"
    fi

    if $interactive; then
        menu_one "Profile" "$PROFILE" \
            "local|local   workstation with a desktop" \
            "server|server  HPC or remote host without sudo"
        PROFILE=$MENU_ONE
    fi
    local letter; letter=$(profile_letter "$PROFILE")
    info "Profile: $PROFILE (tools install into ~/.pixi and ~/.local, no sudo)"

    # ---- choose tools ----
    local -a tools=() stow=()
    local tmp
    if $UNSTOW; then
        :
    elif [[ -n $TOOLS_ARG ]]; then
        tmp=$(split_list "$TOOLS_ARG" tool "${T_IDS[@]}") || exit 1
        read -ra tools <<<"$tmp"
    elif $interactive; then
        local -a entries=() ; local id
        for id in "${T_IDS[@]}"; do
            local tag=""; tool_present "${T_CHECK[$id]}" && tag=" (installed)"
            entries+=("$id|$(printf '%-9s %s%s' "$id" "${T_DESC[$id]}" "$tag")")
        done
        menu_multi "Tools to install" "$(default_tools "$letter")" "${entries[@]}"
        tools=("${MENU_RESULT[@]+"${MENU_RESULT[@]}"}")
    else
        read -ra tools <<<"$(default_tools "$letter")"
    fi

    # ---- choose stow packages ----
    if [[ -n $STOW_ARG ]]; then
        tmp=$(split_list "$STOW_ARG" "stow package" "${S_IDS[@]}") || exit 1
        read -ra stow <<<"$tmp"
    elif $interactive; then
        local -a entries=() ; local id
        for id in "${S_IDS[@]}"; do
            entries+=("$id|$(printf '%-13s %s' "$id" "${S_DESC[$id]}")")
        done
        menu_multi "Stow packages to $($UNSTOW && echo unlink || echo link) into \$HOME" \
            "$(default_stow "$letter")" "${entries[@]}"
        stow=("${MENU_RESULT[@]+"${MENU_RESULT[@]}"}")
    else
        read -ra stow <<<"$(default_stow "$letter")"
    fi

    # Stow is needed to link anything.
    if (( ${#stow[@]} )) && ! have stow && [[ " ${tools[*]-} " != *" stow "* ]] && ! $UNSTOW; then
        info "stow is required to link configs; adding it to the install list"
        tools=(stow "${tools[@]+"${tools[@]}"}")
    fi

    # ---- summary ----
    printf '\n'
    info "Install: ${tools[*]:-(nothing)}"
    info "$($UNSTOW && echo Unlink || echo Link):    ${stow[*]:-(nothing)}"
    $DRY_RUN && info "Dry run: no changes will be made"
    $UNSTOW || note_needs "${tools[*]-}" "${stow[*]-}"
    if (( ${#tools[@]} + ${#stow[@]} == 0 )); then info "Nothing to do"; exit 0; fi
    if $interactive; then confirm "Proceed?" || { info "Aborted"; exit 0; }; fi

    # ---- run ----
    local id
    local -a pixi_tools=() fn_tools=() post_tools=()
    for id in "${tools[@]+"${tools[@]}"}"; do
        case ${T_METHOD[$id]} in
            pixi) pixi_tools+=("$id") ;;
            fn)   fn_tools+=("$id") ;;
            post) post_tools+=("$id") ;;
        esac
    done

    if (( ${#pixi_tools[@]} )); then
        if ! ensure_pixi; then
            error "pixi is unavailable; skipping: ${pixi_tools[*]}"
            FAILED+=("${pixi_tools[@]}")
            pixi_tools=()
        fi
    fi
    # pixi first: git must exist before the git-clone installers run.
    for id in "${pixi_tools[@]+"${pixi_tools[@]}"}" "${fn_tools[@]+"${fn_tools[@]}"}"; do
        install_tool "$id"
    done

    if (( ${#stow[@]} )); then
        if ! have stow && ! $DRY_RUN; then
            error "stow is not available; cannot link packages"
            FAILED+=("stow")
        else
            local pkg
            for pkg in "${stow[@]}"; do
                info "$($UNSTOW && echo Unlinking || echo Linking) $pkg"
                stow_pkg "$pkg" || { error "stow failed for $pkg"; FAILED+=("stow:$pkg"); }
            done
        fi
    fi

    for id in "${post_tools[@]+"${post_tools[@]}"}"; do
        install_tool "$id"
    done

    printf '\n'
    if (( ${#FAILED[@]} )); then
        error "Finished with failures: ${FAILED[*]}"
        exit 1
    fi
    success "Done. Open a new shell to pick up the changes."
    if ! $UNSTOW && [[ " ${stow[*]-} " == *" zsh "* && ${SHELL##*/} != zsh ]]; then
        info "Your login shell is ${SHELL##*/}. Use 'chsh -s \$(command -v zsh)' (needs root). Where you cannot change it, link the bash package: its bashrc hands over to pixi or system zsh."
    fi
}

main
