#!/bin/bash
# Create/configure PetaLinux 2020.1 from XSA. No menuconfig.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SETTINGS="${PETALINUX_SETTINGS:-/opt/pkg/petalinux/2020.1/settings.sh}"
PROJ="${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}"
XSA="${1:-$ROOT/vitis_project/imgproc_top_ov5640.xsa}"

if [ ! -f "$SETTINGS" ]; then
  echo "ERROR: PetaLinux settings not found: $SETTINGS" >&2
  exit 1
fi
# shellcheck disable=SC1090
# settings.sh may inspect $1; keep our XSA argument from leaking into it.
_saved_args=("$@")
set --
source "$SETTINGS"
set -- "${_saved_args[@]}"
if [ ! -f "$XSA" ]; then
  echo "ERROR: XSA missing: $XSA" >&2
  exit 1
fi

PARENT="$(dirname "$PROJ")"
NAME="$(basename "$PROJ")"
mkdir -p "$PARENT"
if [ ! -f "$PROJ/config.project" ]; then
  cd "$PARENT"
  petalinux-create -t project --template zynqMP -n "$NAME"
fi
cd "$PROJ"

# Keep the default project DL_DIR. A previous cache redirect broke kernel fetch.

HWDIR="$PROJ/hw_desc"
mkdir -p "$HWDIR"
cp -f "$XSA" "$HWDIR/system.xsa"
petalinux-config --get-hw-description="$HWDIR" --silentconfig

CFG=project-spec/configs/config
sed -i 's/^CONFIG_SUBSYSTEM_ROOTFS_INITRD=y/# CONFIG_SUBSYSTEM_ROOTFS_INITRD is not set/' "$CFG" || true
sed -i 's/^CONFIG_SUBSYSTEM_ROOTFS_INITRAMFS=y/# CONFIG_SUBSYSTEM_ROOTFS_INITRAMFS is not set/' "$CFG" || true
grep -q '^CONFIG_SUBSYSTEM_ROOTFS_EXT=y' "$CFG" || echo 'CONFIG_SUBSYSTEM_ROOTFS_EXT=y' >> "$CFG"
sed -i 's|^CONFIG_SUBSYSTEM_BOOTARGS_GENERATED=.*|CONFIG_SUBSYSTEM_BOOTARGS_GENERATED=" console=ttyPS0,115200 root=/dev/mmcblk1p2 rw rootwait clk_ignore_unused uio_pdrv_genirq.of_id=generic-uio"|' "$CFG" || true
sed -i 's/^CONFIG_SUBSYSTEM_ETHERNET_PSU_ETHERNET_3_USE_DHCP=y/# CONFIG_SUBSYSTEM_ETHERNET_PSU_ETHERNET_3_USE_DHCP is not set/' "$CFG" || true

mkdir -p project-spec/meta-user/recipes-bsp/device-tree/files
cp "$ROOT/linux/system-user.dtsi" project-spec/meta-user/recipes-bsp/device-tree/files/system-user.dtsi
mkdir -p project-spec/meta-user/recipes-bsp/device-tree
cp "$ROOT/linux/meta-user/recipes-bsp/device-tree/device-tree.bbappend" \
   project-spec/meta-user/recipes-bsp/device-tree/device-tree.bbappend

mkdir -p project-spec/meta-user/recipes-kernel/linux/linux-xlnx
cat > project-spec/meta-user/recipes-kernel/linux/linux-xlnx_%.bbappend <<'EOF'
FILESEXTRAPATHS_prepend := "${THISDIR}/${PN}:"
SRC_URI += "file://imgproc.cfg"
EOF
cp "$ROOT/linux/kernel_extra.cfg" project-spec/meta-user/recipes-kernel/linux/linux-xlnx/imgproc.cfg

RCFG=project-spec/configs/rootfs_config
enable_pkg() {
  local k="$1"
  if grep -q "# CONFIG_${k} is not set" "$RCFG"; then
    sed -i "s/# CONFIG_${k} is not set/CONFIG_${k}=y/" "$RCFG"
  elif ! grep -q "CONFIG_${k}=y" "$RCFG"; then
    echo "CONFIG_${k}=y" >> "$RCFG"
  fi
}
enable_pkg packagegroup-petalinux-qt
enable_pkg qtbase
enable_pkg i2c-tools
enable_pkg openssh
enable_pkg openssh-sshd
enable_pkg openssh-scp
sed -i 's/^CONFIG_packagegroup-core-ssh-dropbear=y/# CONFIG_packagegroup-core-ssh-dropbear is not set/' "$RCFG"
sed -i 's/^CONFIG_dropbear=y/# CONFIG_dropbear is not set/' "$RCFG"
sed -i 's/^CONFIG_imagefeature-ssh-server-dropbear=y/# CONFIG_imagefeature-ssh-server-dropbear is not set/' "$RCFG"

mkdir -p project-spec/meta-user/recipes-core/images
cat > project-spec/meta-user/recipes-core/images/petalinux-image-minimal.bbappend <<'EOF'
inherit populate_sdk_qt5
IMAGE_INSTALL_append = " packagegroup-petalinux-qt i2c-tools openssh imgproc-font"
EOF

mkdir -p project-spec/meta-user/recipes-apps/imgproc-font/files
cp "$ROOT/linux/meta-user/recipes-apps/imgproc-font/imgproc-font.bb" \
   project-spec/meta-user/recipes-apps/imgproc-font/imgproc-font.bb
if [ -f "$ROOT/linux/meta-user/recipes-apps/imgproc-font/files/wqy-zenhei.ttc" ]; then
  cp "$ROOT/linux/meta-user/recipes-apps/imgproc-font/files/wqy-zenhei.ttc" \
     project-spec/meta-user/recipes-apps/imgproc-font/files/wqy-zenhei.ttc
elif [ -f /usr/share/fonts/truetype/wqy/wqy-zenhei.ttc ]; then
  cp /usr/share/fonts/truetype/wqy/wqy-zenhei.ttc \
     project-spec/meta-user/recipes-apps/imgproc-font/files/wqy-zenhei.ttc
fi

petalinux-config -c kernel --silentconfig || true
petalinux-config -c rootfs --silentconfig || true
echo "INFO: PetaLinux project configured at $PROJ"
