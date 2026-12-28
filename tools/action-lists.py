#!/usr/bin/env python3
"""action-lists: finds actions that one of RemoteCompanion's lists forgot.

    python3 tools/action-lists.py           # what is missing where, exit 1 when there's something
    python3 tools/action-lists.py --known   # also the differences listed in KNOWN below

An action is written in several places: the app's picker, names and icons, and the Web UI's. This reads
them all and compares them:
- every action in the app's picker is in the Web UI's and the other way round, with the same name
- a plain command has a name and an icon in both, and handle_command knows it
- an action that asks for something ("__TIMER__") is handled when it's added, and opens its own editor
  when it's tapped in a trigger, in both

KNOWN has the differences that are meant, or were there when this was written. Take a line out when it's
no longer true: that is reported too.
"""
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

KNOWN = {
    # Only in one of the two pickers
    ("__APP_QUICK_SHORTCUT__", "not in the Web UI's picker"),
    ("__LOCK_TOGGLE__", "not in the Web UI's picker"),
    ("__NOTIFICATION__", "not in the Web UI's picker"),
    ("__RECORD_GESTURE__", "not in the Web UI's picker"),
    ("__REMOTE_COMMAND_TEXT__", "not in the Web UI's picker"),
    ("__REMOTE_RC_COMMAND__", "not in the Web UI's picker"),
    ("__REMOTE_SHORTCUT__", "not in the Web UI's picker"),
    ("__SCREEN_TAP__", "not in the Web UI's picker"),
    ("__SCREEN_WAIT__", "not in the Web UI's picker"),
    ("__SSH_COMMAND__", "not in the Web UI's picker"),
    ("__STOP_TRIGGER__", "not in the Web UI's picker"),
    ("__UNLOCK_DEVICE__", "not in the Web UI's picker"),
    ("assistant talk", "not in the Web UI's picker"),
    ("assistant type", "not in the Web UI's picker"),
    ("cellular toggle", "not in the Web UI's picker"),
    ("ialazy backup", "not in the Web UI's picker"),
    ("nfc scanner toggle", "not in the Web UI's picker"),
    ("screen copy", "not in the Web UI's picker"),
    ("screen copy rect", "not in the Web UI's picker"),
    ("uicache", "not in the Web UI's picker"),
    ("userspace-reboot", "not in the Web UI's picker"),
    ("__DEV_ANNOTATE__", "not in the app's picker"),
    ("__SET_FLASHLIGHT__", "not in the app's picker"),
    ("airplay iphone", "not in the app's picker"),
    ("gesture record-toggle", "not in the app's picker"),
    ("handoff switch toggle", "not in the app's picker"),
    ("lock-toggle", "not in the app's picker"),
    ("unlock", "not in the app's picker"),
    # Named differently
    ("__LUA_SCRIPT__", "named Custom Lua Script in the app and Lua Script… in the Web UI"),
    ("ldrestart", "named Soft Reboot (ldrestart) in the app and Soft Reboot in the Web UI"),
    ("respring", "named Respring Device in the app and Respring in the Web UI"),
    # Edited as text
    ("__AIRPLAY_CONNECT__", "has no editor of its own in the Web UI"),
    ("__BT_CONNECT__", "has no editor of its own in the Web UI"),
    ("__BT_DISCONNECT__", "has no editor of its own in the Web UI"),
    ("__FOCUS__", "has no editor of its own in the Web UI"),
    ("__LUA_SCRIPT__", "has no editor of its own in the Web UI"),
    ("__MQTT_PUBLISH__", "has no editor of its own in the app"), ("__MQTT_PUBLISH__", "has no editor of its own in the Web UI"),
    ("__SET_ORIENTATION__", "has no editor of its own in the app"),
    ("__WATCH_FACE__", "has no editor of its own in the Web UI"),
    # Shown with a plain name or icon
    ("airplay disconnect", "no icon in the Web UI"),
    ("assistant talk", "no name in the app"), ("assistant talk", "no icon in the app"),
    ("assistant type", "no name in the app"), ("assistant type", "no icon in the app"),
    ("ialazy backup", "no name in the app"), ("ialazy backup", "no icon in the app"),
    ("ldrestart", "no icon in the Web UI"),
    ("previous app", "no icon in the Web UI"),
    ("switcher", "no icon in the Web UI"),
    # Moved to the AudioHandoff add-on, so it does nothing without that
    ("handoff switch toggle", "handle_command doesn't know it"),
}


def read(*path):
    with open(os.path.join(ROOT, *path), errors="replace") as f:
        return f.read()


def between(text, start, end="\n}\n"):
    at = text.index(start)
    return text[at:text.index(end, at)]


def plain(name):
    return name.replace("…", "").replace("...", "").strip().lower()


# Commands that a helper reads instead of a comparison: what calls it, and what they start with
HELPERS = {
    "isTimerCommand:": "timer", "isTimerCmd(": "timer",
    "isToneCommand:": "tone", "isToneCmd(": "tone",
    "isAppNotificationsCommand:": "app-notifications", "isAppNotifCmd(": "app-notifications",
    "isClearCommand:": "notify clear", "isClearNotifCmd(": "notify clear",
    "isNotifyCommand:": "notify ",
    "RCScreenActions nameForCommand:": "screen ", "RCScreenActions iconForCommand:": "screen ", "RCScreenActions parseCommand:": "screen ",
    "gestureForCommand:": "gesture play", "parseGestureCommand(": "gesture play",
    "RCWidgetLookViewController canEditCommand:": "widget icon ", "RCWidgetLookViewController titleForCommand:": "widget icon ",
    "parseWidgetLook(": "widget icon ",
    "RCSettingsPages pageNameInCommand:": "open settings ",
}
LEVELS = {"set-vol ", "ringer volume ", "brightness ", "flashlight "}  # levelPrefixForCommand:


def helped(text):
    starts = {start for call, start in HELPERS.items() if call in text}
    return starts | LEVELS if "levelPrefixForCommand:" in text else starts


def toggles(text):
    """The switch commands, whose state is picked in the row: 'airplane ' with 'on', 'off' and 'toggle'."""
    whole = set()
    for prefixes, suffixes in re.findall(r'prefixes"?: ?@?\[([^\]]*)\].*?[^y]suffixes"?: ?@?\[([^\]]*)\]', text, re.S):
        quoted = r"""["']([^"']+)["']"""
        whole |= {p + s for p in re.findall(quoted, prefixes) for s in re.findall(quoted, suffixes)}
    return whole


def objc_literals(text):
    """The strings a command is compared with: whole ones, and ones it only starts with"""
    whole = set(re.findall(r'isEqualToString:@"([^"]+)"', text)) | set(re.findall(r'@"([^"\n]+)":\s', text))
    starts = set(re.findall(r'hasPrefix:@"([^"]+)"', text)) | helped(text)
    for group in re.findall(r"@\[((?:@\"[^\"]+\"(?:,\s*)?)+)\]", text):
        whole |= set(re.findall(r'@"([^"]+)"', group))
    return whole, starts


def js_literals(text):
    whole = {a or b for a, b in re.findall(r"===\s*'([^']+)'|'([^'\n]+)'\s*:", text)}
    starts = set(re.findall(r"startsWith\('([^']+)'\)", text)) | set(re.findall(r"isLevelCommand\(low, '([^']+)'\)", text)) | helped(text)
    return whole, starts


def knows(literals, command):
    whole, starts = literals
    command = command.lower()
    if command.endswith(" "):  # "focus on ": the start of a command
        return any(command.startswith(s.lower()) for s in starts) or any(w.lower().startswith(command) for w in whole)
    return command in {w.lower() for w in whole} or any(command.startswith(s.lower()) for s in starts)


def problems():
    picker = read("RemoteCompanion", "RCActionPickerViewController.m")
    config = read("RemoteCompanion", "RCConfigManager.m")
    editor = read("RemoteCompanion", "RCActionsViewController.m")
    tweak = read("Tweak", "Tweak.x")
    web = read("rc_webui.html")

    app = {c: n for n, c in re.findall(r'@"name": @"([^"]+)", @"command": @"([^"]+)"', picker)}
    # The Web UI's own ids for some of the app's actions
    same = dict(re.findall(r"'([^']+)':\s*'([^']+)'", between(web, "const BANNER_ID_ALIASES", "};")))
    ids = {same.get(c, c): c for _, c in re.findall(r"name:\s*'([^']+)',\s*cmd:\s*'([^']+)'", between(web, "const ACTION_SECTIONS = [", "\n];"))}
    page = {same.get(c, c): n for n, c in re.findall(r"name:\s*'([^']+)',\s*cmd:\s*'([^']+)'", between(web, "const ACTION_SECTIONS = [", "\n];"))}

    app_toggles = toggles(between(config, "- (NSDictionary *)toggleInfoForCommand:(NSString *)cmd {"))
    web_toggles = toggles(between(web, "function parseToggleCmd(cmd) {"))

    def also(literals, more):
        return literals[0] | more, literals[1]

    app_names = also(objc_literals(between(config, "- (NSString *)nameForCommand:(id)cmdId truncate:")), app_toggles)
    app_icons = also(objc_literals(between(config, "- (NSString *)iconForCommand:(id)cmdId {")), app_toggles)
    web_names = also(js_literals(between(web, "const CMD_NAMES", "\nfunction iconForCmd")), web_toggles)
    web_icons = also(js_literals(between(web, "function iconForCmd(cmd) {")), web_toggles)
    handled = objc_literals(between(tweak, "static NSString *handle_command(NSString *cmd) {"))

    # Named anywhere besides its own line in the picker
    app_added = set(re.findall(r'@"(__\w+__)"', re.sub(r'@"command": @"__\w+__"', "", picker) + editor))
    web_added = set(re.findall(r"c === '(__\w+__)'", web))
    app_edits = also(objc_literals(between(editor[editor.rindex("didSelectRowAtIndexPath:(NSIndexPath *)indexPath {"):], "didSelectRowAtIndexPath:")), app_toggles)
    web_edits = also(js_literals(between(web, "function editAction(idx) {")), web_toggles)
    # What each asking action becomes, from the lists that Banners uses
    made = {k: re.findall(r"'([^']+)'", v) for k, v in re.findall(r"'(__\w+__)': \[([^\]]*)\]", web)}
    app_made = {k: re.findall(r'@"([^"]+)"', v) for k, v in re.findall(r'@"(__\w+__)": @\[([^\]]*)\]', read("RemoteCompanion", "RCBannersViewController.m"))}

    found = []
    for c in sorted(set(app) - set(page)):
        found.append((c, "not in the Web UI's picker"))
    for c in sorted(set(page) - set(app)):
        found.append((c, "not in the app's picker"))
    for c in sorted(set(page) & set(app)):
        if plain(app[c]) != plain(page[c]):
            found.append((c, "named %s in the app and %s in the Web UI" % (app[c], page[c])))
    for c in sorted(set(app) | set(page)):
        if c.startswith("__"):
            if c in app and c not in app_added:
                found.append((c, "not handled when added in the app"))
            if c in page and ids[c] not in web_added:
                found.append((c, "not handled when added in the Web UI"))
            for where, commands, edits, listed in (("app", app_made.get(c), app_edits, app), ("Web UI", made.get(c) or app_made.get(c), web_edits, page)):
                if c in listed and commands and not any(knows(edits, command) or knows(edits, command.strip() + " x") for command in commands):
                    found.append((c, "has no editor of its own in the %s" % where))
            continue
        for where, listed, literals, what in (("app", app, app_names, "name"), ("app", app, app_icons, "icon"),
                                              ("Web UI", page, web_names, "name"), ("Web UI", page, web_icons, "icon")):
            if c in listed and not knows(literals, ids[c] if listed is page else c):
                found.append((c, "no %s in the %s" % (what, where)))
        if not knows(handled, c):
            found.append((c, "handle_command doesn't know it"))
    return found


def main(show_known=False):
    found = problems()
    new = [p for p in found if p not in KNOWN]
    for c, what in new:
        print("%s: %s" % (c, what))
    gone = sorted(KNOWN - set(found))
    for c, what in gone:
        print('%s: "%s" is no longer true, take it out of KNOWN' % (c, what))
    if show_known:
        for c, what in found:
            if (c, what) in KNOWN:
                print("known  %s: %s" % (c, what))
    if not new and not gone:
        print("The action lists match, apart from %d known differences" % len(KNOWN))
    return 1 if new or gone else 0


if __name__ == "__main__":
    sys.exit(main("--known" in sys.argv[1:]))
