#!/usr/bin/env python3
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
BIN = os.path.join(ROOT, "sw", "build", "imgprocd")

cmds = [
    "help",
    "status",
    "list",
    "get exp.lines",
    "set exp.lines 1800",
    "get exp.lines",
    "set color.sat 99999",
    "preg 0x08 1",
    "ui goto image",
    "ui state",
    "detect status",
    "ver",
]

def main():
    p = subprocess.Popen([BIN, "--sim"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT, universal_newlines=True)
    out_all = []
    try:
        for c in cmds:
            p.stdin.write(c + "\n")
            p.stdin.flush()
            line = p.stdout.readline()
            # skip banner lines
            while line and not (line.startswith("OK") or line.startswith("ERR")):
                out_all.append(line.rstrip())
                line = p.stdout.readline()
            print(c, "=>", line.strip())
            if c.startswith("set color.sat") or c.startswith("preg"):
                if not line.startswith("ERR"):
                    print("expected ERR for", c)
                    return 1
            elif not line.startswith("OK"):
                print("expected OK for", c)
                return 1
        print("test_cli_pipe PASS")
        return 0
    finally:
        p.kill()

if __name__ == "__main__":
    sys.exit(main())
