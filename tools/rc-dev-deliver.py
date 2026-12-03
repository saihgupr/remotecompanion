#!/usr/bin/env python3
"""Deliver an annotated iOS screenshot and optional prompt text to an editor on macOS.

Reads a single JSON object from stdin and prints a single JSON result line to stdout:
    {"ok": true, "detail": "..."}
    {"ok": false, "error": "..."}
"""
import base64
import ctypes
import glob
import http.client
import json
import os
import subprocess
import sys
import time
import urllib.parse

MAX_ANNOTATE_FILES = 50
MAX_INFO_BYTES = 64 * 1024
MAX_RESPONSE_BYTES = 16 * 1024 * 1024
DEFAULT_TMP_DIR = "/tmp/rc-annotate"


def _prune_old_screenshots(tmp_dir, max_files=MAX_ANNOTATE_FILES):
    """Keep only the newest `max_files` PNG screenshots in `tmp_dir`."""
    try:
        entries = []
        for name in os.listdir(tmp_dir):
            if name.startswith("rc-annotate-") and name.endswith(".png"):
                full = os.path.join(tmp_dir, name)
                try:
                    entries.append((os.path.getmtime(full), full))
                except OSError:
                    pass
        if len(entries) <= max_files:
            return
        entries.sort(key=lambda item: item[0])
        for _, full in entries[: len(entries) - max_files]:
            try:
                os.remove(full)
            except OSError:
                pass
    except OSError:
        pass


def _save_png(image_b64, tmp_dir=DEFAULT_TMP_DIR):
    """Decode `image_b64` and write a timestamped PNG file inside `tmp_dir`."""
    if not isinstance(image_b64, str) or not image_b64.strip():
        raise ValueError("Missing screenshot image data")
    raw = base64.b64decode(image_b64, validate=True)
    if not raw:
        raise ValueError("Empty screenshot image data")
    os.makedirs(tmp_dir, mode=0o700, exist_ok=True)
    try:
        os.chmod(tmp_dir, 0o700)
    except OSError:
        pass
    epoch_ms = int(time.time() * 1000)
    path = os.path.join(tmp_dir, f"rc-annotate-{epoch_ms}.png")
    counter = 0
    while os.path.exists(path):
        counter += 1
        path = os.path.join(tmp_dir, f"rc-annotate-{epoch_ms}-{counter}.png")
    with open(path, "wb") as f:
        f.write(raw)
    _prune_old_screenshots(tmp_dir)
    return path


def _opencode_registration_paths():
    """Return OpenCode service registration JSON candidate paths in priority order."""
    home = os.path.expanduser("~")
    xdg_state = os.environ.get("XDG_STATE_HOME", "").strip()
    state_dir = os.path.join(xdg_state, "opencode") if xdg_state else os.path.join(home, ".local", "state", "opencode")

    opencode_cfg = os.environ.get("OPENCODE_CONFIG_DIR", "").strip()
    xdg_cfg = os.environ.get("XDG_CONFIG_HOME", "").strip()

    paths = [os.path.join(state_dir, "service.json")]
    if state_dir != os.path.join(home, ".local", "state", "opencode"):
        paths.append(os.path.join(home, ".local", "state", "opencode", "service.json"))

    state_globs = sorted(glob.glob(os.path.join(state_dir, "service-*.json")))
    default_state_dir = os.path.join(home, ".local", "state", "opencode")
    if state_dir != default_state_dir:
        state_globs.extend(sorted(glob.glob(os.path.join(default_state_dir, "service-*.json"))))
    paths.extend(state_globs)

    if opencode_cfg:
        paths.append(os.path.join(opencode_cfg, "service.json"))
    if xdg_cfg:
        paths.append(os.path.join(xdg_cfg, "opencode", "service.json"))
    paths.append(os.path.join(home, ".config", "opencode", "service.json"))

    seen = set()
    ordered = []
    for p in paths:
        norm = os.path.abspath(p)
        if norm not in seen:
            seen.add(norm)
            ordered.append(p)
    return ordered


def _parse_loopback_service(candidate):
    """Validate and normalize a service registration dict into (host, port, headers, pid)."""
    if not isinstance(candidate, dict):
        return None
    raw_url = candidate.get("url")
    raw_port = candidate.get("port")
    if not raw_url and not raw_port:
        return None

    if raw_url:
        parsed = urllib.parse.urlsplit(str(raw_url).split()[0])
    else:
        hostname = str(candidate.get("hostname") or "127.0.0.1")
        parsed = urllib.parse.urlsplit(f"http://{hostname}:{raw_port}")

    if parsed.scheme != "http" or not parsed.port:
        return None

    host = (parsed.hostname or "").lower()
    if host in ("localhost", "127.0.0.1", "0.0.0.0"):
        connect_host = "127.0.0.1"
    elif host in ("::1", "::"):
        connect_host = "::1"
    else:
        return None

    headers = {"Content-Type": "application/json"}
    password = (
        candidate.get("password")
        or os.environ.get("OPENCODE_PASSWORD")
        or os.environ.get("OPENCODE_SERVER_PASSWORD")
    )
    if isinstance(password, str) and password.strip():
        token = base64.b64encode(("opencode:" + password.strip()).encode("utf-8")).decode("ascii")
        headers["Authorization"] = "Basic " + token

    return {
        "host": connect_host,
        "port": int(parsed.port),
        "headers": headers,
        "pid": candidate.get("pid"),
    }


def _http_json(service, method, path, body=None, timeout=5.0, max_bytes=MAX_RESPONSE_BYTES):
    """Send one HTTP/1.1 JSON request to a loopback OpenCode service."""
    conn = http.client.HTTPConnection(service["host"], service["port"], timeout=timeout)
    try:
        encoded = None if body is None else json.dumps(body).encode("utf-8")
        conn.request(method, path, encoded, service["headers"])
        resp = conn.getresponse()
        data = resp.read(max_bytes + 1)
        if len(data) > max_bytes:
            raise RuntimeError("OpenCode response too large")
        parsed = None
        if data:
            try:
                parsed = json.loads(data.decode("utf-8"))
            except ValueError:
                parsed = data.decode("utf-8", errors="replace")
        return resp.status, parsed
    finally:
        conn.close()


def _discover_opencode_service(reg_paths=None):
    """Find the first live loopback OpenCode service whose /api/info verifies."""
    paths = reg_paths if reg_paths is not None else _opencode_registration_paths()
    for path in paths:
        try:
            with open(path, "r", encoding="utf-8") as f:
                candidate = json.load(f)
        except (OSError, ValueError):
            continue

        svc = _parse_loopback_service(candidate)
        if not svc:
            continue

        try:
            status, info = _http_json(svc, "GET", "/api/info", timeout=2.0, max_bytes=MAX_INFO_BYTES)
        except Exception:
            continue

        if status != 200 or not isinstance(info, dict):
            continue

        info_obj = info.get("data") if isinstance(info.get("data"), dict) and "pid" not in info else info
        if svc["pid"] is not None and info_obj.get("pid") != svc["pid"]:
            continue

        return svc
    return None


def _session_directory(session):
    """Extract a session's working directory across OpenCode V1 and V2 formats."""
    loc = session.get("location")
    if isinstance(loc, dict) and loc.get("directory"):
        return str(loc["directory"])
    if session.get("directory"):
        return str(session["directory"])
    return ""


def _extract_sessions(payload):
    """Normalize session list responses (either top-level array or {"data": [...]})."""
    if isinstance(payload, list):
        return payload
    if isinstance(payload, dict) and isinstance(payload.get("data"), list):
        return payload["data"]
    return []


def _is_open_root_session(session):
    """Return True for non-archived root sessions."""
    if not isinstance(session, dict) or not session.get("id"):
        return False
    if session.get("parentID") is not None:
        return False
    time_obj = session.get("time")
    if isinstance(time_obj, dict) and time_obj.get("archived") is not None:
        return False
    return True


def _pick_opencode_session(svc, project_dir):
    """Resolve the target OpenCode session (last viewed, optionally filtered by project_dir)."""
    norm_project = ""
    if isinstance(project_dir, str) and project_dir.strip():
        norm_project = os.path.realpath(os.path.expanduser(project_dir.strip()))

    query = "/api/session?parentID=null&limit=100"
    if norm_project:
        query_with_dir = query + "&directory=" + urllib.parse.quote(norm_project, safe="")
    else:
        query_with_dir = query

    status, resp = _http_json(svc, "GET", query_with_dir, timeout=5.0)
    if status < 200 or status >= 300:
        raise RuntimeError(f"OpenCode session lookup failed: HTTP {status}")

    sessions = [s for s in _extract_sessions(resp) if _is_open_root_session(s)]

    if norm_project:
        # Verify directory match client-side and fall back to unfiltered query if server didn't match.
        filtered = [
            s for s in sessions
            if _session_directory(s) and os.path.realpath(_session_directory(s)) == norm_project
        ]
        if not filtered:
            status_all, resp_all = _http_json(svc, "GET", query, timeout=5.0)
            if 200 <= status_all < 300:
                all_sessions = [s for s in _extract_sessions(resp_all) if _is_open_root_session(s)]
                filtered = [
                    s for s in all_sessions
                    if _session_directory(s) and os.path.realpath(_session_directory(s)) == norm_project
                ]
        sessions = filtered

    if not sessions:
        suffix = " for project" if norm_project else ""
        raise RuntimeError(f"No open OpenCode session{suffix}")

    def sort_key(s):
        t = s.get("time") if isinstance(s.get("time"), dict) else {}
        viewed = t.get("viewed") or 0
        updated = t.get("updated") or 0
        try:
            viewed_num = int(viewed)
        except (TypeError, ValueError):
            viewed_num = 0
        try:
            updated_num = int(updated)
        except (TypeError, ValueError):
            updated_num = 0
        return (1 if viewed_num > 0 else 0, viewed_num, updated_num)

    sessions.sort(key=sort_key, reverse=True)
    return sessions[0]


def _extract_api_error(resp, status):
    """Extract a short error message from a failed OpenCode API response."""
    if isinstance(resp, dict):
        err = resp.get("error") if isinstance(resp.get("error"), dict) else resp
        msg = err.get("message") or err.get("error")
        if isinstance(msg, str) and msg.strip():
            return f"OpenCode said: {msg.strip().splitlines()[0][:200]}"
    elif isinstance(resp, str) and resp.strip():
        return f"OpenCode said: {resp.strip().splitlines()[0][:200]}"
    return f"OpenCode API failed: HTTP {status}"


def _open_session_in_background(session_id, run_cmd=None):
    """Ask OpenCode Desktop to show a session in a background tab.

    The alfred-tabs GUI plugin treats ?background=1 as "open a tab, do not
    select it". `open -g` keeps macOS from bringing the app to the front.
    Best effort: the prompt is already queued, so a missing tab must not fail
    the send.
    """
    if run_cmd is None:
        run_cmd = _default_run_cmd
    url = f"opencode://session/{urllib.parse.quote(session_id, safe='')}?background=1"
    try:
        run_cmd(["/usr/bin/open", "-g", url], None, None)
        return True
    except Exception:
        return False


def _deliver_opencode_api(svc, png_path, image_b64, text, delivery, project_dir, run_cmd=None):
    """Deliver screenshot + text directly to an OpenCode V2 session."""
    session = _pick_opencode_session(svc, project_dir)
    session_id = session["id"]
    clean_text = text.strip() if isinstance(text, str) else ""
    prompt_text = clean_text if clean_text else "See attached annotated screenshot."
    body = {
        "text": prompt_text,
        "files": [
            {
                "uri": "data:image/png;base64," + image_b64,
                "name": os.path.basename(png_path),
                "description": "Annotated iOS screenshot",
            }
        ],
        "delivery": delivery if delivery in ("queue", "steer") else "queue",
    }
    encoded_id = urllib.parse.quote(session_id, safe="")
    status, resp = _http_json(svc, "POST", f"/api/session/{encoded_id}/prompt", body=body, timeout=10.0)
    if status < 200 or status >= 300:
        raise RuntimeError(_extract_api_error(resp, status))
    _open_session_in_background(session_id, run_cmd=run_cmd)
    title = str(session.get("title") or "").strip() or session_id
    return title


def _escape_applescript(value):
    """Escape backslashes and double quotes for an AppleScript string literal."""
    return str(value).replace("\\", "\\\\").replace('"', '\\"')


def _default_run_cmd(args, input_bytes=None, env=None):
    """Run a subprocess and return (returncode, stdout, stderr)."""
    proc_env = os.environ.copy()
    if env:
        proc_env.update(env)
    proc = subprocess.run(
        args,
        input=input_bytes,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        env=proc_env,
    )
    return (
        proc.returncode,
        proc.stdout.decode("utf-8", errors="replace"),
        proc.stderr.decode("utf-8", errors="replace"),
    )


def _is_accessibility_error(stderr):
    """Return True if AppleScript failed due to macOS Accessibility permissions."""
    low = (stderr or "").lower()
    return (
        "1002" in low
        or "not allowed to send keystrokes" in low
        or "not allowed assistive access" in low
    )


def _run_osascript(script, run_cmd):
    """Run an AppleScript snippet and map Accessibility errors cleanly."""
    rc, _, stderr = run_cmd(["/usr/bin/osascript", "-e", script], None, None)
    if rc != 0:
        if _is_accessibility_error(stderr):
            raise RuntimeError("Enable Accessibility for sshd-keygen-wrapper on Mac")
        detail = (stderr or "").strip().splitlines()
        msg = detail[-1][:200] if detail else f"osascript failed ({rc})"
        raise RuntimeError(msg)


def _activate_target_app(bundle_id, app_name, run_cmd):
    """Activate the target macOS application and return a display label for it."""
    bid = bundle_id.strip() if isinstance(bundle_id, str) else ""
    name = app_name.strip() if isinstance(app_name, str) else ""
    if bid:
        try:
            _run_osascript(f'tell application id "{_escape_applescript(bid)}" to activate', run_cmd)
            return name or bid
        except RuntimeError as err:
            if "Accessibility" in str(err) or not name:
                raise
    if name:
        _run_osascript(f'tell application "{_escape_applescript(name)}" to activate', run_cmd)
        return name
    raise RuntimeError("Missing target application")


def _antigravity_registration_paths():
    """Return RemoteCompanion Antigravity Bridge registration JSON paths."""
    home = os.path.expanduser("~")
    xdg_state = os.environ.get("XDG_STATE_HOME", "").strip()
    dirs = []
    if xdg_state:
        dirs.append(os.path.join(xdg_state, "rc-antigravity"))
    dirs.append(os.path.join(home, ".local", "state", "rc-antigravity"))

    paths = []
    seen = set()
    for d in dirs:
        for p in sorted(glob.glob(os.path.join(d, "window-*.json"))):
            norm = os.path.abspath(p)
            if norm not in seen:
                seen.add(norm)
                paths.append(p)
    return paths


def _discover_antigravity_windows(reg_paths=None):
    """Discover all live Antigravity IDE bridge instances whose /info verifies."""
    paths = reg_paths if reg_paths is not None else _antigravity_registration_paths()
    windows = []
    for path in paths:
        try:
            with open(path, "r", encoding="utf-8") as f:
                candidate = json.load(f)
        except (OSError, ValueError):
            continue

        svc = _parse_loopback_service(candidate)
        if not svc:
            continue

        try:
            status, info = _http_json(svc, "GET", "/info", timeout=1.5, max_bytes=MAX_INFO_BYTES)
        except Exception:
            continue

        if status != 200 or not isinstance(info, dict) or info.get("ok") is not True:
            continue
        if svc["pid"] is not None and info.get("pid") != svc["pid"]:
            continue

        try:
            last_focused = int(info.get("lastFocusedAt") or 0)
        except (TypeError, ValueError):
            last_focused = 0

        windows.append(
            {
                "service": svc,
                "pid": info.get("pid"),
                "workspaceName": str(info.get("workspaceName") or "").strip(),
                "workspaceFolders": [
                    str(p)
                    for p in (info.get("workspaceFolders") or [])
                    if isinstance(p, str) and p.strip()
                ],
                "windowFocused": bool(info.get("windowFocused")),
                "lastFocusedAt": last_focused,
            }
        )
    return windows


def _open_folder_with_app(bundle_id, app_name, folder_path, run_cmd):
    """Open `folder_path` using macOS `open` with the target bundle ID or app name."""
    bid = bundle_id.strip() if isinstance(bundle_id, str) else ""
    name = app_name.strip() if isinstance(app_name, str) else ""
    if not bid and not name:
        raise RuntimeError("Missing target application")

    rc = 1
    stderr = ""
    if bid:
        rc, _, stderr = run_cmd(["/usr/bin/open", "-b", bid, folder_path], None, None)
        if rc != 0 and name:
            rc, _, stderr = run_cmd(["/usr/bin/open", "-a", name, folder_path], None, None)
    else:
        rc, _, stderr = run_cmd(["/usr/bin/open", "-a", name, folder_path], None, None)

    if rc != 0:
        err_text = (stderr or "").strip()
        msg = err_text.splitlines()[-1][:200] if err_text else "Failed to open project folder"
        raise RuntimeError(msg)


def _pick_antigravity_window(project_dir, bundle_id, app_name, reg_paths, run_cmd, sleep_fn):
    """Resolve the target Antigravity IDE window, opening `project_dir` if needed."""
    def sort_key(win):
        return (1 if win["windowFocused"] else 0, win["lastFocusedAt"])

    has_project = isinstance(project_dir, str) and bool(project_dir.strip())
    if has_project:
        expanded = os.path.expanduser(project_dir.strip())
        if not os.path.isdir(expanded):
            raise RuntimeError(f"Project folder not found: {expanded}")
        norm_project = os.path.realpath(expanded)

        def find_matching(win_list):
            matched_wins = []
            for win in win_list:
                for folder in win["workspaceFolders"]:
                    try:
                        if os.path.realpath(os.path.expanduser(folder)) == norm_project:
                            matched_wins.append(win)
                            break
                    except OSError:
                        pass
            return matched_wins

        windows = _discover_antigravity_windows(reg_paths)
        matched = find_matching(windows)
        if not matched:
            _open_folder_with_app(bundle_id, app_name, expanded, run_cmd)
            for _ in range(20):
                sleep_fn(0.25)
                windows = _discover_antigravity_windows(reg_paths)
                matched = find_matching(windows)
                if matched:
                    break

        if not matched:
            if not windows:
                raise RuntimeError("Antigravity Bridge extension isn't active (reload Antigravity IDE window)")
            label = os.path.basename(norm_project) or norm_project
            raise RuntimeError(f"No Antigravity IDE window found for {label}")

        matched.sort(key=sort_key, reverse=True)
        return matched[0]

    windows = _discover_antigravity_windows(reg_paths)
    if not windows:
        raise RuntimeError("Antigravity Bridge extension isn't active (reload Antigravity IDE window)")
    windows.sort(key=sort_key, reverse=True)
    return windows[0]


def _paste_png_from_clipboard(png_path, image_paste_delay_ms, run_cmd, sleep_fn):
    """Put `png_path` on the macOS clipboard as PNG, paste via Cmd+V, and wait."""
    escaped_path = _escape_applescript(png_path)
    _run_osascript(
        f'set the clipboard to (read POSIX file "{escaped_path}" as «class PNGf»)',
        run_cmd,
    )
    _run_osascript(
        'tell application "System Events" to keystroke "v" using command down',
        run_cmd,
    )

    try:
        delay_ms = int(image_paste_delay_ms)
    except (TypeError, ValueError):
        delay_ms = 450
    delay_ms = max(150, min(2000, delay_ms))
    sleep_fn(delay_ms / 1000.0)


def _send_submit_key(submit_key, run_cmd, sleep_fn):
    """Send Return (or Cmd+Return) via System Events after a short delay."""
    sleep_fn(0.15)
    if submit_key == "cmd+return":
        _run_osascript(
            'tell application "System Events" to key code 36 using command down',
            run_cmd,
        )
    else:
        _run_osascript(
            'tell application "System Events" to key code 36',
            run_cmd,
        )


def _deliver_antigravity_ext(
    png_path,
    text,
    bundle_id,
    app_name,
    auto_send,
    image_paste_delay_ms,
    submit_key,
    project_dir,
    reg_paths,
    run_cmd,
    sleep_fn,
):
    """Deliver screenshot + text to Antigravity IDE via the companion bridge extension."""
    win = _pick_antigravity_window(project_dir, bundle_id, app_name, reg_paths, run_cmd, sleep_fn)
    svc = win["service"]

    if win["workspaceFolders"]:
        _open_folder_with_app(bundle_id, app_name, win["workspaceFolders"][0], run_cmd)
    _activate_target_app(bundle_id, app_name, run_cmd)
    sleep_fn(0.2)

    status, prep = _http_json(svc, "POST", "/prepare", body={}, timeout=5.0)
    if status != 200 or not isinstance(prep, dict) or not prep.get("ok") or not prep.get("isFocused"):
        err = (prep.get("error") if isinstance(prep, dict) else None) or "Couldn't focus Antigravity Agent chat panel"
        raise RuntimeError(str(err))

    if png_path:
        _paste_png_from_clipboard(png_path, image_paste_delay_ms, run_cmd, sleep_fn)

    clean_text = text.strip() if isinstance(text, str) else ""
    status, pop = _http_json(
        svc,
        "POST",
        "/populate",
        body={"text": clean_text, "autoSend": bool(auto_send)},
        timeout=5.0,
    )
    if status != 200 or not isinstance(pop, dict) or not pop.get("ok"):
        err = (pop.get("error") if isinstance(pop, dict) else None) or "Failed to populate Antigravity Agent chat"
        raise RuntimeError(str(err))

    if auto_send and not pop.get("sent"):
        if not pop.get("isFocused"):
            raise RuntimeError("Antigravity Agent chat lost focus before send")
        _send_submit_key(submit_key, run_cmd, sleep_fn)

    return str(pop.get("workspaceName") or prep.get("workspaceName") or win.get("workspaceName") or "Antigravity IDE")


def _freebuff_state_path():
    """Return Freebuff Desktop's state.json path."""
    return os.path.join(os.path.expanduser("~"), ".config", "freebuff-desktop", "state.json")


def _freebuff_project_name_for_dir(project_dir, state_path=None):
    """Resolve Freebuff's sidebar project name for `project_dir`."""
    expanded = os.path.expanduser(project_dir.strip())
    if not os.path.isdir(expanded):
        raise RuntimeError(f"Project folder not found: {expanded}")
    norm_project = os.path.realpath(expanded)

    path = state_path or _freebuff_state_path()
    try:
        with open(path, "r", encoding="utf-8") as f:
            state = json.load(f)
    except (OSError, ValueError):
        state = None

    projects = state.get("projects") if isinstance(state, dict) else None
    if isinstance(projects, dict):
        scratch_match = None
        for key_path, proj in projects.items():
            if not isinstance(proj, dict):
                continue
            name = proj.get("name")
            if not isinstance(name, str) or not name.strip():
                continue
            raw_path = proj.get("localPath") or key_path
            if not isinstance(raw_path, str) or not raw_path.strip():
                continue
            is_scratch = "/local-projects/" in str(key_path) or "/local-projects/" in raw_path
            try:
                if os.path.realpath(os.path.expanduser(raw_path.strip())) == norm_project:
                    if not is_scratch:
                        return name.strip()
                    if scratch_match is None:
                        scratch_match = name.strip()
            except OSError:
                continue
        if scratch_match:
            return scratch_match

    return os.path.basename(norm_project) or norm_project


def _find_running_pid(process_name, run_cmd=_default_run_cmd):
    """Return the first matching PID for `process_name` via pgrep, or None."""
    name = process_name.strip() if isinstance(process_name, str) else ""
    if not name:
        return None
    rc, stdout, _ = run_cmd(["/usr/bin/pgrep", "-x", name], None, None)
    if rc != 0:
        return None
    for line in (stdout or "").splitlines():
        token = line.strip()
        if token.isdigit():
            return int(token)
    return None


class _CGPoint(ctypes.Structure):
    _fields_ = [("x", ctypes.c_double), ("y", ctypes.c_double)]


class _CGSize(ctypes.Structure):
    _fields_ = [("width", ctypes.c_double), ("height", ctypes.c_double)]


class _MacFreebuffAX:
    """macOS Accessibility + CGEvent driver for Freebuff Desktop."""

    _UTF8 = 0x08000100
    _AX_VALUE_CGPOINT = 1
    _AX_VALUE_CGSIZE = 2
    _HID_EVENT_TAP = 0
    _EVENT_LEFT_MOUSE_DOWN = 1
    _EVENT_LEFT_MOUSE_UP = 2
    _EVENT_MOUSE_MOVED = 5

    def __init__(self):
        self._app = None
        self._main_win = None

        self._as = ctypes.CDLL("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices")
        self._cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
        self._cg = ctypes.CDLL("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")

        # ApplicationServices AXUIElement APIs
        self._as.AXIsProcessTrusted.argtypes = []
        self._as.AXIsProcessTrusted.restype = ctypes.c_bool
        self._as.AXUIElementCreateApplication.argtypes = [ctypes.c_int32]
        self._as.AXUIElementCreateApplication.restype = ctypes.c_void_p
        self._as.AXUIElementCopyAttributeValue.argtypes = [
            ctypes.c_void_p,
            ctypes.c_void_p,
            ctypes.POINTER(ctypes.c_void_p),
        ]
        self._as.AXUIElementCopyAttributeValue.restype = ctypes.c_int32
        self._as.AXUIElementSetAttributeValue.argtypes = [
            ctypes.c_void_p,
            ctypes.c_void_p,
            ctypes.c_void_p,
        ]
        self._as.AXUIElementSetAttributeValue.restype = ctypes.c_int32
        self._as.AXUIElementSetMessagingTimeout.argtypes = [ctypes.c_void_p, ctypes.c_float]
        self._as.AXUIElementSetMessagingTimeout.restype = ctypes.c_int32
        self._as.AXUIElementPerformAction.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
        self._as.AXUIElementPerformAction.restype = ctypes.c_int32
        self._as.AXValueGetTypeID.argtypes = []
        self._as.AXValueGetTypeID.restype = ctypes.c_ulong
        self._as.AXValueGetValue.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p]
        self._as.AXValueGetValue.restype = ctypes.c_bool

        # CoreFoundation APIs
        self._cf.CFStringCreateWithCString.argtypes = [
            ctypes.c_void_p,
            ctypes.c_char_p,
            ctypes.c_uint32,
        ]
        self._cf.CFStringCreateWithCString.restype = ctypes.c_void_p
        self._cf.CFRelease.argtypes = [ctypes.c_void_p]
        self._cf.CFRelease.restype = None
        self._cf.CFRetain.argtypes = [ctypes.c_void_p]
        self._cf.CFRetain.restype = ctypes.c_void_p
        self._cf.CFGetTypeID.argtypes = [ctypes.c_void_p]
        self._cf.CFGetTypeID.restype = ctypes.c_ulong
        self._cf.CFStringGetTypeID.argtypes = []
        self._cf.CFStringGetTypeID.restype = ctypes.c_ulong
        self._cf.CFStringGetLength.argtypes = [ctypes.c_void_p]
        self._cf.CFStringGetLength.restype = ctypes.c_long
        self._cf.CFStringGetMaximumSizeForEncoding.argtypes = [ctypes.c_long, ctypes.c_uint32]
        self._cf.CFStringGetMaximumSizeForEncoding.restype = ctypes.c_long
        self._cf.CFStringGetCString.argtypes = [
            ctypes.c_void_p,
            ctypes.c_char_p,
            ctypes.c_long,
            ctypes.c_uint32,
        ]
        self._cf.CFStringGetCString.restype = ctypes.c_bool
        self._cf.CFBooleanGetTypeID.argtypes = []
        self._cf.CFBooleanGetTypeID.restype = ctypes.c_ulong
        self._cf.CFBooleanGetValue.argtypes = [ctypes.c_void_p]
        self._cf.CFBooleanGetValue.restype = ctypes.c_bool
        self._cf.CFArrayGetTypeID.argtypes = []
        self._cf.CFArrayGetTypeID.restype = ctypes.c_ulong
        self._cf.CFArrayGetCount.argtypes = [ctypes.c_void_p]
        self._cf.CFArrayGetCount.restype = ctypes.c_long
        self._cf.CFArrayGetValueAtIndex.argtypes = [ctypes.c_void_p, ctypes.c_long]
        self._cf.CFArrayGetValueAtIndex.restype = ctypes.c_void_p

        self._cf_true = ctypes.c_void_p.in_dll(self._cf, "kCFBooleanTrue").value
        self._cf_false = ctypes.c_void_p.in_dll(self._cf, "kCFBooleanFalse").value

        # CoreGraphics APIs
        self._cg.CGEventCreate.argtypes = [ctypes.c_void_p]
        self._cg.CGEventCreate.restype = ctypes.c_void_p
        self._cg.CGEventGetLocation.argtypes = [ctypes.c_void_p]
        self._cg.CGEventGetLocation.restype = _CGPoint
        self._cg.CGEventCreateMouseEvent.argtypes = [
            ctypes.c_void_p,
            ctypes.c_uint32,
            _CGPoint,
            ctypes.c_uint32,
        ]
        self._cg.CGEventCreateMouseEvent.restype = ctypes.c_void_p
        self._cg.CGEventPost.argtypes = [ctypes.c_uint32, ctypes.c_void_p]
        self._cg.CGEventPost.restype = None

    def _cf_str(self, text):
        return self._cf.CFStringCreateWithCString(None, text.encode("utf-8"), self._UTF8)

    def _copy_attr(self, element, name):
        attr = self._cf_str(name)
        if not attr:
            return None
        out = ctypes.c_void_p()
        try:
            err = self._as.AXUIElementCopyAttributeValue(element, attr, ctypes.byref(out))
            return out.value if err == 0 and out.value else None
        finally:
            self._cf.CFRelease(attr)

    def _copy_string(self, element, name):
        val = self._copy_attr(element, name)
        if not val:
            return None
        try:
            if self._cf.CFGetTypeID(val) != self._cf.CFStringGetTypeID():
                return None
            length = self._cf.CFStringGetLength(val)
            cap = max(1, self._cf.CFStringGetMaximumSizeForEncoding(length, self._UTF8) + 1)
            buf = ctypes.create_string_buffer(cap)
            if self._cf.CFStringGetCString(val, buf, cap, self._UTF8):
                return buf.value.decode("utf-8", errors="replace")
            return None
        finally:
            self._cf.CFRelease(val)

    def _copy_bool(self, element, name):
        val = self._copy_attr(element, name)
        if not val:
            return None
        try:
            if self._cf.CFGetTypeID(val) != self._cf.CFBooleanGetTypeID():
                return None
            return bool(self._cf.CFBooleanGetValue(val))
        finally:
            self._cf.CFRelease(val)

    def _copy_cgpoint(self, element):
        val = self._copy_attr(element, "AXPosition")
        if not val:
            return None
        try:
            if self._cf.CFGetTypeID(val) != self._as.AXValueGetTypeID():
                return None
            pt = _CGPoint(0.0, 0.0)
            if self._as.AXValueGetValue(val, self._AX_VALUE_CGPOINT, ctypes.byref(pt)):
                return pt
            return None
        finally:
            self._cf.CFRelease(val)

    def _copy_cgsize(self, element):
        val = self._copy_attr(element, "AXSize")
        if not val:
            return None
        try:
            if self._cf.CFGetTypeID(val) != self._as.AXValueGetTypeID():
                return None
            sz = _CGSize(0.0, 0.0)
            if self._as.AXValueGetValue(val, self._AX_VALUE_CGSIZE, ctypes.byref(sz)):
                return sz
            return None
        finally:
            self._cf.CFRelease(val)

    def _copy_elements(self, element, name="AXChildren"):
        arr = self._copy_attr(element, name)
        if not arr:
            return []
        try:
            if self._cf.CFGetTypeID(arr) != self._cf.CFArrayGetTypeID():
                return []
            count = max(0, self._cf.CFArrayGetCount(arr))
            out = []
            for idx in range(count):
                item = self._cf.CFArrayGetValueAtIndex(arr, idx)
                if item:
                    self._cf.CFRetain(item)
                    self._as.AXUIElementSetMessagingTimeout(item, 1.5)
                    out.append(item)
            return out
        finally:
            self._cf.CFRelease(arr)

    def _release_list(self, items, keep=None):
        for item in items:
            if item and item != keep:
                self._cf.CFRelease(item)

    def _set_bool(self, element, name, value):
        attr = self._cf_str(name)
        if not attr:
            return False
        try:
            cf_val = self._cf_true if value else self._cf_false
            return self._as.AXUIElementSetAttributeValue(element, attr, cf_val) == 0
        finally:
            self._cf.CFRelease(attr)

    def _press(self, element):
        action = self._cf_str("AXPress")
        if not action:
            return False
        try:
            return self._as.AXUIElementPerformAction(element, action) == 0
        finally:
            self._cf.CFRelease(action)

    def _raise_window(self, window):
        if self._copy_bool(window, "AXMinimized") is True:
            self._set_bool(window, "AXMinimized", False)
        action = self._cf_str("AXRaise")
        if action:
            try:
                self._as.AXUIElementPerformAction(window, action)
            finally:
                self._cf.CFRelease(action)

    def _find_first(self, root, predicate, depth):
        if predicate(root):
            self._cf.CFRetain(root)
            return root
        if depth <= 0:
            return None
        children = self._copy_elements(root, "AXChildren")
        try:
            for child in children:
                found = self._find_first(child, predicate, depth - 1)
                if found:
                    return found
            return None
        finally:
            self._release_list(children)

    def _find_by_desc(self, root, desc, depth=24):
        return self._find_first(root, lambda e: self._copy_string(e, "AXDescription") == desc, depth)

    def _find_by_subrole(self, root, subrole, depth=24):
        return self._find_first(root, lambda e: self._copy_string(e, "AXSubrole") == subrole, depth)

    def _find_button_by_desc(self, root, desc, depth=20, enabled_only=False):
        def match(el):
            if self._copy_string(el, "AXRole") != "AXButton":
                return False
            if self._copy_string(el, "AXDescription") != desc:
                return False
            if enabled_only and self._copy_bool(el, "AXEnabled") is False:
                return False
            return True

        return self._find_first(root, match, depth)

    def _has_freebuff_landmarks(self, window):
        for finder in (
            lambda: self._find_by_subrole(window, "AXLandmarkMain", 24),
            lambda: self._find_by_desc(window, "Projects", 24),
            lambda: self._find_by_desc(window, "Open chats", 24),
        ):
            el = finder()
            if el:
                self._cf.CFRelease(el)
                return True
        return False

    def _pick_main_window(self, windows):
        if not windows:
            return None
        for win in windows:
            if self._has_freebuff_landmarks(win):
                return win
        return windows[0]

    def _click_point_and_restore(self, x, y):
        probe = self._cg.CGEventCreate(None)
        saved = None
        if probe:
            try:
                saved = self._cg.CGEventGetLocation(probe)
            finally:
                self._cf.CFRelease(probe)

        target = _CGPoint(x, y)
        down = self._cg.CGEventCreateMouseEvent(None, self._EVENT_LEFT_MOUSE_DOWN, target, 0)
        up = self._cg.CGEventCreateMouseEvent(None, self._EVENT_LEFT_MOUSE_UP, target, 0)
        if down:
            try:
                self._cg.CGEventPost(self._HID_EVENT_TAP, down)
            finally:
                self._cf.CFRelease(down)
        time.sleep(0.02)
        if up:
            try:
                self._cg.CGEventPost(self._HID_EVENT_TAP, up)
            finally:
                self._cf.CFRelease(up)
        if saved is not None:
            time.sleep(0.02)
            restore = self._cg.CGEventCreateMouseEvent(None, self._EVENT_MOUSE_MOVED, saved, 0)
            if restore:
                try:
                    self._cg.CGEventPost(self._HID_EVENT_TAP, restore)
                finally:
                    self._cf.CFRelease(restore)

    def is_trusted(self):
        return bool(self._as.AXIsProcessTrusted())

    def attach(self, pid, sleep_fn=time.sleep):
        self.close()
        app = self._as.AXUIElementCreateApplication(int(pid))
        if not app:
            return False
        self._as.AXUIElementSetMessagingTimeout(app, 1.5)
        self._app = app
        self._set_bool(app, "AXManualAccessibility", True)
        self._set_bool(app, "AXEnhancedUserInterface", True)

        windows = self._copy_elements(app, "AXWindows")
        main = self._pick_main_window(windows)
        if not windows or (main and not self._has_freebuff_landmarks(main)):
            self._release_list(windows)
            sleep_fn(0.15)
            windows = self._copy_elements(app, "AXWindows")
            main = self._pick_main_window(windows)

        if not main:
            self._release_list(windows)
            return False

        self._cf.CFRetain(main)
        self._release_list(windows)
        self._main_win = main
        self._raise_window(main)
        return True

    def _collect_project_regions(self, root, out, depth=0):
        if depth > 8:
            return
        children = self._copy_elements(root, "AXChildren")
        for child in children:
            role = self._copy_string(child, "AXRole")
            sub = self._copy_string(child, "AXSubrole")
            desc = self._copy_string(child, "AXDescription")
            if role == "AXGroup" and sub == "AXLandmarkRegion" and desc and desc != "Projects":
                out.append(child)
            else:
                self._collect_project_regions(child, out, depth + 1)
                self._cf.CFRelease(child)

    def _collect_chat_buttons(self, root, project_name, out, depth=6):
        if depth <= 0:
            return
        children = self._copy_elements(root, "AXChildren")
        for child in children:
            if self._copy_string(child, "AXRole") == "AXButton":
                desc = self._copy_string(child, "AXDescription") or ""
                title = self._copy_string(child, "AXTitle") or ""
                if not desc and title and title != project_name and title != "New chat":
                    out.append((child, title))
                else:
                    self._cf.CFRelease(child)
            else:
                self._collect_chat_buttons(child, project_name, out, depth - 1)
                self._cf.CFRelease(child)

    def _find_first_static_text(self, root, depth=5):
        if depth <= 0:
            return None
        if self._copy_string(root, "AXRole") == "AXStaticText":
            val = (self._copy_string(root, "AXValue") or "").strip()
            if val:
                return val
            title = (self._copy_string(root, "AXTitle") or "").strip()
            if title:
                return title
        children = self._copy_elements(root, "AXChildren")
        try:
            for child in children:
                found = self._find_first_static_text(child, depth - 1)
                if found:
                    return found
            return None
        finally:
            self._release_list(children)

    def _read_active_chat_title(self):
        if not self._main_win:
            return None
        open_chats = self._find_by_desc(self._main_win, "Open chats", 24)
        if not open_chats:
            return None
        try:
            return self._find_first_static_text(open_chats, 5)
        finally:
            self._cf.CFRelease(open_chats)

    def select_project_chat(self, project_name, sleep_fn=time.sleep, new_chat=False):
        if not self._main_win:
            raise RuntimeError("Freebuff has no open window")

        # The sidebar is missing for a moment while Freebuff re-renders after
        # activation, so give it a few seconds instead of failing instantly.
        projects = None
        deadline = time.monotonic() + 3.0
        while time.monotonic() < deadline:
            projects = self._find_by_desc(self._main_win, "Projects", 24)
            if projects:
                break
            expand_sb = self._find_button_by_desc(self._main_win, "Expand left sidebar", 24)
            if expand_sb:
                try:
                    self._press(expand_sb)
                finally:
                    self._cf.CFRelease(expand_sb)
                sleep_fn(0.3)
            else:
                sleep_fn(0.15)

        if not projects:
            raise RuntimeError("Freebuff Projects sidebar is not visible")

        regions = []
        try:
            self._collect_project_regions(projects, regions, 0)
        finally:
            self._cf.CFRelease(projects)

        target_region = None
        try:
            for reg in regions:
                if self._copy_string(reg, "AXDescription") == project_name:
                    target_region = reg
                    break
            if not target_region:
                lower = project_name.lower()
                for reg in regions:
                    desc = self._copy_string(reg, "AXDescription") or ""
                    if desc.lower() == lower:
                        target_region = reg
                        break
            if not target_region:
                raise RuntimeError(f'Freebuff project "{project_name}" not found')
            self._cf.CFRetain(target_region)
        finally:
            self._release_list(regions)

        try:
            region_name = self._copy_string(target_region, "AXDescription") or project_name
            expand_btn = self._find_button_by_desc(target_region, f"Expand {region_name}", 5)
            if expand_btn:
                try:
                    self._press(expand_btn)
                finally:
                    self._cf.CFRelease(expand_btn)
                deadline = time.monotonic() + 1.5
                for _ in range(30):
                    if time.monotonic() >= deadline:
                        break
                    probe = []
                    self._collect_chat_buttons(target_region, region_name, probe, 6)
                    has_chats = bool(probe)
                    self._release_list([b for b, _ in probe])
                    if has_chats:
                        break
                    sleep_fn(0.05)

            if new_chat:
                if not self._open_new_chat(target_region, region_name, sleep_fn):
                    raise RuntimeError(f"Could not open a new Freebuff chat for {region_name}")
                return

            buttons = []
            self._collect_chat_buttons(target_region, region_name, buttons, 6)
            try:
                active_title = self._read_active_chat_title()
                if active_title and any(title == active_title for _, title in buttons):
                    return

                if buttons:
                    btn, clicked_title = buttons[0]
                    if not self._press(btn):
                        raise RuntimeError("Could not open Freebuff chat")
                    deadline = time.monotonic() + 3.0
                    for _ in range(60):
                        if time.monotonic() >= deadline:
                            break
                        cur_title = self._read_active_chat_title()
                        matched = bool(
                            cur_title
                            and (cur_title == clicked_title or (active_title and cur_title != active_title))
                        )
                        comp = self._find_composer()
                        has_comp = comp is not None
                        if comp:
                            self._cf.CFRelease(comp)
                        if matched and has_comp:
                            sleep_fn(0.18)
                            return
                        sleep_fn(0.05)
                    comp = self._find_composer()
                    has_comp = comp is not None
                    if comp:
                        self._cf.CFRelease(comp)
                    if has_comp and self._read_active_chat_title() != active_title:
                        sleep_fn(0.18)
                        return
                    raise RuntimeError(f'Freebuff chat "{clicked_title}" did not open in time')

                if self._open_new_chat(target_region, region_name, sleep_fn):
                    return
                raise RuntimeError(f"No open Freebuff chat found for {project_name}")
            finally:
                self._release_list([b for b, _ in buttons])
        finally:
            self._cf.CFRelease(target_region)

    def _open_new_chat(self, target_region, project_name, sleep_fn=time.sleep):
        """Press the project's New chat button and wait for the composer."""

        def is_new_chat_button(el):
            return (
                self._copy_string(el, "AXRole") == "AXButton"
                and self._copy_string(el, "AXTitle") == "New chat"
            )

        new_chat_btn = self._find_first(target_region, is_new_chat_button, 8)
        if not new_chat_btn and self._main_win is not None:
            new_chat_btn = self._find_first(self._main_win, is_new_chat_button, 30)
        if not new_chat_btn:
            return False
        try:
            if not self._press(new_chat_btn):
                raise RuntimeError(f"Could not open Freebuff chat for {project_name}")
        finally:
            self._cf.CFRelease(new_chat_btn)
        deadline = time.monotonic() + 2.0
        for _ in range(40):
            if time.monotonic() >= deadline:
                break
            comp = self._find_composer()
            if comp:
                self._cf.CFRelease(comp)
                sleep_fn(0.18)
                return True
            sleep_fn(0.05)
        return False

    def _find_composer(self):
        if not self._main_win:
            return None

        def is_message_freebuff(el):
            return (
                self._copy_string(el, "AXRole") == "AXTextArea"
                and self._copy_string(el, "AXDescription") == "Message Freebuff"
            )

        def is_enabled_textarea(el):
            return (
                self._copy_string(el, "AXRole") == "AXTextArea"
                and self._copy_bool(el, "AXEnabled") is not False
            )

        main = self._find_by_subrole(self._main_win, "AXLandmarkMain", 24)
        if main:
            try:
                comp = self._find_first(main, is_message_freebuff, 20)
                if not comp:
                    comp = self._find_first(main, is_enabled_textarea, 20)
                if comp:
                    return comp
            finally:
                self._cf.CFRelease(main)
        return self._find_first(self._main_win, is_message_freebuff, 30)

    def focus_composer(self, sleep_fn=time.sleep):
        comp = self._find_composer()
        if not comp:
            raise RuntimeError("Could not find Freebuff's message box")
        try:
            self._set_bool(comp, "AXFocused", True)
            self._press(comp)
            sleep_fn(0.1)
            if self._copy_bool(comp, "AXFocused") is True:
                return True

            self._set_bool(comp, "AXFocused", True)
            sleep_fn(0.06)
            if self._copy_bool(comp, "AXFocused") is True:
                return True

            pos = self._copy_cgpoint(comp)
            sz = self._copy_cgsize(comp)
            if pos and sz and sz.width > 0 and sz.height > 0:
                self._click_point_and_restore(pos.x + sz.width / 2.0, pos.y + sz.height / 2.0)
                sleep_fn(0.12)
            return self._copy_bool(comp, "AXFocused") is True
        finally:
            self._cf.CFRelease(comp)

    def composer_value(self):
        comp = self._find_composer()
        if not comp:
            return None
        try:
            val = self._copy_string(comp, "AXValue")
            placeholder = self._copy_string(comp, "AXPlaceholderValue")
            return _effective_composer_value(val, placeholder)
        finally:
            self._cf.CFRelease(comp)

    def composer_value_len(self):
        val = self.composer_value()
        return len(val) if isinstance(val, str) else None

    def press_send_button(self, timeout_s=0.5, sleep_fn=time.sleep):
        if not self._main_win:
            return False
        max_attempts = max(1, int(timeout_s / 0.05))
        deadline = time.monotonic() + timeout_s
        for attempt in range(max_attempts):
            root = self._find_by_subrole(self._main_win, "AXLandmarkMain", 24)
            depth = 20
            owned_root = root is not None
            if not root:
                root = self._main_win
                depth = 30
            try:
                for label in ("Send message", "Queue message"):
                    btn = self._find_button_by_desc(root, label, depth, enabled_only=True)
                    if btn:
                        try:
                            if self._press(btn):
                                return True
                        finally:
                            self._cf.CFRelease(btn)
            finally:
                if owned_root and root:
                    self._cf.CFRelease(root)
            if attempt + 1 >= max_attempts or time.monotonic() >= deadline:
                break
            sleep_fn(0.05)
        return False

    def close(self):
        if self._main_win:
            self._cf.CFRelease(self._main_win)
            self._main_win = None
        if self._app:
            self._cf.CFRelease(self._app)
            self._app = None


def _effective_composer_value(ax_value, placeholder):
    """Strip Electron/Chromium's AXPlaceholderValue when AXValue mirrors it on an empty box."""
    if not isinstance(ax_value, str):
        return None
    if isinstance(placeholder, str) and placeholder and ax_value == placeholder:
        return ""
    return ax_value


def _normalize_newlines(text):
    return text.replace("\r\n", "\n").replace("\r", "\n")


def _composer_paste_landed(before_val, cur_val, clean_text):
    """Return True when the composer text reflects the pasted note."""
    if not isinstance(before_val, str) or not isinstance(cur_val, str):
        return False
    if len(cur_val) > len(before_val):
        return True
    if cur_val != before_val:
        norm_text = _normalize_newlines(clean_text)
        if norm_text and norm_text in _normalize_newlines(cur_val):
            return True
    return False


def _paste_text_from_clipboard(clean_text, run_cmd):
    """Put `clean_text` on the macOS clipboard via pbcopy and paste with Cmd+V."""
    rc, _, stderr = run_cmd(
        ["/usr/bin/pbcopy"],
        clean_text.encode("utf-8"),
        {"LC_ALL": "en_US.UTF-8", "LANG": "en_US.UTF-8"},
    )
    if rc != 0:
        raise RuntimeError((stderr or "pbcopy failed").strip()[:200])
    _run_osascript(
        'tell application "System Events" to keystroke "v" using command down',
        run_cmd,
    )


def _wait_for_freebuff_paste(
    driver,
    use_value,
    before_val,
    before_len,
    clean_text,
    max_attempts,
    timeout_s,
    sleep_fn,
):
    deadline = time.monotonic() + timeout_s
    for attempt in range(max_attempts):
        if use_value:
            landed = _composer_paste_landed(before_val, driver.composer_value(), clean_text)
        else:
            cur_len = driver.composer_value_len()
            landed = cur_len is not None and cur_len > before_len
        if landed:
            return True
        if attempt + 1 >= max_attempts or time.monotonic() >= deadline:
            break
        sleep_fn(0.05)
    return False


def _deliver_freebuff_ax(
    png_path,
    text,
    bundle_id,
    app_name,
    auto_send,
    image_paste_delay_ms,
    submit_key,
    project_dir,
    new_chat=False,
    ax=None,
    state_path=None,
    run_cmd=_default_run_cmd,
    sleep_fn=time.sleep,
):
    """Deliver screenshot + text to Freebuff Desktop via macOS Accessibility."""
    project_name = ""
    if isinstance(project_dir, str) and project_dir.strip():
        project_name = _freebuff_project_name_for_dir(project_dir, state_path=state_path)

    driver = ax if ax is not None else _MacFreebuffAX()
    try:
        if not driver.is_trusted():
            raise RuntimeError("Enable Accessibility for sshd-keygen-wrapper on Mac")

        pid = _find_running_pid(app_name or "Freebuff", run_cmd)
        if not pid:
            raise RuntimeError("Freebuff isn't running")

        _activate_target_app(bundle_id, app_name, run_cmd)
        sleep_fn(0.2)

        if not driver.attach(pid, sleep_fn):
            raise RuntimeError("Freebuff has no open window")

        if project_name:
            driver.select_project_chat(project_name, sleep_fn, new_chat=new_chat)

        if not driver.focus_composer(sleep_fn):
            raise RuntimeError("Freebuff message box did not gain focus")

        if png_path:
            _paste_png_from_clipboard(png_path, image_paste_delay_ms, run_cmd, sleep_fn)

            if not driver.focus_composer(sleep_fn):
                raise RuntimeError("Freebuff message box lost focus after pasting image")

        clean_text = text.strip() if isinstance(text, str) else ""
        if clean_text:
            use_value = hasattr(driver, "composer_value")
            before_val = driver.composer_value() if use_value else None
            if use_value:
                before_len = len(before_val) if isinstance(before_val, str) else None
            else:
                before_len = driver.composer_value_len()
            _paste_text_from_clipboard(clean_text, run_cmd)
            if before_len is not None:
                landed = _wait_for_freebuff_paste(
                    driver,
                    use_value,
                    before_val,
                    before_len,
                    clean_text,
                    12,
                    0.6,
                    sleep_fn,
                )
                if not landed:
                    if not driver.focus_composer(sleep_fn):
                        raise RuntimeError("Freebuff message box lost focus before pasting note")
                    _paste_text_from_clipboard(clean_text, run_cmd)
                    _wait_for_freebuff_paste(
                        driver,
                        use_value,
                        before_val,
                        before_len,
                        clean_text,
                        10,
                        0.5,
                        sleep_fn,
                    )

        if auto_send:
            sleep_fn(0.2)
            if not driver.press_send_button(0.5, sleep_fn):
                if not driver.focus_composer(sleep_fn):
                    raise RuntimeError("Freebuff message box lost focus before send")
                _send_submit_key(submit_key, run_cmd, sleep_fn)

        return project_name or app_name or "Freebuff"
    finally:
        driver.close()


def _deliver_clipboard_paste(
    png_path,
    text,
    bundle_id,
    app_name,
    auto_send,
    image_paste_delay_ms,
    submit_key,
    run_cmd=_default_run_cmd,
    sleep_fn=time.sleep,
):
    """Activate the target editor, paste the PNG and text, and optionally submit."""
    display_target = _activate_target_app(bundle_id, app_name, run_cmd)
    sleep_fn(0.25)

    if png_path:
        _paste_png_from_clipboard(png_path, image_paste_delay_ms, run_cmd, sleep_fn)

    clean_text = text.strip() if isinstance(text, str) else ""
    if clean_text:
        _paste_text_from_clipboard(clean_text, run_cmd)

    if auto_send:
        _send_submit_key(submit_key, run_cmd, sleep_fn)

    return display_target


def deliver(
    payload,
    reg_paths=None,
    antigravity_reg_paths=None,
    freebuff_ax=None,
    freebuff_state_path=None,
    tmp_dir=DEFAULT_TMP_DIR,
    run_cmd=_default_run_cmd,
    sleep_fn=time.sleep,
):
    """Execute delivery for a parsed JSON payload dict and return result dict."""
    try:
        if not isinstance(payload, dict):
            return {"ok": False, "error": "Invalid JSON payload"}

        image_b64 = payload.get("image_b64") or ""
        # Text-only payloads (e.g. the Alfred keyword) carry no screenshot.
        png_path = _save_png(image_b64, tmp_dir=tmp_dir) if image_b64.strip() else None

        strategy = str(payload.get("strategy") or "clipboard_paste")
        auto_send = bool(payload.get("auto_send", True))
        text = payload.get("text") or ""

        if not image_b64.strip() and not str(text).strip():
            return {"ok": False, "error": "Missing text or screenshot"}

        if strategy not in ("opencode_api", "antigravity_ext", "freebuff_ax", "clipboard_paste"):
            return {"ok": False, "error": f"Unsupported delivery strategy: {strategy}"}

        if strategy == "opencode_api" and auto_send:
            svc = _discover_opencode_service(reg_paths=reg_paths)
            if not svc:
                return {"ok": False, "error": "OpenCode isn't running"}
            detail = _deliver_opencode_api(
                svc=svc,
                png_path=png_path,
                image_b64=image_b64,
                text=text,
                delivery=payload.get("delivery") or "queue",
                project_dir=payload.get("project_dir") or "",
                run_cmd=run_cmd,
            )
            return {"ok": True, "detail": detail}

        if strategy == "antigravity_ext":
            detail = _deliver_antigravity_ext(
                png_path=png_path,
                text=text,
                bundle_id=payload.get("bundle_id") or "",
                app_name=payload.get("app_name") or "",
                auto_send=auto_send,
                image_paste_delay_ms=payload.get("image_paste_delay_ms", 450),
                submit_key=payload.get("submit_key") or "return",
                project_dir=payload.get("project_dir") or "",
                reg_paths=antigravity_reg_paths,
                run_cmd=run_cmd,
                sleep_fn=sleep_fn,
            )
            return {"ok": True, "detail": detail}

        if strategy == "freebuff_ax":
            detail = _deliver_freebuff_ax(
                png_path=png_path,
                text=text,
                bundle_id=payload.get("bundle_id") or "",
                app_name=payload.get("app_name") or "",
                auto_send=auto_send,
                image_paste_delay_ms=payload.get("image_paste_delay_ms", 650),
                submit_key=payload.get("submit_key") or "return",
                project_dir=payload.get("project_dir") or "",
                new_chat=bool(payload.get("new_chat", False)),
                ax=freebuff_ax,
                state_path=freebuff_state_path,
                run_cmd=run_cmd,
                sleep_fn=sleep_fn,
            )
            return {"ok": True, "detail": detail}

        detail = _deliver_clipboard_paste(
            png_path=png_path,
            text=text,
            bundle_id=payload.get("bundle_id") or "",
            app_name=payload.get("app_name") or "",
            auto_send=auto_send,
            image_paste_delay_ms=payload.get("image_paste_delay_ms", 450),
            submit_key=payload.get("submit_key") or "return",
            run_cmd=run_cmd,
            sleep_fn=sleep_fn,
        )
        return {"ok": True, "detail": detail}
    except Exception as exc:
        msg = str(exc).strip() or exc.__class__.__name__
        return {"ok": False, "error": msg}


def main():
    try:
        payload = json.load(sys.stdin)
    except Exception as exc:
        print(json.dumps({"ok": False, "error": f"Invalid input JSON: {exc}"}), flush=True)
        return 1
    result = deliver(payload)
    print(json.dumps(result), flush=True)
    return 0 if result.get("ok") else 1


if __name__ == "__main__":
    sys.exit(main())
