#!/bin/bash
# Daily app deploy over SSH. Does not rewrite BOOT.BIN unless --boot is given.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BOARD="${BOARD_IP:-10.0.0.10}"
SHA="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo local)"
REL="/opt/imgproc/releases/$SHA"
BUILD="$ROOT/sw/build-aarch64"
if [ ! -x "$BUILD/imgprocd" ]; then
  echo "ERROR: cross build missing at $BUILD" >&2
  exit 1
fi
ssh "root@$BOARD" "mkdir -p $REL /opt/imgproc /data/captures /etc/init.d"
scp "$BUILD/imgprocd" "$BUILD/imgproc-ui" "$BUILD/imgproc-detect" "$ROOT/sw/ui/theme.qss" "root@$BOARD:$REL/"
scp "$ROOT/linux/imgproc-start.sh" "root@$BOARD:/etc/init.d/imgproc-start.sh"
ssh "root@$BOARD" "chmod +x /etc/init.d/imgproc-start.sh $REL/imgprocd $REL/imgproc-ui $REL/imgproc-detect"
ssh "root@$BOARD" "ln -sfn $REL /opt/imgproc/current; /etc/init.d/imgproc-start.sh stop; /etc/init.d/imgproc-start.sh start"
if ! bash "$ROOT/scripts/smoke.sh"; then
  echo "WARN: smoke failed, rolling back" >&2
  ssh "root@$BOARD" "prev=\$(ls -1dt /opt/imgproc/releases/* | sed -n 2p); [ -n \"\$prev\" ] && ln -sfn \$prev /opt/imgproc/current; /etc/init.d/imgproc-start.sh stop; /etc/init.d/imgproc-start.sh start"
  exit 1
fi
echo "INFO: deploy PASS $SHA"
