#!/usr/bin/env python3
"""desktop-power with stand-in programs: whatever the shell does the session is locked, and suspend never skips the lock.

Nothing here may reach the real session. The environment is built from scratch, with PATH holding only stand-ins and
links to a few harmless tools, and the script is not run at all if it names a program outside PATH.
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
import unittest

REPO = Path(__file__).resolve().parents[2]
POWER = REPO / 'shell/.local/bin/desktop-power'
BASH = shutil.which('bash')
HARMLESS = ('flock', 'grep', 'python3', 'sleep', 'timeout')
# Writes its name and arguments to $CALLS.
RECORDS = 'echo "${0##*/}${*:+ $*}" >> "$CALLS"\n'
THEMED = '''general {
    fingerprint:enabled = true
}
label {
    position = 0, -90
    valign = top
}
label {
    position = 0, 258
    valign = bottom
}
input-field {
    size = 300, 56
    position = 0, 180
    valign = bottom
}
'''


class Power(unittest.TestCase):
    def setUp(self):
        source = POWER.read_text(encoding='utf-8').split('\n', 1)[1]
        outside = re.search(r'(?<![\w}~])/(usr|bin|sbin|opt)/|\bPATH=|\b(sudo|busctl|gdbus|dbus-send)\b', source)
        self.assertIsNone(outside, 'desktop-power could reach the real session from here: not run')
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.tools, self.runtime = self.root / 'bin', self.root / 'run'
        self.themed = self.root / 'state/desktop-theme/hyprlock.conf'
        for path in (self.tools, self.runtime, self.themed.parent, self.root / '.local/bin', self.root / '.local/libexec/desktop'):
            path.mkdir(parents=True)
        for name in HARMLESS:
            self.stand_in(name, f'exec {shutil.which(name)} "$@"\n')
        for name in ('hyprlock', 'hyprctl', 'systemctl', 'loginctl'):
            self.stand_in(name, RECORDS)
        self.stand_in('logger', '')
        self.running()
        self.shell(RECORDS)
        (self.root / '.local/libexec/desktop/i18n.py').write_text('import sys\nprint(sys.argv[1])\n')
        self.calls = self.root / 'calls'
        self.environment = {'PATH': str(self.tools), 'HOME': str(self.root), 'XDG_RUNTIME_DIR': str(self.runtime),
                            'XDG_STATE_HOME': str(self.root / 'state'), 'CALLS': str(self.calls), 'LC_ALL': 'C'}

    def stand_in(self, name, body, folder=None):
        path = (folder or self.tools) / name
        path.write_text('#!/bin/sh\n' + body)
        path.chmod(0o755)

    def shell(self, body):
        self.stand_in('desktop-shell', body, self.root / '.local/bin')

    def running(self, *names):
        # pgrep, whose last argument is the name.
        self.stand_in('pgrep', f'for name; do :; done\ncase " {" ".join(names)} " in *" $name "*) exit 0;; esac\nexit 1\n')

    def run_power(self, *arguments):
        return subprocess.run([BASH, str(POWER), *arguments], env=self.environment, cwd=self.root, stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, timeout=20)

    def called(self):
        return self.calls.read_text().splitlines() if self.calls.exists() else []


class Lock(Power):
    def test_the_shell_is_told_before_and_after_the_lock(self):
        result = self.run_power('lock')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.called(), ['desktop-shell keyboard locked', 'hyprlock --grace 0', 'desktop-shell keyboard unlocked'])

    def test_the_config_of_the_theme_is_used_unless_empty(self):
        self.themed.write_text(THEMED)
        self.run_power('lock')
        self.assertIn(f'hyprlock --grace 0 --config {self.themed}', self.called())
        self.calls.unlink()
        self.themed.write_text('')
        self.run_power('lock')
        self.assertIn('hyprlock --grace 0', self.called())

    def test_a_hung_shell_never_keeps_the_session_unlocked(self):
        # Tablet mode asks the most of the shell and the compositor. The limits are recorded and cut to a tenth of a second.
        self.stand_in('timeout', f'echo "timeout $1" >> "$CALLS"\nshift\nexec {shutil.which("timeout")} 0.1 "$@"\n')
        self.shell('exec sleep 6\n')
        self.stand_in('hyprctl', 'exec sleep 6\n')
        self.tablet()
        result = self.run_power('lock')
        self.assertEqual(result.returncode, 0, result.stderr)
        lock = next((index for index, call in enumerate(self.called()) if call.startswith('hyprlock --grace 0')), None)
        self.assertIsNotNone(lock, self.called())
        limits = [float(call.split()[1]) for call in self.called()[:lock]]
        self.assertEqual(len(limits), 3)
        # logind sleeps after 5 s whether or not the lock is up.
        self.assertLess(sum(limits), 5)

    def test_a_missing_shell_never_keeps_the_session_unlocked(self):
        (self.root / '.local/bin/desktop-shell').unlink()
        self.assertEqual(self.run_power('lock').returncode, 0)
        self.assertEqual(self.called(), ['hyprlock --grace 0'])

    def test_a_failed_lock_is_reported_and_can_be_tried_again(self):
        self.stand_in('hyprlock', RECORDS + 'exit 3\n')
        for _ in range(2):
            self.assertEqual(self.run_power('lock').returncode, 3)
        self.assertEqual(self.called(), ['desktop-shell keyboard locked', 'hyprlock --grace 0', 'desktop-shell keyboard unlocked'] * 2)

    def test_without_hyprlock_or_a_session_it_says_so(self):
        del self.environment['XDG_RUNTIME_DIR']
        result = self.run_power('lock')
        self.assertEqual((result.returncode, result.stderr.strip()), (1, 'session.errors.waylandRequired'))
        (self.tools / 'hyprlock').unlink()
        result = self.run_power('lock')
        self.assertEqual((result.returncode, result.stderr.strip()), (1, 'session.errors.lockMissing'))
        self.assertEqual(self.called(), [])

    def test_a_request_while_locked_starts_no_second_lock(self):
        # hyprlock stays until this end of the fifo closes, as until the password.
        os.mkfifo(self.root / 'password')
        self.stand_in('hyprlock', RECORDS + f'read -r _ < {self.root / "password"}\n')
        first = subprocess.Popen([BASH, str(POWER), 'lock'], env=self.environment, stdin=subprocess.DEVNULL,
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(first.wait)
        self.addCleanup(first.kill)
        deadline = time.monotonic() + 10
        while 'hyprlock --grace 0' not in self.called() and time.monotonic() < deadline:
            time.sleep(0.01)
        self.assertEqual(self.run_power('lock').returncode, 0)
        self.assertEqual(self.called(), ['desktop-shell keyboard locked', 'hyprlock --grace 0'])
        (self.root / 'password').write_text('\n')
        self.assertEqual(first.wait(timeout=10), 0)

    def test_a_lock_started_elsewhere_counts(self):
        self.running('hyprlock')
        self.assertEqual(self.run_power('lock').returncode, 0)
        self.assertEqual(self.called(), [])

    def tablet(self, themed=THEMED):
        (self.runtime / 'desktop-shell').mkdir()
        (self.runtime / 'desktop-shell/tablet.json').write_text('{"tablet": true}')
        self.themed.write_text(themed)

    def test_tablet_mode_lifts_the_field_over_the_keyboard(self):
        self.tablet()
        self.shell('[ "$1" = status ] && echo \'{"keyboard": {"area": ["eDP-1", 0, 500, 1200, 300]}}\'\n')
        self.stand_in('hyprctl', 'echo \'[{"name": "DP-1", "scale": 1}, {"name": "eDP-1", "scale": 1.5}]\'\n')
        self.assertEqual(self.run_power('lock').returncode, 0)
        config = self.runtime / 'desktop-hyprlock-tablet.conf'
        self.assertEqual(self.called(), [f'hyprlock --grace 0 --config {config}'])
        # 300 logical pixels are 450 physical ones, and the gap to the name above the field is 22: the field goes from
        # 180 to 472. What hangs from the top stays.
        lifted = THEMED.replace('0, 258', '0, 550').replace('0, 180', '0, 472').replace('enabled = true', 'enabled = false')
        self.assertEqual(config.read_text(), lifted)

    def test_a_config_the_tablet_copy_cannot_read_still_locks(self):
        self.tablet(THEMED.replace('    size = 300, 56\n', ''))
        self.shell('[ "$1" = status ] && echo \'{"keyboard": {"area": ["eDP-1", 0, 500, 1200, 300]}}\'\n')
        self.assertEqual(self.run_power('lock').returncode, 0)
        self.assertEqual(self.called()[-1], f'hyprlock --grace 0 --config {self.themed}')


class Suspend(Power):
    def test_it_only_suspends_with_the_lock_ready_to_come_first(self):
        # hypridle holds the sleep until the session is locked: without it, or without hyprlock, no suspend.
        result = self.run_power('suspend')
        self.assertEqual((result.returncode, result.stderr.strip()), (1, 'session.errors.idleNotRunning'))
        self.running('hypridle')
        (self.tools / 'hyprlock').rename(self.root / 'hyprlock')
        result = self.run_power('suspend')
        self.assertEqual((result.returncode, result.stderr.strip()), (1, 'session.errors.suspendLockMissing'))
        self.assertEqual(self.called(), [])
        (self.root / 'hyprlock').rename(self.tools / 'hyprlock')
        self.assertEqual(self.run_power('suspend').returncode, 0)
        self.assertEqual(self.called(), ['systemctl suspend'])

    def test_hypridle_locks_before_sleep_and_waits_for_it(self):
        text = (REPO / 'hypridle/.config/hypr/hypridle.conf').read_text(encoding='utf-8')
        general = dict(re.findall(r'^\s*(\w+) = (.*)$', text.split('\n}')[0], re.M))
        self.assertEqual(general['lock_cmd'], '~/.local/bin/desktop-power lock')
        self.assertEqual(general['before_sleep_cmd'], 'loginctl lock-session')
        self.assertEqual(general['inhibit_sleep'], '3')


class Session(Power):
    def test_the_other_actions(self):
        for action, call in (('reboot', 'systemctl reboot'),
                             ('poweroff', 'systemctl poweroff'), ('firmware', 'systemctl reboot --firmware-setup')):
            self.assertEqual(self.run_power(action).returncode, 0)
            self.assertEqual(self.called(), [call])
            self.calls.unlink()

    def test_logout_stops_the_services_before_hyprland(self):
        self.run_power('logout')
        self.assertEqual(self.called(), ['hyprctl dispatch hl.dsp.exit()'])
        # A session of uwsm, then one it does not know.
        for active, call in ((0, 'uwsm stop'), (1, 'hyprctl dispatch hl.dsp.exit()')):
            self.stand_in('uwsm', f'[[ $1 == check ]] && exit {active}\n' + RECORDS)
            (self.root / 'calls').unlink(missing_ok=True)
            self.run_power('logout')
            self.assertEqual(self.called(), [call])

    def test_anything_else_is_a_usage_error(self):
        for arguments in ((), ('hibernate',)):
            result = self.run_power(*arguments)
            self.assertEqual((result.returncode, result.stderr.strip()), (2, 'session.errors.usage'))
        self.assertEqual(self.called(), [])


if __name__ == '__main__':
    unittest.main()
