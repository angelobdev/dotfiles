#!/usr/bin/env python3
"""Root for one operation from Settings: one pkexec for the broker, and every sudo of the operation runs in it.

The broker runs here as the test user, started by a stand-in pkexec that claims root for it: the protocol, the
streams, the statuses and the shutdown are the same, only the privileges differ.
"""
from importlib.machinery import SourceFileLoader
import importlib.util
import json
import os
from pathlib import Path
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(REPO / 'shell/.local/libexec/desktop'))
import privileged  # noqa: E402

BROKER = REPO / 'scripts/privileged/root-broker'
SHIM = REPO / 'shell/.local/libexec/desktop/root/sudo'


def load(name, path):
    loader = SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


shim = load('sudo_shim', SHIM)
broker = load('root_broker', BROKER)

# pkexec for the tests: the broker as this user, with PKEXEC_UID and the runtime directory a real pkexec would give.
FAKE_PKEXEC = '''#!/bin/sh
[ -n "$FAKE_PKEXEC_STATUS" ] && exit "$FAKE_PKEXEC_STATUS"
export PKEXEC_UID="$(id -u)"
exec python3 -I -c '
import os, sys
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
from pathlib import Path
loader = SourceFileLoader("root_broker", sys.argv[1])
broker = module_from_spec(spec_from_loader("root_broker", loader))
loader.exec_module(broker)
broker.os.geteuid = lambda: 0
broker.RUNTIME = Path(sys.argv[2])
if "FAKE_PEER_UID" in os.environ:
    broker.peer_uid = lambda connection: int(os.environ["FAKE_PEER_UID"])
sys.argv = ["root-broker", sys.argv[3]]
broker.main()
' "$BROKER_PATH" "$FAKE_RUNTIME" "$2"
'''


class ShimArguments(unittest.TestCase):
    def test_a_command_with_options(self):
        self.assertEqual(shim.command(['-n', 'dnf', 'upgrade', '-y']), ['dnf', 'upgrade', '-y'])
        self.assertEqual(shim.command(['--', 'rm', '-rf', '--', '/x']), ['rm', '-rf', '--', '/x'])
        self.assertEqual(shim.command(['-E', 'install', '-m', '0644', 'a', 'b']), ['install', '-m', '0644', 'a', 'b'])

    def test_timestamp_calls_do_nothing(self):
        for arguments in (['-v'], ['-n', '-v'], ['-k'], ['-K'], []):
            self.assertIsNone(shim.command(arguments), arguments)

    def test_another_user_is_refused(self):
        with self.assertRaises(SystemExit):
            shim.command(['-u', 'nobody', 'id'])


class Broker(unittest.TestCase):
    def test_it_needs_pkexec(self):
        with mock.patch.dict(os.environ, {}, clear=True), mock.patch.object(broker.os, 'geteuid', return_value=0):
            with self.assertRaises(SystemExit):
                broker.caller()
        with mock.patch.object(broker.os, 'geteuid', return_value=1000), self.assertRaises(SystemExit):
            broker.caller()

    def test_the_socket_directory_is_the_users_and_private(self):
        with tempfile.TemporaryDirectory() as folder:
            runtime = Path(folder)
            uid = os.getuid()
            (runtime / str(uid)).mkdir()
            private = runtime / str(uid) / 'desktop-root.x'
            private.mkdir(mode=0o700)
            with mock.patch.object(broker, 'RUNTIME', runtime):
                self.assertEqual(broker.checked_directory(private / 'socket', uid), private)
                private.chmod(0o755)
                with self.assertRaises(SystemExit):
                    broker.checked_directory(private / 'socket', uid)
                with self.assertRaises(SystemExit):
                    broker.checked_directory(runtime / 'elsewhere' / 'socket', uid)
                with self.assertRaises(SystemExit):
                    broker.checked_directory(private / 'socket', uid + 1)


class Request(unittest.TestCase):
    """One request over a socket pair: the shim's end sends, broker.receive reads."""

    def setUp(self):
        self.client, self.server = socket.socketpair()
        self.addCleanup(self.client.close)
        self.addCleanup(self.server.close)

    def receive(self, data):
        # In a thread: a request larger than the socket's buffer is sent only while the broker reads.
        thread = threading.Thread(target=shim.send, args=(self.client, data), daemon=True)
        thread.start()
        argv, cwd, env, fds = broker.receive(self.server)
        thread.join(5)
        self.assertEqual(len(fds), 3)
        for fd in fds:
            os.close(fd)
        return argv, cwd, env

    def refused(self, data, error):
        before = len(os.listdir('/proc/self/fd'))
        shim.send(self.client, data)
        with self.assertRaises(error):
            broker.receive(self.server)
        # The caller's three streams are closed again.
        self.assertEqual(len(os.listdir('/proc/self/fd')), before)

    def test_a_request_larger_than_one_read(self):
        argv = ['echo', *('x' * 1000 for _ in range(600))]
        self.assertEqual(self.receive(shim.request(argv))[0], argv)

    def test_an_older_shim_sends_no_newline_and_its_whole_environment(self):
        for secret in ('x', 'x' * 300000):
            request = {'argv': ['true'], 'cwd': '/', 'env': {'LANG': 'C', 'SECRET': secret}}
            self.assertEqual(self.receive(json.dumps(request).encode()), (['true'], '/', {'LANG': 'C'}))

    def test_the_shim_sends_what_one_call_left(self):
        send_fds = socket.send_fds
        with mock.patch.object(shim.socket, 'send_fds', lambda connection, buffers, fds: send_fds(connection, [buffers[0][:10]], fds)):
            self.assertEqual(self.receive(shim.request(['true']))[0], ['true'])

    def test_the_shim_sends_only_the_locale_and_the_terminal(self):
        with mock.patch.dict(os.environ, {'LC_TIME': 'C', 'TERM': 'dumb', 'SECRET': 'x'}, clear=True):
            self.assertEqual(json.loads(shim.request(['true']))['env'], {'LC_TIME': 'C', 'TERM': 'dumb'})

    def test_a_request_over_the_limit_is_refused(self):
        with mock.patch.object(broker, 'LIMIT', 1000):
            self.refused(shim.request(['x' * 5000]), ValueError)

    def test_a_request_that_never_ends_is_refused(self):
        with mock.patch.object(broker, 'TIMEOUT', 0.2):
            self.refused(b'{"argv": ["true"', TimeoutError)


class Operation(unittest.TestCase):
    """privileged.run with the stand-in pkexec: the operation's sudo calls go through the broker."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        runtime = self.root / 'run'
        (runtime / str(os.getuid())).mkdir(parents=True, mode=0o700)
        tools = self.root / 'bin'
        tools.mkdir()
        pkexec = tools / 'pkexec'
        pkexec.write_text(FAKE_PKEXEC)
        pkexec.chmod(0o755)
        environment = {'PATH': f'{tools}:{os.environ["PATH"]}', 'XDG_RUNTIME_DIR': str(runtime / str(os.getuid())),
                       'BROKER_PATH': str(BROKER), 'FAKE_RUNTIME': str(runtime)}
        for patcher in (mock.patch.dict(os.environ, environment), mock.patch.object(privileged, 'installed', return_value=True)):
            patcher.start()
            self.addCleanup(patcher.stop)
        self.runtime = runtime / str(os.getuid())

    def test_sudo_runs_in_the_broker_with_the_streams_and_the_status(self):
        script = 'sudo -v && printf "%s\\n" "$(echo in | sudo sh -c "cat; echo \\$SUDO_UID; echo err >&2; exit 0")"; sudo sh -c "exit 7"; echo "status $?"'
        result = self.run_installed(script)
        self.assertEqual(result.stdout.split('\n')[:3], ['in', str(os.getuid()), 'status 7'], result.stderr)
        self.assertIn('err', result.stderr)
        self.assertEqual(result.returncode, 0)
        # The broker is gone with its socket and directory.
        self.assertEqual(list(self.runtime.iterdir()), [])

    def test_the_operations_status_is_returned(self):
        self.assertEqual(self.run_installed('exit 3').returncode, 3)

    def test_the_environment_is_reset_for_root(self):
        # Escaped: the shell of the operation must not expand them before the command sees them.
        result = self.run_installed('SECRET=x sudo sh -c "echo \\${SECRET:-none} \\$HOME \\$PATH"')
        self.assertEqual(result.stdout.split(), ['none', '/root', broker.PATH])

    def test_large_requests(self):
        big = {f'BIG_{index}': 'x' * 100000 for index in range(3)}
        result = self.run_installed('sudo sh -c "echo \\$#" sh $(seq 1 40000)', **big)
        self.assertEqual((result.stdout, result.stderr), ('40000\n', ''))

    def test_a_request_over_the_limit_leaves_the_broker_running(self):
        result = self.run_installed('sudo echo ' + '"$BIG" ' * 12 + '; echo "status $?"; sudo echo after', BIG='x' * 100000)
        self.assertEqual(result.stdout, 'status 2\nafter\n', result.stderr)
        self.assertEqual(result.stderr, f'sudo (Settings): a request has at most {broker.LIMIT} bytes\n')

    def test_a_caller_that_dies_halfway_leaves_the_broker_running(self):
        half = ('import os, socket; c = socket.socket(socket.AF_UNIX); c.connect(os.environ["DESKTOP_ROOT_SOCKET"]); '
                'socket.send_fds(c, [b"{"], [0, 1, 2])')
        result = self.run_installed(f"python3 -c '{half}'; sudo echo after")
        self.assertEqual(result.stdout, 'after\n', result.stderr)

    def test_a_newline_that_comes_late_does_not_hide_the_caller_dying(self):
        # The request is whole without it, so the command is already running when it arrives.
        late = ('import json, os, socket, time; c = socket.socket(socket.AF_UNIX); '
                'c.connect(os.environ["DESKTOP_ROOT_SOCKET"]); '
                'socket.send_fds(c, [json.dumps({"argv": ["sleep", "8"]}).encode()], [0, 1, 2]); '
                'time.sleep(0.3); c.sendall(bytes([10])); time.sleep(0.3)')
        start = time.monotonic()
        result = self.run_installed(f"python3 -c '{late}'; sudo echo after")
        self.assertEqual(result.stdout, 'after\n', result.stderr)
        self.assertLess(time.monotonic() - start, 6)

    def test_a_dismissed_prompt_runs_nothing(self):
        marker = self.root / 'ran'
        result = self.run_installed(f'touch {marker}', FAKE_PKEXEC_STATUS='126')
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(marker.exists())
        self.assertEqual(list(self.runtime.iterdir()), [])

    def test_only_the_user_can_open_the_socket(self):
        result = self.run_installed('stat -c "%a %u" "$DESKTOP_ROOT_SOCKET"')
        self.assertEqual(result.stdout.split(), ['600', str(os.getuid())], result.stderr)

    def test_another_user_who_reaches_the_socket_runs_nothing(self):
        # Nobody can take another uid without root: the stand-in broker is told that the peer has one.
        marker = self.root / 'ran'
        result = self.run_installed(f'sudo touch {marker}; echo "status $?"', FAKE_PEER_UID=str(os.getuid() + 1))
        self.assertIn('status', result.stdout, result.stderr)
        self.assertNotIn('status 0', result.stdout)
        self.assertFalse(marker.exists())

    # A command of the operation that writes its pid and then stays; "started" once it runs.
    STAYS = ('sudo sh -c "echo \\$\\$ > {pid}.new; mv {pid}.new {pid}; exec sleep 20" & sudo=$!\n'
             'for i in $(seq 200); do [ -e {pid} ] && echo started && break; sleep 0.05; done\n')

    def test_a_command_stops_when_its_sudo_dies(self):
        pid = self.root / 'pid'
        # The operation goes on, so only the end of that sudo can stop the command.
        result = self.run_installed(self.STAYS.format(pid=pid) + f'kill -9 $sudo\n'
                                    f'for i in $(seq 60); do kill -0 $(cat {pid}) || {{ echo stopped; exit; }}; sleep 0.05; done')
        self.assertEqual(result.stdout.split(), ['started', 'stopped'], result.stderr)

    def test_a_command_stops_when_the_operation_ends(self):
        pid = self.root / 'pid'
        result = self.run_installed(self.STAYS.format(pid=pid))
        self.assertEqual(result.stdout.split(), ['started'], result.stderr)
        with self.assertRaises(ProcessLookupError):
            os.kill(int(pid.read_text()), 0)

    def run_installed(self, script, **extra):
        # privileged.installed() is patched only in this process: the child checks the real path, so a copy of
        # privileged.py with the broker check passing stands in for it.
        copy = self.root / 'lib'
        if not copy.exists():
            copy.mkdir()
            source = (REPO / 'shell/.local/libexec/desktop/privileged.py').read_text()
            source = source.replace("SHIM = Path(__file__).resolve().parent / 'root'", f"SHIM = Path({str(SHIM.parent)!r})")
            (copy / 'privileged.py').write_text(source.replace('def installed():', 'def installed():\n    return True\n\n\ndef _installed():'))
        environment = {**os.environ, 'PYTHONPATH': str(REPO / 'shell/.local/libexec/desktop'), **extra}
        return subprocess.run([sys.executable, str(copy / 'privileged.py'), 'run', 'sh', '-c', script], capture_output=True,
                              text=True, timeout=30, env=environment)


class Installed(unittest.TestCase):
    def test_only_a_root_owned_copy_is_run(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / 'root-broker'
            path.write_text('#!/bin/sh\n')
            path.chmod(0o755)
            with mock.patch.object(privileged, 'BROKER', path):
                # Owned by the test user, not root.
                self.assertEqual(privileged.installed(), os.getuid() == 0)
            with mock.patch.object(privileged, 'BROKER', Path(folder) / 'missing'):
                self.assertFalse(privileged.installed())

    def test_the_manifest_installs_the_repositorys_broker_as_root_executable(self):
        import tomllib
        manifest = tomllib.loads((REPO / 'scripts/install/manifest.toml').read_text())
        for distro in ('fedora', 'arch'):
            entry = next(item for item in manifest[distro]['core']['files'] if item['path'] == str(privileged.BROKER))
            self.assertEqual((entry['source'], entry['mode']), ('scripts/privileged/root-broker', '0755'))
        self.assertTrue(BROKER.stat().st_mode & stat.S_IXUSR and SHIM.stat().st_mode & stat.S_IXOTH)


if __name__ == '__main__':
    unittest.main()
