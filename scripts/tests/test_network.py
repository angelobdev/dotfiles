#!/usr/bin/env python3
"""network.py: the extras poll lists the saved connections once and asks for every Wi-Fi mode in one call."""
import json
from pathlib import Path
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


if __name__ == '__main__':
    unittest.main()
