#!/usr/bin/env python3
import argparse, sys
try:
    import serial
except ImportError:
    print("pyserial missing")
    sys.exit(1)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", required=True)
    args = ap.parse_args()
    ser = serial.Serial(args.port, 115200, timeout=2)
    for cmd in [b"help\r\n", b"status\r\n", b"get exp.lines\r\n", b"set color.sat 1024\r\n"]:
        ser.write(cmd)
        line = ser.readline().decode("utf-8", "replace")
        print(cmd, "->", line.strip())
        if not (line.startswith("OK") or line.startswith("ERR")):
            return 1
    return 0

if __name__ == "__main__":
    sys.exit(main())
