#!/bin/bash
IMGPROC_ROOT="${IMGPROC_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
# Re-apply user DTS on top of regenerated PL IRQ pl.dtsi, rebuild FIT and BOOT.BIN.
set -euo pipefail
source /opt/pkg/petalinux/2020.1/settings.sh
ROOT=${IMGPROC_ROOT}
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
DT=$PROJ/components/plnx_workspace/device-tree/device-tree
DTC=$PROJ/build/tmp/sysroots-components/x86_64/dtc-native/usr/bin/dtc

# Confirm regenerated PL nodes carry IRQs.
grep -q 'interrupts = <0 90 4>' "$DT/pl.dtsi"
grep -q 'interrupts = <0 91 4>' "$DT/pl.dtsi"
grep -q 'interrupts = <0 92 1>' "$DT/pl.dtsi"

sed 's/\r$//' "$ROOT/linux/system-user.dtsi" > "$DT/system-user.dtsi"
if ! grep -q 'system-user.dtsi' "$DT/system-top.dts"; then
  echo '#include "system-user.dtsi"' >> "$DT/system-top.dts"
fi
mkdir -p "$PROJ/project-spec/meta-user/recipes-bsp/device-tree/files"
cp "$DT/system-user.dtsi" "$PROJ/project-spec/meta-user/recipes-bsp/device-tree/files/system-user.dtsi"

gcc -E -nostdinc -undef -D__DTS__ -x assembler-with-cpp -I"$DT" -o /tmp/system-top.dts.pp "$DT/system-top.dts"
"$DTC" -@ -I dts -O dtb -o "$PROJ/images/linux/system.dtb" /tmp/system-top.dts.pp
IRQDTS=/tmp/system_irq.dts
"$DTC" -I dtb -O dts -o "$IRQDTS" "$PROJ/images/linux/system.dtb"

echo "=== user + irq dtb check ==="
grep -n -E 'mmcblk0p2|simple-framebuffer|generic-uio|no-1-8-v' "$IRQDTS" | head
echo "--- i2c/uart ---"
grep -n -A12 -E 'i2c@a0010000|i2c@a0060000|serial@a0080000' "$IRQDTS" | head -60
grep -q 'mmcblk0p2' "$IRQDTS"
grep -A12 'i2c@a0010000' "$IRQDTS" | grep -q 'interrupts'
grep -A12 'i2c@a0060000' "$IRQDTS" | grep -q 'interrupts'
grep -A12 'serial@a0080000' "$IRQDTS" | grep -q 'interrupts'
grep -A14 'serial@a0080000' "$IRQDTS" | grep -q 'port-number = <0x00>'

cp -f "$ROOT/vivado_proj/imgproc_axu4evb_ov5640.runs/impl_1/imgproc_top_ov5640.bit" \
      "$PROJ/images/linux/system.bit"
ls -l "$PROJ/images/linux/system.bit"

bash "$ROOT/linux/rebuild_fit.sh"
cd "$PROJ"
petalinux-package --boot --fsbl images/linux/zynqmp_fsbl.elf --fpga images/linux/system.bit --u-boot --force
mkdir -p "$ROOT/reports/P2"
cp -f images/linux/BOOT.BIN images/linux/image.ub images/linux/system.dtb "$ROOT/reports/P2/"
cp -f "$IRQDTS" "$ROOT/reports/P2/system_irqfix.dts"
sha256sum "$ROOT/reports/P2/BOOT.BIN" "$ROOT/reports/P2/image.ub" "$ROOT/reports/P2/system.dtb"
ls -l "$ROOT/reports/P2/BOOT.BIN" "$ROOT/reports/P2/image.ub" "$PROJ/images/linux/system.bit"
echo "INFO: irq linux images ready"
