#!/usr/bin/env python3
"""The folder and the trash of the dock (services/DockPlaces.qml).

watch [FOLDER]: prints both as JSON at start and again whenever one changes; without FOLDER, the Downloads folder.
choose [FOLDER]: asks for a folder with the file dialog of the desktop, from FOLDER, and prints it.
trash PATH...: moves files to the trash. What cannot be done is said in a notification.
"""
from i18n import tr
import json
import os
from pathlib import Path
import sys

from desktop_files import ATTRIBUTES, entry, icons, trash
from gi.repository import Gio, GLib

# The most a fan has room for; the shell shows those that fit the screen.
NEWEST = 12
# A download that grows says so many times a second: the end of each write is enough.
EVENTS = {Gio.FileMonitorEvent.CHANGES_DONE_HINT, Gio.FileMonitorEvent.CREATED, Gio.FileMonitorEvent.DELETED, Gio.FileMonitorEvent.MOVED_IN,
          Gio.FileMonitorEvent.MOVED_OUT, Gio.FileMonitorEvent.RENAMED}


def folder(path):
    if path:
        return os.path.abspath(os.path.expanduser(path))
    return GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOWNLOAD) or str(Path.home() / 'Downloads')


# The last files to arrive first. The kind of a file is read from its contents, so only for the ones shown.
def newest(directory):
    found = []
    children = Gio.File.new_for_path(directory).enumerate_children('standard::name,standard::is-hidden,standard::is-backup,time::changed,time::changed-usec',
                                                                  Gio.FileQueryInfoFlags.NONE, None)
    for info in children:
        if not info.get_is_hidden() and not info.get_is_backup():
            changed = (info.get_attribute_uint64('time::changed'), info.get_attribute_uint32('time::changed-usec'))
            found.append((changed, info.get_name()))
    files = []
    for _, name in sorted(found, reverse=True)[:NEWEST]:
        try:
            info = Gio.File.new_for_path(os.path.join(directory, name)).query_info(ATTRIBUTES, Gio.FileQueryInfoFlags.NONE, None)
        except GLib.Error:
            continue
        files.append(entry(info, directory))
    return files, len(found)


def described(directory):
    result = {'path': directory, 'name': os.path.basename(directory) or directory, 'icons': ['folder'], 'found': False, 'count': 0, 'files': []}
    try:
        info = Gio.File.new_for_path(directory).query_info('standard::display-name,standard::icon', Gio.FileQueryInfoFlags.NONE, None)
        result['files'], result['count'] = newest(directory)
    except GLib.Error:
        return result
    return {**result, 'name': info.get_display_name(), 'icons': icons(info.get_icon()), 'found': True}


# Of every disk, as the file manager shows it. None without GVfs: then there is no trash to show.
def trashed():
    try:
        info = Gio.File.new_for_uri('trash:///').query_info('trash::item-count', Gio.FileQueryInfoFlags.NONE, None)
    except GLib.Error:
        return None
    return info.get_attribute_uint32('trash::item-count')


def watch(directory):
    state = {'printed': None, 'pending': 0}

    def update():
        state['pending'] = 0
        current = {'folder': described(directory), 'trash': trashed()}
        if current != state['printed']:
            print(json.dumps(current), flush=True)
            state['printed'] = current
        return GLib.SOURCE_REMOVE

    def changed(_monitor, _file, _other, event):
        if event in EVENTS and not state['pending']:
            state['pending'] = GLib.timeout_add(300, update)

    monitors = []
    for place in (Gio.File.new_for_path(directory), Gio.File.new_for_uri('trash:///')):
        try:
            monitor = place.monitor_directory(Gio.FileMonitorFlags.WATCH_MOVES, None)
        except GLib.Error:
            continue
        monitor.connect('changed', changed)
        monitors.append(monitor)
    update()
    GLib.MainLoop().run()


# The portal's own dialog, as applications open it. Nothing is printed when it is cancelled.
def choose(directory):
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    token = f'dock{os.getpid()}'
    request = f'/org/freedesktop/portal/desktop/request/{bus.get_unique_name()[1:].replace(".", "_")}/{token}'
    loop = GLib.MainLoop()
    result = []

    def answered(_bus, _sender, _path, _interface, _signal, parameters):
        code, values = parameters.unpack()
        if code == 0:
            result.extend(values.get('uris', []))
        loop.quit()

    bus.signal_subscribe('org.freedesktop.portal.Desktop', 'org.freedesktop.portal.Request', 'Response', request, None, Gio.DBusSignalFlags.NONE, answered)
    options = {'handle_token': GLib.Variant('s', token), 'directory': GLib.Variant('b', True),
               'current_folder': GLib.Variant('ay', os.fsencode(directory) + b'\0')}
    try:
        bus.call_sync('org.freedesktop.portal.Desktop', '/org/freedesktop/portal/desktop', 'org.freedesktop.portal.FileChooser', 'OpenFile',
                      GLib.Variant('(ssa{sv})', ('', tr('dock.folder.choose'), options)), None, Gio.DBusCallFlags.NONE, -1, None)
    except GLib.Error as error:
        print(error.message, file=sys.stderr)
        return 1
    loop.run()
    path = Gio.File.new_for_uri(result[0]).get_path() if result else None
    if path:
        print(path)
    return 0


def main(arguments):
    if arguments[:1] == ['watch'] and len(arguments) <= 2:
        watch(folder(''.join(arguments[1:])))
    elif arguments[:1] == ['choose'] and len(arguments) <= 2:
        return choose(folder(''.join(arguments[1:])))
    elif arguments[:1] == ['trash'] and len(arguments) >= 2:
        return trash(arguments[1:])
    else:
        print('Usage: dock_places.py {watch [FOLDER]|choose [FOLDER]|trash PATH...}', file=sys.stderr)
        return 2
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
