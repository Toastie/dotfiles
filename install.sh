#!/usr/bin/env bash
# Interactive dotfiles installer. See readme.md for how files are discovered.
set -euo pipefail
shopt -s nullglob

REPO=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd -P)
BACKUP_DIR="$HOME/.dotfiles-backup/$(date +%Y-%m-%d_%H-%M-%S)"

bold=$'\e[1m' dim=$'\e[2m' red=$'\e[31m' green=$'\e[32m' yellow=$'\e[33m' blue=$'\e[34m' reset=$'\e[0m'

die()   { printf '%s✗ %s%s\n' "$red" "$*" "$reset" >&2; exit 1; }
abort() { printf '%sAborted, nothing was changed.%s\n' "$yellow" "$reset"; exit 130; }
ok()    { printf '  %s✓%s %s\n' "$green" "$reset" "$*"; }

dry_run= no_backup=
for arg in "$@"; do
    case "$arg" in
        -n|--dry-run) dry_run=1 ;;
        --no-backup) no_backup=1 ;;
        -h|--help)
            echo "Usage: ./install.sh [--dry-run] [--no-backup]"
            echo
            echo "Interactive, asks before changing anything."
            echo "  -n, --dry-run   go through the menus and show the summary, but change nothing"
            echo "      --no-backup overwrite existing files without saving them first"
            exit 0 ;;
        *) die "Unknown argument: $arg" ;;
    esac
done

[[ -t 0 && -t 1 ]] || die "This installer is interactive, please run it in a terminal"
command -v fzf >/dev/null || die "fzf is required (pacman -S fzf / apt install fzf)"

## Discovery ##################################################################

# target (relative to ~) -> newline separated list of files that could go there
declare -A variants=()

discover() {
    local file dir base root rel
    local -a files
    local -A known=()
    cd "$REPO"
    [[ -d files ]] || die "No files/ folder found in $REPO"
    mapfile -t files < <(find files -type f ! -name '*~' ! -name '*.swp' ! -name '*.bak' | LC_ALL=C sort)
    (( ${#files[@]} )) || die "No dotfiles found in $REPO/files"
    for file in "${files[@]}"; do known[$file]=1; done

    for file in "${files[@]}"; do
        # foo.conf.remote is a variant of foo.conf if that exists next to it
        dir=${file%/*} base=${file##*/} root=$file
        while [[ $base == ?*.* ]]; do
            base=${base%.*}
            [[ -n ${known[$dir/$base]:-} ]] && root=$dir/$base
        done
        rel=${root#files/}
        variants[$rel]+="${variants[$rel]:+$'\n'}$file"
    done
}

## Current state ##############################################################

in_repo() { [[ $(readlink -m -- "$1") == "$REPO"/* ]]; }

# Print the file that a line like ". ~/dotfiles/files/.bashrc" sources, provided
# it is one of our variants. The file may be gone from that path: this also
# recognizes lines from before the repo was moved or its folders reorganized.
sourced_variant() {
    local re='^[[:space:]]*(\.|source)[[:space:]]+(.*[^[:space:]])[[:space:]]*$' path file
    [[ $1 =~ $re ]] || return 1
    path=${BASH_REMATCH[2]//[\"\'\\]/}
    path=${path/#\~\//$HOME/}
    path=${path/#\$HOME\//$HOME/}
    path=${path/#\$\{HOME\}\//$HOME/}
    while IFS= read -r file; do
        [[ $path == */"$file" || $path == "$REPO"/*/"${file##*/}" ]] && { printf '%s\n' "$path"; return 0; }
    done <<< "${variants[.bashrc]}"
    return 1
}

# Print what ~/.bashrc currently sources from us; fails if it is not our shim
shim_source() {
    local line
    [[ -f ~/.bashrc && ! -L ~/.bashrc ]] || return 1
    while IFS= read -r line || [[ -n $line ]]; do
        sourced_variant "$line" && return 0
    done < ~/.bashrc
    return 1
}

# is_installed TARGET FILE
is_installed() {
    local current
    if [[ $1 == .bashrc ]]; then
        current=$(shim_source) && [[ $current -ef $REPO/$2 ]]
    else
        [[ $HOME/$1 -ef $REPO/$2 ]]
    fi
}

installed_variant() {
    local file
    while IFS= read -r file; do
        is_installed "$1" "$file" && { printf '%s\n' "$file"; return 0; }
    done <<< "${variants[$1]}"
    return 1
}

exists() { [[ -e $1 || -L $1 ]]; }

## UI #########################################################################

# Runs inside fzf: preview SOURCE TARGET
preview() {
    if [[ $2 != "$HOME/.bashrc" && -f $2 && ! $1 -ef $2 ]]; then
        printf '\e[1;33mChanges compared to your current file\e[0m\n\n'
        diff -u --color=always --label current --label new "$2" "$1"
    elif command -v bat >/dev/null; then
        bat --color=always --style=plain "$1"
    elif command -v batcat >/dev/null; then
        batcat --color=always --style=plain "$1"
    else
        cat "$1"
    fi
}
export -f preview

# Rows on stdin: LABEL <tab> SOURCE <tab> TARGET <tab> KEY
menu() {
    local title=$1; shift
    SHELL=$BASH FZF_DEFAULT_OPTS='' FZF_DEFAULT_OPTS_FILE='' fzf \
        --ansi --delimiter='\t' --with-nth=1 --layout=reverse --height=80% \
        --border=rounded --margin=1,2 --padding=1 --info=hidden \
        --prompt='Search: ' --pointer='>' --marker='*' --header="$title" \
        --color='header:bold:blue,pointer:green,marker:green,prompt:blue,border:blue' \
        --preview-window='right:55%:wrap' "$@"
}

pick_targets() {
    local target first count note state
    while IFS= read -r target; do
        mapfile -t files <<< "${variants[$target]}"
        first=${files[0]} count=${#files[@]} note=
        (( count > 1 )) && note="$count variants"
        if state=$(installed_variant "$target"); then
            first=$state state="${green}installed${reset}"
        elif exists "$HOME/$target"; then
            state="${yellow}file exists${reset}"
        else
            state="${dim}not installed${reset}"
        fi
        printf '%-20s %s%-11s%s %s\t%s\t%s\t%s\n' "~/$target" "$dim" "$note" "$reset" "$state" \
            "$REPO/$first" "$HOME/$target" "$target"
    done < <(printf '%s\n' "${!variants[@]}" | LC_ALL=C sort) |
        menu $'Which dotfiles do you want?\nTab: select, Ctrl-A: all\nEnter: continue, Esc: quit\n ' \
            --multi --bind=ctrl-a:select-all --preview='preview {2} {3}' | cut -f4
}

pick_variant() {
    local target=$1 file current
    current=$(installed_variant "$target") || current=
    {
        # List the installed one first, so that Enter keeps it
        [[ -z $current ]] || printf '%s  %sinstalled%s\t%s\t%s\t%s\n' "$current" "$green" "$reset" \
            "$REPO/$current" "$HOME/$target" "$current"
        while IFS= read -r file; do
            [[ $file == "$current" ]] ||
                printf '%s\t%s\t%s\t%s\n' "$file" "$REPO/$file" "$HOME/$target" "$file"
        done <<< "${variants[$target]}"
    } | menu "Which variant of ~/$target?"$'\nEnter: choose, Esc: quit\n ' --preview='preview {2} {3}' | cut -f4
}

# What to do with an existing ~/.bashrc that is not our shim yet
pick_bashrc_mode() {
    local fresh="Start fresh (old file is only kept as backup)"
    [[ -z $no_backup ]] || fresh="Start fresh (old file is lost, no backup)"
    printf '%s\t%s\t%s\t%s\n' \
        "$fresh" ~/.bashrc ~/.bashrc fresh \
        "Keep its contents below the shared config" ~/.bashrc ~/.bashrc keep |
        menu $'You already have a ~/.bashrc (shown on the right)\nEnter: choose, Esc: quit\n ' \
            --preview='preview {2} {3}' | cut -f4
}

## Installing #################################################################

backup() {
    [[ -z $no_backup ]] || return 0
    local dest="$BACKUP_DIR/$1"
    mkdir -p "$(dirname "$dest")"
    # -P: a symlink is backed up as a symlink
    cp -aP -- "$HOME/$1" "$dest"
}

install_link() {
    local target=$1 dest="$HOME/$1" file=$2
    if exists "$dest"; then
        [[ -L $dest ]] && in_repo "$dest" || backup "$target"
        rm -rf -- "$dest"
    fi
    mkdir -p "$(dirname "$dest")"
    ln -s -- "$REPO/$file" "$dest"
    ok "~/$target ${dim}→ $file${reset}"
}

source_line() {
    local path="$REPO/$1"
    if [[ $path == "$HOME"/* ]]; then
        printf '. ~/%q' "${path#"$HOME"/}"
    else
        printf '. %q' "$path"
    fi
}

install_bashrc() {
    local file=$1 mode=$2 old='' new='' line replaced=

    exists ~/.bashrc && ! { [[ -L ~/.bashrc ]] && in_repo ~/.bashrc; } && backup .bashrc

    if [[ $mode == switch ]]; then
        # Already our shim: only touch the line that sources the shared config
        while IFS= read -r line || [[ -n $line ]]; do
            if [[ -z $replaced ]] && sourced_variant "$line" >/dev/null; then
                line=$(source_line "$file") replaced=1
            fi
            new+=$line$'\n'
        done < ~/.bashrc
    else
        [[ $mode == keep ]] && old=$(cat ~/.bashrc)
        new="# ~/.bashrc: local to this machine, not in git

# If not running interactively, don't do anything
[[ \$- != *i* ]] && return

# Shared config from the dotfiles repo
$(source_line "$file")

# Machine-specific settings go below (installers append here too)
${old:+$old$'\n'}"
    fi

    # Never write through a symlink
    [[ ! -L ~/.bashrc ]] || rm -- ~/.bashrc
    printf '%s' "$new" > ~/.bashrc
    ok "~/.bashrc ${dim}sources $file${reset}"
}

## Main #######################################################################

discover

selection=$(pick_targets) || abort
[[ -n $selection ]] || abort
mapfile -t targets <<< "$selection"

declare -A chosen=()
todo=() plan=() bashrc_mode=fresh
for target in "${targets[@]}"; do
    file=${variants[$target]}
    if [[ $file == *$'\n'* ]]; then
        file=$(pick_variant "$target") || abort
    fi
    chosen[$target]=$file

    if is_installed "$target" "$file"; then
        plan+=("  $green✓$reset ~/$target ${dim}already uses $file$reset")
        continue
    fi

    dest="$HOME/$target" note=
    # A parent folder that is itself a link into the repo would make us
    # overwrite the repo's own files
    ! in_repo "$(dirname "$dest")" || die "$(dirname "$dest") is a link into this repo, please remove it first"

    if [[ $target == .bashrc ]] && shim_source >/dev/null; then
        bashrc_mode=switch note="switch the shared config, keep local lines"
        [[ -n $no_backup ]] || note+=", back up first"
    elif [[ -L $dest ]] && in_repo "$dest"; then
        note="replaces the current link"
    elif [[ -d $dest && ! -L $dest ]]; then
        die "$dest is a folder, but the repo has a file there"
    elif exists "$dest"; then
        note="existing file will be backed up"
        [[ -z $no_backup ]] || note="${red}existing file will be overwritten, no backup"
        if [[ $target == .bashrc && -s $dest ]] && ! cmp -s "$dest" /etc/skel/.bashrc; then
            bashrc_mode=$(pick_bashrc_mode) || abort
            [[ $bashrc_mode == keep ]] && note+=", contents are kept"
        fi
    fi
    todo+=("$target")
    plan+=("  $blue+$reset ~/$target ${dim}→ $file$reset${note:+  $yellow$note$reset}")
done

printf '\n%sDotfiles%s\n\n' "$bold$blue" "$reset"
printf '%s\n' "${plan[@]}"
echo

if (( ${#todo[@]} == 0 )); then
    printf '%sNothing to do.%s\n' "$green" "$reset"
    exit 0
fi

if [[ -n $dry_run ]]; then
    printf '%sDry run, nothing was changed.%s\n' "$yellow" "$reset"
    exit 0
fi

read -rp "${bold}Install?${reset} [Y/n] " answer || abort
[[ -z $answer || $answer == [yYjJ]* ]] || abort
echo

for target in "${todo[@]}"; do
    if [[ $target == .bashrc ]]; then
        install_bashrc "${chosen[$target]}" "$bashrc_mode"
    else
        install_link "$target" "${chosen[$target]}"
    fi
done

echo
[[ ! -d $BACKUP_DIR ]] || printf '%sBackups are in %s%s\n' "$dim" "$BACKUP_DIR" "$reset"
printf '%sDone.%s Open a new shell to use the changes.\n' "$bold$green" "$reset"
