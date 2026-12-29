#!/usr/bin/env python3
"""Emit the Web UI's multi-finger and status bar catalogs from the one shared catalog.

RemoteCompanion/RCTriggerCatalog.m holds the nine gestures and their four keys each (two fingers
keep the names they have always had). The Web UI cannot read Objective-C, so this mirrors that one
table into a generated block in rc_webui.html: the lists, the title and the tiny-phone icon specs.
No JavaScript in the page spells out a multi-finger key. The status bar gestures and the keys of
their positions come from the same file.

    python3 tools/trigger-catalog.py            # rewrite the block in rc_webui.html
    python3 tools/trigger-catalog.py --check    # fail if the block is missing or out of date
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "RemoteCompanion" / "RCTriggerCatalog.m"
WEB = ROOT / "rc_webui.html"

BEGIN = "// ==== BEGIN GENERATED MULTI-FINGER CATALOG (tools/trigger-catalog.py) ===="
END = "// ==== END GENERATED MULTI-FINGER CATALOG ===="


def parse_catalog():
    source = CATALOG.read_text()

    keys_match = re.search(
        r"kMultiFingerKeys\[RCMultiFingerKindCount\]\[4\]\s*=\s*\{(.*?)\n\};",
        source,
        re.S,
    )
    if not keys_match:
        sys.exit("trigger-catalog: could not find kMultiFingerKeys in %s" % CATALOG)
    rows = re.findall(r"\{([^}]*)\}", keys_match.group(1))
    keys = []
    for row in rows:
        row_keys = re.findall(r'@"([^"]+)"', row)
        if len(row_keys) != 4:
            sys.exit("trigger-catalog: a kMultiFingerKeys row does not have four keys: %r" % row)
        keys.append(row_keys)

    titles_match = re.search(
        r"kMultiFingerKindTitles\[RCMultiFingerKindCount\]\s*=\s*\{(.*?)\n\};",
        source,
        re.S,
    )
    if not titles_match:
        sys.exit("trigger-catalog: could not find kMultiFingerKindTitles in %s" % CATALOG)
    titles = re.findall(r'@"([^"]+)"', titles_match.group(1))

    if len(keys) != len(titles):
        sys.exit(
            "trigger-catalog: %d kinds of keys but %d kind titles" % (len(keys), len(titles))
        )
    if not keys:
        sys.exit("trigger-catalog: no multi-finger kinds found")
    return titles, keys


def parse_status_bar():
    """The status bar gestures: their titles, the position titles and each gesture's keys ('' for none)."""
    source = CATALOG.read_text()

    def table(name):
        match = re.search(name + r"\[\w+\](?:\[4\])?\s*=\s*\{(.*?)\n\};", source, re.S)
        if not match:
            sys.exit("trigger-catalog: could not find %s in %s" % (name, CATALOG))
        return match.group(1)

    keys = [re.findall(r'@"([^"]*)"', row) for row in re.findall(r"\{([^}]*)\}", table("kStatusBarKeys"))]
    titles = re.findall(r'@"([^"]+)"', table("kStatusBarKindTitles"))
    positions = re.findall(r'@"([^"]+)"', table("kStatusBarPositionTitles"))
    if not keys or len(keys) != len(titles) or any(len(row) != len(positions) for row in keys):
        sys.exit("trigger-catalog: the status bar tables do not match each other")
    return titles, positions, keys


def js_strings(values):
    return ", ".join("'%s'" % value.replace("\\", "\\\\").replace("'", "\\'") for value in values)


def generated_block(titles, keys, status_bar):
    bar_titles, bar_positions, bar_keys = status_bar
    bar_rows = ",\n  ".join("[%s]" % js_strings(row) for row in bar_keys)
    rows = ",\n  ".join("[%s]" % js_strings(row) for row in keys)
    bar_kinds = [i for i, title in enumerate(titles) if "Slide" in title]
    # The seven gestures that are not bar slides, in the order kMultiFingerKindTitles lists them
    gesture_names = ["tap", "left", "right", "up", "down", "cw", "ccw"]
    gesture_entries = ",\n    ".join(
        "%d: '%s'" % (i, gesture_names[i]) for i in range(len(gesture_names))
    )
    return """{begin}
// One gesture, a finger count. Nine gestures x four counts is thirty-six triggers; nothing below
// lists them by hand. Generated from RemoteCompanion/RCTriggerCatalog.m, which the app and the
// tweak read too.
const MULTI_FINGER_FINGERS = [2, 3, 4, 5];
const MULTI_FINGER_KINDS = [{titles}];
const MULTI_FINGER_KEYS = [
  {rows},
];
const MULTI_FINGER_KEYS_AT_2 = MULTI_FINGER_KEYS.map(row => row[0]);

function multiFingerKey(kind, fingers) {{
  const i = MULTI_FINGER_FINGERS.indexOf(fingers);
  if (i < 0 || kind < 0 || kind >= MULTI_FINGER_KEYS.length) return null;
  return MULTI_FINGER_KEYS[kind][i];
}}
function multiFingerTitle(kind, fingers) {{
  if (!multiFingerKey(kind, fingers)) return null;
  return `${{fingers}}-Finger ${{MULTI_FINGER_KINDS[kind]}}`;
}}
// "Finger Tap": the gesture, without its count, for the New Trigger menu. The count is chosen
// when it is added and changed later from the trigger's More menu
function multiFingerLabel(kind) {{
  if (kind < 0 || kind >= MULTI_FINGER_KINDS.length) return null;
  return `Finger ${{MULTI_FINGER_KINDS[kind]}}`;
}}
function multiFingerParseKey(key) {{
  for (let kind = 0; kind < MULTI_FINGER_KEYS.length; kind++) {{
    const i = MULTI_FINGER_KEYS[kind].indexOf(key);
    if (i >= 0) return {{ kind, fingers: MULTI_FINGER_FINGERS[i] }};
  }}
  return null;
}}

const MULTI_FINGER_TITLES = {{}};
MULTI_FINGER_KINDS.forEach((_, kind) => MULTI_FINGER_FINGERS.forEach(fingers => {{
  MULTI_FINGER_TITLES[multiFingerKey(kind, fingers)] = multiFingerTitle(kind, fingers);
}}));
const MULTI_FINGER_LABELS = MULTI_FINGER_KINDS.map((_, kind) => multiFingerLabel(kind));

// The tiny phone: a fingertip per finger, with the same arrow, turn or tap ripples for every count
function multiFingerPhoneIcons() {{
  const gestureByKind = {{
    {gestures}
  }};
  const barKinds = [{bars}];
  const icons = {{}};
  MULTI_FINGER_KINDS.forEach((_, kind) => MULTI_FINGER_FINGERS.forEach(fingers => {{
    const key = multiFingerKey(kind, fingers);
    if (barKinds.includes(kind)) {{
      icons[key] = {{ zone: kind === barKinds[0] ? 'top' : 'bottom', fingers: kind === barKinds[0] ? 'down' : 'up', count: fingers }};
    }} else {{
      icons[key] = {{ twoFingers: gestureByKind[kind], count: fingers }};
    }}
  }}));
  return icons;
}}

// Status bar gestures: one gesture at a part of the bar, or anywhere on it. An empty key is a
// position the gesture doesn't have.
const STATUS_BAR_KINDS = [{bar_titles}];
const STATUS_BAR_POSITIONS = [{bar_positions}];
const STATUS_BAR_KEYS = [
  {bar_rows},
];

// The versions of a gesture (finger counts, or parts of the status bar) as {{ key, title }}, or null
// for a trigger that has only the one
function triggerVariants(key) {{
  const multi = multiFingerParseKey(key);
  if (multi) return MULTI_FINGER_FINGERS.map(n => ({{ key: multiFingerKey(multi.kind, n), title: `${{n}} Fingers` }}));
  const row = key && STATUS_BAR_KEYS.find(keys => keys.includes(key));
  return row ? row.map((k, i) => ({{ key: k, title: STATUS_BAR_POSITIONS[i] }})).filter(v => v.key) : null;
}}
{end}""".format(
        begin=BEGIN,
        end=END,
        titles=js_strings(titles),
        rows=rows,
        bar_titles=js_strings(bar_titles),
        bar_positions=js_strings(bar_positions),
        bar_rows=bar_rows,
        gestures=gesture_entries,
        bars=", ".join(str(i) for i in bar_kinds),
    )


def existing_block(page):
    start = page.find(BEGIN)
    if start < 0:
        return None, None
    finish = page.find(END, start)
    if finish < 0:
        return None, None
    return start, finish + len(END)


def main():
    titles, keys = parse_catalog()
    status_bar = parse_status_bar()
    block = generated_block(titles, keys, status_bar)
    page = WEB.read_text()
    start, finish = existing_block(page)

    if "--check" in sys.argv[1:]:
        if start is None:
            sys.exit(
                "trigger-catalog: rc_webui.html has no generated block; run python3 tools/trigger-catalog.py"
            )
        if page[start:finish] != block:
            sys.exit(
                "trigger-catalog: rc_webui.html's multi-finger block is out of date; "
                "run python3 tools/trigger-catalog.py"
            )
        print("trigger-catalog: up to date (%d gestures)" % (len(keys) + len(status_bar[0])))
        return

    if start is None:
        anchor = "// ── Trigger metadata"
        if anchor not in page:
            sys.exit("trigger-catalog: could not find where to put the block in rc_webui.html")
        page = page.replace(anchor, block + "\n\n" + anchor, 1)
    else:
        page = page[:start] + block + page[finish:]
    WEB.write_text(page)
    print("trigger-catalog: wrote %d gestures into rc_webui.html" % (len(keys) + len(status_bar[0])))


if __name__ == "__main__":
    main()
