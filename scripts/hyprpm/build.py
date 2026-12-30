#!/usr/bin/env python3
"""The builds of the plugins, shared between preparation and hyprpm's build sandbox."""
import hashlib
import inspect
from pathlib import Path
import shutil
import subprocess
import sys

# What each plugin builds. The only one is ours: its source is in this repository, so it has neither a remote nor a pin.
PLUGINS = {'desktop-hypr': 'desktop-hypr.so'}
# Its source: beside this file in the bundle hyprpm clones, in native/ in the repository.
HERE = Path(__file__).resolve().parent
SOURCE = HERE / 'desktop-hypr' if (HERE / 'desktop-hypr').is_dir() else HERE.parents[1] / 'native/desktop-hypr'
# The Hyprland builds it was verified against are in bundle.py, outside the bundle and its digest.
# Finished builds, one directory per plugin and key: hyprpm rebuilds the whole bundle, unchanged plugins come from here.
CACHE = Path.home() / '.cache/dotfiles/hyprpm-build'


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def release_id():
    # The distribution, from os-release: it says which package database holds Hyprland. The tools present do not
    # (Fedora packages pacman, Arch packages rpm).
    try:
        lines = Path('/etc/os-release').read_text(encoding='utf-8').splitlines()
    except OSError:
        return ''
    return next((line.partition('=')[2].strip('"\'') for line in lines if line.startswith('ID=')), '')


def package_version(package):
    # The installed build: VERSION-RELEASE.ARCH from rpm, [EPOCH:]VERSION-REL from pacman. Raises when it is missing.
    if release_id() == 'arch':
        command = ['pacman', '-Q', package]
        fields = subprocess.run(command, capture_output=True, text=True, check=True).stdout.split()
        # pacman -Q also answers for what a package provides.
        if len(fields) != 2 or fields[0] != package:
            raise subprocess.CalledProcessError(1, command)
        return fields[1]
    command = ['rpm', '-q', '--qf', '%{VERSION}-%{RELEASE}.%{ARCH}', package]
    return subprocess.run(command, capture_output=True, text=True, check=True).stdout


def cache_key(name):
    # A build is reused until its Hyprland, its source or the build steps change.
    parts = [package_version('hyprland'), PLUGINS[name], inspect.getsource(build)]
    parts += [text for path in sorted(SOURCE.iterdir()) for text in (path.name, path.read_text())]
    return hashlib.sha256('\0'.join(parts).encode()).hexdigest()[:20]


def prune(name, key):
    # The builds of this plugin that this one replaces, and the layout from before one key per plugin (<key>/<plugin>).
    for entry in CACHE.iterdir():
        if not entry.is_dir():
            continue
        if entry.name == name:
            for old in entry.iterdir():
                if old.name != key:
                    shutil.rmtree(old, ignore_errors=True)
        elif entry.name not in PLUGINS:
            shutil.rmtree(entry, ignore_errors=True)


def build(name):
    artifact = PLUGINS[name]
    key = cache_key(name)
    cache = CACHE / name / key
    cache.parent.mkdir(parents=True, exist_ok=True)
    stamp = cache / '.dotfiles-built'
    if not (stamp.exists() and (cache / artifact).is_file()):
        shutil.copytree(SOURCE, cache, dirs_exist_ok=True)
        run('make', cwd=cache)
        stamp.write_text(key + '\n')
    prune(name, key)
    Path('out').mkdir(exist_ok=True)
    shutil.copy2(cache / artifact, Path('out') / (name + '.so'))
    # Parts of it come from hyprbars, hyprgrass and hyprglass, whose BSD-3-Clause asks for its notice with binary copies.
    licenses = Path.home() / '.local/share/licenses' / name
    licenses.mkdir(parents=True, exist_ok=True)
    shutil.copy2(cache / 'LICENSE', licenses / 'LICENSE')


if __name__ == '__main__':
    if len(sys.argv) != 2 or sys.argv[1] not in PLUGINS:
        sys.exit('Usage: build.py ' + '|'.join(PLUGINS))
    build(sys.argv[1])
