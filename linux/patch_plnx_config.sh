#!/bin/bash
set -e
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
CFG=$PROJ/project-spec/configs/config
# rootfs ext4
sed -i 's/^CONFIG_SUBSYSTEM_ROOTFS_INITRAMFS=y/# CONFIG_SUBSYSTEM_ROOTFS_INITRAMFS is not set/' "$CFG"
sed -i 's/^CONFIG_SUBSYSTEM_ROOTFS_INITRD=y/# CONFIG_SUBSYSTEM_ROOTFS_INITRD is not set/' "$CFG"
sed -i 's/^# CONFIG_SUBSYSTEM_ROOTFS_EXT4 is not set/CONFIG_SUBSYSTEM_ROOTFS_EXT4=y/' "$CFG"
grep -q '^CONFIG_SUBSYSTEM_ROOTFS_EXT4=y' "$CFG" || echo 'CONFIG_SUBSYSTEM_ROOTFS_EXT4=y' >> "$CFG"
# bootargs
python3 - <<PY
from pathlib import Path
p = Path("${CFG}")
text = p.read_text()
old = None
out = []
for line in text.splitlines():
    if line.startswith("CONFIG_SUBSYSTEM_BOOTARGS_GENERATED="):
        line = 'CONFIG_SUBSYSTEM_BOOTARGS_GENERATED="console=ttyPS0,115200 root=/dev/mmcblk1p2 rw rootwait clk_ignore_unused uio_pdrv_genirq.of_id=generic-uio"'
    out.append(line)
p.write_text("\n".join(out) + "\n")
print("patched bootargs")
PY
# force UIO built-in
CFGK=$PROJ/project-spec/meta-user/recipes-kernel/linux/linux-xlnx/imgproc.cfg
cat > "$CFGK" <<'EOF'
CONFIG_FB=y
CONFIG_FB_SIMPLE=y
CONFIG_SERIAL_UARTLITE=y
# CONFIG_SERIAL_UARTLITE_CONSOLE is not set
CONFIG_UIO=y
CONFIG_UIO_PDRV_GENIRQ=y
CONFIG_I2C_CHARDEV=y
CONFIG_I2C_XILINX=y
CONFIG_DEVMEM=y
EOF
source /opt/pkg/petalinux/2020.1/settings.sh
cd "$PROJ"
petalinux-config --silentconfig
petalinux-config -c kernel --silentconfig
echo "INFO: config patched"
grep BOOTARGS_GENERATED "$CFG"
grep ROOTFS_EXT4 "$CFG"
