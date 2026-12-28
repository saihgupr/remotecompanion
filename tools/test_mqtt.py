#!/usr/bin/env python3
"""test-mqtt: runs Tweak/RCMQTT.m on this Mac against a small broker that also misbehaves.

    python3 tools/test_mqtt.py     # exit 1 when something fails

It checks publishing, messages that come together with the answer to several topics, a long message, one that
arrives in pieces, and that a closed connection is noticed at once, without using the processor, and opened again.
"""
import os
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
seen = []


def length(n):
    out = b""
    while True:
        n, digit = n // 128, n % 128
        out += bytes([digit | (128 if n else 0)])
        if not n:
            return out


def packet(kind, body):
    return bytes([kind]) + length(len(body)) + body


def message(topic, payload):
    topic = topic.encode()
    return packet(0x30, struct.pack(">H", len(topic)) + topic + payload)


def read(conn):
    def exactly(n):
        data = b""
        while len(data) < n:
            part = conn.recv(n - len(data))
            if not part:
                raise EOFError
            data += part
        return data
    kind, size, shift = exactly(1)[0], 0, 0
    while True:
        digit = exactly(1)[0]
        size |= (digit & 127) << shift
        shift += 7
        if digit < 128:
            return kind, exactly(size)


def texts(body):
    out = []
    while len(body) >= 2:
        n = struct.unpack(">H", body[:2])[0]
        out.append(body[2:2 + n].decode())
        body = body[2 + n:]
    return out


def serve(conn, subscribed):
    try:
        kind, body = read(conn)
        client = texts(body[10:])
        seen.append(("connect", client))
        if client[1:2] == ["wrong"]:
            conn.sendall(b"\x20\x02\x00\x05")
            return
        conn.sendall(b"\x20\x02\x00\x00")
        while True:
            kind, body = read(conn)
            if kind == 0x82:
                topics = body[2:].count(b"in/")
                first = not subscribed
                subscribed.append(time.time())
                # The answer and retained messages in one go, as brokers send them
                conn.sendall(packet(0x90, body[:2] + b"\x00" * topics) + message("in/one", b"first") + message("in/two", b"second"))
                if not first:
                    continue
                time.sleep(0.3)
                conn.sendall(message("in/one", b"x" * 70000))
                pieces = message("in/two", "späť".encode())
                for i in range(len(pieces)):
                    conn.sendall(pieces[i:i + 1])
                    time.sleep(0.02)
                time.sleep(11)  # past one of the client's waits, so errno still says "nothing came"
                seen.append(("closed", time.time()))
                return
            if kind >> 4 == 3:
                n = struct.unpack(">H", body[:2])[0]
                seen.append(("published", body[2:2 + n].decode(), body[2 + n:].decode()))
            if kind == 0xE0:
                return
    except (EOFError, OSError):
        seen.append(("gone", time.time()))
    finally:
        conn.close()


def main():
    server = socket.create_server(("127.0.0.1", 0))
    subscribed = []

    def accept():
        while True:
            conn, _ = server.accept()
            threading.Thread(target=serve, args=(conn, subscribed), daemon=True).start()

    threading.Thread(target=accept, daemon=True).start()
    with tempfile.TemporaryDirectory() as folder:
        tool = os.path.join(folder, "test_mqtt")
        subprocess.check_call(["xcrun", "clang", "-fobjc-arc", "-Wall", "-framework", "Foundation", os.path.join(ROOT, "tools", "test_mqtt.m"),
                               *(sys.argv[1:] or [os.path.join(ROOT, "Tweak", "RCMQTT.m")]), "-o", tool])
        out = subprocess.run([tool, str(server.getsockname()[1]), "20"], capture_output=True, text=True, timeout=50).stdout
    lines = out.splitlines()
    got = [line[8:] for line in lines if line.startswith("message ")]
    once = ["in/one first", "in/two second"]
    closed = next((s[1] for s in seen if s[0] == "closed"), 0)
    checks = [(line[7:] if line.startswith("FAILED") else line[3:], line.startswith("ok")) for line in lines if line.startswith(("ok ", "FAILED "))]
    cpu = float(next((line[4:] for line in lines if line.startswith("cpu ")), 99))
    checks += [
        ("published text arrives", ("published", "out/ü", "héllo") in seen),
        ("messages right after the answer for two topics", got[:2] == once),
        ("a long message", "in/one (70000)" in got),
        ("a message in pieces", "in/two späť" in got),
        ("connects again within 7 seconds of a lost connection", len(subscribed) > 1 and closed and subscribed[1] - closed < 7),
        ("messages after connecting again", got[4:6] == once),
        ("under 1 second of processor time (%.2f)" % cpu, cpu < 1),
        ("a start with the same settings keeps the connection", sum(s == ("connect", ["sub"]) for s in seen) == 2),
        ("a start with others takes over", ("connect", ["again"]) in seen and len(subscribed) == 3),
        ("stop closes the connection", seen[-1][0] == "gone" and lines[-1:] == ["stopped"]),
    ]
    for what, right in checks:
        print("ok    " if right else "FAILED", what)
    return 0 if all(right for _, right in checks) else 1


if __name__ == "__main__":
    sys.exit(main())
