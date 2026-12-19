#!/usr/bin/env python3
"""RC Assistant - backend for the Alfred UI RemoteCompanion Assistant chat.

The UI calls this script for every event, passing a mode as the first
argument. Each mode prints a single Alfred UI JSON action object on stdout.

Modes:
  boot [query]      initialise the UI, optionally sending a launch argument
  begin <text>      record a user turn and mark it pending (fast, synchronous)
  ask               run `rc ask --json` for the pending turn (async)
  pulse             animate the thinking state and recover stale requests
  select <id>       open a conversation
  new               start a blank conversation
  delete <id>       remove a conversation
  copy              copy the current transcript
  reveal            open the workflow data folder
  histprev <text>   step backwards through sent prompt history (↑)
  histnext <text>   step forwards through history back to the draft (↓)
  ph <text>         toggle composer placeholder opacity
  filter <query>    filter recent chats by title or message text
  devicemenu        open popup menu to switch between rc / rc-ipad
  setdevice <path>  switch active rc binary without closing the window
  settings          show the settings sheet
  setbin <path>     save the rc command path

Local history lives in the workflow data folder. Device access goes through
the `rc` CLI so it follows the user's existing SSH / socket setup.
"""

import fcntl
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import traceback
import uuid
from contextlib import contextmanager
from datetime import datetime

APP_NAME = "RC Assistant"
BUNDLE_ID = "com.saihgupr.rcchat"
DEFAULT_RC = "/usr/local/bin/rc"
DEFAULT_DATA = "~/Library/Application Support/Alfred/Workflow Data/" + BUNDLE_ID
FALLBACK_DATA = "~/.local/state/rc-chat"
LOG_PATH = "~/Library/Logs/rc-chat.log"
STALE_PENDING = 75.0
RC_TIMEOUT = 55.0

# Minimal Monolith palette for dynamic updates (matches ui.json tokens).
COL_TEXT = "#F5F5F7"
COL_MUTED = "#A1A1AA"
COL_DIM = "#7C7C84"
COL_SUBTLE = "#5C5C62"
COL_SIGNAL = "#30D158"


# ---------------------------------------------------------------------------
# Paths, locks and state
# ---------------------------------------------------------------------------

def data_dir():
    override = (os.environ.get("RC_CHAT_STATE_DIR") or "").strip()
    if override:
        path = os.path.expanduser(override)
        os.makedirs(path, exist_ok=True)
        return path
    env_data = (os.environ.get("alfred_workflow_data") or os.environ.get("ALFRED_WORKFLOW_DATA") or "").strip()
    if env_data:
        path = os.path.expanduser(env_data)
        os.makedirs(path, exist_ok=True)
        return path
    path = os.path.expanduser(DEFAULT_DATA)
    try:
        os.makedirs(path, exist_ok=True)
        return path
    except OSError:
        path = os.path.expanduser(FALLBACK_DATA)
        os.makedirs(path, exist_ok=True)
        return path


def state_path():
    return os.path.join(data_dir(), "state.json")


@contextmanager
def state_lock():
    os.makedirs(data_dir(), exist_ok=True)
    handle = open(os.path.join(data_dir(), "state.lock"), "a+")
    try:
        fcntl.flock(handle, fcntl.LOCK_EX)
        yield
    finally:
        try:
            fcntl.flock(handle, fcntl.LOCK_UN)
        finally:
            handle.close()


def default_rc_bin():
    if os.path.isfile(DEFAULT_RC) and os.access(DEFAULT_RC, os.X_OK):
        return DEFAULT_RC
    found = shutil.which("rc")
    return found or DEFAULT_RC


def default_state():
    return {
        "version": 1,
        "active": "",
        "rc_bin": default_rc_bin(),
        "transport_error": False,
        "filter": "",
        "hist_idx": None,
        "hist_stash": "",
        "conversations": [],
        "pending": None,
    }


def load_state():
    path = state_path()
    try:
        with open(path, "r", encoding="utf-8") as handle:
            data = json.load(handle)
        if not isinstance(data, dict):
            raise ValueError("state is not an object")
    except Exception:
        return default_state()

    state = default_state()
    for key in ("version", "active", "rc_bin", "transport_error", "filter", "hist_idx", "hist_stash", "conversations", "pending"):
        if key in data:
            state[key] = data[key]
    if not isinstance(state.get("filter"), str):
        state["filter"] = ""
    if not isinstance(state.get("hist_stash"), str):
        state["hist_stash"] = ""
    hist_idx = state.get("hist_idx")
    if isinstance(hist_idx, bool) or not isinstance(hist_idx, int) or hist_idx < 0:
        state["hist_idx"] = None
    if not isinstance(state.get("active"), str):
        state["active"] = ""
    if not isinstance(state.get("rc_bin"), str) or not state["rc_bin"].strip():
        state["rc_bin"] = default_rc_bin()
    state["transport_error"] = bool(state.get("transport_error"))
    if not isinstance(state.get("conversations"), list):
        state["conversations"] = []
    clean = []
    for conv in state["conversations"]:
        if not isinstance(conv, dict) or not conv.get("id"):
            continue
        conv["id"] = str(conv["id"])
        conv["title"] = str(conv.get("title") or "New chat")
        conv["created"] = float(conv.get("created") or 0)
        conv["updated"] = float(conv.get("updated") or conv["created"] or 0)
        messages = conv.get("messages")
        conv["messages"] = messages if isinstance(messages, list) else []
        clean.append(conv)
    state["conversations"] = clean
    if not isinstance(state.get("pending"), dict):
        state["pending"] = None
    return state


def save_state(state):
    path = state_path()
    directory = os.path.dirname(path)
    os.makedirs(directory, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".state.", suffix=".json", dir=directory)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(state, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
        os.replace(tmp, path)
    except Exception:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def log_line(message):
    try:
        path = os.path.expanduser(LOG_PATH)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        stamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        with open(path, "a", encoding="utf-8") as handle:
            handle.write("[%s] %s\n" % (stamp, message.replace("\n", " | ")))
    except Exception:
        pass


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

def fmt_time(ts):
    try:
        return datetime.fromtimestamp(float(ts)).strftime("%H:%M")
    except Exception:
        return "--:--"


def fmt_age(ts, now=None):
    now = time.time() if now is None else now
    seconds = max(0, int(now - float(ts or 0)))
    if seconds < 45:
        return "now"
    if seconds < 3600:
        return "%dm" % max(1, seconds // 60)
    if seconds < 86400:
        return "%dh" % (seconds // 3600)
    if seconds < 7 * 86400:
        return "%dd" % (seconds // 86400)
    return "%dw" % (seconds // (7 * 86400))


def duration_label(ms):
    try:
        seconds = max(0.1, float(ms) / 1000.0)
    except Exception:
        seconds = 0.1
    if seconds < 60:
        return "%.1fs" % seconds
    minutes = int(seconds // 60)
    remainder = int(seconds % 60)
    return "%dm %02ds" % (minutes, remainder)


def plural(count, word):
    return "%d %s%s" % (count, word, "" if count == 1 else "s")


def escape_md(text):
    value = str(text or "").replace("\r\n", "\n").replace("\r", "\n")
    value = value.replace("\\", "\\\\")
    for char in ("`", "*", "_", "[", "]", "<", ">", "#", "|"):
        value = value.replace(char, "\\" + char)
    return value


def quote_md(text, limit=None):
    value = escape_md(text).rstrip()
    lines = value.split("\n")
    truncated = 0
    if limit and len(lines) > limit:
        truncated = len(lines) - limit
        lines = lines[:limit]
    out = "\n".join(("> " + line) if line.strip() else ">" for line in lines)
    if truncated:
        out += "\n>\n> _… %d more line%s_" % (truncated, "" if truncated == 1 else "s")
    return out


def code_span(text):
    value = str(text or "").replace("\r", " ").replace("\n", " ").replace("`", "'").strip()
    if len(value) > 180:
        value = value[:177] + "…"
    return "`" + value + "`"


def title_from_prompt(prompt):
    value = " ".join(str(prompt or "").split())
    if not value:
        return "New chat"
    if len(value) <= 30:
        return value
    return value[:29].rstrip() + "…"


def find_conversation(state, cid):
    if not cid:
        return None
    for conv in state.get("conversations", []):
        if conv.get("id") == cid:
            return conv
    return None


def active_conversation(state):
    return find_conversation(state, state.get("active", ""))


def latest_conversation(state):
    convs = state.get("conversations", [])
    if not convs:
        return None
    return max(convs, key=lambda item: float(item.get("updated") or 0))


def new_conversation(title, now):
    return {
        "id": "c_" + uuid.uuid4().hex[:12],
        "title": title,
        "created": now,
        "updated": now,
        "messages": [],
    }


def append_message(state, conv, message):
    conv.setdefault("messages", []).append(message)
    conv["updated"] = float(message.get("ts") or time.time())
    if not conv.get("title") or conv.get("title") == "New chat":
        for item in conv.get("messages", []):
            if item.get("role") == "user" and item.get("text"):
                conv["title"] = title_from_prompt(item["text"])
                break
    state["active"] = conv.get("id", state.get("active", ""))


# ---------------------------------------------------------------------------
# rc command execution
# ---------------------------------------------------------------------------

def resolve_rc_bin(configured=None, allow_env=True, for_save=False):
    """Return an executable path for the configured rc command."""
    if allow_env:
        override = (os.environ.get("RC_CHAT_BIN") or "").strip()
        if override:
            expanded = os.path.expanduser(override)
            if os.path.isfile(expanded) and os.access(expanded, os.X_OK):
                return expanded
            if not for_save:
                return expanded

    candidate = (configured if configured is not None else default_rc_bin()) or ""
    candidate = candidate.strip()
    if not candidate:
        return None
    expanded = os.path.expanduser(candidate)
    if "/" in expanded:
        if os.path.isfile(expanded) and os.access(expanded, os.X_OK):
            return os.path.abspath(expanded)
    else:
        found = shutil.which(expanded)
        if found:
            return found
    if for_save:
        return None
    # A stored default may have moved; fall back to rc on PATH.
    if candidate == DEFAULT_RC:
        return shutil.which("rc")
    return None


def rc_bin_name(state):
    configured = str(state.get("rc_bin") or "").strip()
    if configured:
        return os.path.basename(configured)
    resolved = resolve_rc_bin(configured) or "rc"
    return os.path.basename(resolved)


def device_label(state_or_bin):
    raw = state_or_bin.get("rc_bin") if isinstance(state_or_bin, dict) else state_or_bin
    name = os.path.basename(str(raw or "rc")).lower()
    if "ipad" in name:
        return "iPad"
    if name in ("rc", "rc-iphone"):
        return "iPhone"
    return os.path.basename(str(raw or "rc"))


def composer_placeholder(state):
    return "Ask your %s…" % device_label(state)


def subtitle(state):
    label = device_label(state)
    name = rc_bin_name(state)
    if label.lower() == name.lower():
        return label
    return "%s · %s" % (label, name)


def available_devices(state):
    candidates = []
    seen = set()
    for path in (
        "/usr/local/bin/rc",
        "/usr/local/bin/rc-ipad",
        shutil.which("rc"),
        shutil.which("rc-ipad"),
        state.get("rc_bin"),
    ):
        if not path:
            continue
        expanded = os.path.abspath(os.path.expanduser(str(path)))
        if expanded in seen:
            continue
        if os.path.isfile(expanded) and os.access(expanded, os.X_OK):
            seen.add(expanded)
            candidates.append(expanded)
    return candidates


def parse_rc_json(raw):
    text = (raw or "").strip()
    if not text:
        return None
    try:
        value = json.loads(text)
        return value if isinstance(value, dict) else None
    except Exception:
        pass
    start = text.find("{")
    end = text.rfind("}")
    if start >= 0 and end > start:
        try:
            value = json.loads(text[start:end + 1])
            return value if isinstance(value, dict) else None
        except Exception:
            return None
    return None


def run_rc(prompt, configured_bin=None):
    """Run `<rc_bin> ask --json` and always return a dict describing what happened."""
    started = time.time()
    bin_path = resolve_rc_bin(configured_bin)
    target = device_label(configured_bin or bin_path or DEFAULT_RC)
    if not bin_path:
        return {
            "ok": False,
            "transport_error": True,
            "code": "rc_not_found",
            "error": "The %s command wasn't found. Open Settings and set its path." % os.path.basename(str(configured_bin or DEFAULT_RC)),
            "elapsedMs": 0,
        }

    command = [bin_path, "ask", "--json"]
    command.append(prompt)

    try:
        proc = subprocess.run(
            command,
            capture_output=True,
            text=True,
            timeout=RC_TIMEOUT,
        )
    except subprocess.TimeoutExpired:
        return {
            "ok": False,
            "transport_error": True,
            "code": "timeout",
            "error": "The %s didn't answer within %d seconds." % (target, int(RC_TIMEOUT)),
            "elapsedMs": int((time.time() - started) * 1000),
        }
    except FileNotFoundError:
        return {
            "ok": False,
            "transport_error": True,
            "code": "rc_not_found",
            "error": "The rc command wasn't found at %s." % bin_path,
            "elapsedMs": int((time.time() - started) * 1000),
        }
    except Exception as exc:
        return {
            "ok": False,
            "transport_error": True,
            "code": "transport_error",
            "error": str(exc),
            "elapsedMs": int((time.time() - started) * 1000),
        }

    elapsed_ms = int((time.time() - started) * 1000)
    parsed = parse_rc_json(proc.stdout)
    if isinstance(parsed, dict):
        if not isinstance(parsed.get("elapsedMs"), (int, float)):
            parsed["elapsedMs"] = elapsed_ms
        parsed["_measuredMs"] = elapsed_ms
        return parsed

    detail = (proc.stderr or "").strip() or (proc.stdout or "").strip()
    if detail.startswith("Error:"):
        detail = detail[6:].strip()
    if len(detail) > 500:
        detail = detail[:497] + "…"
    if not detail:
        if proc.returncode == 0:
            detail = "rc returned an empty response."
        else:
            detail = "rc exited with status %d." % proc.returncode
    return {
        "ok": False,
        "transport_error": True,
        "code": "transport_error",
        "error": detail,
        "elapsedMs": elapsed_ms,
    }


# ---------------------------------------------------------------------------
# Markdown transcript
# ---------------------------------------------------------------------------

def welcome_markdown(greeting=False):
    hour = datetime.now().hour
    if hour < 12:
        hello = "Good morning"
    elif hour < 18:
        hello = "Good afternoon"
    else:
        hello = "Good evening"
    title = "**%s**" % hello if greeting else "**Welcome to RC Assistant**"
    return (
        "%s\n"
        "The RemoteCompanion Assistant, right inside Alfred.\n\n"
        "Describe what you want your setup to do. RC Assistant resolves it into "
        "steps, runs your enabled actions and routines, and keeps each "
        "conversation on this Mac.\n\n"
        "- **What's playing?**\n"
        "- **Run my evening routine**\n"
        "- **Turn on Focus and set brightness to 20%%**\n\n"
        "Type below and press `Return`.\n\n"
        "`⌘N` new chat  ·  `⌘,` settings  ·  `⌘⇧C` copy transcript"
    ) % title


_DEVICE_SUFFIX_RE = re.compile(r"^(.*?)\s+on\s+(?:the\s+|my\s+)?(iphone|ipad)\s*[?.!]*$", re.IGNORECASE)
_HANDOFF_KEYWORDS = ("transfer", "pull ", "handoff", "hand off", "move playback")
_POWER_TAIL_WORDS = ("turn", "switch", "power", "toggle")


def resolve_prompt_target(prompt, state):
    """Route explicit trailing 'on iphone' / 'on ipad' directly to that local rc binary."""
    text = str(prompt or "").strip()
    lower = text.lower()
    if not text or any(k in lower for k in _HANDOFF_KEYWORDS):
        return text, state.get("rc_bin"), None
    match = _DEVICE_SUFFIX_RE.match(text)
    if not match:
        return text, state.get("rc_bin"), None
    stripped = match.group(1).strip()
    target_key = match.group(2).lower()
    if not stripped:
        return text, state.get("rc_bin"), None
    last_word = stripped.split()[-1].lower()
    if last_word in _POWER_TAIL_WORDS:
        return text, state.get("rc_bin"), None
    # Prefer an exact local wrapper matching the named device.
    for path in available_devices(state):
        if device_label(path).lower() == target_key:
            return stripped, path, device_label(path)
    return text, state.get("rc_bin"), None


def display_command(command, matched_target=""):
    cmd = str(command or "").strip()
    target = str(matched_target or "").strip()
    for prefix in ("rc-run-sync ", "rc-run "):
        if cmd.startswith(prefix):
            rest = cmd[len(prefix):]
            parts = rest.split(" ", 1)
            if len(parts) == 2 and parts[0]:
                inner = parts[1].strip()
                return "%s on %s" % (inner, target) if target else inner
    return cmd


def humanize_player_output(raw):
    text = str(raw or "").strip()
    if not text.startswith("{"):
        return None
    try:
        info = json.loads(text)
    except Exception:
        return None
    if not isinstance(info, dict) or "state" not in info or "title" not in info:
        return None
    title = str(info.get("title") or "").strip()
    state = str(info.get("state") or "").strip()
    artist = str(info.get("artist") or "").strip()
    app = str(info.get("app") or "").strip()
    has_app = bool(app and app != "Nothing")
    if not title:
        if has_app and state in ("Playing", "Paused"):
            return "%s on %s" % (state, app)
        if has_app and state == "Remote":
            return "Playing remotely on %s" % app
        return "Nothing is playing"
    if state in ("Playing", "Paused", "Stopped"):
        out = "%s: %s" % (state, title)
    elif state == "Remote":
        out = "Playing remotely: %s" % title
    else:
        out = title
    if artist:
        out += " by %s" % artist
    if has_app:
        out += " on %s" % app
    return out


def step_lines(step, reply=""):
    if not isinstance(step, dict):
        return []
    summary = step.get("summary") or step.get("intent") or "Step"
    command = display_command(step.get("command") or "", step.get("matchedTarget") or "")
    output = step.get("output")

    failed = isinstance(output, str) and output.startswith("Error:")
    glyph = "✕" if failed else "✓"

    line = "%s **%s**" % (glyph, escape_md(summary))
    if command:
        line += "  " + code_span(command)
    lines = [line]
    if isinstance(output, str) and output.strip():
        pretty = None if failed else humanize_player_output(output)
        shown = pretty if pretty is not None else output
        if failed or shown.strip().lower() != str(reply or "").strip().lower():
            lines.append(quote_md(shown, limit=14))
    elif output is not None and not isinstance(output, str) and str(output).strip():
        lines.append(quote_md(str(output), limit=14))
    return lines


def assistant_markdown(message):
    ok = bool(message.get("ok"))
    transport = bool(message.get("transport_error"))
    stamp = fmt_time(message.get("ts"))
    ms = message.get("duration_ms") or 0
    bits = [stamp]
    if ms:
        bits.append(duration_label(ms))
    meta = "  ·  ".join(bits)

    reply = str(message.get("reply") or "").strip()
    error = str(message.get("error") or "").strip()
    steps = message.get("steps") if isinstance(message.get("steps"), list) else []
    alternatives = message.get("alternatives") if isinstance(message.get("alternatives"), list) else []
    if reply.lower() == "nothing is playing" and len(steps) == 1 and isinstance(steps[0], dict):
        pretty = humanize_player_output(steps[0].get("output"))
        if pretty:
            reply = pretty

    lines = []
    if transport:
        if not reply:
            reply = "Can't reach the iPhone"
        lines.append("**%s**  ·  %s" % (escape_md(reply), meta))
        lines.append("Make sure RemoteCompanion is running and this Mac can reach your device, then try again.")
        if error and error.lower() != reply.lower():
            lines.append(quote_md(error, limit=8))
        return "\n\n".join(lines)

    if not ok:
        if not reply:
            reply = error or "I couldn't do that"
        lines.append("%s  ·  %s" % (escape_md(reply), meta))
        if error and error.lower() != reply.lower():
            lines.append(quote_md(error, limit=8))
    else:
        if not reply:
            reply = "Done."
        lines.append("%s  ·  %s" % (escape_md(reply), meta))

    if steps:
        for step in steps:
            step_block = step_lines(step, reply=reply)
            if step_block:
                lines.append("\n\n".join(step_block))

    if alternatives:
        alt_items = []
        for alt in alternatives[:5]:
            if not isinstance(alt, dict):
                continue
            name = str(alt.get("name") or alt.get("command") or "Option").strip()
            command = str(alt.get("command") or "").strip()
            if command:
                alt_items.append("- **%s**  %s" % (escape_md(name), code_span(command)))
            else:
                alt_items.append("- **%s**" % escape_md(name))
        if alt_items:
            lines.append("**Other matches**\n\n" + "\n".join(alt_items))

    return "\n\n".join(lines)


def user_markdown(message):
    stamp = fmt_time(message.get("ts"))
    text = str(message.get("text") or "").replace("\r\n", "\n").replace("\r", "\n").strip()
    lines = text.split("\n")
    first = escape_md(lines[0]) if lines else ""
    out = "**›  %s**  ·  %s" % (first, stamp)
    if len(lines) > 1:
        rest = "\n".join(escape_md(line) for line in lines[1:])
        out += "\n" + rest
    return out


def build_markdown(state, conv, pending=None):
    if conv is None or not conv.get("messages"):
        return welcome_markdown(greeting=False)

    blocks = []
    for message in conv.get("messages", []):
        role = message.get("role")
        if role == "user":
            blocks.append(user_markdown(message))
        elif role == "assistant":
            blocks.append(assistant_markdown(message))

    if pending and pending.get("conversation_id") == conv.get("id"):
        blocks.append("_Thinking…_")

    return "\n\n".join(blocks)


# ---------------------------------------------------------------------------
# Sessions, status and full UI updates
# ---------------------------------------------------------------------------

def matches_filter(conv, query):
    needle = str(query or "").strip().lower()
    if not needle:
        return True
    if needle in str(conv.get("title") or "").lower():
        return True
    for message in conv.get("messages") or []:
        hay = "%s %s" % (message.get("text") or "", message.get("reply") or "")
        if needle in hay.lower():
            return True
    return False


def session_rows(state, now=None, query=None):
    now = time.time() if now is None else now
    if query is None:
        query = state.get("filter") or ""
    rows = []
    for conv in sorted(state.get("conversations", []), key=lambda item: float(item.get("updated") or 0), reverse=True):
        if not matches_filter(conv, query):
            continue
        updated = float(conv.get("updated") or 0)
        active = conv.get("id") == state.get("active")
        rows.append({
            "uid": conv.get("id") or "",
            "sessiontitle.text": conv.get("title") or "New chat",
            "sessiontitle.colour": COL_TEXT if active else COL_MUTED,
            "sessionage.text": fmt_age(updated, now),
            "sessionage.colour": COL_MUTED if active else COL_SUBTLE,
        })
    return rows


def phase_idle(state):
    if state.get("transport_error"):
        return {"text": "Can't reach %s" % device_label(state), "colour": COL_DIM}
    return {"text": "", "colour": COL_MUTED}


def build_update(state, clear_composer=False):
    conv = active_conversation(state)
    pending = state.get("pending") if isinstance(state.get("pending"), dict) else None
    needle = state.get("filter") or ""
    rows = session_rows(state, query=needle)
    if conv is None:
        title = "New chat"
        meta = ""
    else:
        title = conv.get("title") or "New chat"
        count = len(conv.get("messages") or [])
        meta = plural(count, "message") if count else ""

    if pending:
        phase = {"text": "Thinking… 0.0s", "colour": COL_TEXT}
        activity = {"opacity": 1.0, "progress": 0.08}
        dot_col = COL_SIGNAL
    else:
        phase = phase_idle(state)
        activity = {"opacity": 0.0, "progress": 0.0}
        dot_col = COL_DIM if state.get("transport_error") else COL_SIGNAL

    side_total = len(state.get("conversations", []))
    side_text = plural(len(rows), "match") if needle.strip() else plural(side_total, "chat")

    ids = {
        "transcript": {
            "text": build_markdown(state, conv, pending=pending),
            "behaviour": {"mode": "replace", "scroll": "end"},
        },
        "chattitle": {"text": title},
        "chatmeta": {"text": meta},
        "chatsub": {"text": subtitle(state)},
        "statusdot": {"background": dot_col},
        "devicebtn": {"text": device_label(state)},
        "phase": phase,
        "activity": activity,
        "sessions": {
            "data": {
                "type": "basic",
                "src": rows,
            },
            "select": conv.get("id", "") if conv else "",
        },
        "sidecount": {"text": side_text},
        "filterclear": {"opacity": 1.0 if needle.strip() else 0.0},
        "send": {"enabled": not pending},
        "sendwrap": {"opacity": 0.35 if pending else 1.0},
        "newchat": {"enabled": not pending},
    }
    if clear_composer:
        ids["composer"] = {"text": ""}
        ids["composerph"] = {"text": composer_placeholder(state), "opacity": 1.0}

    return {"update": {"relayout": True, "ids": ids}}


# ---------------------------------------------------------------------------
# Modes
# ---------------------------------------------------------------------------

def prompt_history(state):
    """All sent user prompts across chats, oldest first, adjacent duplicates collapsed."""
    entries = []
    for conv in state.get("conversations", []):
        for message in conv.get("messages") or []:
            if message.get("role") != "user":
                continue
            text = str(message.get("text") or "").strip()
            if not text:
                continue
            entries.append((float(message.get("ts") or 0), text))
    entries.sort(key=lambda item: item[0])
    out = []
    for _, text in entries:
        if out and out[-1] == text:
            continue
        out.append(text)
    return out


def history_step_flow(direction, current_text):
    current = str(current_text or "")
    with state_lock():
        state = load_state()
        history = prompt_history(state)
        if not history:
            return {}
        idx = state.get("hist_idx")
        if direction == "prev":
            if idx is None:
                if "\n" in current:
                    return {}
                state["hist_stash"] = current
                idx = len(history) - 1
            elif idx >= len(history):
                idx = len(history) - 1
            elif idx > 0:
                idx -= 1
            state["hist_idx"] = idx
            save_state(state)
            return {
                "update": {
                    "relayout": True,
                    "ids": {
                        "composer": {"text": history[idx]},
                        "composerph": {"opacity": 0.0 if history[idx] else 1.0},
                        "phase": {"text": "History %d/%d" % (idx + 1, len(history)), "colour": COL_DIM},
                    },
                },
                "functions": {"ids": {"composer": "caretend"}},
            }

        # direction == "next"
        if idx is None:
            return {}
        if idx < len(history) - 1:
            idx += 1
            state["hist_idx"] = idx
            save_state(state)
            return {
                "update": {
                    "relayout": True,
                    "ids": {
                        "composer": {"text": history[idx]},
                        "composerph": {"opacity": 0.0 if history[idx] else 1.0},
                        "phase": {"text": "History %d/%d" % (idx + 1, len(history)), "colour": COL_DIM},
                    },
                },
                "functions": {"ids": {"composer": "caretend"}},
            }
        draft = state.get("hist_stash") or ""
        state["hist_idx"] = None
        state["hist_stash"] = ""
        save_state(state)
        return {
            "update": {
                "relayout": True,
                "ids": {
                    "composer": {"text": draft},
                    "composerph": {"opacity": 0.0 if draft else 1.0},
                    "phase": phase_idle(state),
                },
            },
            "functions": {"ids": {"composer": "caretend"}},
        }


def boot_flow(query):
    query = str(query or "").strip()
    with state_lock():
        state = load_state()
        state["pending"] = None
        state["filter"] = ""
        state["hist_idx"] = None
        state["hist_stash"] = ""
        now = time.time()
        if query:
            conv = new_conversation(title_from_prompt(query), now)
            append_message(state, conv, {"role": "user", "text": query, "ts": now})
            state["conversations"].append(conv)
            state["active"] = conv["id"]
            state["transport_error"] = False
            state["pending"] = {
                "id": "r_" + uuid.uuid4().hex[:10],
                "conversation_id": conv["id"],
                "prompt": query,
                "since": now,
            }
            save_state(state)
            return build_update(state, clear_composer=True)

        current = active_conversation(state)
        if current is None:
            latest = latest_conversation(state)
            state["active"] = latest["id"] if latest else ""
        save_state(state)
        return build_update(state, clear_composer=True)


def _begin_locked(state, prompt):
    prompt = str(prompt or "").strip()
    if not prompt:
        return {}
    if isinstance(state.get("pending"), dict):
        update = build_update(state)
        update["update"]["ids"]["phase"] = {
            "text": "Still working on the last request…",
            "colour": COL_TEXT,
        }
        return update

    now = time.time()
    conv = active_conversation(state)
    if conv is None:
        conv = new_conversation(title_from_prompt(prompt), now)
        state["conversations"].append(conv)
    append_message(state, conv, {"role": "user", "text": prompt, "ts": now})
    state["transport_error"] = False
    state["hist_idx"] = None
    state["hist_stash"] = ""
    state["pending"] = {
        "id": "r_" + uuid.uuid4().hex[:10],
        "conversation_id": conv["id"],
        "prompt": prompt,
        "since": now,
    }
    save_state(state)
    return build_update(state, clear_composer=True)


def begin_flow(prompt):
    with state_lock():
        state = load_state()
        return _begin_locked(state, prompt)


def ask_flow():
    with state_lock():
        state = load_state()
        pending = state.get("pending")
        if not isinstance(pending, dict) or not pending.get("prompt"):
            return None
        request_id = pending.get("id")
        conversation_id = pending.get("conversation_id")
        raw_prompt = str(pending.get("prompt") or "")
        prompt, configured_bin, routed_device = resolve_prompt_target(raw_prompt, state)

    result = run_rc(prompt, configured_bin=configured_bin)
    if not isinstance(result, dict):
        result = {}
    if routed_device:
        for step in (result.get("steps") if isinstance(result.get("steps"), list) else []):
            if isinstance(step, dict):
                step.setdefault("matchedTarget", routed_device)
                summary = str(step.get("summary") or "").strip()
                if summary and routed_device.lower() not in summary.lower():
                    step["summary"] = "%s on %s" % (summary, routed_device)

    with state_lock():
        state = load_state()
        current = state.get("pending")
        if not isinstance(current, dict) or current.get("id") != request_id:
            # A newer request replaced this one, or the pulse recovered it.
            return None

        conv = find_conversation(state, conversation_id)
        now = time.time()
        transport = bool(result.get("transport_error"))
        ok = bool(result.get("ok")) and not transport
        elapsed = result.get("elapsedMs")
        if not isinstance(elapsed, (int, float)):
            elapsed = result.get("_measuredMs") or 0
        reply = str(result.get("spokenReply") or "").strip()
        error = str(result.get("error") or "").strip()
        # Upgrade raw "Nothing is playing" from older device builds when step output
        # actually reports an active app (e.g. YouTube with empty title).
        steps = result.get("steps") if isinstance(result.get("steps"), list) else []
        if reply.lower() == "nothing is playing" and len(steps) == 1 and isinstance(steps[0], dict):
            pretty = humanize_player_output(steps[0].get("output"))
            if pretty:
                reply = pretty
        if transport and not reply:
            reply = "Can't reach the %s" % (routed_device or device_label(state))
        if not ok and not reply:
            reply = error or "I couldn't do that."
        if ok and not reply:
            reply = "Done."

        alternatives = result.get("alternatives")
        if not isinstance(alternatives, list):
            alternatives = []

        message = {
            "role": "assistant",
            "ts": now,
            "ok": ok,
            "transport_error": transport,
            "reply": reply,
            "error": error,
            "code": str(result.get("code") or ""),
            "steps": steps,
            "alternatives": alternatives,
            "duration_ms": elapsed,
        }
        if conv is not None:
            conv.setdefault("messages", []).append(message)
            conv["updated"] = now
        state["pending"] = None
        state["transport_error"] = transport
        save_state(state)
        return build_update(state)


def pulse_flow():
    with state_lock():
        state = load_state()
        pending = state.get("pending")
        if not isinstance(pending, dict):
            return {}
        now = time.time()
        elapsed = max(0.0, now - float(pending.get("since") or now))
        if elapsed > STALE_PENDING:
            conv = find_conversation(state, pending.get("conversation_id"))
            if conv is not None:
                conv.setdefault("messages", []).append({
                    "role": "assistant",
                    "ts": now,
                    "ok": False,
                    "transport_error": True,
                    "reply": "The request timed out",
                    "error": "No reply from the iPhone after %d seconds." % int(elapsed),
                    "code": "timeout",
                    "steps": [],
                    "alternatives": [],
                    "duration_ms": int(elapsed * 1000),
                })
                conv["updated"] = now
            state["pending"] = None
            state["transport_error"] = True
            save_state(state)
            return build_update(state)

        dots = "." * (1 + (int(elapsed * 2) % 3))
        sweep = (elapsed % 2.0) / 2.0
        progress = 0.08 + 0.84 * (1.0 - abs(2.0 * sweep - 1.0))
        return {
            "update": {
                "ids": {
                    "phase": {
                        "text": "Thinking%s  %.1fs" % (dots, elapsed),
                        "colour": COL_TEXT,
                    },
                    "activity": {"opacity": 1.0, "progress": round(progress, 3)},
                }
            }
        }


def select_flow(cid):
    with state_lock():
        state = load_state()
        if isinstance(state.get("pending"), dict):
            return build_update(state)
        if find_conversation(state, cid) is not None:
            state["active"] = cid
            save_state(state)
        return build_update(state)


def new_flow():
    with state_lock():
        state = load_state()
        if isinstance(state.get("pending"), dict):
            update = build_update(state)
            update["update"]["ids"]["phase"] = {
                "text": "Still working on the last request…",
                "colour": COL_TEXT,
            }
            return update
        state["active"] = ""
        state["hist_idx"] = None
        state["hist_stash"] = ""
        save_state(state)
        return build_update(state, clear_composer=True)


def delete_flow(cid):
    with state_lock():
        state = load_state()
        if isinstance(state.get("pending"), dict):
            return build_update(state)
        keep = [conv for conv in state.get("conversations", []) if conv.get("id") != cid]
        if len(keep) != len(state.get("conversations", [])):
            state["conversations"] = keep
            if state.get("active") == cid:
                latest = latest_conversation(state)
                state["active"] = latest["id"] if latest else ""
            save_state(state)
        return build_update(state)


def copy_flow():
    with state_lock():
        state = load_state()
        conv = active_conversation(state)
        markdown = build_markdown(state, conv, pending=state.get("pending"))
        return {
            "copy": {"type": "text", "src": markdown},
            "update": {"ids": {"phase": {"text": "Transcript copied to clipboard", "colour": COL_MUTED}}},
        }


def filter_flow(query):
    needle = str(query or "")
    with state_lock():
        state = load_state()
        state["filter"] = needle
        save_state(state)
        rows = session_rows(state, query=needle)
        conv = active_conversation(state)
        side_total = len(state.get("conversations", []))
        side_text = plural(len(rows), "match") if needle.strip() else plural(side_total, "chat")
        selected = conv.get("id", "") if conv and any(r["uid"] == conv.get("id") for r in rows) else ""
    return {
        "update": {
            "ids": {
                "sessions": {
                    "data": {"type": "basic", "src": rows},
                    "select": selected,
                },
                "sidecount": {"text": side_text},
                "filterclear": {"opacity": 1.0 if needle.strip() else 0.0},
            }
        }
    }


def devicemenu_flow():
    with state_lock():
        state = load_state()
        current = os.path.abspath(os.path.expanduser(resolve_rc_bin(state.get("rc_bin")) or state.get("rc_bin") or ""))
        devices = available_devices(state)
    menu = []
    for path in devices:
        label = device_label(path)
        name = os.path.basename(path)
        prefix = "✓ " if path == current else "   "
        title = "%s%s  (%s)" % (prefix, label, name) if label.lower() != name.lower() else "%s%s" % (prefix, label)
        menu.append({
            "text": title,
            "action": {
                "type": "script",
                "src": "scripts/chat.py",
                "args": ["setdevice", path],
            },
        })
    if menu:
        menu.append({"type": "separator"})
    menu.append({
        "text": "Settings…",
        "action": {
            "type": "script",
            "src": "scripts/chat.py",
            "args": ["settings"],
        },
    })
    return {"popupmenu": {"src": "devicebtn", "menu": menu}}


def setdevice_flow(value):
    text = str(value or "").strip()
    resolved = resolve_rc_bin(text, allow_env=False, for_save=True) if text else None
    if not resolved:
        return {
            "update": {
                "ids": {
                    "phase": {
                        "text": "Not an executable command: %s" % (text or "(empty)"),
                        "colour": COL_MUTED,
                    }
                }
            }
        }
    with state_lock():
        state = load_state()
        state["rc_bin"] = resolved
        state["transport_error"] = False
        save_state(state)
        sub = subtitle(state)
        label = device_label(state)
        placeholder = composer_placeholder(state)
    return {
        "update": {
            "relayout": True,
            "ids": {
                "chatsub": {"text": sub},
                "statusdot": {"background": COL_SIGNAL},
                "devicebtn": {"text": label},
                "composerph": {"text": placeholder},
                "phase": {"text": "Switched to %s" % label, "colour": COL_MUTED},
            },
        }
    }


def reveal_flow():
    directory = data_dir()
    return {"open": {"type": "file", "src": directory}}


def settings_flow():
    with state_lock():
        state = load_state()
        message_count = sum(len(conv.get("messages") or []) for conv in state.get("conversations", []))
        chat_count = len(state.get("conversations", []))
        rc_bin = state.get("rc_bin") or default_rc_bin()
        data_path = data_dir()

    root = {
        "constraints": {"size": {"width": 480}},
        "type": "view",
        "layout": "inline",
        "direction": "vertical",
        "spacing": 14,
        "padding": 20,
        "background": "#141416",
        "components": [
            {
                "type": "view",
                "layout": "inline",
                "direction": "vertical",
                "spacing": 4,
                "components": [
                    {
                        "type": "label",
                        "text": "Settings",
                        "font": {"size": 18, "weight": "semibold"},
                        "colour": "#F5F5F7",
                    },
                    {
                        "type": "label",
                        "text": "RC Assistant talks to your iPhone or iPad through the rc command line on this Mac.",
                        "font": {"size": 12},
                        "colour": "#A1A1AA",
                        "linebreak": "wordwrap",
                    },
                ],
            },
            {
                "type": "view",
                "layout": "form",
                "spacing": 9,
                "padding": 14,
                "background": "#FFFFFF0D",
                "cornerradius": 12,
                "components": [
                    {
                        "type": "label",
                        "text": "Command",
                        "font": {"size": 12, "weight": "medium"},
                        "colour": "#E8E8E8",
                        "constraints": {"position": "right"},
                    },
                    {
                        "type": "view",
                        "layout": "stack",
                        "background": "#00000042",
                        "cornerradius": 7,
                        "components": [
                            {
                                "id": "rcbin",
                                "type": "textfield",
                                "text": rc_bin,
                                "font": {"size": 12, "monospaced": True},
                                "bordered": False,
                                "background": "#00000000",
                                "focusring": False,
                                "textinsets": {"horizontal": 8, "vertical": 6},
                                "placeholder": "/usr/local/bin/rc",
                                "placeholdercolour": "#8E8E8E",
                                "colour": "#F5F5F7",
                            }
                        ],
                    },
                    {
                        "type": "label",
                        "text": "Storage",
                        "font": {"size": 12, "weight": "medium"},
                        "colour": "#E8E8E8",
                        "constraints": {"position": "right"},
                    },
                    {
                        "type": "label",
                        "text": data_path,
                        "font": {"size": 10.5, "monospaced": True},
                        "colour": "#A1A1AA",
                        "linebreak": "truncatemiddle",
                    },
                    {
                        "type": "label",
                        "text": "History",
                        "font": {"size": 12, "weight": "medium"},
                        "colour": "#E8E8E8",
                        "constraints": {"position": "right"},
                    },
                    {
                        "type": "label",
                        "text": "%s  ·  %s" % (plural(chat_count, "chat"), plural(message_count, "message")),
                        "font": {"size": 12},
                        "colour": "#A1A1AA",
                    },
                ],
            },
            {
                "id": "binstatus",
                "type": "label",
                "text": "Use rc, rc-ipad or any wrapper that runs RemoteCompanion Assistant.",
                "font": {"size": 11},
                "colour": "#8E8E8E",
                "linebreak": "wordwrap",
            },
            {
                "type": "view",
                "layout": "stack",
                "constraints": {"size": {"height": 1}},
                "background": "#FFFFFF14",
                "components": [],
            },
            {
                "type": "view",
                "layout": "border",
                "components": [
                    {
                        "constraints": {"region": "left"},
                        "type": "view",
                        "layout": "inline",
                        "spacing": 8,
                        "components": [
                            {
                                "type": "button",
                                "text": "Reveal Data Folder",
                                "font": {"size": 12},
                                "events": [
                                    {
                                        "triggers": "actioned",
                                        "action": {
                                            "type": "script",
                                            "src": "scripts/chat.py",
                                            "args": ["reveal"],
                                        },
                                    }
                                ],
                            }
                        ],
                    },
                    {
                        "constraints": {"region": "right"},
                        "type": "view",
                        "layout": "inline",
                        "spacing": 8,
                        "components": [
                            {
                                "type": "button",
                                "text": "Cancel",
                                "font": {"size": 12},
                                "events": [
                                    {
                                        "triggers": "actioned",
                                        "action": {
                                            "type": "json",
                                            "src": {"sheet": {"close": "settingssheet"}},
                                        },
                                    }
                                ],
                            },
                            {
                                "id": "savebin",
                                "type": "button",
                                "text": "Save",
                                "font": {"size": 12, "weight": "semibold"},
                                "bordered": True,
                                "bordershape": "capsule",
                                "effect": "glass",
                                "shortcut": "↩",
                                "events": [
                                    {
                                        "triggers": "actioned",
                                        "action": {
                                            "type": "script",
                                            "src": "scripts/chat.py",
                                            "args": ["setbin", "{value:rcbin.text}"],
                                        },
                                    }
                                ],
                            },
                        ],
                    },
                ],
            },
        ],
    }
    return {"sheet": {"id": "settingssheet", "closeonescape": True, "root": root}}


def setbin_flow(value):
    text = str(value or "").strip()
    resolved = resolve_rc_bin(text, allow_env=False, for_save=True) if text else None
    if not resolved:
        shown = text or "(empty)"
        return {
            "update": {
                "relayout": True,
                "ids": {
                    "binstatus": {
                        "text": "Not an executable command: %s" % shown,
                        "colour": COL_MUTED,
                    }
                },
            }
        }
    with state_lock():
        state = load_state()
        state["rc_bin"] = resolved
        save_state(state)
        sub = subtitle(state)
    return {
        "update": {
            "relayout": True,
            "ids": {
                "chatsub": {"text": sub},
                "statusdot": {"background": COL_SIGNAL},
                "devicebtn": {"text": device_label({"rc_bin": resolved})},
                "composerph": {"text": composer_placeholder({"rc_bin": resolved})},
                "binstatus": {"text": "Saved", "colour": COL_TEXT},
            },
        },
        "sheet": {"close": "settingssheet"},
    }


# ---------------------------------------------------------------------------
# Dispatch
# ---------------------------------------------------------------------------

def dispatch(action, args):
    if action == "boot":
        return boot_flow(args[0] if args else "")
    if action == "begin":
        return begin_flow(args[0] if args else "")
    if action == "ask":
        return ask_flow()
    if action == "pulse":
        return pulse_flow()
    if action == "select":
        return select_flow(args[0] if args else "")
    if action == "new":
        return new_flow()
    if action == "delete":
        return delete_flow(args[0] if args else "")
    if action == "copy":
        return copy_flow()
    if action == "ph":
        text = str(args[0] if args else "")
        return {"update": {"ids": {"composerph": {"opacity": 0.0 if text else 1.0}}}}
    if action == "histprev":
        return history_step_flow("prev", args[0] if args else "")
    if action == "histnext":
        return history_step_flow("next", args[0] if args else "")
    if action == "filter":
        return filter_flow(args[0] if args else "")
    if action == "devicemenu":
        return devicemenu_flow()
    if action == "setdevice":
        return setdevice_flow(args[0] if args else "")
    if action == "reveal":
        return reveal_flow()
    if action == "settings":
        return settings_flow()
    if action == "setbin":
        return setbin_flow(args[0] if args else "")
    return {}


def recover_ask(exc):
    try:
        with state_lock():
            state = load_state()
            pending = state.get("pending")
            if not isinstance(pending, dict):
                return None
            conv = find_conversation(state, pending.get("conversation_id"))
            now = time.time()
            if conv is not None:
                conv.setdefault("messages", []).append({
                    "role": "assistant",
                    "ts": now,
                    "ok": False,
                    "transport_error": True,
                    "reply": "RC Assistant hit an error",
                    "error": str(exc) or "Unexpected error",
                    "code": "internal_error",
                    "steps": [],
                    "alternatives": [],
                    "duration_ms": max(0, int((now - float(pending.get("since") or now)) * 1000)),
                })
                conv["updated"] = now
            state["pending"] = None
            state["transport_error"] = True
            save_state(state)
            return build_update(state)
    except Exception:
        return None


def main():
    args = sys.argv[1:]
    action = args[0] if args else "boot"
    try:
        result = dispatch(action, args[1:])
        if result is None:
            result = {}
    except Exception as exc:
        log_line("%s failed: %s\n%s" % (action, exc, traceback.format_exc()))
        if action == "ask":
            result = recover_ask(exc) or {}
        elif action == "pulse":
            result = {}
        else:
            result = {
                "update": {
                    "ids": {
                        "phase": {
                            "text": "Something went wrong — see rc-chat.log",
                            "colour": COL_MUTED,
                        }
                    }
                }
            }
    print(json.dumps(result, ensure_ascii=False))


if __name__ == "__main__":
    main()
