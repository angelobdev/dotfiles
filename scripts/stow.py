#!/usr/bin/env python3
"""Manage the explicit GNU Stow packages; back up conflicting leaf files on apply."""
from argparse import ArgumentParser
from datetime import datetime
from pathlib import Path
import os
import re
import shutil
import signal
import subprocess
import sys

PACKAGES = ('hypr', 'quickshell', 'shell', 'hypridle', 'hyprlock', 'hyprpaper', 'gtk', 'kitty', 'fastfetch', 'portals', 'udiskie', 'electron', 'zsh')
# Linked only when asked for (install-desktop.py profiles); remove unlinks them too.
OPTIONAL = ('steam-hidpi',)
ROOT = Path(__file__).resolve().parents[1]
parser = ArgumentParser(description=__doc__)
parser.add_argument('action', choices=('dry-run', 'apply', 'remove'))
parser.add_argument('--with', dest='optional', action='append', default=[], choices=OPTIONAL, help='also link this optional package')
parser.add_argument('--target', type=Path, default=Path.home(), help='Stow target (default: home)')
args = parser.parse_args()
selected = (*PACKAGES, *dict.fromkeys(args.optional))
target = args.target.expanduser().absolute()
if not target.is_dir():
    parser.error(f'Target directory does not exist: {target}')
if not shutil.which('stow'):
    install = 'sudo pacman -S stow' if Path('/etc/arch-release').exists() else 'sudo dnf install stow'
    parser.error('Install GNU Stow first: ' + install)

command = ['stow', '--dir', str(ROOT), '--target', str(target), '--no-folding', '--verbose', r'--ignore=__pycache__|\.py[co]$']
if args.action == 'remove':
    sys.exit(subprocess.call(command + ['--delete', *PACKAGES, *OPTIONAL]))

conflicts = []
for package in selected:
    package_root = ROOT / package
    for source in sorted(package_root.rglob('*')):
        if source.is_dir() or '__pycache__' in source.parts or source.suffix in ('.pyc', '.pyo'):
            continue
        destination = target / source.relative_to(package_root)
        # Refuse redirects/collisions in parent directories before changing anything.
        parent = destination.parent
        while parent != target:
            if parent.is_symlink() or (parent.exists() and not parent.is_dir()):
                parser.error(f'Parent must be a real directory: {parent}')
            parent = parent.parent
        if destination.is_symlink() and destination.resolve() == source.resolve():
            continue
        if destination.exists() or destination.is_symlink():
            if destination.is_dir() and not destination.is_symlink():
                parser.error(f'Refusing to replace a directory: {destination}')
            conflicts.append(destination)

if args.action == 'dry-run':
    for path in conflicts:
        print(f'Will back up on apply: {path}', flush=True)
    # Apply moves these aside before Stow runs, so the simulation leaves them out: Stow would abort on them otherwise.
    # Stow matches each --ignore against the path relative to the target, with \z appended: ^ makes it exact.
    skipped = [f'--ignore=^{re.escape(str(path.relative_to(target)))}' for path in conflicts]
    sys.exit(subprocess.call(command + skipped + ['--simulate', '--stow', *selected]))

backup = None
moved = []
try:
    if conflicts:
        # An empty XDG_STATE_HOME counts as unset, as in the installer: backups never land in the working directory.
        state = Path(os.environ.get('XDG_STATE_HOME') or str(target / '.local/state'))
        backup = state / 'dotfiles/backups' / datetime.now().strftime('%Y%m%d-%H%M%S-%f')
        for path in conflicts:
            saved = backup / path.relative_to(target)
            saved.parent.mkdir(parents=True, exist_ok=True)
            # Noted before the move: Ctrl+C can come right after it.
            moved.append((path, saved))
            shutil.move(str(path), str(saved))
        print(f'Backup: {backup}', flush=True)
    # Check the entire transaction before creating any links.
    subprocess.run(command + ['--simulate', '--stow', *selected], check=True)
    subprocess.run(command + ['--stow', *selected], check=True)
except BaseException:
    # Ctrl+C too, and a second one does not stop the files on their way back.
    signal.signal(signal.SIGINT, signal.SIG_IGN)
    for original, saved in reversed(moved):
        # Never overwrite a new file that appeared while Stow was running, nor one that was not moved yet.
        if os.path.lexists(saved) and not os.path.lexists(original):
            shutil.move(str(saved), str(original))
    raise
