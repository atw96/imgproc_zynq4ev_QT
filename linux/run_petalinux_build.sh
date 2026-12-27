#!/bin/bash
IMGPROC_ROOT="${IMGPROC_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
set -eo pipefail
source /opt/pkg/petalinux/2020.1/settings.sh
cd ${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
petalinux-build
petalinux-package --boot --fsbl images/linux/zynqmp_fsbl.elf --fpga images/linux/system.bit --u-boot --force
mkdir -p ${IMGPROC_ROOT}/reports/P2
cp -f images/linux/BOOT.BIN images/linux/image.ub images/linux/rootfs.ext4 images/linux/system.dtb \
  ${IMGPROC_ROOT}/reports/P2/ || true
echo "INFO: petalinux-build PASS"
ls -lh images/linux/BOOT.BIN images/linux/image.ub images/linux/rootfs.ext4
