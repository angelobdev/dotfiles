#!/usr/bin/env python3
"""Signed releases, with real git repositories and throwaway keys: what a clone accepts before and after a release ships
the signers' keys, a change of keys, and what release.py publish pushes."""
import atexit
import importlib.util
import io
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
# Never the real state, git configuration, keys or agent: set before the modules read them.
SANDBOX = tempfile.TemporaryDirectory()
atexit.register(SANDBOX.cleanup)
HOME = Path(SANDBOX.name) / 'home'
HOME.mkdir()
for name in [name for name in os.environ if name.startswith('GIT_')] + ['SSH_AUTH_SOCK']:
    os.environ.pop(name, None)
os.environ.update({'HOME': str(HOME), 'XDG_CONFIG_HOME': str(HOME / '.config'), 'XDG_STATE_HOME': str(HOME / '.local/state'),
                   'GIT_CONFIG_GLOBAL': str(HOME / 'gitconfig'), 'GIT_CONFIG_NOSYSTEM': '1'})
(HOME / 'gitconfig').write_text('[user]\nname = Test\nemail = test@example.com\n[init]\ndefaultBranch = develop\n[merge]\nstat = false\n')
sys.path.insert(0, str(REPO / 'shell/.local/libexec/desktop'))
sys.path.insert(0, str(REPO / 'scripts'))
import channel  # noqa: E402
import release  # noqa: E402
import updates  # noqa: E402

spec = importlib.util.spec_from_file_location('install_tui', REPO / 'scripts/install-tui.py')
tui = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tui)

TOOLS = shutil.which('git') and shutil.which('ssh-keygen')


def key(name):
    # The private key's path, made on first use.
    path = HOME / name
    if not path.exists():
        subprocess.run(['ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-C', name, '-f', str(path)], check=True)
    return path


def signers(*names):
    return ''.join(f'{name}@example.com {" ".join((key(name).with_suffix(".pub")).read_text().split()[:2])}\n' for name in names)


def run(folder, *arguments):
    return subprocess.run(['git', '-C', str(folder), *arguments], check=True, capture_output=True, text=True).stdout.strip()


@unittest.skipUnless(TOOLS, 'needs git and ssh-keygen')
class SigningTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.remote, self.work, self.clone = (self.root / name for name in ('remote.git', 'work', 'clone'))
        subprocess.run(['git', 'init', '-q', '--bare', str(self.remote)], check=True)
        subprocess.run(['git', 'init', '-q', str(self.work)], check=True)
        run(self.work, 'remote', 'add', 'origin', str(self.remote))
        (self.work / 'scripts').mkdir()
        (self.work / 'scripts/install-desktop.py').write_text('')
        shutil.rmtree(HOME / '.local', ignore_errors=True)
        for patcher in (mock.patch.object(updates, 'REPO', self.clone), mock.patch.object(tui, 'REPO', self.clone),
                        mock.patch.object(release, 'REPO', self.work), mock.patch.object(updates, 'tr', side_effect=lambda key, args=(): f'{key} {args}'),
                        mock.patch('builtins.print')):
            patcher.start()
            self.addCleanup(patcher.stop)

    def commit(self, version, ships=None):
        """A commit with the changelog of the version and, with ships, the signers' file ('' takes it away)."""
        (self.work / 'CHANGELOG.md').write_text(f'# Changelog\n\n## {version} - 2027-01-01\n\nNotes of {version}.\n')
        path = self.work / channel.SIGNERS
        if ships:
            path.write_text(ships)
        elif ships == '':
            path.unlink()
        run(self.work, 'add', '-A')
        run(self.work, 'commit', '-q', '-m', version)

    def release(self, version, key_name=None, ships=None):
        self.commit(version, ships)
        sign = ['-c', 'gpg.format=ssh', '-c', f'user.signingkey={key(key_name)}', 'tag', '-s'] if key_name else ['tag', '-a']
        run(self.work, *sign, version, '-m', version)
        self.push(version)

    def push(self, *tags):
        run(self.work, 'push', '-q', '--force', 'origin', *(f'refs/tags/{name}' for name in tags), 'HEAD:refs/heads/stable')

    def install(self):
        subprocess.run(['git', 'clone', '-q', '--branch', 'stable', str(self.remote), str(self.clone)], check=True)
        self.check()

    def check(self):
        state, error = updates.repository_updates()
        self.assertIsNone(error)
        return state

    def update(self):
        """The check, the offer and the update; the version installed after it."""
        state, source = self.check(), tui.repository_source()
        self.assertEqual(source.selectable, state['behind'] > 0 and not state['refused'])
        if source.selectable:
            tui.update_repository()
        else:
            with self.assertRaises(SystemExit):
                tui.update_repository()
        return self.version()

    def version(self):
        return (self.clone / 'CHANGELOG.md').read_text().split()[3]

    def test_without_a_key_updates_are_as_before(self):
        self.release('v1.0.0')
        self.install()
        self.release('v1.1.0')
        self.assertEqual(self.update(), 'v1.1.0')
        self.assertFalse(channel.TRUST.exists())

    def test_the_first_keys_come_with_a_release_and_then_only_they_sign(self):
        self.release('v1.0.0')
        self.install()
        self.release('v1.1.0', 'one', signers('one'))
        self.assertEqual(self.update(), 'v1.1.0')
        # Saved by the check that follows every update.
        self.check()
        self.assertEqual(channel.read_trust()['signers'], signers('one'))
        self.release('v1.2.0', 'one')
        self.assertEqual(self.update(), 'v1.2.0')
        self.assertEqual(run(self.clone, 'rev-parse', '--abbrev-ref', 'HEAD@{upstream}'), 'origin/stable')

    def signed_install(self):
        self.release('v1.0.0', 'one', signers('one'))
        self.install()

    def test_an_unsigned_release_is_refused_and_does_not_describe_itself(self):
        self.signed_install()
        self.release('v1.1.0')
        state = self.check()
        self.assertEqual((state['refused'], state['latest'], state['notes'], state['commits']), ('unsigned', 'v1.1.0', [], []))
        self.assertIn('not signed by a key this computer trusts', tui.repository_source().summary)
        self.assertEqual(self.update(), 'v1.0.0')

    def test_a_push_cannot_take_the_check_away(self):
        self.signed_install()
        # Its own keys, no keys, and a branch with no tag at all.
        self.release('v1.1.0', 'other', signers('other'))
        self.assertEqual(self.update(), 'v1.0.0')
        self.release('v1.2.0', 'other', '')
        self.assertEqual(self.update(), 'v1.0.0')
        self.commit('v1.3.0')
        self.push()
        self.assertEqual(self.update(), 'v1.0.0')
        self.assertEqual(channel.read_trust()['signers'], signers('one'))

    def test_the_branch_must_be_at_the_signed_tag(self):
        self.signed_install()
        self.release('v1.1.0', 'one')
        self.commit('v1.1.1')
        self.push()
        self.assertEqual(self.update(), 'v1.0.0')
        # Nor a signed tag under another name.
        run(self.work, 'update-ref', 'refs/tags/v1.2.0', run(self.work, 'rev-parse', 'refs/tags/v1.1.0'))
        self.assertEqual(channel.signed_commit(release.git, 'v1.2.0', signers('one')), '')

    def test_a_pgp_signature_is_never_enough(self):
        self.signed_install()
        # A gpg that accepts everything, as a key of the user's own keyring would be.
        gpg = self.root / 'gpg'
        gpg.write_text('#!/bin/sh\ncat > /dev/null\nprintf "[GNUPG:] %s\\n" NEWSIG "GOODSIG 0123456789ABCDEF Test" "TRUST_ULTIMATE 0 pgp"\n')
        gpg.chmod(0o755)
        for name in ('gpg.program', 'gpg.openpgp.program'):
            run(self.clone, 'config', name, str(gpg))
        self.commit('v1.1.0')
        body = f'object {run(self.work, "rev-parse", "HEAD")}\ntype commit\ntag v1.1.0\ntagger T <t@example.com> 1800000000 +0000\n\nv1.1.0\n' \
               '-----BEGIN PGP SIGNATURE-----\n\nAAAA\n-----END PGP SIGNATURE-----\n'
        made = subprocess.run(['git', '-C', str(self.work), 'hash-object', '-t', 'tag', '-w', '--stdin'], input=body, check=True, capture_output=True, text=True)
        run(self.work, 'update-ref', 'refs/tags/v1.1.0', made.stdout.strip())
        self.push('v1.1.0')
        self.assertEqual(self.update(), 'v1.0.0')

    def test_a_change_of_keys_is_followed_over_skipped_releases(self):
        self.signed_install()
        self.release('v1.1.0', 'one', signers('one', 'two'))
        self.release('v1.2.0', 'two', signers('two'))
        self.release('v1.3.0', 'two')
        self.assertEqual(self.update(), 'v1.3.0')
        self.check()
        self.assertEqual(channel.read_trust()['signers'], signers('two'))
        # The key taken out no longer signs, and a clone gone back by hand still finds its way.
        run(self.clone, 'reset', '-q', '--hard', 'v1.0.0')
        self.assertEqual(self.update(), 'v1.3.0')
        self.release('v1.4.0', 'one', signers('one'))
        self.assertEqual(self.update(), 'v1.3.0')

    def test_a_release_that_loses_the_file_keeps_the_keys(self):
        self.signed_install()
        self.release('v1.1.0', 'one', '')
        self.assertEqual(self.update(), 'v1.1.0')
        self.release('v1.2.0')
        self.assertEqual(self.update(), 'v1.1.0')
        # Nor does a damaged file of trusted keys: it is an error, not a missing check.
        channel.TRUST.write_text('{')
        self.assertIsNone(updates.repository_updates()[0])

    def test_what_arrives_after_the_offer_is_checked_again(self):
        self.signed_install()
        self.release('v1.1.0', 'one')
        self.assertTrue(tui.repository_source().selectable)
        self.release('v1.2.0')
        run(self.clone, 'fetch', '-q', 'origin')
        with self.assertRaises(SystemExit):
            tui.update_repository()
        self.assertEqual(self.version(), 'v1.0.0')

    def test_a_clone_on_main_moves_to_stable_at_the_checked_commit(self):
        self.release('v1.0.0', 'one', signers('one'))
        run(self.work, 'push', '-q', 'origin', 'HEAD:refs/heads/main')
        subprocess.run(['git', 'clone', '-q', '--branch', 'main', str(self.remote), str(self.clone)], check=True)
        self.release('v1.1.0', 'one')
        self.assertEqual(self.update(), 'v1.1.0')
        self.assertEqual(run(self.clone, 'rev-parse', '--abbrev-ref', 'HEAD', 'HEAD@{upstream}').split(), ['stable', 'origin/stable'])

    def test_a_maintainer_follows_their_branch_unchecked(self):
        self.signed_install()
        run(self.clone, 'config', 'desktop.maintainer', 'true')
        self.commit('v1.1.0')
        self.push()
        self.assertEqual(self.update(), 'v1.1.0')

    def test_without_ssh_keygen_nothing_is_installed(self):
        self.signed_install()
        self.release('v1.1.0', 'one')
        with mock.patch('shutil.which', return_value=None):
            self.assertEqual(self.check()['refused'], 'verifier')
            self.assertFalse(tui.repository_source().selectable)

    def publish(self, version, key_name=None, unsigned=False):
        run(self.work, 'push', '-q', 'origin', 'HEAD:refs/heads/develop')
        if key_name:
            run(self.work, 'config', 'user.signingkey', str(key(key_name)))
        with mock.patch.object(release, 'ci_state', return_value='success'), mock.patch('builtins.input', return_value='y'), \
                mock.patch.object(release.shutil, 'which', return_value=None), mock.patch.object(channel, 'record_seen'):
            return release.publish(version, False, unsigned)

    def remote_tags(self):
        return run(self.remote, 'tag').split()

    def test_publish_signs_once_a_key_is_shipped(self):
        self.commit('v1.0.0')
        with self.assertRaisesRegex(SystemExit, 'releasing.md'):
            self.publish('v1.0.0')
        self.assertEqual(self.publish('v1.0.0', unsigned=True), 0)
        self.install()
        self.commit('v1.1.0', signers('one'))
        with self.assertRaisesRegex(SystemExit, 'user.signingkey'):
            self.publish('v1.1.0')
        with self.assertRaisesRegex(SystemExit, 'refuses one without a signature'):
            self.publish('v1.1.0', unsigned=True)
        # A key that is not the one shipped: the tag is taken back and nothing is pushed.
        with self.assertRaisesRegex(SystemExit, 'nothing was pushed'):
            self.publish('v1.1.0', 'other')
        self.assertEqual((self.remote_tags(), run(self.work, 'tag').split()), (['v1.0.0'], ['v1.0.0']))
        self.assertEqual(self.publish('v1.1.0', 'one'), 0)
        self.assertEqual(self.update(), 'v1.1.0')
        # The next one must be signed by a key the last one shipped, whatever it ships itself.
        self.commit('v1.2.0', signers('two'))
        with self.assertRaises(SystemExit):
            self.publish('v1.2.0', 'two')
        self.assertEqual(self.publish('v1.2.0', 'one'), 0)
        self.assertEqual(self.update(), 'v1.2.0')
        self.commit('v1.3.0', '')
        with self.assertRaisesRegex(SystemExit, 'names no key any more'):
            self.publish('v1.3.0', 'two')


if __name__ == '__main__':
    unittest.main()
