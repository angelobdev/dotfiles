#!/usr/bin/env python3
"""radio.py: the station catalog, ytfzf and yt-dlp results, saved items, state, and the radio's own mpv only."""
import io
import json
from pathlib import Path
import socket
import sys
import tempfile
import threading
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(REPO / 'shell/.local/libexec/desktop'))
import radio  # noqa: E402

STATIONS = REPO / 'shell/.local/share/desktop/radio/stations.json'


class Sandbox(unittest.TestCase):
    """The shipped stations from this repository; the user's config and the runtime folder in a temporary one."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.runtime = self.root / 'run'
        self.runtime.mkdir()
        for patcher in (mock.patch.object(radio, 'SHIPPED', STATIONS),
                        mock.patch.object(radio, 'config_path', return_value=self.root / 'radio.json'),
                        mock.patch.object(radio, 'runtime_dir', return_value=self.runtime),
                        mock.patch.object(radio, 'tr', side_effect=lambda key, args=(): ' '.join([key, *map(str, args)]))):
            patcher.start()
            self.addCleanup(patcher.stop)


class RadioTests(Sandbox):
    def test_station_catalog_and_aliases(self):
        categories, stations = radio.catalog()
        self.assertGreaterEqual(len(stations), 20)
        self.assertEqual(categories, ['jazz', 'dreamwave', 'lofi', 'rnb'])
        for key in ('linn-jazz', 'swiss', 'plaza', 'nightride', 'bluenote', 'nujabes', 'jdilla', 'mfdoom', 'funk', 'neosoul'):
            matched = radio.match_station(key, saved_items=[])
            self.assertIsNotNone(matched, f'Expected station match for {key}')
            self.assertTrue(matched['url'].startswith(('http://', 'https://')))

    def test_parse_ytfzf_multi_array_and_playlist_fix(self):
        raw = (
            '[]\n'
            + json.dumps([
                {
                    'ID': 'BACK-BUTTON',
                    'title': '[BACK]',
                    'url': 'back',
                },
                {
                    'ID': 'UC12345',
                    'title': '[channel] LOFIMIX',
                    'url': 'https://youtube.com/channel/UC12345',
                    'action': 'scrape type=invidious-channel search=https://yt.example/channel/UC12345',
                },
                {
                    'ID': '9CE6-2DwPK4',
                    'title': 'Nujabes Compilation',
                    'url': 'https://youtube.com/watch?v=9CE6-2DwPK4',
                    'channel': 'LOFIMIX',
                    'duration': '119:50',
                },
            ])
            + '\n'
            + json.dumps([
                {
                    'ID': 'PLTOLG4HoV_HZBwO9uP49QZ5TshUUaAq5x',
                    'title': '[playlist] Nujabes relax LO-FI',
                    'url': 'https://www.youtube.com/playlist?list=null',
                    'channel': 'Harima Kenji',
                    'duration': '144 videos',
                    'views': 'playlist',
                },
            ])
        )
        parsed = radio.parse_ytfzf_output(raw)
        self.assertEqual(len(parsed), 2)
        self.assertEqual(parsed[0]['kind'], 'youtube')
        self.assertEqual(parsed[0]['url'], 'https://www.youtube.com/watch?v=9CE6-2DwPK4')
        self.assertEqual(parsed[0]['subtitle'], 'LOFIMIX · 119:50')
        self.assertEqual(parsed[1]['kind'], 'playlist')
        self.assertEqual(parsed[1]['title'], 'Nujabes relax LO-FI')
        self.assertEqual(parsed[1]['url'], 'https://www.youtube.com/playlist?list=PLTOLG4HoV_HZBwO9uP49QZ5TshUUaAq5x')

    def test_parse_ytfzf_ansi_and_html_entities(self):
        raw = (
            '\x1b[2K\r'
            + json.dumps([
                {
                    'ID': 'abc12345',
                    'title': '\x1b[32mTom &amp; Jerry &#39;Special&#39;   Mix\x1b[0m',
                    'url': 'https://youtube.com/watch?v=abc12345&amp;feature=share',
                    'channel': 'Jazz &amp; Soul Club',
                    'duration': '\x1b[1m45:10\x1b[0m',
                }
            ])
            + '\x1b[0m\n'
        )
        parsed = radio.parse_ytfzf_output(raw)
        self.assertEqual(len(parsed), 1)
        self.assertEqual(parsed[0]['title'], "Tom & Jerry 'Special' Mix")
        self.assertEqual(parsed[0]['channel'], "Jazz & Soul Club")
        self.assertEqual(parsed[0]['duration'], "45:10")
        # youtube.com becomes www.youtube.com, as for every other result.
        self.assertEqual(parsed[0]['url'], "https://www.youtube.com/watch?v=abc12345&feature=share")
        self.assertEqual(parsed[0]['subtitle'], "Jazz & Soul Club · 45:10")

    def test_parse_ytfzf_malformed_input(self):
        self.assertEqual(radio.parse_ytfzf_output(''), [])
        self.assertEqual(radio.parse_ytfzf_output('   '), [])
        self.assertEqual(radio.parse_ytfzf_output('some random text without json'), [])
        mixed = 'Random header\n[{"ID": "1", "title": "Good Item", "url": "https://youtube.com/watch?v=1"}]\nTrailing footer'
        parsed = radio.parse_ytfzf_output(mixed)
        self.assertEqual(len(parsed), 1)
        self.assertEqual(parsed[0]['title'], "Good Item")

    def test_saved_items_lifecycle(self):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp) / 'radio.json'
            self.assertEqual(radio.load_saved(cfg), [])
            entry = radio.add_saved_item({
                'title': 'Jazz Hop Playlist',
                'subtitle': 'ChilledCow · 50 videos',
                'url': 'https://www.youtube.com/playlist?list=PL12345',
            }, path=cfg)
            self.assertEqual(entry['kind'], 'playlist')
            saved = radio.load_saved(cfg)
            self.assertEqual(len(saved), 1)
            self.assertEqual(saved[0]['title'], 'Jazz Hop Playlist')
            self.assertTrue(radio.remove_saved_item('https://www.youtube.com/playlist?list=PL12345', path=cfg))
            self.assertEqual(radio.load_saved(cfg), [])

    def test_state_resets_dead_pid(self):
        with tempfile.TemporaryDirectory() as tmp:
            st_path = Path(tmp) / 'state.json'
            radio.write_state({
                'active': True,
                'playing': True,
                'pid': 99999999,
                'title': 'Nightwave Plaza',
            }, path=st_path)
            loaded = radio.load_state(st_path)
            self.assertFalse(loaded['active'])
            self.assertEqual(loaded['pid'], 0)

            # Phantom active state with pid 0 must also be reset
            radio.write_state({
                'active': True,
                'playing': True,
                'pid': 0,
                'title': 'Ghost Stream',
            }, path=st_path)
            loaded = radio.load_state(st_path)
            self.assertFalse(loaded['active'])
            self.assertEqual(loaded['pid'], 0)

    def test_resolve_play_item_schemeless_url(self):
        resolved = radio.resolve_play_item('youtube.com/watch?v=12345')
        self.assertEqual(resolved['url'], 'https://youtube.com/watch?v=12345')
        self.assertEqual(resolved['kind'], 'youtube')

        resolved_pl = radio.resolve_play_item('youtube.com/playlist?list=PL12345')
        self.assertEqual(resolved_pl['url'], 'https://youtube.com/playlist?list=PL12345')
        self.assertEqual(resolved_pl['kind'], 'playlist')

    def test_saved_item_removal_with_trailing_slash(self):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp) / 'radio.json'
            radio.add_saved_item({
                'title': 'Test Station',
                'url': 'https://example.com/stream/',
            }, path=cfg)
            self.assertEqual(len(radio.load_saved(cfg)), 1)
            # Remove using URL without trailing slash
            self.assertTrue(radio.remove_saved_item('https://example.com/stream', path=cfg))
            self.assertEqual(len(radio.load_saved(cfg)), 0)

    def test_parse_ytfzf_relative_and_http_urls(self):
        raw = json.dumps([
            {
                'ID': '\x1b[33mrel123\x1b[0m',
                'title': 'Relative Video',
                'url': '/watch?v=rel123',
                'channel': 'Rel Channel',
                'duration': '10:00',
            },
            {
                'ID': 'http123',
                'title': 'HTTP Video',
                'url': 'http://youtube.com/watch?v=http123',
                'channel': 'HTTP Channel',
                'duration': '20:00',
            },
        ])
        parsed = radio.parse_ytfzf_output(raw)
        self.assertEqual(len(parsed), 2)
        self.assertEqual(parsed[0]['url'], 'https://www.youtube.com/watch?v=rel123')
        self.assertEqual(parsed[0]['id'], 'yt-rel123')
        self.assertEqual(parsed[1]['url'], 'https://www.youtube.com/watch?v=http123')

    def test_match_station_youtube_id_and_short_url(self):
        # Pe_zj-WZotg is the YouTube ID of rnb-slowjam
        matched_id = radio.match_station('Pe_zj-WZotg')
        self.assertIsNotNone(matched_id)
        self.assertEqual(matched_id['id'], 'rnb-slowjam')

        matched_short = radio.match_station('https://youtu.be/Pe_zj-WZotg')
        self.assertIsNotNone(matched_short)
        self.assertEqual(matched_short['id'], 'rnb-slowjam')

        resolved_short = radio.resolve_play_item('youtu.be/Pe_zj-WZotg')
        self.assertEqual(resolved_short['id'], 'rnb-slowjam')
        self.assertEqual(resolved_short['title'], '2000s R&B Slow Jam Mix')

        resolved_full = radio.resolve_play_item('youtube.com/watch?v=Pe_zj-WZotg')
        self.assertEqual(resolved_full['id'], 'rnb-slowjam')

    def test_saved_item_removal_with_youtube_id(self):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp) / 'radio.json'
            radio.add_saved_item({
                'title': 'My Vinyl Set',
                'url': 'https://www.youtube.com/watch?v=Pe_zj-WZotg',
            }, path=cfg)
            self.assertEqual(len(radio.load_saved(cfg)), 1)
            # Remove using bare video ID or short URL
            self.assertTrue(radio.remove_saved_item('Pe_zj-WZotg', path=cfg))
            self.assertEqual(len(radio.load_saved(cfg)), 0)

    def test_resolve_play_item_invalid_raises(self):
        with self.assertRaises(ValueError):
            radio.resolve_play_item('nonexistent_station_or_random_text')

    def test_main_value_error_handling(self):
        import contextlib
        import io
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(radio.main(['play', 'nonexistent_station_xyz']), 1)
            self.assertEqual(radio.main(['nonexistent_command']), 2)


class CatalogTests(Sandbox):
    def test_own_stations_replace_and_add(self):
        own = {'stations': [
            {'id': 'plaza', 'title': 'My Plaza', 'category': 'dreamwave', 'url': 'https://example.com/plaza.mp3'},
            {'id': 'mine', 'title': 'Mine', 'category': 'talk', 'url': 'https://example.com/talk.mp3'},
            {'id': 'bad', 'title': 'An option, not a URL', 'url': '--script=/tmp/x.lua'},
            {'title': 'No id', 'url': 'https://example.com/x'},
        ]}
        (self.root / 'radio.json').write_text(json.dumps(own))
        categories, stations = radio.catalog()
        by_id = {item['id']: item for item in stations}
        self.assertEqual(by_id['plaza']['title'], 'My Plaza')
        self.assertEqual(by_id['mine']['kind'], 'radio')
        self.assertNotIn('bad', by_id)
        self.assertEqual(categories[-1], 'talk')

    def test_saving_keeps_the_own_stations(self):
        (self.root / 'radio.json').write_text(json.dumps({'stations': [{'id': 'mine', 'url': 'https://example.com/a'}]}))
        radio.add_saved_item({'title': 'Set', 'url': 'https://www.youtube.com/watch?v=Pe_zj-WZotg'})
        data = json.loads((self.root / 'radio.json').read_text())
        self.assertEqual(data['stations'][0]['id'], 'mine')
        self.assertEqual(len(data['saved']), 1)

    def test_pins_leave_what_cannot_be_played_now_in_the_file(self):
        path, song = self.root / 'radio.json', self.root / 'disk/song.ogg'
        away = {'id': 'song', 'title': 'Song', 'kind': 'file', 'url': str(song), 'note': 'mine'}
        kept = [away, 'https://example.com/by-hand', {'comment': 'no url'}, None, ['x'], {'id': 7, 'url': 7}]
        one = {'id': 'one', 'title': 'One', 'url': 'https://example.com/one'}
        path.write_text(json.dumps({'stations': [], 'saved': [*kept[:3], one, *kept[3:]], 'more': 1}))

        def run(*command):
            with mock.patch('sys.stdout', new_callable=io.StringIO) as output:
                self.assertEqual(radio.main(list(command)), 0)
            return [item['id'] for item in json.loads(output.getvalue())['saved']]
        # The panel gets what can be played; the file keeps the rest, in its place.
        self.assertEqual(run('save', json.dumps({'id': 'two', 'url': 'https://example.com/two'})), ['two', 'one'])
        saved = json.loads(path.read_text())['saved']
        self.assertEqual((saved[0]['id'], saved[1:]), ('two', [*kept[:3], one, *kept[3:]]))
        self.assertEqual(run('remove', 'https://example.com/one'), ['two'])
        self.assertEqual(run('remove', 'two'), [])
        # Nothing asked for: not the entries without an id either.
        self.assertEqual(run('remove', ''), [])
        self.assertEqual(json.loads(path.read_text()), {'stations': [], 'saved': kept, 'more': 1})
        self.assertIsNone(radio.match_station('song'))
        # The disk is back.
        song.parent.mkdir()
        song.write_bytes(b'')
        self.assertEqual(run('list'), ['song'])
        self.assertEqual(radio.match_station('song'), away)

    def test_an_item_that_cannot_be_played_now_is_replaced_and_removed(self):
        path = self.root / 'radio.json'
        first, last = {'id': 'first', 'url': 'https://example.com/first'}, {'id': 'last', 'url': '/not/here/last.ogg'}
        away = {'id': 'song', 'url': '/not/here/song.ogg'}
        path.write_text(json.dumps({'saved': [first, away, last]}))
        entry = radio.add_saved_item({'id': 'song', 'title': 'Song', 'url': 'https://example.com/song'})
        self.assertEqual(json.loads(path.read_text())['saved'], [first, entry, last])
        for identifier in (away['id'], away['url']):
            with self.subTest(identifier=identifier):
                path.write_text(json.dumps({'saved': [first, away, last]}))
                self.assertTrue(radio.remove_saved_item(identifier))
                self.assertEqual(json.loads(path.read_text())['saved'], [first, last])

    def test_a_pin_replaces_the_one_with_its_address_before_the_one_with_its_id(self):
        path = self.root / 'radio.json'
        named, addressed = {'id': 'new', 'url': 'https://example.com/other'}, {'id': 'old', 'url': 'https://example.com/set'}
        for order in ([named, addressed], [addressed, named]):
            with self.subTest(order=[item['id'] for item in order]):
                path.write_text(json.dumps({'saved': order}))
                entry = radio.add_saved_item({'id': 'new', 'title': 'Set', 'url': 'https://example.com/set'})
                self.assertEqual(entry['id'], 'old')
                self.assertEqual(json.loads(path.read_text())['saved'], [entry if item is addressed else item for item in order])

    def test_aliases_written_by_hand_can_be_anything(self):
        path, wanted = self.root / 'radio.json', {'id': 'last', 'url': 'https://example.com/last', 'aliases': ['Mine', 7]}
        odd = [{'id': str(n), 'url': f'https://example.com/{n}', 'aliases': value} for n, value in enumerate((None, 7, 'mine', {'mine': 1}))]
        path.write_text(json.dumps({'saved': [*odd, wanted]}))
        self.assertEqual(radio.match_station('mine'), wanted)
        self.assertEqual(radio.match_station('7'), wanted)

    def test_a_file_that_cannot_be_read_is_never_written_over(self):
        path = self.root / 'radio.json'
        item = json.dumps({'title': 'Set', 'url': 'https://example.com/set'})
        for content in (b'{"stations": [{"id": "mine", "url": "https://example.com/a"},]}', b'', b'\xff\xfe{}', b'\xef\xbb\xbf{}',
                        b'[{"id": "mine"}]', b'{"saved": {"mine": "https://example.com/a"}}'):
            for command in (['save', item], ['remove', 'mine']):
                with self.subTest(content=content, command=command[0]):
                    path.write_bytes(content)
                    with mock.patch('sys.stderr', new_callable=io.StringIO) as errors:
                        self.assertEqual(radio.main(command), 1)
                    self.assertIn(f'{path}', errors.getvalue())
                    self.assertTrue(errors.getvalue().startswith('radio.errors.config'))
                    self.assertEqual(path.read_bytes(), content)
                    self.assertEqual([entry.name for entry in self.root.iterdir() if entry.name != 'run'], ['radio.json'])

    def test_a_file_without_permission_is_said_in_one_line(self):
        path = self.root / 'radio.json'
        path.write_text('{}')
        original = Path.read_text

        def denied(target, *args, **kwargs):
            if target == path:
                raise PermissionError(13, 'Permission denied', str(target))
            return original(target, *args, **kwargs)
        with mock.patch.object(Path, 'read_text', denied), mock.patch('sys.stderr', new_callable=io.StringIO) as errors:
            self.assertEqual(radio.main(['remove', 'mine']), 1)
        self.assertTrue(errors.getvalue().startswith('radio.errors.configUnreadable'))
        # Readable, but the folder or the disk does not take the new file.
        with mock.patch.object(radio, 'write_atomic', side_effect=OSError(28, 'No space left on device')), \
                mock.patch('sys.stderr', new_callable=io.StringIO) as errors:
            self.assertEqual(radio.main(['remove', 'mine']), 1)
        self.assertEqual(errors.getvalue(), '[Errno 28] No space left on device\n')
        self.assertEqual(path.read_text(), '{}')


class PlayTests(Sandbox):
    def test_only_streams_links_and_files_reach_mpv(self):
        for item in ({'url': '--script=/tmp/x.lua'}, '{"url": "--script=/tmp/x.lua"}', {'url': 'javascript:alert(1)'}):
            with self.assertRaises(ValueError):
                radio.resolve_play_item(item)
        song = self.root / 'song.ogg'
        song.write_bytes(b'')
        self.assertEqual(radio.resolve_play_item(str(song))['url'], str(song))

    def test_the_url_comes_after_the_options(self):
        with mock.patch.object(radio, 'stop_playback'), mock.patch('subprocess.Popen') as popen:
            popen.return_value.pid = 4242
            state = radio.play_target({'id': 'x', 'title': 'Station', 'url': 'https://example.com/s.mp3'})
        command = popen.call_args.args[0]
        self.assertEqual(command[-2:], ['--', 'https://example.com/s.mp3'])
        self.assertIn(f'--input-ipc-server={self.runtime / "radio-mpv.sock"}', command)
        self.assertFalse(any(part.startswith('--force-media-title') for part in command))
        self.assertEqual((state['pid'], state['active']), (4242, True))

    def test_without_mpv(self):
        with mock.patch.object(radio, 'stop_playback'), mock.patch('subprocess.Popen', side_effect=FileNotFoundError):
            with self.assertRaisesRegex(ValueError, 'radio.errors.noMpv'):
                radio.play_target({'url': 'https://example.com/s.mp3'})


class OwnMpvTests(Sandbox):
    """The radio talks to its own mpv only: another mpv, with a socket of its own, is never touched."""

    def serve(self, path, replies):
        # A stand-in mpv: answers each request with an event first, then the reply carrying its request_id.
        server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        server.bind(str(path))
        server.listen(4)
        received = []

        def loop():
            while True:
                try:
                    connection, _ = server.accept()
                except OSError:
                    return
                with connection:
                    request = json.loads(connection.recv(4096).decode().splitlines()[0])
                    received.append(request['command'])
                    reply = replies.get(request['command'][-1], {'error': 'success'})
                    connection.sendall(b'{"event":"property-change","name":"pause"}\n'
                                       + json.dumps({**reply, 'request_id': request['request_id']}).encode() + b'\n')

        threading.Thread(target=loop, daemon=True).start()
        self.addCleanup(server.close)
        return received

    def test_commands_go_to_the_radio_socket_only(self):
        own = self.serve(self.runtime / 'radio-mpv.sock', {})
        other = self.serve(self.runtime / 'mpv-1234.sock', {})
        import contextlib
        import io
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(radio.main(['toggle']), 0)
            self.assertEqual(radio.main(['next']), 0)
        self.assertIn(['cycle', 'pause'], own)
        self.assertIn(['playlist-next', 'weak'], own)
        self.assertEqual(other, [])

    def test_stop_quits_only_its_own_mpv(self):
        own = self.serve(self.runtime / 'radio-mpv.sock', {})
        other = self.serve(self.runtime / 'mpv-1234.sock', {})
        import subprocess
        sock = self.runtime / 'radio-mpv.sock'
        player = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(30)', f'--input-ipc-server={sock}'])
        self.addCleanup(player.kill)
        radio.write_state({'active': True, 'pid': player.pid, 'socket': str(sock)})
        radio.stop_playback()
        self.assertIsNotNone(player.wait(timeout=5))
        self.assertEqual(own, [['quit']])
        self.assertEqual(other, [])
        self.assertFalse(radio.load_state()['active'])

    def test_stop_leaves_a_process_that_took_over_the_pid_alone(self):
        import subprocess
        stranger = subprocess.Popen(['sleep', '30'])
        self.addCleanup(stranger.kill)
        radio.write_state({'active': True, 'pid': stranger.pid, 'socket': str(self.runtime / 'radio-mpv.sock')})
        radio.stop_playback()
        self.assertIsNone(stranger.poll())

    def test_live_title_and_pause(self):
        self.serve(self.runtime / 'radio-mpv.sock', {
            'media-title': {'error': 'success', 'data': 'Artist &amp; Track'},
            'pause': {'error': 'success', 'data': True},
            'vid': {'error': 'success', 'data': False},
        })
        import os
        radio.write_state({'active': True, 'pid': os.getpid(), 'title': 'Station', 'socket': str(self.runtime / 'radio-mpv.sock')})
        state = radio.live_state()
        self.assertEqual((state['title'], state['paused'], state['playing']), ('Artist & Track', True, False))
        # Without a position or path from mpv: 0, and the item is the URL it was started with.
        self.assertEqual((state['position'], state['item']), (0, ''))

    def test_no_mpv_no_reply(self):
        self.assertIsNone(radio.mpv_ipc(['get_property', 'pause']))


class VideoTests(Sandbox):
    """The picture plays in the panel, muted, next to mpv: video gives the video-only stream and where mpv is."""

    def video(self, state, properties, stream_lines='https://rr1.googlevideo.com/videoplayback?x\n', code=0):
        import subprocess
        values = {'time-pos': 95.5, **properties}
        with mock.patch.object(radio, 'live_state', return_value=radio.default_state() | {'item': properties.get('path', '')} | state), \
                mock.patch.object(radio, 'mpv_property', side_effect=lambda name: values.get(name)), \
                mock.patch.object(radio, 'mpv_ipc') as ipc, mock.patch.object(radio.shutil, 'which', return_value='/usr/bin/yt-dlp'), \
                mock.patch('subprocess.run', return_value=subprocess.CompletedProcess([], code, stream_lines, '')) as run:
            result = radio.video()
        return result, ipc, run

    def test_a_youtube_item_gives_its_picture_and_where_mpv_is(self):
        result, ipc, run = self.video({'active': True, 'kind': 'youtube', 'url': 'https://www.youtube.com/watch?v=Pe_zj-WZotg'},
                                      {'path': 'https://www.youtube.com/watch?v=Pe_zj-WZotg'})
        self.assertEqual(result, {'stream': 'https://rr1.googlevideo.com/videoplayback?x', 'position': 95.5,
                                  'item': 'https://www.youtube.com/watch?v=Pe_zj-WZotg'})
        command = run.call_args.args[0]
        self.assertEqual(command[-2:], ['--', 'https://www.youtube.com/watch?v=Pe_zj-WZotg'])
        # The picture alone (YouTube serves no stream with both), up to 720p.
        self.assertTrue(command[command.index('-f') + 1].startswith('bestvideo[height<=720]'))
        # mpv keeps playing the sound.
        ipc.assert_not_called()

    def test_the_item_of_a_playlist(self):
        _, _, run = self.video({'active': True, 'kind': 'playlist', 'url': 'https://www.youtube.com/playlist?list=PL1'},
                               {'path': 'ytdl://Pe_zj-WZotg'})
        self.assertEqual(run.call_args.args[0][-1], 'https://www.youtube.com/watch?v=Pe_zj-WZotg')

    def test_a_file_plays_as_is(self):
        result, _, run = self.video({'active': True, 'kind': 'file', 'url': '/music/clip.mkv'}, {'path': '/music/clip.mkv'})
        self.assertEqual(result['stream'], 'file:///music/clip.mkv')
        run.assert_not_called()

    def test_a_web_radio_or_no_stream(self):
        for state, lines, code in (({'active': True, 'kind': 'radio', 'url': 'https://radio.plaza.one/mp3'}, '', 0),
                                   ({'active': True, 'kind': 'youtube', 'url': 'https://www.youtube.com/watch?v=Pe_zj-WZotg'}, '', 1)):
            with self.assertRaisesRegex(ValueError, 'radio.errors.noVideo'):
                self.video(state, {}, stream_lines=lines, code=code)

    def test_mpv_plays_sound_only(self):
        with mock.patch.object(radio, 'stop_playback'), mock.patch('subprocess.Popen') as popen:
            popen.return_value.pid = 1
            radio.play_target({'url': 'https://www.youtube.com/watch?v=Pe_zj-WZotg'})
        self.assertIn('--no-video', popen.call_args.args[0])


class ConcurrentPlayTests(unittest.TestCase):
    def test_two_plays_at_once_leave_one_mpv_the_one_in_the_state(self):
        # The real helper twice at the same moment, with an mpv that only waits to be stopped.
        import os
        import subprocess
        import time
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'bin').mkdir()
            # Its arguments stay in its command line, as mpv's do: Stop checks for the radio's socket there.
            fake = root / 'bin/mpv'
            fake.write_text(f'#!{sys.executable}\nimport time\ntime.sleep(30)\n')
            fake.chmod(0o755)
            (root / 'run').mkdir(mode=0o700)
            environment = {**os.environ, 'PATH': f"{root / 'bin'}:{os.environ['PATH']}", 'XDG_RUNTIME_DIR': str(root / 'run'),
                           'XDG_CONFIG_HOME': str(root / 'config')}
            helper = REPO / 'shell/.local/libexec/desktop/radio.py'
            # An mpv slow to stop holds each play in stop_playback for 0.75 s: without one change at a time, both
            # plays would stop it, then both start an mpv.
            sock = root / 'run/desktop-shell/radio-mpv.sock'
            old = subprocess.Popen([sys.executable, '-c', 'import signal, time; signal.signal(signal.SIGTERM, signal.SIG_IGN); time.sleep(30)',
                                    f'--input-ipc-server={sock}'], env=environment)
            self.addCleanup(lambda: old.poll() is None and old.kill())
            time.sleep(0.2)
            (root / 'run/desktop-shell').mkdir()
            (root / 'run/desktop-shell/radio.json').write_text(json.dumps({'active': True, 'playing': True, 'pid': old.pid,
                                                                           'socket': str(sock)}))
            runs = [subprocess.Popen([sys.executable, str(helper), 'play', f'https://example.com/{n}'], env=environment,
                                     stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True) for n in (1, 2)]
            for run in runs:
                self.assertEqual(run.wait(timeout=30), 0, run.stderr.read())
            state = json.loads((root / 'run/desktop-shell/radio.json').read_text())
            time.sleep(0.2)
            mine = []
            for process in Path('/proc').iterdir():
                try:
                    if str(fake).encode() in (process / 'cmdline').read_bytes() and \
                            str(root / 'run').encode() in (process / 'environ').read_bytes():
                        mine.append(process.name)
                except OSError:
                    continue
            try:
                self.assertEqual(mine, [str(state['pid'])])
            finally:
                for pid in mine:
                    os.kill(int(pid), 15)


if __name__ == '__main__':
    unittest.main()
