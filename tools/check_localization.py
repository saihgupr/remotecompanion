#!/usr/bin/env python3
"""Check a Localizable.strings file for structural problems.

Fails on duplicate keys, empty values, unparseable lines, and placeholder
mismatches between an English key and its translation (e.g. %@, %ld, %1$@).
Pure stdlib. Usage: check_localization.py [path/to/Localizable.strings]
"""
import re
import sys
from collections import Counter
from pathlib import Path

TOKEN_RE = re.compile(r'%(\d+\$)?(\d*(?:\.\d+)?(?:hh|ll|[hl])?[@diouxXeEfFgGcs%])')
LINE_RE = re.compile(r'^"((?:\\.|[^"\\])*)"\s*=\s*"((?:\\.|[^"\\])*)";$')


def unescape(s):
    out, i = [], 0
    simple = {'n': '\n', 'r': '\r', 't': '\t', '"': '"', '\\': '\\'}
    while i < len(s):
        if s[i] == '\\' and i + 1 < len(s):
            nxt = s[i + 1]
            if nxt in simple:
                out.append(simple[nxt]); i += 2; continue
            if nxt == 'U' and i + 5 < len(s):
                try:
                    out.append(chr(int(s[i + 2:i + 6], 16))); i += 6; continue
                except ValueError:
                    pass
            out.append(nxt); i += 2; continue
        out.append(s[i]); i += 1
    return ''.join(out)


def placeholder_cores(s):
    return Counter(m.group(2) for m in TOKEN_RE.finditer(s))


def main(argv):
    default = Path(__file__).resolve().parent.parent / 'RemoteCompanion' / 'zh-Hans.lproj' / 'Localizable.strings'
    path = Path(argv[1]) if len(argv) > 1 else default
    errors = []
    seen = {}
    count = 0
    for lineno, raw in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith('//'):
            continue
        m = LINE_RE.match(line)
        if not m:
            errors.append(f'{path}:{lineno}: cannot parse line')
            continue
        key, value = unescape(m.group(1)), unescape(m.group(2))
        count += 1
        if key in seen:
            errors.append(f'{path}:{lineno}: duplicate key (first on line {seen[key]}): {key!r}')
        seen[key] = lineno
        if not value:
            errors.append(f'{path}:{lineno}: empty translation for {key!r}')
            continue
        if placeholder_cores(key) != placeholder_cores(value):
            errors.append(f'{path}:{lineno}: placeholder mismatch for {key!r}: '
                          f'key {dict(placeholder_cores(key))} vs value {dict(placeholder_cores(value))}')
    if errors:
        print(f'FAIL: {len(errors)} problem(s) in {path}:')
        for e in errors[:20]:
            print(' ', e)
        return 1
    print(f'OK: {count} entries in {path}, no duplicates, placeholders match.')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
