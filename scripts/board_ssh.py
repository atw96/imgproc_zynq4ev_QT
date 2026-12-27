#!/usr/bin/env python3
"""Small SSH helper for board automation (paramiko, password auth).

Usage:
  python scripts/board_ssh.py exec "<shell command>"
  python scripts/board_ssh.py put <local> <remote>
  python scripts/board_ssh.py get <remote> <local>
"""
from __future__ import annotations

import os
import sys
import warnings

warnings.filterwarnings("ignore", category=DeprecationWarning)

import paramiko  # noqa: E402

DEFAULT_HOSTS = [
    os.environ.get("BOARD_HOST", ""),
    "10.0.0.10",
]
USER = os.environ.get("BOARD_USER", "root")
PASSWORD = os.environ.get("BOARD_PASSWORD") or os.environ.get("BOARD_PASS") or ""


def connect(timeout: float = 8.0) -> paramiko.SSHClient:
    if not PASSWORD:
        raise RuntimeError("Set BOARD_PASSWORD or BOARD_PASS before connecting")
    last = None
    for host in DEFAULT_HOSTS:
        if not host:
            continue
        c = paramiko.SSHClient()
        c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
        try:
            c.connect(host, port=22, username=USER, password=PASSWORD,
                      timeout=timeout, banner_timeout=timeout, auth_timeout=timeout,
                      allow_agent=False, look_for_keys=False)
            return c
        except Exception as e:  # noqa: BLE001
            last = e
            try:
                c.close()
            except Exception:
                pass
    raise RuntimeError(f"SSH connect failed: {last}")


def run(cmd: str, timeout: float = 60.0, check: bool = False) -> tuple[int, str, str]:
    c = connect()
    try:
        ch = c.get_transport().open_session()
        ch.settimeout(timeout)
        ch.exec_command(cmd)
        out = b""
        err = b""
        while True:
            if ch.recv_ready():
                out += ch.recv(65536)
            if ch.recv_stderr_ready():
                err += ch.recv_stderr(65536)
            if ch.exit_status_ready() and not ch.recv_ready() and not ch.recv_stderr_ready():
                break
        rc = ch.recv_exit_status()
        o = out.decode("utf-8", "replace")
        e = err.decode("utf-8", "replace")
        if check and rc != 0:
            raise RuntimeError(f"remote command failed rc={rc}: {cmd}\n{o}\n{e}")
        return rc, o, e
    finally:
        c.close()


def put(local: str, remote: str, mode: int | None = None) -> None:
    c = connect()
    try:
        sftp = c.open_sftp()
        sftp.put(local, remote)
        if mode is not None:
            sftp.chmod(remote, mode)
        sftp.close()
    finally:
        c.close()


def get(remote: str, local: str) -> None:
    c = connect()
    try:
        sftp = c.open_sftp()
        sftp.get(remote, local)
        sftp.close()
    finally:
        c.close()


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    op = sys.argv[1]
    if op == "exec":
        rc, o, e = run(sys.argv[2], timeout=float(os.environ.get("CMD_TIMEOUT", "120")))
        sys.stdout.write(o)
        if e:
            sys.stderr.write(e)
        sys.exit(rc)
    if op == "put":
        put(sys.argv[2], sys.argv[3], 0o755 if sys.argv[3].startswith("/opt") or sys.argv[3].startswith("/etc/init.d") else None)
    elif op == "get":
        get(sys.argv[2], sys.argv[3])
    else:
        print(__doc__)
        sys.exit(2)
