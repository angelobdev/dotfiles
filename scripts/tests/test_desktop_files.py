#!/usr/bin/env python3
"""desktop_files.py: what is listed from a throwaway Desktop folder, and moves that never overwrite."""
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / 'shell/.local/libexec/desktop'))
# Without PyGObject, or with a gi package without its contents, there is nothing to test here.
try:
    import desktop_files
except (ImportError, AttributeError, ValueError) as error:
    print(f'test_desktop_files.py: skipped ({error})')
    sys.exit(0)

APP = '[Desktop Entry]\nType=Application\nName=An app\nIcon=firefox\nExec=true\n'


class DesktopFilesTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.folder = Path(temporary.name)
        patch = mock.patch.object(desktop_files, 'failed', side_effect=lambda message: 1)
        self.failed = patch.start()
        self.addCleanup(patch.stop)

    def write(self, name, text='', mode=0o644):
        path = self.folder / name
        path.write_text(text, encoding='utf-8')
        path.chmod(mode)
        return path

    def listed(self):
        return {item['file']: item for item in desktop_files.entries(str(self.folder))}

    def test_listing(self):
        for name in ('b.txt', 'A.txt', '.hidden', 'old.txt~'):
            self.write(name)
        (self.folder / 'Folder').mkdir()
        self.assertEqual(list(self.listed()), ['A.txt', 'b.txt', 'Folder'])
        self.assertTrue(self.listed()['Folder']['folder'])

    def test_only_an_executable_shortcut_is_an_application(self):
        self.write('good.desktop', APP, 0o755)
        self.write('downloaded.desktop', APP)
        self.write('broken.desktop', 'nothing', 0o755)
        listed = self.listed()
        self.assertEqual((listed['good.desktop']['name'], listed['good.desktop']['icons'][0]), ('An app', 'firefox'))
        for name in ('downloaded.desktop', 'broken.desktop'):
            self.assertFalse(listed[name]['shortcut'])
            self.assertEqual(listed[name]['name'], name)

    def test_rename(self):
        path = self.write('a.txt', 'a')
        self.write('b.txt', 'b')
        for name in ('', '..', 'x/y', 'b.txt'):
            self.assertEqual(desktop_files.rename(str(path), name), 1)
        self.assertEqual((self.folder / 'b.txt').read_text(encoding='utf-8'), 'b')
        self.assertEqual(self.failed.call_count, 4)
        self.assertEqual(desktop_files.rename(str(path), 'c.txt'), 0)
        self.assertTrue((self.folder / 'c.txt').exists())

    def test_move_into_a_folder(self):
        target = self.folder / 'Folder'
        target.mkdir()
        (target / 'a.txt').write_text('kept', encoding='utf-8')
        first, second = self.write('a.txt'), self.write('b.txt')
        self.assertEqual(desktop_files.move(str(target), [str(first), str(second)]), 1)
        self.assertEqual((target / 'a.txt').read_text(encoding='utf-8'), 'kept')
        self.assertTrue(first.exists() and (target / 'b.txt').exists() and not second.exists())


if __name__ == '__main__':
    unittest.main()
