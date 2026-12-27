#!/bin/bash
IMGPROC_ROOT="${IMGPROC_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
# Repack BOOT.BIN with the SOF-hold bitstream. DTB/FIT unchanged.
set -euo pipefail
source /opt/pkg/petalinux/2020.1/settings.sh
ROOT=${IMGPROC_ROOT}
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
BIT=$ROOT/vivado_proj/imgproc_axu4evb_ov5640.runs/impl_1/imgproc_top_ov5640.bit
test -f "$BIT"
mkdir -p "$ROOT/reports/P4"
cp -f "$ROOT/reports/P2/BOOT.BIN" "$ROOT/reports/P4/BOOT.BIN.pre_sofhold"
cp -f "$BIT" "$PROJ/images/linux/system.bit"
cd "$PROJ"
petalinux-package --boot --fsbl images/linux/zynqmp_fsbl.elf --fpga images/linux/system.bit --u-boot --force
cp -f images/linux/BOOT.BIN "$ROOT/reports/P2/BOOT.BIN"
cp -f images/linux/BOOT.BIN "$ROOT/reports/P4/BOOT.BIN.sofhold"
sha256sum "$BIT" "$ROOT/reports/P4/BOOT.BIN.sofhold"
ls -l "$BIT" "$ROOT/reports/P4/BOOT.BIN.sofhold"
echo "INFO: sofhold BOOT.BIN ready"
