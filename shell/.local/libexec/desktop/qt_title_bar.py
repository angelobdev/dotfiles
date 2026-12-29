#!/usr/bin/env python3
"""Builds the title bar of the Qt 6 applications (native/qt-title-bar) for the Qt installed here, at login: it uses Qt's
private interface, so each version of Qt needs its own. Nothing to do while neither changed. Without it, or with one that
does not load, desktop-hypr finds none for the application and gives it the bar of the desktop."""
from common import write_atomic
import fcntl
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

SOURCE = Path(__file__).resolve().parents[4] / 'native/qt-title-bar'


# QT_PLUGIN_PATH in session.lua.
FOLDER = Path(os.environ.get('XDG_DATA_HOME') or Path.home() / '.local/share') / 'dotfiles/qt-plugins'


MODULES = ('Core', 'Gui', 'WaylandClient', 'WaylandGlobal')


def output(*command):
    return subprocess.run(command, capture_output=True, text=True, check=True, timeout=30).stdout.strip()


def qt():
    # Version, headers and the folder of moc.
    tool = shutil.which('qtpaths6') or shutil.which('qmake6')
    if not tool:
        raise RuntimeError('qtpaths6 is missing')
    flag = '--query' if tool.endswith('qtpaths6') else '-query'
    return tuple(output(tool, flag, name) for name in ('QT_VERSION', 'QT_INSTALL_HEADERS', 'QT_INSTALL_LIBEXECS'))


def library(version):
    return FOLDER / 'wayland-decoration-client' / ('libdesktop-%s.so' % '.'.join(version.split('.')[:2]))


def wanted(version):
    digest = hashlib.sha256(b''.join(path.read_bytes() for path in sorted(SOURCE.iterdir()))).hexdigest()[:16]
    return {'qt': version, 'source': digest}


def built():
    try:
        return json.loads((FOLDER / 'built.json').read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return None


def compile_to(folder, version, headers, libexec):
    private = Path(headers) / 'QtWaylandClient' / version / 'QtWaylandClient/private'
    if not private.is_dir():
        raise RuntimeError(f"Qt's private headers are missing for {version} (qt6-qtbase-private-devel on Fedora)")
    flags = output('pkg-config', '--cflags', 'Qt6Gui', 'wayland-client', 'xkbcommon').split() + ['-I' + str(folder)]
    for module in MODULES:
        base = f'{headers}/Qt{module}'
        flags += [f'-I{base}', f'-I{base}/{version}', f'-I{base}/{version}/Qt{module}']
    source, result = SOURCE / 'title-bar.cpp', folder / 'title-bar.so'
    subprocess.run([f'{libexec}/moc', *flags, str(source), '-o', str(folder / 'title-bar.moc')], check=True, timeout=60)
    subprocess.run(['g++', '-O2', '-fPIC', '-shared', '-std=c++20', *flags, str(source), '-o', str(result),
                    '-lQt6WaylandClient', '-lQt6Gui', '-lQt6Core'], check=True, timeout=300)
    # Every symbol now: one missing would be found by the application, left with no title bar at all.
    subprocess.run([sys.executable, '-c', 'import ctypes, os, sys; ctypes.CDLL(sys.argv[1], os.RTLD_NOW)', str(result)], check=True, timeout=60)
    return result


def ensure():
    version, headers, libexec = qt()
    target = library(version)
    if target.is_file() and built() == wanted(version):
        return False
    target.parent.mkdir(parents=True, exist_ok=True)
    with open(FOLDER / '.lock', 'w') as lock, tempfile.TemporaryDirectory(dir=FOLDER) as folder:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            result = compile_to(Path(folder), version, headers, libexec)
        except Exception:
            # One of an older build of this Qt may not load either.
            target.unlink(missing_ok=True)
            raise
        os.replace(result, target)
    for other in target.parent.glob('libdesktop-*.so'):
        if other != target:
            other.unlink()
    write_atomic(FOLDER / 'built.json', json.dumps(wanted(version)) + '\n')
    return True


if __name__ == '__main__':
    try:
        print('Built.' if ensure() else 'Up to date.')
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(f'The title bar of the Qt applications was not built: {error}')
