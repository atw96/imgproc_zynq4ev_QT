#!/usr/bin/env python3
"""Update only the FAT boot partition of the SD card (BOOT.BIN / image.ub / boot.scr).

Does NOT touch the ext4 rootfs partition. Detects the card's BOOT volume
automatically so it works with any drive letter. Use --dry-run to inspect.
"""
from __future__ import annotations

import argparse
import hashlib
import shutil
import string
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "reports" / "P2"
FILES = ("BOOT.BIN", "image.ub", "boot.scr")


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def find_boot_volume() -> Path | None:
    candidates = []
    for letter in string.ascii_uppercase[2:]:
        root = Path(f"{letter}:/")
        try:
            if not root.exists():
                continue
            has_boot = (root / "BOOT.BIN").exists()
            has_scr = (root / "boot.scr").exists()
            if has_boot and has_scr:
                return root
            if (root / "BOOT.BIN").exists():
                candidates.append(root)
        except OSError:
            continue
    return candidates[0] if candidates else None


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--src", default=str(SRC))
    args = ap.parse_args()

    src_dir = Path(args.src)
    for name in FILES:
        p = src_dir / name
        if not p.is_file():
            print(f"ERROR: missing source {p}")
            return 1
    if (src_dir / "image.ub").read_bytes().find(b"mmcblk0p2") < 0:
        print("ERROR: image.ub does not contain mmcblk0p2")
        return 1

    vol = find_boot_volume()
    if vol is None:
        print("ERROR: SD card BOOT partition not found. Insert the SD card into the PC reader.")
        return 1
    print(f"Found BOOT volume: {vol}")

    if args.dry_run:
        for name in FILES:
            src = src_dir / name
            dst = vol / name
            print(f"{name}: src={sha256(src)} dst={'missing' if not dst.exists() else sha256(dst)}")
        return 0

    backup = ROOT / "reports" / "P2" / "sd_backup_mmc0fix"
    backup.mkdir(parents=True, exist_ok=True)
    for name in FILES:
        dst = vol / name
        if dst.exists():
            shutil.copy2(dst, backup / name)
            print(f"backed up {name} ({dst.stat().st_size} bytes)")

    for name in FILES:
        src = src_dir / name
        dst = vol / name
        shutil.copy2(src, dst)
        print(f"copied {name} -> {dst}")

    ok = True
    for name in FILES:
        a = sha256(src_dir / name)
        b = sha256(vol / name)
        same = a == b
        print(f"{name}: {'MATCH' if same else 'MISMATCH'} {a} {b}")
        ok = ok and same
    print("INFO: SD boot partition update PASS" if ok else "ERROR: verify FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
