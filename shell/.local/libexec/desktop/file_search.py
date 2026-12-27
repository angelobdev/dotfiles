#!/usr/bin/env python3
"""The Files search of the launcher (services/LauncherSearch.qml): names and contents under the home folder.

file_search.py QUERY prints a JSON line per source as it finishes, {"source": NAME, "files": [{"path", "snippet"}]}
(and "folder" from names):
names (fd), documents (the full-text index LocalSearch keeps for Nautilus: PDF, office documents, text) and text (rg
over the plain text files, for what that index leaves out: source code and folders under git). Every word of the
query must match. Hidden and git-ignored files are left out, as in Nautilus; a source that is missing finds nothing.
"""
import json
import os
from pathlib import Path
import re
import selectors
import subprocess
import sys
import threading
import time
from urllib.parse import unquote, urlparse

LIMIT = 20
# A search nobody can wait for: a large home folder gives what was found so far.
SECONDS = 3
SNIPPET = 160
SERVICE = 'org.freedesktop.LocalSearch3'
DOCUMENTS = '''SELECT ?url fts:snippet(?ie, "", "", "…", 16) WHERE {
  GRAPH tracker:Documents { ?ie nie:isStoredAs ?file ; fts:match ~words }
  GRAPH tracker:FileSystem { ?file nie:url ?url }
} ORDER BY DESC(fts:rank(?ie)) LIMIT 40'''


def words(query):
    return query.casefold().split()


def lines(command, seconds=SECONDS, most=2000):
    """The lines a command prints, until it ends, prints enough or takes too long; then it is stopped."""
    try:
        process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return []
    end = time.monotonic() + seconds
    data = b''
    with process, selectors.DefaultSelector() as selector:
        selector.register(process.stdout, selectors.EVENT_READ)
        while (left := end - time.monotonic()) > 0 and data.count(b'\n') < most:
            if not selector.select(left):
                break
            chunk = os.read(process.stdout.fileno(), 65536)
            if not chunk:
                break
            data += chunk
        process.kill()
    # The last piece is a whole line only when the output ended there.
    return [line.decode('utf-8', 'replace') for line in data.split(b'\n')[:-1]]


def modified(path):
    try:
        return os.stat(path).st_mtime
    except OSError:
        return 0


def shorten(text, wanted):
    """One line around the first word found, short enough for a row."""
    text = ' '.join(text.split())
    if len(text) <= SNIPPET:
        return text
    found = [at for word in wanted if (at := text.casefold().find(word)) >= 0]
    start = max(0, min(found, default=0) - 40)
    piece = text[start:start + SNIPPET]
    return ('…' if start else '') + piece.strip() + ('…' if start + SNIPPET < len(text) else '')


def names(query, home):
    wanted = words(query)
    longest = max(wanted, key=len)
    found = []
    for path in lines(['fd', '--type', 'f', '--type', 'd', '--fixed-strings', '--ignore-case', '--absolute-path', '--', longest, str(home)]):
        path = path.rstrip('/')
        name = os.path.basename(path).casefold()
        if all(word in name for word in wanted):
            found.append((not name.startswith(wanted[0]), path.count('/'), name, path))
    return [{'path': path, 'snippet': '', 'folder': os.path.isdir(path)} for *_, path in sorted(found)[:LIMIT]]


def match_terms(query):
    """The query for the index: each word as a prefix. Punctuation is syntax there, so it separates words, and
    so are AND, OR and NOT in capitals."""
    return ' '.join(f'{word}*' for word in re.findall(r'\w+', query.casefold()))


def documents(query, home):
    terms = match_terms(query)
    if not terms:
        return []
    try:
        import gi
        gi.require_version('Tsparql', '3.0')
        from gi.repository import GLib, Tsparql
    except (ImportError, ValueError):
        return []
    found = []
    try:
        connection = Tsparql.SparqlConnection.bus_new(SERVICE, None, None)
        statement = connection.query_statement(DOCUMENTS, None)
        statement.bind_string('words', terms)
        cursor = statement.execute(None)
        while cursor.next(None) and len(found) < LIMIT:
            path = unquote(urlparse(cursor.get_string(0)[0]).path)
            if Path(path).is_relative_to(home) and os.path.exists(path):
                found.append({'path': path, 'snippet': shorten(cursor.get_string(1)[0] or '', words(query))})
    except GLib.Error:
        return found
    return found


def text(query, home):
    wanted = words(query)
    longest = max(wanted, key=len)
    # A NUL after the path, which may hold a colon. rg reads no binary file.
    found = {}
    for line in lines(['rg', '--no-config', '--null', '--no-heading', '--no-line-number', '--color', 'never', '--ignore-case', '--fixed-strings',
                       '--max-filesize', '2M', '--max-count', '5', '--', longest, str(home)]):
        path, separator, content = line.partition('\0')
        if separator and path not in found and all(word in content.casefold() for word in wanted):
            found[path] = content
    # rg answers in no order: the files changed last come first.
    latest = sorted(found, key=modified, reverse=True)[:LIMIT]
    return [{'path': path, 'snippet': shorten(found[path], wanted)} for path in latest]


def search(query, home, say):
    if not words(query):
        return
    lock = threading.Lock()

    def run(source):
        files = source(query, home)
        with lock:
            say({'source': source.__name__, 'files': files})

    threads = [threading.Thread(target=run, args=(source,)) for source in (names, documents, text)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()


def main(arguments):
    if len(arguments) != 1:
        print('Usage: file_search.py QUERY', file=sys.stderr)
        return 2
    search(arguments[0], Path.home(), lambda answer: print(json.dumps(answer), flush=True))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
