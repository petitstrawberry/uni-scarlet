#!/usr/bin/env python3
"""Speak RESP to the Redis on 127.0.0.1:<port> and check the replies.

Exits with the number of failed checks. Waits for the server to answer PING
first, then SET / GET / INCR / DEL, and finally SHUTDOWN NOSAVE, which ends
the server (and with it the unikernel) the way its exit status is read.
"""

import socket
import sys
import time


def encode(*parts):
    out = b"*%d\r\n" % len(parts)
    for part in parts:
        if isinstance(part, str):
            part = part.encode()
        elif isinstance(part, int):
            part = str(part).encode()
        out += b"$%d\r\n%s\r\n" % (len(part), part)
    return out


class Resp:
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
        return line

    def read(self):
        prefix = self._line()
        kind, rest = prefix[:1], prefix[1:]
        if kind == b"+":
            return rest.decode()
        if kind == b"-":
            return ("error", rest.decode())
        if kind == b":":
            return int(rest)
        if kind == b"$":
            length = int(rest)
            if length < 0:
                return None
            while len(self.buf) < length + 2:
                self._fill()
            data, self.buf = self.buf[:length], self.buf[length + 2:]
            return data.decode()
        raise ValueError(f"unexpected reply: {prefix!r}")

    def command(self, *parts):
        self.sock.sendall(encode(*parts))
        return self.read()


def wait_ready(port, seconds=90):
    """Connect and PING until the server answers; return the connection."""
    deadline = time.time() + seconds
    while time.time() < deadline:
        try:
            resp = Resp(socket.create_connection(("127.0.0.1", port), timeout=5))
            if resp.command("PING") == "PONG":
                return resp
        except (ConnectionError, OSError):
            time.sleep(0.2)
    return None


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 6379
    failures = 0

    def check(name, got, want):
        nonlocal failures
        ok = got == want
        failures += 0 if ok else 1
        print(f"{'ok  ' if ok else 'FAIL'} {name}: {got!r}")

    resp = wait_ready(port)
    if resp is None:
        print("FAIL server did not answer PING")
        return 1
    print("ok   PING")

    check("SET", resp.command("SET", "unikernel", "scarlet"), "OK")
    check("GET", resp.command("GET", "unikernel"), "scarlet")
    check("INCR", resp.command("INCRBY", "counter", 40), 40)
    check("INCR again", resp.command("INCR", "counter"), 41)
    check("DEL", resp.command("DEL", "unikernel"), 1)
    check("GET deleted", resp.command("GET", "unikernel"), None)
    check("unknown command", resp.command("NOSUCHCMD")[0], "error")

    try:
        resp.command("SHUTDOWN", "NOSAVE")
    except (ConnectionError, OSError):
        pass  # The server went away, which is the point.
    print("ok   SHUTDOWN")
    return failures


if __name__ == "__main__":
    sys.exit(main())
