#!/usr/bin/env python3
"""Pinned upstream builds, shared between preparation and hyprpm's build sandbox."""
import hashlib
import inspect
from pathlib import Path
import shutil
import subprocess
import sys

PLUGINS = {
    'Hyprspace': ('KZDKM/Hyprspace', '258b7b8bcea177e99da74946cf5cddd1dfe0e1ab', 'Hyprspace.so'),
    'hyprgrass': ('horriblename/hyprgrass', 'ea826d73c1c3e00e8332e11d90da10afbecdefbb', 'build/src/libhyprgrass.so'),
    'hyprglass': ('hyprnux/hyprglass', '56714382e7ee6a46826bc8586f6d68b662c60c8a', 'hyprglass.so'),
    'HyprCapture': ('gfhdhytghd/HyprCapture', '654dac5b598c94a8e69d44d7c3194b9040825450', 'build/libhyprcapture.so'),
    'hyprbars': ('hyprwm/hyprland-plugins', '2e03a09a92ba8b0adcd2840a69d84ffc2174b886', 'hyprbars/hyprbars.so'),
}
# Local changes, applied on top of the pins above. Hyprgrass: one finger works as the pointer on clients without touch
# (hold_touches is upstream since its pin). Hyprbars: a bar only for windows without a title bar of their own, and the
# minimize and maximize that applications ask for (windows.lua).
PATCHES = {
    'hyprgrass': Path(__file__).resolve().with_name('hyprgrass-touch-as-pointer.patch'),
    'hyprbars': Path(__file__).resolve().with_name('hyprbars-title-bars.patch'),
}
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
    # A build is reused until its Hyprland, its pin, its patch or the build steps change: the other pins do not count.
    repo, revision, artifact = PLUGINS[name]
    parts = [package_version('hyprland'), repo, revision, artifact, inspect.getsource(build)]
    if name in PATCHES:
        parts.append(PATCHES[name].read_text())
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
    if not stamp.exists() or not (cache / artifact).is_file():
        if not (cache / '.git').exists():
            cache.mkdir(parents=True, exist_ok=True)
            run('git', 'init', '-q', str(cache))
            run('git', 'remote', 'add', 'origin', 'https://github.com/' + repo + '.git', cwd=cache)
        run('git', 'fetch', '--depth', '1', 'origin', revision, cwd=cache)
        run('git', 'checkout', '--detach', revision, cwd=cache)
        run('git', 'submodule', 'update', '--init', '--recursive', '--depth', '1', cwd=cache)
        if name in PATCHES:
            # A build that stopped halfway has already patched this checkout.
            run('git', 'checkout', '--', '.', cwd=cache)
            run('git', 'apply', str(PATCHES[name]), cwd=cache)
        jobs = '2'  # Keep desktop responsiveness and memory use predictable.
        if name in ('Hyprspace', 'hyprglass'):
            run('make', '-j' + jobs, cwd=cache)
        elif name == 'hyprbars':
            # One plugin of hyprwm's collection, built in its own folder.
            run('make', '-j' + jobs, cwd=cache / 'hyprbars')
        elif name == 'hyprgrass':
            run('meson', 'setup', 'build', '--reconfigure', cwd=cache) if (cache / 'build/build.ninja').exists() else run('meson', 'setup', 'build', cwd=cache)
            run('ninja', '-C', 'build', '-j' + jobs, cwd=cache)
        else:
            run('cmake', '-S', '.', '-B', 'build', '-DCMAKE_BUILD_TYPE=Release', '-DBUILD_TESTING=OFF', cwd=cache)
            run('cmake', '--build', 'build', '--parallel', jobs, cwd=cache)
        if not (cache / artifact).is_file():
            raise RuntimeError('Build produced no artifact: ' + name)
        stamp.write_text(revision + '\n')
    prune(name, key)
    Path('out').mkdir(exist_ok=True)
    shutil.copy2(cache / artifact, Path('out') / (name + '.so'))
    if name == 'HyprCapture':
        # Screenshots need only the UI. Do not install or activate the optional
        # TensorFlow/AEC microphone pipeline as a side effect of screenshots.
        target = Path.home() / '.local/bin/hyprcapture-ui'
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(cache / 'build/hyprcapture-ui', target)
        target.chmod(0o755)
        licenses = Path.home() / '.local/share/licenses/hyprcapture'
        licenses.mkdir(parents=True, exist_ok=True)
        for source in (cache / 'resources/licenses').iterdir():
            if source.is_file():
                shutil.copy2(source, licenses / source.name)
        # The OpenCV it builds and links in statically.
        shutil.copy2(cache / 'build/opencv-LICENSE', licenses / 'opencv-LICENSE')
    elif name == 'hyprbars':
        # BSD-3-Clause asks for its notice with binary copies.
        licenses = Path.home() / '.local/share/licenses/hyprbars'
        licenses.mkdir(parents=True, exist_ok=True)
        shutil.copy2(cache / 'LICENSE', licenses / 'LICENSE')


if __name__ == '__main__':
    if len(sys.argv) != 2 or sys.argv[1] not in PLUGINS:
        sys.exit('Usage: build.py ' + '|'.join(PLUGINS))
    build(sys.argv[1])
