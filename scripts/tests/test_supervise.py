#!/usr/bin/env python3
"""desktop-shell supervise with a stand-in qs: it starts the shell, but never for a Hyprland that ended."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[2]
SHELL = REPO / 'shell/.local/bin/desktop-shell'


class Supervise(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.calls = self.root / 'calls'
        tools = self.root / 'bin'
        tools.mkdir()
        for name in ('bash', 'flock', 'date', 'env'):
            (tools / name).symlink_to(shutil.which(name))
        (tools / 'qs').write_text(f'#!{shutil.which("bash")}\n[[ $1 == list ]] || echo started >> "$CALLS"\n')
        (tools / 'qs').chmod(0o755)
        self.instance = self.root / 'hypr/one'
        self.instance.mkdir(parents=True)
        self.env = {'PATH': str(tools), 'HOME': str(self.root), 'XDG_RUNTIME_DIR': str(self.root), 'CALLS': str(self.calls),
                    'HYPRLAND_INSTANCE_SIGNATURE': 'one'}

    def supervise(self):
        """The exit status, or None when it was still watching after a second."""
        try:
            return subprocess.run([shutil.which('bash'), str(SHELL), 'supervise'], env=self.env, timeout=1, capture_output=True).returncode
        except subprocess.TimeoutExpired:
            return None

    def test_it_starts_the_shell_while_hyprland_runs(self):
        (self.instance / 'hyprland.lock').write_text(f'{os.getpid()}\nwayland-1\n')
        self.assertIsNone(self.supervise())
        self.assertTrue(self.calls.exists())

    def test_an_unknown_lock_file_starts_it_too(self):
        self.assertIsNone(self.supervise())
        self.assertTrue(self.calls.exists())

    def test_it_ends_with_hyprland(self):
        ended = subprocess.Popen(['true'])
        ended.wait()
        (self.instance / 'hyprland.lock').write_text(f'{ended.pid}\nwayland-1\n')
        self.assertEqual(self.supervise(), 0)
        shutil.rmtree(self.instance)
        self.assertEqual(self.supervise(), 0)
        self.assertFalse(self.calls.exists())


if __name__ == '__main__':
    unittest.main()
