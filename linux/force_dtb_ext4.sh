#!/bin/bash
IMGPROC_ROOT="${IMGPROC_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
set -e
source /opt/pkg/petalinux/2020.1/settings.sh
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
ROOT=${IMGPROC_ROOT}
DT=$PROJ/components/plnx_workspace/device-tree/device-tree
ls -l "$DT"/system-user.dtsi "$DT"/system-top.dts || true
# system-user includes system-conf; generate a minimal one if missing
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
cd "$PROJ"
petalinux-build -c device-tree -x cleansstate
petalinux-build -c device-tree
ls -l images/linux/system.dtb
# Build ext4 from tar.gz if PetaLinux did not emit it
if [ ! -f images/linux/rootfs.ext4 ]; then
  rm -rf /tmp/imgproc_rootfs
  mkdir -p /tmp/imgproc_rootfs
  tar -xzf images/linux/rootfs.tar.gz -C /tmp/imgproc_rootfs
  # 512 MiB image, enough for Qt rootfs
  dd if=/dev/zero of=images/linux/rootfs.ext4 bs=1M count=512 status=none
  mkfs.ext4 -F -d /tmp/imgproc_rootfs images/linux/rootfs.ext4
fi
# refresh boot image with new dtb
petalinux-package --boot --fsbl images/linux/zynqmp_fsbl.elf --fpga images/linux/system.bit --u-boot --force
mkdir -p "$ROOT/reports/P2"
cp -f images/linux/BOOT.BIN images/linux/image.ub images/linux/system.dtb images/linux/rootfs.ext4 "$ROOT/reports/P2/"
DTC=$PROJ/build/tmp/sysroots-components/x86_64/dtc-native/usr/bin/dtc
"$DTC" -I dtb -O dts -o /tmp/system3.dts images/linux/system.dtb
grep -n -E "bootargs|simple-framebuffer|reserved-memory|generic-uio|mmcblk1p2" /tmp/system3.dts | head
ls -lh images/linux/BOOT.BIN images/linux/rootfs.ext4 images/linux/system.dtb
echo "INFO: dtb and ext4 ready"
