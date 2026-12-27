#!/bin/bash
IMGPROC_ROOT="${IMGPROC_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
set -e
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
ROOT=${IMGPROC_ROOT}
DUMP=$PROJ/build/tmp/sysroots-components/x86_64/u-boot-tools-native/usr/bin/dumpimage
MK=$PROJ/build/tmp/sysroots-components/x86_64/u-boot-tools-native/usr/bin/mkimage
export PATH="$PROJ/build/tmp/sysroots-components/x86_64/dtc-native/usr/bin:$PATH"
TMP=/tmp/imgproc_fit_${USER:-build}
rm -rf "$TMP"
mkdir -p "$TMP"
"$DUMP" -T flat_dt -p 0 -o "$TMP/kernel.gz" "$PROJ/images/linux/image.ub"
cp "$PROJ/images/linux/system.dtb" "$TMP/system.dtb"
cat > "$TMP/image.its" <<'EOF'
/dts-v1/;
/ {
    description = "U-Boot fitImage for PetaLinux/5.4+git999/zynqmp-generic";
    #address-cells = <1>;
    images {
        kernel@1 {
            description = "Linux kernel";
            data = /incbin/("kernel.gz");
            type = "kernel";
            arch = "arm64";
            os = "linux";
            compression = "gzip";
            load = <0x00080000>;
            entry = <0x00080000>;
            hash@1 { algo = "sha256"; };
        };
        fdt@system-top.dtb {
            description = "Flattened Device Tree blob";
            data = /incbin/("system.dtb");
            type = "flat_dt";
            arch = "arm64";
            compression = "none";
            hash@1 { algo = "sha256"; };
        };
    };
    configurations {
        default = "conf@system-top.dtb";
        conf@system-top.dtb {
            description = "1 Linux kernel, FDT blob";
            kernel = "kernel@1";
            fdt = "fdt@system-top.dtb";
        };
    };
};
EOF
cd "$TMP"
"$MK" -f image.its image.ub
cp -f image.ub "$PROJ/images/linux/image.ub"
"$DUMP" -l "$PROJ/images/linux/image.ub"
mkdir -p "$ROOT/reports/P2"
cp -f "$PROJ/images/linux/BOOT.BIN" "$PROJ/images/linux/image.ub" "$PROJ/images/linux/system.dtb" "$PROJ/images/linux/rootfs.ext4" "$ROOT/reports/P2/"
echo "INFO: FIT rebuilt with user dtb"
