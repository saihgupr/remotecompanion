#!/usr/bin/env python3
"""Inventory likely display strings in the app sources that are not wrapped yet.

Heuristic report only, it changes nothing. For each RemoteCompanion/*.m file it
lists unique @"..." literals that look like user-visible text (a sentence, a
Title-case label, or punctuation-ended text), excluding dictionary keys,
comparison targets, file paths, format strings, and identifier-like tokens.
Also reports how many already have a Chinese entry in the zh-Hans file.
Usage: localization_inventory.py [--root RemoteCompanion] [--top N]
"""
import argparse
import re
import sys
from pathlib import Path

LIT_RE = re.compile(r'@"((?:\\.|[^"\\])*)"')
LINE_KEY_RE = re.compile(r'@"((?:\\.|[^"\\])*)"\s*[:\]]')
COMPARE_HINTS = ('isEqualToString', 'hasPrefix', 'hasSuffix', 'containsString',
                 'rangeOfString', 'isEqual:', 'localizedCaseInsensitiveContainsString')
PATH_HINTS = ('/', '.plist', '.html', '.strings', '.png', '.jpg', '.json', '.deb', '.m', '.h')
IDENT_RE = re.compile(r'^[A-Za-z][A-Za-z0-9_.:-]*$')


def unescape(s):
    return s.replace('\\"', '"').replace('\\n', '\n').replace('\\t', '\t').replace('\\\\', '\\')


def zh_keys(path):
    keys = set()
    line_re = re.compile(r'^"((?:\\.|[^"\\])*)"\s*=')
    for raw in path.read_text(encoding='utf-8').splitlines():
        m = line_re.match(raw.strip())
        if m:
            keys.add(unescape(m.group(1)))
    return keys


def is_candidate(text, line, start):
    if not text or text != text.strip():
        return False
    if line[max(0, start - 12):start].endswith('RCLocalized('):
        return False
    if any(h in line[:start] for h in COMPARE_HINTS):
        return False
    if LINE_KEY_RE.match(line[start:start + len(text) + 4]):
        return False
    if any(h in text for h in PATH_HINTS):
        return False
    if '%' in text:  # format strings handled as their own later pass
        return False
    if IDENT_RE.match(text) and not text[:1].isupper():
        return False
    if ' ' in text or text[:1].isupper() or text.rstrip().endswith(('!', '?', ':', '...', '…')):
        return True
    return False


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--root', default='RemoteCompanion')
    ap.add_argument('--top', type=int, default=25)
    args = ap.parse_args()
    root = Path(__file__).resolve().parent.parent / args.root
    zh = zh_keys(root / 'zh-Hans.lproj' / 'Localizable.strings')
    rows = []
    total_cand = total_have = 0
    for f in sorted(root.rglob('*.m')):
        found = {}
        for line in f.read_text(encoding='utf-8', errors='ignore').splitlines():
            for m in LIT_RE.finditer(line):
                text = unescape(m.group(1))
                if is_candidate(text, line, m.start()):
                    found[text] = found.get(text, 0) + 1
        have = sum(1 for t in found if t in zh)
        total_cand += len(found)
        total_have += have
        if found:
            rows.append((len(found) - have, len(found), have, str(f.relative_to(root.parent))))
    rows.sort(reverse=True)
    print(f'Total candidate display texts: {total_cand} unique, {total_have} already have a Chinese entry, {total_cand - total_have} missing.')
    print(f'{"missing":>8} {"cand":>6} {"have":>6}  file')
    for miss, cand, have, name in rows[:args.top]:
        print(f'{miss:8d} {cand:6d} {have:6d}  {name}')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
