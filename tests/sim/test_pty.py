#!/usr/bin/env python3
"""Drive imgprocd --sim is stdin-based; this also checks a PTY pair if available."""
import os, sys, time, subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
BIN = os.path.join(ROOT, "sw", "build", "imgprocd")

def main():
    try:
        import pty
    except ImportError:
        print("pty unavailable")
        return 1
    pid, fd = pty.fork()
    if pid == 0:
        os.execv(BIN, [BIN, "--sim"])
    time.sleep(0.3)
    cmds = [b"help\n", b"get exp.lines\n", b"set color.sat 1024\n", b"ui goto settings\n", b"ui state\n"]
    ok = True
    for c in cmds:
        os.write(fd, c)
        time.sleep(0.1)
        try:
            data = os.read(fd, 4096).decode("utf-8", "replace")
        except OSError:
            data = ""
        print(c, "=>", data.strip().splitlines()[-1] if data.strip() else "")
        if "OK" not in data and "ERR" not in data:
            ok = False
    os.close(fd)
    try:
        os.kill(pid, 9)
    except OSError:
        pass
    print("test_pty", "PASS" if ok else "FAIL")
    return 0 if ok else 1

if __name__ == "__main__":
    sys.exit(main())
