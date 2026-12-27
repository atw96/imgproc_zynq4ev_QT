#!/bin/bash
IMGPROC_ROOT="${IMGPROC_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
set -e
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
ROOT=${IMGPROC_ROOT}
BIN=$PROJ/build/tmp/sysroots-components/x86_64/gcc-cross-aarch64/usr/bin/aarch64-xilinx-linux
BU=$PROJ/build/tmp/sysroots-components/x86_64/binutils-cross-aarch64/usr/bin/aarch64-xilinx-linux
WRAP=/tmp/imgproc_crossbin
export PATH="$WRAP:$BIN:$BU:$PATH"
cd ${IMGPROC_BUILD:-$HOME/imgproc_build_aarch64}
make -j"$(nproc)" imgprocd imgproc-detect
file imgprocd imgproc-detect
cp -f imgprocd imgproc-detect "$ROOT/sw/build-aarch64/"
cp -f imgprocd imgproc-detect "$ROOT/reports/P7/aarch64/"
echo "INFO: aarch64 daemons updated"
