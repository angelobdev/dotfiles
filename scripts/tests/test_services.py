#!/usr/bin/env python3
"""The services of the shell run for real, offscreen: services/run_*.qml in a copy of the shell where stand-ins take the
place of Quickshell, Config and what else reaches the session. No program runs and no file of the user is touched.
And every function called on a .js library from QML exists: qmllint does not look, and the shell finds out at run time."""
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
STAND_INS = HERE / 'services'
DESKTOP = Path(os.environ.get('DESKTOP_QML') or HERE.parents[1] / 'quickshell/.config/quickshell/desktop')
RUNNER = next((path for path in map(Path, ('/usr/lib64/qt6/bin/qmltestrunner', '/usr/lib/qt6/bin/qmltestrunner')) if path.exists()), None)
# Those with tests. The others they name are stand-ins in services/desktop/services.
SERVICES = ('Agent', 'Battery', 'Brightness', 'Calendar', 'Capture', 'Dock', 'EdgeSwipes', 'GlobalMenu', 'HyprSettings', 'Idle', 'Keyboard', 'LauncherSearch',
            'Notices', 'Osd', 'Overview', 'Privacy', 'Radio', 'Tablet', 'Updates', 'Weather')
IMPORT = re.compile(r'^\s*(?:import\s+|\.import\s+)"([^"]+\.js)"\s+as\s+(\w+)', re.MULTILINE)
COMMENT = re.compile(r'^\s*//.*$', re.MULTILINE)


def is_singleton(path):
    return path.read_text(encoding='utf-8').startswith('pragma Singleton')


def write_qmldir(folder):
    names = [path.stem for path in sorted(folder.glob('*.qml')) if is_singleton(path)]
    (folder / 'qmldir').write_text(''.join(f'singleton {name} 1.0 {name}.qml\n' for name in names))


def shell_copy(target):
    shutil.copytree(DESKTOP, target, ignore=lambda folder, names: [
        name for name in names if not (Path(folder) / name).is_dir() and not name.endswith('.js')])
    for path in (DESKTOP / 'services').glob('*.qml'):
        if path.stem in SERVICES or not is_singleton(path):
            shutil.copy(path, target / 'services')
    shutil.copytree(STAND_INS / 'desktop', target, dirs_exist_ok=True)
    # Not tst_ in the repository: check.sh runs those as they are, without the stand-ins.
    (target / 'tests').mkdir()
    for path in STAND_INS.glob('run_*.qml'):
        shutil.copy(path, target / 'tests' / path.name.replace('run_', 'tst_'))
    write_qmldir(target)
    write_qmldir(target / 'services')


class ServiceTests(unittest.TestCase):
    @unittest.skipUnless(RUNNER, 'qmltestrunner is not installed')
    def test_the_services_with_stand_ins(self):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / 'desktop'
            shell_copy(target)
            environment = {**os.environ, 'LC_ALL': 'C', 'TZ': 'Europe/Rome', 'QT_QPA_PLATFORM': 'offscreen', 'HOME': folder,
                           'QML_DISABLE_DISK_CACHE': '1', 'QT_FORCE_STDERR_LOGGING': '1'}
            result = subprocess.run((str(RUNNER), '-import', str(STAND_INS), '-input', str(target / 'tests')), env=environment,
                                    text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120)
        output = result.stdout
        self.assertEqual(result.returncode, 0, output)
        # An exception in a handler of a service, or a binding loop, is only a warning to Qt.
        broken = [line for line in output.splitlines() if re.search(r'(Type|Reference|Range)Error|is not a (function|type)|Cannot assign|[Bb]inding loop', line)]
        self.assertEqual(broken, [], output)
        print(next((line for line in output.splitlines() if line.startswith('Totals')), ''))


class LibraryTests(unittest.TestCase):
    def test_every_function_called_on_a_library_exists(self):
        missing, calls = [], 0
        for path in sorted(DESKTOP.rglob('*.qml')):
            text = COMMENT.sub('', path.read_text(encoding='utf-8'))
            code = IMPORT.sub('', text)
            for library, name in IMPORT.findall(text):
                source = (path.parent / library).read_text(encoding='utf-8')
                known = set(re.findall(r'^(?:function|var|const|let)\s+(\w+)', source, re.MULTILINE))
                used = set(re.findall(rf'(?<![\w.]){name}\.(\w+)', code))
                calls += len(used)
                missing += [f'{path.relative_to(DESKTOP)}: {name}.{member}' for member in sorted(used - known)]
        self.assertEqual(missing, [])
        self.assertGreater(calls, 50)


if __name__ == '__main__':
    unittest.main()
