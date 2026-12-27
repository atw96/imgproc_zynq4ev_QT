#!/bin/bash
IMGPROC_ROOT="${IMGPROC_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
set -e
source /opt/pkg/petalinux/2020.1/settings.sh
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
ROOT=${IMGPROC_ROOT}
DT=$PROJ/components/plnx_workspace/device-tree/device-tree
DTC=$PROJ/build/tmp/sysroots-components/x86_64/dtc-native/usr/bin/dtc

sed 's/\r$//' "$ROOT/linux/system-user.dtsi" > "$DT/system-user.dtsi"
mkdir -p "$ROOT/linux/meta-user/recipes-bsp/device-tree/files"
cp "$DT/system-user.dtsi" "$ROOT/linux/meta-user/recipes-bsp/device-tree/files/system-user.dtsi"
cp "$DT/system-user.dtsi" "$PROJ/project-spec/meta-user/recipes-bsp/device-tree/files/system-user.dtsi"

if ! grep -q 'system-user.dtsi' "$DT/system-top.dts"; then
  echo '#include "system-user.dtsi"' >> "$DT/system-top.dts"
fi

gcc -E -nostdinc -undef -D__DTS__ -x assembler-with-cpp -I"$DT" -o /tmp/system-top.dts.pp "$DT/system-top.dts"
"$DTC" -@ -I dts -O dtb -o "$PROJ/images/linux/system.dtb" /tmp/system-top.dts.pp
"$DTC" -I dtb -O dts -o /tmp/system_mmc0.dts "$PROJ/images/linux/system.dtb"
echo "=== bootargs / sdhci1 ==="
grep -n -E "bootargs|mmcblk0p2|no-1-8-v|bus-width" /tmp/system_mmc0.dts | head

# Keep existing kernel; rebuild FIT then BOOT.BIN so both DTBs match.
bash "$ROOT/linux/rebuild_fit.sh"
cd "$PROJ"
petalinux-package --boot --fsbl images/linux/zynqmp_fsbl.elf --fpga images/linux/system.bit --u-boot --force
mkdir -p "$ROOT/reports/P2"
cp -f images/linux/BOOT.BIN images/linux/image.ub images/linux/system.dtb images/linux/rootfs.ext4 "$ROOT/reports/P2/"
# keep existing boot.scr
ls -l "$ROOT/reports/P2/BOOT.BIN" "$ROOT/reports/P2/image.ub" "$ROOT/reports/P2/system.dtb"
sha256sum "$ROOT/reports/P2/BOOT.BIN" "$ROOT/reports/P2/image.ub" "$ROOT/reports/P2/system.dtb"
echo "INFO: root mmcblk0 images ready"
