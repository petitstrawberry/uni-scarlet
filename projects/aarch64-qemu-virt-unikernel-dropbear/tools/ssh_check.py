#!/usr/bin/env python3
"""Connect to the Dropbear on 127.0.0.1:<port> and check the SSH handshake.

Exits with the number of failed checks. The server is built with
DEBUG_NOFORK (a unikernel has no fork), so it serves exactly one
connection, in its own process, and exits when the session ends; this
script therefore makes one connection and commits to it. It checks:

- the server banner identifies Dropbear,
- the server KEXINIT offers curve25519-sha256 and an RSA host key,
- a full curve25519 key exchange, including verification of the
  server's RSA-SHA256 signature over the exchange hash (which proves
  the host key was generated and loaded).

Authentication and session channels are not attempted: opening a
channel forks to run a shell, and fork fails with ENOSYS on a
unikernel (see the project README). After verification the script
sends SSH_MSG_NEWKEYS and disconnects; the server exits because its
single no-fork session is over.
"""

import hashlib
import os
import socket
import struct
import sys
import time

CLIENT_BANNER = b"SSH-2.0-uni-scarlet-check"
# RFC 7748 field prime 2^255 - 19 and ladder constant (486662 - 2) // 4.
P25519 = 2**255 - 19
A24 = 121665


def x25519(scalar, u_bytes):
    k = bytearray(scalar)
    k[0] &= 248
    k[31] &= 127
    k[31] |= 64
    n = int.from_bytes(k, "little")
    x1 = int.from_bytes(u_bytes, "little") & (2**255 - 1)
    x2, z2, x3, z3, swap = 1, 0, x1, 1, 0
    for t in range(254, -1, -1):
        bit = (n >> t) & 1
        swap ^= bit
        if swap:
            x2, x3 = x3, x2
            z2, z3 = z3, z2
        swap = bit
        a = (x2 + z2) % P25519
        aa = a * a % P25519
        b = (x2 - z2) % P25519
        bb = b * b % P25519
        e = (aa - bb) % P25519
        c = (x3 + z3) % P25519
        d = (x3 - z3) % P25519
        da = d * a % P25519
        cb = c * b % P25519
        x3 = (da + cb) ** 2 % P25519
        z3 = x1 * (da - cb) ** 2 % P25519
        x2 = aa * bb % P25519
        z2 = e * (aa + A24 * e) % P25519
    if swap:
        x2, x3 = x3, x2
        z2, z3 = z3, z2
    return (x2 * pow(z2, P25519 - 2, P25519) % P25519).to_bytes(32, "little")


def pack_string(data):
    return struct.pack(">I", len(data)) + data


def pack_mpint(data):
    """SSH mpint encoding of an unsigned big-endian byte string."""
    data = data.lstrip(b"\x00") or b"\x00"
    if data[0] & 0x80:
        data = b"\x00" + data
    return pack_string(data)


def read_string(buf, off):
    (n,) = struct.unpack_from(">I", buf, off)
    return buf[off + 4: off + 4 + n], off + 4 + n


def read_mpint(buf, off):
    raw, off = read_string(buf, off)
    return int.from_bytes(raw, "big"), off


class Packet:
    """Pre-encryption SSH packets over a socket (8-byte blocks)."""

    def __init__(self, sock):
        self.sock = sock
        self.buf = b""

    def _fill(self, n):
        while len(self.buf) < n:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise ConnectionError("server closed the connection")
            self.buf += chunk

    def readline(self):
        while b"\n" not in self.buf:
            self._fill(len(self.buf) + 1)
        line, self.buf = self.buf.split(b"\n", 1)
        return line.rstrip(b"\r")

    def read_packet(self):
        self._fill(4)
        (length,) = struct.unpack(">I", self.buf[:4])
        self._fill(4 + length)
        packet, self.buf = self.buf[:4 + length], self.buf[4 + length:]
        pad = packet[4]
        return packet[5: 4 + length - pad]

    def send_packet(self, payload):
        pad_len = 8 - ((len(payload) + 5) % 8)
        if pad_len < 4:
            pad_len += 8
        body = bytes([pad_len]) + payload + os.urandom(pad_len)
        self.sock.sendall(struct.pack(">I", len(body)) + body)


def parse_kexinit(payload):
    if payload[0] != 20:  # SSH_MSG_KEXINIT
        raise ValueError(f"expected KEXINIT, got message {payload[0]}")
    off = 1 + 16  # message byte + cookie
    lists = []
    for _ in range(10):
        raw, off = read_string(payload, off)
        lists.append(raw.decode().split(",") if raw else [])
    return lists


def rsa_verify_sha256(pubkey_blob, signature_blob, digest):
    alg, off = read_string(pubkey_blob, 0)
    if alg != b"ssh-rsa":
        raise ValueError(f"unexpected host key type {alg!r}")
    e, off = read_mpint(pubkey_blob, off)
    n, off = read_mpint(pubkey_blob, off)
    salg, off = read_string(signature_blob, 0)
    if salg != b"rsa-sha2-256":
        raise ValueError(f"unexpected signature type {salg!r}")
    sig, off = read_string(signature_blob, off)
    klen = (n.bit_length() + 7) // 8
    em = pow(int.from_bytes(sig, "big"), e, n).to_bytes(klen, "big")
    prefix = bytes.fromhex("3031300d060960864801650304020105000420")
    want = b"\x00\x01" + b"\xff" * (klen - len(prefix) - 32 - 3) + b"\x00" + prefix + digest
    return em == want


def kexinit_payload():
    lists = [
        b"curve25519-sha256",
        b"rsa-sha2-256",
        b"aes128-ctr",
        b"aes128-ctr",
        b"hmac-sha2-256",
        b"hmac-sha2-256",
        b"none",
        b"none",
        b"",
        b"",
    ]
    payload = b"\x14" + os.urandom(16)
    for entry in lists:
        payload += pack_string(entry)
    return payload + b"\x00" + struct.pack(">I", 0)


def wait_connectable(port, seconds=120):
    """Wait for the listener; the first successful connect is the one
    session (DEBUG_NOFORK), so failed connects are fine here."""
    deadline = time.time() + seconds
    while time.time() < deadline:
        try:
            return socket.create_connection(("127.0.0.1", port), timeout=5)
        except (ConnectionError, OSError):
            time.sleep(0.5)
    return None


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 2222
    failures = 0

    def check(name, ok, detail=""):
        nonlocal failures
        failures += 0 if ok else 1
        print(f"{'ok  ' if ok else 'FAIL'} {name} {detail}", flush=True)

    sock = wait_connectable(port)
    if sock is None:
        print("FAIL server never listened")
        return 1
    sock.settimeout(120)
    pkt = Packet(sock)

    server_banner = pkt.readline()
    check("banner", server_banner.startswith(b"SSH-2.0-dropbear"),
          server_banner.decode(errors="replace"))
    sock.sendall(CLIENT_BANNER + b"\r\n")

    server_kexinit_payload = pkt.read_packet()
    lists = parse_kexinit(server_kexinit_payload)
    kex_algos, hostkey_algos = lists[0], lists[1]
    check("server offers curve25519-sha256", "curve25519-sha256" in kex_algos,
          f"{kex_algos}")
    check("server offers rsa-sha2-256 host key",
          "rsa-sha2-256" in hostkey_algos, f"{hostkey_algos}")

    client_kexinit_payload = kexinit_payload()
    pkt.send_packet(client_kexinit_payload)

    private = os.urandom(32)
    public = x25519(private, (9).to_bytes(32, "little"))
    pkt.send_packet(b"\x1e" + pack_string(public))  # SSH_MSG_KEXDH_INIT

    reply = pkt.read_packet()
    if reply[0] != 31:  # SSH_MSG_KEXDH_REPLY
        check("KEXDH_REPLY", False, f"message {reply[0]}")
        return failures
    off = 1
    hostkey_blob, off = read_string(reply, off)
    server_public, off = read_string(reply, off)
    signature_blob, off = read_string(reply, off)
    check("ephemeral key length", len(server_public) == 32)
    shared = x25519(private, server_public)
    check("shared secret set", shared != b"\x00" * 32)

    # The exchange hash ends with K as an mpint, not a plain string.
    h = hashlib.sha256()
    for part in (CLIENT_BANNER, server_banner, client_kexinit_payload,
                 server_kexinit_payload, hostkey_blob, public,
                 server_public):
        h.update(pack_string(part))
    h.update(pack_mpint(shared))
    # An RSA-SHA2 signature signs the hash of the exchange hash.
    signed = hashlib.sha256(h.digest()).digest()
    try:
        ok = rsa_verify_sha256(hostkey_blob, signature_blob, signed)
    except (ValueError, struct.error) as err:
        ok = False
        check("host key signature", ok, str(err))
        return failures
    check("host key signature", ok)

    pkt.send_packet(b"\x15")  # SSH_MSG_NEWKEYS; session ends at disconnect
    sock.close()
    print("ok   NEWKEYS sent, disconnecting")
    return failures


if __name__ == "__main__":
    sys.exit(main())
