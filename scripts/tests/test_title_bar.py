#!/usr/bin/env python3
"""The title bars look the same whoever draws them: one set of measures, one theme; and the one of Qt is built once per Qt."""
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(REPO / 'shell/.local/libexec/desktop'))
import qt_title_bar  # noqa: E402
import theme_assets  # noqa: E402
import theme_core  # noqa: E402

TEMPLATES = REPO / 'shell/.local/share/desktop/templates'


def constants(path):
    text = (REPO / 'native' / path).read_text(encoding='utf-8')
    found = re.findall(r'constexpr \w+ +(\w+)(?:\[\])? += ([^;]+);', text)
    return {name: [float(number) for number in re.findall(r'\d+(?:\.\d+)?', value)] for name, value in found}


class SameBarTests(unittest.TestCase):
    def test_both_bars_have_the_same_measures(self):
        ours, qt = constants('desktop-hypr/bar.cpp'), constants('qt-title-bar/title-bar.cpp')
        for name in ('HEIGHT', 'BUTTON', 'ICON', 'DISTANCE', 'EDGE', 'BACKGROUNDS', 'INACTIVE', 'DRAG_AFTER'):
            with self.subTest(name):
                self.assertTrue(ours[name])
                self.assertEqual(ours[name], qt[name])

    def test_both_bars_have_the_colours_of_a_gtk_header_bar(self):
        # Those of the repository: the computer of a check has none installed.
        with mock.patch.object(theme_core.theme_paths, 'THEME_DIRS', (TEMPLATES.parent / 'themes',)):
            graphite = theme_core.load('graphite')
        out = theme_core.render_all(graphite, TEMPLATES)
        gtk = dict(re.findall(r'@define-color (\w+) (#\w+);', out['gtk.css']))
        qt = dict(re.findall(r'^(\w+)=(.*)$', out['title-bar.conf'], re.M))
        ours = dict(re.findall(r'(title\w+) = "?(?:rgba\((\w{6})ff\)|[^"\n]*)', out['hyprland.lua']))
        for key, own, header in (('bar', 'titleBar', 'headerbar_bg_color'), ('inactive', 'titleBarInactive', 'headerbar_backdrop_color'),
                                 ('text', 'titleText', 'headerbar_fg_color')):
            with self.subTest(key):
                self.assertEqual(qt[key], gtk[header])
                self.assertEqual('#' + ours[own], gtk[header])


class IconTests(unittest.TestCase):
    def test_the_icon_drawn_for_the_size_comes_first(self):
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder) / 'pack'
            for directory in ('16', '48', 'symbolic'):
                (base / directory).mkdir(parents=True)
                (base / directory / 'x.svg').touch()
            (base / 'index.theme').write_text('[Icon Theme]\nDirectories=48,symbolic,16\n[48]\nSize=48\n[16]\nSize=16\n'
                                              '[symbolic]\nSize=64\nMinSize=32\nMaxSize=512\nType=Scalable\n')
            for size, directory in ((16, '16'), (48, '48'), (100, 'symbolic'), (None, 'symbolic')):
                with self.subTest(size=size):
                    self.assertEqual(theme_assets.icon_samples('pack', [Path(folder)], ['x'], size), [str(base / directory / 'x.svg')])


class BuildTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        for name, value in (('FOLDER', self.folder), ('qt', mock.Mock(return_value=('6.12.1', '/headers', '/libexec')))):
            patcher = mock.patch.object(qt_title_bar, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def compiler(self, error=None):
        def run(folder, *_):
            if error:
                raise error
            (folder / 'title-bar.so').write_text('built')
            return folder / 'title-bar.so'
        return mock.patch.object(qt_title_bar, 'compile_to', side_effect=run)

    def test_once_per_version_of_qt(self):
        with self.compiler() as compiler:
            self.assertTrue(qt_title_bar.ensure())
            self.assertFalse(qt_title_bar.ensure())
            self.assertEqual(compiler.call_count, 1)
            # A new release of the same minor version is another build of the same file, a new minor another file.
            qt_title_bar.qt.return_value = ('6.12.2', '/headers', '/libexec')
            self.assertTrue(qt_title_bar.ensure())
            qt_title_bar.qt.return_value = ('6.13.0', '/headers', '/libexec')
            self.assertTrue(qt_title_bar.ensure())
        self.assertEqual([path.name for path in (self.folder / 'wayland-decoration-client').iterdir()], ['libdesktop-6.13.so'])

    def test_a_build_that_fails_leaves_none(self):
        # An application asked to draw a bar that does not load would have no bar.
        with self.compiler():
            qt_title_bar.ensure()
        qt_title_bar.qt.return_value = ('6.12.2', '/headers', '/libexec')
        with self.compiler(subprocess.CalledProcessError(1, 'g++')), self.assertRaises(subprocess.CalledProcessError):
            qt_title_bar.ensure()
        self.assertFalse(qt_title_bar.library('6.12.2').exists())

    def test_the_plugin_looks_for_the_name_that_is_built(self):
        source = (REPO / 'native/desktop-hypr/decoration.cpp').read_text(encoding='utf-8')
        self.assertIn('/wayland-decoration-client/libdesktop-6.{}.so', source)
        self.assertEqual(qt_title_bar.library('6.12.1').name, 'libdesktop-6.12.so')


if __name__ == '__main__':
    unittest.main()
