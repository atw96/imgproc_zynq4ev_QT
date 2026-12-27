#!/bin/bash
set -e
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
echo "=== images ==="
ls -lh "$PROJ/images/linux" | grep -E 'rootfs|BOOT|system.dtb|image.ub'
echo "=== find ext4 ==="
find "$PROJ" -name 'rootfs.ext4' -o -name '*.ext4' | head
echo "=== system-top ==="
cat "$PROJ/components/plnx_workspace/device-tree/device-tree/system-top.dts"
echo "=== dtb time ==="
ls -l "$PROJ/images/linux/system.dtb"
# decompile current dtb
DTC=$PROJ/build/tmp/sysroots-components/x86_64/dtc-native/usr/bin/dtc
"$DTC" -I dtb -O dts -o /tmp/system2.dts "$PROJ/images/linux/system.dtb" 2>/dev/null
grep -n -E "bootargs|simple-framebuffer|reserved-memory|generic-uio|mmcblk" /tmp/system2.dts | head
