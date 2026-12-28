#!/usr/bin/env python3
"""capture.py: a screenshot never overwrites another, loses what is beyond its size, and is announced."""
from datetime import datetime
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(REPO / 'shell/.local/libexec/desktop'))
import capture  # noqa: E402

NOW = datetime(2026, 12, 28, 21, 5, 9)


class CaptureTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.source = self.folder / 'source.png'

    def test_two_in_the_same_second(self):
        names = []
        for content in (b'one', b'two'):
            self.source.write_bytes(content)
            names.append(capture.place(self.source, self.folder / 'Screenshots', NOW))
        self.assertEqual([path.name for path in names], ['Screenshot From 2026-12-28 21-05-09.png', 'Screenshot From 2026-12-28 21-05-09 (2).png'])
        self.assertEqual([path.read_bytes() for path in names], [b'one', b'two'])
        self.assertFalse(self.source.exists())

    def test_nothing_is_left_of_a_copy_that_fails(self):
        self.source.write_bytes(b'one')
        with mock.patch.object(capture.shutil, 'copyfile', side_effect=OSError('full')), self.assertRaises(OSError):
            capture.place(self.source, self.folder / 'Screenshots', NOW)
        self.assertEqual(list((self.folder / 'Screenshots').iterdir()), [])
        self.assertTrue(self.source.exists())

    @unittest.skipUnless(shutil.which('magick'), 'ImageMagick is not installed')
    def test_cut_to_its_size(self):
        subprocess.run(['magick', '-size', '12x9', 'xc:red', str(self.source)], check=True)
        capture.cut(self.source, '10x8')
        size = subprocess.run(['magick', 'identify', '-format', '%wx%h', str(self.source)], capture_output=True, text=True, check=True).stdout
        self.assertEqual(size, '10x8')
        self.assertEqual([path.name for path in self.folder.iterdir()], ['source.png'])

    def test_left_whole_without_imagemagick(self):
        self.source.write_bytes(b'not a picture')
        with mock.patch.object(capture.subprocess, 'run', side_effect=FileNotFoundError):
            capture.cut(self.source, '10x8')
        self.assertEqual(self.source.read_bytes(), b'not a picture')

    def test_saved_even_when_it_cannot_be_copied(self):
        self.source.write_bytes(b'one')
        with mock.patch.object(capture, 'pictures', return_value=self.folder), \
                mock.patch.object(capture.subprocess, 'run', side_effect=FileNotFoundError), \
                mock.patch.object(capture, 'announce', return_value='') as announced:
            self.assertEqual(capture.save(self.source), 0)
        self.assertEqual(announced.call_args.args[0], capture.tr('capture.savedOnly'))
        self.assertEqual(len(list((self.folder / 'Screenshots').iterdir())), 1)

    def test_what_is_not_asked_right(self):
        with mock.patch('sys.stderr'):
            for arguments in ([], ['save', 'x.png'], ['save', 'x.png', '0x3'], ['drop', 'x.png', '3x3']):
                self.assertEqual(capture.main(arguments), 2)


if __name__ == '__main__':
    unittest.main()
