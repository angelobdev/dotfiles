#!/usr/bin/env python3
"""dock_places.py: the latest files of a throwaway folder, and what it says of one that is gone."""
from pathlib import Path
import sys
import tempfile
import time
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / 'shell/.local/libexec/desktop'))
# Without PyGObject, or with a gi package without its contents, there is nothing to test here.
try:
    import dock_places
except (ImportError, AttributeError, ValueError) as error:
    print(f'test_dock_places.py: skipped ({error})')
    sys.exit(0)


class DockPlacesTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.folder = Path(temporary.name)

    def write(self, name):
        (self.folder / name).write_text('x', encoding='utf-8')
        time.sleep(0.02)

    def test_the_latest_come_first(self):
        for name in ('c.txt', 'a.txt', '.hidden', 'old.txt~', 'b.txt'):
            self.write(name)
        # An older file that has just been renamed has just arrived, as a finished download.
        (self.folder / 'c.txt').rename(self.folder / 'd.txt')
        result = dock_places.described(str(self.folder))
        self.assertEqual([item['file'] for item in result['files']], ['d.txt', 'b.txt', 'a.txt'])
        self.assertEqual((result['found'], result['count'], result['name']), (True, 3, self.folder.name))

    def test_no_more_than_a_fan_holds(self):
        for number in range(dock_places.NEWEST + 3):
            (self.folder / str(number)).touch()
        result = dock_places.described(str(self.folder))
        self.assertEqual((len(result['files']), result['count']), (dock_places.NEWEST, dock_places.NEWEST + 3))

    def test_a_folder_that_is_gone(self):
        result = dock_places.described(str(self.folder / 'gone'))
        self.assertEqual((result['found'], result['files'], result['name']), (False, [], 'gone'))

    def test_the_folder(self):
        self.assertEqual(dock_places.folder('~/Music'), str(Path.home() / 'Music'))
        with mock.patch.object(dock_places.GLib, 'get_user_special_dir', return_value=None):
            self.assertEqual(dock_places.folder(''), str(Path.home() / 'Downloads'))

    def test_without_a_trash(self):
        error = dock_places.GLib.Error('no such backend')
        with mock.patch.object(dock_places.Gio.File, 'new_for_uri') as uri:
            uri.return_value.query_info.side_effect = error
            self.assertIsNone(dock_places.trashed())


if __name__ == '__main__':
    unittest.main()
