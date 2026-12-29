#!/usr/bin/env python3
"""Pinned upstream builds, shared between preparation and hyprpm's build sandbox."""
import hashlib
import inspect
from pathlib import Path
import shutil
import subprocess
import sys

PLUGINS = {
    'hyprglass': ('hyprnux/hyprglass', '11c0dd6a3f8ce7ecfb22471a67931244b24ce367', 'hyprglass.so'),
    # Ours: its source is in this repository, so it has neither a remote nor a pin.
    'desktop-hypr': ('', '', 'desktop-hypr.so'),
}
# The source of our own plugin: beside this file in the bundle hyprpm clones, in native/ in the repository.
HERE = Path(__file__).resolve().parent
SOURCE = HERE / 'desktop-hypr' if (HERE / 'desktop-hypr').is_dir() else HERE.parents[1] / 'native/desktop-hypr'
# The Hyprland builds these pins were verified against are in bundle.py, outside the bundle and its digest.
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
    # A build is reused until its Hyprland, its pin or the build steps change: the other pins do not count.
    repo, revision, artifact = PLUGINS[name]
    parts = [package_version('hyprland'), repo, revision, artifact, inspect.getsource(build)]
    if name == 'desktop-hypr':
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
    repo, revision, artifact = PLUGINS[name]
    key = cache_key(name)
    cache = CACHE / name / key
    cache.parent.mkdir(parents=True, exist_ok=True)
    stamp = cache / '.dotfiles-built'
    built = stamp.exists() and (cache / artifact).is_file()
    if not built and name == 'desktop-hypr':
        shutil.copytree(SOURCE, cache, dirs_exist_ok=True)
        run('make', cwd=cache)
        stamp.write_text(key + '\n')
    elif not built:
        if not (cache / '.git').exists():
            cache.mkdir(parents=True, exist_ok=True)
            run('git', 'init', '-q', str(cache))
            run('git', 'remote', 'add', 'origin', 'https://github.com/' + repo + '.git', cwd=cache)
        run('git', 'fetch', '--depth', '1', 'origin', revision, cwd=cache)
        run('git', 'checkout', '--detach', revision, cwd=cache)
        run('git', 'submodule', 'update', '--init', '--recursive', '--depth', '1', cwd=cache)
        # Two jobs keep the desktop responsive and memory use predictable.
        run('make', '-j2', cwd=cache)
        if not (cache / artifact).is_file():
            raise RuntimeError('Build produced no artifact: ' + name)
        stamp.write_text(revision + '\n')
    prune(name, key)
    Path('out').mkdir(exist_ok=True)
    shutil.copy2(cache / artifact, Path('out') / (name + '.so'))
    if name == 'desktop-hypr':
        # Parts of it come from hyprbars and hyprgrass, whose BSD-3-Clause asks for its notice with binary copies.
        licenses = Path.home() / '.local/share/licenses/desktop-hypr'
        licenses.mkdir(parents=True, exist_ok=True)
        shutil.copy2(cache / 'LICENSE', licenses / 'LICENSE')


if __name__ == '__main__':
    if len(sys.argv) != 2 or sys.argv[1] not in PLUGINS:
        sys.exit('Usage: build.py ' + '|'.join(PLUGINS))
    build(sys.argv[1])
