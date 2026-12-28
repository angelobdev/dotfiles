#!/usr/bin/env python3
"""What happens to a screenshot of the shell (quickshell services/Capture.qml).

  save FILE WxH          into Pictures/Screenshots, to the clipboard, and announced: a click opens it, a button shows its folder
  text|qr|ask FILE WxH   to desktop-area
  failed                 only announced

WxH is the size of the picture: the shell renders whole logical pixels, up to one more on each side.
"""
from datetime import datetime
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

from i18n import tr

AREA = Path.home() / '.local/bin/desktop-area'


def pictures():
    try:
        found = subprocess.run(['xdg-user-dir', 'PICTURES'], capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        found = ''
    # Without a folder of its own, xdg-user-dir answers with the home.
    return Path(found) if found and Path(found) != Path.home() else Path.home() / 'Pictures'


def cut(path, size):
    """The picture without what is beyond its size. Left as it is when it cannot be cut: a pixel too much is no loss."""
    with open(path, 'rb') as picture:
        header = picture.read(24)
    if header[:8] != b'\x89PNG\r\n\x1a\n' or header[16:24] == b''.join(int(side).to_bytes(4, 'big') for side in size.split('x')):
        return
    result = f'{path}.cut.png'
    try:
        done = subprocess.run(['magick', path, '-crop', f'{size}+0+0', '+repage', '-define', 'png:compression-level=4', result], check=False, timeout=30).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        done = False
    if done:
        os.replace(result, path)
    else:
        Path(result).unlink(missing_ok=True)


def place(source, folder, now):
    """Moves the picture into the folder under the time it was taken; a second one in that second gets a number."""
    folder.mkdir(parents=True, exist_ok=True)
    stem = now.strftime('Screenshot From %Y-%m-%d %H-%M-%S')
    for number in range(1, 1000):
        target = folder / (f'{stem}.png' if number == 1 else f'{stem} ({number}).png')
        try:
            # Taken by whoever creates it, so nothing is ever overwritten.
            os.close(os.open(target, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o644))
        except FileExistsError:
            continue
        try:
            shutil.copyfile(source, target)
        except OSError:
            target.unlink(missing_ok=True)
            raise
        Path(source).unlink(missing_ok=True)
        return target
    raise FileExistsError(stem)


def announce(title, body='', *options):
    command = ['notify-send', f'--app-name={tr("capture.title")}', *options, '--', title, body]
    return subprocess.run(command, capture_output=True, text=True, check=False).stdout.strip()


def save(source):
    try:
        target = place(source, pictures() / 'Screenshots', datetime.now())
    except OSError as error:
        announce(tr('capture.failed'), str(error), '--app-icon=dialog-error-symbolic')
        return 1
    copied = False
    try:
        with target.open('rb') as picture:
            copied = subprocess.run(['wl-copy', '--type', 'image/png'], stdin=picture, check=False, timeout=10).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        pass
    # Stays until the notification is answered or gone.
    answer = announce(tr('capture.saved' if copied else 'capture.savedOnly'), target.name, '--app-icon=image-x-generic-symbolic',
                      f'--hint=string:image-path:{target}', f'--action=default={tr("capture.open")}', f'--action=folder={tr("capture.showFolder")}')
    if answer == 'default':
        subprocess.run(['xdg-open', str(target)], check=False)
    elif answer == 'folder':
        subprocess.run(['xdg-open', str(target.parent)], check=False)
    return 0


def main(arguments):
    if len(arguments) == 3 and arguments[0] in ('save', 'text', 'qr', 'ask') and re.fullmatch(r'[1-9]\d*x[1-9]\d*', arguments[2]):
        action, path, size = arguments
        cut(path, size)
        if action == 'save':
            return save(path)
        os.execv(AREA, [str(AREA), action, path])
    if arguments == ['failed']:
        announce(tr('capture.failed'), '', '--app-icon=dialog-error-symbolic')
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
