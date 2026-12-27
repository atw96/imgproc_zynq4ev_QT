#!/bin/bash
IMGPROC_ROOT="${IMGPROC_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
# Refresh PetaLinux hw description from new XSA, keep user DTS, rebuild dtb/fit/boot.
set -euo pipefail
source /opt/pkg/petalinux/2020.1/settings.sh
ROOT=${IMGPROC_ROOT}
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
XSA=$ROOT/vitis_project/imgproc_top_ov5640.xsa
DT=$PROJ/components/plnx_workspace/device-tree/device-tree
DTC=$PROJ/build/tmp/sysroots-components/x86_64/dtc-native/usr/bin/dtc

test -f "$XSA"
mkdir -p "$PROJ/hw_desc"
cp -f "$XSA" "$PROJ/hw_desc/system.xsa"
cd "$PROJ"
petalinux-config --get-hw-description="$PROJ/hw_desc" --silentconfig

# petalinux-config may regenerate system-top.dts and drop the include.
sed 's/\r$//' "$ROOT/linux/system-user.dtsi" > "$DT/system-user.dtsi"
if ! grep -q 'system-user.dtsi' "$DT/system-top.dts"; then
  echo '#include "system-user.dtsi"' >> "$DT/system-top.dts"
fi
mkdir -p project-spec/meta-user/recipes-bsp/device-tree/files
cp "$DT/system-user.dtsi" project-spec/meta-user/recipes-bsp/device-tree/files/system-user.dtsi

# Rebuild DTB from the refreshed tree so PL IRQ nodes come from new pl.dtsi.
gcc -E -nostdinc -undef -D__DTS__ -x assembler-with-cpp -I"$DT" -o /tmp/system-top.dts.pp "$DT/system-top.dts"
"$DTC" -@ -I dts -O dtb -o "$PROJ/images/linux/system.dtb" /tmp/system-top.dts.pp
"$DTC" -I dtb -O dts -o /tmp/system_irq.dts "$PROJ/images/linux/system.dtb"
echo "=== IRQ / i2c / uartlite ==="
grep -n -E "interrupts|i2c@a00|serial@a008|bootargs|mmcblk0p2" /tmp/system_irq.dts | head -60

# Copy new bitstream into images/linux for bootgen.
cp -f "$ROOT/vivado_proj/imgproc_axu4evb_ov5640.runs/impl_1/imgproc_top_ov5640.bit" \
      "$PROJ/images/linux/system.bit"

bash "$ROOT/linux/rebuild_fit.sh"
cd "$PROJ"
petalinux-package --boot --fsbl images/linux/zynqmp_fsbl.elf --fpga images/linux/system.bit --u-boot --force
mkdir -p "$ROOT/reports/P2"
cp -f images/linux/BOOT.BIN images/linux/image.ub images/linux/system.dtb "$ROOT/reports/P2/"
# Keep existing boot.scr and rootfs.
sha256sum "$ROOT/reports/P2/BOOT.BIN" "$ROOT/reports/P2/image.ub" "$ROOT/reports/P2/system.dtb"
echo "INFO: irqfix linux images ready"
