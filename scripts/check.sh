#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
for script in "$repo"/shell/.local/bin/*; do bash -n "$script"; done
bash -n "$repo/scripts/tablet-auth.sh"
sh -n "$repo/scripts/privileged/desktop-fingerprint"
for script in "$repo"/scripts/system/desktop-*; do bash -n "$script"; done
bash -n "$repo/scripts/tests/install-container.sh"
bash -n "$repo/scripts/tests/install-container-arch.sh"
if command -v zsh >/dev/null; then
    for script in "$repo/zsh/.zshenv" "$repo/zsh/.config/zsh/.zshrc" "$repo"/zsh/.config/zsh/*; do zsh -n "$script"; done
fi
# compile() also catches errors ast.parse accepts (e.g. return outside a function); it writes no bytecode.
python3 - "$repo/scripts/stow.py" "$repo/scripts/install-hypr-plugins.py" "$repo/scripts/install-desktop.py" "$repo/scripts/install-tui.py" "$repo/scripts/release.py" "$repo"/scripts/install/*.py "$repo/scripts/check-i18n.py" "$repo/scripts/check-links.py" "$repo"/scripts/tests/test_*.py "$repo/scripts/hyprpm/build.py" "$repo/scripts/hyprpm/bundle.py" "$repo"/shell/.local/libexec/desktop/*.py "$repo/shell/.local/libexec/desktop/steamrt-ui/_v2-entry-point" "$repo/scripts/privileged/root-broker" "$repo/shell/.local/libexec/desktop/root/sudo" <<'PY'
import pathlib, sys
for path in sys.argv[1:]:
    compile(pathlib.Path(path).read_text(encoding='utf-8'), path, 'exec')
PY
python3 "$repo/scripts/check-i18n.py"
# Needs python3-cmarkgfm, the Markdown engine GitHub uses.
if python3 -c 'import cmarkgfm' 2>/dev/null; then
    python3 "$repo/scripts/check-links.py"
fi
# From here on a failure is noted and the rest still runs: one must not hide the others. They are listed at the end.
failed=()
# The workflow sets CHECK_NO_SKIPS: it installs every tool, so a test skipped there is a package missing from its
# list. On a computer without the tool, the skip is fine.
run_test() {
    [[ -n ${CHECK_NO_SKIPS:-} ]] || { python3 "$1"; return; }
    local output status=0
    output=$(python3 "$1" -v 2>&1) || status=$?
    printf '%s\n' "$output"
    # The count in the last line of unittest, or the line of test_desktop_files.py.
    if grep -qE '^(OK|FAILED) \(.*skipped=|^test_[a-z_]+\.py: skipped \(' <<<"$output"; then
        echo "${1##*/}: skipped tests count as failures with CHECK_NO_SKIPS." >&2
        status=1
    fi
    return "$status"
}
for test in "$repo"/scripts/tests/test_*.py; do run_test "$test" || failed+=("${test##*/}"); done
# Same flags gaming.py uses when it caches the Steam UI library.
if command -v cc >/dev/null; then
    cc -Wall -Wextra -Werror -shared -fPIC -O2 -o /dev/null "$repo/shell/.local/libexec/desktop/steam-scale.c" -ldl || failed+=(steam-scale.c)
fi
# The gestures of desktop-hypr, without a compositor.
if command -v c++ >/dev/null; then
    touch_test=$(mktemp)
    { c++ -std=c++23 -Wall -Wextra -Werror -D_GLIBCXX_ASSERTIONS -o "$touch_test" "$repo/scripts/tests/test_touch.cpp" && "$touch_test"; } || failed+=(test_touch.cpp)
    rm -f "$touch_test"
fi
if command -v desktop-file-validate >/dev/null; then
    desktop-file-validate --no-hints "$repo"/shell/.local/share/applications/*.desktop "$repo"/steam-hidpi/.local/share/applications/*.desktop ||
        failed+=(desktop-file-validate)
fi
# Qt's tools: /usr/lib64 on Fedora, /usr/lib on Arch.
qt=/usr/lib64/qt6/bin
[[ -d $qt ]] || qt=/usr/lib/qt6/bin
# Quickshell ships no qmltypes: skip type-resolution categories, keep syntax and QML errors.
qmllint=$qt/qmllint
if [[ -x $qmllint ]]; then
    lint_status=0
    lint=$(find "$repo/quickshell/.config/quickshell/desktop" -name '*.qml' -print0 |
        xargs -0 "$qmllint" --import disable --unqualified disable --unresolved-type disable \
            --required disable --missing-property disable --incompatible-type disable --unused-imports disable 2>&1) || lint_status=1
    printf '%s\n' "$lint"
    # qmllint only warns about these two, but Quickshell refuses the whole configuration: a property bound twice,
    # and a property named as one of its base type (scale, border): the shell does not start with either.
    if grep -qE '\[(duplicate-property-binding|property-override)\]' <<<"$lint"; then
        echo 'qmllint: a duplicate binding or a property that overrides one of its base type stops the shell from loading.' >&2
        lint_status=1
    fi
    ((lint_status == 0)) || failed+=(qmllint)
fi
# Pure JS helpers of the shell (dock layout); offscreen, no compositor needed.
qmltestrunner=$qt/qmltestrunner
if [[ -x $qmltestrunner ]]; then
    # In the C locale, as the containers of the workflow run it: an order or a format that follows the locale of
    # the desktop passes here and fails there.
    LC_ALL=C QT_QPA_PLATFORM=offscreen "$qmltestrunner" -silent -input "$repo/scripts/tests" || failed+=('tst_*.qml')
fi
# The hyprctl eval entry points of config/displays.lua, tablet.lua, console.lua, util.lua and showdesktop.lua, which --verify-config never runs: a stub of hl, a temporary state.
if command -v lua >/dev/null; then
    state=$(mktemp -d)
    XDG_STATE_HOME="$state" lua "$repo/scripts/tests/test_displays.lua" || failed+=(test_displays.lua)
    lua "$repo/scripts/tests/test_console.lua" || failed+=(test_console.lua)
    lua "$repo/scripts/tests/test_installed.lua" || failed+=(test_installed.lua)
    lua "$repo/scripts/tests/test_util.lua" || failed+=(test_util.lua)
    XDG_RUNTIME_DIR="$state" lua "$repo/scripts/tests/test_showdesktop.lua" || failed+=(test_showdesktop.lua)
    rm -rf "$state"
fi
XDG_CONFIG_HOME="$repo/hypr/.config" Hyprland --verify-config -c "$repo/hypr/.config/hypr/hyprland.lua" ||
    failed+=('Hyprland --verify-config')
if ((${#failed[@]})); then
    printf '\nFailed:\n' >&2
    printf '  %s\n' "${failed[@]}" >&2
    exit 1
fi
printf '\nTo check QML in the session: qs -p "%s/quickshell/.config/quickshell/desktop"\n' "$repo"
