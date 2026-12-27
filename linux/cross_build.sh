#!/bin/bash
IMGPROC_ROOT="${IMGPROC_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
set -e
PROJ=${PETALINUX_PROJ:-$HOME/petalinux_projects/imgproc_qt}
ROOT=${IMGPROC_ROOT}
BIN=$PROJ/build/tmp/sysroots-components/x86_64/gcc-cross-aarch64/usr/bin/aarch64-xilinx-linux
BU=$PROJ/build/tmp/sysroots-components/x86_64/binutils-cross-aarch64/usr/bin/aarch64-xilinx-linux
GCC=$BIN/aarch64-xilinx-linux-gcc
GXX=$BIN/aarch64-xilinx-linux-g++
test -x "$GCC"
test -x "$GXX"
QTNATIVE=$PROJ/build/tmp/sysroots-components/x86_64/qtbase-native/usr/bin
WRAP=/tmp/imgproc_crossbin_${USER:-build}
rm -rf "$WRAP"
mkdir -p "$WRAP"
for t in as ld ar nm ranlib objcopy objdump strip; do
  ln -sf "$BU/aarch64-xilinx-linux-$t" "$WRAP/$t"
done
export PATH="$QTNATIVE:$WRAP:$BIN:$BU:$PATH"
SYS=/tmp/imgproc_sysroot
if [ ! -f "$SYS/usr/include/stdio.h" ]; then
  rm -rf "$SYS"
  mkdir -p "$SYS"
  COMP=$PROJ/build/tmp/sysroots-components/aarch64
  for d in "$COMP"/*; do
    cp -a "$d"/. "$SYS"/
  done
fi
test -f "$SYS/usr/include/stdio.h"
test -f "$SYS/usr/include/QtWidgets/QWidget"
BUILD=${IMGPROC_BUILD:-$HOME/imgproc_build_aarch64}_${USER:-build}
rm -rf "$BUILD"
mkdir -p "$BUILD"
cd "$BUILD"
cmake "$ROOT/sw" \
  -DCMAKE_SYSTEM_NAME=Linux \
  -DCMAKE_SYSTEM_PROCESSOR=aarch64 \
  -DCMAKE_C_COMPILER="$GCC" \
  -DCMAKE_CXX_COMPILER="$GXX" \
  -DCMAKE_SYSROOT="$SYS" \
  -DCMAKE_PREFIX_PATH="$SYS/usr" \
  -DQt5_DIR="$SYS/usr/lib/cmake/Qt5" \
  -DCMAKE_FIND_ROOT_PATH="$SYS" \
  -DOE_QMAKE_PATH_EXTERNAL_HOST_BINS="$QTNATIVE" \
  -DQT_MOC_EXECUTABLE="$QTNATIVE/moc" \
  -DQT_UIC_EXECUTABLE="$QTNATIVE/uic" \
  -DQT_RCC_EXECUTABLE="$QTNATIVE/rcc"
make -j"$(nproc)"
file imgprocd imgproc-detect
file imgproc-ui || true
mkdir -p "$ROOT/sw/build-aarch64" "$ROOT/reports/P7/aarch64"
cp -f imgprocd imgproc-detect "$ROOT/sw/build-aarch64/"
cp -f imgprocd imgproc-detect "$ROOT/reports/P7/aarch64/"
if [ -f imgproc-ui ]; then
  cp -f imgproc-ui "$ROOT/sw/build-aarch64/"
  cp -f imgproc-ui "$ROOT/reports/P7/aarch64/"
fi
cp -f "$ROOT/sw/ui/theme.qss" "$ROOT/sw/build-aarch64/"
cp -f "$ROOT/sw/ui/theme.qss" "$ROOT/reports/P7/aarch64/"
echo "INFO: cross build done"
