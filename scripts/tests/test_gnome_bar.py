#!/usr/bin/env python3
"""The GNOME bar extension's stylesheet (style.js) for each bar style, run with gjs."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[2]
EXTENSION = REPO / 'shell/.local/share/gnome-shell/extensions/desktop-bar@dotfiles'
THEME = {'surface': '#d9282828', 'stroke': '#28d4be98', 'text': '#d4be98', 'barShadeTop': '#55000000',
         'barShadeBottom': '#44000000', 'rounding': 16, 'gapsOut': 8}


def stylesheet(theme):
    script = (f'import {{stylesheet}} from "{(EXTENSION / "style.js").as_uri()}";\n'
              f'print(stylesheet({json.dumps(theme)}));\n')
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / 'run.js'
        path.write_text(script, encoding='utf-8')
        return subprocess.run(['gjs', '-m', str(path)], capture_output=True, text=True, check=True, timeout=20).stdout


class MetadataTests(unittest.TestCase):
    def test_the_uuid_matches_its_folder_and_the_theme(self):
        metadata = json.loads((EXTENSION / 'metadata.json').read_text(encoding='utf-8'))
        self.assertEqual(metadata['uuid'], EXTENSION.name)
        source = (REPO / 'shell/.local/libexec/desktop/theme_apps.py').read_text(encoding='utf-8')
        self.assertIn(f"BAR_EXTENSION = '{EXTENSION.name}'", source)


@unittest.skipUnless(shutil.which('gjs'), 'gjs not installed')
class StylesheetTests(unittest.TestCase):
    def test_shade_draws_the_bar_gradient(self):
        css = stylesheet(dict(THEME, barStyle='shade'))
        self.assertIn('background-gradient-start: rgba(0, 0, 0, 0.333)', css)
        self.assertIn('background-gradient-end: rgba(0, 0, 0, 0.267)', css)
        self.assertNotIn('#panelBox', css)

    def test_floating_keeps_the_margin_and_takes_the_theme(self):
        css = stylesheet(dict(THEME, barStyle='floating'))
        self.assertIn('#panelBox.desktop-bar { padding: 8px 8px 0 8px; }', css)
        self.assertIn('#panel.desktop-bar { background-color: rgba(40, 40, 40, 0.851); '
                      'border: 1px solid rgba(212, 190, 152, 0.157); border-radius: 14px; }', css)
        self.assertIn('#panel.desktop-bar .panel-button { color: rgba(212, 190, 152, 1); }', css)

    def test_pills_put_a_surface_behind_each_part(self):
        css = stylesheet(dict(THEME, barStyle='pills', rounding=8, gapsOut=0))
        self.assertIn('#panel.desktop-bar { background-color: transparent; }', css)
        self.assertIn('#panel.desktop-bar #panelLeft, #panel.desktop-bar #panelCenter, #panel.desktop-bar #panelRight', css)
        self.assertIn('border-radius: 7px', css)
        self.assertIn('padding: 0px 0px 0 0px', css)

    def test_transparent_has_no_background(self):
        css = stylesheet(dict(THEME, barStyle='transparent'))
        self.assertIn('#panel.desktop-bar { background-color: transparent; }', css)
        self.assertIn('text-shadow', css)

    def test_a_broken_theme_falls_back(self):
        css = stylesheet({'barStyle': 'neon', 'surface': 'red', 'rounding': 'x'})
        self.assertIn('background-gradient-start', css)
        css = stylesheet({'barStyle': 'floating', 'surface': 'red', 'rounding': 'x'})
        self.assertIn('background-color: rgba(25, 26, 29, 0.851)', css)
        self.assertIn('border-radius: 14px', css)


if __name__ == '__main__':
    unittest.main()
