#!/usr/bin/env python3
"""file_search.py: names and contents in a throwaway home folder, the words of a query, and sources that are missing."""
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / 'shell/.local/libexec/desktop'))
import file_search  # noqa: E402


class FileSearchTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.home = Path(self.temporary.name).resolve()

    def write(self, name, text=''):
        path = self.home / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding='utf-8')
        return str(path)

    def paths(self, files):
        return [file['path'] for file in files]

    @unittest.skipUnless(shutil.which('fd'), 'needs fd')
    def test_names_hold_every_word_and_start_first(self):
        deep = self.write('a/b/Report 2026.txt')
        near = self.write('My report 2026.txt')
        self.write('report.txt')
        self.write('.hidden/report 2026.txt')
        self.assertEqual(self.paths(file_search.names('REPORT 2026', self.home)), [deep, near])

    @unittest.skipUnless(shutil.which('rg'), 'needs rg')
    def test_text_wants_every_word_and_the_latest_first(self):
        old = self.write('odd:name.txt', 'first line\nthe Launcher shows a grid\n')
        new = self.write('new.md', 'a grid in the launcher')
        self.write('half.md', 'the launcher alone')
        os.utime(old, (1, 1))
        found = file_search.text('launcher grid', self.home)
        self.assertEqual(self.paths(found), [new, old])
        self.assertEqual(found[1]['snippet'], 'the Launcher shows a grid')

    def test_a_query_is_never_an_option_or_syntax(self):
        self.write('--help.txt', '--help "quoted" (x)')
        for query in ('--help', '"', '( OR', '*', "a'b"):
            for source in (file_search.names, file_search.text):
                source(query, self.home)
        self.assertEqual(file_search.match_terms('foo-bar OR "x*'), 'foo* bar* or* x*')
        self.assertEqual(file_search.match_terms('"*('), '')

    def test_a_long_line_is_cut_around_the_word(self):
        snippet = file_search.shorten('x ' * 300 + 'needle' + ' y' * 300, ['needle'])
        self.assertIn('needle', snippet)
        self.assertLessEqual(len(snippet), file_search.SNIPPET + 2)
        self.assertTrue(snippet.startswith('…') and snippet.endswith('…'))

    def test_a_missing_program_finds_nothing(self):
        self.assertEqual(file_search.lines(['/no/such/program']), [])

    def test_a_slow_program_is_stopped_and_what_it_said_is_kept(self):
        self.assertEqual(file_search.lines(['sh', '-c', 'echo one; exec sleep 30'], seconds=0.3), ['one'])

    def test_each_source_answers_once(self):
        said = []
        with mock.patch.object(file_search, 'documents', mock.Mock(__name__='documents', return_value=[])):
            file_search.search('x', self.home, said.append)
            file_search.search('  ', self.home, said.append)
        self.assertEqual(sorted(answer['source'] for answer in said), ['documents', 'names', 'text'])


if __name__ == '__main__':
    unittest.main()
