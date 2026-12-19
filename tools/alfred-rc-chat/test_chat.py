#!/usr/bin/env python3
"""Offline checks for the RC Assistant Alfred UI workflow.

Run: python3 tools/alfred-rc-chat/test_chat.py

Nothing here touches the phone or Alfred. A fake `rc` executable drives the
backend, and every JSON action it returns is checked against the ids and
scripts declared in ui.json.
"""

import importlib.util
import json
import os
import plistlib
import shutil
import stat
import sys
import tempfile
import time
import unittest

sys.dont_write_bytecode = True

ROOT = os.path.dirname(os.path.abspath(__file__))
PACKAGE = os.path.join(ROOT, "rcchat.alfredui")
UI_PATH = os.path.join(PACKAGE, "ui.json")
SCRIPT_PATH = os.path.join(PACKAGE, "scripts", "chat.py")
INFO_PATH = os.path.join(ROOT, "info.plist")
DYNAMIC_IDS = {"rcbin", "binstatus", "savebin"}

FAKE_RC = r'''#!/bin/bash
if [ "$1" != "ask" ]; then
    echo "unexpected command" >&2
    exit 2
fi
shift
dry=0
json=0
while [ "$1" = "--json" ] || [ "$1" = "--dry-run" ]; do
    [ "$1" = "--dry-run" ] && dry=1
    [ "$1" = "--json" ] && json=1
    shift
done
if [ "$json" != "1" ]; then
    echo "missing --json" >&2
    exit 2
fi
prompt="$*"
case "$prompt" in
    offline*)
        echo "Error: Cannot connect to iPhone at 192.168.1.2 via SSH/Socket." >&2
        exit 1
        ;;
    what*)
        if [ "$dry" = "1" ]; then
            printf '{"ok":true,"matched":true,"dryRun":true,"code":"ok","spokenReply":"You asked what is playing.","steps":[{"summary":"Check what is playing","command":"player info","confidence":0.95}],"elapsedMs":41}\n'
        else
            printf '{"ok":true,"matched":true,"dryRun":false,"code":"ok","spokenReply":"So What by Miles Davis is playing on Spotify.","steps":[{"summary":"Check what is playing","command":"player info","confidence":0.95,"output":"So What — Miles Davis"}],"elapsedMs":812}\n'
        fi
        ;;
    two*)
        printf '{"ok":true,"matched":true,"dryRun":false,"code":"ok","spokenReply":"Done, two steps.","steps":[{"summary":"Turn on flashlight","command":"flashlight on","output":"On"},{"summary":"Lock the iPhone","command":"lock"}],"elapsedMs":1040}\n'
        ;;
    failstep*)
        printf '{"ok":true,"matched":true,"dryRun":false,"code":"ok","spokenReply":"Done.","steps":[{"summary":"Tap text","command":"screen tap Foo","output":"Error: Text not on screen"}],"elapsedMs":300}\n'
        ;;
    *)
        printf '{"ok":false,"matched":false,"dryRun":%s,"code":"no_match","error":"I could not match that to a RemoteCompanion command.","spokenReply":"I could not match that.","steps":[],"alternatives":[{"name":"Turn on flashlight","command":"flashlight on"},{"name":"Open Spotify","command":"open spotify"}],"elapsedMs":23}\n' "$([ "$dry" = "1" ] && echo true || echo false)"
        ;;
esac
'''


def load_chat_module():
    spec = importlib.util.spec_from_file_location("rc_chat_backend", SCRIPT_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def walk_ui(node, ids, scripts, problems):
    if isinstance(node, dict):
        if isinstance(node.get("id"), str):
            ids.append(node["id"])
        if node.get("type") == "script" and isinstance(node.get("src"), str):
            scripts.append(node["src"])
        for key, value in node.items():
            walk_ui(value, ids, scripts, problems)
    elif isinstance(node, list):
        for item in node:
            walk_ui(item, ids, scripts, problems)


class UIConfigTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(UI_PATH, "r", encoding="utf-8") as handle:
            cls.ui = json.load(handle)
        with open(INFO_PATH, "rb") as handle:
            cls.info = plistlib.load(handle)
        cls.ids = []
        cls.scripts = []
        cls.problems = []
        walk_ui(cls.ui, cls.ids, cls.scripts, cls.problems)

    def test_json_and_plist_are_valid(self):
        self.assertEqual(self.ui["bundleid"], "com.saihgupr.rcchat")
        self.assertEqual(self.info["bundleid"], self.ui["bundleid"])
        self.assertEqual(self.info["name"], "RC Assistant")
        self.assertEqual(self.problems, [])

    def test_ids_are_unique(self):
        duplicates = sorted({item for item in self.ids if self.ids.count(item) > 1})
        self.assertEqual(duplicates, [])

    def test_every_script_reference_exists(self):
        self.assertTrue(self.scripts)
        for rel in set(self.scripts):
            path = os.path.join(PACKAGE, rel)
            self.assertTrue(os.path.isfile(path), rel)
            if rel.endswith(".py"):
                self.assertTrue(os.access(path, os.X_OK), "%s is not executable" % rel)

    def test_ui_object_points_at_package(self):
        types = [obj["type"] for obj in self.info["objects"]]
        self.assertIn("alfred.workflow.userinterface.alfredui", types)
        self.assertIn("alfred.workflow.input.keyword", types)
        self.assertIn("alfred.workflow.trigger.external", types)
        ui_obj = next(obj for obj in self.info["objects"] if obj["type"] == "alfred.workflow.userinterface.alfredui")
        self.assertEqual(ui_obj["config"]["path"], "rcchat.alfredui")
        self.assertTrue(os.path.isdir(os.path.join(ROOT, ui_obj["config"]["path"])))
        keyword = next(obj for obj in self.info["objects"] if obj["type"] == "alfred.workflow.input.keyword")
        self.assertEqual(keyword["config"]["keyword"], "rcchat")

    def test_colours_used_are_defined(self):
        palette = set(self.ui.get("colours", {}))
        system_like = {
            "secondaryLabelColor", "tertiaryLabelColor", "labelColor",
            "systemRedColor", "systemOrangeColor", "systemYellowColor",
            "systemGreenColor", "systemBlueColor", "systemPurpleColor",
            "systemPinkColor", "systemTealColor", "systemIndigoColor",
            "systemGrayColor", "systemBrownColor", "systemMintColor", "systemCyanColor",
            "alfredSelectedResultTextColor", "alfredSelectedResultBackgroundColor",
        }

        def looks_like_colour(value):
            if not isinstance(value, str):
                return True
            if value.startswith("#") or value.startswith("rgb(") or value.startswith("hsv("):
                return True
            return value in palette or value in system_like

        bad = []

        def visit(node, parent_key=""):
            if isinstance(node, dict):
                for key, value in node.items():
                    if key in ("colour", "contenttintcolour", "background", "placeholdercolour", "bordercolour"):
                        values = value if isinstance(value, list) else [value]
                        for item in values:
                            if item is None:
                                continue
                            if not looks_like_colour(item):
                                bad.append((key, item))
                    elif key == "border" and isinstance(value, dict):
                        colour = value.get("colour")
                        if colour is not None and not looks_like_colour(colour):
                            bad.append(("border.colour", colour))
                    elif key == "colours":
                        continue
                    else:
                        visit(value, key)
            elif isinstance(node, list):
                for item in node:
                    visit(item, parent_key)

        visit(self.ui)
        self.assertEqual(bad, [])

    def test_buttons_do_not_mix_image_and_text(self):
        # Alfred UI centres an NSButton's image and title on top of each other,
        # so an icon and a label must live in separate components.
        bad = []

        def visit(node):
            if isinstance(node, dict):
                if node.get("type") == "button" and node.get("image") and str(node.get("text") or "").strip():
                    bad.append(node.get("id") or node.get("text"))
                for value in node.values():
                    visit(value)
            elif isinstance(node, list):
                for value in node:
                    visit(value)

        visit(self.ui)
        self.assertEqual(bad, [])

    def test_palette_is_monochrome(self):
        palette = self.ui.get("colours", {})
        self.assertTrue(palette)
        for name, value in palette.items():
            self.assertRegex(value, r"^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$", name)
            if name == "signal":
                self.assertEqual(value.upper(), "#30D158")
                continue
            red, green, blue = int(value[1:3], 16), int(value[3:5], 16), int(value[5:7], 16)
            self.assertLessEqual(max(red, green, blue) - min(red, green, blue), 10, "%s is not neutral graphite" % name)

    def test_clean_chat_controls(self):
        # Quick prompts, Preview mode and the idle Ready pill were removed.
        self.assertNotIn("quickpick", self.ids)
        self.assertNotIn("dryrun", self.ids)
        self.assertNotIn("statuspill", self.ids)
        self.assertNotIn("status", self.ids)

        def texts(node):
            if isinstance(node, dict):
                if node.get("type") == "label" and isinstance(node.get("text"), str):
                    yield node["text"]
                for value in node.values():
                    yield from texts(value)
            elif isinstance(node, list):
                for value in node:
                    yield from texts(value)

        labels = list(texts(self.ui))
        self.assertNotIn("QUICK PROMPTS", labels)
        self.assertNotIn("Preview mode", labels)
        self.assertNotIn("Ready", labels)

    def test_session_menu_deletes_selected_chat(self):
        # Context-menu actions do not receive cell data, so read the
        # dataview's selected row through the UI value placeholder instead.
        def find(node, want_id):
            if isinstance(node, dict):
                if node.get("id") == want_id:
                    return node
                for value in node.values():
                    found = find(value, want_id)
                    if found is not None:
                        return found
            elif isinstance(node, list):
                for value in node:
                    found = find(value, want_id)
                    if found is not None:
                        return found
            return None

        sessions = find(self.ui, "sessions")
        self.assertIsNotNone(sessions)
        self.assertEqual(len(sessions["menu"]), 1)
        self.assertEqual(sessions["menu"][0]["text"], "Delete chat")
        action = sessions["menu"][0]["action"]
        self.assertEqual(action["args"], ["delete", "{value:sessions.selected.uid}"])

    def test_window_is_modern_alfred_ui(self):
        window = self.ui["window"]
        self.assertEqual(window["appearance"], "dark")
        self.assertTrue(window["blur"])
        self.assertTrue(window["fullsizecontentview"])
        self.assertTrue(window["frameautosave"])
        self.assertEqual(window["toolbar"]["type"], "unifiedcompact")
        self.assertEqual(self.ui["pulse"]["intervalmode"], "regular")
        self.assertTrue(self.ui["debug"]["reloadshortcut"])
        self.assertEqual(self.ui["variablesconfig"]["query"]["src"], "args[0]")


class BackendTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="rc-chat-test-")
        self.fake = os.path.join(self.tmp, "fake-rc")
        with open(self.fake, "w", encoding="utf-8") as handle:
            handle.write(FAKE_RC)
        os.chmod(self.fake, 0o755)
        self.old_env = dict(os.environ)
        os.environ["RC_CHAT_STATE_DIR"] = os.path.join(self.tmp, "state")
        os.environ["RC_CHAT_BIN"] = self.fake
        self.chat = load_chat_module()

    def tearDown(self):
        os.environ.clear()
        os.environ.update(self.old_env)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def call(self, *args):
        return self.chat.dispatch(args[0], list(args[1:]))

    def write_state(self, state):
        with self.chat.state_lock():
            self.chat.save_state(state)

    def read_state(self):
        with self.chat.state_lock():
            return self.chat.load_state()

    def test_boot_and_every_update_id(self):
        with open(UI_PATH, "r", encoding="utf-8") as handle:
            ui = json.load(handle)
        ids = []
        scripts = []
        problems = []
        walk_ui(ui, ids, scripts, problems)
        known = set(ids) | DYNAMIC_IDS

        out = self.call("boot", "")
        self.assertIn("update", out)
        self.assertTrue(out["update"]["relayout"])
        self.assertEqual(out["update"]["ids"]["chattitle"]["text"], "New chat")
        self.assertEqual(out["update"]["ids"]["phase"]["text"], "")
        self.assertEqual(out["update"]["ids"]["sessions"]["data"]["src"], [])
        self.assertEqual(out["update"]["ids"]["activity"]["opacity"], 0.0)
        self.assertTrue(out["update"]["ids"]["send"]["enabled"])
        self.assertEqual(set(out["update"]["ids"]) - known, set())

        # Every JSON payload produced in the tests must target known ids.
        payloads = [out]
        for action, args in [
            ("begin", ["what's playing"]),
            ("ask", []),
            ("settings", []),
            ("setbin", [self.fake]),
            ("copy", []),
            ("reveal", []),
            ("new", []),
        ]:
            payload = self.call(action, *args)
            if payload:
                payloads.append(payload)
        for payload in payloads:
            self.assert_update_ids(payload, known)

    def assert_update_ids(self, payload, known):
        def visit(node):
            if isinstance(node, dict):
                if "update" in node and isinstance(node["update"], dict):
                    for key in node["update"].get("ids", {}):
                        self.assertIn(key, known, "unknown update id %r in %r" % (key, payload))
                for value in node.values():
                    visit(value)
            elif isinstance(node, list):
                for value in node:
                    visit(value)
        visit(payload)

    def test_boot_welcome_matches_static_ui(self):
        def find_id(node, want):
            if isinstance(node, dict):
                if node.get("id") == want:
                    return node
                for value in node.values():
                    found = find_id(value, want)
                    if found is not None:
                        return found
            elif isinstance(node, list):
                for value in node:
                    found = find_id(value, want)
                    if found is not None:
                        return found
            return None

        with open(UI_PATH, "r", encoding="utf-8") as handle:
            ui = json.load(handle)
        static_text = find_id(ui["window"], "transcript")["text"]
        boot_text = self.call("boot", "")["update"]["ids"]["transcript"]["text"]
        self.assertEqual(boot_text, static_text)
        self.assertIn("The RemoteCompanion Assistant", boot_text)
        self.assertIn("enabled actions and routines", boot_text)
        self.assertNotIn("Control your iPhone", boot_text)
        self.assertNotIn("Quick Prompt", boot_text)

    def test_full_conversation_flow(self):
        out = self.call("boot", "")
        self.assertEqual(out["update"]["ids"]["chattitle"]["text"], "New chat")
        self.assertEqual(out["update"]["ids"]["phase"]["text"], "")

        out = self.call("begin", "what's playing")
        ids = out["update"]["ids"]
        self.assertEqual(ids["chattitle"]["text"], "what's playing")
        self.assertEqual(ids["phase"]["text"], "Thinking… 0.0s")
        self.assertEqual(ids["activity"]["opacity"], 1.0)
        self.assertFalse(ids["send"]["enabled"])
        self.assertFalse(ids["newchat"]["enabled"])
        self.assertIn("what's playing", ids["transcript"]["text"])
        self.assertIn("Thinking…", ids["transcript"]["text"])
        self.assertEqual(ids["composer"]["text"], "")
        self.assertEqual(ids["sidecount"]["text"], "1 chat")
        self.assertEqual(len(ids["sessions"]["data"]["src"]), 1)

        pulse = self.call("pulse")
        self.assertIn("Thinking", pulse["update"]["ids"]["phase"]["text"])
        self.assertGreater(pulse["update"]["ids"]["activity"]["progress"], 0.0)

        out = self.call("ask")
        ids = out["update"]["ids"]
        self.assertEqual(ids["phase"]["text"], "")
        self.assertTrue(ids["send"]["enabled"])
        self.assertTrue(ids["newchat"]["enabled"])
        self.assertEqual(ids["activity"]["opacity"], 0.0)
        text = ids["transcript"]["text"]
        self.assertIn("**›  what's playing**", text)
        self.assertNotIn("> what's playing", text)
        self.assertIn("So What by Miles Davis", text)
        self.assertIn("✓ **Check what is playing**", text)
        self.assertIn("`player info`", text)
        self.assertIn("> So What — Miles Davis", text)
        self.assertNotIn("Thinking…", text)
        self.assertEqual(len(ids["sessions"]["data"]["src"]), 1)
        self.assertEqual(ids["sessions"]["select"], self.read_state()["active"])
        self.assertEqual(ids["chatmeta"]["text"], "2 messages")
        self.assertEqual(ids["statusdot"]["background"], "#30D158")
        self.assertEqual(ids["sendwrap"]["opacity"], 1.0)

        state = self.read_state()
        self.assertIsNone(state["pending"])
        self.assertEqual(len(state["conversations"][0]["messages"]), 2)
        self.assertEqual(state["conversations"][0]["messages"][1]["duration_ms"], 812)

    def test_multi_step_output_and_failed_step(self):
        self.call("boot", "")
        self.call("begin", "two steps")
        out = self.call("ask")
        text = out["update"]["ids"]["transcript"]["text"]
        self.assertIn("✓ **Turn on flashlight**", text)
        self.assertIn("> On", text)
        self.assertIn("✓ **Lock the iPhone**", text)

        self.call("begin", "failstep")
        out = self.call("ask")
        text = out["update"]["ids"]["transcript"]["text"]
        self.assertIn("✕ **Tap text**", text)
        self.assertIn("> Error: Text not on screen", text)
        # The phone answered, so the idle phase is clean.
        self.assertEqual(out["update"]["ids"]["phase"]["text"], "")

    def test_no_match_with_alternatives_and_escaping(self):
        self.call("boot", "")
        prompt = "**do** a `thing` _now_ <script>"
        self.call("begin", prompt)
        out = self.call("ask")
        text = out["update"]["ids"]["transcript"]["text"]
        self.assertIn("\\*\\*do\\*\\* a \\`thing\\` \\_now\\_ \\<script\\>", text)
        self.assertIn("I could not match that.", text)
        self.assertIn("**Other matches**", text)
        self.assertIn("- **Turn on flashlight**  `flashlight on`", text)

    def test_offline_transport_error_and_recovery(self):
        self.call("boot", "")
        self.call("begin", "offline now")
        out = self.call("ask")
        ids = out["update"]["ids"]
        text = ids["transcript"]["text"]
        self.assertIn("**Can't reach the iPhone**", text)
        self.assertIn("Cannot connect to iPhone", text)
        self.assertEqual(ids["phase"]["text"], "Can't reach iPhone")
        self.assertEqual(ids["statusdot"]["background"], "#7C7C84")
        self.assertEqual(ids["activity"]["opacity"], 0.0)
        self.assertIsNone(self.read_state()["pending"])

        self.call("begin", "what's playing")
        out = self.call("ask")
        ids = out["update"]["ids"]
        self.assertEqual(ids["phase"]["text"], "")
        self.assertEqual(ids["statusdot"]["background"], "#30D158")
        self.assertIn("So What by Miles Davis", ids["transcript"]["text"])

    def test_double_send_is_ignored_while_pending(self):
        self.call("boot", "")
        first = self.call("begin", "what's playing")
        self.assertFalse(first["update"]["ids"]["send"]["enabled"])
        second = self.call("begin", "open spotify")
        ids = second["update"]["ids"]
        self.assertIn("Still working", ids["phase"]["text"])
        # The composer text is left untouched by a refused send.
        self.assertNotIn("composer", ids)
        state = self.read_state()
        self.assertEqual(len(state["conversations"]), 1)
        self.assertEqual(state["pending"]["prompt"], "what's playing")

        # New chat and switching are refused too.
        refused_new = self.call("new")
        self.assertTrue(refused_new["update"]["ids"]["send"]["enabled"] is False)
        refused_select = self.call("select", "c_missing")
        self.assertIn("Thinking…", refused_select["update"]["ids"]["transcript"]["text"])

        out = self.call("ask")
        self.assertTrue(out["update"]["ids"]["send"]["enabled"])
        state = self.read_state()
        self.assertEqual(len(state["conversations"][0]["messages"]), 2)

    def test_new_select_delete_conversations(self):
        self.call("boot", "")
        self.call("begin", "what's playing")
        self.call("ask")
        first = self.read_state()["active"]

        out = self.call("new")
        ids = out["update"]["ids"]
        self.assertEqual(ids["chattitle"]["text"], "New chat")
        self.assertEqual(ids["sessions"]["select"], "")
        self.assertEqual(ids["composer"]["text"], "")
        self.assertIn("Welcome to RC Assistant", ids["transcript"]["text"])

        self.call("begin", "two steps")
        self.call("ask")
        second = self.read_state()["active"]
        self.assertNotEqual(first, second)
        state = self.read_state()
        self.assertEqual(len(state["conversations"]), 2)
        rows = self.call("select", first)["update"]["ids"]["sessions"]["data"]["src"]
        by_uid = {row["uid"]: row for row in rows}
        self.assertEqual(set(by_uid), {first, second})
        self.assertEqual(by_uid[first]["sessiontitle.colour"], "#F5F5F7")
        self.assertEqual(by_uid[second]["sessiontitle.colour"], "#A1A1AA")
        self.assertEqual(rows[0]["uid"], second)

        out = self.call("select", first)
        self.assertEqual(out["update"]["ids"]["chattitle"]["text"], "what's playing")
        self.assertIn("So What by Miles Davis", out["update"]["ids"]["transcript"]["text"])

        out = self.call("select", "c_missing")
        self.assertEqual(self.read_state()["active"], first)

        out = self.call("delete", first)
        ids = out["update"]["ids"]
        self.assertEqual(len(ids["sessions"]["data"]["src"]), 1)
        self.assertNotEqual(ids["chattitle"]["text"], "what's playing")
        self.assertEqual(ids["chattitle"]["text"], "two steps")
        state = self.read_state()
        self.assertEqual(len(state["conversations"]), 1)

        out = self.call("delete", second)
        self.assertEqual(out["update"]["ids"]["chattitle"]["text"], "New chat")
        self.assertEqual(out["update"]["ids"]["sessions"]["data"]["src"], [])
        self.assertEqual(out["update"]["ids"]["sidecount"]["text"], "0 chats")
        self.assertIn("Welcome to RC Assistant", out["update"]["ids"]["transcript"]["text"])

    def test_empty_send_is_ignored(self):
        self.call("boot", "")
        before = self.read_state()
        self.assertEqual(self.call("begin", "  "), {})
        self.assertEqual(self.read_state(), before)
        self.assertIsNone(self.call("ask"))

    def test_boot_with_query_auto_sends(self):
        out = self.call("boot", "what's playing")
        ids = out["update"]["ids"]
        self.assertEqual(ids["phase"]["text"], "Thinking… 0.0s")
        self.assertEqual(ids["activity"]["opacity"], 1.0)
        self.assertEqual(ids["chattitle"]["text"], "what's playing")
        self.assertIn("Thinking…", ids["transcript"]["text"])
        self.assertEqual(ids["composer"]["text"], "")
        state = self.read_state()
        self.assertIsNotNone(state["pending"])
        self.assertEqual(len(state["conversations"]), 1)

        out = self.call("ask")
        ids = out["update"]["ids"]
        self.assertIn("So What by Miles Davis", ids["transcript"]["text"])
        self.assertEqual(ids["phase"]["text"], "")
        self.assertEqual(ids["activity"]["opacity"], 0.0)

    def test_stale_pending_is_recovered_by_pulse(self):
        self.call("boot", "")
        self.call("begin", "what's playing")
        state = self.read_state()
        state["pending"]["since"] = time.time() - 100
        self.write_state(state)

        out = self.call("pulse")
        ids = out["update"]["ids"]
        self.assertEqual(ids["phase"]["text"], "Can't reach iPhone")
        self.assertEqual(ids["statusdot"]["background"], "#7C7C84")
        self.assertEqual(ids["activity"]["opacity"], 0.0)
        self.assertIn("The request timed out", ids["transcript"]["text"])
        self.assertIsNone(self.read_state()["pending"])
        # The late ask finds no matching request and returns no update.
        self.assertIsNone(self.call("ask"))

    def test_copy_reveal_and_empty_pulse(self):
        self.call("boot", "")
        self.assertEqual(self.call("pulse"), {})

        out = self.call("copy")
        self.assertEqual(out["copy"]["type"], "text")
        self.assertIn("Welcome to RC Assistant", out["copy"]["src"])
        self.assertEqual(out["update"]["ids"]["phase"]["text"], "Transcript copied to clipboard")

        self.call("begin", "what's playing")
        self.call("ask")
        out = self.call("copy")
        self.assertIn("So What by Miles Davis", out["copy"]["src"])

        out = self.call("reveal")
        self.assertEqual(out["open"]["type"], "file")
        self.assertEqual(out["open"]["src"], os.path.join(self.tmp, "state"))

    def test_settings_sheet_and_saving_bin(self):
        out = self.call("settings")
        sheet = out["sheet"]
        self.assertEqual(sheet["id"], "settingssheet")
        self.assertTrue(sheet["closeonescape"])
        root = sheet["root"]
        self.assertEqual(root["constraints"]["size"]["width"], 480)
        ids = []
        scripts = []
        problems = []
        walk_ui(root, ids, scripts, problems)
        self.assertEqual(sorted(set(ids)), ["binstatus", "rcbin", "savebin"])
        self.assertTrue(set(scripts) <= {"scripts/chat.py"})

        def visit(node):
            if isinstance(node, dict):
                if node.get("type") == "button" and node.get("image") and str(node.get("text") or "").strip():
                    self.fail("sheet button mixes icon and text: %r" % node.get("text"))
                for value in node.values():
                    visit(value)
            elif isinstance(node, list):
                for value in node:
                    visit(value)

        visit(root)

        # Invalid path reports inside the sheet and leaves the setting alone.
        out = self.call("setbin", "/no/such/rc")
        self.assertNotIn("sheet", out)
        self.assertIn("Not an executable", out["update"]["ids"]["binstatus"]["text"])
        self.assertEqual(self.read_state()["rc_bin"], self.chat.default_rc_bin())

        # Empty path is rejected too.
        out = self.call("setbin", "")
        self.assertIn("Not an executable", out["update"]["ids"]["binstatus"]["text"])

        # A valid path is saved and closes the sheet.
        out = self.call("setbin", self.fake)
        self.assertEqual(out["sheet"]["close"], "settingssheet")
        self.assertEqual(out["update"]["ids"]["binstatus"]["text"], "Saved")
        self.assertEqual(self.read_state()["rc_bin"], self.fake)
        self.assertEqual(out["update"]["ids"]["chatsub"]["text"], "fake-rc")
        self.assertEqual(out["update"]["ids"]["devicebtn"]["text"], "fake-rc")

        # The saved path is used for the next request.
        self.call("begin", "what's playing")
        out = self.call("ask")
        self.assertIn("So What by Miles Davis", out["update"]["ids"]["transcript"]["text"])

    def test_missing_rc_binary_is_reported(self):
        os.environ["RC_CHAT_BIN"] = os.path.join(self.tmp, "missing-rc")
        self.call("boot", "")
        self.call("begin", "what's playing")
        out = self.call("ask")
        ids = out["update"]["ids"]
        self.assertEqual(ids["phase"]["text"], "Can't reach iPhone")
        self.assertEqual(ids["statusdot"]["background"], "#7C7C84")
        self.assertIn("**Can't reach the iPhone**", ids["transcript"]["text"])
        self.assertIn("missing-rc", ids["transcript"]["text"])

    def test_corrupt_state_and_non_json_rc_output(self):
        with self.chat.state_lock():
            with open(self.chat.state_path(), "w", encoding="utf-8") as handle:
                handle.write("{not json")
        out = self.call("boot", "")
        self.assertEqual(out["update"]["ids"]["chattitle"]["text"], "New chat")

        with open(self.fake, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/bash\necho 'not json at all'\n")
        os.chmod(self.fake, 0o755)
        self.call("begin", "what's playing")
        out = self.call("ask")
        self.assertEqual(out["update"]["ids"]["phase"]["text"], "Can't reach iPhone")
        self.assertIn("not json at all", out["update"]["ids"]["transcript"]["text"])

    def test_filter_and_device_menu(self):
        self.call("boot", "")
        self.call("begin", "what's playing")
        self.call("ask")
        self.call("new")
        self.call("begin", "two steps")
        self.call("ask")

        out = self.call("filter", "Miles")
        ids = out["update"]["ids"]
        self.assertEqual(len(ids["sessions"]["data"]["src"]), 1)
        self.assertEqual(ids["sidecount"]["text"], "1 match")
        self.assertEqual(ids["filterclear"]["opacity"], 1.0)

        out = self.call("filter", "")
        ids = out["update"]["ids"]
        self.assertEqual(len(ids["sessions"]["data"]["src"]), 2)
        self.assertEqual(ids["sidecount"]["text"], "2 chats")
        self.assertEqual(ids["filterclear"]["opacity"], 0.0)

        menu_out = self.call("devicemenu")
        self.assertEqual(menu_out["popupmenu"]["src"], "devicebtn")
        self.assertTrue(any(item.get("text") == "Settings…" for item in menu_out["popupmenu"]["menu"]))

        ipad_fake = os.path.join(self.tmp, "rc-ipad")
        with open(ipad_fake, "w", encoding="utf-8") as handle:
            handle.write(FAKE_RC)
        os.chmod(ipad_fake, 0o755)
        sw = self.call("setdevice", ipad_fake)
        ids = sw["update"]["ids"]
        self.assertEqual(ids["devicebtn"]["text"], "iPad")
        self.assertEqual(ids["chatsub"]["text"], "iPad · rc-ipad")
        self.assertEqual(ids["composer"]["placeholder"], "Ask your iPad…")
        self.assertEqual(ids["phase"]["text"], "Switched to iPad")

        bad = self.call("setdevice", "/no/such/device")
        self.assertIn("Not an executable", bad["update"]["ids"]["phase"]["text"])

        # Confirm ask() actually executes the saved rc_bin when RC_CHAT_BIN is unset.
        os.environ.pop("RC_CHAT_BIN", None)
        with open(ipad_fake, "w", encoding="utf-8") as handle:
            handle.write('#!/bin/bash\nprintf \'{"ok":true,"spokenReply":"Answered from iPad","steps":[],"elapsedMs":42}\\n\'\n')
        os.chmod(ipad_fake, 0o755)
        self.call("setdevice", ipad_fake)
        self.call("begin", "ping")
        out = self.call("ask")
        self.assertIn("Answered from iPad", out["update"]["ids"]["transcript"]["text"])

    def test_rc_mark_asset_exists(self):
        mark = os.path.join(PACKAGE, "resources", "rc-mark.png")
        self.assertTrue(os.path.isfile(mark))

    def test_remote_command_display_and_player_json(self):
        step = {
            "summary": "Check what is playing on iPad",
            "matchedTarget": "iPad",
            "command": "rc-run-sync 3AFA79A3-DBF7-42E9-9074-D852C0743BBF player info",
            "output": '{"addons":["music"],"app":"YouTube","artist":"","playing":true,"state":"Playing","title":"","url":""}',
        }
        rendered = "\n".join(self.chat.step_lines(step, reply="Check what is playing on iPad"))
        self.assertIn("`player info on iPad`", rendered)
        self.assertNotIn("3AFA79A3", rendered)
        self.assertIn("> Playing on YouTube", rendered)
        self.assertNotIn('"addons"', rendered)

        msg = {
            "role": "assistant",
            "ts": time.time(),
            "ok": True,
            "reply": "Nothing is playing",
            "steps": [step],
            "duration_ms": 100,
        }
        md = self.chat.assistant_markdown(msg)
        self.assertIn("Playing on YouTube", md)
        self.assertNotIn("Nothing is playing", md)
        self.assertNotIn("> Playing on YouTube", md)

    def test_inline_device_routing_phrases(self):
        ipad_fake = os.path.join(self.tmp, "rc-ipad")
        with open(ipad_fake, "w", encoding="utf-8") as handle:
            handle.write('#!/bin/bash\nprintf \'{"ok":true,"spokenReply":"Playing on YouTube","steps":[{"summary":"Check what is playing","command":"player info"}],"elapsedMs":50}\\n\'\n')
        os.chmod(ipad_fake, 0o755)
        state = {"rc_bin": "/usr/local/bin/rc"}
        orig_avail = self.chat.available_devices
        self.chat.available_devices = lambda _s: [self.fake, ipad_fake]
        try:
            # Make self.fake identify as iPhone by path name check using explicit wrapper.
            iphone_fake = os.path.join(self.tmp, "rc")
            with open(iphone_fake, "w", encoding="utf-8") as handle:
                handle.write(FAKE_RC)
            os.chmod(iphone_fake, 0o755)
            self.chat.available_devices = lambda _s: [iphone_fake, ipad_fake]

            self.assertEqual(
                self.chat.resolve_prompt_target("what's playing on ipad?", state),
                ("what's playing", ipad_fake, "iPad"),
            )
            self.assertEqual(
                self.chat.resolve_prompt_target("pause on the iphone", {"rc_bin": ipad_fake}),
                ("pause", iphone_fake, "iPhone"),
            )
            self.assertEqual(
                self.chat.resolve_prompt_target("turn on iphone", state)[0],
                "turn on iphone",
            )
            self.assertEqual(
                self.chat.resolve_prompt_target("transfer playback to ipad", state)[0],
                "transfer playback to ipad",
            )
            self.assertEqual(
                self.chat.resolve_prompt_target("pause on desk ipad", state)[0],
                "pause on desk ipad",
            )
        finally:
            self.chat.available_devices = orig_avail

    def test_prompt_history_navigation(self):
        self.call("boot", "")
        # Empty history is a no-op.
        self.assertEqual(self.call("histprev", "draft"), {})
        self.assertEqual(self.call("histnext", "draft"), {})

        self.call("begin", "first")
        self.call("ask")
        self.call("begin", "second")
        self.call("ask")
        self.call("begin", "second")  # consecutive duplicate collapsed
        self.call("ask")
        self.call("new")
        self.call("begin", "third")
        self.call("ask")

        # ↑ stashes draft and recalls newest across chats.
        out = self.call("histprev", "unsent draft")
        self.assertEqual(out["update"]["ids"]["composer"]["text"], "third")
        self.assertEqual(out["update"]["ids"]["phase"]["text"], "History 3/3")

        out = self.call("histprev", "third")
        self.assertEqual(out["update"]["ids"]["composer"]["text"], "second")
        self.assertEqual(out["update"]["ids"]["phase"]["text"], "History 2/3")

        out = self.call("histprev", "second")
        self.assertEqual(out["update"]["ids"]["composer"]["text"], "first")
        self.assertEqual(out["update"]["ids"]["phase"]["text"], "History 1/3")

        # Clamps at oldest entry.
        out = self.call("histprev", "first")
        self.assertEqual(out["update"]["ids"]["composer"]["text"], "first")

        # ↓ walks forward and restores the stashed draft past newest.
        out = self.call("histnext", "first")
        self.assertEqual(out["update"]["ids"]["composer"]["text"], "second")
        out = self.call("histnext", "second")
        self.assertEqual(out["update"]["ids"]["composer"]["text"], "third")
        out = self.call("histnext", "third")
        self.assertEqual(out["update"]["ids"]["composer"]["text"], "unsent draft")
        self.assertEqual(out["update"]["ids"]["phase"]["text"], "")

        # ↓ with no active history browse is a no-op.
        self.assertEqual(self.call("histnext", "unsent draft"), {})

        # Multi-line live draft leaves ↑ alone.
        self.assertEqual(self.call("histprev", "line 1\nline 2"), {})

        # Sending resets history cursor.
        self.call("histprev", "abc")
        self.call("begin", "fourth")
        self.assertIsNone(self.read_state()["hist_idx"])
        self.assertEqual(self.read_state()["hist_stash"], "")

    def test_unknown_action_and_long_title(self):
        self.assertEqual(self.call("nonsense"), {})
        out = self.call("boot", "")
        self.assertEqual(out["update"]["ids"]["chattitle"]["text"], "New chat")
        prompt = "a" * 80
        out = self.call("begin", prompt)
        title = out["update"]["ids"]["chattitle"]["text"]
        self.assertTrue(title.endswith("…"))
        self.assertLessEqual(len(title), 30)


if __name__ == "__main__":
    unittest.main(verbosity=2)
