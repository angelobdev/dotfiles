#!/usr/bin/env bash
# desktop-hypr took the place of hyprbars: the license building it left in the home, outside hyprpm.
set -euo pipefail
folder=$HOME/.local/share/licenses/hyprbars
rm -f -- "$folder/LICENSE"
[[ ! -d $folder ]] || rmdir --ignore-fail-on-non-empty -- "$folder"
