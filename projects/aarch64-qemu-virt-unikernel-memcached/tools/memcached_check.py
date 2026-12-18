#!/usr/bin/env python3
"""Speak the memcached text protocol to the server on 127.0.0.1:<port>
and check the replies.

Exits with the number of failed checks. Waits for the server to answer
VERSION first, then SET / GET / INCR / DECR / DELETE and an unknown
command. memcached has no shutdown command, so the caller kills the
unikernel when this exits.
"""

import socket
import sys
import time


class Text:
    def __init__(self, sock):
        self.buf = b""
        self.sock = sock

    def _fill(self):
        chunk = self.sock.recv(4096)
        if not chunk:
            raise ConnectionError("server closed the connection")
        self.buf += chunk

    def _line(self):
        while b"\r\n" not in self.buf:
            self._fill()
        line, self.buf = self.buf.split(b"\r\n", 1)
        return line.decode()

    def command(self, line):
        self.sock.sendall(line.encode() + b"\r\n")

    def read_until_end(self):
        """Read a GET reply: VALUE lines up to END."""
        values = []
        while True:
            line = self._line()
            if line == "END":
                return values
            if line.startswith("VALUE "):
                parts = line.split()
                length = int(parts[3])
                while len(self.buf) < length + 2:
                    self._fill()
                data, self.buf = self.buf[:length], self.buf[length + 2:]
                values.append(data.decode())
            else:
                raise ValueError(f"unexpected reply while reading GET: {line!r}")


def wait_ready(port, seconds=90):
    """Connect and ask VERSION until the server answers; return the connection."""
    deadline = time.time() + seconds
    while time.time() < deadline:
        try:
            text = Text(socket.create_connection(("127.0.0.1", port), timeout=5))
            text.command("version")
            if text._line().startswith("VERSION "):
                return text
        except (ConnectionError, OSError, ValueError):
            time.sleep(0.2)
    return None


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 11211
    failures = 0

    def check(name, got, want):
        nonlocal failures
        ok = got == want
        failures += 0 if ok else 1
        print(f"{'ok  ' if ok else 'FAIL'} {name}: {got!r}")

    text = wait_ready(port)
    if text is None:
        print("FAIL server did not answer VERSION")
        return 1
    print("ok   VERSION")

    text.command("set unikernel 0 0 7")
    text.sock.sendall(b"scarlet\r\n")
    check("SET", text._line(), "STORED")

    text.command("get unikernel")
    check("GET", text.read_until_end(), ["scarlet"])

    text.command("set counter 0 0 2")
    text.sock.sendall(b"40\r\n")
    check("SET counter", text._line(), "STORED")
    text.command("incr counter 1")
    check("INCR", text._line(), "41")
    text.command("decr counter 1")
    check("DECR", text._line(), "40")

    text.command("delete unikernel")
    check("DELETE", text._line(), "DELETED")
    text.command("get unikernel")
    check("GET deleted", text.read_until_end(), [])

    text.command("nosuchcmd123")
    check("unknown command", text._line(), "ERROR")

    return failures


if __name__ == "__main__":
    sys.exit(main())
