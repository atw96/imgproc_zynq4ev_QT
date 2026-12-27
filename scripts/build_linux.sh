#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SETTINGS="${PETALINUX_SETTINGS:-/opt/pkg/petalinux/2020.1/settings.sh}"
PROJ="${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}"
set --
source "$SETTINGS"
bash "$ROOT/linux/setup_petalinux.sh" "$ROOT/vitis_project/imgproc_top_ov5640.xsa"
cd "$PROJ"
petalinux-build
# PetaLinux regenerates system-top.dts; reinstall user nodes and FIT DTB.
bash "$ROOT/linux/manual_install_dtb.sh"
bash "$ROOT/linux/rebuild_fit.sh"
if [ ! -f images/linux/rootfs.ext4 ]; then
  bash "$ROOT/linux/force_dtb_ext4.sh"
fi
mkdir -p "$ROOT/reports/P2"
cp -f images/linux/BOOT.BIN images/linux/image.ub images/linux/system.dtb images/linux/rootfs.ext4 "$ROOT/reports/P2/" 2>/dev/null || true
echo "INFO: build_linux PASS"
