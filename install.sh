#!/usr/bin/env bash
# Symlinks the tracked config files into place.
#
# The repo is the source of truth. Every file in ./claude is symlinked into
# $HOME/.claude, and every file in ./shell is symlinked into $HOME, so
# editing the repo copy updates the live config.
# Re-run any time you add a new file. Idempotent.
#
# Usage:  ./install.sh [--force]
#   --force   replace an existing real file without keeping a .bak copy
set -euo pipefail

force=0
[[ "${1:-}" == "--force" ]] && force=1

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

link() {
    local file="$1" target="$2"
    local name
    name="$(basename "$target")"

    # Already the correct symlink? Skip.
    if [[ -L "$target" && "$(readlink "$target")" == "$file" ]]; then
        echo "OK    $name (already linked)"
        return
    fi

    # Something is in the way.
    if [[ -e "$target" || -L "$target" ]]; then
        if [[ $force -eq 0 && ! -L "$target" ]]; then
            cp "$target" "$target.bak"
            echo "BAK   $name -> $name.bak"
        fi
        rm -f "$target"
    fi

    ln -s "$file" "$target"
    echo "LINK  $name -> $file"
}

link_dir() {
    local source_dir="$1" target_dir="$2"

    if [[ ! -d "$source_dir" ]]; then
        echo "Source directory not found: $source_dir" >&2
        exit 1
    fi

    mkdir -p "$target_dir"

    local file
    for file in "$source_dir"/* "$source_dir"/.[!.]*; do
        [[ -e "$file" ]] || continue          # nothing to link
        link "$file" "$target_dir/$(basename "$file")"
    done
}

link_dir "$script_dir/claude" "$HOME/.claude"
link_dir "$script_dir/shell" "$HOME"

config_dir="${XDG_CONFIG_HOME:-$HOME/.config}"
mkdir -p "$config_dir/wezterm"
link "$script_dir/wezterm/wezterm.lua" "$config_dir/wezterm/wezterm.lua"
link "$script_dir/starship/starship.toml" "$config_dir/starship.toml"

win_home="$(wslpath "$(cmd.exe /C 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')" 2>/dev/null || true)"
if [[ -n "$win_home" && -f "$win_home/.kube/config" ]]; then
    mkdir -p "$HOME/.kube"
    link "$win_home/.kube/config" "$HOME/.kube/config"
fi

# One git config for both sides: under WSL ~/.gitconfig points at the Windows
# one, which install.ps1 links to the repo, plus the credential helper only
# WSL can run. Missing includes are ignored, so Windows skips it.
if [[ -n "$win_home" ]]; then
    if [[ -e "$win_home/.gitconfig" ]]; then
        link "$win_home/.gitconfig" "$HOME/.gitconfig"
    else
        echo "SKIP  .gitconfig (run install.ps1 on Windows first)"
    fi
    link "$script_dir/git/wsl.gitconfig" "$HOME/.gitconfig.wsl"
else
    link "$script_dir/git/.gitconfig" "$HOME/.gitconfig"
fi

if [[ -n "$win_home" && -f "$win_home/AppData/Roaming/ordo/config.toml" ]]; then
    mkdir -p "$config_dir/ordo"
    link "$win_home/AppData/Roaming/ordo/config.toml" "$config_dir/ordo/config.toml"
fi

# tmux plugins, pinned by commit so an update is a deliberate bump here.
pin() {
    local url="$1" dir="$2" commit="$3"
    if [[ ! -d "$dir/.git" ]]; then
        git clone -q "$url" "$dir"
    fi
    if [[ "$(git -C "$dir" rev-parse HEAD)" != "$commit" ]]; then
        git -C "$dir" fetch -q origin
        git -C "$dir" checkout -q "$commit"
    fi
    echo "PIN   $(basename "$dir") @ ${commit:0:7}"
}

tmux_plugins="${XDG_DATA_HOME:-$HOME/.local/share}/tmux/plugins"
mkdir -p "$tmux_plugins"
pin https://github.com/tmux-plugins/tmux-resurrect.git "$tmux_plugins/tmux-resurrect" cff343cf9e81983d3da0c8562b01616f12e8d548
pin https://github.com/tmux-plugins/tmux-continuum.git "$tmux_plugins/tmux-continuum" 0698e8f4b17d6454c71bf5212895ec055c578da0

tmux_version=3.8a
tmux_sha256=fabf29af2d69e2760f3d07aed912f281907290a25ec4459e31e4b8cff154d0c9
tmux_prefix="$HOME/.local/opt/tmux-$tmux_version"
if [[ ! -x "$tmux_prefix/bin/tmux" ]]; then
    missing=()
    for pkg in build-essential pkg-config libevent-dev libncurses-dev bison; do
        dpkg -s "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        echo "SKIP  tmux $tmux_version (run: sudo apt install -y ${missing[*]})"
    else
        build_dir="$(mktemp -d)"
        curl -fsSL -o "$build_dir/tmux.tar.gz" "https://github.com/tmux/tmux/releases/download/$tmux_version/tmux-$tmux_version.tar.gz"
        echo "$tmux_sha256  $build_dir/tmux.tar.gz" | sha256sum -c --quiet
        tar xzf "$build_dir/tmux.tar.gz" -C "$build_dir"
        (cd "$build_dir/tmux-$tmux_version" && ./configure --enable-sixel --prefix="$tmux_prefix" >/dev/null && make -j"$(nproc)" >/dev/null 2>&1 && make install >/dev/null)
        rm -rf "$build_dir"
        echo "BUILD tmux $tmux_version"
    fi
fi
if [[ -x "$tmux_prefix/bin/tmux" ]]; then
    running="$(command tmux display-message -p '#{version}' 2>/dev/null || true)"
    if [[ -n "$running" && "$running" != "$tmux_version" ]]; then
        echo "SKIP  tmux link (a tmux $running server is running; stop it, then re-run to switch)"
    else
        mkdir -p "$HOME/.local/bin"
        link "$tmux_prefix/bin/tmux" "$HOME/.local/bin/tmux"
    fi
fi

echo
echo "Done."
