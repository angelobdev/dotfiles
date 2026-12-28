#!/usr/bin/env python3
"""stow.py: the dry-run passes over files that apply would back up, and apply backs them up and links."""
import os
from pathlib import Path
import runpy
import shutil
import signal
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
STOW = REPO / 'scripts/stow.py'


@unittest.skipUnless(shutil.which('stow'), 'GNU Stow is not installed')
class StowTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.target = Path(self.directory.name) / 'home'
        self.target.mkdir()
        # Never the real state: apply writes its backups there.
        self.environment = {**os.environ, 'XDG_STATE_HOME': str(Path(self.directory.name) / 'state')}

    def stow(self, action):
        return subprocess.run([str(STOW), action, '--target', str(self.target)], capture_output=True, text=True,
                              env=self.environment, timeout=120)

    def in_the_way(self):
        # A file of the user's and a link of another dotfiles setup, both where the repository links.
        mine = self.target / '.config/kitty/kitty.conf'
        mine.parent.mkdir(parents=True)
        mine.write_text('mine\n')
        elsewhere = Path(self.directory.name) / 'other/settings.ini'
        elsewhere.parent.mkdir()
        elsewhere.write_text('other\n')
        theirs = self.target / '.config/gtk-3.0/settings.ini'
        theirs.parent.mkdir(parents=True)
        theirs.symlink_to(elsewhere)
        return mine, theirs

    def test_a_dry_run_over_files_in_the_way_succeeds_and_changes_nothing(self):
        mine, theirs = self.in_the_way()
        result = self.stow('dry-run')
        self.assertEqual(result.returncode, 0, result.stderr)
        output = result.stdout + result.stderr
        self.assertIn(f'Will back up on apply: {mine}', output)
        self.assertIn(f'Will back up on apply: {theirs}', output)
        self.assertNotIn('conflicts', output)
        # Only the paths in the way are left out of the simulation: a neighbour with the same ending still links.
        self.assertIn('LINK: .local/share/desktop/templates/kitty.conf.tpl', output)
        self.assertEqual(mine.read_text(), 'mine\n')
        self.assertTrue(theirs.is_symlink())
        self.assertFalse((Path(self.directory.name) / 'state').exists())

    def test_apply_backs_up_what_is_in_the_way_and_links_the_rest(self):
        mine, theirs = self.in_the_way()
        result = self.stow('apply')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(mine.resolve(), REPO / 'kitty/.config/kitty/kitty.conf')
        self.assertEqual(theirs.resolve(), REPO / 'gtk/.config/gtk-3.0/settings.ini')
        backups = list((Path(self.directory.name) / 'state/dotfiles/backups').iterdir())
        self.assertEqual(len(backups), 1)
        self.assertEqual((backups[0] / '.config/kitty/kitty.conf').read_text(), 'mine\n')
        self.assertTrue((backups[0] / '.config/gtk-3.0/settings.ini').is_symlink())
        again = self.stow('dry-run')
        self.assertEqual(again.returncode, 0, again.stderr)
        self.assertNotIn('Will back up', again.stdout + again.stderr)


class InterruptionTests(unittest.TestCase):
    """stow.py in this process, with stand-ins for the moves and for GNU Stow, and Ctrl+C at one point of it."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.addCleanup(signal.signal, signal.SIGINT, signal.getsignal(signal.SIGINT))

    def apply(self, name, move=shutil.move, run=lambda *args, **kwargs: None):
        # A home of its own with two files in the way; returns what is in them after the interruption.
        home = self.root / name / 'home'
        files = [home / '.config/kitty/kitty.conf', home / '.config/gtk-3.0/settings.ini']
        for path in files:
            path.parent.mkdir(parents=True)
            path.write_text(f'my {path.name}')
        with mock.patch.dict(os.environ, {'XDG_STATE_HOME': str(self.root / name / 'state')}), \
                mock.patch.object(sys, 'argv', [str(STOW), 'apply', '--target', str(home)]), \
                mock.patch.object(shutil, 'which', return_value='/usr/bin/stow'), mock.patch.object(shutil, 'move', move), \
                mock.patch.object(subprocess, 'run', run), mock.patch('builtins.print'), self.assertRaises(KeyboardInterrupt):
            runpy.run_path(str(STOW), run_name='__main__')
        return [path.read_text() if path.exists() else None for path in files]

    def test_ctrl_c_while_the_files_move_aside_puts_them_back(self):
        original = shutil.move
        for number in (1, 2):
            for after in (False, True):
                calls = []

                def move(*args):
                    calls.append(args)
                    if len(calls) != number:
                        return original(*args)
                    if after:
                        original(*args)
                    raise KeyboardInterrupt
                with self.subTest(number=number, after=after):
                    self.assertEqual(self.apply(f'{number}{after}', move=move), ['my kitty.conf', 'my settings.ini'])

    def test_ctrl_c_while_stow_runs_puts_them_back(self):
        for number in (1, 2):
            calls = []

            def run(*args, **kwargs):
                calls.append(args)
                if len(calls) == number:
                    raise KeyboardInterrupt
            with self.subTest(number=number):
                self.assertEqual(self.apply(str(number), run=run), ['my kitty.conf', 'my settings.ini'])

    def test_a_second_ctrl_c_does_not_stop_the_files_on_their_way_back(self):
        original, back = shutil.move, []

        def move(source, destination):
            if '/state/' in source:
                back.append(source)
                os.kill(os.getpid(), signal.SIGINT)
            return original(source, destination)

        def run(*args, **kwargs):
            raise KeyboardInterrupt
        self.assertEqual(self.apply('twice', move=move, run=run), ['my kitty.conf', 'my settings.ini'])
        self.assertEqual(len(back), 2)


if __name__ == '__main__':
    unittest.main()
