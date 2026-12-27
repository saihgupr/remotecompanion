#!/usr/bin/env python3
"""Offline checks for rc-mcp: starts the server, speaks MCP over its stdin, and checks the tools and
rc_help. No phone is contacted: no RC_PHONES is set, and nothing here asks for device state.

Run it with:  python3 test_rc_mcp.py
"""

import json
import os
import select
import subprocess
import sys

import rc_mcp  # in this folder: the module itself, for the checks that never start the server

HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = os.path.join(HERE, "rc_mcp.py")
TIMEOUT = 20

NEW_TOOLS = ["rc_help", "rc_state", "rc_trigger", "rc_rule", "rc_config", "rc_sequence", "rc_deeplink",
             "rc_dev", "rc_testkit", "rc_addon", "screen", "press"]


class Server:
    """The server as a subprocess, one JSON message per line"""

    def __init__(self):
        env = dict(os.environ)
        for name in ("RC_PHONES", "RC_SSH_KEY", "RC_SSH_USER", "RC_SSH_PORT"):
            env.pop(name, None)
        self.proc = subprocess.Popen([sys.executable, SERVER], stdin=subprocess.PIPE,
                                     stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                     bufsize=0, env=env)
        self.next_id = 0

    def send(self, method, params=None):
        self.next_id += 1
        message = {"jsonrpc": "2.0", "id": self.next_id, "method": method}
        if params is not None:
            message["params"] = params
        self.proc.stdin.write((json.dumps(message) + "\n").encode("utf-8"))
        self.proc.stdin.flush()
        return self.read()

    def read(self):
        ready, _, _ = select.select([self.proc.stdout], [], [], TIMEOUT)
        if not ready:
            raise AssertionError("the server didn't answer within %d s" % TIMEOUT)
        line = self.proc.stdout.readline()
        if not line:
            raise AssertionError("the server closed its output: %s" % self.proc.stderr.read().decode("utf-8", "replace"))
        return json.loads(line.decode("utf-8"))

    def tool(self, name, arguments=None):
        reply = self.send("tools/call", {"name": name, "arguments": arguments or {}})
        result = reply.get("result") or {}
        text = "\n".join(part.get("text", "") for part in result.get("content") or [] if part.get("type") == "text")
        return text, bool(result.get("isError"))

    def close(self):
        try:
            self.proc.stdin.close()
        except OSError:
            pass
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            self.proc.wait()


def main():
    server = Server()
    checks = 0
    try:
        # 1. It speaks MCP, and its instructions say commands first
        info = (server.send("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                                           "clientInfo": {"name": "test_rc_mcp", "version": "1"}})
                .get("result") or {})
        assert info.get("serverInfo", {}).get("name") == "rc-mcp", "initialize didn't name the server"
        instructions = info.get("instructions") or ""
        assert "rc_command" in instructions, "the instructions should say to use rc_command"
        assert "rc_help" in instructions, "the instructions should say to call rc_help when unsure"
        assert "screen" in instructions, "the instructions should say to see the screen with screen first"
        checks += 1

        # 2. tools/list has the new tools, with the schemas they need
        tools = (server.send("tools/list", {}).get("result") or {}).get("tools") or []
        by_name = {tool["name"]: tool for tool in tools}
        assert len(tools) == 24, "tools/list should have 24 tools (got %d)" % len(tools)
        missing = [name for name in NEW_TOOLS if name not in by_name]
        assert not missing, "tools/list is missing %s" % ", ".join(missing)
        for name in NEW_TOOLS:
            assert by_name[name].get("description"), "%s has no description" % name
        assert "phone" not in by_name["rc_help"]["inputSchema"]["properties"], "rc_help shouldn't take a phone"
        assert "phone" not in by_name["rc_sequence"]["inputSchema"]["properties"], "rc_sequence shouldn't take a phone"
        assert by_name["rc_command"]["inputSchema"]["required"] == ["command"], "rc_command should require command"
        assert "enum" in by_name["rc_trigger"]["inputSchema"]["properties"]["action"], "rc_trigger action needs an enum"
        screen = by_name["screen"]["inputSchema"]["properties"]
        assert sorted(screen["format"].get("enum") or []) == ["json", "list", "outline"], \
            "screen format enum is %s" % screen["format"].get("enum")
        assert "ocr" in screen, "screen should take ocr"
        assert by_name["press"]["inputSchema"]["required"] == ["target"], "press should require target"
        assert "save" in by_name["rc_rule"]["inputSchema"]["properties"]["action"]["enum"], \
            "rc_rule action should include save"
        assert "set" in by_name["rc_config"]["inputSchema"]["properties"]["action"]["enum"], \
            "rc_config action should include set"
        testkit = by_name["rc_testkit"]["inputSchema"]["properties"]
        for action in ("capture", "replay"):
            assert action in testkit["action"].get("enum", []), \
                "rc_testkit should offer %s" % action
        for argument in ("on", "sequence", "execute", "confirm", "settle", "jitter"):
            assert argument in testkit, "rc_testkit is missing the %s argument" % argument
        checks += 1

        # 2b. The six touch tools are one gesture tool, with a kind enum and its points checked first
        assert "gesture" in by_name, "tools/list is missing gesture"
        assert by_name["gesture"].get("description"), "gesture has no description"
        old = [name for name in ("tap", "hold", "swipe", "drag", "two_finger_swipe", "pinch") if name in by_name]
        assert not old, "the touch tools should be merged into gesture, but %s are still there" % ", ".join(old)
        kinds = by_name["gesture"]["inputSchema"]["properties"]["kind"].get("enum") or []
        assert sorted(kinds) == sorted(["tap", "hold", "swipe", "drag", "two_finger_swipe", "pinch"]), \
            "gesture kind enum is %s" % kinds
        assert by_name["gesture"]["inputSchema"]["required"] == ["kind"], "gesture should require kind"
        text, failed = server.tool("gesture", {"kind": "swipe"})
        assert failed, "a gesture with no points should fail:\n%s" % text
        assert text == "kind=swipe needs x1, y1, x2, y2.", "a gesture with no points should name them:\n%s" % text
        checks += 1

        # 2c. The debugging tools check their arguments before a phone is contacted
        for name, arguments, expected in (
                ("rc_dev", {}, "logs, runs, history, file, screenshot"),
                ("rc_testkit", {"action": "bogus"}, "info, probe"),
                ("rc_testkit", {"action": "capture"}, "capture needs on"),
                ("rc_testkit", {"action": "replay"}, "replay needs sequence"),
                ("rc_testkit", {"action": "replay", "sequence": "vU@0", "execute": True},
                 "confirm: true"),
                ("rc_testkit", {"action": "replay", "sequence": "vP@0 ^P@100"},
                 "confirm: true"),
                ("rc_addon", {"action": "validate"}, "validate needs file"),
                ("rc_rule", {}, "list, get, save, delete or enable"),
                ("rc_rule", {"action": "get"}, "This needs a rule id"),
                ("rc_rule", {"action": "save", "id": "trigger_wifi_on",
                             "rule": {"ruleWhen": "trigger_wifi_on", "actions": ["play"], "enabled": True}},
                 "starts with 'rule_'"),
                ("rc_rule", {"action": "save", "id": "rule_x",
                             "rule": {"ruleWhen": "trigger_wifi_on", "actions": [], "enabled": True}},
                 "non-empty actions"),
                ("rc_rule", {"action": "save", "id": "rule_x", "create": True,
                             "rule": {"ruleWhen": "trigger_wifi_on", "actions": ["play"]}},
                 "needs enabled"),
                ("rc_rule", {"action": "save", "id": "rule_x",
                             "rule": {"actions": ["play"], "enabled": True}},
                 "ruleWhen is missing"),
                ("rc_rule", {"action": "enable", "id": "rule_x"}, "enabled: true or false"),
                ("screen", {"format": "bogus"}, "format must be outline, list or json"),
                ("press", {}, "Give the element to press"),
                ("rc_config", {"action": "set", "value": "x"}, "set needs key")):
            text, failed = server.tool(name, arguments)
            assert failed, "%s%s should fail offline:\n%s" % (name, arguments, text)
            assert expected in text, "%s should say %r:\n%s" % (name, expected, text)
            assert "No phones set up" not in text, "%s reached the phone lookup first:\n%s" % (name, text)
        checks += 1

        # 3. rc_help with no query: categories and the useful explicit setters, offline
        text, failed = server.tool("rc_help")
        assert not failed, "rc_help failed: %s" % text
        for expected in ("by category", "Most useful", "wifi on", "wifi off", "airplane on",
                         "low power on", "dnd on", "focus on <name>", "appearance dark"):
            assert expected in text, "rc_help should mention %r:\n%s" % (expected, text)
        checks += 1

        # 4. rc_help with words finds the command and its example
        text, failed = server.tool("rc_help", {"query": "wifi"})
        assert not failed, "rc_help wifi failed: %s" % text
        assert "wifi on" in text, "rc_help wifi should show wifi on:\n%s" % text
        assert "e.g." in text, "rc_help should show examples:\n%s" % text
        checks += 1

        # 5. An unknown word gets the closest commands instead of silence
        text, failed = server.tool("rc_help", {"query": "wiffi"})
        assert not failed, "rc_help wiffi failed: %s" % text
        assert "Closest" in text, "rc_help should suggest the closest commands:\n%s" % text
        checks += 1

        # 6. rc_sequence checks a sequence offline: good is OK, a typo names the closest command
        text, failed = server.tool("rc_sequence", {"action": "validate",
                                                   "sequence": ["play", "delay 2", "volume 30"]})
        assert not failed, "a good sequence failed: %s" % text
        assert text.startswith("OK: 3 actions"), "good sequence should be OK:\n%s" % text
        text, failed = server.tool("rc_sequence", {"action": "validate",
                                                   "sequence": ["wifi onn", {"type": "if"}]})
        assert failed, "a bad sequence should be an error:\n%s" % text
        assert "conditionKey" in text, "a bare if should need conditionKey:\n%s" % text
        assert "wifi on" in text, "a typo should suggest the closest command:\n%s" % text
        checks += 1

        # 6b. Brightness: reading, status and steps pass; an out-of-range step is named
        text, failed = server.tool("rc_sequence", {"action": "validate",
                                                   "sequence": ["brightness", "brightness status", "brightness up",
                                                                "brightness up 20", "brightness down 15"]})
        assert not failed, "good brightness actions failed: %s" % text
        text, failed = server.tool("rc_sequence", {"action": "validate", "sequence": ["brightness up 101"]})
        assert failed, "an out-of-range brightness step should fail:\n%s" % text
        assert "1 to 100" in text, "the step error should name its range:\n%s" % text
        checks += 1

        # 7. The server doesn't need a phone for help, and it stops cleanly
        text, failed = server.tool("rc_help", {"query": "trigger"})
        assert not failed and "trigger:" in text, "rc_help trigger should show trigger:<id>:\n%s" % text
        checks += 1

        # 8. The command index is clean: one row per command, and every row filled in
        with open(os.path.join(HERE, "rc_commands.json"), "r", encoding="utf-8") as f:
            rows = json.load(f)
        names = [row.get("command") for row in rows]
        assert all(names), "every row in rc_commands.json needs a command"
        duplicates = sorted({name for name in names if names.count(name) > 1})
        assert not duplicates, "duplicate command keys in rc_commands.json: %s" % ", ".join(duplicates)
        for row in rows:
            for field in ("description", "category", "example"):
                assert row.get(field), "%s has no %s" % (row.get("command"), field)
        checks += 1

        # 9. quoted() makes a double-quoted shell argument, escaping its own quotes and backslashes
        assert rc_mcp.quoted('a "b" c\\d') == '"a \\"b\\" c\\\\d"', \
            "quoted should escape quotes and backslashes: %r" % rc_mcp.quoted('a "b" c\\d')
        assert rc_mcp.quoted("a\nb") == '"a b"', "quoted should keep a newline on one line"
        checks += 1

        # 10. rc_command reports a failed command as an error, and still hints when nothing was said
        saved_phones = os.environ.get("RC_PHONES")
        os.environ["RC_PHONES"] = "test=127.0.0.1"
        real_ssh = rc_mcp.ssh

        def fake_ssh(code, out, err):
            return lambda phone, command, timeout=60: (code, out, err)

        try:
            rc_mcp.ssh = fake_ssh(1, "", "No such command: nope")
            try:
                rc_mcp.t_rc_command({"command": "nope"})
            except rc_mcp.ToolError as e:
                assert str(e) == "No such command: nope", "a failing command should raise with its output: %s" % e
            else:
                raise AssertionError("t_rc_command should raise when ssh exits non-zero")
            rc_mcp.ssh = fake_ssh(1, "", "")
            try:
                rc_mcp.t_rc_command({"command": "nope"})
            except rc_mcp.ToolError as e:
                assert str(e) == "Failed (exit 1)", "a silent failure should name the exit status: %s" % e
            else:
                raise AssertionError("t_rc_command should raise when ssh exits non-zero with no output")
            rc_mcp.ssh = fake_ssh(0, "", "")
            text = rc_mcp.t_rc_command({"command": "quiet"})
            assert text.startswith("(no reply"), "an empty success should still hint: %s" % text
            rc_mcp.ssh = fake_ssh(0, "WiFi ON", "")
            assert rc_mcp.t_rc_command({"command": "wifi status"}) == "WiFi ON", \
                "a successful command should return its reply"
        finally:
            rc_mcp.ssh = real_ssh
            if saved_phones is None:
                os.environ.pop("RC_PHONES", None)
            else:
                os.environ["RC_PHONES"] = saved_phones
        checks += 1

        # 10b. screen and press call rc-screen directly (fast snapshot, no screenshot), offline
        saved_phones = os.environ.get("RC_PHONES")
        os.environ["RC_PHONES"] = "test=127.0.0.1"
        real_ssh = rc_mcp.ssh
        commands = []

        def fake_screen_ssh(code, out, err):
            def run(phone, command, timeout=60):
                commands.append(command)
                return (code, out, err)
            return run

        try:
            rc_mcp.ssh = fake_screen_ssh(0, "RC › Settings   [com.apple.Preferences]", "")
            text = rc_mcp.t_screen({})
            assert text.startswith("RC › Settings"), "screen should return rc-screen's outline: %s" % text
            assert commands[-1] == "rc-screen --outline --no-ocr", commands[-1]
            rc_mcp.t_screen({"format": "list", "ocr": True})
            assert commands[-1] == "rc-screen", "list with ocr should call rc-screen bare: %s" % commands[-1]
            rc_mcp.t_screen({"format": "json"})
            assert commands[-1] == "rc-screen --json --no-ocr", commands[-1]
            rc_mcp.ssh = fake_screen_ssh(0, 'Pressed 1. button "Back"', "")
            assert rc_mcp.t_press({"target": "#1"}).startswith("Pressed"), "press should return its reply"
            assert commands[-1] == "rc-screen press '#1'", commands[-1]
            rc_mcp.ssh = fake_screen_ssh(127, "zsh: command not found: rc-screen", "")
            try:
                rc_mcp.t_screen({})
            except rc_mcp.ToolError as e:
                assert "rc-screen isn't installed" in str(e), str(e)
            else:
                raise AssertionError("a phone without rc-screen should say so")
        finally:
            rc_mcp.ssh = real_ssh
            if saved_phones is None:
                os.environ.pop("RC_PHONES", None)
            else:
                os.environ["RC_PHONES"] = saved_phones
        checks += 1

        # 11. rc_testkit capture/replay map to the Test Kit endpoints, offline
        saved_phones = os.environ.get("RC_PHONES")
        os.environ["RC_PHONES"] = "test=127.0.0.1"
        real_web = rc_mcp.web
        calls = []

        def fake_web(phone, path, body=None, timeout=40, seconds=None):
            calls.append((phone, path, body))
            if path.startswith("/api/testkit/capture"):
                return {"capture": path.endswith("on=1")}
            return {"sent": "vU@0 vD@7", "fired": ["volume_up_hold@120"],
                    "capture": "capture=1" in path}

        rc_mcp.web = fake_web
        try:
            text = rc_mcp.t_rc_testkit({"action": "capture", "on": True})
            assert "Capture is on" in text, "capture on should say so: %s" % text
            assert calls[-1][1] == "/api/testkit/capture?on=1", calls[-1][1]
            assert calls[-1][2] == "", "capture should POST an empty body"

            text = rc_mcp.t_rc_testkit({"action": "capture", "on": False})
            assert "Capture is off" in text, "capture off should say so: %s" % text
            assert calls[-1][1] == "/api/testkit/capture?on=0", calls[-1][1]

            text = rc_mcp.t_rc_testkit({"action": "replay", "sequence": "vU@0 vD@7",
                                        "settle": 2000, "jitter": 5, "execute": True,
                                        "confirm": True})
            assert "ran the trigger actions" in text and "volume_up_hold@120" in text, text
            assert "also reached iOS" in text, text
            assert calls[-1][1] == "/api/testkit/replay?capture=0&settle=2000&jitter=5", calls[-1][1]
            assert calls[-1][2] == "vU@0 vD@7", "replay should send the sequence as the body"

            text = rc_mcp.t_rc_testkit({"action": "replay", "sequence": "vU@0"})
            assert "trigger actions were captured" in text, text
            assert "still reached iOS" in text, text
            assert calls[-1][1] == "/api/testkit/replay?capture=1&settle=1500&jitter=0", calls[-1][1]

            text = rc_mcp.t_rc_testkit({"action": "replay", "sequence": "vP@0 ^P@100",
                                        "confirm": True})
            assert "still reached iOS" in text, text
            assert calls[-1][1] == "/api/testkit/replay?capture=1&settle=1500&jitter=0", calls[-1][1]
        finally:
            rc_mcp.web = real_web
            if saved_phones is None:
                os.environ.pop("RC_PHONES", None)
            else:
                os.environ["RC_PHONES"] = saved_phones
        checks += 1

        # 12. rc_rule reads and writes rule entries through the config, offline
        saved_phones = os.environ.get("RC_PHONES")
        os.environ["RC_PHONES"] = "test=127.0.0.1"
        real_web = rc_mcp.web
        real_backup = rc_mcp.save_backup
        store = {"triggers": {
            "trigger_wifi_on": {"enabled": True, "actions": ["toast \"hi\""]},
            "rule_OLD": {"enabled": True, "actions": ["play"], "ruleWhen": "trigger_wifi_on",
                         "ruleMode": "instead", "ruleConditions": [], "ruleOrder": 0},
        }, "favoriteTriggers": ["rule_OLD"]}

        def fake_config_web(phone, path, body=None, timeout=40, seconds=None):
            assert path == "/api/config", path
            if body is None:
                return json.loads(json.dumps(store))
            store.clear()
            store.update(json.loads(body))
            return {"ok": True}

        rc_mcp.web = fake_config_web
        rc_mcp.save_backup = lambda config: "/tmp/rc-test-backup.json"
        try:
            text = rc_mcp.t_rc_rule({"action": "list"})
            assert "rule_OLD" in text and "1 rule" in text, text
            assert not any(line.startswith("trigger_wifi_on —") for line in text.splitlines()[1:]), \
                "list should show rules only: %s" % text

            text = rc_mcp.t_rc_rule({"action": "get", "id": "rule_OLD"})
            assert "trigger_wifi_on" in text and '"actions"' in text, text

            text = rc_mcp.t_rc_rule({"action": "save", "create": True,
                                     "rule": {"ruleWhen": "event_cli_command", "ruleEventMatch": "next",
                                              "actions": ["volume 30"], "enabled": True}})
            added = [k for k in store["triggers"] if k not in ("trigger_wifi_on", "rule_OLD")]
            assert len(added) == 1 and added[0].startswith("rule_"), added
            assert store["triggers"][added[0]]["ruleMode"] == "instead", store["triggers"][added[0]]
            assert "Added" in text, text

            text = rc_mcp.t_rc_rule({"action": "enable", "id": added[0], "enabled": False})
            assert store["triggers"][added[0]].get("enabled") == 0, store["triggers"][added[0]]
            assert "now off" in text, text

            text = rc_mcp.t_rc_rule({"action": "delete", "id": "rule_OLD"})
            assert "rule_OLD" not in store["triggers"], store["triggers"]
            assert store["favoriteTriggers"] == [], store
            assert "Deleted rule_OLD" in text, text
        finally:
            rc_mcp.web = real_web
            rc_mcp.save_backup = real_backup
            if saved_phones is None:
                os.environ.pop("RC_PHONES", None)
            else:
                os.environ["RC_PHONES"] = saved_phones
        checks += 1
    finally:
        server.close()
    print("ok: %d checks passed" % checks)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except AssertionError as e:
        print("FAIL: %s" % e)
        sys.exit(1)
