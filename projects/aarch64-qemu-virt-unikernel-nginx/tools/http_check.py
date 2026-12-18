#!/usr/bin/env python3
"""Fetch pages from the nginx on 127.0.0.1:<port> and check the replies.

Exits with the number of failed checks. Waits for the server to answer,
then GETs / (expecting the shipped index page) and a missing path
(expecting 404). The server has no in-band shutdown (a signal to itself
is the only way, and nothing outside can send one), so the runner stops
QEMU after this script and reports its status.
"""

import http.client
import sys
import time


def wait_ready(port, seconds=90):
    deadline = time.time() + seconds
    while time.time() < deadline:
        try:
            conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
            conn.request("GET", "/")
            resp = conn.getresponse()
            body = resp.read().decode()
            conn.close()
            if resp.status == 200 and "uni-scarlet nginx hello" in body:
                return True
        except (ConnectionError, OSError, http.client.HTTPException):
            pass
        time.sleep(0.2)
    return False


def get(port, path):
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
    conn.request("GET", path)
    resp = conn.getresponse()
    body = resp.read().decode()
    conn.close()
    return resp.status, body


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8080
    failures = 0

    def check(name, got, want):
        nonlocal failures
        ok = got == want
        failures += 0 if ok else 1
        print(f"{'ok  ' if ok else 'FAIL'} {name}: {got!r}", flush=True)

    if not wait_ready(port):
        print("FAIL server did not answer GET /")
        return 1
    print("ok   GET / (ready)")

    status, body = get(port, "/")
    check("GET / status", status, 200)
    check("GET / body marker", "uni-scarlet nginx hello" in body, True)

    status, _ = get(port, "/no-such-page")
    check("GET missing status", status, 404)

    return failures


if __name__ == "__main__":
    sys.exit(main())
