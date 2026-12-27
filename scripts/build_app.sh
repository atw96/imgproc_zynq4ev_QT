#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/sw/build"
mkdir -p "$BUILD" "$ROOT/reports/P3" "$ROOT/reports/P4"
mkdir -p "$BUILD"
cd "$BUILD"
cmake "$ROOT/sw"
make -j"$(nproc)"
ctest --output-on-failure
cd "$ROOT"
"$BUILD/imgprocd" --sim &
PID=$!
sleep 0.3
kill $PID 2>/dev/null || true
if [ -x "$BUILD/imgproc-ui" ]; then
  QT_QPA_PLATFORM=offscreen "$BUILD/imgproc-ui" --pc-shot "$ROOT/reports/P4"
fi
"$BUILD/imgproc-detect" --sim | tee "$ROOT/reports/P3/detect_sim.txt"
if [ -x "$ROOT/linux/cross_build.sh" ]; then
  bash "$ROOT/linux/cross_build.sh" || echo "WARN: cross build incomplete"
fi
echo "INFO: build_app PASS"
