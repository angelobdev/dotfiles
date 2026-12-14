#!/usr/bin/env python3
"""Apply a wallpaper through hyprpaper (or the GNOME or Plasma background), persisting a managed local JPEG copy."""
from common import IMAGES, magick, replacing, write_atomic
from i18n import tr
import fcntl
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

def main():
    home = Path.home()
    state = Path(os.environ.get('XDG_STATE_HOME') or home / '.local/state') / 'desktop-session/wallpaper'
    default = Path(os.environ.get('XDG_DATA_HOME') or home / '.local/share') / 'wallpapers/desktop-night.jpg'
    state.mkdir(parents=True, exist_ok=True)
    current = state / 'current.jpg'
    # hyprpaper's stowed config uses the standard XDG path, matching the rest of this repo.
    with (state / '.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if sys.argv[1:] == ['--ensure']:
            if not current.is_file():
                if not default.is_file():
                    raise ValueError(tr('wallpaper.errors.defaultMissing'))
                replace_link(current, default)
            return
        if len(sys.argv) != 2:
            raise ValueError(tr('wallpaper.errors.usage'))
        original = default if sys.argv[1] == '--reset' else Path(sys.argv[1]).expanduser().resolve()
        # The theme current when the image was asked for: theme.py remembers an image only for the theme it was
        # chosen under, even when the theme changes during the conversion.
        theme = current_theme(home)
        if not original.is_file() or original.suffix.lower() not in IMAGES:
            raise ValueError(tr('wallpaper.errors.invalidImage'))
        digest = hashlib.sha256()
        with original.open('rb') as data:
            for block in iter(lambda: data.read(1024 * 1024), b''):
                digest.update(block)
        rendered = state / (digest.hexdigest()[:24] + '.jpg')
        if not rendered.is_file():
            with replacing(rendered, suffix='.jpg') as temporary:
                result = magick(str(original) + '[0]', '-auto-orient', '-quality', '92', temporary, timeout=45)
                if result.returncode != 0 or temporary.stat().st_size == 0:
                    raise ValueError(tr('wallpaper.errors.decode', [result.stderr.strip()[:400]]))
        show(rendered)
        replace_link(current, rendered)
        write_atomic(state / 'selection.json',
                     json.dumps({'source': str(original), 'rendered': str(rendered), 'theme': theme}, ensure_ascii=False) + '\n')
        # Keep the current image only: the original selected file is never modified.
        for cached in state.glob('*.jpg'):
            if cached != current and cached != rendered and not cached.is_symlink():
                cached.unlink()
        print(tr('wallpaper.applied', [original.name]))


def desktops():
    return [name.lower() for name in os.environ.get('XDG_CURRENT_DESKTOP', '').split(':') if name]


# The rendered image on screen: hyprpaper on Hyprland; on GNOME or Plasma (the Appearance app, desktop-appearance)
# the background of that desktop, which keeps its own copy of the path. Any other desktop tries hyprpaper as before.
def show(rendered):
    names = desktops()
    hyprland = 'hyprland' in names or (not names and os.environ.get('HYPRLAND_INSTANCE_SIGNATURE'))
    if not hyprland and ('gnome' in names or 'kde' in names):
        uri = rendered.as_uri()
        commands = [['gsettings', 'set', schema, key, uri] for schema, key in (
            ('org.gnome.desktop.background', 'picture-uri'), ('org.gnome.desktop.background', 'picture-uri-dark'),
            ('org.gnome.desktop.screensaver', 'picture-uri'))] if 'gnome' in names else [['plasma-apply-wallpaperimage', str(rendered)]]
        for command in commands:
            try:
                result = subprocess.run(command, capture_output=True, text=True, timeout=30)
            except OSError as error:
                raise ValueError(tr('wallpaper.errors.backgroundFailed', [str(error)])) from error
            if result.returncode != 0:
                raise ValueError(tr('wallpaper.errors.backgroundFailed', [(result.stderr or result.stdout).strip()[:300]]))
        return
    # The generated path contains no commas/newlines, so IPC filenames are unambiguous.
    applied = subprocess.run(['hyprctl', 'hyprpaper', 'wallpaper', ',' + str(rendered) + ',cover'],
        capture_output=True, text=True, timeout=10)
    if applied.returncode != 0 or 'error' in (applied.stdout + applied.stderr).lower():
        raise ValueError(tr('wallpaper.errors.applyFailed', [(applied.stderr or applied.stdout).strip()[:300]]))


def current_theme(home):
    try:
        path = Path(os.environ.get('XDG_STATE_HOME') or home / '.local/state') / 'desktop-theme/current.json'
        name = json.loads(path.read_text(encoding='utf-8')).get('theme')
    except (OSError, ValueError, AttributeError):
        return None
    return name if isinstance(name, str) else None


def replace_link(destination, target):
    # Unique name plus atomic rename: a failed conversion never replaces the prior selection.
    fd, name = tempfile.mkstemp(prefix='.current-', dir=destination.parent)
    os.close(fd)
    temporary = Path(name)
    temporary.unlink()
    try:
        temporary.symlink_to(target)
        os.replace(temporary, destination)
    finally:
        temporary.unlink(missing_ok=True)


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
