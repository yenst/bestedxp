#!/usr/bin/env bash
# Links this repo into the WoW Forever install as Interface/AddOns/BestedXP
# so edits show up in game after a /reload.
# Pass --copy to copy only the runtime addon files.
#   tools/install.sh [--copy] [WOW_DIR]
set -euo pipefail

mode=link
if [[ "${1:-}" == "--copy" ]]; then
    mode=copy
    shift
fi

repo="$(cd "$(dirname "$0")/.." && pwd)"
wow="${1:-${WOW_DIR:-$HOME/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft}}"
installed=0

for flavor in _forever_; do
    [[ -d "$wow/$flavor" ]] || continue
    addons="$wow/$flavor/Interface/AddOns"
    mkdir -p "$addons"
    rm -rf "$addons/BestedXP"
    if [[ $mode == link ]]; then
        ln -s "$repo" "$addons/BestedXP"
    else
        mkdir "$addons/BestedXP"
        cp -r "$repo"/BestedXP.toc "$repo"/Bindings.xml "$repo"/embeds.xml "$repo"/*.lua "$repo"/Media "$addons/BestedXP/"
        if [[ -d "$repo/Libs" ]]; then
            cp -r "$repo/Libs" "$addons/BestedXP/"
        fi
    fi
    echo "$mode: $addons/BestedXP"
    installed=$((installed + 1))
done

if [[ $installed -eq 0 ]]; then
    echo "No _forever_ folder under: $wow" >&2
    exit 1
fi
