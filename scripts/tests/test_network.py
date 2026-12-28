#!/usr/bin/env python3
"""network.py: the extras poll lists the saved connections once and asks for every Wi-Fi mode in one call, and what each change tells nmcli."""
import io
import json
from pathlib import Path
import re
import subprocess
import sys
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(REPO / 'shell/.local/libexec/desktop'))
import network  # noqa: E402

LISTING = ('Home:u-home:802-11-wireless:yes\n'
           'Work VPN:u-vpn:vpn:no\n'
           'Hotspot:u-ap:802-11-wireless:no\n'
           'lo:u-lo:loopback:yes\n')
# nmcli -g connection.uuid,802-11-wireless.mode with several connections: uuid, mode, then a blank line.
MODES = 'u-home\ninfrastructure\n\nu-ap\nap\n'


class ExtrasTests(unittest.TestCase):
    def nmcli(self, *args, secrets=False):
        self.calls.append(args)
        if args[:3] == ('-f', 'NAME,UUID,TYPE,ACTIVE', 'connection'):
            return LISTING
        if args[:2] == ('-g', 'connection.uuid,802-11-wireless.mode'):
            return MODES
        if args[:2] == ('-g', 'connection.type,GENERAL.DEVICES'):
            return '802-11-wireless\n\n'
        if args[:2] == ('-g', '802-11-wireless.ssid'):
            return 'My hotspot\n'
        raise AssertionError(args)

    def setUp(self):
        self.calls = []
        patcher = mock.patch.object(network, 'nmcli', side_effect=self.nmcli)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_one_listing_and_one_mode_query_whatever_the_profiles(self):
        listed = network.connections()
        self.assertEqual(network.vpns(listed), [{'name': 'Work VPN', 'uuid': 'u-vpn', 'type': 'vpn', 'active': False}])
        self.assertEqual(network.hotspot_profile(listed), 'u-ap')
        self.assertEqual(len(self.calls), 2)
        self.assertEqual(self.calls[1][4:], ('u-home', 'u-ap'))

    def test_no_wifi_profile_needs_no_mode_query(self):
        self.assertEqual(network.hotspot_profile([('lo', 'u-lo', 'loopback', 'yes')]), '')
        self.assertEqual(self.calls, [])



class TailscaleFailureTests(unittest.TestCase):
    def extras(self, **run):
        output = mock.Mock()
        with mock.patch.object(network.shutil, 'which', return_value='/usr/bin/tailscale'), \
                mock.patch.object(network.subprocess, 'run', **run), mock.patch.object(network, 'connections', return_value=[]), \
                mock.patch.object(network, 'vpns', return_value=['a VPN']), mock.patch.object(network, 'hotspot', return_value={'active': True}), \
                mock.patch.object(network, 'speed_test_tool', return_value=''), \
                mock.patch.object(network.sys, 'argv', ['network.py', 'extras']), mock.patch('builtins.print', output):
            self.assertEqual(network.main(), 0)
        return json.loads(output.call_args.args[0])

    def test_whatever_tailscale_does_the_rest_of_the_snapshot_stays(self):
        failures = [{'side_effect': subprocess.TimeoutExpired('tailscale', 5)}, {'side_effect': FileNotFoundError(2, 'gone')},
                    {'side_effect': PermissionError(13, 'denied')}]
        failures += [{'return_value': mock.Mock(stdout=text, returncode=1)} for text in ('', 'not running', '[]', 'null', '"x"')]
        for run in failures:
            with self.subTest(run=run):
                self.assertEqual(self.extras(**run), {'vpn': ['a VPN'], 'hotspot': {'active': True}, 'speedTest': '',
                                                      'tailscale': {'installed': True, 'state': 'Unavailable'}})

    def test_an_answer_is_read(self):
        status = {'BackendState': 'Running', 'Self': {'TailscaleIPs': ['fd7a::1', '100.64.0.1']}, 'Peer': {'k': {'Online': True}}}
        found = self.extras(return_value=mock.Mock(stdout=json.dumps(status), returncode=0))['tailscale']
        self.assertEqual((found['state'], found['address'], found['peers'], found['online']), ('Running', '100.64.0.1', 1, 1))


class TimeoutTests(unittest.TestCase):
    def test_a_command_that_takes_too_long_gives_a_translated_error(self):
        with mock.patch.object(network.subprocess, 'run', side_effect=network.subprocess.TimeoutExpired('nmcli', 15)), \
                mock.patch.object(network, 'tr', side_effect=lambda key, values=(): f'{key} {values}'):
            with self.assertRaises(ValueError) as caught:
                network.nmcli('device', 'status')
        self.assertEqual(str(caught.exception), 'network.errors.noAnswer (15,)')

    def test_activations_wait_as_long_as_nmcli_does(self):
        with mock.patch.object(network.subprocess, 'run', return_value=mock.Mock(returncode=0, stdout='', stderr='')) as run, \
                mock.patch.object(network.sys, 'argv', ['network.py', 'vpn-up', 'u-vpn']), \
                mock.patch.object(network, 'vpns', return_value=[]), mock.patch('builtins.print'):
            network.main()
        self.assertEqual(run.call_args.args[0][-3:], ['connection', 'up', 'u-vpn'])
        self.assertEqual(run.call_args.kwargs['timeout'], network.ACTIVATION_TIMEOUT)
        self.assertGreater(network.ACTIVATION_TIMEOUT, 90)


class SpeedTests(unittest.TestCase):
    def test_each_tool_in_mbit_per_second(self):
        import json
        ookla = json.dumps({'download': {'bandwidth': 12_500_000}, 'upload': {'bandwidth': 2_500_000}, 'ping': {'latency': 11.6}, 'server': {'name': 'Milano'}})
        self.assertEqual(network.speed_result('speedtest', ookla), {'down': 100.0, 'up': 20.0, 'ping': 12, 'server': 'Milano'})
        libre = json.dumps([{'download': 93.37, 'upload': 18.04, 'ping': 9.2, 'server': {'name': 'Roma'}}])
        self.assertEqual(network.speed_result('librespeed-cli', libre), {'down': 93.4, 'up': 18.0, 'ping': 9, 'server': 'Roma'})
        cli = json.dumps({'download': 50_000_000, 'upload': 10_000_000, 'ping': 20.4, 'server': {'sponsor': 'ISP'}})
        self.assertEqual(network.speed_result('speedtest-cli', cli), {'down': 50.0, 'up': 10.0, 'ping': 20, 'server': 'ISP'})

    def test_no_tool_no_test(self):
        with mock.patch.object(network.shutil, 'which', return_value=None):
            self.assertEqual(network.speed_test_tool(), '')
            with self.assertRaises(ValueError):
                network.speed_test()


class RescanTests(unittest.TestCase):
    def test_a_rescan_waits_for_the_scan_of_that_interface(self):
        with mock.patch.object(network, 'nmcli', return_value='') as nmcli:
            network.rescan('wlan0')
        args = nmcli.call_args.args
        self.assertEqual(args[args.index('ifname') + 1], 'wlan0')
        self.assertEqual(args[args.index('--rescan') + 1], 'yes')
        self.assertGreater(nmcli.call_args.kwargs['timeout'], 15)


class BandTests(unittest.TestCase):
    def test_a_band_is_set_and_reconnects(self):
        calls = []
        with mock.patch.object(network, 'connection', return_value=(network.WIFI, 'Home', 'wlan0')), \
                mock.patch.object(network, 'nmcli', side_effect=lambda *args, **kwargs: calls.append(args) or ''):
            network.set_band('u1', '5')
        self.assertEqual(calls[0], ('connection', 'modify', 'u1', '802-11-wireless.band', 'a'))
        self.assertEqual(calls[1], ('connection', 'up', 'u1'))

    def test_only_wifi_has_a_band(self):
        with mock.patch.object(network, 'connection', return_value=(network.WIRED, 'Cable', 'eth0')):
            with self.assertRaises(ValueError):
                network.set_band('u1', '5')


class FakeNmcli:
    """subprocess.run for nmcli: each command with its standard input, and the answers of one saved connection."""

    def __init__(self, kind=network.WIFI, device='wlan0', **answers):
        # Answers by the start of the command, after nmcli's own options: text, a finished run or an exception.
        self.answers = {'-g connection.type,GENERAL.DEVICES': f'{kind}\n{device}\n', '-g 802-11-wireless.ssid': 'Home\n',
                        **{name.replace('_', ' '): answer for name, answer in answers.items()}}
        self.runs = []

    def __call__(self, argv, input=None, **_options):
        options = 0 if argv[1:4] != ['-t', '-e', 'yes'] else 4 if argv[4] == '-s' else 3
        command = ' '.join(argv[1 + options:])
        self.runs.append((argv, input, command))
        answer = next((answer for start, answer in self.answers.items() if command.startswith(start)), '')
        if isinstance(answer, Exception):
            raise answer
        return answer if isinstance(answer, network.subprocess.CompletedProcess) else finished(answer)

    def changes(self):
        # Without the questions (-g and -f).
        return [command for _, _, command in self.runs if not command.startswith('-')]


def finished(stdout='', stderr='', returncode=0):
    return network.subprocess.CompletedProcess([], returncode, stdout, stderr)


class ChangeTests(unittest.TestCase):
    def fake(self, *args, **kwargs):
        fake = FakeNmcli(*args, **kwargs)
        for patcher in (mock.patch.object(network.subprocess, 'run', side_effect=fake),
                        mock.patch.object(network, 'tr', side_effect=lambda key, values=(): f'{key} {values}')):
            patcher.start()
            self.addCleanup(patcher.stop)
        return fake

    def refused(self, error, function, *args):
        with self.assertRaisesRegex(ValueError, error) as caught:
            function(*args)
        return str(caught.exception)


class TerseTests(unittest.TestCase):
    def test_terse_fields_keep_escaped_colons(self):
        self.assertEqual(network.split_terse(r'Caf\: 5G:u1:a\\b'), ['Caf: 5G', 'u1', r'a\b'])
        self.assertEqual(network.split_terse('::'), ['', '', ''])


class SettingTests(ChangeTests):
    def test_custom_dns_replaces_the_routers_on_both_families(self):
        fake = self.fake()
        network.set_dns('u1', ['1.1.1.1', '2606:4700:4700::1111', '9.9.9.9'])
        self.assertEqual(fake.changes(), [
            'connection modify u1 ipv4.dns 1.1.1.1,9.9.9.9 ipv4.ignore-auto-dns yes ipv6.dns 2606:4700:4700::1111 ipv6.ignore-auto-dns yes',
            'device reapply wlan0'])

    def test_no_dns_goes_back_to_the_routers(self):
        fake = self.fake()
        network.set_dns('u1', [])
        self.assertEqual(fake.runs[0][0][4:], ['connection', 'modify', 'u1', 'ipv4.dns', '', 'ipv4.ignore-auto-dns', 'no',
                                               'ipv6.dns', '', 'ipv6.ignore-auto-dns', 'no'])

    def test_a_wrong_dns_changes_nothing(self):
        fake = self.fake()
        self.refused('invalidDns', network.set_dns, 'u1', ['1.1.1.1', 'dns.example'])
        self.assertEqual(fake.runs, [])

    def test_a_connection_that_is_not_up_is_only_saved(self):
        fake = self.fake(device='')
        network.set_dns('u1', [])
        network.set_mac('u1', 'private')
        network.set_band('u1', '5')
        self.assertEqual([change.split()[:2] for change in fake.changes()], [['connection', 'modify']] * 3)

    def test_options(self):
        fake = self.fake()
        network.set_option('u1', 'autoconnect', True)
        network.set_option('u1', 'autoconnect', False)
        network.set_option('u1', 'metered', True)
        # "unknown" and not "no": NetworkManager guesses again.
        network.set_option('u1', 'metered', False)
        self.assertEqual(fake.changes(), [
            'connection modify u1 connection.autoconnect yes', 'connection modify u1 connection.autoconnect no',
            'connection modify u1 connection.metered yes', 'device reapply wlan0',
            'connection modify u1 connection.metered unknown', 'device reapply wlan0'])

    def test_a_fixed_address(self):
        fake = self.fake()
        network.set_ipv4('u1', 'manual', '192.168.1.20/24', '192.168.1.1')
        self.assertEqual(fake.changes(), ['connection modify u1 ipv4.method manual ipv4.addresses 192.168.1.20/24 ipv4.gateway 192.168.1.1',
                                          'device reapply wlan0'])

    def test_automatic_addresses_forget_the_fixed_one(self):
        fake = self.fake()
        network.set_ipv4('u1', 'auto', '192.168.1.20/24', '192.168.1.1')
        self.assertEqual(fake.runs[0][0][4:], ['connection', 'modify', 'u1', 'ipv4.method', 'auto', 'ipv4.addresses', '', 'ipv4.gateway', ''])

    def test_an_address_that_cannot_work_changes_nothing(self):
        fake = self.fake()
        for address in ('192.168.1.20', '192.168.1.0/24', '192.168.1.255/24', '192.168.1.300/24', ''):
            self.refused('invalidAddress', network.set_ipv4, 'u1', 'manual', address, '')
        self.refused('invalidAddress', network.set_ipv4, 'u1', 'manual', '192.168.1.20/24', 'router')
        self.refused('gatewayOutside', network.set_ipv4, 'u1', 'manual', '192.168.1.20/24', '192.168.2.1')
        self.assertEqual(fake.runs, [])

    def test_the_address_of_the_card_changes_by_reconnecting(self):
        for kind, mode, value in ((network.WIFI, 'private', 'stable-ssid'), (network.WIRED, 'private', 'stable'),
                                  (network.WIFI, 'rotating', 'random'), (network.WIRED, 'fixed', 'permanent')):
            with self.subTest(kind=kind, mode=mode):
                fake = self.fake(kind)
                network.set_mac('u1', mode)
                self.assertEqual(fake.changes(), [f'connection modify u1 {kind}.cloned-mac-address {value}', 'connection up u1'])
        fake = self.fake('vpn')
        self.refused('commandFailed', network.set_mac, 'u1', 'private')
        self.assertEqual(fake.changes(), [])

    def test_a_vpn_goes_up_and_down(self):
        fake = self.fake()
        for action in ('up', 'down'):
            with mock.patch.object(network.sys, 'argv', ['network.py', f'vpn-{action}', 'u-vpn']), mock.patch('builtins.print'):
                network.main()
        self.assertEqual(fake.changes(), ['connection up u-vpn', 'connection down u-vpn'])

    def test_the_error_of_nmcli_is_shown(self):
        self.fake(connection_modify=finished('', 'Error: no such connection\n', 10))
        self.assertIn('Error: no such connection', self.refused('commandFailed', network.set_option, 'gone', 'autoconnect', True))


class HiddenNetworkTests(ChangeTests):
    PASSWORD = 'correct horse'
    SAVED = "Connection 'Attic' (0000-1111) successfully saved."

    def add(self, ssid='Attic', password=PASSWORD, secure=True):
        with mock.patch.object(network.sys, 'stdin', io.StringIO(password + '\n')):
            return network.add_hidden('wlan0', ssid, secure)

    def saving(self, **answers):
        # As without a terminal: the session, password included, on stdout, and the saved profile on stderr.
        return self.fake(connection_edit=finished(f'nmcli> set wifi-sec.psk {self.PASSWORD}\n', self.SAVED), **answers)

    def test_the_password_goes_through_standard_input_only(self):
        fake = self.saving()
        self.assertEqual(self.add(), '0000-1111')
        editor = fake.runs[0]
        self.assertEqual(editor[1].splitlines(), [
            'set connection.id Attic', 'set wifi.ssid Attic', 'set wifi.hidden yes', 'set connection.interface-name wlan0',
            'set connection.autoconnect no', 'set wifi-sec.key-mgmt wpa-psk', f'set wifi-sec.psk {self.PASSWORD}', 'save persistent', 'quit'])
        for argv, _, _ in fake.runs:
            self.assertNotIn(self.PASSWORD, ' '.join(argv))
        # It joins by itself only once it has worked.
        self.assertEqual(fake.changes(), ['connection edit type wifi', 'connection up 0000-1111',
                                          'connection modify 0000-1111 connection.autoconnect yes'])

    def test_an_open_network_has_no_security(self):
        fake = self.saving()
        self.add(password='', secure=False)
        self.assertNotIn('wifi-sec', fake.runs[0][1])

    def test_a_line_break_cannot_add_editor_commands(self):
        fake = self.saving()
        for ssid in ('Attic\nset wifi.mode ap', 'Attic\r', '  '):
            self.refused('invalidSsid', self.add, ssid)
        for password in ('correct\nset wifi.mode ap', 'short', 'x' * 65):
            self.refused('invalidPassword', self.add, 'Attic', password)
        self.assertEqual(fake.runs, [])

    def test_a_profile_that_does_not_connect_is_deleted(self):
        fake = self.saving(connection_up=finished('', 'Error: Secrets were required', 4))
        self.assertIn('Secrets were required', self.refused('commandFailed', self.add))
        self.assertEqual(fake.changes()[1:], ['connection up 0000-1111', 'connection delete 0000-1111'])

    def test_a_profile_still_connecting_stays(self):
        fake = self.saving(connection_up=network.subprocess.TimeoutExpired('nmcli', 95))
        self.refused('noAnswer', self.add)
        self.assertEqual(fake.changes()[1:], ['connection up 0000-1111'])

    def test_a_failed_save_never_shows_the_password(self):
        for stderr in ('Error: failed to save', ''):
            fake = self.fake(connection_edit=finished(f'nmcli> set wifi-sec.psk {self.PASSWORD}\n', stderr, 1))
            self.assertNotIn(self.PASSWORD, self.refused('commandFailed', self.add))
            self.assertEqual(fake.changes(), ['connection edit type wifi'])


class HotspotTests(ChangeTests):
    LISTED = 'Home:u-home:802-11-wireless:yes\nHotspot:u-ap:802-11-wireless:no\n'

    def test_a_new_hotspot_gets_a_password_through_standard_input_only(self):
        fake = self.fake(connection_add="Connection 'Hotspot' (u-new) successfully added.\n", connection_edit='successfully updated')
        network.hotspot_on('wlan0')
        add, edit, up = fake.changes()
        self.assertTrue(add.startswith('connection add type wifi ifname wlan0 con-name Hotspot'), add)
        self.assertIn('802-11-wireless.mode ap', add)
        self.assertIn('wifi-sec.key-mgmt wpa-psk', add)
        self.assertEqual((edit, up), ('connection edit u-new', 'connection up u-new ifname wlan0'))
        text = next(text for _, text, command in fake.runs if command == edit)
        password = re.fullmatch(r'set wifi-sec\.psk ([a-z2-9]{12})\nsave persistent\nquit\n', text)[1]
        for argv, _, _ in fake.runs:
            self.assertNotIn(password, ' '.join(argv))

    def test_a_password_that_is_not_saved_starts_no_hotspot(self):
        fake = self.fake(connection_add="Connection 'Hotspot' (u-new) successfully added.\n", connection_edit=finished('', 'Error', 1))
        self.refused('commandFailed', network.hotspot_on, 'wlan0')
        self.assertNotIn('connection up', ' '.join(fake.changes()))

    def test_the_saved_hotspot_is_used_again(self):
        answers = {'-f NAME,UUID': self.LISTED, '-g connection.uuid,802-11-wireless.mode': MODES}
        fake = self.fake(**answers)
        self.assertEqual(network.hotspot_on('wlan0'), {'uuid': 'u-ap', 'ssid': 'Home', 'active': True})
        self.assertEqual(fake.changes(), ['connection up u-ap ifname wlan0'])
        network.hotspot_off()
        self.assertEqual(fake.changes()[1:], ['connection down u-ap'])
        # Already off: nothing to do.
        fake = self.fake(device='', **answers)
        network.hotspot_off()
        self.assertEqual(fake.changes(), [])


class SecretTests(ChangeTests):
    PSK = {'-g 802-11-wireless-security.psk': 'p;a"ss\n'}

    def test_a_password_is_asked_for_only_when_needed(self):
        fake = self.fake(**self.PSK)
        self.assertEqual(network.secret('u1'), 'p;a"ss')
        self.assertEqual(['-s' in argv for argv, _, _ in fake.runs], [False, False, True])
        self.fake(network.WIRED, **self.PSK)
        self.refused('noSecret', network.secret, 'u1')
        self.fake()
        self.refused('noSecret', network.secret, 'u1')

    def test_a_copied_password_is_never_on_a_command_line(self):
        fake = self.fake(**self.PSK)
        with mock.patch.object(network.subprocess, 'Popen') as clearer:
            network.copy_secret('u1')
        self.assertEqual(fake.runs[-1][:2], (['wl-copy', '--sensitive'], 'p;a"ss'))
        self.assertEqual(clearer.call_args.args[0][-1], 'clear-clipboard')
        clearer.return_value.stdin.write.assert_called_once_with('p;a"ss')

    def test_only_the_copied_password_is_cleared(self):
        for clipboard, cleared in (('p;a"ss', True), ('something else', False)):
            fake = self.fake(**{'--no-newline': clipboard})
            with mock.patch.object(network.sys, 'stdin', io.StringIO('p;a"ss')), mock.patch.object(network.time, 'sleep') as sleep:
                network.clear_clipboard()
            sleep.assert_called_once_with(network.CLEAR_AFTER)
            self.assertEqual(['wl-copy', '--clear'] in [argv for argv, _, _ in fake.runs], cleared)

    def test_the_text_of_the_qr_code(self):
        security = '-g 802-11-wireless-security.key-mgmt,802-11-wireless.hidden'
        self.fake(**self.PSK, **{security: 'sae\nyes\n'})
        self.assertEqual(network.wifi_payload('u1'), 'WIFI:T:WPA;S:Home;P:p\\;a\\"ss;H:true;;')
        self.fake(**{security: '\nno\n'})
        self.assertEqual(network.wifi_payload('u1'), 'WIFI:T:nopass;S:Home;;')
        self.fake(**{security: 'wpa-eap\nno\n'})
        self.refused('noSecret', network.wifi_payload, 'u1')


if __name__ == '__main__':
    unittest.main()
