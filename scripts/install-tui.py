#!/usr/bin/env python3
"""Guided install-desktop.py: install the desktop, keep it updated, or remove it, reviewing each change first."""
from argparse import ArgumentParser
from collections import namedtuple
from contextlib import redirect_stderr, redirect_stdout
import curses
import getpass
import importlib.util
import io
import json
import locale
import os
from pathlib import Path
import platform
import shlex
import shutil
import subprocess
import sys
import textwrap
import threading

REPO = Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True
# The installer's modules: the same plan, steps and record as install-desktop.py, which is only their command line.
sys.path.insert(0, str(REPO / 'scripts/install'))
import install_paths  # noqa: E402  (puts scripts/hyprpm on the path, for bundle)
import bundle  # noqa: E402
import install_pins  # noqa: E402
import install_plan  # noqa: E402
import install_record  # noqa: E402
import install_removal  # noqa: E402
import install_run  # noqa: E402
import install_snapshots  # noqa: E402
import install_steps  # noqa: E402
import install_undo  # noqa: E402

# One line each, for every profile and part; docs/guide/installation.md has the long version.
DESCRIPTIONS = {
    'core': 'Hyprland, Quickshell, GDM with the hyprland-uwsm session, portals, audio, network, fonts, zsh and the codecs (from RPM Fusion on Fedora): the desktop itself.',
    'hardware': 'A laptop, in parts checked where the installer finds the hardware; firewall zone and sshd off on Fedora.',
    'hardware.intel': 'Intel: Wi-Fi and Bluetooth firmware, GPU and video decoding, NPU, thermald and intel-lpmd.',
    'hardware.audio': 'Sound: SOF firmware of the Intel audio DSP, Cirrus amplifiers, ALSA use-case profiles.',
    'hardware.camera': 'The camera: libcamera for MIPI cameras (Intel IPU), with its sensing controller firmware.',
    'hardware.fingerprint': 'The fingerprint reader (fprintd): GDM, sudo and the polkit prompt try it first.',
    'hardware.firmware': 'Firmware updates (fwupd) and Thunderbolt devices (bolt).',
    'tablet': 'A 2-in-1: screen rotation, stylus, sign-in without the fingerprint reader while folded, touchscreen gestures (Hyprgrass).',
    'plugins': 'The Hyprland plugins, one by one, and the tools and headers building them needs.',
    'plugins.hyprspace': 'Hyprspace: the overview (the corner of the bar, four fingers up).',
    'plugins.hyprglass': 'Hyprglass: liquid glass on the shell and the windows.',
    'plugins.hyprcapture': 'HyprCapture: screenshots with an editor (Super + Shift + S, Print), and what building it needs.',
    'plugins.hyprbars': 'Hyprbars: title bars with minimize, maximize and close on floating windows.',
    'apps': 'Desktop apps, one by one.',
    'apps.zen': 'Zen Browser.',
    'apps.onepassword': '1Password, allowed to fill in Zen.',
    'apps.vscode': 'Visual Studio Code.',
    'apps.loupe': 'Loupe, for images.',
    'apps.papers': 'Papers, for PDFs.',
    'apps.showtime': 'Showtime, for videos.',
    'utils': 'Command-line tools, one by one.',
    'utils.neovim': 'Neovim.',
    'utils.gcc': 'gcc, the C compiler.',
    'utils.xclip': 'xclip, the clipboard of X11 apps from a terminal.',
    'utils.unrar': 'unrar, for RAR archives.',
    'utils.fuse': 'FUSE 2, which AppImages need.',
    'utils.gh': 'gh, the GitHub command line.',
    'utils.glab': 'glab, the GitLab command line.',
    'utils.uv': 'uv, the Python package and project manager.',
    'utils.wev': 'wev, which shows Wayland input events.',
    'utils.rust': 'Rust from its official installer (rustup.rs): rustup, cargo and the stable toolchain in your home.',
    'utils.tailscale': 'Tailscale, with its tray icon on Fedora.',
    'utils.msfonts': '7zip, for desktop-msfonts: the Microsoft fonts from your own Windows ISO.',
    'utils.snapshots': 'snapper: a snapshot of the root before and after each system update, when / is btrfs.',
    'utils.printing': 'CUPS with the printers the network announces (driverless IPP), found through Avahi.',
    'assistant': 'The AI Assistant: Super + C, its bar icon and Settings section, and the Herdr app and herdr-core in ~/.local.',
    'containers': 'Docker (moby-engine, docker-compose, the docker group).',
    'radio': 'The Radio panel (Super + M): mpv on MPRIS, yt-dlp, Qt Multimedia for its video (and ytfzf on Arch).',
    'gaming': 'Games: Steam, its HiDPI launcher and gamescope, one by one.',
    'gaming.steam': 'Steam and the 32-bit drivers games need.',
    'gaming.steam-hidpi': 'The Steam launcher that scales the client for the monitor it opens on.',
    'gaming.gamescope': 'gamescope.',
}
PLUGIN_STATES = {
    bundle.CURRENT: 'built for this Hyprland and up to date',
    bundle.MISSING: 'not built yet',
    bundle.INCOMPLETE: 'a rebuild stopped halfway: it runs again at the next login',
    bundle.PACKAGING_CHANGED: 'their packaging changed: rebuilt at the next login, before they load',
    bundle.COMPOSITOR_CHANGED: 'Hyprland was updated: rebuilt at the next login, before they load',
    bundle.UNVERIFIED: 'this Hyprland build is not verified for them yet: they stay off',
    bundle.MISMATCHED: 'hyprland and hyprland-devel differ: finish the update, they stay off until then',
}
MIN_SIZE = (16, 60)
PALETTE = (('accent', curses.COLOR_CYAN), ('warn', curses.COLOR_YELLOW), ('error', curses.COLOR_RED), ('ok', curses.COLOR_GREEN))
UP = (curses.KEY_UP, 'k')
DOWN = (curses.KEY_DOWN, 'j')
ENTER = ('\n', '\r', curses.KEY_ENTER)
BACK = ('\x1b', 'b', curses.KEY_LEFT)
# In the accordion of profiles and parts: Right opens a profile, Left closes it (Esc and b still go back there).
RIGHT = (curses.KEY_RIGHT, 'l')
LEFT = (curses.KEY_LEFT, 'h')
ERASE = (curses.KEY_BACKSPACE, '\x7f', '\b')
SUDO_REFRESH = 60

# One step as the review found it: error is why its check failed, output what the check printed.
Review = namedtuple('Review', 'title items error output')
# What of one profile is on this system: missing names what is not, out of total things it sets up.
Status = namedtuple('Status', 'missing total')


def stow_files(package):
    root = REPO / package
    return [path for path in sorted(root.rglob('*')) if path.is_file()] if root.is_dir() else []


def linked(package, path):
    target = Path.home() / path.relative_to(REPO / package)
    return target.is_symlink() and target.resolve() == path.resolve()


def profile_status(plan, name):
    # Only what can be seen without sudo: its packages, its swaps, its AUR packages, its archives, its install scripts and its Stow links.
    one = plan._replace(profiles=(name,))
    wanted = list(dict.fromkeys(install_steps.wanted_packages(one)))
    # Only what is installed: packages_pending would also ask the solver about the Hyprland build and print its
    # warning over the curses screen. The review step, which captures it, still says so.
    missing = (one.distro.missing(wanted) if wanted else []) + install_steps.swaps_pending(one)
    missing += [item.split()[0] for item in install_steps.aur_pending(one)]
    missing += [item.split()[0] for item in install_steps.archives_pending(one)]
    missing += install_steps.scripts_pending(one)
    links = [(package, path) for package in plan.table[name].get('stow', ()) for path in stow_files(package)]
    missing += [str(path.relative_to(REPO)) for package, path in links if not linked(package, path)]
    # A part of plugins is its plugin too, built by hyprpm: Hyprspace and hyprglass need nothing else of their own.
    plugins = [plugin for plugin, unit in bundle.PROFILE_OF.items() if unit == name and unit.startswith('plugins.')]
    state = bundle.repository_state() if plugins else {}
    missing += [plugin for plugin in plugins if state.get(plugin, {}).get('failed', True)]
    return Status(missing, len(wanted) + len(install_steps.swaps(one)) + len(install_plan.merged(one, 'aur')) + len(install_plan.merged(one, 'archives'))
                  + len(install_plan.merged(one, 'scripts')) + len(links) + len(plugins))


def installed(status):
    return bool(status.total) and not status.missing


def children(name):
    # The parts of a profile, in manifest order.
    return tuple(unit for unit in install_plan.manifest_units() if unit != name and install_plan.parent(unit) == name)


def unit_installed(statuses, name):
    # A profile with parts is there when its own setup is (or it has none) and one of its parts is.
    parts = children(name)
    if not parts:
        return installed(statuses[name])
    status = statuses[name]
    return (installed(status) or not status.total) and any(installed(statuses[part]) for part in parts)


def unit_label(statuses, name):
    parts = children(name)
    if not parts:
        return status_label(statuses[name])
    done = sum(installed(statuses[part]) for part in parts)
    return f'{done}/{len(parts)} parts' if done else ''


def status_label(status):
    if installed(status):
        return 'installed'
    if status.total and len(status.missing) < status.total:
        return f'{status.total - len(status.missing)}/{status.total}'
    return ''


def preselected(statuses):
    # On a desktop already set up, what it has; on a fresh system, the defaults.
    if not installed(statuses['core']):
        return tuple(install_plan.default_profiles().split(','))
    return tuple(name for name in install_plan.manifest_units() if name == 'core' or unit_installed(statuses, name))


def status_text(status):
    if installed(status):
        return 'Installed. Turning it off here removes nothing: Remove profiles, in the menu, does.'
    if status_label(status):
        shown = ', '.join(status.missing[:6]) + (', ...' if len(status.missing) > 6 else '')
        return f'Partly installed ({status_label(status)}); missing: {shown}.'
    return 'Not installed.'


def toggled(profiles, name, table=None):
    # core is the desktop itself and never goes. A profile comes with its default parts and goes with all of them; a
    # part comes with its profile. The order stays the manifest's, which merges in it.
    if name == 'core':
        return tuple(profiles)
    chosen = set(profiles)
    if name in chosen:
        chosen -= {name, *children(name)}
    else:
        chosen |= {name, install_plan.parent(name)}
        if install_plan.parent(name) == name:
            chosen |= set(install_plan.default_parts(name, table))
    return install_plan.normalized(chosen)


def summary(table, name):
    profile = table.get(name, {})
    parts = [f'{len(profile["packages"])} packages'] if profile.get('packages') else []
    for key, label in (('repos', 'repositories'), ('services', 'services'), ('groups', 'groups'), ('stow', 'links')):
        if profile.get(key):
            parts.append(f'{label}: {", ".join(profile[key])}')
    if profile.get('aur'):
        parts.append('from the AUR: ' + ', '.join(item['package'] for item in profile['aur']))
    if profile.get('swaps'):
        parts.append('replaces ' + ', '.join(f'{old} with {new}' for old, new in profile['swaps']))
    return '; '.join(parts) + '.' if parts else ''


def removing(plan):
    # An uninstall plan carries the record of what to undo.
    return plan.record is not None


def removed_profiles(plan):
    # A plan that removes some profiles: the profiles it removes (in its record), else nothing.
    return tuple(plan.record.get('removing', ())) if removing(plan) else ()


def undo_steps(plan):
    return install_removal.PROFILE_UNSTEPS if removed_profiles(plan) else install_undo.UNSTEPS


def command(plan, action='apply'):
    if removed_profiles(plan):
        return f'./scripts/install-desktop.py {action} --remove {",".join(removed_profiles(plan))}'
    if removing(plan):
        return f'./scripts/install-desktop.py {action} --uninstall'
    words = ['./scripts/install-desktop.py', action, '--profiles', ','.join(plan.profiles)]
    if plan.firmware:
        words += ['--firmware', shlex.quote(plan.firmware)]
    return ' '.join(words)


def firmware_items(plan):
    # The vendor blobs this model still needs; none unless tablet is chosen and the model matches.
    return install_steps.firmware_needed(plan)


def missing_firmware(plan, items):
    return [item for item in items if not install_steps.firmware_source(plan, item)]


def review_step(plan, step):
    # Captured: a check that prints would scribble over the screen.
    output = io.StringIO()
    try:
        with redirect_stdout(output):
            items = step.pending(plan)
        error = ''
    except (subprocess.CalledProcessError, RuntimeError, OSError) as failure:
        items, error = [], str(failure)
    return Review(step.title, items, error, output.getvalue().strip())


def review_warnings(plan, reviews):
    if removing(plan):
        warnings = install_run.record_notes(plan)
    else:
        try:
            warnings = install_run.preflight_warnings(plan)
        except OSError as error:
            warnings = [str(error)]
    for review in reviews:
        warnings += [line.removeprefix('Warning: ') for line in review.output.splitlines() if line.strip()]
    return warnings


def review_rows(reviews, expanded):
    # Every row names the step it belongs to, so Enter on a detail line folds its step.
    rows = []
    for index, review in enumerate(reviews):
        if review.error:
            status, style, details = 'check failed', 'error', review.error.splitlines()
        elif review.items:
            status, style, details = f'{len(review.items)} to do', 'accent', review.items
        else:
            status, style, details = 'nothing to do', 'dim', []
        mark = ('-' if index in expanded else '+') if details else ' '
        rows.append((index, f'{mark} {review.title:<10} {status}', style))
        if index in expanded:
            rows += [(index, '      ' + line, 'error' if review.error else 'dim') for line in details]
    return rows


def clip(text, width):
    return text if len(text) <= width else text[:max(width - 3, 0)] + '...'


def first_work(reviews):
    # The cursor starts where there is something to look at.
    return next((index for index, entry in enumerate(reviews) if entry.items or entry.error), 0)


def complete(text):
    # Directory names only: the field asks for a directory.
    if text in ('', '~'):
        return '~/'
    head, slash, prefix = text.rpartition('/')
    base = Path(os.path.expanduser(head + slash)) if slash else Path.cwd()
    try:
        names = sorted(path.name for path in base.iterdir() if path.is_dir() and path.name.startswith(prefix)
                       and (prefix.startswith('.') or not path.name.startswith('.')))
    except OSError:
        return text
    if not names:
        return text
    # What every name starts with: sorted, the first and the last differ the most.
    shared = next((index for index, pair in enumerate(zip(names[0], names[-1])) if pair[0] != pair[1]), min(len(names[0]), len(names[-1])))
    completed = head + slash + names[0][:shared]
    return completed + '/' if len(names) == 1 else completed


class Screen:
    def __init__(self, window):
        self.window = window
        self.styles = {'dim': curses.A_DIM, 'bold': curses.A_BOLD}
        window.keypad(True)
        self.cursor(False)
        if curses.has_colors():
            curses.use_default_colors()
            for index, (name, color) in enumerate(PALETTE, 1):
                curses.init_pair(index, color, -1)
                self.styles[name] = curses.color_pair(index)

    def style(self, name):
        return self.styles.get(name, 0)

    def cursor(self, visible):
        try:
            curses.curs_set(1 if visible else 0)
        except curses.error:
            pass

    def size(self):
        return self.window.getmaxyx()

    def put(self, row, column, text, style=0):
        height, width = self.size()
        if 0 <= row < height and 0 <= column < width:
            try:
                self.window.addnstr(row, column, text, width - column, style)
            except curses.error:
                # Writing the bottom right cell moves the cursor out of the window: the text is there anyway.
                pass

    def wrap(self, row, text, style=0, indent=2):
        width = max(self.size()[1] - indent - 2, 20)
        for line in textwrap.wrap(text, width) or ['']:
            self.put(row, indent, line, style)
            row += 1
        return row

    def frame(self, title, keys):
        # The first body row, or None when the terminal is too small to draw anything useful.
        self.window.erase()
        height, width = self.size()
        if height < MIN_SIZE[0] or width < MIN_SIZE[1]:
            self.put(0, 0, f'Enlarge the terminal to {MIN_SIZE[1]}x{MIN_SIZE[0]} (Ctrl+C quits).')
            return None
        self.put(0, 0, f' Desktop installer - {title}'.ljust(width), curses.A_REVERSE | curses.A_BOLD)
        self.put(height - 1, 1, keys, self.style('dim'))
        return 2

    def footer(self, text, style):
        height, width = self.size()
        self.put(height - 1, 0, ' ' * width)
        self.put(height - 1, 1, text, self.style(style) | curses.A_BOLD)

    def key(self):
        self.window.refresh()
        return self.window.get_wch()


def system_lines():
    release = install_plan.os_release()
    return (
        ('System', f'{release.get("PRETTY_NAME", "unknown")}, {platform.machine()}'),
        ('Model', install_steps.dmi('product_name') or 'unknown'),
        ('User', getpass.getuser()),
        ('Free on /', f'{shutil.disk_usage("/").free // 2**30} GiB'),
        ('Repository', str(REPO)),
        ('Plugins', PLUGIN_STATES[bundle.status()]),
    )


def post_pending():
    # The first login of a new install opens a terminal for this; once it has finished, there is nothing to finish.
    return bool(os.environ.get('HYPRLAND_INSTANCE_SIGNATURE')) and install_paths.AUTOSTART.exists()


def menu_entries():
    # Updates only once there is a desktop to update.
    entries = [('install', 'Install or update the desktop', 'Choose the profiles, review what is left to do, then apply it.')]
    if install_undo.desktop_present():
        entries.append(('updates', 'Check for updates', 'System packages, Flatpak apps, AUR packages and zsh plugins newer '
                        'than their pins, and this repository: see what is new, check what to take, apply it.'))
    if post_pending():
        entries.append(('post', 'Finish the installation', 'Build the Hyprland plugins and list what is left to do by hand.'))
    if install_undo.desktop_present():
        entries.append(('remove', 'Remove profiles', 'Undo what some profiles set up (Docker, Steam, the apps...), leaving the desktop '
                        'and what the other profiles need.'))
    entries.append(('uninstall', 'Remove the desktop', 'Undo what the installer set up: plugins, login, links and settings, '
                    'then the packages and repositories it added. From a console, with Hyprland logged out.'))
    entries.append(('quit', 'Quit', 'Leave without changing anything.'))
    return entries


def menu(ui):
    entries = menu_entries()
    lines = system_lines()
    cursor = 0
    while True:
        row = ui.frame('Welcome', 'Up/Down move   Enter select   q quit')
        if row is None:
            ui.key()
            continue
        row = ui.wrap(row, 'Turns this system into the desktop of this repository. Nothing changes until you confirm the plan.') + 1
        for label, value in lines:
            ui.put(row, 2, label, ui.style('dim'))
            ui.put(row, 14, value)
            row += 1
        row += 1
        for index, (_, title, _) in enumerate(entries):
            ui.put(row, 2, ('> ' if index == cursor else '  ') + title, curses.A_REVERSE if index == cursor else 0)
            row += 1
        ui.wrap(row + 1, entries[cursor][2], ui.style('dim'))
        key = ui.key()
        if key in UP:
            cursor = (cursor - 1) % len(entries)
        elif key in DOWN:
            cursor = (cursor + 1) % len(entries)
        elif key in ENTER:
            return entries[cursor][0]
        elif key in ('q', '\x1b'):
            return 'quit'


def detect(ui, plan):
    statuses = {}
    names = install_plan.manifest_units()
    for index, name in enumerate(names):
        row = ui.frame('Profiles', 'Ctrl+C quits')
        if row is not None:
            ui.wrap(row, f'Looking for the profiles already on this system ({index + 1}/{len(names)}): {name}')
            ui.window.refresh()
        statuses[name] = profile_status(plan, name)
    return statuses


def visible_units(names, expanded):
    # The rows of the accordion: every profile, and the parts of the open ones under it.
    return [name for name in names if install_plan.parent(name) == name or install_plan.parent(name) in expanded]


def unit_row(name, checked, expanded):
    # A profile with parts shows whether it is open; a part is indented under its profile.
    if install_plan.parent(name) != name:
        return f'    {checked} {name.split(".", 1)[1]}'
    return f'{("v" if name in expanded else ">") if children(name) else " "} {checked} {name}'


def move_in_accordion(key, names, cursor, expanded):
    """Up/Down, Right to open a profile, Left to close it (from one of its parts too): the new cursor and open set."""
    rows = visible_units(names, expanded)
    name = rows[cursor]
    if key in UP:
        return (cursor - 1) % len(rows), expanded
    if key in DOWN:
        return (cursor + 1) % len(rows), expanded
    if key in RIGHT and children(name):
        return cursor, expanded | {name}
    if key in LEFT:
        profile = install_plan.parent(name)
        expanded = expanded - {profile}
        return visible_units(names, expanded).index(profile), expanded
    return cursor, expanded


def choose_profiles(ui, plan, mode, statuses, preset=False):
    profiles = tuple(plan.profiles)
    names = install_plan.manifest_units()
    cursor, expanded = 0, set()
    found = installed(statuses['core'])
    if mode == 'post':
        intro = 'Choose the profiles you installed: plugins builds the Hyprland plugins.'
    elif preset:
        intro = 'The profiles given with --profiles start on' + ('; i chooses the installed ones' if found else '') + '. core always stays on.'
    elif found:
        intro = 'The profiles found on this system start on. core is the desktop itself and always stays on.'
    else:
        intro = 'Choose what to install. core is the desktop itself and always stays on.'
    defaults = tuple(install_plan.default_profiles(plan.table).split(','))
    keys = 'Up/Down move   Right/Left parts   Space toggle   d defaults   ' + ('i installed   ' if found else '') + 'Enter continue   Esc back   q quit'
    while True:
        row = ui.frame('Profiles', keys)
        if row is None:
            ui.key()
            continue
        row = ui.wrap(row, intro) + 1
        rows = visible_units(names, expanded)
        height = ui.size()[0]
        # Room for the details of the highlighted row at the bottom.
        shown = max(height - 1 - row - 6, 1)
        top = min(max(0, cursor - shown + 1), cursor)
        for index, name in enumerate(rows[top:top + shown], start=top):
            selected = index == cursor
            box = '[*]' if name == 'core' else '[x]' if name in profiles else '[ ]'
            ui.put(row, 2, ('> ' if selected else '  ') + unit_row(name, box, expanded), curses.A_REVERSE if selected else 0)
            ui.put(row, 28, unit_label(statuses, name), ui.style('ok' if unit_installed(statuses, name) else 'warn'))
            ui.put(row, 40, clip(DESCRIPTIONS.get(name, ''), ui.size()[1] - 42), ui.style('dim'))
            row += 1
        name = rows[cursor]
        row += 1
        ui.put(row, 2, name + ('  (default)' if name in defaults else '  (opt-in)'), ui.style('accent') | curses.A_BOLD)
        row = ui.wrap(row + 1, DESCRIPTIONS.get(name, ''))
        row = ui.wrap(row, summary(plan.table, name), ui.style('dim'))
        ui.wrap(row, status_text(statuses[name]), ui.style('ok' if installed(statuses[name]) else 'dim'))
        key = ui.key()
        if key in UP + DOWN + RIGHT + LEFT:
            cursor, expanded = move_in_accordion(key, names, cursor, expanded)
        elif key == ' ':
            profiles = toggled(profiles, name, plan.table)
        elif key == 'd':
            profiles = defaults
        elif key == 'i' and found:
            profiles = preselected(statuses)
        elif key in ENTER:
            return 'next', profiles
        elif key in BACK:
            return 'back', profiles
        elif key == 'q':
            return 'quit', profiles


def choose_removal(ui, plan, statuses, chosen=()):
    # Every profile and part but core, with what of it is on this system; nothing starts checked. A profile goes
    # with all of its parts.
    names = [name for name in install_plan.manifest_units() if name != 'core']
    chosen, cursor, expanded = set(chosen), 0, set()
    while True:
        row = ui.frame('Remove profiles', 'Up/Down move   Right/Left parts   Space toggle   Enter continue   Esc back   q quit')
        if row is None:
            ui.key()
            continue
        row = ui.wrap(row, 'Check the profiles or parts to remove. What another installed one needs stays; the review shows the rest.') + 1
        rows = visible_units(names, expanded)
        shown = max(ui.size()[0] - 1 - row - 5, 1)
        top = min(max(0, cursor - shown + 1), cursor)
        for index, name in enumerate(rows[top:top + shown], start=top):
            selected = index == cursor
            checked = name in chosen or install_plan.parent(name) in chosen
            ui.put(row, 2, ('> ' if selected else '  ') + unit_row(name, '[x]' if checked else '[ ]', expanded), curses.A_REVERSE if selected else 0)
            ui.put(row, 28, unit_label(statuses, name), ui.style('ok' if unit_installed(statuses, name) else 'warn'))
            ui.put(row, 40, clip(DESCRIPTIONS.get(name, ''), ui.size()[1] - 42), ui.style('dim'))
            row += 1
        row += 1
        name = rows[cursor]
        row = ui.wrap(row, DESCRIPTIONS.get(name, ''))
        ui.wrap(row, summary(plan.table, name), ui.style('dim'))
        key = ui.key()
        if key in UP + DOWN + RIGHT + LEFT:
            cursor, expanded = move_in_accordion(key, names, cursor, expanded)
        elif key == ' ':
            chosen ^= {name}
            if install_plan.parent(name) == name:
                chosen -= set(children(name))
        elif key in ENTER and chosen:
            return 'next', install_plan.with_parts(tuple(unit for unit in names if unit in chosen))
        elif key in ENTER:
            ui.footer('Nothing is checked: Space checks a profile or a part.', 'warn')
            ui.key()
        elif key in BACK:
            return 'back', ()
        elif key == 'q':
            return 'quit', ()


def choose_firmware(ui, plan, items):
    text = plan.firmware or ''
    position = len(text)
    status, style = 'Leave it empty to go on without it.', 'dim'
    try:
        while True:
            row = ui.frame('Vendor firmware', 'Enter search and continue   Tab complete   Esc back')
            if row is None:
                ui.key()
                continue
            for item in items:
                row = ui.wrap(row, f'{item["purpose"]} needs {Path(item["target"]).name}, which nobody may redistribute.', curses.A_BOLD)
                ui.put(row, 4, 'From  ' + item['source'], ui.style('dim'))
                ui.put(row + 1, 4, 'To    ' + item['target'], ui.style('dim'))
                row += 3
            row = ui.wrap(row, 'Give a directory with a copy: the file is found by its hash, in subdirectories too, whatever its name.') + 1
            ui.put(row, 2, 'Directory')
            width = ui.size()[1] - 16
            start = max(0, position - width + 1)
            ui.put(row, 14, text[start:start + width].ljust(width), curses.A_UNDERLINE)
            ui.wrap(row + 2, status, ui.style(style))
            ui.window.move(row, 14 + position - start)
            ui.cursor(True)
            key = ui.key()
            if key in ENTER:
                if not text.strip():
                    return 'next', None
                folder = Path(text.strip()).expanduser()
                if not folder.is_dir():
                    status, style = f'{folder} is not a directory.', 'error'
                    continue
                ui.footer('Searching...', 'accent')
                ui.window.refresh()
                lacking = missing_firmware(plan._replace(firmware=text.strip()), items)
                if not lacking:
                    return 'next', text.strip()
                names = ', '.join(Path(item['target']).name for item in lacking)
                status, style = f'No copy of {names} in {folder}. Fix the directory, or empty it to go on without it.', 'error'
            elif key == '\x1b':
                return 'back', text.strip() or None
            elif key == '\t':
                text = complete(text)
                position = len(text)
            elif key in ERASE:
                if position:
                    text, position = text[:position - 1] + text[position:], position - 1
            elif key == curses.KEY_DC:
                text = text[:position] + text[position + 1:]
            elif key == curses.KEY_LEFT:
                position = max(0, position - 1)
            elif key == curses.KEY_RIGHT:
                position = min(len(text), position + 1)
            elif key in (curses.KEY_HOME, '\x01'):
                position = 0
            elif key in (curses.KEY_END, '\x05'):
                position = len(text)
            elif key == '\x15':
                text, position = '', 0
            elif isinstance(key, str) and key.isprintable():
                text, position = text[:position] + key + text[position:], position + 1
    finally:
        ui.cursor(False)


def collect(ui, plan):
    # A fresh look each time (check again, after apply), shared by the steps within it.
    plan.distro.remember_answers()
    install_steps.found_firmware.cache_clear()
    reviews = []
    steps = undo_steps(plan) if removing(plan) else install_steps.STEPS
    for index, step in enumerate(steps):
        row = ui.frame('Checking', 'Ctrl+C quits')
        if row is not None:
            row = ui.wrap(row, f'Checking what is left to do ({index + 1}/{len(steps)}): {step.title}') + 1
            for review in reviews[-(ui.size()[0] - row - 2):]:
                done = 'check failed' if review.error else f'{len(review.items)} to do' if review.items else 'nothing to do'
                ui.put(row, 4, f'{review.title:<10} {done}', ui.style('dim'))
                row += 1
            ui.window.refresh()
        reviews.append(review_step(plan, step))
    return reviews


def review(ui, plan):
    reviews = collect(ui, plan)
    warnings = review_warnings(plan, reviews)
    expanded = set()
    cursor, top = first_work(reviews), 0
    while True:
        row = ui.frame('Review', 'Up/Down move   Enter details   a apply   r check again   Esc back   q quit')
        if row is None:
            ui.key()
            continue
        height = ui.size()[0]
        work = [entry for entry in reviews if entry.items or entry.error]
        if removing(plan):
            ui.put(row, 2, 'Removing', ui.style('dim'))
            what = f'what only {", ".join(removed_profiles(plan))} set up' if removed_profiles(plan) else 'what the installer set up'
            ui.put(row, 14, what + (f', as the {plan.distro.MANAGER} history tells' if plan.record.get('reconstructed') else ', from its record'))
        else:
            ui.put(row, 2, 'Profiles', ui.style('dim'))
            ui.put(row, 14, ', '.join(plan.profiles))
        row += 1
        if plan.firmware:
            ui.put(row, 2, 'Firmware', ui.style('dim'))
            ui.put(row, 14, plan.firmware)
            row += 1
        ui.put(row, 2, 'Same as', ui.style('dim'))
        ui.put(row, 14, command(plan))
        row += 2
        for warning in warnings:
            row = ui.wrap(row, '! ' + warning, ui.style('warn'))
        if not work:
            done = ('nothing of them is left.' if removed_profiles(plan) else 'nothing of the desktop is left.') if removing(plan) \
                else 'this system already matches the chosen profiles.'
            row = ui.wrap(row, 'Nothing to do: ' + done, ui.style('ok'))
        else:
            steps = '1 step has' if len(work) == 1 else f'{len(work)} steps have'
            row = ui.wrap(row, f'{steps} work. Each one checks again right before it runs, so the counts can change.', ui.style('dim'))
        row += 1
        rows = review_rows(reviews, expanded)
        cursor = min(cursor, len(rows) - 1)
        visible = max(height - 1 - row, 1)
        top = min(max(top, cursor - visible + 1), cursor)
        for offset, (_, text, style) in enumerate(rows[top:top + visible]):
            selected = top + offset == cursor
            ui.put(row + offset, 2, ('> ' if selected else '  ') + text, ui.style(style) | (curses.A_REVERSE if selected else 0))
        key = ui.key()
        if key in UP:
            cursor = max(cursor - 1, 0)
        elif key in DOWN:
            cursor = min(cursor + 1, len(rows) - 1)
        elif key == curses.KEY_PPAGE:
            cursor = max(cursor - visible, 0)
        elif key == curses.KEY_NPAGE:
            cursor = min(cursor + visible, len(rows) - 1)
        elif key in ENTER or key == ' ':
            step = rows[cursor][0]
            expanded ^= {step}
            # Folding leaves the cursor on the step line, not on a row that is gone.
            cursor = next(index for index, entry in enumerate(review_rows(reviews, expanded)) if entry[0] == step)
        elif key == 'r':
            reviews = collect(ui, plan)
            warnings = review_warnings(plan, reviews)
            expanded.clear()
            cursor, top = first_work(reviews), 0
        elif key == 'a' and work:
            verb = f'Remove {", ".join(removed_profiles(plan))} in' if removed_profiles(plan) else 'Remove the desktop in' if removing(plan) else 'Apply'
            ui.footer(f'{verb} {steps.split()[0]} {"step" if len(work) == 1 else "steps"} now? sudo asks for your password once. [y/N]', 'warn')
            if ui.key() in ('y', 'Y'):
                return 'apply'
        elif key in BACK:
            return 'back'
        elif key == 'q':
            return 'quit'


def notice(ui, title, text):
    while True:
        row = ui.frame(title, 'Enter back')
        if row is not None:
            ui.wrap(row, text)
        if ui.key() in ENTER + BACK:
            return


# Updates: what is newer than the installed desktop, from each source, to pick and apply. The repository goes
# alone and first: what it brings can move the pins, so the rest is checked again after it.
# selectable: there is something to apply. pins: what applying it writes into the manifest.
Source = namedtuple('Source', 'key title summary details note selectable pins error', defaults=(False, (), ''))
MANIFEST = REPO / 'scripts/install/manifest.toml'
HELPERS = REPO / 'shell/.local/libexec/desktop'
# The installer step that applies each source; Flatpak and the repository are done here.
STEP_OF = {'system': 'upgrade', 'aur': 'aur', 'clones': 'clones', 'archives': 'archives'}


def shell_helper(name):
    # A helper of the shell, from this repository. Its folder goes last on the path: it holds a calendar.py, which
    # must not hide the standard library's.
    if str(HELPERS) not in sys.path:
        sys.path.append(str(HELPERS))
    spec = importlib.util.spec_from_file_location('desktop_' + name, HELPERS / f'{name}.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def counted(number, word):
    return f'{number} {word}' + ('' if number == 1 else 's')


def failed_source(key, title, error):
    return Source(key, title, 'check failed', str(error).splitlines(), '', error=str(error))


def package_source(plan, updates):
    # The same listing as the update icon in the bar.
    listed, error = updates.system_updates()
    if error:
        return failed_source('system', 'System packages', error)
    note = f'Applied as the installer applies it: {plan.distro.MANAGER}, every update at once.'
    if any(package['name'] in updates.COMPOSITOR for package in listed):
        note += ' Hyprland is among them: log out and back in afterwards, and the plugins rebuild at that login.'
    summary = f'{counted(len(listed), "update")} ({plan.distro.MANAGER})' if listed else 'up to date'
    return Source('system', 'System packages', summary, [f'{package["name"]} {package["version"]}' for package in listed],
                  note, bool(listed))


def flatpak_source(updates):
    listed, error = updates.flatpak_listing()
    if error:
        return failed_source('flatpak', 'Flatpak apps', error)
    details = [f'{app["id"]} {app["version"]}'.strip() for app in listed]
    return Source('flatpak', 'Flatpak apps', counted(len(listed), 'update') if listed else 'up to date', details,
                  'flatpak update: the system apps with sudo, your own as you.', bool(listed))


PIN_NOTES = {
    'aur': 'Review the PKGBUILD changes first (Enter shows the links). The new commits go into '
           'scripts/install/manifest.toml, for you to commit, and makepkg builds them.',
    'clones': "Each clone follows its release tags (track = 'tags' in the manifest) or else the head of its branch. "
              'The new commits go into scripts/install/manifest.toml, for you to commit, and the clones step checks them out.',
    'archives': 'Release archives update themselves once installed (Herdr and hc): a new pin only changes what a new install '
                'unpacks. The new version and sha256 go into scripts/install/manifest.toml, for you to commit.',
}


def pin_source(plan, kind, title):
    # The pins of the installed profiles with a newer commit upstream; None when the profiles pin nothing of kind.
    items = install_plan.merged(plan, kind)
    if not items:
        return None
    pins, held, details, failed = [], [], [], []
    for item in items:
        try:
            pin = install_pins.newer_pin(kind, item)
        except OSError as error:
            pin, details = False, details + [f'{install_pins.pin_name(kind, item)}: {error}']
        if pin is False:
            failed.append(install_pins.pin_name(kind, item))
        elif pin and kind == 'clones' and not install_steps.clone_ours(install_steps.clone_path(item)):
            # The clones step leaves a changed clone alone: the pin would move without it.
            held.append(pin.name)
            details += [f'{pin.name} {pin.label}: ~/{item["path"]} has local changes, so it stays as it is '
                        f'(git -C ~/{item["path"]} status shows them).']
        elif pin:
            pins.append(pin)
            details += [f'{pin.name} {pin.label}', '  changes: ' + pin.url]
    error = f'{", ".join(failed)}: the remote did not answer.' if failed else ''
    summary = (', '.join(f'{pin.name} {pin.label}' for pin in pins) or (f'{", ".join(held)}: newer, but changed here' if held else '')
               or ('check failed' if failed else ('at their latest versions' if kind == 'archives' else 'at their latest commits')))
    return Source(kind, title, summary, details + ([error] if error else []), PIN_NOTES[kind], bool(pins), tuple(pins), error)


def git(*arguments):
    # Never a password or passphrase prompt over the screen: ssh fails instead, unless the user set their own command.
    environment = dict(os.environ, GIT_TERMINAL_PROMPT='0', LC_ALL='C')
    if 'GIT_SSH_COMMAND' not in environment and not install_plan.query('git', '-C', str(REPO), 'config', 'core.sshCommand').stdout.strip():
        environment['GIT_SSH_COMMAND'] = 'ssh -o BatchMode=yes'
    return subprocess.run(('git', '-C', str(REPO), *arguments), capture_output=True, text=True, env=environment, timeout=120)


# Why channel.py verify() refuses the branch followed.
REFUSED = {
    'unsigned': 'not signed by a key this computer trusts, so it is not installed',
    'verifier': 'its signature cannot be checked without ssh-keygen (OpenSSH): install it first',
}


def repository_source():
    # Only a fast-forward: a clean tree with nothing the branch it follows lacks. That branch is stable, which every
    # release moves to its tag, or the upstream for a maintainer (channel.py).
    channel = shell_helper('channel')
    upstream, remote = channel.upstream(git)
    if remote is None:
        return Source('repository', 'Repository', 'no upstream branch to compare with', [], 'git branch --set-upstream-to sets one.')
    fetched = git('fetch', '--quiet', remote)
    if fetched.returncode:
        return failed_source('repository', 'Repository', 'git fetch failed: ' + (fetched.stderr or fetched.stdout).strip()[-300:])
    followed = channel.target(git, upstream, remote)
    behind = int(git('rev-list', '--count', f'HEAD..{followed}').stdout.strip() or 0)
    ahead = int(git('rev-list', '--count', f'{followed}..HEAD').stdout.strip() or 0)
    log = git('log', '--format=%h %s', f'HEAD..{followed}').stdout.splitlines()
    dirty = bool(git('status', '--porcelain', '--untracked-files=no').stdout.strip())
    # Also with nothing new: the first check of a version that ships the signers' keys saves them.
    refused = channel.verify(git, followed)[0]
    installed = channel.version(git)
    latest = channel.version(git, followed) if behind else installed
    # A release says what changed in its changelog; between releases (a maintainer on main) the commits do.
    notes = channel.between(channel.changelog_at(git, followed), installed, latest) if latest != installed else []
    details = [line for section in notes for line in [f'{section["version"]} {section["date"]}'.strip(), *section['notes'].splitlines()]] or log
    command = ' '.join(('git', *channel.update_command(followed, upstream)))
    note = f'{command}: it changes the running desktop at once, as editing the files does.'
    moving = f'{installed or "this version"} to {latest}' if latest and latest != installed else ''
    if not behind:
        summary = f'up to date with {followed}' + (f', {ahead} commits ahead' if ahead else '')
        return Source('repository', 'Repository', summary, [], note)
    if refused:
        summary = f'{latest if moving else followed}: {REFUSED[refused]}'
        return Source('repository', 'Repository', summary, [], 'Do not pull it by hand before you know why: '
                      'docs/guide/troubleshooting.md.', error=summary)
    if ahead:
        if followed != upstream:
            return Source('repository', 'Repository', f'{ahead} commits newer than {followed}: it follows stable from the release '
                          'that has them', details, note)
        return Source('repository', 'Repository', f'{behind} behind and {ahead} ahead of {followed}: merge it by hand', details, note)
    if dirty:
        return Source('repository', 'Repository', f'{moving or f"{behind} commits behind {followed}"}, with local changes: commit '
                      'or stash them first', details, note)
    return Source('repository', 'Repository', moving or f'{behind} commits behind {followed}', details, note, True)


def update_repository():
    # The fast-forward repository_source offered, to the branch it follows; then the new version's changelog shows.
    channel = shell_helper('channel')
    upstream, remote = channel.upstream(git)
    followed = channel.target(git, upstream, remote)
    # Checked again: the update timer may have fetched since the offer.
    refused, commit = channel.verify(git, followed)
    if refused:
        sys.exit(f'Repository: {followed}: {REFUSED[refused]}.')
    for command in channel.update_commands(followed, upstream, commit):
        print('Running: git ' + ' '.join(command), flush=True)
        subprocess.run(('git', '-C', str(REPO), *command), check=True)


def desktop_source(plan):
    # What the installed profiles still need from the manifest, after a pull for instance. The upgrade is the
    # System packages line.
    work = [review for review in (review_step(plan, step) for step in install_steps.STEPS if step.title != 'upgrade')
            if review.items or review.error]
    details = []
    for review in work:
        details.append(f'{review.title}: ' + (f'check failed: {review.error.splitlines()[0]}' if review.error else f'{len(review.items)} to do'))
        details += ['  ' + item for item in review.items[:5]] + (['  ...'] if len(review.items) > 5 else [])
    summary = f'{counted(len(work), "step")} to do' if work else 'matches the installed profiles'
    return Source('desktop', 'Desktop', summary, details, 'Install or update the desktop, in the menu, applies this, after its own review.')


def plugins_source():
    return Source('plugins', 'Hyprland plugins', PLUGIN_STATES[bundle.status()], [],
                  'Built for one Hyprland build, and replaced only at a login, before they load.')


def maintainer():
    # Who moves the pins and publishes releases: `git config desktop.maintainer true` in this repository. Everyone
    # else gets the pins with the releases, and the Desktop line applies them: pinning here would leave local changes
    # that stop the next update.
    return shell_helper('channel').maintainer(git)


def check_updates(ui, plan):
    plan.distro.remember_answers()
    updates = shell_helper('updates')
    pins = (
        ('aur', 'AUR packages', lambda: pin_source(plan, 'aur', 'AUR packages')),
        ('clones', 'zsh plugins', lambda: pin_source(plan, 'clones', 'zsh plugins')),
        ('archives', 'Release archives', lambda: pin_source(plan, 'archives', 'Release archives')),
    ) if maintainer() else ()
    checks = (
        ('system', 'System packages', lambda: package_source(plan, updates)),
        ('flatpak', 'Flatpak apps', lambda: flatpak_source(updates)),
        *pins,
        ('repository', 'Repository', repository_source),
        ('desktop', 'Desktop', lambda: desktop_source(plan)),
        ('plugins', 'Hyprland plugins', plugins_source),
    )
    sources = []
    for index, (key, title, check) in enumerate(checks):
        row = ui.frame('Updates', 'Ctrl+C quits')
        if row is not None:
            ui.wrap(row, f'Looking for updates ({index + 1}/{len(checks)}): {title}')
            ui.window.refresh()
        try:
            source = check()
        except (subprocess.SubprocessError, RuntimeError, OSError, ValueError) as error:
            source = failed_source(key, title, error)
        if source:
            sources.append(source)
    return sources


def recorded_profiles():
    # The profiles the installer applied here, from its record; a missing package does not make one less of them.
    # Quiet: an unreadable record says so on stderr, over the screen.
    with redirect_stderr(io.StringIO()):
        record = install_record.load_record()
    profiles = install_removal.recorded_profiles(record) or []
    return tuple(name for name in install_plan.manifest_units() if name in profiles or name == 'core' and profiles)


def default_choice(sources):
    # Everything there is to apply, but the repository, which goes alone.
    return {source.key for source in sources if source.selectable and source.key != 'repository'}


def update_rows(sources, chosen, expanded):
    rows = []
    for index, source in enumerate(sources):
        box = ('[x]' if source.key in chosen else '[ ]') if source.selectable else '   '
        style = 'accent' if source.selectable else 'error' if source.error else 'dim'
        mark = ('-' if index in expanded else '+') if source.details else ' '
        rows.append((index, f'{mark} {box} {source.title:<17} {source.summary}', style))
        if index in expanded:
            rows += [(index, '        ' + line, 'dim') for line in source.details]
    return rows


def picked_sources(sources, chosen):
    # What a confirmed apply does: the repository alone when it is checked, else every checked source.
    picked = [source for source in sources if source.selectable and source.key in chosen]
    repository = [source for source in picked if source.key == 'repository']
    return ('pull', repository) if repository else ('apply', picked)


def updates_screen(ui, plan):
    sources = check_updates(ui, plan)
    chosen, expanded = default_choice(sources), set()
    cursor, top = 0, 0
    while True:
        row = ui.frame('Updates', 'Up/Down move   Space toggle   Enter details   a apply   r check again   Esc back   q quit')
        if row is None:
            ui.key()
            continue
        height = ui.size()[0]
        row = ui.wrap(row, 'What is newer than this desktop. The checked lines are applied together; the repository goes '
                      'alone and first, and the rest is checked again after it.', ui.style('dim')) + 1
        rows = update_rows(sources, chosen, expanded)
        cursor = min(cursor, len(rows) - 1)
        source = sources[rows[cursor][0]]
        # Room for the note of the highlighted line at the bottom.
        visible = max(height - 1 - row - 4, 1)
        top = min(max(top, cursor - visible + 1), cursor)
        for offset, (_, text, style) in enumerate(rows[top:top + visible]):
            selected = top + offset == cursor
            ui.put(row + offset, 2, clip(('> ' if selected else '  ') + text, ui.size()[1] - 4),
                   ui.style(style) | (curses.A_REVERSE if selected else 0))
        ui.wrap(row + len(rows[top:top + visible]) + 1, source.note, ui.style('dim'))
        key = ui.key()
        if key in UP:
            cursor = max(cursor - 1, 0)
        elif key in DOWN:
            cursor = min(cursor + 1, len(rows) - 1)
        elif key == curses.KEY_PPAGE:
            cursor = max(cursor - visible, 0)
        elif key == curses.KEY_NPAGE:
            cursor = min(cursor + visible, len(rows) - 1)
        elif key in ENTER:
            index = rows[cursor][0]
            expanded ^= {index}
            cursor = next(position for position, entry in enumerate(update_rows(sources, chosen, expanded)) if entry[0] == index)
        elif key == ' ' and source.selectable:
            chosen ^= {source.key}
        elif key == 'r':
            sources = check_updates(ui, plan)
            chosen, expanded = default_choice(sources), set()
            cursor, top = 0, 0
        elif key == 'a':
            action, picked = picked_sources(sources, chosen)
            if not picked:
                ui.footer('Nothing is checked: Space checks a line.', 'warn')
                ui.key()
            elif action == 'pull':
                ui.footer('Update the repository now? The rest is checked again after it. [y/N]', 'warn')
                if ui.key() in ('y', 'Y'):
                    return action, picked
            else:
                ui.footer(f'Apply {len(picked)} now? sudo asks for your password once. [y/N]', 'warn')
                if ui.key() in ('y', 'Y'):
                    return action, picked
        elif key in BACK:
            return 'back', None
        elif key == 'q':
            return 'quit', None


def interface(window, plan, preset=False, start='menu', adding=(), removal=()):
    # A state machine over the screens; what comes back is run after curses has given the terminal back.
    # preset: --profiles was given, and wins over what is found on the system. start: menu, updates, profiles
    # (adding: profiles checked on top of the installed ones, --add) or removal (removal: the profiles, --remove).
    ui = Screen(window)
    stage, mode, statuses = start, 'install', None
    while True:
        if stage == 'menu':
            mode = menu(ui)
            if mode == 'quit':
                return None
            stage = mode if mode in ('uninstall', 'updates', 'remove') else 'profiles'
        elif stage == 'remove':
            if statuses is None:
                statuses = detect(ui, plan)
            outcome, removal = choose_removal(ui, plan, statuses, removal)
            if outcome == 'quit':
                return None
            stage = 'removal' if outcome == 'next' else 'menu'
        elif stage == 'removal':
            # Back to the choice, or to the menu when the profiles came with --remove.
            stage = 'remove' if start != 'removal' else 'menu'
            start = 'menu'
            if 'plugins' in removal and install_undo.hyprland_running():
                notice(ui, 'Remove profiles', 'Removing plugins takes away the Hyprland plugins, which the running Hyprland has '
                       'loaded. Log out, switch to a console with Ctrl+Alt+F3, sign in there and start this again.')
                continue
            if ui.frame('Remove profiles', 'Ctrl+C quits') is not None:
                ui.wrap(2, 'Reading what the installer set up...')
                ui.window.refresh()
            if statuses is None:
                statuses = detect(ui, plan)
            # What is installed without a record stays, and is recorded: the units file then keeps it.
            going, recorded = install_plan.with_parts(removal), recorded_profiles()
            keep = tuple(name for name in install_plan.manifest_units()
                         if name != 'core' and name not in going and name not in recorded and unit_installed(statuses, name))
            try:
                with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
                    current = install_removal.removal_plan(plan, removal, keep=keep)
            except (subprocess.CalledProcessError, RuntimeError, OSError) as error:
                notice(ui, 'Remove profiles', f'What the installer set up could not be read: {error}')
                continue
            outcome = review(ui, current)
            if outcome == 'quit':
                return None
            if outcome == 'apply':
                return 'uninstall', current
        elif stage == 'updates':
            # Of the profiles of this desktop, whatever --profiles says.
            stage = 'menu'
            if not install_undo.desktop_present():
                notice(ui, 'Updates', 'The desktop is not installed yet: Install or update the desktop comes first.')
                continue
            profiles = recorded_profiles()
            if not profiles:
                if statuses is None:
                    statuses = detect(ui, plan)
                profiles = tuple(name for name in install_plan.manifest_units() if name == 'core' or unit_installed(statuses, name))
            current = plan._replace(profiles=profiles)
            outcome, picked = updates_screen(ui, current)
            if outcome == 'quit':
                return None
            if outcome in ('pull', 'apply'):
                return 'pull' if outcome == 'pull' else 'updates', current, picked
        elif stage == 'uninstall':
            # Back to the menu whatever the answer, unless the removal is confirmed.
            stage = 'menu'
            if install_undo.hyprland_running():
                notice(ui, 'Remove the desktop', 'Hyprland is running, and removing the desktop takes away the configuration '
                       'it runs on. Log out, switch to a console with Ctrl+Alt+F3, sign in there and start this again.')
                continue
            if ui.frame('Remove the desktop', 'Ctrl+C quits') is not None:
                ui.wrap(2, 'Reading what the installer set up...')
                ui.window.refresh()
            try:
                with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
                    removal = install_undo.uninstall_plan(plan)
            except (subprocess.CalledProcessError, RuntimeError, OSError) as error:
                notice(ui, 'Remove the desktop', f'What the installer set up could not be read: {error}')
                continue
            outcome = review(ui, removal)
            if outcome == 'quit':
                return None
            if outcome == 'apply':
                return 'uninstall', removal
        elif stage == 'profiles':
            if statuses is None:
                statuses = detect(ui, plan)
                if not preset:
                    found = preselected(statuses)
                    plan = plan._replace(profiles=install_plan.normalized(set(found) | set(adding)))
            outcome, profiles = choose_profiles(ui, plan, mode, statuses, preset)
            plan = plan._replace(profiles=profiles)
            if outcome == 'quit':
                return None
            if outcome == 'back':
                stage = 'menu'
            elif mode == 'post':
                return 'post', plan
            elif firmware_items(plan):
                stage = 'firmware'
            else:
                plan, stage = plan._replace(firmware=None), 'review'
        elif stage == 'firmware':
            outcome, firmware = choose_firmware(ui, plan, firmware_items(plan))
            plan = plan._replace(firmware=firmware)
            stage = 'review' if outcome == 'next' else 'profiles'
        elif stage == 'review':
            outcome = review(ui, plan)
            if outcome == 'quit':
                return None
            if outcome == 'apply':
                return 'apply', plan
            stage = 'firmware' if firmware_items(plan) else 'profiles'


def keep_sudo(stop):
    # A long dnf transaction outlasts the sudo timeout: refresh it so the run does not stop to ask again.
    while not stop.wait(SUDO_REFRESH):
        subprocess.run(('sudo', '-n', '-v'), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def confirm(question):
    try:
        return input(question).strip().lower() in ('y', 'yes')
    except EOFError:
        return False


def apply(plan):
    if removing(plan) and (not removed_profiles(plan) or 'plugins' in removed_profiles(plan)):
        install_run.refuse_uninstall()
    if removing(plan) and not removed_profiles(plan):
        install_record.load_record(set_aside=True)  # An unreadable record is kept aside before uninstall marks it undone.
    print(f'Running: {command(plan)}', flush=True)
    subprocess.run(('sudo', '-v'), check=True)
    stop = threading.Event()
    threading.Thread(target=keep_sudo, args=(stop,), daemon=True).start()
    try:
        done = install_run.run_steps(plan, False, undo_steps(plan) if removing(plan) else install_steps.STEPS)
    finally:
        stop.set()
    if removed_profiles(plan):
        print(f'Done: {", ".join(removed_profiles(plan))} removed.' if done else 'Nothing to do.')
        return 0
    if removing(plan):
        install_run.after_uninstall(plan, done)
    else:
        install_run.next_steps(plan, done)
    # Inside the running desktop, only when the applied steps need it (firmware, the boot target).
    reboot = not install_undo.hyprland_running() or install_run.restart_needed() == 'reboot'
    if done and install_plan.booted() and reboot and confirm('Reboot now? [y/N] '):
        subprocess.run(('sudo', 'systemctl', 'reboot'), check=True)
    return 0


def pull(plan):
    # Then this program starts again from the new version, on the updates screen: the pins may have moved.
    before = git('rev-parse', 'HEAD').stdout.strip()
    update_repository()
    after_pull(plan, before)
    # The bar listed these commits until now.
    refresh_bar('repository')
    print('Checking again with the new version...', flush=True)
    os.execv(sys.executable, [sys.executable, str(REPO / 'scripts/install-tui.py'), '--updates'])


def after_pull(plan, before):
    # The running desktop follows its files at once, but a new file needs its link first: Hyprland would load a
    # module that requires it and fail until then, and Quickshell does not pick new files up on its own.
    changed = git('diff', '--name-only', before, 'HEAD').stdout.split()
    if not changed or not shutil.which('stow'):
        return
    print('Linking new files: ' + ' '.join(install_steps.stow_command(plan, 'apply')), flush=True)
    subprocess.run(install_steps.stow_command(plan, 'apply'), check=True)
    # The pull may bring migrations of state outside the repository (migrations/): they run now, as the user.
    subprocess.run((sys.executable, str(REPO / 'shell/.local/libexec/desktop/migrations.py'), 'run'), check=False)
    if not os.environ.get('HYPRLAND_INSTANCE_SIGNATURE'):
        return
    if any(path.startswith('hypr/') for path in changed):
        subprocess.run(('hyprctl', 'reload'), check=False, stdout=subprocess.DEVNULL)
    if any(path.startswith('quickshell/') for path in changed):
        # Through Hyprland, not from here: the shell's supervisor starts it with the session's environment.
        print('Restarting the shell...', flush=True)
        command = str(Path.home() / '.local/bin/desktop-shell') + ' restart'
        subprocess.run(('hyprctl', 'eval', f'hl.dispatch(hl.dsp.exec_cmd({json.dumps(command)}))'), check=False,
                       stdout=subprocess.DEVNULL)


def update_flatpaks():
    # The system's apps with sudo, as the installer installs them; your own as you.
    subprocess.run(('sudo', 'flatpak', 'update', '--system', '-y', '--noninteractive'), check=True)
    if install_plan.query('flatpak', 'list', '--user', '--app', '--columns=application').stdout.strip():
        subprocess.run(('flatpak', 'update', '--user', '-y', '--noninteractive'), check=True)


def update_firmware():
    # fwupd's updates from its metadata; a UEFI capsule is staged for the next boot, which the updates panel then
    # asks for (updates.py restart_state). Exit 2 is "nothing to do".
    result = subprocess.run(('sudo', 'fwupdmgr', 'update', '--assume-yes', '--no-reboot-check'), check=False)
    if result.returncode not in (0, 2):
        raise subprocess.CalledProcessError(result.returncode, 'fwupdmgr update')


def refresh_bar(*sources):
    # The update icon shows what updates.py found last: check again, as the update terminal does (sources: only
    # those, as desktop-updates check repository).
    command = Path.home() / '.local/bin/desktop-updates'
    if command.exists():
        subprocess.run((str(command), 'check', *sources), check=False)


def apply_updates(plan, picked):
    keys = {source.key for source in picked}
    print('Updating: ' + ', '.join(source.title for source in picked), flush=True)
    subprocess.run(('sudo', '-v'), check=True)
    stop = threading.Event()
    threading.Thread(target=keep_sudo, args=(stop,), daemon=True).start()
    pins = [pin for source in picked for pin in source.pins]
    try:
        if pins:
            text = MANIFEST.read_text(encoding='utf-8')
            for pin in pins:
                text = install_pins.apply_pin(text, pin)
            MANIFEST.write_text(text, encoding='utf-8')
            print(f'Pinned in {MANIFEST.relative_to(REPO)}: ' + ', '.join(f'{pin.name} {pin.label}' for pin in pins), flush=True)
            # Read again: the steps below build and check out what it pins now.
            plan = install_plan.load_plan(plan.profiles, firmware=plan.firmware)
        titles = {STEP_OF[key] for key in keys if key in STEP_OF}
        steps = tuple(step for step in install_steps.STEPS if step.title in titles)
        # A snapshot of the root before the system update and one after, failed or not (utils.snapshots).
        snapshot = install_snapshots.before() if 'system' in keys else ''
        try:
            if steps:
                install_run.run_steps(plan, False, steps)
        finally:
            install_snapshots.after(snapshot)
        if 'flatpak' in keys:
            update_flatpaks()
        if 'firmware' in keys:
            update_firmware()
    finally:
        stop.set()
    if keys & {'system', 'flatpak', 'firmware'}:
        refresh_bar()
    if pins:
        print(f'{MANIFEST.relative_to(REPO)} changed: commit it, so the other machines get the same pins.')
    state = bundle.status()
    if state not in (bundle.CURRENT, bundle.MISSING):
        print('Hyprland plugins: ' + PLUGIN_STATES[state] + '.')
    print('Done.')
    return 0


# What Settings can apply without a terminal (updates.py apply): the lines of the updates screen it shows.
HEADLESS = {'system': 'System packages', 'flatpak': 'Flatpak apps', 'firmware': 'Firmware', 'repository': 'Repository'}


def apply_headless(keys):
    """--apply-updates: the updates screen's apply, without the screen, for Settings (updates.py apply runs it behind
    the root broker). The repository goes first, as on the screen, and the rest is applied by its new version."""
    if set(keys) - set(HEADLESS) or not keys:
        sys.exit(f'--apply-updates takes {", ".join(HEADLESS)}.')
    profiles = recorded_profiles() or tuple(install_plan.default_profiles().split(','))
    plan = install_plan.load_plan(profiles)
    install_run.refuse(plan)
    rest = [key for key in HEADLESS if key in keys and key != 'repository']
    if 'repository' in keys:
        source = repository_source()
        if not source.selectable:
            sys.exit(f'Repository: {source.summary}.')
        before = git('rev-parse', 'HEAD').stdout.strip()
        update_repository()
        after_pull(plan, before)
        refresh_bar('repository')
        if rest:
            # The pins and this program may have changed with the pull: the new version applies the rest.
            print('Applying the rest with the new version...', flush=True)
            os.execv(sys.executable, [sys.executable, str(REPO / 'scripts/install-tui.py'), '--apply-updates', ','.join(rest)])
        print('Done.')
        return 0
    return apply_updates(plan, [Source(key, HEADLESS[key], '', [], '', True) for key in rest])


def set_locale():
    """The environment's locale, for curses to draw UTF-8. One the system lacks (LC_MESSAGES=en_US.UTF-8 with
    only Italian installed, say) makes setlocale fail: then the character set alone, else C.UTF-8."""
    for category, name in ((locale.LC_ALL, ''), (locale.LC_CTYPE, ''), (locale.LC_CTYPE, 'C.UTF-8')):
        try:
            locale.setlocale(category, name)
            return
        except locale.Error:
            continue


def main(argv=None):
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--firmware', metavar='DIR', help='directory the firmware screen starts with')
    parser.add_argument('--profiles', help='profiles chosen at the start (default: the ones installed, or on a fresh system '
                        f'{install_paths.DEFAULT_PROFILES}, and tablet on a 2-in-1)')
    parser.add_argument('--updates', action='store_true', help='start on the updates screen')
    parser.add_argument('--add', metavar='PROFILES', help='start on the profiles, these checked on top of the installed ones')
    parser.add_argument('--remove', metavar='PROFILES', help='start on the review of removing these profiles (not core)')
    parser.add_argument('--apply-updates', metavar='KEYS', help='apply these updates without the screen (system, flatpak, '
                        'repository), as Settings does')
    args = parser.parse_args(argv)
    if args.apply_updates is not None:
        if os.geteuid() == 0:
            sys.exit('Run as the desktop user: the installer asks sudo for each system change.')
        return apply_headless(tuple(key for key in args.apply_updates.split(',') if key))
    adding = tuple(args.add.split(',')) if args.add else ()
    removal = tuple(args.remove.split(',')) if args.remove else ()
    if sum(bool(value) for value in (args.updates, adding, removal, args.profiles and (adding or removal))) > 1:
        parser.error('--updates, --add and --remove go one at a time, and --add or --remove without --profiles.')
    units = install_plan.manifest_units()
    if adding and set(adding) - set(units):
        parser.error(f'--add takes {", ".join(units)}.')
    if removal and not install_removal.removable_profiles(removal):
        parser.error(f'--remove takes {", ".join(units[1:])}; Remove the desktop removes core.')
    profiles = tuple((args.profiles or install_plan.default_profiles()).split(','))
    if not install_plan.valid_profiles(profiles):
        parser.error(f'--profiles needs core, and takes only {", ".join(units)}.')
    profiles = install_plan.normalized(profiles)
    # Adding a profile brings its default parts; removing one, all of its parts.
    adding = install_plan.normalized(set(adding) | {part for name in adding for part in install_plan.default_parts(name)})
    removal = install_plan.with_parts(removal) if removal else ()
    if os.geteuid() == 0:
        sys.exit('Run as the desktop user: the installer asks sudo for each system change.')
    if not (sys.stdin.isatty() and sys.stdout.isatty()):
        sys.exit('Run it in a terminal; without one, use install-desktop.py.')
    plan = install_plan.load_plan(profiles, firmware=args.firmware)
    install_run.refuse(plan)
    set_locale()
    os.environ.setdefault('ESCDELAY', '25')
    try:
        start = 'updates' if args.updates else 'profiles' if adding else 'removal' if removal else 'menu'
        choice = curses.wrapper(interface, plan, bool(args.profiles), start, adding, removal)
    except curses.error as error:
        sys.exit(f'This terminal cannot draw the installer ({error}): use install-desktop.py.')
    if choice is None:
        print('Nothing changed.')
        return 0
    action, plan, *picked = choice
    if action == 'post':
        install_run.post(plan)
        return 0
    if action == 'pull':
        return pull(plan)
    if action == 'updates':
        return apply_updates(plan, picked[0])
    return apply(plan)


if __name__ == '__main__':
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit('\nInterrupted. Run it again: each step picks up where it stopped.')
    except (subprocess.CalledProcessError, RuntimeError, OSError) as error:
        sys.exit(f'{error}\nRun it again once fixed: each step picks up where it stopped.')
