#!/bin/bash
IMGPROC_ROOT="${IMGPROC_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
set -e
source /opt/pkg/petalinux/2020.1/settings.sh
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
ROOT=${IMGPROC_ROOT}
DT=$PROJ/components/plnx_workspace/device-tree/device-tree

# LF copy
sed 's/\r$//' "$ROOT/linux/system-user.dtsi" > "$PROJ/project-spec/meta-user/recipes-bsp/device-tree/files/system-user.dtsi"
cp -f "$PROJ/project-spec/meta-user/recipes-bsp/device-tree/files/system-user.dtsi" "$DT/system-user.dtsi"
if [ ! -f "$DT/system-conf.dtsi" ]; then
  cat > "$DT/system-conf.dtsi" <<'EOF'
/ {
	chosen {
		bootargs = "console=ttyPS0,115200 root=/dev/mmcblk1p2 rw rootwait clk_ignore_unused uio_pdrv_genirq.of_id=generic-uio";
		stdout-path = "serial0:115200n8";
	};
};
EOF
fi
if ! grep -q 'system-user.dtsi' "$DT/system-top.dts"; then
  echo '#include "system-user.dtsi"' >> "$DT/system-top.dts"
fi
echo "=== system-top ==="
cat "$DT/system-top.dts"

cd "$PROJ"
petalinux-build -c device-tree -x compile -f
petalinux-build -c device-tree
# image.ub embeds dtb
petalinux-build -c kernel
petalinux-build
petalinux-package --boot --fsbl images/linux/zynqmp_fsbl.elf --fpga images/linux/system.bit --u-boot --force

DTC=$PROJ/build/tmp/sysroots-components/x86_64/dtc-native/usr/bin/dtc
"$DTC" -I dtb -O dts -o /tmp/system4.dts images/linux/system.dtb
echo "=== dtb check ==="
grep -n -E "mmcblk1p2|simple-framebuffer|generic-uio|reserved-memory|phy@1" /tmp/system4.dts | head
ls -lh images/linux/BOOT.BIN images/linux/image.ub images/linux/system.dtb images/linux/rootfs.ext4
mkdir -p "$ROOT/reports/P2"
cp -f images/linux/BOOT.BIN images/linux/image.ub images/linux/system.dtb images/linux/rootfs.ext4 "$ROOT/reports/P2/"
echo "INFO: user dts applied"
