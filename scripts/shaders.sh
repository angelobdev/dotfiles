#!/usr/bin/env bash
# Compile the shaders of the shell (assets/shaders/*.frag) to the .qsb files Qt loads, both in the repository.
# Needs qsb: qt6-qtshadertools on Fedora, qt6-shadertools on Arch.
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
qsb=/usr/lib64/qt6/bin/qsb
[[ -x $qsb ]] || qsb=/usr/lib/qt6/bin/qsb
for shader in "$repo"/quickshell/.config/quickshell/desktop/assets/shaders/*.frag; do
    "$qsb" --glsl "300 es,330" -o "$shader.qsb" "$shader"
done
