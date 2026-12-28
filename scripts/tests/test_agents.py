#!/usr/bin/env python3
"""agents.py: the shipped descriptors, the user's own winning by id, the primary agent and its command."""
import contextlib
import io
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / 'shell/.local/libexec/desktop'))
import agents  # noqa: E402

SHIPPED = REPO / 'shell/.local/share/desktop/agents'


class AgentsTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.own = self.root / 'own'
        self.own.mkdir()
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        self.shell_json = self.root / 'shell.json'
        # The catalogs of this tree (they are not stowed in CI), in English; no binary of the machine counts.
        for patcher in (
            mock.patch.object(agents, 'SHIPPED', SHIPPED),
            mock.patch.object(agents, 'OWN', self.own),
            mock.patch.object(agents, 'SHELL_JSON', self.shell_json),
            mock.patch.object(agents, 'LOCAL_BIN', self.bin),
            mock.patch.dict('os.environ', {'PATH': str(self.bin), 'XDG_CONFIG_HOME': str(REPO / 'quickshell/.config'),
                                           'LANG': 'en_US.UTF-8', 'LC_ALL': '', 'LC_MESSAGES': '', 'LANGUAGE': ''}),
            mock.patch('i18n.language', return_value='en_US'),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)
        os.environ.pop('DESKTOP_AI_AGENT', None)

    def install(self, binary, script=''):
        program = self.bin / binary
        program.write_text('#!/bin/sh\n' + script, encoding='utf-8')
        program.chmod(program.stat().st_mode | stat.S_IXUSR)
        return str(program)

    def run_command(self, *arguments):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            agents.main(list(arguments))
        return out.getvalue().strip()

    def test_every_shipped_descriptor_is_valid(self):
        files = sorted(SHIPPED.glob('*.json'))
        self.assertEqual([path.stem for path in files], ['antigravity', 'claude', 'codex'])
        for path in files:
            with self.subTest(path.name):
                entry = json.loads(path.read_text(encoding='utf-8'))
                self.assertIsNotNone(agents.valid(entry))
                self.assertTrue(agents.ID.match(path.stem))
                self.assertTrue(entry['install'])

    def test_shipped_order_and_claude_hooks(self):
        listed = agents.agents()
        self.assertEqual([agent['id'] for agent in listed], ['claude', 'codex', 'antigravity'])
        self.assertEqual([agent['hooks'] for agent in listed], ['claude', '', ''])

    def test_invalid_descriptors_are_left_out(self):
        for name, entry in {
            'nobinary': {'name': 'A', 'command': ['a']},
            'badbinary': {'name': 'A', 'binary': 'a/b', 'command': ['a']},
            'nocommand': {'name': 'A', 'binary': 'a', 'command': []},
            'noimage': {'name': 'A', 'binary': 'a', 'command': ['a'], 'image': 'path'},
            'badneeds': {'name': 'A', 'binary': 'a', 'command': ['a'], 'needs': ['rm -rf']},
            'Bad_Id': {'name': 'A', 'binary': 'a', 'command': ['a']},
        }.items():
            (self.own / f'{name}.json').write_text(json.dumps(entry), encoding='utf-8')
        (self.own / 'broken.json').write_text('{', encoding='utf-8')
        self.assertEqual([agent['id'] for agent in agents.agents()], ['claude', 'codex', 'antigravity'])

    def test_own_descriptor_wins_and_adds(self):
        (self.own / 'codex.json').write_text(json.dumps({'name': 'My Codex', 'binary': 'codex', 'command': ['codex', '--full-auto'],
                                                         'order': 0}), encoding='utf-8')
        (self.own / 'aider.json').write_text(json.dumps({'name': 'Aider', 'binary': 'aider', 'command': ['aider']}),
                                             encoding='utf-8')
        listed = agents.agents()
        self.assertEqual([agent['id'] for agent in listed], ['codex', 'claude', 'antigravity', 'aider'])
        self.assertEqual(listed[0]['name'], 'My Codex')
        self.assertEqual(listed[0]['install'], '')

    def test_primary_follows_order_choice_and_override(self):
        self.assertIsNone(agents.primary())
        self.install('agy')
        self.install('codex')
        self.assertEqual(agents.primary()['id'], 'codex')
        self.shell_json.write_text(json.dumps({'aiPrimary': 'antigravity'}), encoding='utf-8')
        self.assertEqual(agents.primary()['id'], 'antigravity')
        # A choice that is not installed falls back to the order.
        self.shell_json.write_text(json.dumps({'aiPrimary': 'claude'}), encoding='utf-8')
        self.assertEqual(agents.primary()['id'], 'codex')
        with mock.patch.dict('os.environ', DESKTOP_AI_AGENT='agy'):
            self.assertEqual(agents.primary()['id'], 'antigravity')

    def test_list_reports_paths_and_missing_needs(self):
        path = self.install('claude')
        data = json.loads(self.run_command('list'))
        rows = {agent['id']: agent for agent in data['agents']}
        self.assertEqual(rows['claude']['path'], path)
        self.assertEqual(rows['codex']['path'], '')
        self.assertEqual(rows['codex']['missing'], ['npm'])
        self.assertEqual(data['primary'], 'claude')
        self.assertEqual((data['chosen'], data['override']), ('', ''))

    def test_argv_resolves_the_program(self):
        path = self.install('codex')
        self.assertEqual(json.loads(self.run_command('argv', 'codex')), [path])
        with self.assertRaisesRegex(ValueError, 'Claude Code is not installed'):
            self.run_command('argv', 'claude')
        with self.assertRaisesRegex(ValueError, 'No coding agent is called nope'):
            self.run_command('argv', 'nope')

    def test_image_text_per_agent(self):
        self.assertEqual(self.run_command('image', 'claude', '/tmp/a.png'), '/tmp/a.png')
        self.assertEqual(self.run_command('image', 'antigravity', '/tmp/a.png'), '@/tmp/a.png')

    def test_install_refuses_missing_needs(self):
        with self.assertRaisesRegex(ValueError, 'Codex needs npm to install'):
            self.run_command('install', 'codex')

    def test_install_gives_the_command_for_a_background_job(self):
        # No terminal: Settings runs it with jobs.py and shows its output.
        self.install('curl')
        value = json.loads(self.run_command('install', 'claude'))
        self.assertEqual(value['name'], 'Claude Code')
        self.assertEqual(value['argv'][0], 'env')
        self.assertTrue(value['argv'][1].startswith('PATH=' + str(self.bin)))
        self.assertIn('https://claude.ai/install.sh', ' '.join(value['argv']))

    def run_install(self, agent):
        # As jobs.py runs it. The PATH holds the stand-ins and nothing else: no real curl or npm can answer.
        for tool in ('env', 'bash', 'sh'):
            if not (self.bin / tool).exists():
                (self.bin / tool).symlink_to(shutil.which(tool, path=os.defpath))
        argv = json.loads(self.run_command('install', agent))['argv']
        self.assertEqual(argv[:2], ['env', f'PATH={self.bin}'])
        result = subprocess.run([str(self.bin / 'env'), *argv[1:]], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, cwd=self.root,
                                env={'PATH': str(self.bin), 'HOME': str(self.root)})
        return result.returncode, result.stdout

    def declare(self, install):
        (self.own / 'mine.json').write_text(json.dumps({'name': 'Mine', 'binary': 'mine', 'command': ['mine'],
                                                        'install': install}), encoding='utf-8')

    # What an installer does here: a program that runs, in the folder of the agents.
    CREATE = 'printf "#!/bin/sh\\n" > "{0}" && /usr/bin/chmod +x "{0}"\n'

    def test_shipped_downloads_that_work_fail_or_stop_half_way(self):
        for agent, binary in (('claude', 'claude'), ('antigravity', 'agy')):
            with self.subTest(agent):
                program, half = self.bin / binary, self.root / 'half'
                self.install('curl', 'echo "curl: (22) error 404" >&2\nexit 22\n')
                status, output = self.run_install(agent)
                self.assertEqual((status, program.exists()), (22, False))
                self.assertIn('error 404', output)
                # The connection drops after the first lines: none of them runs.
                self.install('curl', f"echo ': > {half}'\nexit 18\n")
                self.assertEqual(self.run_install(agent)[0], 18)
                self.assertFalse(half.exists())
                self.install('curl', f"/usr/bin/cat <<'END'\n{self.CREATE.format(program)}END\n")
                self.assertEqual(self.run_install(agent), (0, ''))
                self.assertTrue(agents.where(binary))

    def test_npm_that_fails_or_installs_nothing(self):
        self.install('npm', 'echo "npm error 404"\nexit 1\n')
        self.assertEqual(self.run_install('codex'), (1, 'npm error 404\n'))
        self.install('npm')
        status, output = self.run_install('codex')
        self.assertEqual(status, 1)
        self.assertIn('the program codex is not in', output)
        self.install('npm', self.CREATE.format(self.bin / 'codex'))
        self.assertEqual(self.run_install('codex'), (0, ''))

    def test_own_install_commands(self):
        create = self.CREATE.format(self.bin / 'mine').strip()
        self.install('curl', 'exit 22\n')
        self.install('forever', 'while echo y; do :; done 2>/dev/null\nkill -PIPE $$\n')
        for install, expected in (
            ('curl https://example.invalid/install.sh | bash', 22),
            ('true', 1),
            (': > "$HOME/bin/mine"', 1),  # There, but it does not run.
            ('exit 7', 7),
            (f'{create}; curl https://example.invalid/more | bash', 22),
            (create, 0),
            (f'{create}; exit 0', 0),
            (f'cd / && {create} # a comment', 0),
            # The writer is stopped by SIGPIPE: the install went well.
            (f'forever | {{ read -r answer; {create}; }}', 0),
        ):
            with self.subTest(install):
                (self.bin / 'mine').unlink(missing_ok=True)
                self.declare(install)
                self.assertEqual(self.run_install('mine')[0], expected)


if __name__ == '__main__':
    unittest.main()
