#!/usr/bin/env python3
"""The files on the desktop (the XDG Desktop folder), for the icons the shell draws (services/DesktopFiles.qml).

watch: prints the list of them (below) as JSON at start and again whenever the folder changes.
open PATH: starts an application shortcut, opens anything else with its default application.
rename PATH NAME, trash PATH..., move FOLDER PATH...: never over a file that exists.
What cannot be done is said in a notification.
"""
from i18n import tr
import json
import os
from pathlib import Path
import subprocess
import sys

import gi
gi.require_version('Gio', '2.0')
gi.require_version('GioUnix', '2.0')
from gi.repository import Gio, GioUnix, GLib  # noqa: E402

ATTRIBUTES = 'standard::*,thumbnail::path,access::can-execute'
# Images drawn themselves until a file manager has made their thumbnail, up to this size.
IMAGES = {'image/png', 'image/jpeg', 'image/webp', 'image/gif', 'image/svg+xml'}
IMAGE_BYTES = 20 * 1024 * 1024


# None when there is no such folder: xdg-user-dirs points a disabled one at the home folder itself.
def folder():
    path = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DESKTOP)
    if not path or os.path.realpath(path) == os.path.realpath(Path.home()):
        return None
    return path


# The application a .desktop file starts. Only an executable one, as in other file managers: a downloaded file must
# not pass for an application with a name and an icon of its choice.
def shortcut(path):
    if not str(path).endswith('.desktop') or not os.access(path, os.X_OK):
        return None
    try:
        return GioUnix.DesktopAppInfo.new_from_filename(str(path))
    except TypeError:
        return None


def icons(icon):
    if isinstance(icon, Gio.ThemedIcon):
        return icon.get_names()
    if isinstance(icon, Gio.FileIcon):
        return [icon.get_file().get_path() or '']
    return []


def entry(info, directory):
    path = os.path.join(directory, info.get_name())
    kind = info.get_content_type() or ''
    app = shortcut(path)
    thumbnail = info.get_attribute_byte_string('thumbnail::path') or ''
    if not thumbnail and kind in IMAGES and info.get_size() <= IMAGE_BYTES:
        thumbnail = path
    return {
        'path': path,
        'file': info.get_name(),
        'name': app.get_name() if app else info.get_display_name(),
        'icons': icons(app.get_icon() if app else info.get_icon()),
        'image': '' if app else thumbnail,
        'folder': info.get_file_type() == Gio.FileType.DIRECTORY,
        'shortcut': app is not None,
    }


# By name, whatever the case. Hidden files and backups (name~) stay out.
def entries(directory):
    try:
        found = [entry(info, directory) for info in Gio.File.new_for_path(directory).enumerate_children(ATTRIBUTES, Gio.FileQueryInfoFlags.NONE, None)
                 if not info.get_is_hidden() and not info.get_is_backup()]
    except GLib.Error:
        return []
    return sorted(found, key=lambda item: (item['name'].casefold(), item['file']))


def watch():
    directory = folder()
    loop = GLib.MainLoop()
    state = {'printed': None, 'pending': 0}

    def update():
        state['pending'] = 0
        listed = entries(directory) if directory else []
        if listed != state['printed']:
            print(json.dumps(listed), flush=True)
            state['printed'] = listed
        return GLib.SOURCE_REMOVE

    # Copying many files says so once for each.
    def changed(*_):
        if not state['pending']:
            state['pending'] = GLib.timeout_add(200, update)

    update()
    if directory:
        monitor = Gio.File.new_for_path(directory).monitor_directory(Gio.FileMonitorFlags.WATCH_MOVES, None)
        monitor.connect('changed', changed)
    loop.run()


def failed(message):
    subprocess.run(['notify-send', tr('desktopIcons.title'), message], check=False)
    return 1


def rename(path, name):
    source = Path(path)
    if not name or '/' in name or name in ('.', '..'):
        return failed(tr('desktopIcons.errors.name'))
    target = source.with_name(name)
    if target == source:
        return 0
    return relocate(source, target)


# Never over a file that is there: Gio refuses it without the OVERWRITE flag.
def relocate(source, target):
    try:
        Gio.File.new_for_path(str(source)).move(Gio.File.new_for_path(str(target)), Gio.FileCopyFlags.NOFOLLOW_SYMLINKS, None, None, None)
    except GLib.Error as error:
        if error.matches(Gio.io_error_quark(), Gio.IOErrorEnum.EXISTS):
            return failed(tr('desktopIcons.errors.exists', [target.name]))
        return failed(tr('desktopIcons.errors.move', [source.name, error.message]))
    return 0


def move(directory, paths):
    return max([relocate(Path(path), Path(directory) / Path(path).name) for path in paths], default=0)


def trash(paths):
    result = 0
    for path in paths:
        try:
            Gio.File.new_for_path(path).trash(None)
        except GLib.Error as error:
            result = failed(tr('desktopIcons.errors.trash', [Path(path).name, error.message]))
    return result


def open_file(path):
    # gio launch also waits for what an application started over D-Bus needs.
    os.execvp('gio', ['gio', 'launch', path] if shortcut(path) else ['gio', 'open', path])


def main(arguments):
    if arguments == ['watch']:
        watch()
    elif len(arguments) == 2 and arguments[0] == 'open':
        open_file(arguments[1])
    elif len(arguments) == 3 and arguments[0] == 'rename':
        return rename(arguments[1], arguments[2])
    elif len(arguments) >= 3 and arguments[0] == 'move':
        return move(arguments[1], arguments[2:])
    elif len(arguments) >= 2 and arguments[0] == 'trash':
        return trash(arguments[1:])
    else:
        print('Usage: desktop_files.py {watch|open PATH|rename PATH NAME|move FOLDER PATH...|trash PATH...}', file=sys.stderr)
        return 2
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
